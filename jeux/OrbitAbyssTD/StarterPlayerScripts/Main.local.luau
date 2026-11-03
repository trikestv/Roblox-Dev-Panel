--!strict
-- Main : point d'entrée client d'OrbitAbyssTD (ARCHITECTURE §2, §8.1). Le client affiche et envoie des intentions, le serveur décide.
-- Une place, deux modes : le serveur publie le sien sur workspace, car PrivateServerId n'est pas répliqué.

if not game:IsLoaded() then
	game.Loaded:Wait()
end

local mode = workspace:GetAttribute("Mode")
while mode == nil do
	workspace:GetAttributeChangedSignal("Mode"):Wait()
	mode = workspace:GetAttribute("Mode")
end

-- Hub : ModeHub, à l'étape 8b.
local demarre = true
if mode == "partie" then
	local ModePartie = require("@game/ReplicatedStorage/Client/Systeme/ModePartie")
	demarre = ModePartie.Demarrer()
end

if demarre then
	print(`[OrbitAbyssTD] client prêt : {mode}`)
end
