--!strict
-- Point d'entrée serveur d'OrbitAbyssTD (Script RunContext Server, seul script serveur du jeu).
-- Les systèmes vont dans des ModuleScripts (ServerScriptService/Systemes/<Nom>.luau) requis puis démarrés ici.
-- Le serveur fait autorité : il valide tout ce que les clients envoient (type, portée, cooldown, droits).

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Kit = ReplicatedStorage:WaitForChild("Kit")

-- [VFX] crée les remotes de diffusion ; ensuite Reseau.Diffuser(...) seulement après validation gameplay.
local Reseau = require(Kit:WaitForChild("VFX"):WaitForChild("Reseau") :: ModuleScript)
Reseau.Initialiser()

-- [Animation] PNJ et modèles animés côté serveur : Animation.Pour(humanoidDuPnj).
require(Kit:WaitForChild("Animation") :: ModuleScript)

-- [Modele3D] copies de modèles préparés (Modele3D.Dupliquer) et ancres de meshes « données » (Modele3D.PoserAncre).
require(Kit:WaitForChild("Modele3D") :: ModuleScript)

print("[OrbitAbyssTD] serveur prêt")
