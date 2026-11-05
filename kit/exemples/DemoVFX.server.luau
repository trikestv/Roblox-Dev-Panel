--!strict
-- Démo serveur du kit VFX : diffuse périodiquement une Explosion et un Soin près du spawn.
-- Copier dans jeux/<Jeu>/ServerScriptService/DemoVFX.server.luau, avec DemoVFX.client.luau côté client
-- (qui appelle Reseau.Ecouter). Ne tourne que dans Studio. Retirer avant publication.
-- Le serveur ne crée aucune instance visuelle : il n'envoie qu'un nom de recette, une position et des options.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

if not RunService:IsStudio() then
	return
end

-- Chemin sans « :: ModuleScript » : luau-lsp ne résout pas un require dont l'argument est casté (type du module
-- perdu, « Unknown require » en strict), et ce cast est inutile (require est typé require(target: any)).
local moduleVFX = ReplicatedStorage:WaitForChild("Kit"):WaitForChild("VFX")
local Reseau = require(moduleVFX:WaitForChild("Reseau"))

local PERIODE = 6 -- secondes entre deux cycles
local RAYON_DIFFUSION = 250 -- studs : seuls les joueurs proches reçoivent l'effet

-- Sol devant le spawn (même repère que la galerie du client, décalé sur les côtés).
local function origine(): CFrame
	local apparition = Workspace:FindFirstChildWhichIsA("SpawnLocation", true)
	if apparition and apparition:IsA("SpawnLocation") then
		return apparition.CFrame * CFrame.new(0, apparition.Size.Y / 2, -32)
	end
	return CFrame.new(0, 0.5, -32)
end

Reseau.Initialiser()
print(`[DemoVFX] serveur : Explosion et Soin toutes les {PERIODE} s devant le spawn`)

while true do
	task.wait(PERIODE)
	local base = origine()
	Reseau.Diffuser("Explosion", (base * CFrame.new(10, 0, 0)).Position, { Taille = 1.5 }, { Rayon = RAYON_DIFFUSION })
	task.wait(1)
	Reseau.Diffuser("Soin", (base * CFrame.new(-10, 0, 0)).Position, { Duree = 2 }, { Rayon = RAYON_DIFFUSION })
end
