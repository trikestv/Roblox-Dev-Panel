--!strict
-- Démo client du kit Animation : animations sur le personnage local (côté client = répliqué à tous, règle Roblox)
-- et animations procédurales d'objets locaux devant le spawn.
-- Copier dans jeux/<Jeu>/ReplicatedStorage/DemoAnimation.client.luau (Script client dans ReplicatedStorage,
-- doc scripting/locations.md). Marche aussi dans StarterPlayerScripts grâce au garde ci-dessous.
-- Prérequis : ReplicatedStorage/Kit/Animation. Serveur (facultatif) : DemoAnimation.server.luau. Retirer avant
-- publication.
--
--   1 Salut   2 Attaque (marqueur Impact)   3 SautDeJoie   4 Salut miroir (main gauche)   5 IdleRespiration on/off
--   6 figer / reprendre la dernière animation à mi-course   7 recul caméra   8 porte ouvrir/fermer
--   9 salut joué en local sur le PNJ « PNJDemo » (si la piste serveur à ID temporaire n'apparaît pas)
-- Sources : ID publié de Kit/Animation/Ids.luau s'il est renseigné, sinon définition de Poses (ID temporaire :
-- Studio seulement). Vérification par Claude : get_console_output (« [DemoAnimation] … »), screen_capture.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

-- Un Script RunContext Client placé dans un conteneur Starter s'exécute deux fois (original + copie) :
-- l'original s'arrête ici ; la copie, sous le joueur ou son personnage, continue.
if
	script:FindFirstAncestorOfClass("StarterPlayer")
	or script:FindFirstAncestorOfClass("StarterGui")
	or script:FindFirstAncestorOfClass("StarterPack")
then
	return
end

-- Chemin sans « :: ModuleScript » : luau-lsp ne résout pas un require dont l'argument est casté (type du module
-- perdu, « Unknown require » en strict), et ce cast est inutile (require est typé require(target: any)).
local Animation = require(ReplicatedStorage:WaitForChild("Kit"):WaitForChild("Animation"))

local joueur = Players.LocalPlayer
local DEFINITIONS: { [string]: any } = {
	Salut = Animation.Poses.Salut,
	Attaque = Animation.Poses.Attaque,
	SautDeJoie = Animation.Poses.SautDeJoie,
	IdleRespiration = Animation.Poses.IdleRespiration,
	SalutMiroir = Animation.Miroir(Animation.Poses.Salut, "SalutMiroir"),
}
local TOUCHES: { [Enum.KeyCode]: string } = {
	[Enum.KeyCode.One] = "Salut",
	[Enum.KeyCode.Two] = "Attaque",
	[Enum.KeyCode.Three] = "SautDeJoie",
	[Enum.KeyCode.Four] = "SalutMiroir",
}

local lecteur: any = nil
local derniere: string? = nil
local fige = false

