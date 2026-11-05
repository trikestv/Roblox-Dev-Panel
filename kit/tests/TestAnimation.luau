--!strict
-- TestAnimation : test réel du kit Animation (ReplicatedStorage.Kit.Animation). Chunk à passer tel quel à
-- execute_luau (MCP Studio).
--
-- datamodel_type (lancer les deux pour tout couvrir) :
--   · "Server" pendant un playtest (start_stop_play) — conseillé : lecture réelle des pistes, marqueurs, mort du
--     Humanoid, Procedural (Heartbeat, PreSimulation, TweenService), Recul d'un joint, Apercu.Figer. Apercu.Poser
--     y est refusé (vérifié). Apercu.Rig (avatar par défaut) doit y réussir.
--   · "Edit" : données, ID temporaire, Apercu.Poser/Reinitialiser (Animator:StepAnimations, niveau plugin) et
--     captures. Pistes avancées par StepAnimations : un marqueur non déclenché ainsi est « ignoré ». Si Heartbeat,
--     PreSimulation ou TweenService ne tournent pas en Edit, les cas Procedural concernés sont « ignorés ».
--   · "Client" (playtest) : comme Server, plus le Recul caméra ; Apercu.Rig peut y être refusé (rig de blocs).
-- Prérequis : ReplicatedStorage.Kit.Animation dans la place (copie du kit synchronisée par Script Sync).
-- Isolation : kit chargé depuis un clone (cache de require d'execute_luau contourné) ; tout est créé sous
-- Workspace._TestsKits.Animation (Archivable = false, rig et blocs en l'air vers (0, 60, -40)), détruit à la fin
-- même en cas d'échec (_TestsKits aussi s'il est vide). Rien d'existant n'est modifié (Ids.luau seulement lu).
-- Durée : ~10 s (Server), ~5 s (Edit).
-- Résultat : « TestAnimation : <ok>/<total> OK » (+ ignorés) puis une ligne « - <nom> : <message> » par échec.
--
-- Captures (screen_capture), en Edit (ou Client) : mettre GARDER_RIG = true et TEMPS_CAPTURE = 0, lancer, puis
-- capturer avec les vues « Face » et « TroisQuarts » renvoyées (position caméra + point visé) ; recommencer avec
-- TEMPS_CAPTURE = 0.45 puis 1.0 ; finir par une passe GARDER_RIG = false (nettoyage). Attendu pour Salut :
--   · 0 s : pose de repos, bras le long du corps, tête droite.
--   · 0,45 s : bras DROIT du personnage (à gauche de l'image vue de face) levé sur le côté, un peu au-dessus de
--     l'horizontale (100°), avant-bras replié vers le haut, main dans l'axe ; tête légèrement inclinée vers la
--     droite du personnage. Bras gauche et jambes au repos.
--   · 1,0 s : même bras levé, avant-bras plus ouvert (milieu du geste de la main, ~75° au coude) ; tête inclinée.
-- À juger : aucune partie détachée ou retournée, coude qui plie dans le bon sens (pas vers l'arrière), épaule
-- sans torsion. Fluidité du geste : demander l'avis de l'utilisateur (Claude ne voit que des images fixes).

local HttpService = game:GetService("HttpService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

-- true : garde le rig figé sur Salut à TEMPS_CAPTURE pour screen_capture (relancer avec false pour nettoyer).
local GARDER_RIG = false
local TEMPS_CAPTURE = 0.45

local NOM_DOSSIER = "_TestsKits"
local NOM_SCENE = "Animation" -- sous-dossier de ce test (les autres tests de kits partagent _TestsKits)
local ORIGINE = Vector3.new(0, 60, -40) -- point au sol sous le rig ; blocs Procedural à sa droite

type ModuleAnimation = typeof(require(ReplicatedStorage.Kit.Animation))
type Def = typeof(((nil :: any) :: ModuleAnimation).Poses.Salut)
type Image = typeof(((nil :: any) :: ModuleAnimation).Poses.Salut.Images[1])
type Cas = { nom: string, fn: () -> () }

-- IsRunning et non IsEdit : IsEdit exige une capacité plugin (Studio 0.745).
local enEdit = not RunService:IsRunning()
local estServeur = not enEdit and RunService:IsServer()
local estClient = not enEdit and RunService:IsClient()
local contexte = if enEdit then "Edit" elseif estServeur then "Server" else "Client"

local dossierKit = ReplicatedStorage:FindFirstChild("Kit")
local sourceAnimation = if dossierKit then dossierKit:FindFirstChild("Animation") else nil
local moduleSource: ModuleScript
if sourceAnimation and sourceAnimation:IsA("ModuleScript") then
	moduleSource = sourceAnimation
else
	return "TestAnimation : 0/1 OK\n- prérequis : ReplicatedStorage.Kit.Animation introuvable (copier kit/Animation)"
end

-- Clone : contourne le cache de require d'execute_luau (les enfants se requièrent par script.Parent).
local clone = moduleSource:Clone()
local charge, chargement = pcall(require, clone)
if not charge then
	clone:Destroy()
	return `TestAnimation : 0/1 OK\n- require : {tostring(chargement)}`
end
local A: ModuleAnimation = chargement
local R15 = A.R15
local Sequence = A.Sequence
local Poses = A.Poses
local Apercu = A.Apercu
local Joueur = A.Joueur
local Procedural = A.Procedural

-- Sous-dossier propre à ce test : _TestsKits est partagé (scène gardée de TestVFX, par exemple).
local racineExistante = Workspace:FindFirstChild(NOM_DOSSIER)
local racineTests: Instance
if racineExistante then
	racineTests = racineExistante
else
	local nouvelle = Instance.new("Folder")
	nouvelle.Name = NOM_DOSSIER
	nouvelle.Archivable = false -- jamais sauvegardé avec la place
	nouvelle.Parent = Workspace
	racineTests = nouvelle
end
local ancien = racineTests:FindFirstChild(NOM_SCENE)
if ancien then
	ancien:Destroy() -- reste d'une passe GARDER_RIG
end
-- Instance et non Folder : les options du kit (OptionsRig.Parent…) attendent Instance? exactement (propriétés de table
-- invariantes pour le vérificateur).
local dossier: Instance = Instance.new("Folder")
dossier.Name = NOM_SCENE
dossier.Archivable = false
dossier.Parent = racineTests

local I = CFrame.identity
local R = Poses.Rotation
local V = Vector3.new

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

local function ecartCF(a: CFrame, b: CFrame): number
	local ca = { a:GetComponents() }
	local cb = { b:GetComponents() }
	local ecart = 0
	for i = 1, 12 do
		ecart = math.max(ecart, math.abs(ca[i] - cb[i]))
	end
	return ecart
end

local function texteCF(cf: CFrame): string
	local rx, ry, rz = cf:ToEulerAnglesXYZ()
	local position = string.format("(%.3f, %.3f, %.3f)", cf.X, cf.Y, cf.Z)
	local rotation = string.format("(%.1f°, %.1f°, %.1f°)", math.deg(rx), math.deg(ry), math.deg(rz))
	return `pos {position} rot XYZ {rotation}`
end

local function procheCF(obtenu: CFrame, attendu: CFrame, tolerance: number, quoi: string)
	if ecartCF(obtenu, attendu) > tolerance then
		error(`{quoi} : attendu {texteCF(attendu)}, obtenu {texteCF(obtenu)}`, 0)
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

-- ===== Rig de test =====

-- Rig R15 de blocs, mêmes valeurs que tests/blender/fixtures/r15_description.json (repères de joints alignés
-- sur le personnage, positions relatives à HumanoidRootPart). Pieds à 3 studs sous le centre de la racine.
type PieceRig = { nom: string, taille: Vector3, position: Vector3, joint: Vector3? }
local PIECES: { PieceRig } = {
	{ nom = "HumanoidRootPart", taille = V(2, 2, 1), position = V(0, 0, 0) },
	{ nom = "LowerTorso", taille = V(2, 0.4, 1), position = V(0, -0.8, 0), joint = V(0, -0.8, 0) },
	{ nom = "UpperTorso", taille = V(2, 1.6, 1), position = V(0, 0.2, 0), joint = V(0, -0.6, 0) },
	{ nom = "Head", taille = V(1.2, 1.2, 1.2), position = V(0, 1.6, 0), joint = V(0, 1, 0) },
	{ nom = "RightUpperArm", taille = V(1, 1.2, 1), position = V(1.5, 0.4, 0), joint = V(1, 0.8, 0) },
	{ nom = "RightLowerArm", taille = V(1, 0.8, 1), position = V(1.5, -0.6, 0), joint = V(1.5, -0.2, 0) },
	{ nom = "RightHand", taille = V(1, 0.4, 1), position = V(1.5, -1.2, 0), joint = V(1.5, -1, 0) },
	{ nom = "LeftUpperArm", taille = V(1, 1.2, 1), position = V(-1.5, 0.4, 0), joint = V(-1, 0.8, 0) },
	{ nom = "LeftLowerArm", taille = V(1, 0.8, 1), position = V(-1.5, -0.6, 0), joint = V(-1.5, -0.2, 0) },
	{ nom = "LeftHand", taille = V(1, 0.4, 1), position = V(-1.5, -1.2, 0), joint = V(-1.5, -1, 0) },
	{ nom = "RightUpperLeg", taille = V(1, 1, 1), position = V(0.5, -1.5, 0), joint = V(0.5, -1, 0) },
	{ nom = "RightLowerLeg", taille = V(1, 0.8, 1), position = V(0.5, -2.4, 0), joint = V(0.5, -2, 0) },
	{ nom = "RightFoot", taille = V(1, 0.2, 1), position = V(0.5, -2.9, 0), joint = V(0.5, -2.8, 0) },
	{ nom = "LeftUpperLeg", taille = V(1, 1, 1), position = V(-0.5, -1.5, 0), joint = V(-0.5, -1, 0) },
	{ nom = "LeftLowerLeg", taille = V(1, 0.8, 1), position = V(-0.5, -2.4, 0), joint = V(-0.5, -2, 0) },
	{ nom = "LeftFoot", taille = V(1, 0.2, 1), position = V(-0.5, -2.9, 0), joint = V(-0.5, -2.8, 0) },
}

local function construireRig(nom: string, decalage: Vector3): Model
	local modele = Instance.new("Model")
	modele.Name = nom
	local base = CFrame.new(ORIGINE + decalage + Vector3.new(0, 3, 0))
	local parties: { [string]: Part } = {}
	local positions: { [string]: Vector3 } = {}
	for _, piece in PIECES do
		local estRacine = piece.nom == R15.RACINE
		local estDroite = string.find(piece.nom, "Right", 1, true) ~= nil
		local partie = Instance.new("Part")
		partie.Name = piece.nom
		partie.Size = piece.taille
		partie.CFrame = base * CFrame.new(piece.position)
		partie.Anchored = estRacine
		partie.CanCollide = false
		partie.CanQuery = false
		partie.CanTouch = false
		partie.Transparency = if estRacine then 1 else 0
		partie.Color = if estDroite then Color3.fromRGB(200, 80, 80) else Color3.fromRGB(160, 160, 170)
		partie.Parent = modele
		parties[piece.nom] = partie
		positions[piece.nom] = piece.position
	end
	for _, piece in PIECES do
		local joint = piece.joint
		local parent = R15.Parent(piece.nom)
		if joint and parent then
			local motor = Instance.new("Motor6D")
			motor.Name = R15.JOINTS[piece.nom]
			motor.Part0 = parties[parent]
			motor.Part1 = parties[piece.nom]
			motor.C0 = CFrame.new(joint - positions[parent])
			motor.C1 = CFrame.new(joint - piece.position)
			motor.Parent = parties[piece.nom]
		end
	end
	modele.PrimaryPart = parties[R15.RACINE]
	local humanoide = Instance.new("Humanoid")
	humanoide.RigType = Enum.HumanoidRigType.R15
	Instance.new("Animator").Parent = humanoide
	humanoide.Parent = modele
	modele.Parent = dossier
	return modele
end

-- Rig utilisé par les cas : l'avatar d'Apercu.Rig s'il a pu être créé, sinon un rig de blocs.
local rig: Model? = nil
local function obtenirRig(): Model
	local actuel = rig
	if actuel and actuel.Parent then
		return actuel
	end
	local nouveau = construireRig("RigTest", Vector3.zero)
	rig = nouveau
	return nouveau
end

local function humanoideDe(modele: Model): Humanoid
	local humanoide = modele:FindFirstChildOfClass("Humanoid")
	if humanoide == nil then
		error(`{modele:GetFullName()} : aucun Humanoid`, 0)
	end
	return humanoide :: Humanoid
end

local function animateurDe(modele: Model): Animator
	local animateur = humanoideDe(modele):FindFirstChildOfClass("Animator")
	if animateur == nil then
		error(`{modele:GetFullName()} : aucun Animator sous le Humanoid`, 0)
	end
	return animateur :: Animator
end

local function racineDe(modele: Model): BasePart
	local racine = modele:FindFirstChild(R15.RACINE)
	if racine == nil or not racine:IsA("BasePart") then
		error(`{modele:GetFullName()} : HumanoidRootPart introuvable`, 0)
	end
	return racine :: BasePart
end

local function articulation(modele: Model, partie: string): Instance
	local trouvee = R15.Articulations(modele)[partie]
	if trouvee == nil then
		error(`{modele:GetFullName()} : aucune articulation pour {partie}`, 0)
	end
	return trouvee.Instance :: Instance
end

local function transformDe(joint: Instance): CFrame
	if joint:IsA("Motor6D") then
		return (joint :: Motor6D).Transform
	elseif joint:IsA("AnimationConstraint") then
		return (joint :: AnimationConstraint).Transform
	end
	error(`{joint:GetFullName()} : Motor6D ou AnimationConstraint attendu`, 0)
end

-- Pistes : en Edit, l'Animator n'avance que par StepAnimations (niveau plugin) ; en jeu, attente réelle.
local function avancer(animateur: Animator, secondes: number, condition: () -> boolean): boolean
	if not enEdit then
		return attendreQue(secondes, condition)
	end
	local pas = 1 / 30
	for _ = 1, math.ceil(secondes / pas) do
		local ok = pcall(function()
			animateur:StepAnimations(pas)
		end)
		if not ok then
			return false
		end
		task.wait() -- signaux différés (marqueurs)
		if condition() then
			return true
		end
	end
	return condition()
end

local function bloc(nom: string, taille: Vector3, decalage: Vector3): Part
	local partie = Instance.new("Part")
	partie.Name = nom
	partie.Size = taille
	partie.CFrame = CFrame.new(ORIGINE + Vector3.new(10, 3, 0) + decalage)
	partie.Anchored = true
	partie.CanCollide = false
	partie.CanQuery = false
	partie.CanTouch = false
	partie.Parent = dossier
	return partie
end

-- ===== Vérification d'une KeyframeSequence =====

local function trier(images: { Image }): { Image }
	local copie = table.clone(images)
	table.sort(copie, function(a: Image, b: Image): boolean
		return a.Temps < b.Temps
	end)
	return copie
end

local function keyframesTriees(clip: KeyframeSequence): { Keyframe }
	local liste: { Keyframe } = {}
	for _, instance in clip:GetKeyframes() do
		if instance:IsA("Keyframe") then
			table.insert(liste, instance :: Keyframe)
		end
	end
	table.sort(liste, function(a: Keyframe, b: Keyframe): boolean
		return a.Time < b.Time
	end)
	return liste
end

-- Instants attendus (images, image finale ajoutée à Duree, Keyframes vides des marqueurs) et poses clés.
local function instantsAttendus(def: Def): ({ number }, { [number]: { [string]: CFrame } })
	local images = trier(def.Images)
	local parTemps: { [number]: { [string]: CFrame } } = {}
	local temps: { number } = {}
	for _, image in images do
		parTemps[image.Temps] = image.Poses
		table.insert(temps, image.Temps)
	end
	local dernier = images[#images].Temps
	local duree = Sequence.Duree(def)
	if duree > dernier then
		-- Boucle : première clé de chaque partie ; sinon : dernière clé.
		local finale: { [string]: CFrame } = {}
		for _, image in images do
			for partie, cf in image.Poses do
				local dejaPosee: CFrame? = finale[partie] -- annoté : la lecture d'un dictionnaire peut rendre nil
				if not def.Boucle or dejaPosee == nil then
					finale[partie] = cf
				end
			end
		end
		parTemps[duree] = finale
		table.insert(temps, duree)
	end
	if def.Marqueurs then -- Marqueurs est optionnel : « def.Marqueurs or {} » donnerait une union non itérable
		for _, marqueur in def.Marqueurs do
			if parTemps[marqueur.Temps] == nil then
				parTemps[marqueur.Temps] = {}
				table.insert(temps, marqueur.Temps)
			end
		end
	end
	table.sort(temps)
	return temps, parTemps
end

-- Poses clés (Weight > 0) d'une Keyframe ; vérifie l'imbrication R15 et les Poses de structure.
local function posesDe(keyframe: Keyframe, quoi: string): { [string]: Pose }
	local cles: { [string]: Pose } = {}
	local parents = R15.Parents()
	local function parcourir(instance: Instance, parent: string?)
		if not instance:IsA("Pose") then
			error(`{quoi} : {instance.ClassName} inattendue dans l'arbre des Poses`, 0)
		end
		local pose = instance :: Pose
		if parent == nil then
			egal(pose.Name, R15.RACINE, `{quoi} : Pose racine`)
		else
			egal(parents[pose.Name], parent, `{quoi} : parent de la Pose {pose.Name}`)
		end
		local enfants = pose:GetSubPoses()
		if pose.Weight > 0 then
			egal(pose.Weight, 1, `{quoi} : Weight de {pose.Name}`)
			local doublon: Pose? = cles[pose.Name] -- annoté : la lecture d'un dictionnaire peut rendre nil
			vrai(doublon == nil, `{quoi} : Pose {pose.Name} en double`)
			cles[pose.Name] = pose
		else
			vrai(#enfants > 0, `{quoi} : Pose de structure {pose.Name} sans enfant`)
			vrai(ecartCF(pose.CFrame, I) < 1e-6, `{quoi} : Pose de structure {pose.Name} non identité`)
		end
		for _, enfant in enfants do
			parcourir(enfant, pose.Name)
		end
	end
	local racines = keyframe:GetPoses()
	vrai(#racines <= 1, `{quoi} : {#racines} Poses racines (une seule attendue)`)
	for _, racine in racines do
		parcourir(racine, nil)
	end
	return cles
end

local function verifierClip(def: Def, clip: KeyframeSequence)
	vrai(clip:IsA("KeyframeSequence"), "KeyframeSequence attendue")
	egal(clip.Name, def.Nom, "Name du clip")
	egal(clip.Loop, def.Boucle, `{def.Nom} : Loop`)
	egal(clip.Priority, def.Priorite, `{def.Nom} : Priority`)
	local temps, parTemps = instantsAttendus(def)
	local keyframes = keyframesTriees(clip)
	egal(#keyframes, #temps, `{def.Nom} : nombre de Keyframes`)
	local nbMarqueurs = 0
	for i, keyframe in keyframes do
		local t = temps[i]
		local quoi = `{def.Nom} à {t} s`
		proche(keyframe.Time, t, 1e-4, `{def.Nom} : Time de la Keyframe {i}`)
		local cles = posesDe(keyframe, quoi)
		local n = 0
		for partie, cf in parTemps[t] do
			n += 1
			local pose: Pose? = cles[partie] -- annoté : la lecture d'un dictionnaire peut rendre nil
			if pose == nil then
				error(`{quoi} : Pose clé {partie} absente`, 0)
			end
			procheCF(pose.CFrame, cf, 1e-4, `{quoi} : CFrame de {partie}`)
		end
		local trouvees = 0
		for _ in cles do
			trouvees += 1
		end
		egal(trouvees, n, `{quoi} : nombre de Poses clés`)
		nbMarqueurs += #keyframe:GetMarkers()
	end
	-- Marqueurs est optionnel : « def.Marqueurs or {} » donnerait une union non itérable.
	local marqueurs = def.Marqueurs
	egal(nbMarqueurs, if marqueurs then #marqueurs else 0, `{def.Nom} : nombre de KeyframeMarker`)
	if marqueurs then
		for _, marqueur in marqueurs do
			local trouve = false
			for _, keyframe in keyframes do
				if math.abs(keyframe.Time - marqueur.Temps) < 1e-4 then
					for _, instance in keyframe:GetMarkers() do
						local km = instance :: KeyframeMarker
						if km.Name == marqueur.Nom and km.Value == (marqueur.Valeur or "") then
							trouve = true
						end
					end
				end
			end
			vrai(trouve, `{def.Nom} : KeyframeMarker « {marqueur.Nom} » à {marqueur.Temps} s`)
		end
	end
end

-- Compare deux définitions (images triées) : temps, poses, marqueurs ; styles et noms d'images si `styles`.
local function comparerDefs(a: Def, b: Def, styles: boolean, quoi: string)
	egal(b.Nom, a.Nom, `{quoi} : Nom`)
	egal(b.Boucle, a.Boucle, `{quoi} : Boucle`)
	egal(b.Priorite, a.Priorite, `{quoi} : Priorite`)
	proche(Sequence.Duree(b), Sequence.Duree(a), 1e-4, `{quoi} : Duree`)
	local ia, ib = trier(a.Images), trier(b.Images)
	egal(#ib, #ia, `{quoi} : nombre d'images`)
	for i, image in ia do
		local autre = ib[i]
		proche(autre.Temps, image.Temps, 1e-4, `{quoi} : Temps de l'image {i}`)
		local n = 0
		for partie, cf in image.Poses do
			n += 1
			local cfB: CFrame? = autre.Poses[partie] -- annoté : la lecture d'un dictionnaire peut rendre nil
			if cfB == nil then
				error(`{quoi}, image {i} : pose {partie} perdue`, 0)
			end
			procheCF(cfB, cf, 1e-4, `{quoi}, image {i} : {partie}`)
		end
		local nB = 0
		for _ in autre.Poses do
			nB += 1
		end
		egal(nB, n, `{quoi}, image {i} : nombre de poses`)
		if styles then
			egal(autre.Style, image.Style, `{quoi}, image {i} : Style`)
			egal(autre.Direction, image.Direction, `{quoi}, image {i} : Direction`)
			egal(autre.Nom, image.Nom, `{quoi}, image {i} : Nom`)
		end
	end
	-- Marqueurs est optionnel : « a.Marqueurs or {} » donnerait une union non itérable.
	local ma, mb = a.Marqueurs, b.Marqueurs
	egal(if mb then #mb else 0, if ma then #ma else 0, `{quoi} : nombre de marqueurs`)
	if ma and mb then
		for i, marqueur in ma do
			proche(mb[i].Temps, marqueur.Temps, 1e-4, `{quoi} : Temps du marqueur {i}`)
			egal(mb[i].Nom, marqueur.Nom, `{quoi} : Nom du marqueur {i}`)
			egal(mb[i].Valeur, marqueur.Valeur, `{quoi} : Valeur du marqueur {i}`)
		end
	end
end

local EXEMPLES: { Def } = { Poses.Salut, Poses.Attaque, Poses.IdleRespiration, Poses.SautDeJoie }

-- Définition valide minimale, modifiable (tests d'erreurs).
local function defBase(): any
	return {
		Nom = "TestErreur",
		Boucle = false,
		Priorite = Enum.AnimationPriority.Action,
		Images = {
			{ Temps = 0, Poses = { Head = I } },
			{ Temps = 0.5, Poses = { Head = R(10) } },
		},
	}
end

-- ===== Cas de test =====

local cas: { Cas } = {}
local function ajouter(nom: string, fn: () -> ())
	table.insert(cas, { nom = nom, fn = fn })
end

ajouter("R15 : hiérarchie, parties, joints, symétrie", function()
	egal(R15.Racine(), "HumanoidRootPart", "Racine")
	local parties = R15.Parties()
	egal(#parties, 15, "nombre de parties animables")
	local parents = R15.Parents()
	local vus: { [string]: boolean } = { [R15.RACINE] = true }
	for i, partie in parties do
		egal(partie, R15.PARTIES[i], `Parties()[{i}]`)
		local parent = parents[partie]
		vrai(parent ~= nil, `{partie} : parent connu`)
		vrai(vus[parent], `{partie} : parent {parent} listé avant l'enfant`)
		vus[partie] = true
		vrai(R15.JOINTS[partie] ~= nil, `{partie} : nom de joint`)
		-- Chaîne complète jusqu'à la racine, cohérente avec Parents.
		local chemin = R15.Chemin(partie)
		if chemin == nil then
			error(`{partie} : Chemin nil`, 0)
		end
		egal(chemin[1], R15.RACINE, `{partie} : début du chemin`)
		egal(chemin[#chemin], partie, `{partie} : fin du chemin`)
		for k = 2, #chemin do
			egal(parents[chemin[k]], chemin[k - 1], `{partie} : maillon {k} du chemin`)
		end
		-- Symétrie : la partie symétrique existe et son parent est le symétrique du parent.
		local sym = R15.Symetrique(partie)
		vrai(table.find(R15.PARTIES, sym) ~= nil, `{partie} : symétrique {sym} inconnu`)
		egal(parents[sym], R15.Symetrique(parent), `{partie} : parent du symétrique`)
		egal(R15.Symetrique(sym), partie, `{partie} : symétrie involutive`)
	end
	egal(R15.Parent(R15.RACINE), nil, "parent de la racine")
	egal(R15.Chemin("Queue"), nil, "chemin d'une partie inconnue")
	egal(#(R15.Chemin(R15.RACINE) or {}), 1, "chemin de la racine")
	egal(R15.Symetrique("Head"), "Head", "Head centrale")
	egal(R15.JOINTS.LowerTorso, "Root", "joint de LowerTorso")
	egal(R15.JOINTS.Head, "Neck", "joint de Head")
	vrai(table.isfrozen(R15.HIERARCHIE), "HIERARCHIE gelée")
	vrai(table.isfrozen(R15.HIERARCHIE.HumanoidRootPart), "HIERARCHIE gelée en profondeur")
	echoue("deux racines", "plusieurs racines", function()
		R15.Racine({ A = {}, B = {} })
	end)
	-- Hiérarchie personnalisée : ordre parent avant enfant.
	local liste = R15.Parties({ Base = { Bras = { Main = {} }, Tete = {} } })
	egal(#liste, 3, "Parties d'une hiérarchie perso")
	local iBras, iMain = table.find(liste, "Bras"), table.find(liste, "Main")
	vrai(iBras and iMain and iBras < iMain, "Bras avant Main")
end)

ajouter("Sequence.Creer : exemples Poses (Keyframes, temps, imbrication, marqueurs)", function()
	for _, def in EXEMPLES do
		local clip = Sequence.Creer(def)
		verifierClip(def, clip)
		egal(clip.Parent, nil, `{def.Nom} : clip non parenté`)
		clip:Destroy()
	end
	-- Salut en détail : 7 Keyframes, aucune jambe ni bras gauche, marqueur sur la Keyframe de 0,35 s.
	local salut = keyframesTriees(Sequence.Creer(Poses.Salut))
	egal(#salut, 7, "Salut : Keyframes")
	local temps = { 0, 0.35, 0.6, 0.85, 1.1, 1.35, 1.75 }
	for i, keyframe in salut do
		proche(keyframe.Time, temps[i], 1e-4, `Salut : Time {i}`)
		egal(keyframe.Name, "Keyframe", `Salut : nom de la Keyframe {i}`)
		local cles = posesDe(keyframe, `Salut {i}`)
		for _, absente in { "LeftUpperArm", "RightUpperLeg", "LeftFoot", "LowerTorso", "UpperTorso" } do
			egal(cles[absente], nil, `Salut {i} : {absente} ne doit pas être clé`)
		end
	end
	local marqueurs = salut[2]:GetMarkers()
	egal(#marqueurs, 1, "Salut : marqueurs à 0,35 s")
	egal((marqueurs[1] :: KeyframeMarker).Value, "BrasLeve", "Salut : Value du marqueur")
	-- IdleRespiration : Duree 3 > 1,5 et Boucle : image finale ajoutée à 3 s.
	local idle = keyframesTriees(Sequence.Creer(Poses.IdleRespiration))
	egal(#idle, 3, "IdleRespiration : Keyframes (2 images + finale)")
	proche(idle[3].Time, 3, 1e-4, "IdleRespiration : Time finale")
	-- SautDeJoie : marqueur à 0,3 s hors image → Keyframe vide « Marqueur », sans Pose.
	local saut = keyframesTriees(Sequence.Creer(Poses.SautDeJoie))
	egal(#saut, 6, "SautDeJoie : Keyframes (5 images + 1 vide)")
	-- Triées par temps : 0 ; 0,25 ; 0,3 (marqueur) ; 0,55… → la Keyframe vide est la 3e, pas la 2e.
	proche(saut[3].Time, 0.3, 1e-4, "SautDeJoie : Time de la Keyframe vide")
	egal(saut[3].Name, "Marqueur", "SautDeJoie : Keyframe vide")
	egal(#saut[3]:GetPoses(), 0, "SautDeJoie : Keyframe vide sans Pose")
	-- Options : ImageEnd, Nom d'image, hiérarchie personnalisée.
	local fin = keyframesTriees(Sequence.Creer(Poses.Attaque, { ImageEnd = true }))
	egal(fin[#fin].Name, "End", "ImageEnd : dernière Keyframe")
	egal(fin[1].Name, "Keyframe", "ImageEnd : première Keyframe")
	local defPerso: Def = {
		Nom = "Perso",
		Boucle = false,
		Priorite = Enum.AnimationPriority.Action,
		Images = {
			{ Temps = 0, Poses = { Main = I }, Nom = "Debut" },
			{ Temps = 1, Poses = { Main = R(0, 45) } },
		},
	}
	local perso = keyframesTriees(Sequence.Creer(defPerso, { Hierarchie = { Base = { Bras = { Main = {} } } } }))
	egal(perso[1].Name, "Debut", "Nom d'image")
	local racine = perso[2]:GetPoses()[1] :: Pose
	egal(racine.Name, "Base", "hiérarchie perso : racine")
	local bras = racine:GetSubPoses()[1] :: Pose
	egal(bras.Name, "Bras", "hiérarchie perso : structure")
	egal(bras.Weight, 0, "hiérarchie perso : Weight de structure")
	local main = bras:GetSubPoses()[1] :: Pose
	egal(main.Name, "Main", "hiérarchie perso : clé")
	procheCF(main.CFrame, R(0, 45), 1e-4, "hiérarchie perso : CFrame")
end)

ajouter("Sequence.Creer : easing (noms français, enums, surcharge par partie)", function()
	local function deuxParties(angle: number): { [string]: CFrame }
		return { Head = R(angle), RightUpperArm = R(angle) }
	end
	local S, D = Enum.PoseEasingStyle, Enum.PoseEasingDirection
	-- Enum.PoseEasingStyle.Cubic est déprécié : lu sans référence statique (le kit le convertit en CubicV2).
	local cubicDeprecie = (S :: any).Cubic :: Enum.PoseEasingStyle
	local def: Def = {
		Nom = "TestEasing",
		Boucle = false,
		Priorite = Enum.AnimationPriority.Action,
		Images = {
			{ Temps = 0, Poses = deuxParties(0), Style = "Lineaire" },
			{ Temps = 0.1, Poses = deuxParties(10), Style = "Constant", Direction = "Entree" },
			{ Temps = 0.2, Poses = deuxParties(20), Style = "Cubique", Direction = "Sortie" },
			{ Temps = 0.3, Poses = deuxParties(30), Style = "Rebond", Direction = "EntreeSortie" },
			{
				Temps = 0.4,
				Poses = deuxParties(40),
				Style = "Elastique",
				StylesParties = { RightUpperArm = { Style = "Constant", Direction = "Sortie" } },
			},
			{ Temps = 0.5, Poses = deuxParties(50), Style = cubicDeprecie, Direction = D.Out },
			{ Temps = 0.6, Poses = deuxParties(60), Style = S.Bounce, Direction = D.In },
			{ Temps = 0.7, Poses = deuxParties(70) },
		},
	}
	type Easing = { s: Enum.PoseEasingStyle, d: Enum.PoseEasingDirection }
	-- Entree (départ lent) = Out et Sortie = In : sens hérité inversé d'Enum.PoseEasingDirection.
	local tete: { Easing } = {
		{ s = S.Linear, d = D.InOut },
		{ s = S.Constant, d = D.Out },
		{ s = S.CubicV2, d = D.In },
		{ s = S.Bounce, d = D.InOut },
		{ s = S.Elastic, d = D.InOut },
		{ s = S.CubicV2, d = D.Out }, -- Cubic déprécié → CubicV2
		{ s = S.Bounce, d = D.In }, -- enum transmis tel quel
		{ s = S.Linear, d = D.InOut }, -- défauts
	}
	local keyframes = keyframesTriees(Sequence.Creer(def))
	egal(#keyframes, #tete, "Keyframes")
	for i, keyframe in keyframes do
		local cles = posesDe(keyframe, `image {i}`)
		local voulu = tete[i]
		egal(cles.Head.EasingStyle, voulu.s, `image {i} : EasingStyle de Head`)
		egal(cles.Head.EasingDirection, voulu.d, `image {i} : EasingDirection de Head`)
		local bras = cles.RightUpperArm
		if i == 5 then
			egal(bras.EasingStyle, S.Constant, "StylesParties : EasingStyle du bras")
			egal(bras.EasingDirection, D.In, "StylesParties : EasingDirection du bras")
		else
			egal(bras.EasingStyle, voulu.s, `image {i} : EasingStyle du bras`)
		end
	end
end)

ajouter("Sequence.Creer : définitions invalides refusées avec un message clair", function()
	local function invalide(motif: string, modifier: (d: any) -> ())
		local d = defBase()
		modifier(d)
		echoue(`définition « {motif} »`, motif, function()
			Sequence.Creer(d)
		end)
	end
	invalide("Nom", function(d: any)
		d.Nom = ""
	end)
	invalide("Boucle", function(d: any)
		d.Boucle = nil
	end)
	invalide("Priorite", function(d: any)
		d.Priorite = "Action"
	end)
	invalide("au moins une image", function(d: any)
		d.Images = {}
	end)
	invalide("absente de la hiérarchie", function(d: any)
		d.Images[1].Poses.Queue = I
	end)
	invalide("est la racine", function(d: any)
		d.Images[1].Poses.HumanoidRootPart = I
	end)
	invalide("CFrame fini", function(d: any)
		d.Images[1].Poses.Head = Vector3.zero
	end)
	invalide("inconnu", function(d: any)
		d.Images[1].Style = "Rapide"
	end)
	invalide("inconnue", function(d: any)
		d.Images[1].Direction = "Haut"
	end)
	invalide("deux images", function(d: any)
		d.Images[2].Temps = 0
	end)
	invalide("avant la dernière image", function(d: any)
		d.Duree = 0.2
	end)
	invalide("durée nulle", function(d: any)
		table.remove(d.Images, 2)
	end)
	invalide("hors de", function(d: any)
		d.Marqueurs = { { Temps = 5, Nom = "Trop" } }
	end)
	invalide("StylesParties", function(d: any)
		d.Images[1].StylesParties = { LeftHand = { Style = "Constant" } }
	end)
	-- Le message nomme la fonction.
	echoue("définition nil", "Sequence.Creer", function()
		Sequence.Creer((nil :: any) :: Def)
	end)
end)

ajouter("Sequence.Miroir : gauche ↔ droite, angles miroités, involution", function()
	local T = CFrame.new(0.1, 0.2, 0.3) * CFrame.Angles(math.rad(10), math.rad(20), math.rad(30))
	local def: Def = {
		Nom = "TestMiroir",
		Duree = 1,
		Boucle = true,
		Priorite = Enum.AnimationPriority.Action2,
		Images = {
			{
				Temps = 0,
				Poses = {
					RightUpperArm = T,
					Head = CFrame.Angles(0, math.rad(15), math.rad(5)),
					LeftFoot = CFrame.Angles(math.rad(-20), 0, 0),
				},
				Style = "Cubique",
				StylesParties = { RightUpperArm = { Style = "Rebond", Direction = "Sortie" } },
				Nom = "Debut",
			},
			{ Temps = 0.5, Poses = { RightUpperArm = I, Head = I, LeftFoot = I } },
		},
		Marqueurs = { { Temps = 0.25, Nom = "Pas", Valeur = "Droit" } },
	}
	local m = Sequence.Miroir(def)
	egal(m.Nom, "TestMiroirMiroir", "nom par défaut")
	egal(Sequence.Miroir(def, "Gauche").Nom, "Gauche", "nom donné")
	egal(m.Boucle, true, "Boucle")
	egal(m.Duree, 1, "Duree")
	egal(m.Priorite, Enum.AnimationPriority.Action2, "Priorite")
	egal(#m.Images, 2, "images")
	local p = m.Images[1].Poses
	egal(p.RightUpperArm, nil, "RightUpperArm déplacée")
	egal(p.LeftFoot, nil, "LeftFoot déplacée")
	-- Miroir par le plan X = 0 : X de translation opposé, rotations autour de Y et Z opposées.
	local bras: CFrame? = p.LeftUpperArm -- annoté : la lecture d'un dictionnaire peut rendre nil
	if bras == nil then
		error("LeftUpperArm absente après Miroir", 0)
	end
	local brasAttendu = CFrame.new(-0.1, 0.2, 0.3) * CFrame.Angles(math.rad(10), math.rad(-20), math.rad(-30))
	procheCF(bras, brasAttendu, 1e-5, "bras miroité")
	procheCF(p.Head, CFrame.Angles(0, math.rad(-15), math.rad(-5)), 1e-5, "tête miroitée")
	procheCF(p.RightFoot, CFrame.Angles(math.rad(-20), 0, 0), 1e-5, "pied miroité (rotation X inchangée)")
	local styles = m.Images[1].StylesParties
	if styles == nil then
		error("StylesParties perdus", 0)
	end
	egal(styles.RightUpperArm, nil, "StylesParties : côté droit retiré")
	egal(styles.LeftUpperArm.Style, "Rebond", "StylesParties : Style miroité")
	egal(styles.LeftUpperArm.Direction, "Sortie", "StylesParties : Direction miroitée")
	egal(m.Images[1].Style, "Cubique", "Style d'image")
	egal(m.Images[1].Nom, "Debut", "Nom d'image")
	local mm = m.Marqueurs
	if mm == nil then
		error("marqueurs perdus", 0)
	end
	vrai(mm ~= def.Marqueurs, "marqueurs copiés (nouvelle table)")
	egal(mm[1].Nom, "Pas", "marqueur copié")
	procheCF(def.Images[1].Poses.RightUpperArm, T, 0, "définition d'origine intacte")
	-- Involution : Miroir(Miroir(def)) = def.
	comparerDefs(def, Sequence.Miroir(m, "TestMiroir"), true, "double miroir")
	-- Exemple gelé : Miroir le copie, la séquence obtenue est valide (bras GAUCHE).
	local gauche = Sequence.Miroir(Poses.Salut, "SalutGauche")
	verifierClip(gauche, Sequence.Creer(gauche))
	egal(gauche.Images[2].Poses.RightUpperArm, nil, "SalutGauche sans bras droit")
	procheCF(gauche.Images[2].Poses.LeftUpperArm, R(0, 0, -100), 1e-5, "SalutGauche : épaule gauche")
end)

ajouter("Sequence.EnTable / DepuisTable : aller-retour JSON", function()
	local miroir = Sequence.Miroir(Poses.Salut)
	for _, def in { Poses.Salut, Poses.Attaque, Poses.IdleRespiration, Poses.SautDeJoie, miroir } do
		local t = Sequence.EnTable(def)
		egal(t.Priorite, def.Priorite.Name, `{def.Nom} : Priorite en texte`)
		local premiere = next(def.Images[1].Poses) :: string
		egal(#t.Images[1].Poses[premiere], 12, `{def.Nom} : CFrame en 12 nombres`)
		local json = HttpService:JSONEncode(t)
		local retour = Sequence.DepuisTable(HttpService:JSONDecode(json))
		comparerDefs(def, retour, true, `{def.Nom} (JSON)`)
		egal(retour.Duree, def.Duree, `{def.Nom} : Duree brute`)
		verifierClip(def, Sequence.Creer(retour))
	end
	-- Forme écrite à la main : Rotation en degrés, Position en studs. Images de formes différentes, comme un JSON
	-- décodé : { any }, sinon Luau impose à la seconde image le type exact de la première.
	local imagesMain: { any } = {
		{ Temps = 0, Poses = { Head = { Rotation = { 0, 0, 90 }, Position = { 0, 1, 0 } } } },
		{ Temps = 0.5, Poses = { Head = { Rotation = { 30, 0, 0 } } }, Style = "Rebond" },
	}
	local main = Sequence.DepuisTable({ Nom = "Main", Priorite = "Action", Images = imagesMain })
	egal(main.Boucle, false, "Boucle absente = false")
	egal(main.Priorite, Enum.AnimationPriority.Action, "Priorite depuis le nom")
	local teteAttendue = CFrame.new(0, 1, 0) * CFrame.Angles(0, 0, math.rad(90))
	procheCF(main.Images[1].Poses.Head, teteAttendue, 1e-5, "Rotation + Position")
	procheCF(main.Images[2].Poses.Head, CFrame.Angles(math.rad(30), 0, 0), 1e-5, "Rotation seule")
	Sequence.Creer(main):Destroy()
	echoue("priorité inconnue", "Priorite inconnue", function()
		Sequence.DepuisTable({ Nom = "X", Priorite = "Rapide", Images = {} })
	end)
	echoue("rotation à 2 nombres", "3 nombres", function()
		local poses = { Head = { Rotation = { 1, 2 } } }
		Sequence.DepuisTable({ Nom = "X", Priorite = "Action", Images = { { Temps = 0, Poses = poses } } })
	end)
	echoue("nom manquant", "Nom manquant", function()
		Sequence.DepuisTable({ Priorite = "Action", Images = {} })
	end)
end)

ajouter("Sequence.Lire : relecture d'une séquence construite", function()
	for _, def in { Poses.Salut, Poses.SautDeJoie } do
		local clip = Sequence.Creer(def)
		local lu = Sequence.Lire(clip)
		comparerDefs(def, lu, false, `{def.Nom} relu`)
		proche(lu.Duree or 0, Sequence.Duree(def), 1e-4, `{def.Nom} : Duree relue`)
		-- La définition relue est reconstructible à l'identique (styles en enums acceptés).
		local clip2 = Sequence.Creer(lu)
		verifierClip(lu, clip2)
		egal(#clip2:GetKeyframes(), #clip:GetKeyframes(), `{def.Nom} : Keyframes après aller-retour`)
		clip:Destroy()
		clip2:Destroy()
	end
	local salut = Sequence.Lire(Sequence.Creer(Poses.Salut))
	local styles = salut.Images[1].StylesParties
	if styles == nil then
		error("StylesParties absents", 0)
	end
	egal(styles.RightUpperArm.Style, Enum.PoseEasingStyle.CubicV2, "Style relu (Cubique)")
	egal(styles.RightUpperArm.Direction, Enum.PoseEasingDirection.InOut, "Direction relue")
	egal((salut.Marqueurs or {})[1].Valeur, "BrasLeve", "Valeur du marqueur relue")
	local saut = Sequence.Lire(Sequence.Creer(Poses.SautDeJoie))
	egal(#saut.Images, 5, "SautDeJoie : Keyframe vide non relue comme image")
	egal((saut.Marqueurs or {})[1].Valeur, nil, "marqueur sans Valeur : nil")
	echoue("Lire d'un Folder", "KeyframeSequence attendue", function()
		Sequence.Lire((Instance.new("Folder") :: any) :: KeyframeSequence)
	end)
end)

ajouter("Sequence.Duree et AjouterMarqueurs", function()
	proche(Sequence.Duree(Poses.Salut), 1.75, 1e-9, "Salut")
	proche(Sequence.Duree(Poses.Attaque), 0.65, 1e-9, "Attaque")
	proche(Sequence.Duree(Poses.IdleRespiration), 3, 1e-9, "IdleRespiration")
	proche(Sequence.Duree(Poses.SautDeJoie), 1.1, 1e-9, "SautDeJoie")
	local clip = Sequence.Creer(Poses.Attaque)
	local avant = #clip:GetKeyframes()
	local n = Sequence.AjouterMarqueurs(clip, {
		{ Temps = 0.155, Nom = "Arme" }, -- à 5 ms de la Keyframe de 0,15 s : rattaché
		{ Temps = 0.5, Nom = "Retour", Valeur = "X" }, -- aucune Keyframe proche : Keyframe vide créée
	})
	egal(n, 2, "marqueurs ajoutés")
	egal(#clip:GetKeyframes(), avant + 1, "une seule Keyframe créée")
	local trouves = 0
	for _, keyframe in keyframesTriees(clip) do
		for _, instance in keyframe:GetMarkers() do
			local km = instance :: KeyframeMarker
			if km.Name == "Arme" then
				proche(keyframe.Time, 0.15, 1e-4, "Arme sur la Keyframe de 0,15 s")
				trouves += 1
			elseif km.Name == "Retour" then
				proche(keyframe.Time, 0.5, 1e-4, "Retour à 0,5 s")
				egal(km.Value, "X", "Value de Retour")
				trouves += 1
			end
		end
	end
	egal(trouves, 2, "marqueurs retrouvés")
	echoue("marqueur sans nom", "invalide", function()
		Sequence.AjouterMarqueurs(clip, { { Temps = 0.1, Nom = "" } })
	end)
	clip:Destroy()
end)

ajouter("Apercu.Rig (avatar R15 par défaut)", function()
	local ok, resultat = pcall(Apercu.Rig, { Nom = "RigAvatar", Position = ORIGINE, Parent = dossier })
	if not ok then
		if estServeur then
			error(tostring(resultat), 0)
		end
		ignorer(`{contexte} : {tostring(resultat)} — rig de blocs utilisé`)
	end
	local modele = resultat :: Model
	egal(modele.Parent, dossier, "parent")
	egal(modele.Name, "RigAvatar", "nom")
	vrai(racineDe(modele).Anchored, "HumanoidRootPart ancrée")
	animateurDe(modele)
	local cf, taille = modele:GetBoundingBox()
	proche(cf.Position.Y - taille.Y / 2, ORIGINE.Y, 0.5, "bas du rig = point au sol demandé")
	rig = modele
end)

ajouter("R15 sur le rig : articulations, hiérarchie lue, Decrire", function()
	local modele = obtenirRig()
	local manquantes = R15.Manquantes(modele)
	egal(#manquantes, 0, `parties manquantes ({table.concat(manquantes, ", ")})`)
	local n = 0
	for partie, art in R15.Articulations(modele) do
		if table.find(R15.PARTIES, partie) then
			n += 1
			egal(art.Partie1.Name, partie, `{partie} : Partie1`)
			egal(art.Partie0.Name, R15.Parent(partie), `{partie} : Partie0 = parent R15`)
			local joint = art.Instance :: Instance
			if joint:IsA("Motor6D") then
				egal(joint.Name, R15.JOINTS[partie], `{partie} : nom du Motor6D`)
			end
		end
	end
	egal(n, 15, "articulations R15")
	local lue = R15.Parents(R15.HierarchieDe(modele))
	for partie, parent in R15.Parents() do
		egal(lue[partie], parent, `hiérarchie lue : parent de {partie}`)
	end
	local description = R15.Decrire(modele)
	egal(description.Racine, R15.RACINE, "Decrire : Racine")
	local joints = 0
	for _ in description.Joints do
		joints += 1
	end
	vrai(joints >= 15, `Decrire : {joints} joints`)
	vrai(#HttpService:JSONEncode(description) > 100, "Decrire encodable en JSON")
	local c = description.Parties[R15.RACINE].CFrame :: { number }
	local racine = CFrame.new(c[1], c[2], c[3], c[4], c[5], c[6], c[7], c[8], c[9], c[10], c[11], c[12])
	procheCF(racine, I, 1e-4, "Decrire : racine à l'origine")
	-- Creer avec Modele : hiérarchie lue sur les joints, même résultat que R15.
	verifierClip(Poses.SautDeJoie, Sequence.Creer(Poses.SautDeJoie, { Modele = modele }))
end)

ajouter("Sequence.IdTemporaire : ID chargé par l'Animator (Length)", function()
	if not RunService:IsStudio() then
		echoue("hors Studio", "Studio seulement", function()
			Sequence.IdTemporaire(Sequence.Creer(Poses.Salut))
		end)
		return
	end
	local clip = Sequence.Creer(Poses.Salut)
	local id = Sequence.IdTemporaire(clip)
	vrai(type(id) == "string" and #id > 0, "ID non vide")
	local animation = Instance.new("Animation")
	animation.AnimationId = id
	local piste = animateurDe(obtenirRig()):LoadAnimation(animation)
	attendreQue(2, function(): boolean
		return piste.Length > 0
	end)
	proche(piste.Length, 1.75, 0.02, `Length de la piste ({contexte})`)
	piste:Destroy()
	animation:Destroy()
	clip:Destroy()
end)

ajouter("Apercu.Poser / Reinitialiser (Edit) ou refus en jeu", function()
	local modele = obtenirRig()
	if not enEdit then
		echoue("Poser en jeu", "mode Edit seulement", function()
			Apercu.Poser(modele, Poses.Salut, 0.45)
		end)
		echoue("Reinitialiser en jeu", "mode Edit seulement", function()
			Apercu.Reinitialiser(modele)
		end)
		return
	end
	local racine = racineDe(modele)
	racine.Anchored = false -- Poser doit ancrer, Reinitialiser rétablir
	local epaule = articulation(modele, "RightUpperArm")
	local cou = articulation(modele, "Head")
	-- Entre 0,35 et 1,1 s, l'épaule et la tête gardent la même clé : la valeur ne dépend pas de l'easing.
	local instants: { { t: number, epaule: CFrame, cou: CFrame } } = {
		{ t = 0, epaule = I, cou = I },
		{ t = 0.45, epaule = R(0, 0, 100), cou = R(0, 0, -6) },
		{ t = 1, epaule = R(0, 0, 100), cou = R(0, 0, -6) },
		{ t = 99, epaule = I, cou = I }, -- borné à la longueur : pose finale (repos)
	}
	for _, instant in instants do
		local piste = Apercu.Poser(modele, Poses.Salut, instant.t)
		vrai(racine.Anchored, `racine ancrée par Poser ({instant.t} s)`)
		if instant.t < piste.Length then
			proche(piste.TimePosition, instant.t, 0.02, `TimePosition ({instant.t} s)`)
		end
		procheCF(transformDe(epaule), instant.epaule, 0.02, `épaule droite à {instant.t} s`)
		procheCF(transformDe(cou), instant.cou, 0.02, `cou à {instant.t} s`)
	end
	-- Source clip (KeyframeSequence) acceptée.
	Apercu.Poser(modele, Sequence.Creer(Poses.Salut), 0.45)
	procheCF(transformDe(epaule), R(0, 0, 100), 0.02, "épaule (source clip)")
	echoue("temps négatif", "temps", function()
		Apercu.Poser(modele, Poses.Salut, -1)
	end)
	Apercu.Reinitialiser(modele)
	for partie, art in R15.Articulations(modele) do
		procheCF(transformDe(art.Instance :: Instance), I, 1e-6, `{partie} au repos après Reinitialiser`)
	end
	egal(racine.Anchored, false, "ancrage d'origine rétabli")
	egal(racine:GetAttribute("KitAnimation_AncrageOrigine"), nil, "attribut d'ancrage retiré")
	egal(#animateurDe(modele):GetPlayingAnimationTracks(), 0, "aucune piste restante")
	racine.Anchored = true
end)

ajouter("Apercu.Figer / Reprendre (playtest)", function()
	if enEdit then
		ignorer("Edit : couvert par Apercu.Poser")
	end
	local modele = obtenirRig()
	local lecteur = Joueur.Pour(modele)
	local piste = lecteur:Charger("SalutFige", Poses.Salut)
	Apercu.Figer(piste, 0.45)
	task.wait(0.2)
	vrai(piste.IsPlaying, "piste en cours")
	proche(piste.Speed, 0, 1e-6, "Speed figée")
	proche(piste.TimePosition, 0.45, 0.02, "TimePosition figée")
	procheCF(transformDe(articulation(modele, "RightUpperArm")), R(0, 0, 100), 0.05, "épaule droite à 0,45 s")
	Apercu.Reprendre(piste)
	proche(piste.Speed, 1, 1e-6, "Speed après Reprendre")
	lecteur:Detruire()
end)

ajouter("Apercu.Cameras / DecrireCameras", function()
	local modele = obtenirRig()
	local vues = Apercu.Cameras(modele, 9)
	local centre = racineDe(modele).Position + Vector3.new(0, 0.5, 0)
	for _, nom in { "Face", "Dos", "ProfilDroit", "ProfilGauche", "TroisQuarts", "Dessus" } do
		local vue = vues[nom]
		vrai(vue ~= nil, `vue {nom}`)
		proche((vue.Cible - centre).Magnitude, 0, 1e-4, `{nom} : cible au centre`)
	end
	proche((vues.Face.Position - centre).Magnitude, math.sqrt(81 + 1.5 ^ 2), 1e-3, "Face : distance")
	local avant = racineDe(modele).CFrame.LookVector
	vrai((vues.Face.Position - centre):Dot(avant) > 0, "Face devant le personnage (LookVector)")
	local texte = Apercu.DecrireCameras(modele)
	egal(#string.split(texte, "\n"), 6, "DecrireCameras : 6 lignes")
	vrai(string.find(texte, "Face : position (", 1, true) ~= nil, "DecrireCameras : format")
end)

ajouter("Joueur.Pour : lecteur unique, sources et erreurs", function()
	local modele = obtenirRig()
	local humanoide = humanoideDe(modele)
	local animateur = animateurDe(modele)
	local lecteur = Joueur.Pour(humanoide)
	vrai(Joueur.Pour(humanoide) == lecteur, "même lecteur (Humanoid)")
	vrai(Joueur.Pour(modele) == lecteur, "même lecteur (Model)")
	vrai(Joueur.Pour(animateur) == lecteur, "même lecteur (Animator)")
	egal(lecteur.Animateur, animateur, "Animateur")
	echoue("Pour sur un Folder", "ni Humanoid", function()
		Joueur.Pour((dossier :: any) :: Model)
	end)
	echoue("sans source ni ID publié", "Ids", function()
		lecteur:Charger("_TestSansSource")
	end)
	echoue("ID négatif", "ID numérique invalide", function()
		lecteur:Charger("_TestIdNegatif", -5)
	end)
	echoue("nom vide", "nom", function()
		lecteur:Charger("", Poses.Salut)
	end)
	-- Sources : définition, clip, Animation fournie (non détruite par le lecteur).
	local pisteDef = lecteur:Charger("SalutDef", Poses.Salut)
	egal(lecteur:Piste("SalutDef"), pisteDef, "Piste(nom)")
	local clip = Sequence.Creer(Poses.Attaque)
	lecteur:Charger("AttaqueClip", clip)
	local animation = Instance.new("Animation")
	animation.Name = "AnimationFournie"
	animation.AnimationId = Sequence.IdTemporaire(Sequence.Creer(Poses.IdleRespiration))
	animation.Parent = dossier
	lecteur:Charger("IdleAnimation", animation)
	egal(lecteur:Piste("Inconnue"), nil, "Piste inconnue")
	echoue("Fondu infini", "nombre fini", function()
		lecteur:Jouer("SalutDef", { Fondu = math.huge })
	end)
	lecteur:Detruire()
	vrai(lecteur:EstDetruit(), "EstDetruit")
	egal(animation.Parent, dossier, "Animation fournie conservée")
	-- Une piste arrêtée (Stop(0)) ne quitte GetPlayingAnimationTracks qu'au pas d'animation suivant (vérifié en
	-- Studio le 2026-11-05) : avancer d'un pas avant de compter.
	if enEdit then
		animateur:StepAnimations(0)
	else
		task.wait()
	end
	egal(#animateur:GetPlayingAnimationTracks(), 0, "aucune piste en cours après Detruire")
	echoue("Jouer après Detruire", "détruit", function()
		lecteur:Jouer("SalutDef")
	end)
	lecteur:Detruire() -- idempotent
	local nouveau = Joueur.Pour(humanoide)
	vrai(nouveau ~= lecteur, "nouveau lecteur après Detruire")
	nouveau:Detruire()
	animation:Destroy()
	clip:Destroy()
end)

ajouter("Joueur : lecture, options et marqueur « Salut »", function()
	local modele = obtenirRig()
	local animateur = animateurDe(modele)
	local lecteur = Joueur.Pour(modele)
	local piste = lecteur:Charger("Salut", Poses.Salut)
	local recus: { string } = {}
	local connexion = lecteur:SurMarqueur("Salut", "Salut", function(valeur: string)
		table.insert(recus, valeur)
	end)
	lecteur:Jouer("Salut", { Fondu = 0, Priorite = Enum.AnimationPriority.Action2 })
	vrai(lecteur:EstEnCours("Salut"), "EstEnCours après Jouer")
	egal(piste.Priority, Enum.AnimationPriority.Action2, "Priorite de lecture")
	proche(piste.Speed, 1, 1e-6, "Vitesse par défaut")
	local recu = avancer(animateur, 1.5, function(): boolean
		return #recus > 0
	end)
	if recu then
		egal(recus[1], "BrasLeve", "valeur du marqueur")
	elseif enEdit then
		lecteur:Detruire()
		ignorer("Edit : StepAnimations n'a pas déclenché le marqueur (relancer en Server)")
	else
		error(`marqueur « Salut » non reçu en 1,5 s (TimePosition {piste.TimePosition})`, 0)
	end
	lecteur:Jouer("Salut", { Fondu = 0, Vitesse = 2, Poids = 0.5, Boucle = true })
	proche(piste.Speed, 2, 1e-6, "Vitesse")
	proche(piste.WeightTarget, 0.5, 1e-6, "Poids")
	egal(piste.Looped, true, "Boucle")
	lecteur:Arreter("Salut", 0)
	local arretee = attendreQue(0.5, function(): boolean
		return not lecteur:EstEnCours("Salut")
	end)
	vrai(arretee, "arrêtée après Arreter")
	lecteur:Jouer("Salut", { Fondu = 0 })
	lecteur:ArreterTout(0)
	local toutArrete = attendreQue(0.5, function(): boolean
		return not piste.IsPlaying
	end)
	vrai(toutArrete, "arrêtée après ArreterTout")
	lecteur:Detruire()
	egal(connexion.Connected, false, "connexion SurMarqueur coupée par Detruire")
end)

ajouter("Joueur : lecteur détruit avec son Animator", function()
	local humanoide = humanoideDe(obtenirRig())
	local lecteur = Joueur.Pour(humanoide)
	lecteur:Charger("Salut", Poses.Salut)
	lecteur.Animateur:Destroy()
	local detruit = attendreQue(0.5, function(): boolean
		return lecteur:EstDetruit()
	end)
	Instance.new("Animator").Parent = humanoide -- les cas suivants retrouvent un Animator
	vrai(detruit, "lecteur détruit après Animator:Destroy()")
end)

ajouter("Joueur : lecteur détruit à la mort du Humanoid", function()
	local mort = construireRig("RigMort", Vector3.new(-6, 0, 0))
	local humanoide = humanoideDe(mort)
	humanoide.BreakJointsOnDeath = false
	local lecteur = Joueur.Pour(humanoide)
	humanoide.Health = 0
	local detruit = attendreQue(1, function(): boolean
		return lecteur:EstDetruit()
	end)
	mort:Destroy()
	if not detruit then
		if not estServeur then
			ignorer(`{contexte} : Died non déclenché par Health = 0 (relancer en Server)`)
		end
		error("lecteur non détruit 1 s après Health = 0", 0)
	end
end)

ajouter("Procedural.Tourner : rotation, arrêt, destruction", function()
	local partie = bloc("Tourne", Vector3.new(2, 1, 4), Vector3.zero)
	local base = partie:GetPivot()
	local poignee = Procedural.Tourner(partie, { Vitesse = 360 })
	vrai(poignee:EstActive(), "active")
	local bouge = attendreQue(0.6, function(): boolean
		return ecartCF(partie:GetPivot(), base) > 1e-3
	end)
	if not bouge then
		poignee:Arreter()
		if enEdit then
			ignorer("Heartbeat ne tourne pas en Edit (relancer en Server)")
		end
		error("aucune rotation après 0,6 s", 0)
	end
	proche((partie.Position - base.Position).Magnitude, 0, 1e-3, "rotation autour du pivot")
	poignee:Arreter()
	vrai(not poignee:EstActive(), "inactive après Arreter")
	procheCF(partie:GetPivot(), base, 1e-4, "pivot rendu")
	task.wait(0.1)
	procheCF(partie:GetPivot(), base, 1e-4, "immobile après Arreter (connexion coupée)")
	poignee:Arreter() -- idempotent
	egal(#partie:GetChildren(), 0, "aucune instance laissée")
	local autre = bloc("TourneDetruit", Vector3.one, Vector3.new(0, 0, 4))
	local poigneeAutre = Procedural.Tourner(autre)
	autre:Destroy()
	local arretAuto = attendreQue(0.5, function(): boolean
		return not poigneeAutre:EstActive()
	end)
	vrai(arretAuto, "arrêt automatique à la destruction")
	echoue("axe nul", "non nul", function()
		Procedural.Tourner(partie, { Axe = Vector3.zero })
	end)
	echoue("Folder", "PVInstance attendu", function()
		Procedural.Tourner((dossier :: any) :: PVInstance)
	end)
	partie:Destroy()
end)

ajouter("Procedural.Flotter et Pulser : mouvement puis état d'origine", function()
	local flotte = bloc("Flotte", Vector3.one, Vector3.new(0, 0, 8))
	local base = flotte:GetPivot()
	local poignee = Procedural.Flotter(flotte, { Amplitude = 1, Periode = 0.5 })
	local ecartMax = 0
	local bouge = attendreQue(0.6, function(): boolean
		local d = flotte.Position - base.Position
		proche(d.X, 0, 1e-4, "Flotter : X constant")
		proche(d.Z, 0, 1e-4, "Flotter : Z constant")
		ecartMax = math.max(ecartMax, math.abs(d.Y))
		return ecartMax > 0.3
	end)
	poignee:Arreter()
	if not bouge and enEdit then
		ignorer("Heartbeat ne tourne pas en Edit (relancer en Server)")
	end
	vrai(bouge, `Flotter : écart vertical {ecartMax} studs (> 0,3 attendu)`)
	vrai(ecartMax <= 1 + 1e-3, `Flotter : amplitude dépassée ({ecartMax})`)
	procheCF(flotte:GetPivot(), base, 1e-4, "Flotter : pivot rendu")

	local pulse = bloc("Pulse", Vector3.new(2, 2, 2), Vector3.new(0, 0, 12))
	local repere = pulse.CFrame
	local pulsation = Procedural.Pulser(pulse, { Echelle = 1.5, Periode = 0.4 })
	local grossit = attendreQue(0.6, function(): boolean
		return pulse.Size.X > 2.2
	end)
	vrai(grossit, "Pulser : la part grossit")
	vrai(pulse.Size.X <= 3 + 1e-3, "Pulser : Echelle maximale respectée")
	procheCF(pulse.CFrame, repere, 1e-4, "Pulser : CFrame conservé")
	pulsation:Arreter()
	proche((pulse.Size - Vector3.new(2, 2, 2)).Magnitude, 0, 1e-4, "Pulser : taille rendue")

	local modele = Instance.new("Model")
	modele.Name = "PulseModele"
	local a = bloc("A", Vector3.one, Vector3.new(0, 0, 16))
	local b = bloc("B", Vector3.one, Vector3.new(2, 0, 16))
	a.Parent = modele
	b.Parent = modele
	modele.Parent = dossier
	local pulsationModele = Procedural.Pulser(modele, { Echelle = 2, Periode = 0.4 })
	local echelleChange = attendreQue(0.6, function(): boolean
		return modele:GetScale() > 1.2
	end)
	vrai(echelleChange, "Pulser (Model) : ScaleTo")
	pulsationModele:Arreter()
	proche(modele:GetScale(), 1, 1e-3, "Pulser (Model) : échelle rendue")
	proche(a.Size.X, 1, 1e-3, "Pulser (Model) : taille des parts rendue")
	echoue("Echelle 0", "0.01", function()
		Procedural.Pulser(pulse, { Echelle = 0 })
	end)
	echoue("Folder", "BasePart ou Model", function()
		Procedural.Pulser((dossier :: any) :: BasePart)
	end)
	flotte:Destroy()
	pulse:Destroy()
	modele:Destroy()
end)

ajouter("Procedural.Porte : charnière, Ouvrir/Fermer/Basculer, Arreter", function()
	local porte = bloc("Porte", Vector3.new(4, 6, 0.5), Vector3.new(0, 0, -8))
	local base = porte.CFrame
	-- Charnière par défaut : bord -X. Ouverte à +90° autour de Y : le centre passe de (2, 0, 0) à (0, 0, -2)
	-- par rapport à la charnière ; la porte regarde alors vers -X.
	local ouverte = base * CFrame.new(-2, 0, -2) * CFrame.Angles(0, math.rad(90), 0)
	local instantanee = Procedural.Porte(porte, { Duree = 0 })
	instantanee:Ouvrir()
	vrai(instantanee:EstOuverte(), "EstOuverte")
	local estOuverte = attendreQue(0.5, function(): boolean
		return ecartCF(porte.CFrame, ouverte) < 1e-3
	end)
	vrai(estOuverte, `ouverture instantanée ({texteCF(porte.CFrame)})`)
	instantanee:Basculer()
	vrai(not instantanee:EstOuverte(), "Basculer ferme")
	local estFermee = attendreQue(0.5, function(): boolean
		return ecartCF(porte.CFrame, base) < 1e-3
	end)
	vrai(estFermee, "refermée")
	instantanee:Arreter()
	vrai(not instantanee:EstActive(), "inactive")
	instantanee:Ouvrir() -- sans effet une fois arrêtée
	task.wait()
	procheCF(porte.CFrame, base, 1e-4, "Ouvrir sans effet après Arreter")

	local animee = Procedural.Porte(porte, { Angle = 90, Duree = 0.2 })
	animee:Ouvrir()
	local fini = attendreQue(1, function(): boolean
		return ecartCF(porte.CFrame, ouverte) < 1e-3
	end)
	if not fini then
		animee:Arreter()
		if enEdit then
			ignorer("TweenService ne joue pas en Edit (relancer en Server)")
		end
		error(`ouverture animée non terminée en 1 s ({texteCF(porte.CFrame)})`, 0)
	end
	animee:Fermer()
	task.wait(0.05)
	animee:Arreter() -- fermeture interrompue : position fermée rétablie
	procheCF(porte.CFrame, base, 1e-4, "Arreter rend la position fermée")
	egal(#porte:GetChildren(), 0, "aucune instance laissée (NumberValue interne)")
	porte:Destroy()
end)

ajouter("Procedural.Recul : objet, joint, caméra", function()
	-- Objet ancré.
	local canon = bloc("Canon", Vector3.new(1, 1, 3), Vector3.new(0, 0, -14))
	local base = canon:GetPivot()
	local recul = Procedural.Recul(canon, { Angle = 10, Recul = 0.5, Duree = 0.2 })
	local bouge = attendreQue(0.5, function(): boolean
		return ecartCF(canon:GetPivot(), base) > 1e-3
	end)
	local termine = attendreQue(1, function(): boolean
		return not recul:EstActive()
	end)
	if not bouge and enEdit then
		recul:Arreter()
		ignorer("Heartbeat ne tourne pas en Edit (relancer en Server)")
	end
	vrai(bouge, "objet : décalage appliqué")
	vrai(termine, "objet : arrêt automatique après Duree")
	procheCF(canon:GetPivot(), base, 1e-4, "objet : pivot rendu")
	canon:Destroy()

	-- Joint (PreSimulation, après l'Animator) : décalage temporaire, aucune dérive.
	local joint = articulation(obtenirRig(), "RightUpperArm")
	local avant = transformDe(joint)
	local cible = (joint :: any) :: Motor6D -- Motor6D ou AnimationConstraint : les deux sont acceptés
	local reculJoint = Procedural.Recul(cible, { Angle = 20, Recul = 0, Duree = 0.25 })
	local actif = attendreQue(0.4, function(): boolean
		return ecartCF(transformDe(joint), avant) > 1e-3
	end)
	local fin = attendreQue(1, function(): boolean
		return not reculJoint:EstActive()
	end)
	if not actif and enEdit then
		reculJoint:Arreter()
		ignorer("PreSimulation ne tourne pas en Edit (relancer en Server)")
	end
	vrai(actif, "joint : Transform décalé")
	vrai(fin, "joint : arrêt automatique")
	task.wait()
	procheCF(transformDe(joint), avant, 1e-3, "joint : Transform rendu (pas de dérive)")

	-- Caméra : client seulement.
	local camera = Workspace.CurrentCamera
	if estClient and camera then
		local reculCamera = Procedural.Recul(camera, { Duree = 0.1 })
		local cameraFinie = attendreQue(1, function(): boolean
			return not reculCamera:EstActive()
		end)
		vrai(cameraFinie, "caméra : arrêt automatique")
	elseif estServeur and camera then
		local cameraServeur: Camera = camera
		echoue("caméra côté serveur", "client", function()
			Procedural.Recul(cameraServeur)
		end)
	end
	echoue("Folder", "classe non gérée", function()
		Procedural.Recul((Instance.new("Folder") :: any) :: PVInstance)
	end)
	echoue("Duree trop courte", "0.02", function()
		Procedural.Recul(cible, { Duree = 0.01 })
	end)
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

-- Capture : rig figé sur Salut à TEMPS_CAPTURE, gardé avec les vues pour screen_capture.
local noteCapture: string? = nil
if GARDER_RIG then
	local ok, erreur = pcall(function()
		local modele = obtenirRig()
		if enEdit then
			Apercu.Poser(modele, Poses.Salut, TEMPS_CAPTURE)
		else
			Apercu.Figer(Joueur.Pour(modele):Charger("Capture", Poses.Salut), TEMPS_CAPTURE)
		end
		local vues = Apercu.DecrireCameras(modele, 8)
		noteCapture = `{modele.Name} gardé, Salut à {TEMPS_CAPTURE} s (GARDER_RIG = false pour nettoyer) :\n{vues}`
	end)
	if not ok then
		noteCapture = `capture impossible : {tostring(erreur)}`
	end
end

-- Nettoyage, même après des échecs (dossier gardé seulement pour la capture).
if not GARDER_RIG then
	dossier:Destroy()
	if racineTests.Parent and #racineTests:GetChildren() == 0 then
		racineTests:Destroy()
	end
end
clone:Destroy()

local entete = `TestAnimation : {reussis}/{total} OK`
if #ignores > 0 then
	entete ..= ` (ignorés : {table.concat(ignores, " ; ")})`
end
table.insert(echecs, 1, entete)
if noteCapture then
	table.insert(echecs, noteCapture)
end
return table.concat(echecs, "\n")
