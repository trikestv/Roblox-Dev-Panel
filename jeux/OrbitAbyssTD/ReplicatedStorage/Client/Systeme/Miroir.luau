--!strict
-- Miroir : la partie vue par un client, décodée de Protocole (ARCHITECTURE §3.1, §5). Pur : l'heure serveur arrive en paramètre,
-- aucune Instance, testé sous Lune contre le vrai noyau.
-- s avance à chaque image par la formule du serveur (Noyau/Mouvement) ; RESYNC corrige ce qui reste, lissé.
-- Les boucles d'image lisent ennemis et vident entrees et sorties : les remotes ne touchent jamais une instance.
-- À venir avec ce qui les émet : TOUR, UNITE, STATUT, CIBLE (étape 4), masques (étape 4), MECANIQUE (6a).
local Horloge = require("@game/ReplicatedStorage/Client/Systeme/Horloge")
local Mouvement = require("@game/ReplicatedStorage/Noyau/Mouvement")
local Protocole = require("@game/ReplicatedStorage/Protocole")
local Types = require("@game/ReplicatedStorage/Noyau/Types")

-- Les champs de Types.EnnemiMouvement, plus ce que le rendu et le lissage lisent.
export type EnnemiMiroir = {
	id: number,
	mob: string,
	genre: Types.GenreEnnemi,
	vBase: number,
	vMin: number,
	multControle: number,
	s: number,
	sPrec: number,
	i: number,
	ralVal: number,
	ralFin: number,
	etFin: number,
	accVal: number,
	accFin: number,
	bloqueur: number?,
	ecart: number, -- studs que RESYNC reste à rattraper
	ecartV: number, -- studs par seconde réelle
}

export type Miroir = {
	cfg: Types.Resolue,
	horloge: Horloge.Horloge,
	masques: Types.Masques,
	lissageS: number,
	graine: number,
	tick: number, -- dernier lot appliqué
	tickCompteurs: number, -- non fiable : un paquet doublé par le suivant est ignoré
	tickResync: number,
	tickRecu: number, -- le plus récent, tous paquets confondus
	phase: Types.Phase,
	finPhase: number,
	vague: number,
	corps: number,
	vies: number,
	cash: { number }, -- rang du snapshot
	partPvBoss: number,
	partBouclierBoss: number,
	resultat: Types.Resultat?,
	ennemis: { [number]: EnnemiMiroir }, -- par id, parcouru sans ordre : rien ici ne pèse sur la simulation
	entrees: { EnnemiMiroir },
	sorties: { EnnemiMiroir },
}

local Miroir = {}

-- mobIndex 0 : valeur inconnue du serveur (Protocole), l'ennemi n'est pas créé.
local function ajouter(m: Miroir, id: number, mobIndex: number, miniBoss: boolean, s: number): EnnemiMiroir?
	local cfg = m.cfg
	local mob = cfg.indexMobs[mobIndex]
	if mob == nil then
		return nil
	end
	local genre: Types.GenreEnnemi = "normal"
	if mob == cfg.boss.id then
		genre = "boss"
	elseif miniBoss then
		genre = "miniBoss"
	end
	local vBase, vMin, multControle = Mouvement.depart(cfg, mob, genre)
	local e: EnnemiMiroir = {
		id = id,
		mob = mob,
		genre = genre,
		vBase = vBase,
		vMin = vMin,
		multControle = multControle,
		s = s,
		sPrec = s,
		i = math.floor(s) + 1,
		ralVal = 0,
		ralFin = 0,
		etFin = 0,
		accVal = 0,
		accFin = 0,
		bloqueur = nil,
		ecart = 0,
		ecartV = 0,
	}
	m.ennemis[id] = e
	table.insert(m.entrees, e)
	return e
end

-- Le serveur déplace un ennemi dès son pas d'apparition : à la fin du pas de naissance, il a déjà fait un pas.
local function naitre(
	m: Miroir,
	id: number,
	mobIndex: number,
	miniBoss: boolean,
	s0: number,
	naissance: number,
	n: number
)
	local e = ajouter(m, id, mobIndex, miniBoss, s0)
	if e then
		local parcouru = m.cfg.temps.dt * (n - naissance + 1) * Mouvement.vitesse(e, m.masques, n)
		e.s = math.min(s0 + parcouru, m.cfg.chemin.longueur)
		e.sPrec = e.s
		e.i = math.floor(e.s) + 1
	end
end

local function retirer(m: Miroir, id: number)
	local e = m.ennemis[id]
	if e then
		m.ennemis[id] = nil
		table.insert(m.sorties, e)
	end
end

-- Accélération d'un boss : déduite de la config, sans octet de plus (§5). Les seuils y sont déjà résolus, durées en pas.
-- Datée du tick du lot : CAPACITE ne porte pas le sien, et le lot suit l'événement de moins de 0,1 s.
local function capacite(m: Miroir, message: { capaciteIndex: number, sourceId: number }, tickLot: number)
	local boss = m.ennemis[message.sourceId]
	local id = m.cfg.indexCapacites[message.capaciteIndex]
	if boss == nil or id == nil then
		return
	end
	for _, seuil in m.cfg.seuilsBoss do
		if seuil.capacite == id and seuil.effet.verbe == "accelere" then
			local valeurs = seuil.effet.valeurs
			Mouvement.accelerer(boss, valeurs.pct :: number, valeurs.duree :: number, tickLot)
			return
		end
	end
end

