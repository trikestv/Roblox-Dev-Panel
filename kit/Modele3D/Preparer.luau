--!strict
-- Preparer : configure un modèle après un import (File > Import), une génération (generate_mesh,
-- generate_procedural_model) ou un insert_asset : regroupement en Model, collisions et flags par catégorie,
-- PrimaryPart, pivot à la base, rangement (ServerStorage/ReplicatedStorage.Assets ou Workspace), rapport.
-- Prévu pour execute_luau (datamodel_type Edit) :
--   local M = require(game:GetService("ReplicatedStorage").Kit.Modele3D:Clone())
--   local r = M.Preparer.Configurer(workspace.Caisse, { Categorie = "Decor", Destination = "ReplicatedStorage" })
--   return M.Rapport.Texte(r.Rapport)
-- Fonctionne aussi dans un Script serveur, sauf CollisionFidelity/CollisionPrecision, non modifiables par script
-- à l'exécution [TriangleMeshPart.yaml] : ignorées et signalées. Interdit côté client.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerStorage = game:GetService("ServerStorage")
local Workspace = game:GetService("Workspace")

local Rapport = require(script.Parent.Rapport)
local Types = require(script.Parent.Types)

type OptionsPreparation = Types.OptionsPreparation
type RapportPreparation = Types.RapportPreparation
type Categorie = Types.Categorie

type Profil = {
	Ancre: boolean,
	CanCollide: boolean,
	CanTouch: boolean,
	CanQuery: boolean,
	Collision: Enum.CollisionFidelity,
}

local Preparer = {}

-- [performance-optimization/improve.md] Box/Hull pour le petit et moyen, décor sans collision ni requête ;
-- PreciseConvexDecomposition jamais par défaut. [BasePart.yaml] CanQuery n'agit que si CanCollide = false.
Preparer.PROFILS = table.freeze({
	Decor = table.freeze({
		Ancre = true,
		CanCollide = false,
		CanTouch = false,
		CanQuery = false,
		Collision = Enum.CollisionFidelity.Box,
	}),
	Obstacle = table.freeze({
		Ancre = true,
		CanCollide = true,
		CanTouch = false,
		CanQuery = true,
		Collision = Enum.CollisionFidelity.Hull,
	}),
	Interactif = table.freeze({
		Ancre = true,
		CanCollide = true,
		CanTouch = true,
		CanQuery = true,
		Collision = Enum.CollisionFidelity.Default,
	}),
	Dynamique = table.freeze({
		Ancre = false,
		CanCollide = true,
		CanTouch = true,
		CanQuery = true,
		Collision = Enum.CollisionFidelity.Hull,
	}),
}) :: { [Categorie]: Profil }

local DESTINATIONS: { [string]: Instance } = {
	ServerStorage = ServerStorage,
	ReplicatedStorage = ReplicatedStorage,
	Workspace = Workspace,
}

local function volume(part: BasePart): number
	local s = part.Size
	return s.X * s.Y * s.Z
end

local function partsDe(modele: Model): { BasePart }
	local liste: { BasePart } = {}
	for _, d in modele:GetDescendants() do
		if d:IsA("BasePart") then
			table.insert(liste, d)
		end
	end
	return liste
end

-- Model existant, ou nouveau Model qui reprend la part / le contenu du conteneur à la même place.
local function enModele(cible: Instance, nom: string?, modifs: { string }): Model
	if cible:IsA("Model") then
		return cible
	end
	local modele = Instance.new("Model")
	modele.Name = nom or cible.Name
	if cible:IsA("BasePart") then
		modele.Parent = cible.Parent
		cible.Parent = modele
		table.insert(modifs, `{cible.Name} regroupée dans un nouveau Model`)
	else
		for _, enfant in cible:GetChildren() do
			enfant.Parent = modele
		end
		modele.Parent = cible.Parent
		table.insert(modifs, `{cible.ClassName} {cible.Name} remplacé par un Model`)
		cible:Destroy()
	end
	return modele
end

local function choisirPrincipale(parts: { BasePart }, nom: string?): BasePart?
	if nom then
		for _, p in parts do
			if p.Name == nom then
				return p
			end
		end
		error(`Preparer : PartiePrincipale « {nom} » introuvable`, 3)
	end
	local meilleure: BasePart? = nil
	local meilleurVolume = -1
	for _, p in parts do
		local v = volume(p)
		if v > meilleurVolume then
			meilleure, meilleurVolume = p, v
		end
	end
	return meilleure
end

-- Boîte alignée sur le monde (rotation nulle) : la « base » est bien en bas, même si une part est penchée.
local function boiteMonde(modele: Model): (CFrame, Vector3)
	local principale = modele.PrimaryPart
	modele.PrimaryPart = nil
	modele.WorldPivot = CFrame.new(modele:GetPivot().Position)
	local cf, taille = modele:GetBoundingBox()
	modele.PrimaryPart = principale
	return cf, taille