-- ID publié si présent, sinon définition (ID temporaire : Studio seulement, sinon on n'essaie pas).
local function source(nom: string): any?
	local id = Animation.Ids[nom]
	if id ~= nil and id ~= "" then
		return id
	end
	if RunService:IsStudio() then
		return DEFINITIONS[nom]
	end
	warn(`[DemoAnimation] Ids.{nom} vide : publier l'animation (skill animation-roblox)`)
	return nil
end

local function preparerPersonnage(personnage: Model)
	local humanoide = personnage:WaitForChild("Humanoid", 10)
	if humanoide == nil or not humanoide:IsA("Humanoid") then
		warn("[DemoAnimation] pas de Humanoid dans le personnage")
		return
	end
	-- LoadAnimation exige un Animator dans Workspace.
	while not personnage:IsDescendantOf(Workspace) do
		personnage.AncestryChanged:Wait()
	end
	-- Nouveau personnage = nouvel Animator = nouveau lecteur (l'ancien s'est détruit avec l'ancien personnage).
	lecteur = Animation.Pour(humanoide)
	for nom in DEFINITIONS do
		local s = source(nom)
		if s ~= nil then
			local ok, erreur = pcall(lecteur.Charger, lecteur, nom, s)
			if not ok then
				warn(`[DemoAnimation] {nom} : {erreur}`)
			end
		end
	end
	if lecteur:Piste("Attaque") then
		lecteur:SurMarqueur("Attaque", "Impact", function(valeur: string)
			-- Effet client seulement (son, VFX) : les dégâts sont décidés par le serveur.
			print(`[DemoAnimation] marqueur Impact ({valeur})`)
		end)
	end
	if lecteur:Piste("SautDeJoie") then
		lecteur:SurMarqueur("SautDeJoie", "Decollage", function()
			print("[DemoAnimation] marqueur Decollage")
		end)
		lecteur:SurMarqueur("SautDeJoie", "Atterrissage", function()
			print("[DemoAnimation] marqueur Atterrissage")
		end)
	end
	fige = false
	print("[DemoAnimation] personnage prêt (touches 1 à 9)")
end

-- Objets procéduraux locaux (créés par ce client, invisibles pour les autres) ---------------------------------

local function partie(nom: string, taille: Vector3, cf: CFrame, couleur: Color3, forme: Enum.PartType?): Part
	local p = Instance.new("Part")
	p.Name = nom
	p.Anchored = true
	p.CanCollide = nom == "DemoPorte"
	p.Size = taille
	p.CFrame = cf
	p.Color = couleur
	p.Shape = forme or Enum.PartType.Block
	p.Parent = Workspace
	return p
end

local spawnLocation = Workspace:FindFirstChildWhichIsA("SpawnLocation", true)
local origine = if spawnLocation then (spawnLocation :: SpawnLocation).CFrame else CFrame.new(0, 0.5, 0)
local devant = origine * CFrame.new(0, 3, -16)

local piece = partie(
	"DemoPiece",
	Vector3.new(0.4, 2, 2),
	devant * CFrame.new(-6, 0, 0),
	Color3.fromRGB(255, 200, 40),
	Enum.PartType.Cylinder
)
local gemme =
	partie("DemoGemme", Vector3.new(1.2, 1.2, 1.2), devant * CFrame.new(-2, 0, 0), Color3.fromRGB(80, 200, 255))
local orbe = partie(
	"DemoOrbe",
	Vector3.new(1.5, 1.5, 1.5),
	devant * CFrame.new(2, 0, 0),
	Color3.fromRGB(255, 90, 160),
	Enum.PartType.Ball
)
local porte = partie("DemoPorte", Vector3.new(4, 7, 0.4), devant * CFrame.new(7, 0.5, 0), Color3.fromRGB(120, 85, 60))

Animation.Procedural.Tourner(piece, { Vitesse = 120 })
Animation.Procedural.Flotter(gemme, { Amplitude = 0.6, Periode = 2.2, Rotation = 45 })
Animation.Procedural.Pulser(orbe, { Echelle = 1.25, Periode = 0.9 })
local poigneePorte = Animation.Procedural.Porte(porte, { Angle = 100, Duree = 0.7 })

-- Entrées --------------------------------------------------------------------------------------------------------

local function jouer(nom: string)
	if lecteur == nil or lecteur:Piste(nom) == nil then
		warn(`[DemoAnimation] {nom} non chargée`)
		return
	end
	if derniere and derniere ~= nom and fige then
		lecteur:Arreter(derniere, 0.1)
	end
	fige = false
	lecteur:Jouer(nom, { Fondu = 0.1 })
	derniere = nom
	print(`[DemoAnimation] joue {nom}`)
end

local function basculerFige()
	if lecteur == nil or derniere == nil then
		return
	end
	local piste = lecteur:Piste(derniere)
	if piste == nil then
		return
	end
	if fige then
		Animation.Apercu.Reprendre(piste)
		fige = false
	else
		Animation.Apercu.Figer(piste, piste.Length / 2)
		fige = true
	end
	print(`[DemoAnimation] {derniere} {if fige then "figée à mi-course" else "reprise"}`)
end

local lecteurPnj: any = nil
local function saluerPnj()
	local pnj = Workspace:FindFirstChild("PNJDemo")
	local humanoide = if pnj then pnj:FindFirstChildOfClass("Humanoid") else nil
	if humanoide == nil then
		warn("[DemoAnimation] PNJDemo absent (DemoAnimation.server.luau)")
		return
	end
	-- Lecture côté client sur un PNJ : visible par ce client seulement (non répliquée).
	if lecteurPnj == nil or lecteurPnj:EstDetruit() then
		lecteurPnj = Animation.Pour(humanoide)
		local s = source("Salut")
		if s == nil then
			return
		end
		lecteurPnj:Charger("SalutLocal", s)
	end
	lecteurPnj:Jouer("SalutLocal")
	print("[DemoAnimation] salut local sur PNJDemo")
end

UserInputService.InputBegan:Connect(function(entree: InputObject, traite: boolean)
	if traite then
		return
	end
	local nom = TOUCHES[entree.KeyCode]
	if nom then
		jouer(nom)
	elseif entree.KeyCode == Enum.KeyCode.Five then
		if lecteur and lecteur:Piste("IdleRespiration") then
			if lecteur:EstEnCours("IdleRespiration") then
				lecteur:Arreter("IdleRespiration", 0.3)
			else
				lecteur:Jouer("IdleRespiration", { Fondu = 0.3 })
			end
		end
	elseif entree.KeyCode == Enum.KeyCode.Six then
		basculerFige()
	elseif entree.KeyCode == Enum.KeyCode.Seven then
		local camera = Workspace.CurrentCamera
		if camera then
			Animation.Procedural.Recul(camera, { Angle = 4, Recul = 0.2, Lateral = 1.5 })
		end
	elseif entree.KeyCode == Enum.KeyCode.Eight then
		poigneePorte:Basculer()
		print(`[DemoAnimation] porte {if poigneePorte:EstOuverte() then "ouverte" else "fermée"}`)
	elseif entree.KeyCode == Enum.KeyCode.Nine then
		saluerPnj()
	end
end)

if joueur.Character then
	task.spawn(preparerPersonnage, joueur.Character)
end
joueur.CharacterAdded:Connect(preparerPersonnage)
