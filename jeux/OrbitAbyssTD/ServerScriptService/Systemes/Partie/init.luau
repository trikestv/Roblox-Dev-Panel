--!strict
-- Partie : l'hôte de la simulation (ARCHITECTURE §3.1, §4.3, §4.8). Heartbeat, ×2 et ×3 en nombre de pas, chrono du gel,
-- journal vers Diffusion. Le noyau décide de tout : cet hôte n'apporte que le temps réel et les joueurs.
-- À venir : Fin [5] sur partieFin, Arrivee [9b] pour le roster et les profils, Tutoriel [11].
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Config = require("@game/ReplicatedStorage/Config")
local Noyau = require("@game/ReplicatedStorage/Noyau/Partie")
local Stats = require("@game/ReplicatedStorage/Noyau/Stats")
local Types = require("@game/ReplicatedStorage/Noyau/Types")
local Diffusion = require("@game/ServerScriptService/Systemes/Diffusion")
local Intentions = require("@game/ServerScriptService/Systemes/Intentions")

export type Lancement = { sousMap: Types.SousMapId, deck: { Types.TourId } }

local RETARD_MAX_S = 0.25 -- plafond de l'accumulateur : après un gel du serveur, la partie reprend sans rafale de pas
local GRAINE_MAX = 2 ^ 31 - 1

local Partie = {}

local lancement: Lancement? = nil
local etatCourant: Types.Etat? = nil
local accumulateur = 0
local chronoGel: number? = nil -- secondes réelles restantes, quelle que soit la vitesse (CON-18)

local function finirGel(etat: Types.Etat)
	chronoGel = nil
	Noyau.commander(etat, { type = "finGel" })
end

local function pasHote(etat: Types.Etat)
	Noyau.pas(etat)
	if #etat.journal == 0 then
		return
	end
	local evenements = Noyau.vider(etat)
	for _, evenement in evenements do
		if evenement.type == "gel" then
			chronoGel = etat.cfg.boss.cinematique.dureeS
		elseif evenement.type == "partieFin" then
			local r = evenement.resultat
			print(`[OrbitAbyssTD] partie finie : {r.cause}, vague {r.vague}, {r.vies} vies`)
		end
	end
	Diffusion.Recevoir(evenements)
end

local function surHeartbeat(dt: number)
	local etat = etatCourant
	if etat == nil then
		return
	end
	accumulateur = math.min(accumulateur + dt, RETARD_MAX_S)
	local pasS = etat.cfg.temps.dt
	while accumulateur >= pasS do
		accumulateur -= pasS
		for _ = 1, etat.vitesse do
			pasHote(etat)
		end
	end
	local reste = chronoGel
	if reste then
		chronoGel = reste - dt
		if reste - dt <= 0 then
			finirGel(etat)
		end
	end
	Diffusion.Cadencer(etat, dt)
end

local function pousser(joueur: Player, idRequete: number, intention: Types.Intention)
	local etat = etatCourant
	if etat then
		Noyau.pousser(etat, joueur.UserId, idRequete, intention)
	end
end

local function brancherIntentions()
	Intentions.Brancher("Arrivee", function(joueur: Player)
		Partie.Arrivee(joueur)
	end)
	Intentions.Brancher("Placer", function(joueur: Player, idRequete: number, v: { any })
		pousser(joueur, idRequete, { type = "placer", iDeck = v[1], cx = v[2], cz = v[3] })
	end)
	Intentions.Brancher("Ameliorer", function(joueur: Player, idRequete: number, v: { any })
		pousser(joueur, idRequete, { type = "ameliorer", tid = v[1] })
	end)
	Intentions.Brancher("Vendre", function(joueur: Player, idRequete: number, v: { any })
		pousser(joueur, idRequete, { type = "vendre", tid = v[1] })
	end)
	Intentions.Brancher("Cibler", function(joueur: Player, idRequete: number, v: { any })
		pousser(joueur, idRequete, { type = "cibler", tid = v[1], mode = v[2] })
	end)
	Intentions.Brancher("Capacite", function(joueur: Player, idRequete: number, v: { any })
		pousser(joueur, idRequete, { type = "capacite", tid = v[1], cx = v[2], cz = v[3] })
	end)
	Intentions.Brancher("DemanderVitesse", function(joueur: Player, idRequete: number, v: { any })
		pousser(joueur, idRequete, { type = "vitesse", mult = v[1] })
	end)
	Intentions.Brancher("Pret", function(joueur: Player, idRequete: number)
		pousser(joueur, idRequete, { type = "pret" })
	end)
	Intentions.Brancher("PasserCinematique", function(joueur: Player)
		local etat = etatCourant
		if etat == nil or chronoGel == nil or #etat.joueurs ~= 1 or etat.joueurs[1].id ~= joueur.UserId then
			return
		end
		if etat.cfg.boss.cinematique.passableSolo then
			finirGel(etat)
		end
	end)
	-- Le retour au hub suivra, avec Teleport (9b).
	Intentions.Brancher("Abandonner", function(joueur: Player)
		Partie.Quitter(joueur)
	end)
end

-- Rien à copier avant ChargeurMonde (7) : Pret = 0 laisse passer l'écran de chargement du client.
local function poserAssets()
	local assets = Instance.new("Folder")
	assets.Name = "AssetsPartie"
	assets:SetAttribute("Pret", 0)
	assets.Parent = ReplicatedStorage
end

-- lancement nil : serveur réservé sans roster, partie fermée jusqu'à l'étape 9b.
function Partie.Initialiser(depart: Lancement?)
	lancement = depart
	poserAssets()
	brancherIntentions()
	Players.PlayerRemoving:Connect(function(joueur: Player)
		Partie.Quitter(joueur)
	end)
	RunService.Heartbeat:Connect(surHeartbeat)
end

-- La partie part à la première arrivée, avec les joueurs présents : la préparation ne s'écoule pas derrière un chargement.
-- Pas de roster avant l'étape 9b : un joueur venu ensuite regarde, ses intentions sont refusées par le noyau (absent).
function Partie.Lancer(): Types.Etat?
	if etatCourant ~= nil or lancement == nil then
		return etatCourant
	end
	local joueurs: { Types.JoueurDepart } = {}
	for _, joueur in Players:GetPlayers() do
		table.insert(joueurs, { id = joueur.UserId, deck = lancement.deck, pass3 = false })
	end
	local resolue = Stats.resoudre(Config, lancement.sousMap, { lancement.deck })
	local etat = Noyau.creer(resolue, Random.new():NextInteger(1, GRAINE_MAX), joueurs)
	Diffusion.Demarrer(etat)
	Diffusion.Recevoir(Noyau.vider(etat))
	etatCourant = etat
	return etat
end

function Partie.Arrivee(joueur: Player)
	local etat = Partie.Lancer()
	if etat then
		Diffusion.Arrivee(joueur, etat)
	end
end

function Partie.Quitter(joueur: Player)
	local etat = etatCourant
	if etat then
		Noyau.commander(etat, { type = "joueurPart", joueur = joueur.UserId })
	end
end

function Partie.Etat(): Types.Etat?
	return etatCourant
end

-- Debug : des pas tout de suite, journal compris, sans attendre le temps réel.
function Partie.Avancer(pas: number)
	local etat = etatCourant
	if etat then
		for _ = 1, pas do
			pasHote(etat)
		end
	end
end

return Partie