end

local function souder(principale: BasePart, parts: { BasePart }): number
	local deja: { [BasePart]: boolean } = {}
	for _, p in parts do
		for _, c in p:GetChildren() do
			if c:IsA("WeldConstraint") and (c.Part0 == principale or c.Part1 == principale) then
				deja[p] = true
			end
		end
	end
	local n = 0
	for _, p in parts do
		if p ~= principale and not deja[p] then
			local soudure = Instance.new("WeldConstraint")
			soudure.Name = "Soudure_Kit"
			soudure.Part0 = principale
			soudure.Part1 = p
			soudure.Parent = p
			n += 1
		end
	end
	return n
end

local function dossierCible(destination: Instance, nomDossier: string?): Instance
	if not nomDossier then
		return destination
	end
	local dossier = destination:FindFirstChild(nomDossier)
	if dossier == nil then
		local nouveau = Instance.new("Folder")
		nouveau.Name = nomDossier
		nouveau.Parent = destination
		return nouveau
	end
	if not dossier:IsA("Folder") then
		error(`Preparer : {dossier:GetFullName()} existe et n'est pas un Folder`, 3)
	end
	return dossier
end

-- Configure `cible` (Model, BasePart, Folder…) selon `options.Categorie` et renvoie le Model, la liste des
-- modifications et un Rapport. Cède seulement si options.CompterTriangles.
function Preparer.Configurer(cible: Instance, options: OptionsPreparation): RapportPreparation
	assert(typeof(cible) == "Instance", "Preparer.Configurer : Instance attendue")
	assert(type(options) == "table", "Preparer.Configurer : options obligatoires (au moins Categorie)")
	if RunService:IsRunning() and RunService:IsClient() then
		error("Preparer.Configurer : à exécuter en Edit (execute_luau) ou côté serveur, pas sur le client", 2)
	end
	local profil = Preparer.PROFILS[options.Categorie]
	if not profil then
		error(`Preparer.Configurer : Categorie inconnue « {tostring(options.Categorie)} »`, 2)
	end
	local modifs: { string } = {}
	-- IsRunning et non IsEdit : IsEdit exige une capacité plugin, un script de jeu y provoque une erreur (Studio 0.745).
	local enEdition = not RunService:IsRunning()
	-- Copies locales des options : le typage strict raffine les locales, pas les champs de table.
	local nom = options.Nom
	local ancrerForce = options.Ancrer
	local ombre = options.Ombre
	local souderForce = options.Souder
	local tag = options.Tag
	local destination = options.Destination
	local position = options.Position

	local modele = enModele(cible, nom, modifs)
	if nom and modele.Name ~= nom then
		modele.Name = nom
		table.insert(modifs, `renommé {nom}`)
	end

	if options.RetirerScripts then
		local n = 0
		for _, d in modele:GetDescendants() do
			if d:IsA("LuaSourceContainer") and d.Parent then
				d:Destroy()
				n += 1
			end
		end
		table.insert(modifs, `{n} script(s) détruit(s)`)
	end

	local parts = partsDe(modele)
	if #parts == 0 then
		error(`Preparer.Configurer : aucune BasePart dans {modele:GetFullName()}`, 2)
	end

	-- Pivot cible calculé avant tout changement de PrimaryPart (qui déplace le pivot du Model).
	local modePivot = options.Pivot or "Base"
	local pivotCible: CFrame
	if modePivot == "Conserver" then
		pivotCible = modele:GetPivot()
	else
		local cf, taille = boiteMonde(modele)
		pivotCible = if modePivot == "Base" then cf * CFrame.new(0, -taille.Y / 2, 0) else cf
	end

	local collision = options.Collision
		or (
			if options.Categorie == "Obstacle" and options.Concave
				then Enum.CollisionFidelity.Default
				else profil.Collision
		)
	local ancre = if ancrerForce ~= nil then ancrerForce else profil.Ancre
	local rendu = options.Rendu or Enum.RenderFidelity.Automatic
	local precision = options.PrecisionCollision
	local collisionsIgnorees = 0
	for _, p in parts do
		p.Anchored = ancre
		p.CanCollide = profil.CanCollide
		p.CanTouch = profil.CanTouch
		p.CanQuery = profil.CanQuery
		if ombre ~= nil then
			p.CastShadow = ombre
		end
		-- selene: allow(if_same_then_else)
		if p:IsA("MeshPart") then -- branches séparées : raffinement de type par IsA
			p.RenderFidelity = rendu
		elseif p:IsA("PartOperation") and rendu ~= Enum.RenderFidelity.Performance then
			p.RenderFidelity = rendu -- Performance non accepté par PartOperation [PartOperation.yaml]
		end
		if p:IsA("TriangleMeshPart") then
			local triangulaire: TriangleMeshPart = p
			if enEdition then
				local ok = pcall(function()
					triangulaire.CollisionFidelity = collision
					if collision == Enum.CollisionFidelity.Tunable and precision then
						-- Écriture PluginSecurity [TriangleMeshPart.yaml] : accessible via execute_luau en Edit.
						triangulaire.CollisionPrecision = math.clamp(precision, 0, 1)
					end
				end)
				-- Relecture : depuis la mise à jour de Studio du 2026-11-05, l'écriture peut réussir sans effet
				-- (valeur inchangée, aucune erreur).
				if not ok or triangulaire.CollisionFidelity ~= collision then
					collisionsIgnorees += 1
				end
			else
				collisionsIgnorees += 1
			end
		end
	end
	table.insert(
		modifs,
		`{#parts} part(s) : Anchored={ancre}, CanCollide={profil.CanCollide}, CanTouch={profil.CanTouch}, CanQuery={profil.CanQuery}, rendu {rendu.Name}`
	)
	if collisionsIgnorees > 0 then
		table.insert(
			modifs,
			`CollisionFidelity {collision.Name} non appliquée sur {collisionsIgnorees} part(s) (Edit seulement ; Studio peut aussi ignorer l'écriture : la fixer à la création, CreateMeshPartAsync, ou essayer dans Propriétés)`
		)
	else
		table.insert(modifs, `CollisionFidelity {collision.Name}`)
	end

	local principale = choisirPrincipale(parts, options.PartiePrincipale)
	if principale then
		modele.WorldPivot = pivotCible
		modele.PrimaryPart = principale
		-- Avec une PrimaryPart, le pivot du Model est celui de la part [Model.yaml WorldPivot] : on le décale.
		principale.PivotOffset = principale.CFrame:ToObjectSpace(pivotCible)
		table.insert(modifs, `PrimaryPart {principale.Name}, pivot {modePivot}`)
		local doitSouder = if souderForce ~= nil then souderForce else options.Categorie == "Dynamique"
		if doitSouder then
			table.insert(modifs, `{souder(principale, parts)} WeldConstraint ajoutée(s)`)
		end
	end

	if tag then
		modele:AddTag(tag)
		table.insert(modifs, `tag {tag}`)
	end

	if destination then
		local service = DESTINATIONS[destination]
		if not service then
			error(`Preparer.Configurer : Destination inconnue « {tostring(destination)} »`, 2)
		end
		local nomDossier = options.Dossier
		if nomDossier == nil and destination ~= "Workspace" then
			nomDossier = "Assets"
		end
		local dossier = dossierCible(service, nomDossier)
		local homonyme = dossier:FindFirstChild(modele.Name)
		if homonyme and homonyme ~= modele then
			if not options.Remplacer then
				error(
					`Preparer.Configurer : {homonyme:GetFullName()} existe déjà (Remplacer = true pour l'écraser)`,
					2
				)
			end
			homonyme:Destroy()
			table.insert(modifs, `ancien {modele.Name} remplacé`)
		end
		modele.Parent = dossier
		table.insert(modifs, `rangé dans {dossier:GetFullName()}`)
	end

	if position then
		modele:PivotTo(position)
		table.insert(modifs, "placé (PivotTo)")
	end

	return {
		Modele = modele,
		Chemin = modele:GetFullName(),
		Modifications = modifs,
		Rapport = Rapport.Analyser(modele, { CompterTriangles = options.CompterTriangles }),
	}
end

-- Clone un modèle maître rangé par Configurer (ReplicatedStorage.Assets puis ServerStorage.Assets, ou `source`)
-- et pose son pivot à `cframe`. Les copies d'un même mesh partagent un draw call [improve.md, Draw calls].
function Preparer.Dupliquer(nom: string, cframe: CFrame, parent: Instance?, source: Instance?): Model
	if RunService:IsRunning() and RunService:IsClient() and source == nil then
		error("Preparer.Dupliquer : côté client, passer `source` (ServerStorage n'est pas répliqué)", 2)
	end
	local maitre: Instance? = nil
	if source then
		maitre = source:FindFirstChild(nom)
	else
		for _, service in { ReplicatedStorage, ServerStorage } :: { Instance } do
			local assets = service:FindFirstChild("Assets")
			local trouve = assets and assets:FindFirstChild(nom)
			if trouve then
				maitre = trouve
				break
			end
		end
	end
	if maitre == nil or not maitre:IsA("Model") then
		error(`Preparer.Dupliquer : Model « {nom} » introuvable dans Assets`, 2)
	end
	local copie = (maitre :: Model):Clone()
	copie:PivotTo(cframe)
	copie.Parent = parent or Workspace
	return copie
end

return Preparer
