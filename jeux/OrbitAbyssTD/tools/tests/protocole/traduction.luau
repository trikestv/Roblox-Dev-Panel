--!strict
-- traduction : du journal du noyau au message relu par un client, sur de vraies parties (ARCHITECTURE §4.4, §5).
-- Un miroir minimal rejoue les lots : son état doit rester celui du serveur, qu'il parte du début ou d'un instantané.
local Partie = require("@game/ReplicatedStorage/Noyau/Partie")
local Protocole = require("@game/ReplicatedStorage/Protocole")
local Types = require("@game/ReplicatedStorage/Noyau/Types")

local Aide = require("../Aide")
local Outils = require("../noyau/Outils")

local t = Aide.test("protocole, traduction")

-- Lot de 10 Hz : 2 pas à ×1, 6 à ×3. À ×3, un ennemi naît rarement au tick du lot : le décalage se voit.
local PAS_PAR_LOT = 2
local PAS_PAR_LOT_X3 = 6

type Miroir = {
	tick: number,
	vivants: { [number]: number }, -- id vers mobIndex
	vies: number,
	phase: Types.Phase,
	finPhase: number,
	vague: number,
	fin: Types.Resultat?,
	naissances: { [number]: number }, -- id vers tick d'apparition déduit du lot
}

local function depuisInstantane(i: Types.Instantane): Miroir
	local vivants: { [number]: number } = {}
	for _, e in i.ennemis do
		vivants[e.id] = e.mobIndex
	end
	return {
		tick = i.tick,
		vivants = vivants,
		vies = i.vies,
		phase = i.phase,
		finPhase = i.finPhase,
		vague = i.vague,
		fin = nil,
		naissances = {},
	}
end

local function appliquer(miroir: Miroir, lot: Protocole.Lot)
	t.verifier(lot.tick >= miroir.tick, `lot de tick antérieur : {lot.tick} après {miroir.tick}`)
	miroir.tick = lot.tick
	for _, m in lot.messages do
		if m.op == "SPAWN" or m.op == "INVOQUE" then
			miroir.vivants[m.id] = m.mobIndex
			miroir.naissances[m.id] = lot.tick - m.decalagePas
		elseif m.op == "MORT" then
			t.verifier(miroir.vivants[m.id] ~= nil, `MORT d'un inconnu : {m.id}`)
			miroir.vivants[m.id] = nil
		elseif m.op == "VIES" then
			miroir.vies = m.vies
		elseif m.op == "VAGUE" then
			miroir.phase, miroir.finPhase, miroir.vague = m.phase, m.finTick, m.vague
		elseif m.op == "FIN" then
			miroir.fin = m.resultat
		end
	end
end

