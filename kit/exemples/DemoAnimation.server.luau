--!strict
-- Démo serveur du kit Animation : fait apparaître un PNJ R15 devant le spawn et lui fait jouer, côté serveur
-- (règle Roblox : PNJ = serveur, répliqué à tous), IdleRespiration en boucle et Salut toutes les 5 s.
-- Copier dans jeux/<Jeu>/ServerScriptService/DemoAnimation.server.luau. Prérequis : ReplicatedStorage/Kit/Animation.
-- Retirer avant publication.
--
-- PNJ : clone de ServerStorage.PNJDemo (Model R15 avec Humanoid) s'il existe, sinon avatar R15 par défaut créé
-- par Players:CreateHumanoidModelFromDescriptionAsync. Pour fournir le sien sans clic : MCP insert_asset (rig du
-- Creator Store) ou Avatar > Character > R15, puis le déplacer dans ServerStorage et le nommer PNJDemo.
--
-- Source des animations :
--   · ID publié dans Kit/Animation/Ids.luau (Salut, IdleRespiration) : marche partout, répliqué à tous ;
--   · sinon, en Studio seulement : Sequence.Creer(Poses.Salut) + ID temporaire (AnimationClipProvider). Que les
--     clients voient une piste serveur à ID temporaire n'est pas documenté : si le PNJ reste immobile dans la
--     capture, la touche 9 de DemoAnimation.client.luau rejoue le salut en local sur ce PNJ.
-- Vérification par Claude : get_console_output contient « [DemoAnimation] marqueur Salut » à chaque salut.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerStorage = game:GetService("ServerStorage")
local Workspace = game:GetService("Workspace")

-- Chemin sans « :: ModuleScript » : luau-lsp ne résout pas un require dont l'argument est casté (type du module
-- perdu, « Unknown require » en strict), et ce cast est inutile (require est typé require(target: any)).
local Animation = require(ReplicatedStorage:WaitForChild("Kit"):WaitForChild("Animation"))

local NOM_PNJ = "PNJDemo"
local PERIODE_SALUT = 5

local function creerPnj(): Model?
	local modele = ServerStorage:FindFirstChild(NOM_PNJ)
	if modele and modele:IsA("Model") then
		return (modele :: Model):Clone()
	end
	local ok, resultat = pcall(function(): Model
		return Players:CreateHumanoidModelFromDescriptionAsync(
			Instance.new("HumanoidDescription"),
			Enum.HumanoidRigType.R15
		)
	end)
	if not ok then
		warn(`[DemoAnimation] PNJ impossible à créer ({resultat}). Placer un rig R15 dans ServerStorage.{NOM_PNJ}`)
		return nil
	end
	return resultat
end

local function positionDevantSpawn(): CFrame
	local spawn = Workspace:FindFirstChildWhichIsA("SpawnLocation", true)
	local base = if spawn then (spawn :: SpawnLocation).CFrame else CFrame.new(0, 0, 0)
	-- 10 studs devant le spawn, tourné vers lui (le joueur le voit de face en apparaissant).
	local position = base.Position + base.LookVector * 10 + Vector3.new(0, 4, 0)
	return CFrame.lookAt(position, Vector3.new(base.Position.X, position.Y, base.Position.Z))
end

local pnj = creerPnj()
if pnj == nil then
	return
end
local modele = pnj :: Model
modele.Name = NOM_PNJ
modele:PivotTo(positionDevantSpawn())
modele.Parent = Workspace

local humanoide = modele:FindFirstChildOfClass("Humanoid")
if humanoide == nil then
	warn("[DemoAnimation] le PNJ n'a pas de Humanoid")
	return
end

local manquantes = Animation.R15.Manquantes(modele)
if #manquantes > 0 then
	warn(`[DemoAnimation] rig incomplet, parties sans joint : {table.concat(manquantes, ", ")}`)
end

local lecteur = Animation.Pour(humanoide)

-- Source : ID publié si renseigné, sinon définition (ID temporaire, Studio seulement).
local function charger(nom: string, definition: any): boolean
	if Animation.Ids[nom] ~= nil and Animation.Ids[nom] ~= "" then
		lecteur:Charger(nom)
		modele:SetAttribute(`Source{nom}`, "publie")
		return true
	end
	if not RunService:IsStudio() then
		warn(`[DemoAnimation] Ids.{nom} vide : publier l'animation (skill animation-roblox)`)
		return false
	end
	-- Sequence.Creer avec la hiérarchie lue sur le PNJ, puis ID temporaire (fait par Charger).
	lecteur:Charger(nom, definition)
	modele:SetAttribute(`Source{nom}`, "temporaire")
	return true
end

local salutPret = charger("Salut", Animation.Poses.Salut)
local idlePret = charger("IdleRespiration", Animation.Poses.IdleRespiration)

if salutPret then
	lecteur:SurMarqueur("Salut", "Salut", function(valeur: string)
		print(`[DemoAnimation] marqueur Salut ({valeur}) sur {modele.Name}`)
	end)
end
if idlePret then
	lecteur:Jouer("IdleRespiration", { Fondu = 0.3 })
end

local sourceSalut = modele:GetAttribute("SourceSalut")
local sourceIdle = modele:GetAttribute("SourceIdleRespiration")
print(`[DemoAnimation] PNJ prêt : Salut = {sourceSalut}, IdleRespiration = {sourceIdle}`)

-- Boucle de démo : s'arrête quand le PNJ disparaît (le lecteur se nettoie seul : Destroying / mort).
while salutPret and modele.Parent ~= nil and not lecteur:EstDetruit() do
	lecteur:Jouer("Salut", { Fondu = 0.15 })
	task.wait(PERIODE_SALUT)
end
