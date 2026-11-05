--!strict
-- Rapport : inspection d'un modèle (comptes, taille en studs, matériaux, PrimaryPart, ancrage, collisions,
-- scripts) en table de valeurs simples (JSONEncode possible) + Rapport.Texte pour l'afficher.
-- Pensé pour execute_luau (datamodel_type Edit) après un import, une génération ou un insert_asset :
--   local M = require(game:GetService("ReplicatedStorage").Kit.Modele3D:Clone())
--   return M.Rapport.Texte(M.Rapport.Analyser(workspace.Caisse, { CompterTriangles = true }))
-- Fonctionne aussi en jeu (Script serveur), mais CollisionFidelity y est illisible (TriangleMeshPart.yaml) et
-- CompterTriangles exige la permission sur les assets (EditableMesh.yaml, Permissions).

local AssetService = game:GetService("AssetService")

local Types = require(script.Parent.Types)

type RapportModele = Types.RapportModele
type OptionsRapport = Types.OptionsRapport
type Vecteur = Types.Vecteur

local Rapport = {}

Rapport.STUD_EN_METRES = 0.28 -- [physics/units.md]
Rapport.HAUTEUR_AVATAR = 5 -- studs, avatar classique [studio/avatar-settings.md]
Rapport.TRIANGLES_MAX = 20000 -- [art/modeling/specifications.md] par mesh
Rapport.TRIANGLES_LOURD = 10000 -- choix du kit : mesh « héros » au-delà
Rapport.TAILLE_MAX = 2048 -- [BasePart.yaml Size]
Rapport.PARTS_BEAUCOUP = 500 -- choix du kit : au-delà, envisager fusion ou mesh unique

local function arrondi(n: number, pas: number?): number
	local p = pas or 0.01
	return math.round(n / p) * p
end

local function vecteur(v: Vector3, facteur: number?): Vecteur
	local f = facteur or 1
	return { X = arrondi(v.X * f), Y = arrondi(v.Y * f), Z = arrondi(v.Z * f) }
end

local function ajouterLimite(liste: { string }, valeur: string, limite: number)
	if #liste < limite then
		table.insert(liste, valeur)
	end
end

local function estDecor(part: BasePart): boolean
	return not part.CanCollide and not part.CanQuery and not part.CanTouch
end

-- Clé de cache d'un MeshContent : URI (asset) ou objet (EditableMesh). nil si aucun contenu.
local function cleMesh(contenu: Content): any
	if contenu.SourceType == Enum.ContentSourceType.Uri then
		return contenu.Uri
	elseif contenu.SourceType == Enum.ContentSourceType.Object then
		return contenu.Object
	end
	return nil
end

-- Compte les triangles d'un mesh en le chargeant en EditableMesh FixedSize (cède ; permission requise).
local function compterTriangles(contenu: Content): number?
	local okCreation, em = pcall(function(): EditableMesh?
		return AssetService:CreateEditableMeshAsync(contenu, { FixedSize = true })
	end)
	if not okCreation or em == nil then
		return nil -- permission refusée, budget mémoire épuisé (nil) ou contenu invalide
	end
	local mesh = em :: EditableMesh
	local ok, resultat = pcall(function(): number
		local total = 0
		for _, face in mesh:GetFaces() do
			total += if #mesh:GetFaceVertices(face) == 4 then 2 else 1
		end
		return total
	end)
	mesh:Destroy() -- libère la mémoire tout de suite, même après une erreur [EditableMesh.yaml Destroy]
	if ok and type(resultat) == "number" then
		return resultat
	end
	return nil
end

local function boite(cible: Instance): (Vector3?, string?)
	if cible:IsA("Model") then
		local _, taille = cible:GetBoundingBox()
		return taille, nil
	elseif cible:IsA("BasePart") then
		return cible.Size, nil
	end
	-- Folder ou autre : boîte alignée sur le monde des BasePart descendantes.
	local mini: Vector3? = nil
	local maxi: Vector3? = nil
	for _, d in cible:GetDescendants() do
		if d:IsA("BasePart") then
			local cf, s = d.CFrame, d.Size / 2
			for _, signe in
				{
					Vector3.new(1, 1, 1),
					Vector3.new(-1, 1, 1),
					Vector3.new(1, -1, 1),
					Vector3.new(1, 1, -1),
					Vector3.new(-1, -1, 1),
					Vector3.new(-1, 1, -1),
					Vector3.new(1, -1, -1),
					Vector3.new(-1, -1, -1),
				}
			do
				local coin = cf:PointToWorldSpace(s * signe)
				mini = if mini then mini:Min(coin) else coin
				maxi = if maxi then maxi:Max(coin) else coin
			end
		end
	end
	if mini and maxi then
		return maxi - mini, "boîte alignée sur le monde (cible non Model)"
	end
	return nil, "aucune BasePart"
end

