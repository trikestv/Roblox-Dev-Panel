--!strict
-- TestModele3D : test réel du kit Modele3D (ReplicatedStorage.Kit.Modele3D). Chunk à passer tel quel à
-- execute_luau (MCP Studio).
--
-- datamodel_type (lancer les deux pour tout couvrir) :
--   · "Edit" — conseillé : Preparer complet (CollisionFidelity et CollisionPrecision modifiables seulement en
--     Edit, niveau plugin), Rapport, EditableMesh (CreerEditableMesh, Construire), PoserAncre, SuivreAncres (le
--     test écrit la Source de ModuleScripts de données, capacité plugin).
--   · "Server" pendant un playtest (start_stop_play) : Preparer en jeu (CollisionFidelity ignorée et signalée,
--     illisible pour Rapport), PoserAncre ; Construire et SuivreAncres doivent y être refusés (vérifié).
--   · "Client" (playtest) : Configurer refusé (vérifié), Construire, Dupliquer avec source ; SuivreAncres
--     « ignoré » si la Source d'un ModuleScript n'y est pas modifiable.
-- Prérequis : ReplicatedStorage.Kit.Modele3D dans la place (copie du kit synchronisée par Script Sync).
-- Isolation : kit chargé depuis un clone ; tout est créé sous Workspace._TestsKits_Modele3D (Archivable = false,
-- objets en l'air vers (0, 60, -70)), détruit à la fin même en cas d'échec. Dossier à part, pas sous le
-- _TestsKits partagé des autres tests : l'option Dossier de Configurer désigne un enfant direct de la Destination.
-- Rien d'existant n'est modifié : Destination « Workspace » avec Dossier = ce dossier, Dupliquer avec source = ce
-- dossier, tag CollectionService propre au test (le tag par défaut « Modele3D » n'est jamais posé). Durée : ~5 s.
-- Avertissements attendus dans la console (SuivreAncres) : « [Modele3D] CubeCasse : … » et « module de données
-- Absent introuvable … » (cas de repli testés exprès).
-- Résultat : « TestModele3D : <ok>/<total> OK » (+ ignorés) puis une ligne « - <nom> : <message> » par échec.
--
-- Capture (screen_capture), en Edit : mettre GARDER_CUBE = true, lancer, capturer avec la vue renvoyée
-- (position caméra + point visé : de 3/4 avant-droit, au-dessus), puis relancer avec false (nettoyage).
-- Attendu : deux cubes à faces plates côte à côte, 2 studs (à gauche de l'image, plus proche) et 4 studs
-- (Echelle 2, à droite), posés par leur base à la même hauteur. Faces visibles : dessus BLANC, face avant (-Z)
-- JAUNE, face droite (+X) ROUGE ; arêtes nettes (ombrage plat), aucun trou. Si l'on voit du vert, du bleu ou du
-- gris foncé à la place, l'ordre des sommets (winding) est inversé : on regarde l'intérieur des faces arrière.

local CollectionService = game:GetService("CollectionService")
local HttpService = game:GetService("HttpService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

-- true : garde les deux cubes construits pour screen_capture (relancer avec false pour nettoyer).
local GARDER_CUBE = false

local NOM_DOSSIER = "_TestsKits_Modele3D" -- enfant direct de Workspace (option Dossier de Configurer)
local TAG_TEST = "_TestsKits_Modele3D" -- jamais le tag par défaut : un SuivreAncres du jeu l'écouterait
local ORIGINE = Vector3.new(0, 60, -70)

type ModuleModele3D = typeof(require(ReplicatedStorage.Kit.Modele3D))
type Cas = { nom: string, fn: () -> () }

-- IsRunning et non IsEdit : IsEdit exige une capacité plugin (Studio 0.745).
local enEdit = not RunService:IsRunning()
local estServeur = not enEdit and RunService:IsServer()
local estClient = not enEdit and RunService:IsClient()
local contexte = if enEdit then "Edit" elseif estServeur then "Server" else "Client"

-- Comportement de Studio sur CollisionFidelity, sondé ici plutôt que supposé : depuis la mise à jour du
-- 2026-11-05, elle est lisible en jeu et son écriture par script est sans effet (aucune erreur), même en Edit.
local fideliteLisible, fideliteEcrivable = false, false
do
	local sonde = Instance.new("MeshPart")
	fideliteLisible = pcall(function()
		local _ = sonde.CollisionFidelity
	end)
	if fideliteLisible then
		pcall(function()
			sonde.CollisionFidelity = Enum.CollisionFidelity.Hull
		end)
		fideliteEcrivable = sonde.CollisionFidelity == Enum.CollisionFidelity.Hull
	end
	sonde:Destroy()
end

local dossierKit = ReplicatedStorage:FindFirstChild("Kit")
local sourceModele3D = if dossierKit then dossierKit:FindFirstChild("Modele3D") else nil
local moduleSource: ModuleScript
if sourceModele3D and sourceModele3D:IsA("ModuleScript") then
	moduleSource = sourceModele3D
else
	return "TestModele3D : 0/1 OK\n- prérequis : ReplicatedStorage.Kit.Modele3D introuvable (copier kit/Modele3D)"
end

-- Clone : contourne le cache de require d'execute_luau (le cache d'EditableMesh du kit est donc neuf aussi).
local clone = moduleSource:Clone()
local charge, chargement = pcall(require, clone)
if not charge then
	clone:Destroy()
	return `TestModele3D : 0/1 OK\n- require : {tostring(chargement)}`
end
local M: ModuleModele3D = chargement
local Preparer = M.Preparer
local Rapport = M.Rapport
local Mesh = M.MeshDepuisDonnees

local ancien = Workspace:FindFirstChild(NOM_DOSSIER)
if ancien then
	ancien:Destroy() -- reste d'une passe GARDER_CUBE
end
-- Instance et non Folder : les options du kit (Parent, Dossier) attendent Instance? exactement (propriétés de table
-- invariantes pour le vérificateur).
local dossier: Instance = Instance.new("Folder")
dossier.Name = NOM_DOSSIER
dossier.Archivable = false -- jamais sauvegardé avec la place
dossier.Parent = Workspace

local V = Vector3.new

-- ===== Données de maillage écrites à la main (format DonneesMaillage v1 de exporter_luau.py) =====

-- Cube de 2 studs : 8 sommets centrés sur la boîte, 12 triangles anti-horaires vus de l'extérieur (face
-- avant), une couleur par triangle (modeCouleurs « face »), base au sol : pivot (0, -1, 0) depuis le centre.
-- positions : f32 x3 little-endian, sommets (±1, ±1, ±1) dans l'ordre (-1,-1,-1), (1,-1,-1), (1,1,-1),
-- (-1,1,-1), (-1,-1,1), (1,-1,1), (1,1,1), (-1,1,1). indices : u16 x3, deux triangles par face dans l'ordre
-- +X, -X, +Y, -Y, +Z, -Z. couleurs : u8 RGB par triangle, même ordre que COULEURS_FACES.
local POSITIONS_CUBE = "AACAvwAAgL8AAIC/AACAPwAAgL8AAIC/AACAPwAAgD8AAIC/AACAvwAAgD8AAIC/"
	.. "AACAvwAAgL8AAIA/AACAPwAAgL8AAIA/AACAPwAAgD8AAIA/AACAvwAAgD8AAIA/"
local INDICES_CUBE = "AQACAAYAAQAGAAUAAAAEAAcAAAAHAAMAAwAHAAYAAwAGAAIAAAABAAUAAAAFAAQABAAFAAYABAAGAAcAAAADAAIAAAACAAEA"
local COULEURS_CUBE = "3Dw83Dw8PMhaPMha8PDw8PDwKCgoKCgoPG7mPG7m8Mgo8Mgo"

local COULEURS_FACES: { [string]: Color3 } = {
	["+X"] = Color3.fromRGB(220, 60, 60), -- rouge
	["-X"] = Color3.fromRGB(60, 200, 90), -- vert
	["+Y"] = Color3.fromRGB(240, 240, 240), -- blanc
	["-Y"] = Color3.fromRGB(40, 40, 40), -- gris foncé
	["+Z"] = Color3.fromRGB(60, 110, 230), -- bleu (arrière)
	["-Z"] = Color3.fromRGB(240, 200, 40), -- jaune (avant)
}

local CUBE = table.freeze({
	version = 1,
	nom = "CubeTest",
	nbSommets = 8,
	nbTriangles = 12,
	taille = Vector3.new(2, 2, 2),
	pivot = Vector3.new(0, -1, 0),
	ombrage = "plat",
	modeCouleurs = "face",
	positions = POSITIONS_CUBE,
	indices = INDICES_CUBE,
	couleurs = COULEURS_CUBE,
})

-- Même cube en ModuleScript, tel qu'exporter_luau.py l'écrit (SuivreAncres retrouve le module par son nom).
local SOURCE_CUBE = table.concat({
	"--!strict",
	"return {",
	"\tversion = 1,",
	'\tnom = "CubeTest",',
	"\tnbSommets = 8,",
	"\tnbTriangles = 12,",
	"\ttaille = Vector3.new(2.0000, 2.0000, 2.0000),",
	"\tpivot = Vector3.new(0.0000, -1.0000, 0.0000),",
	'\tombrage = "plat",',
	'\tmodeCouleurs = "face",',
	`\tpositions = "{POSITIONS_CUBE}",`,
	`\tindices = "{INDICES_CUBE}",`,
	`\tcouleurs = "{COULEURS_CUBE}",`,
	"}",
	"",
}, "\n")

-- ===== Assertions =====

local function egal(obtenu: any, attendu: any, quoi: string)
	if obtenu ~= attendu then
		error(`{quoi} : attendu {tostring(attendu)}, obtenu {tostring(obtenu)}`, 0)
	end
end

local function vrai(condition: any, quoi: string)
	if not condition then
		error(`{quoi} : condition fausse`, 0)
	end
end

local function proche(obtenu: number, attendu: number, tolerance: number, quoi: string)
	if math.abs(obtenu - attendu) > tolerance then
		error(`{quoi} : attendu {attendu} (± {tolerance}), obtenu {obtenu}`, 0)
	end
end

local function procheV(obtenu: Vector3, attendu: Vector3, tolerance: number, quoi: string)
	if (obtenu - attendu).Magnitude > tolerance then
		error(`{quoi} : attendu {attendu} (± {tolerance}), obtenu {obtenu}`, 0)
	end
end

local function procheCouleur(obtenue: Color3, attendue: Color3, quoi: string)
	local ecart =
		math.max(math.abs(obtenue.R - attendue.R), math.abs(obtenue.G - attendue.G), math.abs(obtenue.B - attendue.B))
	if ecart > 1.5 / 255 then
		error(`{quoi} : attendu {attendue:ToHex()}, obtenu {obtenue:ToHex()}`, 0)
	end
end

-- La fonction doit lever une erreur, dont le message contient `motif` (texte brut) s'il est donné.
local function echoue(quoi: string, motif: string?, fonction: () -> ())
	-- Fonction anonyme : pcall(fonction) n'aurait qu'une valeur pour le vérificateur (fonction : () -> ()).
	local ok, erreur = pcall(function()
		fonction()
	end)
	if ok then
		error(`{quoi} : une erreur était attendue`, 0)
	end
	if motif and string.find(tostring(erreur), motif, 1, true) == nil then
		error(`{quoi} : erreur sans « {motif} » : {tostring(erreur)}`, 0)
	end
end

-- Au moins une ligne de `lignes` contient `motif` (texte brut).
local function contient(lignes: { string }, motif: string, quoi: string)
	for _, ligne in lignes do
		if string.find(ligne, motif, 1, true) then
			return
		end
	end
	error(`{quoi} : aucune ligne avec « {motif} » dans [{table.concat(lignes, " | ")}]`, 0)
end

-- Test non applicable dans ce contexte : ni réussi ni échoué, signalé dans le résumé.
local function ignorer(raison: string)
	error({ ignore = raison }, 0)
end

-- Attend (frames) que la condition soit vraie, au plus `duree` secondes. Signaux différés compris.
local function attendreQue(duree: number, condition: () -> boolean): boolean
	local debut = os.clock()
	while not condition() do
		if os.clock() - debut > duree then
			return false
		end
		task.wait()
	end
	return true
end

-- ===== Modèles de test =====

local function partie(mesh: boolean, nom: string, taille: Vector3, centre: Vector3, mat: Enum.Material): BasePart
	local p: BasePart = if mesh then Instance.new("MeshPart") else Instance.new("Part")
	p.Name = nom
	p.Size = taille
	p.CFrame = CFrame.new(centre)
	p.Anchored = false
	p.Material = mat
	return p
end

-- Caisse connue : boîte 4,2 x 4 x 4,2 studs, base au sol en `base`, 4 parts (2 Part Wood, 2 MeshPart Metal),
-- non ancrées, sans PrimaryPart. extras : un Script (désactivé) et un Decal sous le Corps.
-- Construite hors Workspace puis parentée : aucun pas de physique avant Configurer (aucune attente).
local function caisse(nom: string, base: Vector3, extras: boolean): Model
	local modele = Instance.new("Model")
	modele.Name = nom
	local corps = partie(false, "Corps", V(4, 3, 4), base + V(0, 2, 0), Enum.Material.Wood)
	corps.Parent = modele
	partie(false, "Couvercle", V(4.2, 0.5, 4.2), base + V(0, 3.75, 0), Enum.Material.Wood).Parent = modele
	partie(true, "Pied1", V(1, 0.5, 1), base + V(1.5, 0.25, 1.5), Enum.Material.Metal).Parent = modele
	partie(true, "Pied2", V(1, 0.5, 1), base + V(-1.5, 0.25, -1.5), Enum.Material.Metal).Parent = modele
	if extras then
		local scriptTest = Instance.new("Script")
		scriptTest.Name = "ScriptTest"
		scriptTest.Enabled = false
		scriptTest.Parent = corps
		Instance.new("Decal").Parent = corps
	end
	modele.Parent = dossier
	return modele
end

local function partiesDe(modele: Instance): { BasePart }
	local liste: { BasePart } = {}
	for _, d in modele:GetDescendants() do
		if d:IsA("BasePart") then
			table.insert(liste, d :: BasePart)
		end
	end
	return liste
end

local function meshParts(modele: Instance): { MeshPart }
	local liste: { MeshPart } = {}
	for _, d in modele:GetDescendants() do
		if d:IsA("MeshPart") then
			table.insert(liste, d :: MeshPart)
		end
	end
	return liste
end

-- Remet tout ancré (Dynamique en playtest : rien ne tombe pendant les attentes suivantes).
local function ancrer(modele: Instance)
	for _, p in partiesDe(modele) do
		p.Anchored = true
	end
end

type Profil = { ancre: boolean, collision: boolean, toucher: boolean, requete: boolean, fidelite: string }

-- Profils attendus, écrits ici indépendamment de Preparer.PROFILS (performance-optimization/improve.md).
local PROFILS: { [string]: Profil } = {
	Decor = { ancre = true, collision = false, toucher = false, requete = false, fidelite = "Box" },
	Obstacle = { ancre = true, collision = true, toucher = false, requete = true, fidelite = "Hull" },
	Interactif = { ancre = true, collision = true, toucher = true, requete = true, fidelite = "Default" },
	Dynamique = { ancre = false, collision = true, toucher = true, requete = true, fidelite = "Hull" },
}

local function verifierProfil(modele: Model, profil: Profil, quoi: string)
	for _, p in partiesDe(modele) do
		egal(p.Anchored, profil.ancre, `{quoi} : {p.Name}.Anchored`)
		egal(p.CanCollide, profil.collision, `{quoi} : {p.Name}.CanCollide`)
		egal(p.CanTouch, profil.toucher, `{quoi} : {p.Name}.CanTouch`)
		egal(p.CanQuery, profil.requete, `{quoi} : {p.Name}.CanQuery`)
	end
	if enEdit and fideliteEcrivable then
		for _, mp in meshParts(modele) do
			egal(mp.CollisionFidelity.Name, profil.fidelite, `{quoi} : {mp.Name}.CollisionFidelity`)
		end
	end
end

-- Préparation refusée côté client : chaque cas Preparer le vérifie puis s'arrête.
local function exigerPreparation()
	if estClient then
		local essai = caisse("CaisseClient", ORIGINE, false)
		echoue("Configurer côté client", "pas sur le client", function()
			Preparer.Configurer(essai, { Categorie = "Decor" })
		end)
		essai:Destroy()
		ignorer("Client : Configurer refusé comme prévu (relancer en Edit ou Server)")
	end
end

-- Modifications attendues sur CollisionFidelity selon le contexte (écriture possible seulement en Edit, et
-- seulement si cette version de Studio l'applique : sinon le kit doit la signaler non appliquée).
local function verifierCollisions(modifications: { string }, fidelite: string, quoi: string)
	-- Écriture sans effet mais cible Box : les MeshPart sans mesh du test sont déjà en Box, rien n'est à signaler.
	if enEdit and (fideliteEcrivable or fidelite == "Box") then
		contient(modifications, `CollisionFidelity {fidelite}`, quoi)
	else
		contient(modifications, "non appliquée sur 2 part(s)", quoi)
	end
end

-- Face du cube d'après le centre d'un triangle : composante dominante (« +X », « -Y »…).
local function axeDe(v: Vector3): string
	local ax, ay, az = math.abs(v.X), math.abs(v.Y), math.abs(v.Z)
	if ax >= ay and ax >= az then
		return if v.X > 0 then "+X" else "-X"
	elseif ay >= az then
		return if v.Y > 0 then "+Y" else "-Y"
	end
	return if v.Z > 0 then "+Z" else "-Z"
end

-- ===== Cas de test =====

local cas: { Cas } = {}
local function ajouter(nom: string, fn: () -> ())
	table.insert(cas, { nom = nom, fn = fn })
end

ajouter("Rapport.Analyser : chiffres d'un modèle connu", function()
	local modele = caisse("Caisse", ORIGINE, true)
	if enEdit then
		-- Collisions et rendu coûteux posés exprès (écriture possible seulement en Edit).
		local pied1 = modele:FindFirstChild("Pied1") :: MeshPart
		local pied2 = modele:FindFirstChild("Pied2") :: MeshPart
		pied1.CollisionFidelity = Enum.CollisionFidelity.PreciseConvexDecomposition
		pied2.RenderFidelity = Enum.RenderFidelity.Precise
	end
	local r = Rapport.Analyser(modele)
	egal(r.Nom, "Caisse", "Nom")
	egal(r.Classe, "Model", "Classe")
	egal(r.Chemin, modele:GetFullName(), "Chemin")
	egal(r.Parts, 4, "Parts")
	egal(r.MeshParts, 2, "MeshParts")
	egal(r.Unions, 0, "Unions")
	egal(r.MeshesUniques, 0, "MeshesUniques (MeshPart sans mesh)")
	egal(r.TrianglesComptes, false, "TrianglesComptes")
	proche(r.Taille.X, 4.2, 1e-6, "Taille.X")
	proche(r.Taille.Y, 4, 1e-6, "Taille.Y")
	proche(r.Taille.Z, 4.2, 1e-6, "Taille.Z")
	proche(r.TailleMetres.X, 1.18, 1e-6, "TailleMetres.X (4,2 x 0,28)")
	proche(r.TailleMetres.Y, 1.12, 1e-6, "TailleMetres.Y (4 x 0,28)")
	proche(r.HauteurPersonnages, 0.8, 1e-6, "HauteurPersonnages (4 / 5)")
	egal(r.Materiaux.Wood, 2, "Materiaux.Wood")
	egal(r.Materiaux.Metal, 2, "Materiaux.Metal")
	egal(r.Decals, 1, "Decals")
	egal(r.SurfaceAppearances, 0, "SurfaceAppearances")
	egal(r.MeshesTextures, 0, "MeshesTextures")
	egal(r.PrimaryPart, nil, "PrimaryPart")
	egal(r.SansPrimaryPart, true, "SansPrimaryPart")
	egal(r.NonAncrees, 4, "NonAncrees")
	egal(#r.ExemplesNonAncrees, 4, "ExemplesNonAncrees")
	egal(#r.Scripts, 1, "Scripts")
	vrai(string.find(r.Scripts[1], "ScriptTest", 1, true), "Scripts : chemin du script")
	egal(r.CollisionsLisibles, fideliteLisible, `CollisionsLisibles ({contexte})`)
	contient(r.Avertissements, "non ancrée", "avertissement d'ancrage")
	contient(r.Avertissements, "Pas de PrimaryPart", "avertissement PrimaryPart")
	contient(r.Avertissements, "Scripts présents", "avertissement scripts")
	if enEdit then
		-- Sans écriture possible, Pied1 reste en Box : aucune collision coûteuse à détecter.
		egal(#r.CollisionsCouteuses, if fideliteEcrivable then 1 else 0, "CollisionsCouteuses")
		if fideliteEcrivable then
			contient(r.CollisionsCouteuses, "Pied1 (PreciseConvexDecomposition)", "collision coûteuse")
		end
		egal(r.RenduPrecis, 1, "RenduPrecis")
	elseif not fideliteLisible then
		contient(r.Avertissements, "illisible", "avertissement CollisionFidelity en jeu")
	end
	vrai(#HttpService:JSONEncode(r) > 100, "rapport encodable en JSON")
	local texte = Rapport.Texte(r)
	vrai(string.find(texte, "Parts : 4 (MeshParts 2", 1, true), "Texte : ligne Parts")
	vrai(string.find(texte, "Metal x2, Wood x2", 1, true), "Texte : matériaux triés")
	-- Part seule et Folder (boîte alignée sur le monde des parts).
	local seule = Rapport.Analyser(modele:FindFirstChild("Corps") :: BasePart)
	egal(seule.Parts, 1, "Part seule : Parts")
	proche(seule.Taille.Y, 3, 1e-6, "Part seule : Taille.Y")
	local tas = Instance.new("Folder")
	tas.Name = "Tas"
	tas.Parent = dossier
	partie(false, "A", V(1, 1, 1), ORIGINE + V(20, 0.5, 0), Enum.Material.Plastic).Parent = tas
	partie(false, "B", V(1, 1, 1), ORIGINE + V(23, 0.5, 0), Enum.Material.Plastic).Parent = tas
	ancrer(tas)
	local rTas = Rapport.Analyser(tas)
	proche(rTas.Taille.X, 4, 1e-6, "Folder : Taille.X (boîte des parts)")
	contient(rTas.Avertissements, "boîte alignée sur le monde", "Folder : note de boîte")
	modele:Destroy()
	tas:Destroy()
end)

ajouter("Preparer.Configurer Decor : regroupement, flags, pivot à la base, rangement", function()
	exigerPreparation()
	local modele = caisse("Caisse", ORIGINE, true)
	local r = Preparer.Configurer(modele, {
		Categorie = "Decor",
		Nom = "CaisseDecor",
		RetirerScripts = true,
		Ombre = false,
		Tag = TAG_TEST,
		Destination = "Workspace",
		Dossier = NOM_DOSSIER,
	})
	egal(r.Modele, modele, "même Model")
	egal(modele.Name, "CaisseDecor", "renommé")
	egal(modele.Parent, dossier, "rangé dans le dossier du test (Destination Workspace, Dossier)")
	egal(r.Chemin, modele:GetFullName(), "Chemin")
	verifierProfil(modele, PROFILS.Decor, "Decor")
	for _, p in partiesDe(modele) do
		egal(p.CastShadow, false, `{p.Name}.CastShadow (Ombre = false)`)
	end
	for _, mp in meshParts(modele) do
		egal(mp.RenderFidelity, Enum.RenderFidelity.Automatic, `{mp.Name}.RenderFidelity`)
	end
	egal(modele:FindFirstChild("ScriptTest", true), nil, "script retiré")
	vrai(modele:FindFirstChildWhichIsA("Decal", true), "Decal conservé")
	vrai(modele:HasTag(TAG_TEST), "tag posé")
	-- PrimaryPart = la plus volumineuse ; pivot = bas de la boîte, centré en X/Z, sans rotation.
	local corps = modele:FindFirstChild("Corps") :: BasePart
	egal(modele.PrimaryPart, corps, "PrimaryPart")
	procheV(modele:GetPivot().Position, ORIGINE, 1e-4, "pivot à la base")
	procheV(modele:GetPivot().LookVector, V(0, 0, -1), 1e-5, "pivot sans rotation")
	procheV(corps.PivotOffset.Position, V(0, -2, 0), 1e-4, "PivotOffset de la PrimaryPart")
	contient(r.Modifications, "1 script(s) détruit(s)", "modifications : scripts")
	contient(r.Modifications, "Anchored=true, CanCollide=false", "modifications : flags")
	contient(r.Modifications, "PrimaryPart Corps, pivot Base", "modifications : pivot")
	contient(r.Modifications, `tag {TAG_TEST}`, "modifications : tag")
	contient(r.Modifications, "rangé dans", "modifications : rangement")
	verifierCollisions(r.Modifications, "Box", "modifications : collisions")
	egal(r.Rapport.NonAncrees, 0, "rapport : NonAncrees")
	egal(#r.Rapport.Scripts, 0, "rapport : Scripts")
	egal(r.Rapport.PrimaryPart, "Corps", "rapport : PrimaryPart")
	egal(#r.Rapport.CollisionsCouteuses, 0, "rapport : aucune collision coûteuse")
	-- Position : PivotTo après préparation.
	local ailleurs = CFrame.new(ORIGINE + V(0, 0, -12)) * CFrame.Angles(0, math.rad(30), 0)
	local aPlacer = caisse("CaissePlacee", ORIGINE, false)
	local placee = Preparer.Configurer(aPlacer, { Categorie = "Decor", Position = ailleurs })
	procheV(placee.Modele:GetPivot().Position, ailleurs.Position, 1e-4, "Position : pivot placé")
	contient(placee.Modifications, "placé (PivotTo)", "modifications : placement")
	modele:Destroy()
	placee.Modele:Destroy()
end)

ajouter("Preparer.Configurer : collisions par catégorie, soudures, options", function()
	exigerPreparation()
	for i, categorie in { "Obstacle", "Interactif", "Dynamique" } do
		local modele = caisse(`Caisse{categorie}`, ORIGINE + V(8 * i, 0, 0), false)
		local r = Preparer.Configurer(modele, { Categorie = categorie :: any })
		local profil = PROFILS[categorie]
		verifierProfil(modele, profil, categorie)
		verifierCollisions(r.Modifications, profil.fidelite, categorie)
		local soudures = 0
		for _, d in modele:GetDescendants() do
			if d:IsA("WeldConstraint") then
				soudures += 1
				egal((d :: WeldConstraint).Part0, modele.PrimaryPart, `{categorie} : Part0 de {d:GetFullName()}`)
				egal(d.Name, "Soudure_Kit", `{categorie} : nom de la soudure`)
			end
		end
		egal(soudures, if categorie == "Dynamique" then 3 else 0, `{categorie} : WeldConstraint`)
		if categorie == "Dynamique" then
			-- Deuxième passe : pas de soudure en double.
			Preparer.Configurer(modele, { Categorie = "Dynamique" })
			local apres = 0
			for _, d in modele:GetDescendants() do
				if d:IsA("WeldConstraint") then
					apres += 1
				end
			end
			egal(apres, 3, "Dynamique : soudures après une 2e passe")
		end
		ancrer(modele)
		modele:Destroy()
	end
	-- Options : Concave, Ancrer forcé, Souder = false, Collision imposée, Tunable + précision (Edit).
	local concave = Preparer.Configurer(caisse("Concave", ORIGINE, false), { Categorie = "Obstacle", Concave = true })
	verifierCollisions(concave.Modifications, "Default", "Obstacle Concave")
	local fixe = caisse("DynamiqueFixe", ORIGINE, false)
	Preparer.Configurer(fixe, { Categorie = "Dynamique", Ancrer = true, Souder = false })
	for _, p in partiesDe(fixe) do
		egal(p.Anchored, true, `Ancrer = true : {p.Name}`)
	end
	egal(fixe:FindFirstChildWhichIsA("WeldConstraint", true), nil, "Souder = false")
	local fine = caisse("Fine", ORIGINE, false)
	local options = { Categorie = "Interactif", Collision = Enum.CollisionFidelity.Tunable, PrecisionCollision = 0.4 }
	local rFine = Preparer.Configurer(fine, options :: any)
	verifierCollisions(rFine.Modifications, "Tunable", "Tunable")
	if enEdit then
		for _, mp in meshParts(fine) do
			proche(mp.CollisionPrecision, 0.4, 1e-3, `{mp.Name}.CollisionPrecision`)
		end
	end
	concave.Modele:Destroy()
	fixe:Destroy()
	fine:Destroy()
end)

ajouter("Preparer.Configurer : Part seule, Folder, pivots, erreurs", function()
	exigerPreparation()
	-- Part seule : regroupée dans un nouveau Model, au même endroit.
	local rocher = partie(true, "Rocher", V(3, 2, 3), ORIGINE + V(0, 1, 10), Enum.Material.Slate)
	rocher.Parent = dossier
	local r = Preparer.Configurer(rocher, { Categorie = "Obstacle", Pivot = "Centre" })
	vrai(r.Modele:IsA("Model"), "Model créé")
	egal(r.Modele.Name, "Rocher", "nom repris de la part")
	egal(r.Modele.Parent, dossier, "Model à la place de la part")
	egal(rocher.Parent, r.Modele, "part dans le Model")
	contient(r.Modifications, "regroupée dans un nouveau Model", "modifications : regroupement")
	procheV(r.Modele:GetPivot().Position, ORIGINE + V(0, 1, 10), 1e-4, "pivot Centre")
	-- Folder : remplacé par un Model qui reprend son contenu.
	local tas = Instance.new("Folder")
	tas.Name = "Tas"
	tas.Parent = dossier
	partie(false, "A", V(1, 1, 1), ORIGINE + V(6, 0.5, 10), Enum.Material.Plastic).Parent = tas
	partie(false, "B", V(1, 1, 1), ORIGINE + V(8, 0.5, 10), Enum.Material.Plastic).Parent = tas
	local rTas = Preparer.Configurer(tas, { Categorie = "Decor" })
	egal(tas.Parent, nil, "Folder détruit")
	egal(rTas.Modele.Name, "Tas", "Model nommé comme le Folder")
	egal(#partiesDe(rTas.Modele), 2, "parts reprises")
	contient(rTas.Modifications, "remplacé par un Model", "modifications : Folder")
	procheV(rTas.Modele:GetPivot().Position, ORIGINE + V(7, 0, 10), 1e-4, "pivot Base du tas")
	-- Pivot Conserver et PartiePrincipale imposée.
	local garde = caisse("PivotGarde", ORIGINE, false)
	local pivotVoulu = CFrame.new(ORIGINE + V(1, 2, 3))
	garde.WorldPivot = pivotVoulu
	local optionsGarde = { Categorie = "Decor", Pivot = "Conserver", PartiePrincipale = "Couvercle" }
	local rGarde = Preparer.Configurer(garde, optionsGarde :: any)
	egal(garde.PrimaryPart, garde:FindFirstChild("Couvercle"), "PartiePrincipale")
	procheV(garde:GetPivot().Position, pivotVoulu.Position, 1e-4, "pivot conservé")
	contient(rGarde.Modifications, "PrimaryPart Couvercle, pivot Conserver", "modifications : pivot conservé")
	-- Erreurs explicites.
	echoue("PartiePrincipale absente", "introuvable", function()
		local sansPrincipale = caisse("SansPrincipale", ORIGINE, false)
		Preparer.Configurer(sansPrincipale, { Categorie = "Decor", PartiePrincipale = "Absente" })
	end)
	echoue("Categorie inconnue", "Categorie inconnue", function()
		Preparer.Configurer(caisse("MauvaiseCategorie", ORIGINE, false), { Categorie = "Mauvaise" :: any })
	end)
	echoue("Destination inconnue", "Destination inconnue", function()
		local options = { Categorie = "Decor", Destination = "Lune" }
		Preparer.Configurer(caisse("MauvaiseDestination", ORIGINE, false), options :: any)
	end)
	echoue("Model sans part", "aucune BasePart", function()
		local vide = Instance.new("Model")
		vide.Parent = dossier
		Preparer.Configurer(vide, { Categorie = "Decor" })
	end)
	-- Homonyme dans la destination : erreur, puis Remplacer = true le détruit.
	local premier = caisse("Doublon", ORIGINE, false)
	ancrer(premier)
	local source = Instance.new("Folder")
	source.Name = "Source"
	source.Parent = dossier
	local second = caisse("Doublon", ORIGINE, false)
	second.Parent = source
	local versDossier = { Categorie = "Decor", Destination = "Workspace", Dossier = NOM_DOSSIER }
	echoue("homonyme sans Remplacer", "existe déjà", function()
		Preparer.Configurer(second, versDossier :: any)
	end)
	local remplace = { Categorie = "Decor", Destination = "Workspace", Dossier = NOM_DOSSIER, Remplacer = true }
	local rRemplace = Preparer.Configurer(second, remplace :: any)
	egal(premier.Parent, nil, "homonyme détruit")
	egal(second.Parent, dossier, "nouveau rangé")
	contient(rRemplace.Modifications, "ancien Doublon remplacé", "modifications : remplacement")
	-- Nettoyage des restes des cas d'erreur (Configurer a pu les modifier avant l'erreur).
	for _, enfant in dossier:GetChildren() do
		enfant:Destroy()
	end
end)

ajouter("Preparer.Dupliquer : copie posée au CFrame demandé", function()
	local maitre = caisse("Maitre", ORIGINE + V(0, 0, 20), false)
	if estClient then
		ancrer(maitre)
		echoue("Dupliquer client sans source", "côté client", function()
			Preparer.Dupliquer("Maitre", CFrame.identity)
		end)
	else
		Preparer.Configurer(maitre, { Categorie = "Decor" })
	end
	local pivotMaitre = maitre:GetPivot()
	local cible = CFrame.new(ORIGINE + V(8, 0, 20)) * CFrame.Angles(0, math.rad(45), 0)
	local copie = Preparer.Dupliquer("Maitre", cible, dossier, dossier)
	vrai(copie ~= maitre, "nouvelle instance")
	egal(copie.Parent, dossier, "parent")
	egal(#partiesDe(copie), 4, "parts copiées")
	procheV(copie:GetPivot().Position, cible.Position, 1e-4, "pivot de la copie")
	procheV(copie:GetPivot().LookVector, cible.LookVector, 1e-4, "orientation de la copie")
	procheV(maitre:GetPivot().Position, pivotMaitre.Position, 1e-4, "maître inchangé")
	for _, p in partiesDe(copie) do
		egal(p.Anchored, true, `copie : {p.Name}.Anchored`)
	end
	echoue("nom absent de la source", "introuvable", function()
		Preparer.Dupliquer("Inexistant", cible, dossier, dossier)
	end)
	if not estClient then
		-- Sans source : cherche ReplicatedStorage.Assets puis ServerStorage.Assets (lecture seule ici).
		echoue("nom absent des Assets", "introuvable", function()
			Preparer.Dupliquer("_TestsKits_ModeleAbsent", cible)
		end)
	end
	copie:Destroy()
	maitre:Destroy()
end)

ajouter("MeshDepuisDonnees.Valider / Infos : format DonneesMaillage", function()
	local d, raison = Mesh.Valider(CUBE)
	vrai(d ~= nil, `cube valide ({raison})`)
	egal(raison, nil, "aucune raison pour un cube valide")
	local infos = Mesh.Infos(CUBE)
	egal(infos.nom, "CubeTest", "Infos.nom")
	egal(infos.nbSommets, 8, "Infos.nbSommets")
	egal(infos.nbTriangles, 12, "Infos.nbTriangles")
	procheV(infos.taille, V(2, 2, 2), 0, "Infos.taille")
	egal(table.concat(infos.champs, ","), "positions,indices,couleurs", "Infos.champs")
	egal(Mesh.VERSION, 1, "VERSION")
	egal(Mesh.TAG, "Modele3D", "tag par défaut")
	local function invalide(motif: string, modifier: (t: any) -> ())
		local t = table.clone(CUBE) :: any
		modifier(t)
		local resultat, cause = Mesh.Valider(t)
		egal(resultat, nil, `données « {motif} » refusées`)
		vrai(cause and string.find(cause, motif, 1, true), `raison « {motif} » (obtenu : {cause})`)
	end
	invalide("version 2", function(t: any)
		t.version = 2
	end)
	invalide("nom manquant", function(t: any)
		t.nom = ""
	end)
	invalide("nbSommets", function(t: any)
		t.nbSommets = 2
	end)
	invalide("nbTriangles", function(t: any)
		t.nbTriangles = 1.5
	end)
	invalide("Vector3", function(t: any)
		t.taille = { 2, 2, 2 }
	end)
	invalide("base64", function(t: any)
		t.indices = nil
	end)
	invalide("modeCouleurs", function(t: any)
		t.modeCouleurs = "sommet"
	end)
	invalide("ombrage", function(t: any)
		t.ombrage = "doux"
	end)
	local rien, causeRien = Mesh.Valider("cube")
	egal(rien, nil, "chaîne refusée")
	egal(causeRien, "table attendue", "raison pour une chaîne")
	echoue("Infos de données invalides", "données invalides", function()
		Mesh.Infos({ version = 2 } :: any)
	end)
end)

ajouter("MeshDepuisDonnees.CreerEditableMesh : sommets, faces, winding, normales, couleurs", function()
	local em, raison = Mesh.CreerEditableMesh(CUBE)
	if em == nil then
		if not enEdit and raison and string.find(raison, "refusé", 1, true) then
			ignorer(`{contexte} : {raison}`)
		end
		error(`EditableMesh non créé : {raison}`, 0)
	end
	local mesh = em :: EditableMesh
	local ok, erreur = pcall(function()
		egal(#mesh:GetVertices(), 8, "sommets")
		local faces = mesh:GetFaces()
		egal(#faces, 12, "triangles")
		egal(#mesh:GetNormals(), 12, "normales (une par face, ombrage plat ; inutilisées retirées)")
		egal(#mesh:GetColors(), 6, "couleurs dédoublonnées")
		procheV(mesh:GetSize(), V(2, 2, 2), 1e-4, "GetSize")
		local vues: { [string]: number } = {}
		for _, face in faces do
			local sommets = mesh:GetFaceVertices(face)
			egal(#sommets, 3, "sommets par face")
			local p1, p2, p3 = mesh:GetPosition(sommets[1]), mesh:GetPosition(sommets[2]), mesh:GetPosition(sommets[3])
			local centre = (p1 + p2 + p3) / 3
			local axe = axeDe(centre)
			vues[axe] = (vues[axe] or 0) + 1
			-- Anti-horaire vu de l'extérieur = face avant [EditableMesh.yaml Winding].
			local geometrique = (p2 - p1):Cross(p3 - p1)
			vrai(geometrique:Dot(centre) > 0, `face {axe} : winding sortant`)
			local idsNormales = mesh:GetFaceNormals(face)
			local normale = mesh:GetNormal(idsNormales[1])
			if normale == nil then
				error(`face {axe} : normale absente`, 0)
			end
			vrai(normale:Dot(centre.Unit) > 0.5, `face {axe} : normale plate sortante ({normale})`)
			local couleur = mesh:GetColor(mesh:GetFaceColors(face)[1])
			if couleur == nil then
				error(`face {axe} : couleur absente`, 0)
			end
			procheCouleur(couleur, COULEURS_FACES[axe], `face {axe} : couleur`)
		end
		for axe in COULEURS_FACES do
			egal(vues[axe], 2, `triangles de la face {axe}`)
		end
	end)
	mesh:Destroy()
	if not ok then
		error(erreur, 0)
	end
	-- Données incohérentes : (nil, raison) sans erreur.
	local fausses = table.clone(CUBE) :: any
	fausses.positions = INDICES_CUBE -- 72 octets au lieu de 96
	local rien, cause = Mesh.CreerEditableMesh(fausses)
	egal(rien, nil, "positions de mauvaise longueur")
	vrai(cause and string.find(cause, "positions : 72 octets au lieu de 96", 1, true), `raison positions ({cause})`)
	local horsBornes = table.clone(CUBE) :: any
	horsBornes.nbTriangles = 1
	horsBornes.indices = "AAABAAkA" -- (0, 1, 9) : sommet 9 inexistant
	horsBornes.couleurs = nil
	horsBornes.modeCouleurs = nil
	local rien2, cause2 = Mesh.CreerEditableMesh(horsBornes)
	egal(rien2, nil, "indice hors bornes")
	vrai(cause2 and string.find(cause2, "indices : triangle 1 invalide", 1, true), `raison indices ({cause2})`)
	local degenere = table.clone(horsBornes)
	degenere.indices = "AAAAAAEA" -- (0, 0, 1) : triangle dégénéré
	local rien3 = Mesh.CreerEditableMesh(degenere)
	egal(rien3, nil, "triangle dégénéré refusé")
end)

ajouter("MeshDepuisDonnees.Construire : MeshPart, pivot, échelle, partage, libération", function()
	if estServeur then
		echoue("Construire côté serveur", "interdit côté serveur", function()
			Mesh.Construire(CUBE, { Parent = dossier })
		end)
		return
	end
	local base = ORIGINE + V(0, 0, -10)
	local mp, raison = Mesh.Construire(CUBE, { CFrame = CFrame.new(base), Parent = dossier, Apercu = true })
	if mp == nil then
		if estClient and raison and string.find(raison, "refusé", 1, true) then
			ignorer(`Client : {raison}`)
		end
		error(`Construire a échoué : {raison}`, 0)
	end
	egal(mp.Name, "CubeTest", "nom = nom des données")
	egal(mp.Parent, dossier, "parent")
	procheV(mp.Size, V(2, 2, 2), 1e-3, "Size = taille du mesh")
	procheV(mp:GetPivot().Position, base, 1e-4, "pivot (base) au CFrame demandé")
	procheV(mp.Position, base + V(0, 1, 0), 1e-4, "centre 1 stud au-dessus de la base")
	egal(mp.Anchored, true, "Anchored")
	egal(mp.CanCollide, false, "CanCollide")
	egal(mp.CanQuery, false, "CanQuery")
	egal(mp.CanTouch, false, "CanTouch")
	egal(mp.Material, Enum.Material.SmoothPlastic, "Material")
	egal(mp.Color, Color3.new(1, 1, 1), "Color blanc (couleurs de sommets)")
	egal(mp.DoubleSided, false, "DoubleSided")
	egal(mp.MeshContent.SourceType, Enum.ContentSourceType.Object, "MeshContent = EditableMesh")
	egal(mp:GetAttribute(Mesh.ATTRIBUT), "CubeTest", "attribut Maillage")
	egal(mp:GetAttribute(Mesh.ATTRIBUT_APERCU), true, "attribut d'aperçu")
	if enEdit then
		egal(mp.CollisionFidelity, Enum.CollisionFidelity.Box, "CollisionFidelity Box")
	end
	-- Échelle 2, même table de données : EditableMesh partagé.
	local grand = Mesh.Construire(CUBE, { Nom = "CubeGrand", Echelle = 2, CFrame = CFrame.new(base + V(4, 0, 0)) })
	if grand == nil then
		error("Construire (Echelle 2) a échoué", 0)
	end
	grand.Parent = dossier
	procheV(grand.Size, V(4, 4, 4), 1e-3, "Echelle 2 : Size")
	procheV(grand.Position, base + V(4, 2, 0), 1e-4, "Echelle 2 : pivot à la base")
	local aCote = CFrame.new(base + V(10, 0, 0))
	local separe = Mesh.Construire(CUBE, { Nom = "CubeSepare", Partager = false, CFrame = aCote, Parent = dossier })
	if separe == nil then
		error("Construire (Partager = false) a échoué", 0)
	end
	-- Rapport : 3 MeshParts pour 2 meshes uniques (partagé + séparé).
	local groupe = Instance.new("Model")
	groupe.Name = "Groupe"
	groupe.Parent = dossier
	local parents = { mp.Parent, grand.Parent, separe.Parent }
	mp.Parent, grand.Parent, separe.Parent = groupe, groupe, groupe
	local r = Rapport.Analyser(groupe)
	egal(r.MeshParts, 3, "rapport : MeshParts")
	egal(r.MeshesUniques, 2, "rapport : meshes uniques (EditableMesh partagé)")
	contient(r.Avertissements, "3 MeshParts pour 2 meshes uniques", "rapport : copies instanciées")
	mp.Parent, grand.Parent, separe.Parent = parents[1], parents[2], parents[3]
	-- CompterTriangles sur un mesh EditableMesh : 12 triangles, ou non compté (contenu non chargeable).
	local rCompte = Rapport.Analyser(separe, { CompterTriangles = true })
	vrai(rCompte.Triangles == 12 or rCompte.MeshesNonComptes == 1, `triangles comptés : {rCompte.Triangles}`)
	-- NettoyerApercus : seul le cube marqué Apercu est détruit.
	egal(Mesh.NettoyerApercus(dossier), 1, "NettoyerApercus")
	egal(mp.Parent, nil, "aperçu détruit")
	egal(grand.Parent, dossier, "non-aperçu conservé")
	-- Libération : une fois tous les MeshPart partagés détruits, un nouveau Construire recrée un EditableMesh.
	local partage = grand.MeshContent.Object
	grand:Destroy()
	task.wait() -- Destroying (signaux différés) : référence relâchée
	local neuf = Mesh.Construire(CUBE, { CFrame = CFrame.new(base), Parent = dossier })
	if neuf == nil then
		error("Construire après libération a échoué", 0)
	end
	vrai(neuf.MeshContent.Object ~= partage, "EditableMesh libéré puis recréé")
	neuf:Destroy()
	separe:Destroy()
	echoue("Echelle 0", "Echelle doit être > 0", function()
		Mesh.Construire(CUBE, { Echelle = 0 })
	end)
	echoue("données invalides", "données invalides", function()
		Mesh.Construire({ version = 2 } :: any)
	end)
end)

ajouter("MeshDepuisDonnees.PoserAncre : ancre invisible, collision, attributs", function()
	local base = CFrame.new(ORIGINE + V(12, 0, -10))
	local ancre = Mesh.PoserAncre(CUBE, base, { Nom = "AncreTest", Echelle = 1.5, Parent = dossier, Tag = TAG_TEST })
	egal(ancre.Name, "AncreTest", "Nom")
	egal(ancre.Parent, dossier, "Parent")
	procheV(ancre.Size, V(3, 3, 3), 1e-4, "Size = taille x Echelle")
	procheV(ancre:GetPivot().Position, base.Position, 1e-4, "pivot (base) posé")
	procheV(ancre.Position, base.Position + V(0, 1.5, 0), 1e-4, "centre au-dessus de la base")
	egal(ancre.Transparency, 1, "invisible")
	egal(ancre.Anchored, true, "Anchored")
	egal(ancre.CanCollide, true, "CanCollide (collision Box serveur)")
	egal(ancre.CanQuery, true, "CanQuery")
	egal(ancre.CanTouch, false, "CanTouch")
	egal(ancre.CastShadow, false, "CastShadow")
	egal(ancre:GetAttribute(Mesh.ATTRIBUT), "CubeTest", "attribut Maillage")
	egal(ancre:GetAttribute(Mesh.ATTRIBUT_ECHELLE), 1.5, "attribut Echelle")
	vrai(ancre:HasTag(TAG_TEST), "tag")
	egal(ancre:HasTag(Mesh.TAG), false, "tag par défaut absent")
	local sansCollision = Mesh.PoserAncre(CUBE, base, { Collision = false, Parent = dossier, Tag = TAG_TEST })
	egal(sansCollision.Name, "CubeTest", "nom par défaut = nom des données")
	egal(sansCollision.CanCollide, false, "Collision = false : CanCollide")
	egal(sansCollision.CanQuery, false, "Collision = false : CanQuery")
	echoue("Echelle négative", "Echelle doit être > 0", function()
		Mesh.PoserAncre(CUBE, base, { Echelle = -1, Parent = dossier, Tag = TAG_TEST })
	end)
	ancre:Destroy()
	sansCollision:Destroy()
end)

ajouter("MeshDepuisDonnees.SuivreAncres : visuels créés, suivis, retirés, arrêt", function()
	if estServeur then
		echoue("SuivreAncres côté serveur", "côté client uniquement", function()
			Mesh.SuivreAncres({ Dossier = dossier, Tag = TAG_TEST })
		end)
		return
	end
	-- API EditableMesh désactivée pour la place : SuivreAncres pose un bloc de repli à la place de CubeTest_Visuel
	-- (comportement voulu) ; les visuels de mesh ne sont alors pas vérifiables ici.
	local essai, raisonEssai = Mesh.CreerEditableMesh(CUBE)
	if essai then
		essai:Destroy()
	elseif not enEdit and raisonEssai and string.find(raisonEssai, "refusé", 1, true) then
		ignorer(`{contexte} : {raisonEssai}`)
	end
	-- Modules de données : CubeTest valide, CubeCasse invalide (repli attendu).
	local modules: Instance = Instance.new("Folder") -- Instance : OptionsSuivi.Dossier attend Instance? exactement
	modules.Name = "Modeles3D"
	modules.Parent = dossier
	local moduleCube = Instance.new("ModuleScript")
	moduleCube.Name = "CubeTest"
	local moduleCasse = Instance.new("ModuleScript")
	moduleCasse.Name = "CubeCasse"
	local ecrit, erreurSource = pcall(function()
		moduleCube.Source = SOURCE_CUBE
		moduleCasse.Source = "return { version = 2 }\n"
	end)
	if not ecrit then
		ignorer(`{contexte} : Source de ModuleScript non modifiable ({tostring(erreurSource)})`)
	end
	moduleCube.Parent = modules
	moduleCasse.Parent = modules

	local base = CFrame.new(ORIGINE + V(20, 0, -10))
	local optionsAncre = { Nom = "Ancre1", Echelle = 1.5, Parent = dossier, Tag = TAG_TEST }
	local premiere = Mesh.PoserAncre(moduleCube, base, optionsAncre)
	local arreter = Mesh.SuivreAncres({ Dossier = modules, Tag = TAG_TEST })
	-- Arrêt garanti même si une vérification échoue (sinon le suivi resterait branché sur le tag).
	local ok, erreur = pcall(function()
		local function visuelDe(ancre: Instance, nom: string): BasePart?
			local trouve = ancre:FindFirstChild(nom)
			return if trouve and trouve:IsA("BasePart") then trouve :: BasePart else nil
		end
		local construit = attendreQue(3, function(): boolean
			return visuelDe(premiere, "CubeTest_Visuel") ~= nil
		end)
		if not construit then
			error("aucun visuel CubeTest_Visuel sous l'ancre existante après 3 s", 0)
		end
		local visuel = visuelDe(premiere, "CubeTest_Visuel") :: BasePart
		vrai(visuel:IsA("MeshPart"), "visuel = MeshPart")
		procheV(visuel.Size, V(3, 3, 3), 1e-3, "visuel à l'échelle de l'ancre (attribut Echelle)")
		procheV(visuel.Position, premiere.Position, 1e-4, "visuel posé sur l'ancre")
		-- L'ancre bouge : le visuel suit.
		premiere.CFrame = premiere.CFrame + V(0, 2, 0)
		local suit = attendreQue(1, function(): boolean
			return (visuel.Position - premiere.Position).Magnitude < 1e-4
		end)
		vrai(suit, "visuel qui suit l'ancre déplacée")
		-- Ancre ajoutée après le démarrage, ancre à données invalides (repli), module absent (rien).
		local baseSeconde = base * CFrame.new(5, 0, 0)
		local seconde = Mesh.PoserAncre(moduleCube, baseSeconde, { Nom = "Ancre2", Parent = dossier, Tag = TAG_TEST })
		local casse = Instance.new("Part")
		casse.Name = "AncreCasse"
		casse.Size = V(2, 2, 2)
		casse.Anchored = true
		casse.Transparency = 1
		casse.CFrame = base * CFrame.new(10, 1, 0)
		casse:SetAttribute(Mesh.ATTRIBUT, "CubeCasse")
		casse.Parent = dossier
		casse:AddTag(TAG_TEST)
		local absente = Instance.new("Part")
		absente.Name = "AncreAbsente"
		absente.Size = V(2, 2, 2)
		absente.Anchored = true
		absente.Transparency = 1
		absente.CFrame = base * CFrame.new(15, 1, 0)
		absente:SetAttribute(Mesh.ATTRIBUT, "Absent")
		absente.Parent = dossier
		absente:AddTag(TAG_TEST)
		local tousLa = attendreQue(3, function(): boolean
			return visuelDe(seconde, "CubeTest_Visuel") ~= nil and visuelDe(casse, "AncreCasse_Repli") ~= nil
		end)
		vrai(tousLa, "visuel de l'ancre ajoutée et bloc de repli de l'ancre invalide")
		egal(#absente:GetChildren(), 0, "module absent : aucun visuel")
		-- Tag retiré : visuel détruit.
		premiere:RemoveTag(TAG_TEST)
		local retire = attendreQue(1, function(): boolean
			return visuelDe(premiere, "CubeTest_Visuel") == nil
		end)
		vrai(retire, "visuel retiré avec le tag")
		-- Arrêt : tous les visuels détruits, plus aucune ancre suivie.
		arreter()
		egal(visuelDe(seconde, "CubeTest_Visuel"), nil, "arrêt : visuel détruit")
		egal(visuelDe(casse, "AncreCasse_Repli"), nil, "arrêt : repli détruit")
		premiere:AddTag(TAG_TEST)
		task.wait(0.3)
		egal(#premiere:GetChildren(), 0, "après arrêt : ancre retaguée ignorée")
	end)
	arreter()
	arreter() -- idempotent
	if not ok then
		error(erreur, 0)
	end
	for _, instance in CollectionService:GetTagged(TAG_TEST) do
		instance:RemoveTag(TAG_TEST)
	end
end)

-- ===== Exécution =====

local reussis, total = 0, 0
local echecs: { string } = {}
local ignores: { string } = {}
for _, c in cas do
	-- Fonction anonyme : pcall(c.fn) n'aurait qu'une valeur pour le vérificateur (fn : () -> ()).
	local ok, erreur = pcall(function()
		c.fn()
	end)
	if ok then
		reussis += 1
		total += 1
	elseif type(erreur) == "table" and type(erreur.ignore) == "string" then
		table.insert(ignores, `{c.nom} ({erreur.ignore})`)
	else
		total += 1
		table.insert(echecs, `- {c.nom} : {tostring(erreur)}`)
	end
end

-- Capture : les deux cubes (2 et 4 studs) construits côte à côte, gardés avec la vue pour screen_capture.
local noteCapture: string? = nil
if GARDER_CUBE then
	for _, enfant in dossier:GetChildren() do
		enfant:Destroy()
	end
	local ok, erreur = pcall(function()
		local base = ORIGINE + V(0, 0, -10)
		local petit, raison = Mesh.Construire(CUBE, { Nom = "CubePetit", CFrame = CFrame.new(base), Parent = dossier })
		if petit == nil then
			error(raison, 0)
		end
		local aDroite = CFrame.new(base + V(-6, 0, 0)) -- vu de la caméra : à droite du petit, sans le masquer
		Mesh.Construire(CUBE, { Nom = "CubeGrand", Echelle = 2, CFrame = aDroite, Parent = dossier })
		local cible = base + V(-3, 1.5, 0)
		local camera = cible + V(7, 6, -9)
		local function texte(v: Vector3): string
			return string.format("(%.1f, %.1f, %.1f)", v.X, v.Y, v.Z)
		end
		noteCapture = `cubes gardés (GARDER_CUBE = false pour nettoyer) : caméra {texte(camera)} cible {texte(cible)}`
	end)
	if not ok then
		noteCapture = `capture impossible : {tostring(erreur)}`
	end
end

-- Nettoyage, même après des échecs : tag du test retiré partout, dossier détruit (sauf cubes gardés).
for _, instance in CollectionService:GetTagged(TAG_TEST) do
	instance:RemoveTag(TAG_TEST)
end
if not GARDER_CUBE then
	dossier:Destroy()
end
clone:Destroy()

local entete = `TestModele3D : {reussis}/{total} OK`
if #ignores > 0 then
	entete ..= ` (ignorés : {table.concat(ignores, " ; ")})`
end
table.insert(echecs, 1, entete)
if noteCapture then
	table.insert(echecs, noteCapture)
end
return table.concat(echecs, "\n")
