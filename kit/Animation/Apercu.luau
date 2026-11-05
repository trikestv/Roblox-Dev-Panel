--!strict
-- Aperçu d'animations pour Claude via le MCP Studio : figer un rig sur un instant précis, puis screen_capture.
--
-- Contexte de chaque fonction :
--   Rig, Preparer        : Edit (execute_luau datamodel_type "Edit") ou serveur. Modifient le Workspace.
--   Poser, Reinitialiser : Edit UNIQUEMENT, jeu arrêté (Animator:StepAnimations : niveau plugin, Command Bar
--                          ou plugin, refusé aux Script/LocalScript et pendant un jeu en cours).
--   Figer, Reprendre     : partout où la piste joue (playtest : execute_luau "Client" ou "Server").
--   Cameras, DecrireCameras : partout (calcul seul) → paramètres position / cible de screen_capture.
-- Toujours appeler Reinitialiser avant de rendre la main en Edit : les poses déplacent les parts, et ces
-- positions seraient sauvegardées dans le .rbxlx.
-- Les ID temporaires (Sequence.IdTemporaire) ne valent que dans le DataModel qui les a enregistrés.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Sequence = require(script.Parent.Sequence)
local Types = require(script.Parent.Types)

type DefinitionAnimation = Types.DefinitionAnimation

export type SourceApercu = string | AnimationClip | DefinitionAnimation

export type OptionsRig = {
	Nom: string?, -- défaut "RigApercu"
	Position: Vector3?, -- point au sol sous les pieds, défaut (0, 0, -12) (hors du SpawnLocation)
	Description: HumanoidDescription?, -- défaut : avatar R15 par défaut (blocs)
	Parent: Instance?, -- défaut Workspace
}

export type VueCamera = {
	Position: Vector3,
	Cible: Vector3,
}

local Apercu = {}

local ATTRIBUT_ANCRAGE = "KitAnimation_AncrageOrigine"
local NOM_ANIMATION = "KitAnimation_Apercu"

local function racineDe(modele: Model): BasePart?
	local racine = modele:FindFirstChild("HumanoidRootPart")
	if racine and racine:IsA("BasePart") then
		return racine :: BasePart
	end
	return modele.PrimaryPart
end

local function animateurDe(modele: Model): Animator?
	local controleur: Instance? = modele:FindFirstChildOfClass("Humanoid")
		or modele:FindFirstChildOfClass("AnimationController")
	if controleur == nil then
		return nil
	end
	return controleur:FindFirstChildOfClass("Animator")
end

local function exigerEdit(fonction: string)
	if RunService:IsRunning() then
		error(`Apercu.{fonction} : mode Edit seulement (jeu arrêté). En playtest, utiliser Joueur + Apercu.Figer`, 3)
	end
end

local function pas(animateur: Animator, dt: number)
	local ok, erreur = pcall(function()
		animateur:StepAnimations(dt)
	end)
	if not ok then
		error(
			`Animator:StepAnimations refusé ({erreur}) : appeler depuis execute_luau datamodel_type "Edit" `
				.. "(niveau plugin), jamais depuis un Script, et jeu arrêté",
			3
		)
	end
end

-- Écart gardé avant la fin d'une piste. En Edit (StepAnimations), une piste non bouclée amenée à t ≥ Length reste
-- bloquée dans l'Animator : toujours listée par GetPlayingAnimationTracks et toujours mélangée aux poses suivantes,
-- même après Stop(0), Destroy et un nouveau pas (vu en Studio le 2026-11-05 : épaule à 50° au lieu de 100°).
-- Poser ne l'amène donc jamais exactement à sa fin ; la pose à Length - 1 ms est la pose finale à l'œil.
local MARGE_FIN = 1e-3

local function arreterPistes(animateur: Animator)
	for _, piste in animateur:GetPlayingAnimationTracks() do
		piste:Stop(0)
		piste:Destroy()
	end
end