-- Inspecte `cible` (Model, BasePart ou conteneur). Ne modifie rien. Cède si options.CompterTriangles.
function Rapport.Analyser(cible: Instance, options: OptionsRapport?): RapportModele
	assert(typeof(cible) == "Instance", "Rapport.Analyser : Instance attendue")
	local opts: OptionsRapport = options or {}
	local limite = opts.LimiteListe or 15
	local avert: { string } = {}

	local parts: { BasePart } = {}
	if cible:IsA("BasePart") then
		table.insert(parts, cible)
	end
	local scripts: { string } = {}
	local surfaces, decals = 0, 0
	for _, d in cible:GetDescendants() do
		if d:IsA("BasePart") then
			table.insert(parts, d)
		elseif d:IsA("LuaSourceContainer") then
			ajouterLimite(scripts, d:GetFullName(), limite)
		elseif d:IsA("SurfaceAppearance") then
			surfaces += 1
		elseif d:IsA("Decal") then -- Texture hérite de Decal
			decals += 1
		end
	end

	local materiaux: { [string]: number } = {}
	local meshParts, unions, nonAncrees, renduPrecis, doubleFace, textures = 0, 0, 0, 0, 0, 0
	local exemplesNonAncrees: { string } = {}
	local couteuses: { string } = {}
	local lisibles = true
	local meshesUniques: { [any]: boolean } = {}
	local nbUniques = 0
	local triangles, triMax, nonComptes = 0, 0, 0
	local cacheTriangles: { [any]: number } = {}
	local illisibles: { [any]: boolean } = {} -- meshes dont le compte a échoué : pas de nouvelle tentative

	for _, part in parts do
		local cleMat = part.Material.Name
		if part.MaterialVariant ~= "" then
			cleMat ..= " / " .. part.MaterialVariant
		end
		materiaux[cleMat] = (materiaux[cleMat] or 0) + 1
		if not part.Anchored then
			nonAncrees += 1
			ajouterLimite(exemplesNonAncrees, part.Name, limite)
		end
		local s = part.Size
		if s.X > Rapport.TAILLE_MAX or s.Y > Rapport.TAILLE_MAX or s.Z > Rapport.TAILLE_MAX then
			table.insert(avert, `{part.Name} : taille {s} au-delà de {Rapport.TAILLE_MAX} studs.`)
		end

		if part:IsA("TriangleMeshPart") then
			local triangulaire: TriangleMeshPart = part
			local ok, fidelite = pcall(function(): Enum.CollisionFidelity
				return triangulaire.CollisionFidelity
			end)
			if not ok then
				lisibles = false
			elseif fidelite == Enum.CollisionFidelity.PreciseConvexDecomposition then
				ajouterLimite(couteuses, `{part.Name} (PreciseConvexDecomposition)`, limite)
			elseif estDecor(part) and fidelite ~= Enum.CollisionFidelity.Box then
				ajouterLimite(couteuses, `{part.Name} (décor en {fidelite.Name} : Box suffit)`, limite)
			end
		end

		if part:IsA("MeshPart") then
			meshParts += 1
			if part.RenderFidelity == Enum.RenderFidelity.Precise then
				renduPrecis += 1
			end
			if part.DoubleSided then
				doubleFace += 1
			end
			if part.TextureContent.SourceType ~= Enum.ContentSourceType.None then
				textures += 1
			end
			local cle = cleMesh(part.MeshContent)
			if cle ~= nil then
				if not meshesUniques[cle] then
					meshesUniques[cle] = true
					nbUniques += 1
				end
				if opts.CompterTriangles then
					local connu: number? = cacheTriangles[cle]
					if connu == nil and not illisibles[cle] then
						connu = compterTriangles(part.MeshContent)
						if connu then
							cacheTriangles[cle] = connu
						else
							illisibles[cle] = true
						end
					end
					if connu then
						triangles += connu
						triMax = math.max(triMax, connu)
					else
						nonComptes += 1
					end
				end
			end
		elseif part:IsA("PartOperation") then
			unions += 1
			if part.RenderFidelity == Enum.RenderFidelity.Precise then
				renduPrecis += 1
			end
			if opts.CompterTriangles then
				nonComptes += 1
			end
		end
	end

	local taille, noteBoite = boite(cible)
	local tailleV = taille or Vector3.zero
	if noteBoite then
		table.insert(avert, `Taille : {noteBoite}.`)
	end
	local primaire: BasePart? = if cible:IsA("Model") then cible.PrimaryPart else nil

	if triMax > Rapport.TRIANGLES_MAX then
		table.insert(avert, `Un mesh dépasse {Rapport.TRIANGLES_MAX} triangles ({triMax}).`)
	elseif triMax > Rapport.TRIANGLES_LOURD then
		table.insert(avert, `Mesh lourd : {triMax} triangles (prop courant : 500 à 5 000).`)
	end
	if nonComptes > 0 then
		table.insert(avert, `{nonComptes} mesh(es) non comptés (union, ou asset sans permission).`)
	end
	if #parts > Rapport.PARTS_BEAUCOUP then
		table.insert(avert, `{#parts} parts : envisager un mesh unique ou des Packages.`)
	end
	if nonAncrees > 0 then
		table.insert(
			avert,
			`{nonAncrees} part(s) non ancrée(s) : elles tombent en jeu sauf si c'est voulu (Dynamique).`
		)
	end
	if cible:IsA("Model") and not primaire then
		table.insert(avert, "Pas de PrimaryPart (inutile pour un décor ancré, requise pour un objet physique).")
	end
	if #couteuses > 0 then
		table.insert(avert, "Collisions coûteuses : voir CollisionsCouteuses (improve.md, Physics memory usage).")
	end
	if not lisibles then
		table.insert(avert, "CollisionFidelity illisible ici (jeu en cours) : relancer en Edit pour la contrôler.")
	end
	if renduPrecis > 0 then
		table.insert(avert, `{renduPrecis} part(s) en RenderFidelity Precise : réserver aux pièces vues de près.`)
	end
	if doubleFace > 0 then
		table.insert(avert, `{doubleFace} MeshPart DoubleSided : rendu plus coûteux (importer.md).`)
	end
	if #scripts > 0 then
		table.insert(
			avert,
			"Scripts présents : les lire avant tout playtest, ou RetirerScripts = true (Creator Store)."
		)
	end
	if meshParts > 0 and nbUniques < meshParts then
		-- Information utile : les copies d'un même mesh partagent un draw call.
		table.insert(avert, `{meshParts} MeshParts pour {nbUniques} meshes uniques (copies instanciées).`)
	end

	return {
		Nom = cible.Name,
		Classe = cible.ClassName,
		Chemin = cible:GetFullName(),
		Parts = #parts,
		MeshParts = meshParts,
		Unions = unions,
		MeshesUniques = nbUniques,
		TrianglesComptes = opts.CompterTriangles == true,
		Triangles = triangles,
		TrianglesMaxParMesh = triMax,
		MeshesNonComptes = nonComptes,
		Taille = vecteur(tailleV),
		TailleMetres = vecteur(tailleV, Rapport.STUD_EN_METRES),
		HauteurPersonnages = arrondi(tailleV.Y / Rapport.HAUTEUR_AVATAR),
		Materiaux = materiaux,
		SurfaceAppearances = surfaces,
		MeshesTextures = textures,
		Decals = decals,
		PrimaryPart = if primaire then primaire.Name else nil,
		SansPrimaryPart = cible:IsA("Model") and primaire == nil,
		NonAncrees = nonAncrees,
		ExemplesNonAncrees = exemplesNonAncrees,
		CollisionsCouteuses = couteuses,
		CollisionsLisibles = lisibles,
		RenduPrecis = renduPrecis,
		DoubleFace = doubleFace,
		Scripts = scripts,
		Avertissements = avert,
	}