local function comparer(miroir: Miroir, etat: Types.Etat, nom: string)
	local nombre = 0
	for _ in miroir.vivants do
		nombre += 1
	end
	t.verifier(nombre == #etat.ennemis, `{nom}, n = {etat.n} : {nombre} vivants, {#etat.ennemis} au serveur`)
	for _, e in etat.ennemis do
		t.verifier(
			etat.cfg.indexMobs[miroir.vivants[e.id]] == e.mob,
			`{nom}, n = {etat.n} : ennemi {e.id} absent ou mauvais mob`
		)
	end
	t.verifier(miroir.vies == etat.vies, `{nom}, n = {etat.n} : {miroir.vies} vies, {etat.vies} au serveur`)
	t.verifier(miroir.phase == etat.phase, `{nom}, n = {etat.n} : phase {miroir.phase}, {etat.phase} au serveur`)
	t.verifier(miroir.vague == etat.vague, `{nom}, n = {etat.n} : vague {miroir.vague}, {etat.vague} au serveur`)
	t.verifier(miroir.finPhase == etat.finPhase, `{nom}, n = {etat.n} : échéance {miroir.finPhase}, {etat.finPhase}`)
end

-- Un hôte comme Systemes/Partie et Diffusion, sans Roblox : un lot tous les PAS_PAR_LOT pas, finGel au gel.
type Hote = { contexte: Protocole.Contexte, enAttente: { Types.Evenement } }

local function hote(etat: Types.Etat): Hote
	return { contexte = Protocole.contexte(etat), enAttente = Partie.vider(etat) }
end

local function pas(h: Hote, etat: Types.Etat)
	Partie.pas(etat)
	for _, e in Partie.vider(etat) do
		table.insert(h.enAttente, e)
		if e.type == "gel" then
			Partie.commander(etat, { type = "finGel" })
		end
	end
end

local function lot(h: Hote, etat: Types.Etat): (Protocole.Lot, { [number]: { Types.MessageFiable } })
	local commun, prives = Protocole.traduire(h.contexte, h.enAttente, etat.n)
	h.enAttente = {}
	return Protocole.decoderLot(Protocole.encoderLot(etat.n, commun)), prives
end

-- ── Défaite sans tour : un client du début, un client arrivé en route ────────────────────────────────

for graine = 1, 8 do
	local etat = Outils.partie(nil, graine)
	local h = hote(etat)
	local premier = depuisInstantane(Partie.instantane(etat))
	local tardif: Miroir? = nil
	local journal: { [number]: number } = {} -- id vers n d'apparition, lu dans le journal avant traduction
	local arrivee = 400 + graine * 700
	local pasParLot = if graine % 2 == 0 then PAS_PAR_LOT else PAS_PAR_LOT_X3

	while etat.phase ~= "finie" do
		for _ = 1, pasParLot do
			pas(h, etat)
		end
		for _, e in h.enAttente do
			if e.type == "spawn" then
				journal[e.id] = e.n
			end
		end
		local relu = lot(h, etat)
		appliquer(premier, relu)
		comparer(premier, etat, `graine {graine}`)
		if tardif then
			appliquer(tardif, relu)
			comparer(tardif, etat, `graine {graine}, arrivant tardif`)
		elseif etat.n >= arrivee then
			local b = Protocole.encoderInstantane(Partie.instantane(etat))
			local i = Protocole.decoderLot(b).instantane
			t.verifier(i ~= nil, "instantané absent")
			if i then
				tardif = depuisInstantane(i)
			end
		end
	end

	t.verifier(tardif ~= nil, `graine {graine} : partie finie avant l'arrivée du tardif`)
	local fin = premier.fin
	t.verifier(fin ~= nil and fin.cause == "vies" and fin.vies == 0 and not fin.victoire, "FIN absent ou faux")
	t.verifier(premier.vies == 0, "le miroir garde des vies après la défaite")
	for id, n in journal do
		t.verifier(premier.naissances[id] == n, `ennemi {id} né en {n}, {premier.naissances[id]} d'après le lot`)
	end
end

-- ── Toute une partie, boss et invocations compris ────────────────────────────────────────────────────

do
	local cfg = Outils.config(function(c)
		c.Economie.viesDepart = 60000
	end)
	local etat = Outils.partie(Outils.resolue(cfg), 3)
	local h = hote(etat)
	local miroir = depuisInstantane(Partie.instantane(etat))
	local capacites: { Types.MessageFiable } = {}
	local invoques, miniBoss, bossId = 0, 0, 0
	while etat.phase ~= "finie" do
		for _ = 1, PAS_PAR_LOT do
			pas(h, etat)
			for _, e in etat.ennemis do
				if e.genre == "boss" then
					bossId = e.id
					e.pv -= e.pvMax * 0.01
				end
			end
		end
		local relu = lot(h, etat)
		appliquer(miroir, relu)
		comparer(miroir, etat, "partie complète")
		for _, m in relu.messages do
			if m.op == "CAPACITE" then
				table.insert(capacites, m)
			elseif m.op == "INVOQUE" then
				invoques += 1
				t.verifier(m.s > 0, "un invoqué ne naît pas à l'entrée")
			elseif m.op == "SPAWN" and m.miniBoss then
				miniBoss += 1
			end
		end
	end
	local boss = etat.cfg.boss
	t.verifier(#capacites == 3, `{#capacites} capacités de boss, 3 seuils attendus`)
	for _, m in capacites do
		if m.op == "CAPACITE" then
			t.verifier(m.sourceGenre == "boss" and m.sourceId == bossId, "capacité : source fausse")
			local id = etat.cfg.indexCapacites[m.capaciteIndex]
			t.verifier(id == boss.capacites[1].id or id == boss.capacites[2].id, `capacité inconnue : {id}`)
		end
	end
	t.verifier(invoques == 8, `{invoques} invoqués, 2 × 4 Météorites attendues`)
	t.verifier(miniBoss == 1, `{miniBoss} mini-boss sur 20 vagues`)
	t.verifier(miroir.fin ~= nil and miroir.fin.victoire, "partie gagnée attendue : boss tué")
end

-- ── Refus : au joueur concerné seulement, avec sa requête ────────────────────────────────────────────

do
	local etat = Outils.partie(nil, 1, 2)
	local h = hote(etat)
	Partie.pousser(etat, 2, 777, { type = "vendre", tid = 1 })
	pas(h, etat)
	local commun, prives = Protocole.traduire(h.contexte, h.enAttente, etat.n)
	local a, b = prives[1], prives[2]
	t.verifier(a == nil, "refus envoyé au mauvais joueur")
	t.verifier(b ~= nil and #b == 1, "refus perdu")
	if b then
		local m = b[1]
		t.verifier(m.op == "REFUS" and m.idRequete == 777 and m.raison == "tourInconnue", "refus faux")
	end
	for _, m in commun do
		t.verifier(m.op ~= "REFUS", "refus diffusé à tous")
	end
end

-- ── Ce que l'étape 3 n'émet pas encore : tours, unités, statuts, mécaniques, tirs ────────────────────

do
	local cfg = Outils.config(function(c)
		table.insert(
			c.SousMaps[Outils.STATION].zones,
			{ id = "z1", type = "lave", rect = { col = 0, lig = 0, nbCol = 1, nbLig = 1 } }
		)
	end)
	local etat = Outils.partie(Outils.resolue(cfg), 1, 2)
	local c = Protocole.contexte(etat)
	local journal: { Types.Evenement } = {
		{ type = "tour", n = 8, tid = 4, quoi = "pose", joueur = 2, iDeck = 3, cx = 7, cz = 9 },
		{ type = "tour", n = 8, tid = 4, quoi = "niveau", joueur = 2, valeur = 3 },
		{ type = "tour", n = 8, tid = 4, quoi = "vente", joueur = 2 },
		{ type = "unite", n = 9, id = 2, tid = 4, quoi = "bloque", s = 12.5, ennemi = 30 },
		{ type = "statut", n = 8, id = 30, nom = "ralentit", valeur = 0.35, fin = 28 },
		{ type = "mecanique", n = 9, quoi = "active", zone = "z1" },
		{ type = "capacite", n = 9, capacite = "cap_inconnue", source = 4 },
		{ type = "tir", n = 9, tid = 4, cible = 30 },
		{ type = "tir", n = 9, tid = 4, cible = 30 },
		{ type = "tir", n = 10, tid = 4, cible = 31 },
		{ type = "coup", n = 9, id = 30, tid = 4, degats = 12.5 },
		{ type = "coup", n = 9, id = 30, tid = 5, degats = 7.5 },
		{ type = "coup", n = 9, id = 31, tid = 4, degats = 3 },
		{ type = "cash", n = 9, joueur = 1, montant = 10, raison = "prime" },
		{ type = "vagueFin", n = 9, vague = 1, validee = true },
		{ type = "gel", n = 9, boss = "boss_space_foreuse" },
	}
	local commun = Protocole.traduire(c, journal, 10)
	local parOp: { [string]: { any } } = {}
	for _, m in commun do
		parOp[m.op] = parOp[m.op] or {}
		table.insert(parOp[m.op], m)
	end
	local pose = parOp.TOUR[1]
	t.verifier(pose.joueur == 2 and pose.iDeck == 3 and pose.cx == 7 and pose.cz == 9, "TOUR pose incomplète")
	t.verifier(parOp.TOUR[2].valeur == 3 and #parOp.TOUR == 3, "TOUR niveau, vente")
	t.verifier(parOp.UNITE[1].ennemi == 30, "UNITE bloque")
	local statut = parOp.STATUT[1].statut
	t.verifier(statut.id == 30 and statut.masque == 1, "STATUT ralenti")
	t.verifier(statut.ralentiPct == 35 and statut.dureeDixiemes == 10, "STATUT : 20 pas à 0,05 s font 1 s")
	t.verifier(parOp.MECANIQUE[1].zoneIndex == 1, "MECANIQUE : index de zone")
	t.verifier(parOp.CAPACITE[1].sourceGenre == "tour", "capacité d'une tour")
	t.verifier(#parOp.CIBLE == 2 and parOp.CIBLE[2].id == 31, "CIBLE ne part qu'au changement de cible")
	t.verifier(parOp.VIES == nil and parOp.REFUS == nil and parOp.FIN == nil, "message sans événement")
	local compteurs = Protocole.compteurs(etat, c, 1)
	t.verifier(#compteurs.coups == 1, "plafond de coups")
	t.verifier(compteurs.coups[1].id == 30 and compteurs.coups[1].degats == 20, "le plus gros coup reste, agrégé")
	t.verifier(#Protocole.compteurs(etat, c, 40).coups == 0, "agrégat non vidé")
end

-- ── Compteurs et resync lus sur l'état ───────────────────────────────────────────────────────────────

do
	local etat = Outils.partie(nil, 1, 2)
	etat.phaseTenue = true
	etat.joueurs[2].cash = 1234
	local boss = Outils.poser(etat, "boss_space_foreuse", 20, "boss")
	local mob = Outils.poser(etat, "mob_space_meteorite", 20)
	boss.pv = boss.pvMax * 0.25
	boss.bouclierPV = boss.pvMax * 0.5
	table.insert(etat.unites, {
		id = 3,
		tour = 1,
		s = 40,
		pv = 1,
		dps = 1,
		vitesse = 6,
		fin = 100,
		blocagesMax = 1,
		bloques = {},
	})
	local c = Protocole.contexte(etat)
	local compteurs = Protocole.compteurs(etat, c, 40)
	t.verifier(Aide.egaux(compteurs.cash, { 600, 1234 }), "cash dans l'ordre du snapshot")
	t.verifier(compteurs.partPvBoss == 16384 and compteurs.partBouclierBoss == 32768, "parts du boss")
	local resync = Protocole.resync(etat)
	t.verifier(#resync.positions == 3 and resync.positions[2].id == mob.id, "resync : ennemis dans l'ordre")
	t.verifier(resync.positions[3].id == 3 + Protocole.BIT_ALLIE, "unité alliée : bit 15")
end

-- ── Instantané : une tour, telle qu'un client la reçoit ──────────────────────────────────────────────

do
	local etat = Outils.partie(nil, 1, 2)
	local faux: any = {
		id = 9,
		joueur = 2,
		fiche = { tour = etat.joueurs[2].deck[1] },
		niveau = 3,
		cx = 5,
		cz = 6,
		mode = "plusProche",
		finInactif = 10,
		sousLave = false,
	}
	table.insert(etat.tours, faux)
	local i = Partie.instantane(etat)
	local attendu: Types.TourReseau =
		{ id = 9, joueur = 2, iDeck = 1, cx = 5, cz = 6, niveau = 3, mode = "plusProche", inactif = true }
	t.verifier(Aide.egaux(i.tours[1], attendu), "tour de l'instantané")
	etat.n = 10
	t.verifier(not Partie.instantane(etat).tours[1].inactif, "inactif après la fin")
	local relu = Protocole.decoderLot(Protocole.encoderInstantane(i)).instantane
	t.verifier(relu ~= nil and Aide.egaux(relu.tours[1], attendu), "tour relue différente")
end

t.fin()
