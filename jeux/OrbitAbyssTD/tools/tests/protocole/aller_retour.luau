--!strict
-- aller_retour : ce que Protocole encode, il le relit à l'identique, bornes de chaque champ comprises (ARCHITECTURE §5).
local Protocole = require("@game/ReplicatedStorage/Protocole")
local Types = require("@game/ReplicatedStorage/Noyau/Types")

local Aide = require("../Aide")

local t = Aide.test("protocole, aller-retour")

local TICK = 123456
local DEMI_QUANTUM = 0.5 / Protocole.QUANTUM_S

local MESSAGES: { Types.MessageFiable } = {
	{ op = "SPAWN", id = 65535, mobIndex = 127, miniBoss = true, decalagePas = 255 },
	{ op = "SPAWN", id = 1, mobIndex = 1, miniBoss = false, decalagePas = 0 },
	{ op = "INVOQUE", id = 300, mobIndex = 25, decalagePas = 3, s = 123.5 },
	{ op = "INVOQUE", id = 301, mobIndex = 1, decalagePas = 255, s = 315.984375 },
	{ op = "MORT", id = 7, cause = "kill" },
	{ op = "MORT", id = 8, cause = "fuite" },
	{ op = "STATUT", statut = { id = 9, masque = 127, ralentiPct = 55, dureeDixiemes = 255 } },
	{ op = "CIBLE", tid = 65535, id = 65534 },
	{ op = "TOUR", tid = 2, quoi = "pose", joueur = 4, iDeck = 5, cx = 255, cz = 0 },
	{ op = "TOUR", tid = 2, quoi = "niveau", joueur = 0, valeur = 5 },
	{ op = "TOUR", tid = 2, quoi = "mode", joueur = 0, valeur = 4 },
	{ op = "TOUR", tid = 2, quoi = "inactif", joueur = 0, valeur = 1 },
	{ op = "TOUR", tid = 2, quoi = "vente", joueur = 0 },
	{ op = "UNITE", id = 1, tid = 2, quoi = "nait", s = 10 },
	{ op = "UNITE", id = 1, tid = 2, quoi = "bloque", s = 20.25, ennemi = 44 },
	{ op = "UNITE", id = 1, tid = 2, quoi = "fin", s = 0 },
	{ op = "VAGUE", vague = 40, phase = "pause", finTick = TICK + 200, corps = 46 },
	{ op = "VAGUE", vague = 1, phase = "combat", finTick = 0, corps = 7 },
	{ op = "VAGUE", vague = 0, phase = "preparation", finTick = TICK + 65535, corps = 0 },
	{ op = "VAGUE", vague = 20, phase = "finie", finTick = 0, corps = 26 },
	{ op = "VIES", vies = 100, perdues = 100 },
	{ op = "VIES", vies = 0, perdues = 1 },
	{ op = "CAPACITE", capaciteIndex = 3, sourceGenre = "boss", sourceId = 500 },
	{ op = "CAPACITE", capaciteIndex = 255, sourceGenre = "tour", sourceId = 65535 },
	{ op = "MECANIQUE", quoi = "preavis", zoneIndex = 2 },
	{ op = "MECANIQUE", quoi = "active", zoneIndex = 65535 },
	{ op = "MECANIQUE", quoi = "fin", zoneIndex = 0 },
	{ op = "REFUS", idRequete = 65535, raison = "passRequis" },
	{ op = "HORLOGE", tick = 4294967295, tempsServeur = 1793620000.125, vitesse = 3, gel = true },
	{ op = "HORLOGE", tick = 0, tempsServeur = 0, vitesse = 1, gel = false },
	{ op = "FIN", resultat = { victoire = true, vague = 40, vies = 100, cause = "victoire" } },
	{ op = "FIN", resultat = { victoire = false, vague = 7, vies = 0, cause = "miniBoss" } },
}

local function allerRetour(messages: { Types.MessageFiable }): Protocole.Lot
	return Protocole.decoderLot(Protocole.encoderLot(TICK, messages))
end

-- ── Un message à la fois ─────────────────────────────────────────────────────────────────────────────

