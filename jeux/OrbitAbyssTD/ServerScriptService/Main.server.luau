--!strict
-- Main : ordre de démarrage unique, seul script serveur d'OrbitAbyssTD (ARCHITECTURE §8.1). Le serveur fait autorité.
-- Hors du pcall, Recus.Installer() seulement : sans callback, un reçu est auto-acquitté et perdu (MON-4). Tout le reste,
-- require compris, tourne dans demarrer : une faute de config lève après le branchement, et Recus.Pret n'est jamais appelé.

-- 1. Recus.Installer() ici, en première instruction, à l'étape 8c. Rien ne cède avant lui.

local HAUTEUR_DEPOSE = 4 -- studs au-dessus de departJoueurs, qui peut être sans y : le personnage retombe sur le décor

local function demarrer()
	local Players = game:GetService("Players")
	local RunService = game:GetService("RunService")
	Players.CharacterAutoLoads = false -- avant tout yield : le personnage ne naît que par chargerPersonnage (Q3)

	local Config = require("@game/ReplicatedStorage/Config")
	local Validation = require("@game/ReplicatedStorage/Config/Validation")
	local Types = require("@game/ReplicatedStorage/Noyau/Types")
	local DebugStudio = require("@game/ServerScriptService/Systemes/DebugStudio")
	local Diffusion = require("@game/ServerScriptService/Systemes/Diffusion")
	local Environnement = require("@game/ServerScriptService/Systemes/Environnement")
	local Intentions = require("@game/ServerScriptService/Systemes/Intentions")
	local Mode = require("@game/ServerScriptService/Systemes/Mode")
	local Partie = require("@game/ServerScriptService/Systemes/Partie")

	-- 2. Hub ou partie, publié pour les clients.
	local mode: Types.ModePlace = Mode.Determiner(Config.Debug)

	-- 3. Config invalide : journal, parties fermées.
	local rapport = Validation.verifier(Config)
	if #rapport.erreurs > 0 then
		for _, message in rapport.erreurs do
			warn(`[OrbitAbyssTD] config invalide : {message}`)
		end
		return
	end
	local environnement = Environnement.Determiner(Config.Environnements)

	-- 4. Dans les deux modes. Profil (8a, BindToClose) et Passes (8c) viendront après Intentions.
	local remotes = Diffusion.Initialiser()
	Intentions.Initialiser(remotes, mode)

	-- 5. Partie : Arrivee (9b), ChargeurMonde et ambiance (7). Hub : Assets.Hub, ambiance et sons de Config/Hub (8b).
	-- Hors de Studio, le roster n'existe qu'à l'étape 9b : pas de lancement, partie fermée.
	local lancement: Partie.Lancement? = nil
	if mode == "partie" then
		if RunService:IsStudio() then
			lancement = { sousMap = Config.Debug.sousMap, deck = Config.Debug.deck }
		end
		Partie.Initialiser(lancement)
	end

	-- Le personnage est purement visuel : le noyau l'ignore (Q3). Une chute hors de la carte le ramène sans pénalité.
	local depart: Types.Point? = if lancement then Config.SousMaps[lancement.sousMap].departJoueurs else nil

	local function chargerPersonnage(joueur: Player)
		if joueur.Parent == nil then
			return
		end
		local charge, erreur = pcall(function()
			joueur:LoadCharacterAsync()
		end)
		if not charge then
			warn(`[OrbitAbyssTD] personnage de {joueur.Name} non chargé : {erreur}`)
			return
		end
		local personnage = joueur.Character
		if personnage == nil then
			return
		end
		if depart then
			personnage:PivotTo(CFrame.new(depart.x, (depart.y or 0) + HAUTEUR_DEPOSE, depart.z))
		end
		local humanoid = personnage:FindFirstChildOfClass("Humanoid")
		if humanoid then
			humanoid.Died:Once(function()
				task.delay(Players.RespawnTime, chargerPersonnage, joueur)
			end)
		end
	end

	Players.PlayerAdded:Connect(chargerPersonnage)
	for _, joueur in Players:GetPlayers() do
		task.spawn(chargerPersonnage, joueur)
	end

	DebugStudio.Initialiser(Config, {
		etat = Partie.Etat,
		lancer = function()
			Partie.Lancer()
		end,
		avancer = Partie.Avancer,
		bilans = function(): { [string]: any }
			return { mode = mode, diffusion = Diffusion.Bilan(), ignores = Intentions.Ignores() }
		end,
	})

	-- 6. Recus.Pret(dependances) ici, à l'étape 8c : il libère les reçus en attente.
	print(`[OrbitAbyssTD] serveur prêt : {mode}, {environnement.id}, {#rapport.avertissements} alertes de config`)
end

xpcall(demarrer, function(erreur: unknown)
	warn(`[OrbitAbyssTD] démarrage interrompu, parties fermées : {debug.traceback(tostring(erreur), 2)}`)
end)
