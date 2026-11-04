--!strict
-- charge : tailles de ARCHITECTURE §5, et aucun paquet non fiable au-delà de 900 octets : plafond moteur 1 000, taille finale
-- imprévisible, et un paquet trop long est perdu sans erreur. Au pire cas de la config, pas à l'exemple.
local Config = require("@game/ReplicatedStorage/Config")
local Protocole = require("@game/ReplicatedStorage/Protocole")
local Types = require("@game/ReplicatedStorage/Noyau/Types")

local Aide = require("../Aide")

local t = Aide.test("protocole, charge")

local PLAFOND = Config.Reseau.chargeMaxNonFiable
local JOUEURS = Config.Coop.joueursMax
local COUPS = Config.Reseau.coupsMaxParLot
local ENNEMIS = Config.Regles.maxEnnemis
local ALLIES = Config.Regles.maxAllies

t.verifier(PLAFOND <= 900, `plafond de {PLAFOND} octets, 900 au plus`)

-- ── Enregistrements du lot fiable : la table de §5, octet pour octet ─────────────────────────────────

local TAILLES: { { Types.MessageFiable | number } } = {
	{ { op = "SPAWN", id = 1, mobIndex = 1, miniBoss = false, decalagePas = 0 }, 4 },
	{ { op = "INVOQUE", id = 1, mobIndex = 1, decalagePas = 0, s = 1 }, 6 },
	{ { op = "MORT", id = 1, cause = "kill" }, 3 },
	{ { op = "STATUT", statut = { id = 1, masque = 1, ralentiPct = 1, dureeDixiemes = 1 } }, 5 },
	{ { op = "CIBLE", tid = 1, id = 1 }, 4 },
	{ { op = "TOUR", tid = 1, quoi = "vente", joueur = 0 }, 3 },
	{ { op = "TOUR", tid = 1, quoi = "niveau", joueur = 0, valeur = 1 }, 4 },
	{ { op = "TOUR", tid = 1, quoi = "pose", joueur = 1, iDeck = 1, cx = 0, cz = 0 }, 7 },
	{ { op = "UNITE", id = 1, tid = 1, quoi = "nait", s = 1 }, 7 },
	{ { op = "UNITE", id = 1, tid = 1, quoi = "bloque", s = 1, ennemi = 1 }, 9 },
	{ { op = "VAGUE", vague = 1, phase = "combat", finTick = 0, corps = 7 }, 5 },
	{ { op = "VIES", vies = 1, perdues = 1 }, 3 },
	{ { op = "CAPACITE", capaciteIndex = 1, sourceGenre = "boss", sourceId = 1 }, 4 },
	{ { op = "MECANIQUE", quoi = "active", zoneIndex = 1 }, 3 },
	{ { op = "REFUS", idRequete = 1, raison = "cash" }, 3 },
	{ { op = "HORLOGE", tick = 1, tempsServeur = 1, vitesse = 1, gel = false }, 14 },
	{ { op = "FIN", resultat = { victoire = true, vague = 1, vies = 1, cause = "victoire" } }, 4 },
}
for _, ligne in TAILLES do
	local m = ligne[1] :: Types.MessageFiable
	local attendu = ligne[2] :: number
	local taille = buffer.len(Protocole.encoderLot(1, { m })) - 4 - 2 -- tick, en-tête de famille
	t.verifier(taille == attendu, `{m.op} : {taille} octets, {attendu} dans ARCHITECTURE §5`)
end

-- ── COMPTEURS : 187 octets au pire ───────────────────────────────────────────────────────────────────

do
	local cash: { number } = table.create(JOUEURS, 4294967295)
	local coups: { { id: number, degats: number } } = {}
	for i = 1, COUPS do
		table.insert(coups, { id = i, degats = 65535 })
	end
	local b = Protocole.encoderCompteurs({
		tick = 4294967295,
		cash = cash,
		partPvBoss = 65535,
		partBouclierBoss = 65535,
		coups = coups,
	})
	t.verifier(buffer.len(b) == 187, `COMPTEURS au pire : {buffer.len(b)} octets, 187 dans ARCHITECTURE §5`)
	t.verifier(buffer.len(b) <= PLAFOND, "COMPTEURS au-delà du plafond")
end

-- ── RESYNC : tranches de 200, unités alliées comprises, de 0 entrée au maximum ───────────────────────

do
	local positions: { { id: number, s: number } } = {}
	for nombre = 0, ENNEMIS + ALLIES do
		if nombre > 0 then
			table.insert(positions, { id = nombre, s = nombre })
		end
		local tranches = Protocole.encoderResync({ tick = 1, positions = positions })
		local entrees = 0
		for _, tranche in tranches do
			local taille = buffer.len(tranche)
			t.verifier(taille <= PLAFOND, `RESYNC de {nombre} entrées : tranche de {taille} octets`)
			entrees += (taille - 5) / 4
		end
		t.verifier(entrees == nombre, `RESYNC de {nombre} entrées : {entrees} envoyées`)
	end
	local pire = Protocole.encoderResync({ tick = 1, positions = table.move(positions, 1, ENNEMIS, 1, {}) })
	t.verifier(#pire == 1 and buffer.len(pire[1]) == 805, "200 ennemis : 805 octets dans ARCHITECTURE §5")
end

-- ── Instantané : fiable, sans plafond moteur, mais à sa taille annoncée ──────────────────────────────

do
	local deck: { Types.TourId } = table.create(Config.Progression.deck.taille, "tour_space_drone_laser_xx")
	local joueurs: { { id: number, cash: number, deck: { Types.TourId } } } = {}
	for id = 1, JOUEURS do
		table.insert(joueurs, { id = id, cash = 0, deck = deck })
	end
	local tours: { Types.TourReseau } = {}
	for id = 1, 80 do
		table.insert(tours, {
			id = id,
			joueur = 1,
			iDeck = 1,
			cx = 0,
			cz = 0,
			niveau = 5,
			mode = "premier",
			inactif = false,
		})
	end
	local ennemis: { { id: number, mobIndex: number, miniBoss: boolean, s: number, statut: Types.StatutReseau? } } = {}
	for id = 1, ENNEMIS do
		table.insert(ennemis, { id = id, mobIndex = 1, miniBoss = false, s = 1 })
	end
	local b = Protocole.encoderInstantane({
		tick = 1,
		graine = 1,
		sousMap = "map_space_station",
		phase = "combat",
		finPhase = 0,
		vague = 1,
		vies = 100,
		vitesse = 1,
		gel = false,
		joueurs = joueurs,
		tours = tours,
		ennemis = ennemis,
		unites = {},
	})
	t.verifier(buffer.len(b) <= 3100, `instantané de 80 tours, 200 ennemis : {buffer.len(b)} octets, 3,1 Ko annoncés`)
end

t.fin()