local function appliquerMessage(m: Miroir, message: Types.MessageFiable, tickLot: number, n: number, maintenant: number)
	if message.op == "SPAWN" then
		naitre(m, message.id, message.mobIndex, message.miniBoss, 0, tickLot - message.decalagePas, n)
	elseif message.op == "INVOQUE" then
		naitre(m, message.id, message.mobIndex, false, message.s, tickLot - message.decalagePas, n)
	elseif message.op == "MORT" then
		retirer(m, message.id)
	elseif message.op == "VAGUE" then
		m.vague, m.phase, m.finPhase, m.corps = message.vague, message.phase, message.finTick, message.corps
	elseif message.op == "VIES" then
		m.vies = message.vies
	elseif message.op == "CAPACITE" then
		if message.sourceGenre == "boss" then
			capacite(m, message, tickLot)
		end
	elseif message.op == "FIN" then
		m.resultat = message.resultat
		Horloge.ancrer(m.horloge, tickLot, maintenant, m.horloge.vitesse, true) -- plus aucun pas : le serveur s'arrête là
	end
end

-- reseau : Config.Reseau. Tous les clients démarrent par un instantané, arrivants tardifs compris.
function Miroir.creer(cfg: Types.Resolue, reseau: Types.Reseau, i: Types.Instantane, maintenant: number): Miroir
	local cash: { number } = {}
	for _, joueur in i.joueurs do
		table.insert(cash, joueur.cash)
	end
	local m: Miroir = {
		cfg = cfg,
		horloge = Horloge.creer(cfg.temps.dt, i.tick, maintenant, i.vitesse, i.gel),
		masques = Mouvement.masquesVides(cfg.chemin),
		lissageS = reseau.resyncLissageS,
		graine = i.graine,
		tick = i.tick,
		tickCompteurs = i.tick,
		tickResync = i.tick,
		tickRecu = i.tick,
		phase = i.phase,
		finPhase = i.finPhase,
		vague = i.vague,
		corps = 0, -- VAGUE le porte, pas l'instantané
		vies = i.vies,
		cash = cash,
		partPvBoss = 0,
		partBouclierBoss = 0,
		resultat = nil,
		ennemis = {},
		entrees = {},
		sorties = {},
	}
	for _, e in i.ennemis do
		ajouter(m, e.id, e.mobIndex, e.miniBoss, e.s)
	end
	return m
end

-- Un paquet déjà dépassé par un autre ne dit plus rien de l'heure : seul le plus récent recale l'horloge.
local function recaler(m: Miroir, tickPaquet: number, maintenant: number)
	if tickPaquet >= m.tickRecu then
		m.tickRecu = tickPaquet
		Horloge.recaler(m.horloge, tickPaquet, maintenant)
	end
end

function Miroir.appliquerLot(m: Miroir, lot: Protocole.Lot, maintenant: number)
	if lot.tick < m.tick then
		return
	end
	m.tick = lot.tick
	-- HORLOGE d'abord : un ennemi né dans ce lot se place sur la bonne horloge, boss du gel compris.
	for _, message in lot.messages do
		if message.op == "HORLOGE" then
			Horloge.ancrer(m.horloge, message.tick, message.tempsServeur, message.vitesse, message.gel)
		end
	end
	recaler(m, lot.tick, maintenant)
	local n = Horloge.lire(m.horloge, maintenant)
	for _, message in lot.messages do
		appliquerMessage(m, message, lot.tick, n, maintenant)
	end
end

-- La position reçue date de son tick : elle est reportée à maintenant avant d'être comparée. Unités alliées, bit 15 : étape 4.
local function corriger(m: Miroir, resync: Types.Resync, n: number)
	local age = math.max(0, n - resync.tick) * m.cfg.temps.dt
	for _, position in resync.positions do
		local e = m.ennemis[position.id]
		if e then
			e.ecart = position.s + Mouvement.vitesse(e, m.masques, n) * age - e.s
			e.ecartV = e.ecart / m.lissageS
		end
	end
end

function Miroir.appliquerRapide(m: Miroir, rapide: Protocole.Rapide, maintenant: number)
	if rapide.genre == "compteurs" then
		local c = rapide.compteurs
		if c.tick >= m.tickCompteurs then
			m.tickCompteurs = c.tick
			recaler(m, c.tick, maintenant)
			m.cash, m.partPvBoss, m.partBouclierBoss = c.cash, c.partPvBoss, c.partBouclierBoss
		end
	else
		local r = rapide.resync
		if r.tick >= m.tickResync then -- >= : les tranches d'un même RESYNC portent le même tick
			m.tickResync = r.tick
			recaler(m, r.tick, maintenant)
			corriger(m, r, Horloge.lire(m.horloge, maintenant))
		end
	end
end

-- Une image de dtReel secondes réelles. Sans allocation : appelé à chaque image, jusqu'à 200 ennemis.
function Miroir.avancer(m: Miroir, dtReel: number, maintenant: number)
	local masques, longueur = m.masques, m.cfg.chemin.longueur
	local dtSim = Horloge.simule(m.horloge, dtReel)
	local n = Horloge.lire(m.horloge, maintenant)
	for _, e in m.ennemis do
		if dtSim > 0 and Mouvement.avancer(e, masques, n, dtSim, longueur) then
			e.s = longueur -- il attend ici sa MORT : seul le serveur décide d'une fuite
		end
		local ecart = e.ecart
		if ecart ~= 0 then
			local part = e.ecartV * dtReel
			if math.abs(part) >= math.abs(ecart) then
				part = ecart
			end
			e.ecart = ecart - part
			e.s = math.clamp(e.s + part, 0, longueur)
			e.i = math.floor(e.s) + 1
		end
	end
end

return Miroir
