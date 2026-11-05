--!strict
-- TestVFX : test réel du kit VFX (ReplicatedStorage.Kit.VFX). Chunk à passer tel quel à execute_luau (MCP Studio).
--
-- datamodel_type :
-- - "Client" pendant un playtest (start_stop_play) — conseillé : les 10 recettes, nettoyage, budget de lumières,
--   Emettre, Definir, NettoyerTout, Reseau.Ecouter. ~20 s.
-- - "Server" dans le même playtest, même chunk : VFX.Jouer refusé, Reseau.Diffuser (arguments invalides → 0,
--   rien envoyé ; appel valide si le jeu a déjà appelé Reseau.Initialiser). Les avertissements « [VFX] » de la
--   console sont attendus (un par appel refusé).
-- - "Edit" accepté (aperçu) : mêmes recettes qu'en Client, sans Reseau.Ecouter.
-- Prérequis : ReplicatedStorage.Kit.VFX dans la place (copie du kit synchronisée par Script Sync).
-- Isolation : kit chargé depuis un clone (registre, budget de lumières et état du jeu intacts). Scène de test dans
-- Workspace._TestsKits.VFX (Archivable = false) à 300 studs de hauteur ; les parts support des recettes (Explosion,
-- Aura/Soin sur une position) vont dans Workspace, comme en jeu : chaque racine d'effet du test porte l'attribut
-- TestsKits et tout est détruit à la fin, même en cas d'échec. NettoyerTout/FigerTout ne sont testés que si aucun
-- effet du jeu n'est actif (sinon « ignoré »).
-- Résultat : « TestVFX : <ok>/<total> OK — <contexte> » puis une ligne « - <nom> : <message> » par échec.
--
-- Non vérifiable par code : nombre de particules émises (aucune API), rendu, orientation des anneaux.
--
-- Capture (screen_capture) : mettre CAPTURE = 0.05, lancer (Client ou Edit), capturer ; CAPTURE = 0.3, lancer,
-- capturer ; puis CAPTURE = nil et relancer (nettoie, rend la caméra et sa position). La passe joue 4 recettes gardées
-- (Conserver) et figées (Figer) à l'instant voulu ; caméra : CFrame.lookAt(origine + (0, 7, 26), origine + (0, 3, 0)),
-- origine = (0, 300, 0), Scriptable en Client. De gauche à droite :
-- - Impact (x = -9, au sol, normale +Y) : 0,05 s flash orangé + étincelles en traits qui partent vers le haut ;
--   0,3 s presque tout éteint.
-- - Explosion (x = -3) : 0,05 s cœur blanc-jaune + boule de feu ; 0,3 s flammes orangées, éclats, anneau d'onde
--   À PLAT sur le sol (s'il est vertical : SpreadAngle d'ANNEAU dans Recettes.luau), début de fumée.
-- - Aura (x = 3, sur le mannequin gris 2×5) : grains violets sur la surface d'un cylindre autour de la part,
--   lueur douce ; identique aux deux instants (continu).
-- - Eclair (x = 9, du ciel vers le sol) : 0,05 s trait blanc brisé + halo bleu, étincelles au point d'impact ;
--   0,3 s éclair terminé, seules restent des étincelles.
--
-- Réseau à 2 joueurs (Test > Clients and Servers, 2 joueurs ; vérifie la revalidation côté client) :
-- Chaque appel execute_luau est un chunk à part : y refaire local R = require(game.ReplicatedStorage.Kit.VFX.Reseau)
-- et définir p (Vector3 devant les deux joueurs) à chaque fois.
-- 1. Server : R.Initialiser() (si le jeu ne le fait pas). Chaque Client : R.Ecouter() (si le jeu ne le fait pas).
-- 2. Server : R.Diffuser("Explosion", p, { Taille = 2 }, { Sauf = game.Players:GetPlayers()[1] }) → renvoie 1 ;
--    screen_capture des deux clients : seul le joueur 2 voit l'explosion.
-- 3. Server : R.Diffuser("Impact", p, nil, { Rayon = 30 }) avec un joueur à plus de 30 studs : lui ne voit rien.
-- 4. Server (charge forgée, contourne Diffuser) : game.ReplicatedStorage.VFX_DiffusionFiable:FireAllClients(
--    "Impact", p, nil, { Taille = -5, Duree = 0 / 0, Couleur = "x", Parent = 5 }) → chaque client joue l'Impact
--    par défaut, aucune erreur ; FireAllClients("Inconnue", p) → rien ; FireAllClients("Aura", p, nil,
--    { Duree = 1000 }) → l'aura s'arrête seule après 10 s (Limites.DUREE_RESEAU_MAX). get_console_output des clients.

local CollectionService = game:GetService("CollectionService")
local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

-- nil : tests. 0.05 ou 0.3 : passe de capture (4 recettes figées à cet instant, caméra placée).
local CAPTURE: number? = nil

local NOM_DOSSIER = "_TestsKits"
local NOM_SCENE = "VFX" -- sous-dossier propre à ce test (les autres tests de kits peuvent partager _TestsKits)
local ATTRIBUT = "TestsKits" -- posé sur chaque racine d'effet créée par ce test
local ORIGINE = CFrame.new(0, 300, 0)