-- Remet chaque joint au repos (Transform identité) ; Motor6D : CurrentAngle = 0 comme l'exemple officiel.
local function remettreJoints(modele: Model)
	for _, descendant in modele:GetDescendants() do
		if descendant:IsA("Motor6D") then
			local motor = descendant :: Motor6D
			motor.Transform = CFrame.identity
			motor.CurrentAngle = 0
		elseif descendant:IsA("AnimationConstraint") then
			local contrainte = descendant :: AnimationConstraint
			contrainte.Transform = CFrame.identity
		elseif descendant:IsA("Bone") then
			local bone = descendant :: Bone
			bone.Transform = CFrame.identity
		end
	end
end

-- Crée un rig R15 de test (avatar par défaut) dans le Workspace, racine ancrée. Cède (chargement des assets).
-- Échec possible en Edit (non documenté) : insérer alors un rig à la main, Avatar > Character > R15, ou
-- en playtest serveur. Renvoie le Model.
function Apercu.Rig(options: OptionsRig?): Model
	local description: HumanoidDescription = (options and options.Description) or Instance.new("HumanoidDescription")
	local ok, resultat = pcall(function(): Model
		return Players:CreateHumanoidModelFromDescriptionAsync(description, Enum.HumanoidRigType.R15)
	end)
	if not ok then
		error(`Apercu.Rig : création impossible ({resultat}). Rig manuel : Avatar > Character > R15`, 2)
	end
	local rig = resultat :: Model
	rig.Name = if options and options.Nom then options.Nom else "RigApercu"
	local humanoide = rig:FindFirstChildOfClass("Humanoid")
	if humanoide and humanoide:FindFirstChildOfClass("Animator") == nil then
		Instance.new("Animator").Parent = humanoide
	end
	local racine = racineDe(rig)
	local hauteur = 3
	if racine then
		racine.Anchored = true
		hauteur = racine.Size.Y / 2 + (if humanoide then humanoide.HipHeight else 2)
	end
	-- Position = point au sol sous le rig ; le pivot (racine) est placé à HipHeight + demi-hauteur au-dessus.
	local position = (options and options.Position) or Vector3.new(0, 0, -12)
	rig:PivotTo(CFrame.new(position + Vector3.new(0, hauteur, 0)))
	rig.Parent = if options and options.Parent then options.Parent else Workspace
	return rig
end

