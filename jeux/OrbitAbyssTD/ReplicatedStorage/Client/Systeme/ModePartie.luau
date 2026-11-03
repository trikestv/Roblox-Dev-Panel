--!strict
-- ModePartie : un client en partie, dans l'ordre de ARCHITECTURE §8.1 : écran de chargement, assets, remotes, Arrivee, snapshot.
-- Préchargement à l'étape 7, HUD à l'étape 5. Les handlers sont branchés avant Arrivee et ne cèdent jamais : les RemoteEvent
-- restent ordonnés, et le premier lot reçu est le snapshot (Diffusion n'écrit qu'aux joueurs arrivés).
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local BoucleEnnemis = require("@game/ReplicatedStorage/Client/Animation/BoucleEnnemis")
local Chargement = require("@game/ReplicatedStorage/Client/UI/Ecrans/Chargement")
local Config = require("@game/ReplicatedStorage/Config")
local Intentions = require("@game/ReplicatedStorage/Client/Systeme/Intentions")
local Miroir = require("@game/ReplicatedStorage/Client/Systeme/Miroir")
local Protocole = require("@game/ReplicatedStorage/Protocole")
local Silhouettes = require("@game/ReplicatedStorage/Client/Modele3D/Silhouettes")
local Stats = require("@game/ReplicatedStorage/Noyau/Stats")
local Types = require("@game/ReplicatedStorage/Noyau/Types")
local Visuels = require("@game/ReplicatedStorage/Client/Modele3D/Visuels")

local ATTENTE_MAX_S = 30 -- technique, sans effet sur le jeu : au-delà, le serveur n'ouvrira pas cette partie
local SCRUTATION_S = 0.1

local ModePartie = {}

local function maintenant(): number
	return workspace:GetServerTimeNow()
end

-- La doc ne garantit pas l'ordre de réplication entre objets et attribut : d'où Pret = n, comparé aux descendants reçus (CONX-1).
local function assetsRecus(ecran: Chargement.Chargement): boolean
	local assets = ReplicatedStorage:WaitForChild("AssetsPartie", ATTENTE_MAX_S)
	if assets == nil then
		return false
	end
	local limite = os.clock() + ATTENTE_MAX_S
	repeat
		local attendus = assets:GetAttribute("Pret")
		if type(attendus) == "number" then
			local recus = #assets:GetDescendants()
			ecran.Progres(recus, attendus)
			if recus >= attendus then
				return true
			end
		end
		task.wait(SCRUTATION_S)
	until os.clock() > limite
	return false
end

-- Le snapshot nomme la sous-map : tout ce qui se dessine se construit ici, sans yield.
local function lancerRendu(instantane: Types.Instantane): Miroir.Miroir
	local decks: { { Types.TourId } } = {}
	for _, joueur in instantane.joueurs do
		table.insert(decks, joueur.deck)
	end
	-- Mêmes decks qu'au serveur, donc mêmes index de capacités.
	local resolue = Stats.resoudre(Config, instantane.sousMap, decks)
	local miroir = Miroir.creer(resolue, Config.Reseau, instantane, maintenant())

	local rendu = Instance.new("Folder")
	rendu.Name = "RenduPartie"
	local ennemis = Instance.new("Folder")
	ennemis.Name = "Ennemis"
	ennemis.Parent = rendu
	local carte = resolue.sousMap
	Silhouettes.tracerChemin(carte, Config.Mondes[carte.monde].palette).Parent = rendu
	BoucleEnnemis.Demarrer(miroir, Visuels.creer(resolue, ennemis))
	rendu.Parent = workspace
	return miroir
end

-- Faux si la partie n'a pas démarré dans les délais : l'écran reste, avec son message.
function ModePartie.Demarrer(): boolean
	local ecran = Chargement.Ouvrir()

	local function echec(raison: string): boolean
		warn(`[OrbitAbyssTD] client : {raison}`)
		ecran.Message("La partie n'a pas pu démarrer.")
		Intentions.Envoyer("RetourHub") -- sans traitant jusqu'à Teleport (9b)
		return false
	end

	if not assetsRecus(ecran) then
		return echec("assets de partie jamais reçus")
	end

	ecran.Message("Connexion à la partie…")
	local remotes = ReplicatedStorage:WaitForChild("Remotes", ATTENTE_MAX_S)
	local intention = remotes and remotes:WaitForChild("Intention", ATTENTE_MAX_S)
	local partie = remotes and remotes:WaitForChild("Partie", ATTENTE_MAX_S)
	local rapide = remotes and remotes:WaitForChild("PartieRapide", ATTENTE_MAX_S)
	if intention == nil or partie == nil or rapide == nil then
		return echec("remotes de partie jamais reçus")
	end
	Intentions.Brancher(intention :: RemoteEvent)
	local remotePartie = partie :: RemoteEvent
	local remoteRapide = rapide :: UnreliableRemoteEvent

	local miroir: Miroir.Miroir? = nil

	remotePartie.OnClientEvent:Connect(function(charge: buffer)
		local lot = Protocole.decoderLot(charge)
		local instantane = lot.instantane
		if instantane then -- un seul par joueur : Diffusion ignore une seconde Arrivee
			miroir = lancerRendu(instantane)
			ecran.Fermer()
		elseif miroir then
			Miroir.appliquerLot(miroir, lot, maintenant())
		end
	end)

	-- Un paquet non fiable peut doubler le snapshot : il est perdu sans dommage, le suivant le remplace.
	remoteRapide.OnClientEvent:Connect(function(charge: buffer)
		if miroir then
			Miroir.appliquerRapide(miroir, Protocole.decoderRapide(charge), maintenant())
		end
	end)

	Intentions.Envoyer("Arrivee")
	local limite = os.clock() + ATTENTE_MAX_S
	while miroir == nil and os.clock() < limite do
		task.wait(SCRUTATION_S)
	end
	if miroir == nil then
		return echec("snapshot jamais reçu") -- serveur réservé sans roster jusqu'à l'étape 9b
	end
	return true
end

return ModePartie