type ModuleVFX = typeof(require(ReplicatedStorage.Kit.VFX))
type ModuleReseau = typeof(require(ReplicatedStorage.Kit.VFX.Reseau))
-- Type de retour de VFX.Jouer (expression non évaluée à l'exécution).
type Poignee = typeof(((nil :: any) :: ModuleVFX).Jouer("Impact", Vector3.zero))
type Cible = BasePart | Attachment | Vector3 | CFrame
type Options = { [string]: any }
type Cas = { nom: string, fn: () -> () }
type Rafale = { nom: string, poignee: Poignee, racines: { Instance } }
type Scene = { Dossier: Folder, Sol: Part, Mannequin: Part, Lame: Part, Arrivee: Part, Point: Attachment }

-- IsRunning et non IsEdit : IsEdit exige une capacité plugin (Studio 0.745).
local enJeu = RunService:IsRunning()
local contexte = if not enJeu then "Edit" elseif RunService:IsClient() then "Client" else "Server"

local dossierKit = ReplicatedStorage:FindFirstChild("Kit")
local sourceVFX = if dossierKit then dossierKit:FindFirstChild("VFX") else nil
local moduleSource: ModuleScript
if sourceVFX and sourceVFX:IsA("ModuleScript") then
	moduleSource = sourceVFX
else
	return "TestVFX : 0/1 OK\n- prérequis : ReplicatedStorage.Kit.VFX introuvable (copier kit/VFX, Script Sync)"
end

-- Clone : contourne le cache de require d'execute_luau et isole l'état du kit (registre, lumières).
local clone = moduleSource:Clone()
local charge, chargement = pcall(require, clone)
if not charge then
	clone:Destroy()
	return `TestVFX : 0/1 OK\n- require : {tostring(chargement)}`
end
local VFX: ModuleVFX = chargement
local TAG = VFX.TAG

-- ===== Assertions =====

local function rgb(c: Color3): string
	return string.format("RGB(%d, %d, %d)", math.round(c.R * 255), math.round(c.G * 255), math.round(c.B * 255))
end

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

local function memeCouleur(obtenue: Color3, attendue: Color3, quoi: string)
	local ecart =
		math.max(math.abs(obtenue.R - attendue.R), math.abs(obtenue.G - attendue.G), math.abs(obtenue.B - attendue.B))
	if ecart > 0.004 then
		error(`{quoi} : attendu {rgb(attendue)}, obtenu {rgb(obtenue)}`, 0)
	end
end

local function echoue(fonction: () -> (), quoi: string)
	if pcall(fonction) then
		error(`{quoi} : une erreur était attendue`, 0)
	end
end

-- Erreur attendue dont le message contient `motif` (texte brut).
local function echoueAvec(fonction: () -> (), motif: string, quoi: string)
	-- Fonction anonyme : pcall(fonction) n'aurait qu'une valeur pour le vérificateur (fonction : () -> ()).
	local ok, erreur = pcall(function()
		fonction()
	end)
	if ok then
		error(`{quoi} : une erreur était attendue`, 0)
	end
	local message = tostring(erreur)
	if string.find(message, motif, 1, true) == nil then
		error(`{quoi} : message sans « {motif} » : {message}`, 0)
	end
end

-- Test non applicable dans ce contexte : ni réussi ni échoué, signalé dans le résumé.
local function ignorer(raison: string)
	error({ ignore = raison }, 0)
end

-- ===== Effets du test =====

local suivies: { Poignee } = {}

local function pos(x: number, y: number, z: number): Vector3
	return (ORIGINE * CFrame.new(x, y, z)).Position
end

-- Joue une recette et marque ses racines (nouvelles instances taguées VFX_Actif) : nettoyage et contrôle de fuite.
local function jouer(nom: string, cible: Cible, options: Options?): (Poignee, { Instance })
	local avant: { [Instance]: boolean } = {}
	for _, racine in CollectionService:GetTagged(TAG) do
		avant[racine] = true
	end
	local poignee = VFX.Jouer(nom, cible, options :: any)
	table.insert(suivies, poignee)
	local nouvelles: { Instance } = {}
	for _, racine in CollectionService:GetTagged(TAG) do
		if not avant[racine] then
			racine:SetAttribute(ATTRIBUT, true)
			table.insert(nouvelles, racine)
		end
	end
	return poignee, nouvelles
end

-- Racines d'effets de ce test encore présentes dans le DataModel.
local function restantes(): number
	local nombre = 0
	for _, racine in CollectionService:GetTagged(TAG) do
		if racine:GetAttribute(ATTRIBUT) == true then
			nombre += 1
		end
	end
	return nombre
end

local function instancesDe(racines: { Instance }): { Instance }
	local liste: { Instance } = {}
	for _, racine in racines do
		table.insert(liste, racine)
		for _, descendant in racine:GetDescendants() do
			table.insert(liste, descendant)
		end
	end
	return liste
end

local function trouverDans(liste: { Instance }, classe: string, nom: string): any
	for _, instance in liste do
		if instance.ClassName == classe and instance.Name == nom then
			return instance
		end
	end
	error(`{classe} « {nom} » absent de l'effet`, 0)
end

-- Vérifie la présence de chaque { classe, nom } ; renvoie les instances par clé "Classe:Nom".
local function verifierClasses(racines: { Instance }, attendus: { { string } }, quoi: string): { [string]: any }
	local liste = instancesDe(racines)
	local trouvees: { [string]: any } = {}
	for _, attendu in attendus do
		local ok, resultat = pcall(trouverDans, liste, attendu[1], attendu[2])
		if not ok then
			local presentes: { string } = {}
			for _, instance in liste do
				table.insert(presentes, `{instance.ClassName}:{instance.Name}`)
			end
			error(`{quoi} : {tostring(resultat)} (présentes : {table.concat(presentes, ", ")})`, 0)
		end
		trouvees[`{attendu[1]}:{attendu[2]}`] = resultat
	end
	return trouvees
end

local function compter(racines: { Instance }, classe: string): number
	local nombre = 0
	for _, instance in instancesDe(racines) do
		if instance.ClassName == classe then
			nombre += 1
		end
	end
	return nombre
end

-- Attend la fin de l'effet (EstActive = false), au plus `maxi` secondes.
local function attendreFin(poignee: Poignee, maxi: number, quoi: string)
	local ecoule = 0
	while poignee:EstActive() do
		if ecoule > maxi then
			error(`{quoi} : toujours actif après {maxi} s`, 0)
		end
		ecoule += task.wait(0.1)
	end
end

local function toutesDetruites(racines: { Instance }, quoi: string)
	for _, racine in racines do
		vrai(racine.Parent == nil, `{quoi} : racine {racine.Name} détruite`)
	end
end

local function mouvementReduit(): boolean
	local ok, valeur = pcall(function(): any
		return (GuiService :: any).ReducedMotionEnabled
	end)
	return ok and valeur == true
end

local function chargerReseau(): ModuleReseau
	local module = clone:FindFirstChild("Reseau")
	if module and module:IsA("ModuleScript") then
		return require(module) :: any
	end
	error("Kit.VFX.Reseau introuvable", 0)
end

local function remotesPresents(): boolean
	return ReplicatedStorage:FindFirstChild("VFX_Diffusion") ~= nil
		and ReplicatedStorage:FindFirstChild("VFX_DiffusionFiable") ~= nil
end

-- ===== Scène =====

-- Supprime les restes d'une passe précédente (capture ou échec) et rend la caméra.
local function nettoyerRestes()
	for _, racine in CollectionService:GetTagged(TAG) do
		if racine:GetAttribute(ATTRIBUT) == true then
			racine:Destroy()
		end
	end
	local racine = Workspace:FindFirstChild(NOM_DOSSIER)
	local ancien = if racine then racine:FindFirstChild(NOM_SCENE) else nil
	if ancien then
		local typeAvant = ancien:GetAttribute("CameraTypeAvant")
		local cadreAvant = ancien:GetAttribute("CameraCFrameAvant")
		local camera = Workspace.CurrentCamera
		if camera and typeof(cadreAvant) == "CFrame" then
			camera.CFrame = cadreAvant -- vue d'édition (ou de jeu) rendue telle qu'avant la capture
		end
		if camera and typeof(typeAvant) == "string" then
			pcall(function()
				camera.CameraType = (Enum.CameraType :: any)[typeAvant]
			end)
		end
		ancien:Destroy()
	end
	if racine and #racine:GetChildren() == 0 then
		racine:Destroy()
	end
end

local function nouvellePart(nom: string, taille: Vector3, repere: CFrame, couleur: Color3, parent: Instance): Part
	local part = Instance.new("Part")
	part.Name = nom
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.Material = Enum.Material.SmoothPlastic
	part.Color = couleur
	part.Size = taille
	part.CFrame = repere
	part.Parent = parent
	return part
end

local function construireScene(): Scene
	local racine = Workspace:FindFirstChild(NOM_DOSSIER)
	if racine == nil then
		local nouveau = Instance.new("Folder")
		nouveau.Name = NOM_DOSSIER
		nouveau.Archivable = false -- jamais sauvegardé avec la place
		nouveau.Parent = Workspace
		racine = nouveau
	end
	local dossier = Instance.new("Folder")
	dossier.Name = NOM_SCENE
	dossier.Archivable = false
	local gris = Color3.fromRGB(62, 64, 70)
	local sol = nouvellePart("Sol", Vector3.new(36, 1, 14), ORIGINE, gris, dossier)
	local clair = Color3.fromRGB(200, 200, 210)
	local mannequin = nouvellePart("Mannequin", Vector3.new(2, 5, 1), ORIGINE * CFrame.new(3, 3, 0), clair, dossier)
	local lame = nouvellePart("Lame", Vector3.new(0.3, 0.3, 4), ORIGINE * CFrame.new(12, 3, -3), clair, dossier)
	local arrivee = nouvellePart("Arrivee", Vector3.one, ORIGINE * CFrame.new(-12, 3, -3), clair, dossier)
	local point = Instance.new("Attachment")
	point.Name = "Point"
	point.CFrame = CFrame.new(0, 2.5, 0)
	point.Parent = mannequin
	dossier.Parent = racine
	return { Dossier = dossier, Sol = sol, Mannequin = mannequin, Lame = lame, Arrivee = arrivee, Point = point }
end

-- ===== Passe de capture =====

local function capture(instant: number): string
	local scene = construireScene()
	jouer("Impact", pos(-9, 0.5, 0), { Parent = scene.Sol, Normale = Vector3.yAxis, Conserver = true })
	jouer("Explosion", pos(-3, 0.5, 0), { Parent = scene.Sol, Conserver = true })
	jouer("Aura", scene.Mannequin, { Conserver = true })
	jouer("Eclair", pos(9, 0.5, 0), { Parent = scene.Sol, Conserver = true })
	task.wait(instant)
	for _, poignee in suivies do
		poignee:Figer(true)
	end
	local camera = Workspace.CurrentCamera
	if camera then
		scene.Dossier:SetAttribute("CameraCFrameAvant", camera.CFrame)
		if enJeu then
			scene.Dossier:SetAttribute("CameraTypeAvant", camera.CameraType.Name)
			camera.CameraType = Enum.CameraType.Scriptable
		end
		camera.CFrame = CFrame.lookAt(pos(0, 7, 26), pos(0, 3, 0))
	end
	return `TestVFX : capture prête (t = {instant} s, effets figés) — screen_capture, puis CAPTURE = nil pour nettoyer`
end

local instantCapture = CAPTURE
if instantCapture ~= nil then
	if contexte == "Server" then
		clone:Destroy()
		return "TestVFX : capture impossible en Server (datamodel_type Client ou Edit)"
	end
	nettoyerRestes()
	local ok, message = pcall(capture, instantCapture)
	clone:Destroy()
	if ok then
		return message
	end
	nettoyerRestes()
	return `TestVFX : capture échouée — {tostring(message)}`
end

-- ===== Cas de test =====

local cas: { Cas } = {}
local function test(nom: string, fn: () -> ())
	table.insert(cas, { nom = nom, fn = fn })
end

local RECETTES = {
	"Impact",
	"Explosion",
	"Etincelles",
	"Aura",
	"Ramassage",
	"Soin",
	"Fumee",
	"Trainee",
	"Rayon",
	"Eclair",
}

test("Lister et Existe : recettes intégrées", function()
	local noms = VFX.Lister()
	for _, nom in RECETTES do
		vrai(table.find(noms, nom) ~= nil, `Lister contient {nom}`)
		egal(VFX.Existe(nom), true, `Existe("{nom}")`)
	end
	for i = 2, #noms do
		vrai(noms[i - 1] < noms[i], `Lister trié ({noms[i - 1]} < {noms[i]})`)
	end
	egal(VFX.Existe("Inexistante"), false, "Existe d'un nom absent")
	egal(VFX.Existe(5 :: any), false, "Existe d'un non-texte")
end)

test("Definir et Existe côté " .. contexte, function()
	VFX.Definir("TestKit_Partagee", function(_ctx): any
		return {}
	end)
	egal(VFX.Existe("TestKit_Partagee"), true, "recette définie")
	vrai(table.find(VFX.Lister(), "TestKit_Partagee") ~= nil, "recette listée")
end)

local dossierScene: Folder? = nil

if contexte == "Server" then
	test("VFX.Jouer refusé côté serveur", function()
		echoueAvec(function()
			VFX.Jouer("Impact", Vector3.zero)
		end, "interdit côté serveur", "VFX.Jouer sur le serveur")
	end)

	test("Reseau.Ecouter refusé côté serveur", function()
		local Reseau = chargerReseau()
		echoueAvec(function()
			Reseau.Ecouter()
		end, "client uniquement", "Ecouter sur le serveur")
	end)

	test("Reseau.Diffuser : arguments invalides → 0, rien envoyé", function()
		local Reseau = chargerReseau()
		local avant = remotesPresents()
		-- BasePart et non Part : propriétés de table invariantes (OptionsVFX.Parent/Vers attendent BasePart).
		local orpheline: BasePart = Instance.new("Part") -- hors Workspace
		-- NaN. Nom différent de « nan » : Selene lit le texte Color3.new(nan, …) comme le nombre NaN hors de [0, 1].
		local pasUnNombre = math.huge * 0
		local p = pos(0, 0.5, 0)
		local function zero(quoi: string, n: number)
			egal(n, 0, quoi)
		end
		zero("recette inconnue", Reseau.Diffuser("Inconnue", p))
		zero("nom non texte", Reseau.Diffuser(5 :: any, p))
		zero("cible Vector3 NaN", Reseau.Diffuser("Impact", Vector3.new(pasUnNombre, 0, 0)))
		zero("cible CFrame infini", Reseau.Diffuser("Impact", CFrame.new(math.huge, 0, 0)))
		zero("cible hors Workspace", Reseau.Diffuser("Impact", orpheline))
		zero("cible texte", Reseau.Diffuser("Impact", "ici" :: any))
		zero("options non table", Reseau.Diffuser("Impact", p, 5 :: any))
		zero("Couleur texte", Reseau.Diffuser("Impact", p, { Couleur = "rouge" } :: any))
		zero("Couleur NaN", Reseau.Diffuser("Impact", p, { Couleur = Color3.new(pasUnNombre, 0, 0) }))
		zero("Taille négative", Reseau.Diffuser("Impact", p, { Taille = -1 }))
		zero("Intensite infinie", Reseau.Diffuser("Impact", p, { Intensite = math.huge }))
		zero("Duree NaN", Reseau.Diffuser("Impact", p, { Duree = pasUnNombre }))
		zero("Vers hors Workspace", Reseau.Diffuser("Impact", p, { Vers = orpheline }))
		zero("Normale nulle", Reseau.Diffuser("Impact", p, { Normale = Vector3.zero }))
		zero("Parent hors Workspace", Reseau.Diffuser("Impact", p, { Parent = orpheline }))
		zero("Rayon nul", Reseau.Diffuser("Impact", p, nil, { Rayon = 0 }))
		zero("Rayon NaN", Reseau.Diffuser("Impact", p, nil, { Rayon = pasUnNombre }))
		zero("Sauf non Player", Reseau.Diffuser("Impact", p, nil, { Sauf = "joueur" :: any }))
		orpheline:Destroy()
		if not avant then
			egal(remotesPresents(), false, "aucun remote créé par des appels refusés")
		end
	end)

	test("Reseau.Diffuser : appel valide, Fiable, Sauf, Rayon", function()
		if not remotesPresents() then
			ignorer("remotes absents : le jeu n'a pas appelé Reseau.Initialiser ; voir le test à 2 joueurs")
		end
		local Reseau = chargerReseau()
		local joueurs = Players:GetPlayers()
		local p = pos(0, 0.5, 0)
		egal(Reseau.Diffuser("Impact", p), #joueurs, "tous les joueurs visés")
		egal(Reseau.Diffuser("Impact", p, { Taille = 1.5 }, { Fiable = true }), #joueurs, "envoi fiable")
		local premier = joueurs[1]
		if premier then
			egal(Reseau.Diffuser("Impact", p, nil, { Sauf = premier }), #joueurs - 1, "Sauf exclut un joueur")
		end
		egal(Reseau.Diffuser("Impact", Vector3.new(0, -5000, 0), nil, { Rayon = 1 }), 0, "Rayon : personne")
	end)
else
	nettoyerRestes()
	local scene = construireScene()
	dossierScene = scene.Dossier
	local rafales: { Rafale } = {}

	-- Joue une rafale, contrôle la poignée et l'ancre, puis les instances attendues ({ classe, nom }).
	local function rafale(nom: string, cible: Cible, options: Options?, attendus: { { string } }): { [string]: any }
		local poignee, racines = jouer(nom, cible, options)
		table.insert(rafales, { nom = nom, poignee = poignee, racines = racines })
		local ancre = poignee.Ancre
		if ancre == nil then
			error(`{nom} : poignée sans Ancre`, 0)
		end
		egal(poignee.Nom, nom, "Nom de la poignée")
		egal(poignee:EstActive(), true, "active au lancement")
		egal(ancre.Name, `VFX_{nom}`, "nom de l'ancre")
		vrai(ancre:HasTag(TAG), "ancre taguée VFX_Actif")
		egal(ancre.Archivable, false, "racine non archivable")
		table.insert(attendus, { "Attachment", `VFX_{nom}` })
		return verifierClasses(racines, attendus, nom)
	end

	test("Impact : instances, rafales EmitCount, flash, normale", function()
		local attendus = {
			{ "ParticleEmitter", "Eclat" },
			{ "ParticleEmitter", "Etincelles" },
			{ "PointLight", "Flash" },
		}
		if VFX.Textures.Fumee then
			table.insert(attendus, { "ParticleEmitter", "Poussiere" })
		end
		local cible = pos(-9, 0.5, 0)
		local t = rafale("Impact", cible, { Parent = scene.Sol, Normale = Vector3.yAxis }, attendus)
		local ancre: Attachment = t["Attachment:VFX_Impact"]
		vrai(ancre.Parent == scene.Sol, "ancre sous options.Parent")
		proche((ancre.WorldPosition - cible).Magnitude, 0, 0.01, "position de l'ancre")
		proche(ancre.WorldCFrame.UpVector:Dot(Vector3.yAxis), 1, 0.001, "axe +Y = normale")
		local etincelles: ParticleEmitter = t["ParticleEmitter:Etincelles"]
		egal(etincelles:GetAttribute("EmitCount"), 16, "EmitCount des étincelles")
		egal(t["ParticleEmitter:Eclat"]:GetAttribute("EmitCount"), 2, "EmitCount de l'éclat")
		egal(etincelles.Enabled, false, "rafale : émetteur non activé")
		egal(etincelles.LightInfluence, 0, "LightInfluence explicite")
		local flash: PointLight = t["PointLight:Flash"]
		egal(flash.Enabled, true, "flash allumé")
		egal(flash.Shadows, false, "flash sans ombre")
	end)

	test("Explosion : support, boule de feu, onde, fumée, flash", function()
		local attendus = {
			{ "Part", "VFX_Explosion_Boule" },
			{ "ParticleEmitter", "Coeur" },
			{ "ParticleEmitter", "Flammes" },
			{ "ParticleEmitter", "Eclats" },
			{ "ParticleEmitter", "Onde" },
			{ "Attachment", "Onde" },
			{ "PointLight", "Flash" },
		}
		local texture = VFX.Textures.Fumee
		table.insert(attendus, { if texture then "ParticleEmitter" else "Smoke", "Fumee" })
		local t = rafale("Explosion", pos(-3, 0.5, 0), { Parent = scene.Sol }, attendus)
		local boule: Part = t["Part:VFX_Explosion_Boule"]
		vrai(boule.Parent == Workspace, "support dans Workspace")
		egal(boule.Transparency, 1, "support invisible")
		egal(boule.Anchored, true, "support ancré")
		egal(boule.CanCollide, false, "support sans collision")
		egal(boule.CanQuery, false, "support hors raycasts")
		vrai(t["ParticleEmitter:Flammes"].Parent == boule, "flammes sur la boule (Shape Sphere)")
		egal(t["ParticleEmitter:Flammes"].Shape, Enum.ParticleEmitterShape.Sphere, "forme des flammes")
		vrai(t["ParticleEmitter:Onde"].Parent == t["Attachment:Onde"], "onde sur son attachment d'anneau")
		egal(t["ParticleEmitter:Eclats"]:GetAttribute("EmitCount"), 30, "EmitCount des éclats")
		if texture == nil then
			egal(t["Smoke:Fumee"].Enabled, true, "Smoke allumé (impulsion)")
		end
	end)

	test("Etincelles : gerbe et braises", function()
		local t = rafale("Etincelles", pos(-6, 0.5, 3), { Parent = scene.Sol }, {
			{ "ParticleEmitter", "Etincelles" },
			{ "ParticleEmitter", "Braises" },
			{ "PointLight", "Flash" },
		})
		egal(t["ParticleEmitter:Etincelles"]:GetAttribute("EmitCount"), 26, "EmitCount des étincelles")
		egal(t["ParticleEmitter:Braises"]:GetAttribute("EmitCount"), 6, "EmitCount des braises")
		egal(
			t["ParticleEmitter:Etincelles"].Orientation,
			Enum.ParticleOrientation.VelocityParallel,
			"traits alignés sur la vitesse"
		)
	end)

	test("Ramassage : éclat, étoiles, anneau", function()
		local t = rafale("Ramassage", pos(0, 0.5, 3), { Parent = scene.Sol }, {
			{ "ParticleEmitter", "Eclat" },
			{ "ParticleEmitter", "Etoiles" },
			{ "ParticleEmitter", "Anneau" },
			{ "Attachment", "Anneau" },
			{ "PointLight", "Flash" },
		})
		vrai(t["ParticleEmitter:Anneau"].Parent == t["Attachment:Anneau"], "anneau sur son attachment")
		egal(t["ParticleEmitter:Anneau"].SpreadAngle, Vector2.new(180, 0), "étalement de l'anneau")
	end)

	test("Soin : bulles sur la part, durée d'émission 1,2 s", function()
		local t = rafale("Soin", scene.Mannequin, nil, {
			{ "ParticleEmitter", "Bulles" },
			{ "ParticleEmitter", "Eclat" },
			{ "PointLight", "Lumiere" },
		})
		local bulles: ParticleEmitter = t["ParticleEmitter:Bulles"]
		vrai(bulles.Parent == scene.Mannequin, "bulles sur la part ciblée")
		egal(bulles.Shape, Enum.ParticleEmitterShape.Cylinder, "forme cylindre")
		egal(bulles.Enabled, true, "émission continue pendant DureeEmission")
		proche(bulles.Rate, 16, 0.001, "Rate des bulles")
		egal(t["ParticleEmitter:Eclat"]:GetAttribute("EmitCount"), 10, "EmitCount de l'éclat")
	end)

	test("Eclair : segments, halo, étincelles, flash", function()
		local t = rafale("Eclair", pos(9, 0.5, 0), { Parent = scene.Sol }, {
			{ "Beam", "Trait1" },
			{ "Beam", "Lueur1" },
			{ "Attachment", "Point0" },
			{ "ParticleEmitter", "Etincelles" },
			{ "PointLight", "Flash" },
		})
		local derniere = rafales[#rafales]
		-- 40 studs de haut, un segment par 4 studs : 10 segments → 10 traits + 10 lueurs, 11 points.
		egal(compter(derniere.racines, "Beam"), 20, "nombre de Beam")
		egal(compter(derniere.racines, "Attachment"), 12, "ancre + 11 points")
		local trait: Beam = t["Beam:Trait1"]
		vrai(trait.Attachment0 == t["Attachment:Point0"], "Trait1 part de Point0")
		egal(trait.Enabled, true, "trait affiché")
		vrai(t["Attachment:Point0"].Parent == t["Attachment:VFX_Eclair"], "points enfants de l'ancre")
	end)

	test("Rafales : nettoyage automatique après la durée de vie", function()
		vrai(#rafales > 0, "rafales lancées par les tests précédents")
		local ecoule = 0
		local actives: { string } = {}
		repeat
			table.clear(actives)
			for _, r in rafales do
				if r.poignee:EstActive() then
					table.insert(actives, r.nom)
				end
			end
			if #actives > 0 then
				ecoule += task.wait(0.2)
			end
		until #actives == 0 or ecoule > 9 -- Explosion : Smoke, 6 s de durée de vie
		if #actives > 0 then
			error(`toujours actives après 9 s : {table.concat(actives, ", ")}`, 0)
		end
		for _, r in rafales do
			toutesDetruites(r.racines, r.nom)
		end
		egal(restantes(), 0, "racines d'effets restantes")
	end)

	test("Aura : continue, Figer, arrêt doux", function()
		local poignee, racines = jouer("Aura", scene.Mannequin)
		local t = verifierClasses(racines, {
			{ "ParticleEmitter", "Grains" },
			{ "ParticleEmitter", "Lueur" },
			{ "PointLight", "Lumiere" },
		}, "Aura")
		local grains: ParticleEmitter = t["ParticleEmitter:Grains"]
		vrai(grains.Parent == scene.Mannequin, "grains sur la part ciblée")
		egal(grains.Shape, Enum.ParticleEmitterShape.Cylinder, "forme cylindre")
		egal(grains.Enabled, true, "émission continue")
		proche(grains.Rate, 22, 0.001, "Rate des grains")
		egal(t["PointLight:Lumiere"].Enabled, true, "lumière allumée")
		task.wait(0.5)
		egal(poignee:EstActive(), true, "toujours active après 0,5 s (continu)")
		poignee:Figer(true)
		egal(grains.TimeScale, 0, "Figer : TimeScale 0")
		poignee:Figer(false)
		egal(grains.TimeScale, 1, "dégel : TimeScale rendu")
		poignee:Arreter()
		egal(grains.Enabled, false, "Arreter : émission coupée")
		egal(poignee:EstActive(), true, "arrêt doux : active le temps de la durée de vie")
		attendreFin(poignee, 3, "Aura après Arreter")
		toutesDetruites(racines, "Aura")
	end)

	test("Fumee : continue, arrêt immédiat", function()
		local texture = VFX.Textures.Fumee
		local classe = if texture then "ParticleEmitter" else "Smoke"
		local poignee, racines = jouer("Fumee", pos(-9, 0.5, -4), { Parent = scene.Sol })
		local t = verifierClasses(racines, { { classe, "Fumee" } }, "Fumee")
		egal(t[`{classe}:Fumee`].Enabled, true, "fumée allumée")
		task.wait(0.3)
		egal(poignee:EstActive(), true, "toujours active (continu)")
		poignee:Arreter(true)
		egal(poignee:EstActive(), false, "Arreter(true) : terminé aussitôt")
		toutesDetruites(racines, "Fumee")
		poignee:Arreter()
		poignee:Detruire() -- appels après la fin : sans erreur
	end)

	test("Trainee : Trail entre deux attachments de la part", function()
		local poignee, racines = jouer("Trainee", scene.Lame)
		local t = verifierClasses(racines, {
			{ "Trail", "Sillage" },
			{ "Attachment", "Debut" },
			{ "Attachment", "Fin" },
		}, "Trainee")
		local sillage: Trail = t["Trail:Sillage"]
		vrai(sillage.Attachment0 == t["Attachment:Debut"], "Attachment0")
		vrai(sillage.Attachment1 == t["Attachment:Fin"], "Attachment1")
		vrai(t["Attachment:Debut"].Parent == scene.Lame, "extrémités sur la part (elles la suivent)")
		-- Plus grand axe de la lame (Z, 4 studs) : extrémités à ± 0,9 × 2 studs.
		proche(math.abs(t["Attachment:Debut"].Position.Z), 1.8, 0.01, "extrémité sur le grand axe")
		egal(sillage.Enabled, true, "traînée active")
		proche(sillage.Lifetime, 0.3, 0.001, "Lifetime")
		poignee:Arreter()
		egal(sillage.Enabled, false, "Arreter : traînée coupée")
		attendreFin(poignee, 2, "Trainee après Arreter")
		toutesDetruites(racines, "Trainee")
	end)

	test("Rayon : faisceaux jusqu'à Vers, étincelles au bout", function()
		local poignee, racines = jouer("Rayon", pos(-6, 3, -3), { Parent = scene.Sol, Vers = scene.Arrivee })
		local t = verifierClasses(racines, {
			{ "Beam", "Halo" },
			{ "Beam", "Coeur" },
			{ "Attachment", "Fin" },
			{ "ParticleEmitter", "Source" },
			{ "ParticleEmitter", "Impact" },
			{ "PointLight", "Lumiere" },
		}, "Rayon")
		local halo: Beam = t["Beam:Halo"]
		local fin: Attachment = t["Attachment:Fin"]
		vrai(halo.Attachment0 == poignee.Ancre, "départ sur l'ancre")
		vrai(halo.Attachment1 == fin, "arrivée sur Fin")
		vrai(fin.Parent == scene.Arrivee, "Fin suit la part Vers")
		vrai(t["ParticleEmitter:Impact"].Parent == fin, "étincelles à l'arrivée")
		egal(halo.Enabled, true, "faisceau affiché")
		egal(t["Beam:Coeur"].Enabled, true, "cœur affiché")
		poignee:Arreter()
		egal(halo.Enabled, false, "Arreter : faisceau coupé")
		attendreFin(poignee, 2, "Rayon après Arreter")
		toutesDetruites(racines, "Rayon")
	end)

	test("Duree : un effet continu s'arrête seul", function()
		local poignee, racines = jouer("Aura", pos(6, 0.5, 4), { Parent = scene.Sol, Duree = 0.3 })
		local t = verifierClasses(racines, { { "Part", "VFX_Aura_Colonne" } }, "Aura sur une position")
		vrai(t["Part:VFX_Aura_Colonne"].Parent == Workspace, "colonne support dans Workspace")
		task.wait(0.1)
		egal(poignee:EstActive(), true, "active avant la fin de Duree")
		attendreFin(poignee, 3, "Aura avec Duree = 0,3")
		toutesDetruites(racines, "Aura (Duree)")
	end)

	test("Cibles : Attachment, CFrame, instance hors Workspace", function()
		local surPoint = jouer("Etincelles", scene.Point)
		local ancre = surPoint.Ancre
		if ancre == nil then
			error("Attachment : poignée sans Ancre", 0)
		end
		vrai(ancre.Parent == scene.Mannequin, "Attachment : ancre sur la part parente")
		proche((ancre.WorldPosition - scene.Point.WorldPosition).Magnitude, 0, 0.01, "Attachment : position")
		surPoint:Detruire()
		egal(surPoint:EstActive(), false, "Detruire")
		vrai(ancre.Parent == nil, "Detruire : ancre retirée")

		local repere = CFrame.new(pos(0, 2, -4)) * CFrame.Angles(0, 0, math.rad(90))
		local surRepere = jouer("Ramassage", repere, { Parent = scene.Sol })
		local ancreRepere = surRepere.Ancre
		if ancreRepere == nil then
			error("CFrame : poignée sans Ancre", 0)
		end
		proche(ancreRepere.WorldCFrame.UpVector:Dot(repere.UpVector), 1, 0.001, "CFrame : orientation conservée")
		surRepere:Arreter(true)

		local orpheline = Instance.new("Part")
		local avant = restantes()
		local inerte = VFX.Jouer("Impact", orpheline) -- avertissement attendu dans la console
		vrai(inerte.Ancre == nil, "hors Workspace : poignée sans Ancre")
		egal(inerte:EstActive(), false, "hors Workspace : poignée inerte")
		inerte:Figer(true)
		inerte:Arreter()
		inerte:Detruire()
		egal(VFX.Jouer("Impact", Instance.new("Attachment")):EstActive(), false, "Attachment orphelin : inerte")
		egal(restantes(), avant, "aucune instance créée")
		orpheline:Destroy()
	end)

	test("Erreurs : arguments et recettes invalides, rien de créé", function()
		local avant = #CollectionService:GetTagged(TAG)
		-- BasePart et non Part : les propriétés d'une table sont invariantes (OptionsVFX.Parent attend BasePart).
		local orpheline: BasePart = Instance.new("Part")
		local nan = math.huge * 0
		local p = pos(0, 0.5, 0)
		local sol: BasePart = scene.Sol
		echoueAvec(function()
			VFX.Jouer("Inconnue", p)
		end, "recette inconnue", "recette inconnue")
		echoueAvec(function()
			VFX.Jouer(5 :: any, p)
		end, "nom de recette", "nom non texte")
		echoueAvec(function()
			VFX.Jouer("Impact", "ici" :: any)
		end, "Vector3 ou CFrame attendu", "cible texte")
		echoueAvec(function()
			VFX.Jouer("Impact", Vector3.new(nan, 0, 0))
		end, "non fini", "cible NaN")
		echoueAvec(function()
			VFX.Jouer("Impact", p, 5 :: any)
		end, "options doit être une table", "options non table")
		echoueAvec(function()
			VFX.Jouer("Impact", p, { Parent = sol, Couleur = "rouge" } :: any)
		end, "Couleur", "Couleur texte")
		echoueAvec(function()
			VFX.Jouer("Impact", p, { Parent = sol, Taille = nan })
		end, "Taille", "Taille NaN")
		echoueAvec(function()
			VFX.Jouer("Impact", p, { Parent = sol, Normale = Vector3.zero })
		end, "Normale", "Normale nulle")
		echoueAvec(function()
			VFX.Jouer("Impact", p, { Parent = orpheline })
		end, "Parent", "Parent hors Workspace")
		echoueAvec(function()
			VFX.Jouer("Impact", p, { Parent = sol, Conserver = "oui" } :: any)
		end, "Conserver", "Conserver non booléen")
		echoueAvec(function()
			VFX.Jouer("Rayon", p, { Parent = sol, Vers = "là" } :: any)
		end, "Vers", "Vers texte")
		echoueAvec(function()
			VFX.Jouer("Rayon", p, { Parent = sol })
		end, "obligatoire", "Rayon sans Vers")
		echoueAvec(function()
			VFX.Jouer("Trainee", p, { Parent = sol })
		end, "requise", "Trainee sur une position")
		echoueAvec(function()
			VFX.Jouer("Eclair", p, { Parent = sol, Vers = p })
		end, "confondus", "Eclair de longueur nulle")
		egal(#CollectionService:GetTagged(TAG), avant, "aucune racine laissée par les erreurs")
		orpheline:Destroy()

		local tolere = jouer("Impact", p, { Parent = sol, Inconnue = 1 }) -- avertissement attendu
		egal(tolere:EstActive(), true, "option inconnue : ignorée sans erreur")
		tolere:Detruire()
	end)

	test("Mise à l'échelle : Taille, Intensite et leurs bornes", function()
		local reduit = mouvementReduit()
		local poignee, racines = jouer("Aura", pos(-3, 0.5, -4), { Parent = scene.Sol, Taille = 2, Intensite = 4 })
		local t = verifierClasses(racines, {
			{ "ParticleEmitter", "Grains" },
			{ "ParticleEmitter", "Lueur" },
			{ "PointLight", "Lumiere" },
		}, "Aura × 2")
		local grains: ParticleEmitter = t["ParticleEmitter:Grains"]
		local lumiere: PointLight = t["PointLight:Lumiere"]
		proche(grains.Rate, 88, 0.01, "Rate × Intensite (22 × 4)")
		proche(t["ParticleEmitter:Lueur"].Rate, 12, 0.01, "Rate de la lueur (3 × 4)")
		proche(grains.Size.Keypoints[2].Value, 0.7, 0.001, "Size × Taille (0,35 × 2)")
		proche(grains.Speed.Max, 1.2, 0.001, "Speed × Taille (0,6 × 2)")
		proche(grains.Acceleration.Y, 10, 0.001, "Acceleration × Taille (5 × 2)")
		proche(lumiere.Range, 20, 0.01, "Range × Taille (10 × 2)")
		local brillance = 1.2 * 2 * (if reduit then 0.5 else 1) -- √4 = 2 ; moitié si « Réduire les animations »
		proche(lumiere.Brightness, brillance, 0.01, "Brightness × √Intensite")
		poignee:Arreter(true)

		local borne, racinesBorne = jouer("Etincelles", pos(0, 0.5, -4), { Parent = scene.Sol, Taille = 100 })
		local tb = verifierClasses(racinesBorne, {
			{ "ParticleEmitter", "Etincelles" },
			{ "PointLight", "Flash" },
		}, "Etincelles × 100")
		proche(tb["ParticleEmitter:Etincelles"].Size.Keypoints[1].Value, 0.22 * 20, 0.001, "Taille bornée à 20")
		proche(tb["PointLight:Flash"].Range, 60, 0.01, "Range bornée à 60")
		borne:Arreter(true)
		local intense, racinesIntense = jouer("Aura", scene.Mannequin, { Intensite = 10 })
		local ti = verifierClasses(racinesIntense, { { "ParticleEmitter", "Grains" } }, "Aura intensité 10")
		proche(ti["ParticleEmitter:Grains"].Rate, 88, 0.01, "Intensite bornée à 4")
		intense:Arreter(true)
	end)

	test("Couleur : Color3 → dégradé, ColorSequence telle quelle", function()
		local rouge = Color3.fromRGB(255, 0, 0)
		local poignee, racines = jouer("Etincelles", pos(-6, 0.5, -4), { Parent = scene.Sol, Couleur = rouge })
		local t = verifierClasses(racines, {
			{ "ParticleEmitter", "Etincelles" },
			{ "PointLight", "Flash" },
		}, "Etincelles rouges")
		local cles = t["ParticleEmitter:Etincelles"].Color.Keypoints
		egal(#cles, 3, "dégradé à 3 points")
		memeCouleur(cles[2].Value, rouge, "couleur au milieu du dégradé")
		memeCouleur(cles[1].Value, rouge:Lerp(Color3.new(1, 1, 1), 0.55), "début éclairci")
		memeCouleur(t["PointLight:Flash"].Color, rouge, "lumière de la couleur choisie")
		poignee:Arreter(true)

		local vert, bleu = Color3.fromRGB(0, 255, 0), Color3.fromRGB(0, 0, 255)
		local sequence = ColorSequence.new(vert, bleu)
		local autre, racinesAutre = jouer("Impact", pos(-6, 0.5, -4), { Parent = scene.Sol, Couleur = sequence })
		local ta = verifierClasses(racinesAutre, {
			{ "ParticleEmitter", "Etincelles" },
			{ "PointLight", "Flash" },
		}, "Impact séquence")
		local clesAutre = ta["ParticleEmitter:Etincelles"].Color.Keypoints
		egal(#clesAutre, 2, "ColorSequence gardée telle quelle")
		memeCouleur(clesAutre[1].Value, vert, "premier point")
		memeCouleur(ta["PointLight:Flash"].Color, vert:Lerp(bleu, 0.5), "lumière = milieu de la séquence")
		autre:Arreter(true)
	end)

	test("Emettre : attributs EmitCount / EmitDelay, arguments", function()
		local gabarit = nouvellePart("Gabarit", Vector3.one, ORIGINE * CFrame.new(0, 3, 4), Color3.new(), scene.Dossier)
		gabarit.Transparency = 1
		local function emetteur(nom: string, parent: Instance, nombre: number?, delai: number?): ParticleEmitter
			local e = Instance.new("ParticleEmitter")
			e.Name = nom
			e.Enabled = false
			e.Rate = 0
			if nombre then
				e:SetAttribute("EmitCount", nombre)
			end
			if delai then
				e:SetAttribute("EmitDelay", delai)
			end
			e.Parent = parent
			return e
		end
		local attache = Instance.new("Attachment")
		attache.Parent = gabarit
		local avecNombre = emetteur("AvecNombre", gabarit, 20)
		local sansNombre = emetteur("SansNombre", gabarit)
		local differe = emetteur("Differe", attache, 5, 0.1)
		local invalide = emetteur("Invalide", gabarit, -3)
		VFX.Emettre(gabarit)
		VFX.Emettre(gabarit, 2)
		VFX.Emettre(gabarit, 0)
		VFX.Emettre(avecNombre) -- le conteneur peut être l'émetteur lui-même
		egal(avecNombre.Enabled, false, "rafale sans activer l'émetteur")
		egal(sansNombre.Enabled, false, "émetteur sans EmitCount non touché")
		egal(differe.Enabled, false, "émetteur différé non activé")
		egal(invalide.Enabled, false, "EmitCount négatif ignoré")
		echoue(function()
			VFX.Emettre(5 :: any)
		end, "conteneur non Instance")
		echoue(function()
			VFX.Emettre(gabarit, -1)
		end, "multiplicateur négatif")
		echoue(function()
			VFX.Emettre(gabarit, math.huge * 0)
		end, "multiplicateur NaN")
		VFX.Emettre(gabarit)
		gabarit:Destroy() -- rafale différée en attente : ne doit lever aucune erreur
		task.wait(0.2)
	end)

	test("Definir : recette personnalisée jouée, noms invalides, recette qui échoue", function()
		local construite = false
		VFX.Definir("TestKit_Recette", function(ctx): any
			construite = true
			local e = ctx:Emetteur("Grain")
			e.Lifetime = NumberRange.new(0.3)
			e:SetAttribute("EmitCount", 3)
			return {}
		end)
		egal(VFX.Existe("TestKit_Recette"), true, "Existe après Definir")
		vrai(table.find(VFX.Lister(), "TestKit_Recette") ~= nil, "Lister après Definir")
		local poignee, racines = jouer("TestKit_Recette", pos(3, 0.5, -4), { Parent = scene.Sol })
		egal(construite, true, "recette appelée")
		verifierClasses(racines, { { "ParticleEmitter", "Grain" } }, "recette perso")
		attendreFin(poignee, 2, "recette perso (rafale)")
		toutesDetruites(racines, "recette perso")

		local function vide(_ctx): any
			return {}
		end
		echoue(function()
			VFX.Definir("", vide)
		end, "nom vide")
		echoue(function()
			VFX.Definir("avec espace", vide)
		end, "nom avec espace")
		echoue(function()
			VFX.Definir(string.rep("a", VFX.Limites.NOM_MAX + 1), vide)
		end, "nom trop long")
		echoue(function()
			VFX.Definir("PasUneFonction", 5 :: any)
		end, "recette non fonction")

		VFX.Definir("TestKit_Casse", function(ctx): any
			ctx:Emetteur("Orphelin")
			if ctx.Taille > 0 then
				error("échec volontaire", 0)
			end
			return {}
		end)
		local avant = #CollectionService:GetTagged(TAG)
		local sol: BasePart = scene.Sol -- OptionsVFX.Parent attend BasePart exactement (propriétés invariantes)
		echoueAvec(function()
			VFX.Jouer("TestKit_Casse", pos(3, 0.5, -4), { Parent = sol })
		end, "échec volontaire", "recette qui échoue")
		egal(#CollectionService:GetTagged(TAG), avant, "recette qui échoue : aucune instance laissée")
	end)

	test("Budget de lumières : LUMIERES_MAX allumées au plus", function()
		for _, poignee in suivies do
			poignee:Detruire() -- libère le budget du clone
		end
		local maximum = VFX.Limites.LUMIERES_MAX
		local auras: { Poignee } = {}
		local lumieres: { PointLight } = {}
		for _ = 1, maximum + 2 do
			local poignee, racines = jouer("Aura", scene.Mannequin)
			table.insert(auras, poignee)
			table.insert(lumieres, trouverDans(instancesDe(racines), "PointLight", "Lumiere"))
		end
		local allumees = 0
		for _, lumiere in lumieres do
			if lumiere.Enabled then
				allumees += 1
			end
		end
		egal(allumees, maximum, "lumières allumées")
		egal(lumieres[maximum + 1].Enabled, false, "au-delà du budget : lumière éteinte")
		egal(auras[maximum + 1]:EstActive(), true, "au-delà du budget : l'effet joue quand même")
		auras[1]:Arreter(true)
		auras[2]:Arreter(true)
		local suivante, racines = jouer("Aura", scene.Mannequin)
		egal(trouverDans(instancesDe(racines), "PointLight", "Lumiere").Enabled, true, "budget libéré")
		suivante:Arreter(true)
		for _, poignee in auras do
			poignee:Arreter(true)
		end
		egal(restantes(), 0, "racines restantes")
	end)

	test("NettoyerTout et FigerTout", function()
		local etrangers = 0
		for _, racine in CollectionService:GetTagged(TAG) do
			if racine:GetAttribute(ATTRIBUT) ~= true then
				etrangers += 1
			end
		end
		if etrangers > 0 then
			ignorer(`{etrangers} racine(s) d'effets du jeu actives : NettoyerTout et FigerTout les toucheraient`)
		end
		local aura, racinesAura = jouer("Aura", scene.Mannequin)
		local fumee = jouer("Fumee", pos(-9, 0.5, -4), { Parent = scene.Sol })
		local grains: ParticleEmitter = trouverDans(instancesDe(racinesAura), "ParticleEmitter", "Grains")
		vrai(VFX.FigerTout(true) >= 2, "FigerTout : racines touchées")
		egal(grains.TimeScale, 0, "FigerTout(true)")
		VFX.FigerTout(false)
		egal(grains.TimeScale, 1, "FigerTout(false)")
		vrai(VFX.NettoyerTout() >= 2, "NettoyerTout : racines détruites")
		task.wait() -- Destroying peut être différé (SignalBehavior Deferred)
		egal(aura:EstActive(), false, "Aura terminée par NettoyerTout")
		egal(fumee:EstActive(), false, "Fumee terminée par NettoyerTout")
		egal(restantes(), 0, "racines restantes")
	end)

	test("Sequences : constructeurs validés", function()
		local S = VFX.Sequences
		local n = S.Nombre({ { 0, 1 }, { 0.5, 2, 0.5 }, { 1, 0 } })
		egal(#n.Keypoints, 3, "Nombre : points")
		proche(n.Keypoints[2].Envelope, 0.5, 0.001, "Nombre : enveloppe")
		echoue(function()
			S.Nombre({ { 0, 1 } })
		end, "un seul point")
		echoue(function()
			S.Nombre({ { 0.1, 1 }, { 1, 0 } })
		end, "premier temps ≠ 0")
		echoue(function()
			S.Nombre({ { 0, 1 }, { 0.6, 1 }, { 0.4, 1 }, { 1, 0 } })
		end, "temps décroissant")
		-- Composantes hors de [0, 1] voulues (Sequences.Couleur doit les borner) : en variables, car Selene signale
		-- tout littéral hors bornes passé à Color3.new (confusion supposée avec fromRGB).
		local trop, negatif = 2, -1
		local c = S.Couleur({ { 0, Color3.new(trop, negatif, 0.5) }, { 1, Color3.new(0, 0, 0) } })
		memeCouleur(c.Keypoints[1].Value, Color3.new(1, 0, 0.5), "Couleur bornée à [0, 1]")
		egal(#S.Fondu(0.1, 0.3).Keypoints, 4, "Fondu : entrée, palier, sortie")
		echoue(function()
			S.Fondu(0.6, 0.6)
		end, "Fondu : entree + sortie > 1")
		echoue(function()
			S.Constante(math.huge)
		end, "Constante infinie")
	end)

	test("Precharger : texture Etincelle chargée", function()
		local statuts = VFX.Precharger()
		local statut = statuts[VFX.Textures.Etincelle]
		vrai(statut ~= nil, "statut de la texture Etincelle")
		vrai(statut ~= Enum.AssetFetchStatus.Failure, `chargement de la texture Etincelle ({tostring(statut)})`)
	end)

	test("Reseau : Initialiser et Diffuser refusés hors serveur en jeu", function()
		local Reseau = chargerReseau()
		echoueAvec(function()
			Reseau.Initialiser()
		end, "serveur en jeu uniquement", "Initialiser")
		echoueAvec(function()
			Reseau.Diffuser("Impact", Vector3.zero)
		end, "serveur en jeu uniquement", "Diffuser")
	end)

	test("Reseau.Ecouter : idempotent, Arreter", function()
		if contexte ~= "Client" then
			ignorer("Client uniquement")
		end
		if not remotesPresents() then
			ignorer("remotes absents : le serveur du jeu n'a pas appelé Reseau.Initialiser")
		end
		local Reseau = chargerReseau()
		local arret = Reseau.Ecouter()
		vrai(Reseau.Ecouter() == arret, "second appel : même fonction d'arrêt")
		arret()
		local encore = Reseau.Ecouter()
		encore()
	end)
end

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

-- Nettoyage, même après des échecs : poignées détruites, racines marquées et scène supprimées.
for _, poignee in suivies do
	pcall(function()
		poignee:Detruire()
	end)
end
local fuites = restantes()
if fuites > 0 then
	table.insert(echecs, `- nettoyage final : {fuites} racine(s) d'effet encore présentes avant destruction forcée`)
	total += 1
end
local dossierFinal = dossierScene
if dossierFinal then
	dossierFinal:Destroy()
end
pcall(nettoyerRestes) -- racines marquées restantes, _TestsKits supprimé s'il est vide
clone:Destroy()

local entete = `TestVFX : {reussis}/{total} OK — {contexte}`
if #ignores > 0 then
	entete ..= ` (ignorés : {table.concat(ignores, " ; ")})`
end
table.insert(echecs, 1, entete)
return table.concat(echecs, "\n")