-- Vérifie le modèle (dans Workspace, Humanoid/AnimationController), crée l'Animator s'il manque, ancre la
-- racine (état d'origine mémorisé en attribut, rétabli par Reinitialiser). Renvoie l'Animator.
function Apercu.Preparer(modele: Model): Animator
	if not modele:IsDescendantOf(Workspace) then
		error(`Apercu.Preparer : {modele:GetFullName()} doit être dans Workspace`, 2)
	end
	local controleur: Instance? = modele:FindFirstChildOfClass("Humanoid")
		or modele:FindFirstChildOfClass("AnimationController")
	if controleur == nil then
		error(`Apercu.Preparer : ni Humanoid ni AnimationController dans {modele:GetFullName()}`, 2)
	end
	local animateur: Animator? = controleur:FindFirstChildOfClass("Animator")
	if animateur == nil then
		local nouveau = Instance.new("Animator")
		nouveau.Parent = controleur
		animateur = nouveau
	end
	local racine = racineDe(modele)
	if racine and racine:GetAttribute(ATTRIBUT_ANCRAGE) == nil then
		racine:SetAttribute(ATTRIBUT_ANCRAGE, racine.Anchored)
		racine.Anchored = true
	end
	return animateur :: Animator
end

local function idDe(modele: Model, source: SourceApercu): string
	if typeof(source) == "string" then
		local texte = source :: string
		return if string.match(texte, "^%d+$") then "rbxassetid://" .. texte else texte
	elseif typeof(source) == "Instance" then
		return Sequence.IdTemporaire(source :: AnimationClip)
	end
	local clip = Sequence.Creer(source :: DefinitionAnimation, { Modele = modele })
	return Sequence.IdTemporaire(clip)
end

-- Fige le modèle sur la pose de l'animation à `temps` secondes (borné à la longueur). Edit seulement.
-- source : DefinitionAnimation (hiérarchie lue sur le modèle), KeyframeSequence/CurveAnimation, ou ID publié.
-- Enchaîner : Poser(t1) → screen_capture → Poser(t2) → screen_capture … → Reinitialiser.
function Apercu.Poser(modele: Model, source: SourceApercu, temps: number): AnimationTrack
	exigerEdit("Poser")
	if typeof(temps) ~= "number" or temps ~= temps or temps < 0 then
		error("Apercu.Poser : temps (nombre ≥ 0) attendu", 2)
	end
	local animateur = Apercu.Preparer(modele)
	arreterPistes(animateur)
	pas(animateur, 0)
	remettreJoints(modele)

	local animation = Instance.new("Animation")
	animation.Name = NOM_ANIMATION
	animation.AnimationId = idDe(modele, source)
	local piste = animateur:LoadAnimation(animation)
	piste:Play(0, 1, 0)
	pas(animateur, 0)
	local longueur = piste.Length
	piste.TimePosition = if longueur > MARGE_FIN then math.min(temps, longueur - MARGE_FIN) else temps
	pas(animateur, 0)
	return piste
end

-- Arrête et détruit les pistes, remet les joints au repos et rétablit l'ancrage d'origine. Edit seulement
-- (en playtest : Lecteur:ArreterTout suffit, l'Animator réécrit les joints à chaque frame).
function Apercu.Reinitialiser(modele: Model)
	exigerEdit("Reinitialiser")
	local animateur = animateurDe(modele)
	if animateur then
		arreterPistes(animateur)
		pas(animateur, 0)
	end
	remettreJoints(modele)
	local racine = racineDe(modele)
	if racine then
		local origine = racine:GetAttribute(ATTRIBUT_ANCRAGE)
		if typeof(origine) == "boolean" then
			racine.Anchored = origine
		end
		racine:SetAttribute(ATTRIBUT_ANCRAGE, nil)
	end
end

-- Playtest : fige une piste en cours (ou la lance) à `temps` secondes. AnimationTrack.TimePosition n'est
-- réglable que pendant la lecture (doc), d'où Play avant. Prendre la capture à la frame suivante (task.wait()).
function Apercu.Figer(piste: AnimationTrack, temps: number)
	if not piste.IsPlaying then
		piste:Play(0)
	end
	piste:AdjustSpeed(0)
	local longueur = piste.Length
	piste.TimePosition = if longueur > 0 then math.clamp(temps, 0, longueur) else math.max(temps, 0)
end

function Apercu.Reprendre(piste: AnimationTrack, vitesse: number?)
	piste:AdjustSpeed(vitesse or 1)
end

-- Points de vue pour screen_capture, calculés depuis la racine (avant = LookVector, droite = RightVector).
function Apercu.Cameras(modele: Model, distance: number?): { [string]: VueCamera }
	local racine = racineDe(modele)
	local repere = if racine then racine.CFrame else modele:GetPivot()
	local d = distance or 9
	local centre = repere.Position + Vector3.new(0, 0.5, 0)
	local haut = Vector3.yAxis
	local avant = repere.LookVector
	local droite = repere.RightVector
	return {
		Face = { Position = centre + avant * d + haut * 1.5, Cible = centre },
		Dos = { Position = centre - avant * d + haut * 1.5, Cible = centre },
		ProfilDroit = { Position = centre + droite * d + haut * 1, Cible = centre },
		ProfilGauche = { Position = centre - droite * d + haut * 1, Cible = centre },
		TroisQuarts = { Position = centre + (avant + droite).Unit * d + haut * 2.5, Cible = centre },
		Dessus = { Position = centre + haut * d + avant * 0.5, Cible = centre },
	}
end

local function texteVecteur(v: Vector3): string
	return string.format("(%.2f, %.2f, %.2f)", v.X, v.Y, v.Z)
end

-- Même chose en texte (valeur de retour lisible d'execute_luau).
function Apercu.DecrireCameras(modele: Model, distance: number?): string
	local vues = Apercu.Cameras(modele, distance)
	local lignes: { string } = {}
	for _, nom in { "Face", "TroisQuarts", "ProfilDroit", "ProfilGauche", "Dos", "Dessus" } do
		local vue = vues[nom]
		table.insert(lignes, `{nom} : position {texteVecteur(vue.Position)} cible {texteVecteur(vue.Cible)}`)
	end
	return table.concat(lignes, "\n")
end

return Apercu
