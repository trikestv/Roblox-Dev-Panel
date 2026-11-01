--!strict
-- Point d'entrée client d'OrbitAbyssTD (LocalScript, copié dans PlayerScripts de chaque joueur).
-- Le client affiche et envoie des intentions ; le serveur décide.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Kit = ReplicatedStorage:WaitForChild("Kit")

-- [UI] interfaces (skill ui-studio) : écrans construits ici ou dans des modules requis ici.
require(Kit:WaitForChild("UI") :: ModuleScript)

-- [VFX] rend les effets diffusés par le serveur (Reseau.Diffuser côté serveur).
local ReseauVFX = require(Kit:WaitForChild("VFX"):WaitForChild("Reseau") :: ModuleScript)
ReseauVFX.Ecouter()

-- [Animation] animations du personnage local : Animation.Pour(humanoid).
require(Kit:WaitForChild("Animation") :: ModuleScript)

-- [Modele3D] visuels des ancres posées par le serveur : Modele3D.SuivreAncres(), un seul appel par client et
-- seulement quand ReplicatedStorage/Modeles3D contient un module (sinon WaitForChild attend sans fin).
require(Kit:WaitForChild("Modele3D") :: ModuleScript)

print(`[OrbitAbyssTD] client prêt ({Players.LocalPlayer.Name})`)
