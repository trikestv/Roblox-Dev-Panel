--!strict
-- Diffusion : seul créateur des remotes S→C, seul expéditeur (ARCHITECTURE §5, MON-11). Coquille mince : format et traduction
-- du journal vivent dans Protocole. Les lots ne partent qu'aux joueurs arrivés : la file d'un RemoteEvent, bornée, déborderait
-- chez un client sans handler. Changement d'état = fiable ; valeur périodique auto-réparée = non fiable.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require("@game/ReplicatedStorage/Config")
local Noyau = require("@game/ReplicatedStorage/Noyau/Partie")
local Protocole = require("@game/ReplicatedStorage/Protocole")
local Types = require("@game/ReplicatedStorage/Noyau/Types")

local Diffusion = {}

local remotePartie: RemoteEvent
local remoteRapide: UnreliableRemoteEvent
local remoteMeta: RemoteEvent

local contexte: Protocole.Contexte
local arrives: { [Player]: boolean } = {}
local enAttente: { Types.Evenement } = {}
local vitesseEnvoyee, gelEnvoye = 0, false
local cumulLot, cumulCompteurs, cumulResync = 0, 0, 0

local bilan = { lots = 0, octetsFiables = 0, rapides = 0, octetsRapides = 0, tropLongs = 0 }

local function envoyerFiable(joueur: Player, lot: buffer)
	remotePartie:FireClient(joueur, lot)
	bilan.lots += 1
	bilan.octetsFiables += buffer.len(lot)
end

local function envoyerRapide(paquet: buffer)
	local taille = buffer.len(paquet)
	if taille > Config.Reseau.chargeMaxNonFiable then
		bilan.tropLongs += 1 -- au-delà du plafond, le moteur le perdrait sans rien dire
		return
	end
	for joueur in arrives do
		remoteRapide:FireClient(joueur, paquet)
		bilan.rapides += 1
		bilan.octetsRapides += taille
	end
end

local function horloge(etat: Types.Etat): Types.MessageFiable
	vitesseEnvoyee, gelEnvoye = etat.vitesse, etat.gel
	return {
		op = "HORLOGE",
		tick = etat.n,
		tempsServeur = workspace:GetServerTimeNow(),
		vitesse = etat.vitesse,
		gel = etat.gel,
	}
end

-- Le lot commun se code une fois ; le privé d'un joueur part à côté, au même tick.
local function envoyerLot(etat: Types.Etat)
	local tickLot = etat.n
	local commun, prives = Protocole.traduire(contexte, enAttente, tickLot)
	enAttente = {}
	if etat.vitesse ~= vitesseEnvoyee or etat.gel ~= gelEnvoye then
		table.insert(commun, horloge(etat))
	end
	if #commun > 0 then
		local lot = Protocole.encoderLot(tickLot, commun)
		for joueur in arrives do
			envoyerFiable(joueur, lot)
		end
	end
	for userId, messages in prives do
		local joueur = Players:GetPlayerByUserId(userId)
		if joueur and arrives[joueur] then
			envoyerFiable(joueur, Protocole.encoderLot(tickLot, messages))
		end
	end
end

local function envoyerCompteurs(etat: Types.Etat)
	local compteurs = Protocole.compteurs(etat, contexte, Config.Reseau.coupsMaxParLot)
	envoyerRapide(Protocole.encoderCompteurs(compteurs))
end

local function envoyerResync(etat: Types.Etat)
	for _, tranche in Protocole.encoderResync(Protocole.resync(etat)) do
		envoyerRapide(tranche)
	end
end

-- Crée les remotes S→C avant tout yield, et rend le dossier : Intentions y pose le sien.
function Diffusion.Initialiser(): Folder
	local dossier = Instance.new("Folder")
	dossier.Name = "Remotes"
	remotePartie = Instance.new("RemoteEvent")
	remotePartie.Name = "Partie"
	remotePartie.Parent = dossier
	remoteRapide = Instance.new("UnreliableRemoteEvent")
	remoteRapide.Name = "PartieRapide"
	remoteRapide.Parent = dossier
	remoteMeta = Instance.new("RemoteEvent")
	remoteMeta.Name = "Meta"
	remoteMeta.Parent = dossier
	dossier.Parent = ReplicatedStorage

	Players.PlayerRemoving:Connect(function(joueur: Player)
		arrives[joueur] = nil
	end)
	return dossier
end

function Diffusion.Demarrer(etat: Types.Etat)
	contexte = Protocole.contexte(etat)
	vitesseEnvoyee, gelEnvoye = etat.vitesse, etat.gel
end

function Diffusion.Recevoir(evenements: { Types.Evenement })
	table.move(evenements, 1, #evenements, #enAttente + 1, enAttente)
end

-- Tout ce qui précède l'instantané y est déjà : le lot en cours part d'abord, et le nouveau venu ne reçoit que la suite.
-- HORLOGE suit aussitôt : l'instantané ne porte pas de temps serveur, et le client ancre son tick estimé dessus.
function Diffusion.Arrivee(joueur: Player, etat: Types.Etat)
	if arrives[joueur] then
		return
	end
	envoyerLot(etat)
	envoyerFiable(joueur, Protocole.encoderInstantane(Noyau.instantane(etat)))
	envoyerFiable(joueur, Protocole.encoderLot(etat.n, { horloge(etat) }))
	arrives[joueur] = true
end

-- Appelé à chaque Heartbeat : lots, compteurs et resync vont en temps réel, quelle que soit la vitesse de partie.
function Diffusion.Cadencer(etat: Types.Etat, dt: number)
	local reseau = Config.Reseau
	cumulLot += dt
	cumulCompteurs += dt
	cumulResync += dt
	if cumulLot >= 1 / reseau.lotHz then
		cumulLot %= 1 / reseau.lotHz
		envoyerLot(etat)
	end
	if cumulCompteurs >= 1 / reseau.compteursHz then
		cumulCompteurs %= 1 / reseau.compteursHz
		envoyerCompteurs(etat)
	end
	if cumulResync >= 1 / reseau.resyncHz then
		cumulResync %= 1 / reseau.resyncHz
		envoyerResync(etat)
	end
end

function Diffusion.Meta(joueur: Player, message: Types.MessageMeta)
	remoteMeta:FireClient(joueur, message)
end

function Diffusion.Bilan(): { [string]: number }
	local copie: { [string]: number } = table.clone(bilan)
	local nombre = 0
	for _ in arrives do
		nombre += 1
	end
	copie.arrives = nombre
	return copie
end

return Diffusion