for i, m in MESSAGES do
	local lot = allerRetour({ m })
	t.verifier(lot.tick == TICK and lot.instantane == nil, `message {i} : en-tête du lot`)
	t.verifier(#lot.messages == 1, `message {i} ({m.op}) : {#lot.messages} messages relus`)
	t.verifier(Aide.egaux(m, lot.messages[1], DEMI_QUANTUM), `message {i} ({m.op}) : relu différent`)
end

-- Les 19 refus de ARCHITECTURE §6, les 3 causes de défaite, les 4 phases : aucune valeur ne manque aux listes.
local REFUS: { Types.Refus } = {
	"finie",
	"absent",
	"horsDeck",
	"cash",
	"cellule",
	"occupee",
	"lave",
	"plafond",
	"tourInconnue",
	"proprietaire",
	"niveauMax",
	"mode",
	"sansAttaque",
	"sansCapacite",
	"recharge",
	"point",
	"valeur",
	"passRequis",
	"phase",
}
for _, raison in REFUS do
	local message: Types.MessageFiable = { op = "REFUS", idRequete = 3, raison = raison :: Types.Refus }
	local m = allerRetour({ message }).messages[1]
	t.verifier(m.op == "REFUS" and m.raison == raison, `refus {raison} perdu`)
end
for _, cause in { "victoire", "vies", "boss", "miniBoss" } do
	local resultat: Types.Resultat = { victoire = false, vague = 1, vies = 0, cause = cause :: Types.CauseFin }
	local m = allerRetour({ { op = "FIN", resultat = resultat } }).messages[1]
	t.verifier(m.op == "FIN" and m.resultat.cause == cause, `cause {cause} perdue`)
end

-- ── Un lot : familles coalescées, ce qui crée avant ce qui retire, ordre du journal dans une famille ─────

do
	local lot = allerRetour(MESSAGES)
	t.verifier(#lot.messages == #MESSAGES, "lot complet : des messages perdus")
	local restants = table.clone(MESSAGES)
	for _, relu in lot.messages do
		for i, m in restants do
			if Aide.egaux(m, relu, DEMI_QUANTUM) then
				table.remove(restants, i)
				break
			end
		end
	end
	t.verifier(#restants == 0, `lot complet : {#restants} messages non retrouvés`)

	local melange: { Types.MessageFiable } = {
		{ op = "MORT", id = 5, cause = "kill" },
		{ op = "VIES", vies = 90, perdues = 2 },
		{ op = "SPAWN", id = 5, mobIndex = 1, miniBoss = false, decalagePas = 1 },
		{ op = "MORT", id = 6, cause = "fuite" },
		{ op = "SPAWN", id = 6, mobIndex = 2, miniBoss = false, decalagePas = 0 },
	}
	local relus = allerRetour(melange).messages
	local ordre = {}
	for _, m in relus do
		table.insert(ordre, m.op)
	end
	t.verifier(
		table.concat(ordre, " ") == "SPAWN SPAWN MORT MORT VIES",
		`ordre des familles : {table.concat(ordre, " ")}`
	)
	local premier, second = relus[1], relus[3]
	t.verifier(premier.op == "SPAWN" and premier.id == 5, "ordre du journal perdu dans la famille SPAWN")
	t.verifier(second.op == "MORT" and second.id == 5, "ordre du journal perdu dans la famille MORT")
end

-- Plus de 255 enregistrements : n tient sur un octet, la famille se coupe sans rien perdre.
do
	local messages: { Types.MessageFiable } = {}
	for id = 1, 600 do
		table.insert(messages, { op = "MORT", id = id, cause = "kill" })
	end
	local b = Protocole.encoderLot(TICK, messages)
	t.verifier(buffer.len(b) == 4 + 3 * 2 + 600 * 3, `600 morts : {buffer.len(b)} octets`)
	local relus = Protocole.decoderLot(b).messages
	t.verifier(#relus == 600, `600 morts : {#relus} relues`)
	for id, m in relus do
		t.verifier(m.op == "MORT" and m.id == id, `mort {id} déplacée`)
	end
end

do
	local vide = Protocole.encoderLot(TICK, {})
	t.verifier(buffer.len(vide) == 4, "lot vide : le tick seul")
	t.verifier(#Protocole.decoderLot(vide).messages == 0, "lot vide relu")
end

-- ── Un nombre hors champ ne lève jamais : il couperait le lot de tous les joueurs (§6) ───────────────

do
	local hostiles: { Types.MessageFiable } = {
		{ op = "SPAWN", id = 70000, mobIndex = 500, miniBoss = false, decalagePas = 1000 },
		{ op = "SPAWN", id = -3, mobIndex = -1, miniBoss = false, decalagePas = -9 },
		{ op = "INVOQUE", id = 1, mobIndex = 1, decalagePas = 0, s = 1e9 },
		{ op = "VIES", vies = 100000, perdues = 300 },
		{ op = "REFUS", idRequete = 70000, raison = "phase" },
		{ op = "CIBLE", tid = 0 / 0, id = math.huge },
		{ op = "VAGUE", vague = 999, phase = "combat", finTick = TICK - 5, corps = 999 },
		{ op = "VAGUE", vague = 1, phase = "combat", finTick = TICK + 1000000, corps = 1 },
	}
	local ok, lot = pcall(allerRetour, hostiles)
	t.verifier(ok, `valeurs hors champ : {lot}`)
	if ok then
		local parId: { [number]: number } = {}
		for _, m in lot.messages do
			if m.op == "SPAWN" then
				parId[m.mobIndex] = m.id
				t.verifier(m.decalagePas == 255 or m.decalagePas == 0, "décalage hors champ")
			elseif m.op == "INVOQUE" then
				t.verifier(m.s < 1024, "s hors champ")
			elseif m.op == "VIES" then
				t.verifier(m.vies == 65535 and m.perdues == 255, "vies hors champ")
			elseif m.op == "REFUS" then
				t.verifier(m.idRequete == 65535, "idRequete hors champ")
			end
		end
		t.verifier(parId[127] == 65535 and parId[0] == 0, "id ou index hors champ")
		local echue, lointaine = lot.messages[1], lot.messages[2]
		t.verifier(echue.op == "VAGUE" and echue.finTick == TICK + 1, "échéance passée : doit rester une échéance")
		t.verifier(lointaine.op == "VAGUE" and lointaine.finTick == TICK + 65535, "échéance trop lointaine")
	end
end

-- ── Non fiable ───────────────────────────────────────────────────────────────────────────────────────

do
	local compteurs: Types.Compteurs = {
		tick = TICK,
		cash = { 600, 0, 4294967295 },
		partPvBoss = 65535,
		partBouclierBoss = 1,
		coups = { { id = 12, degats = 900 }, { id = 65535, degats = 65535 } },
	}
	local relu = Protocole.decoderRapide(Protocole.encoderCompteurs(compteurs))
	t.verifier(relu.genre == "compteurs", "genre des compteurs")
	if relu.genre == "compteurs" then
		t.verifier(Aide.egaux(compteurs, relu.compteurs), "compteurs relus différents")
	end
	local sansRien = Protocole.encoderCompteurs({
		tick = 1,
		cash = {},
		partPvBoss = 0,
		partBouclierBoss = 0,
		coups = {},
	})
	t.verifier(buffer.len(sansRien) == 1 + 4 + 1 + 2 + 2 + 1, "compteurs vides")
end

do
	local positions: { { id: number, s: number } } = {}
	for i = 1, 250 do
		table.insert(positions, { id = if i % 2 == 0 then i else i + Protocole.BIT_ALLIE, s = i * 1.25 })
	end
	local resync: Types.Resync = { tick = TICK, positions = positions }
	local tranches = Protocole.encoderResync(resync)
	t.verifier(#tranches == 2, `{#tranches} tranches pour 250 entrées`)
	local relues: { { id: number, s: number } } = {}
	for _, tranche in tranches do
		local relu = Protocole.decoderRapide(tranche)
		t.verifier(relu.genre == "resync", "genre du resync")
		if relu.genre == "resync" then
			t.verifier(relu.resync.tick == TICK, "tick du resync")
			table.move(relu.resync.positions, 1, #relu.resync.positions, #relues + 1, relues)
		end
	end
	t.verifier(Aide.egaux(positions, relues, DEMI_QUANTUM), "positions relues différentes")

	-- Sans ennemi, une tranche quand même : son tick recale l'horloge du client.
	local vide = Protocole.encoderResync({ tick = TICK, positions = {} })
	t.verifier(#vide == 1 and buffer.len(vide[1]) == 5, "resync vide")
end

-- ── Instantané ───────────────────────────────────────────────────────────────────────────────────────

do
	local tours: { Types.TourReseau } = {}
	for i = 1, 80 do
		table.insert(tours, {
			id = i,
			joueur = 1 + i % 4,
			iDeck = 1 + i % 5,
			cx = i,
			cz = 255 - i,
			niveau = i % 6,
			mode = if i % 2 == 0 then "plusFort" else "dernier",
			inactif = i % 3 == 0,
		})
	end
	local ennemis: { { id: number, mobIndex: number, miniBoss: boolean, s: number, statut: Types.StatutReseau? } } = {}
	for i = 1, 200 do
		table.insert(ennemis, {
			id = 1000 + i,
			mobIndex = 1 + i % 25,
			miniBoss = i == 7,
			s = i * 1.5,
			statut = if i % 2 == 0 then { id = 1000 + i, masque = 1, ralentiPct = 35, dureeDixiemes = 20 } else nil,
		})
	end
	local unites: { { id: number, tid: number, s: number } } = {}
	for i = 1, 24 do
		table.insert(unites, { id = i, tid = i * 2, s = i * 3.25 })
	end
	local instantane: Types.Instantane = {
		tick = TICK,
		graine = 2147483647,
		sousMap = "map_space_station",
		phase = "pause",
		finPhase = TICK + 123,
		vague = 12,
		vies = 73,
		vitesse = 2,
		gel = true,
		joueurs = {
			{ id = -1, cash = 600, deck = { "tour_space_drone_laser", "tour_space_canon" } },
			{ id = 9876543210, cash = 4294967295, deck = {} },
		},
		tours = tours,
		ennemis = ennemis,
		unites = unites,
	}
	local lot = Protocole.decoderLot(Protocole.encoderInstantane(instantane))
	t.verifier(lot.tick == TICK and #lot.messages == 0, "un instantané n'est pas un lot de messages")
	t.verifier(lot.instantane ~= nil, "instantané absent du lot")
	t.verifier(Aide.egaux(instantane, lot.instantane, DEMI_QUANTUM), "instantané relu différent")
end

t.fin()