end

-- Rapport lisible (une information par ligne), à renvoyer depuis execute_luau.
function Rapport.Texte(r: RapportModele): string
	local lignes = {
		`{r.Nom} ({r.Classe}) — {r.Chemin}`,
		`Parts : {r.Parts} (MeshParts {r.MeshParts}, unions {r.Unions}, meshes uniques {r.MeshesUniques})`,
		if r.TrianglesComptes
			then `Triangles : {r.Triangles} (max par mesh {r.TrianglesMaxParMesh}, non comptés {r.MeshesNonComptes})`
			else "Triangles : non comptés (CompterTriangles = true)",
		`Taille : {r.Taille.X} x {r.Taille.Y} x {r.Taille.Z} studs (≈ {r.TailleMetres.X} x {r.TailleMetres.Y} x {r.TailleMetres.Z} m, {r.HauteurPersonnages} avatar(s) de haut)`,
		`PrimaryPart : {r.PrimaryPart or "aucune"} · non ancrées : {r.NonAncrees} · SurfaceAppearance : {r.SurfaceAppearances} · textures : {r.MeshesTextures} · decals : {r.Decals}`,
	}
	local mats: { string } = {}
	for nom, n in r.Materiaux do
		table.insert(mats, `{nom} x{n}`)
	end
	table.sort(mats)
	table.insert(lignes, "Matériaux : " .. (if #mats > 0 then table.concat(mats, ", ") else "aucun"))
	if #r.CollisionsCouteuses > 0 then
		table.insert(lignes, "Collisions coûteuses : " .. table.concat(r.CollisionsCouteuses, ", "))
	end
	if #r.Scripts > 0 then
		table.insert(lignes, "Scripts : " .. table.concat(r.Scripts, ", "))
	end
	for _, a in r.Avertissements do
		table.insert(lignes, "! " .. a)
	end
	return table.concat(lignes, "\n")
end

return Rapport
