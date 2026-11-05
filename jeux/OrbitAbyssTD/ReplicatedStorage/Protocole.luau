--!strict
-- Protocole : format binaire du réseau de partie, partagé par le serveur et le client (ARCHITECTURE §5). Pur, testé sous Lune.
-- Lot fiable, remote Partie : u32 tick, puis familles u8 op, u8 n, n × enregistrement. Un instantané est un lot à une seule
-- famille, INSTANTANE. Non fiable, remote PartieRapide : u8 genre, u32 tick, puis COMPTEURS ou RESYNC.
-- Chaque valeur est bornée à son champ à l'écriture : un nombre hors champ ne peut pas couper le lot de tous les joueurs.
-- traduire tient ici et non dans Diffusion : journal vers messages, sans Roblox, donc rejouable sous Lune.
local Types = require("./Noyau/Types")
type Compteurs = Types.Compteurs
type Etat = Types.Etat
type Evenement = Types.Evenement
type Instantane = Types.Instantane
type MessageFiable = Types.MessageFiable
type Resync = Types.Resync
type StatutReseau = Types.StatutReseau
type QuoiUnite = "nait" | "bloque" | "fin"
type QuoiMecanique = "preavis" | "active" | "fin"

export type Lot = { tick: number, messages: { MessageFiable }, instantane: Instantane? }
export type Rapide = { genre: "compteurs", compteurs: Compteurs } | { genre: "resync", resync: Resync }

-- Mémoire de la traduction, une par partie : ce que le journal ne répète pas, et les index du réseau en lecture directe.
export type Contexte = {
	indexMobs: { [string]: number },
	indexCapacites: { [string]: number },
	capacitesBoss: { [string]: boolean },
	indexZones: { [string]: number },
	indexJoueurs: { [number]: number }, -- UserId vers rang dans Instantane.joueurs
	dt: number,
	vague: number,
	corps: number,
	vies: number,
	cibles: { [number]: number }, -- dernier ennemi visé par tour : CIBLE ne part qu'au changement (CON-9)
	coups: { [number]: number }, -- dégâts par ennemi depuis les derniers COMPTEURS
	coupsOrdre: { number },
}

local Protocole = {}

Protocole.QUANTUM_S = 64 -- s en u16 : 1/64 de stud, jusqu'à 1 023 studs
Protocole.BIT_ALLIE = 0x8000 -- unités alliées dans RESYNC, bit 15 de l'id
Protocole.RESYNC_MAX = 200 -- entrées par tranche : 805 octets, sous le plafond de 900
Protocole.PART_MAX = 65535 -- échelle des parts de PV et de bouclier du boss

local TEXTE_MAX = 255
local RAPIDE_COMPTEURS, RAPIDE_RESYNC = 1, 2

-- Numéros d'op : ordre de ARCHITECTURE §5.
local OPS: { string } = {
	"SPAWN",
	"INVOQUE",
	"MORT",
	"STATUT",
	"CIBLE",
	"TOUR",
	"UNITE",
	"VAGUE",
	"VIES",
	"CAPACITE",
	"MECANIQUE",
	"REFUS",
	"HORLOGE",
	"FIN",
}
local OP_INSTANTANE = #OPS + 1

-- Ordre d'écriture dans un lot : ce qui crée avant ce qui lit, ce qui retire après. Dans une famille, l'ordre du journal.
local ORDRE: { string } = {
	"VAGUE",
	"SPAWN",
	"INVOQUE",
	"TOUR",
	"UNITE",
	"STATUT",
	"CIBLE",
	"CAPACITE",
	"MECANIQUE",
	"MORT",
	"VIES",
	"REFUS",
	"HORLOGE",
	"FIN",
}

local PHASES: { Types.Phase } = { "preparation", "combat", "pause", "finie" }
local QUOI_TOUR: { Types.QuoiTour } = { "pose", "niveau", "vente", "mode", "inactif" }
local QUOI_UNITE: { QuoiUnite } = { "nait", "bloque", "fin" }
local QUOI_MECANIQUE: { QuoiMecanique } = { "preavis", "active", "fin" }
local CAUSES_FIN: { Types.CauseFin } = { "victoire", "vies", "boss", "miniBoss" }
local MODES: { Types.ModeCiblage } = { "premier", "dernier", "plusFort", "plusProche" }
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

-- Bits de StatutReseau.masque, par verbe de statut.
local MASQUES_STATUT: { [string]: number } = {
	ralentit = 1,
	etourdit = 2,
	marque = 4,
	reduitArmure = 8,
	dot = 16,
	gagneTrait = 32,
	accelere = 64,
}

local function index<T>(liste: { T }): { [T]: number }
	local inverse: { [T]: number } = {}
	for i, valeur in liste do
		inverse[valeur] = i
	end
	return inverse
end

local CODES = index(OPS)
local INDEX_PHASES = index(PHASES)
local INDEX_QUOI_TOUR = index(QUOI_TOUR)
local INDEX_QUOI_UNITE = index(QUOI_UNITE)
local INDEX_QUOI_MECANIQUE = index(QUOI_MECANIQUE)
local INDEX_CAUSES = index(CAUSES_FIN)
local INDEX_MODES = index(MODES)
local INDEX_REFUS = index(REFUS)

-- ── Écriture ─────────────────────────────────────────────────────────────────────────────────────────

type Ecrivain = { b: buffer, o: number }

local function ecrivain(taille: number): Ecrivain
	return { b = buffer.create(taille), o = 0 }
end

local function reserver(e: Ecrivain, n: number)
	local taille = buffer.len(e.b)
	if e.o + n > taille then
		local grand = buffer.create(math.max(taille * 2, e.o + n))
		buffer.copy(grand, 0, e.b, 0, e.o)
		e.b = grand
	end
end

local function borne(v: number, max: number): number
	return math.clamp(math.round(v), 0, max)
end

local function ecrire8(e: Ecrivain, v: number)
	reserver(e, 1)
	buffer.writeu8(e.b, e.o, borne(v, 0xFF))
	e.o += 1
end

local function ecrire16(e: Ecrivain, v: number)
	reserver(e, 2)
	buffer.writeu16(e.b, e.o, borne(v, 0xFFFF))
	e.o += 2
end

local function ecrire32(e: Ecrivain, v: number)
	reserver(e, 4)
	buffer.writeu32(e.b, e.o, borne(v, 0xFFFFFFFF))
	e.o += 4
end

local function ecrireF64(e: Ecrivain, v: number)
	reserver(e, 8)
	buffer.writef64(e.b, e.o, v)
	e.o += 8
end

local function ecrireS(e: Ecrivain, s: number)
	ecrire16(e, s * Protocole.QUANTUM_S)
end

local function ecrireTexte(e: Ecrivain, texte: string)
	local n = math.min(#texte, TEXTE_MAX)
	ecrire8(e, n)
	reserver(e, n)
	buffer.writestring(e.b, e.o, texte, n)
	e.o += n
end

local function extraire(e: Ecrivain): buffer
	local b = buffer.create(e.o)
	buffer.copy(b, 0, e.b, 0, e.o)
	return b
end

-- Le rang 0 n'existe dans aucune liste : une valeur inconnue s'écrit 0 au lieu de lever.
local function ecrireRang(e: Ecrivain, rang: number?)
	ecrire8(e, rang or 0)
end

local function ecrireMessage(e: Ecrivain, tickLot: number, m: MessageFiable)
	if m.op == "SPAWN" then
		ecrire16(e, m.id)
		ecrire8(e, bit32.bor(borne(m.mobIndex, 0x7F), if m.miniBoss then 0x80 else 0))
		ecrire8(e, m.decalagePas)
	elseif m.op == "INVOQUE" then
		ecrire16(e, m.id)
		ecrire8(e, m.mobIndex)
		ecrire8(e, m.decalagePas)
		ecrireS(e, m.s)
	elseif m.op == "MORT" then
		ecrire16(e, m.id)
		ecrire8(e, if m.cause == "fuite" then 1 else 0)
	elseif m.op == "STATUT" then
		local statut = m.statut
		ecrire16(e, statut.id)
		ecrire8(e, statut.masque)
		ecrire8(e, statut.ralentiPct)
		ecrire8(e, statut.dureeDixiemes)
	elseif m.op == "CIBLE" then
		ecrire16(e, m.tid)
		ecrire16(e, m.id)
	elseif m.op == "TOUR" then
		ecrire16(e, m.tid)
		ecrireRang(e, INDEX_QUOI_TOUR[m.quoi])
		if m.quoi == "pose" then
			ecrire8(e, m.joueur)
			ecrire8(e, m.iDeck or 0)
			ecrire8(e, m.cx or 0)
			ecrire8(e, m.cz or 0)
		elseif m.quoi ~= "vente" then
			ecrire8(e, m.valeur or 0)
		end
	elseif m.op == "UNITE" then
		ecrire16(e, m.id)
		ecrire16(e, m.tid)
		ecrireRang(e, INDEX_QUOI_UNITE[m.quoi])
		ecrireS(e, m.s)
		if m.quoi == "bloque" then
			ecrire16(e, m.ennemi or 0)
		end
	elseif m.op == "VAGUE" then
		ecrire8(e, m.vague)
		ecrireRang(e, INDEX_PHASES[m.phase])
		-- En pas relatifs ; 0 dit « sans échéance », donc une échéance échue reste à 1.
		ecrire16(e, if m.finTick > 0 then math.max(1, m.finTick - tickLot) else 0)
		ecrire8(e, m.corps)
	elseif m.op == "VIES" then
		ecrire16(e, m.vies)
		ecrire8(e, m.perdues)
	elseif m.op == "CAPACITE" then
		ecrire8(e, m.capaciteIndex)
		ecrire8(e, if m.sourceGenre == "tour" then 1 else 0)
		ecrire16(e, m.sourceId)
	elseif m.op == "MECANIQUE" then
		ecrireRang(e, INDEX_QUOI_MECANIQUE[m.quoi])
		ecrire16(e, m.zoneIndex)
	elseif m.op == "REFUS" then
		ecrire16(e, m.idRequete)
		ecrireRang(e, INDEX_REFUS[m.raison])
	elseif m.op == "HORLOGE" then
		ecrire32(e, m.tick)
		ecrireF64(e, m.tempsServeur)
		ecrire8(e, m.vitesse)
		ecrire8(e, if m.gel then 1 else 0)
	elseif m.op == "FIN" then
		local r = m.resultat
		ecrire8(e, if r.victoire then 1 else 0)
		ecrire8(e, r.vague)
		ecrire8(e, r.vies)
		ecrireRang(e, INDEX_CAUSES[r.cause])
	end
end

-- Coalesce par op, n tenant sur un octet : une famille trop longue se coupe en deux familles de même op.
function Protocole.encoderLot(tickLot: number, messages: { MessageFiable }): buffer
	local parOp: { [string]: { MessageFiable } } = {}
	for _, m in messages do
		local famille = parOp[m.op]
		if famille then
			table.insert(famille, m)
		else
			parOp[m.op] = { m }
		end
	end
	local e = ecrivain(64 + 8 * #messages)
	ecrire32(e, tickLot)
	for _, op in ORDRE do
		local famille = parOp[op]
		if famille then
			local debut = 1
			while debut <= #famille do
				local fin = math.min(debut + 0xFF - 1, #famille)
				ecrire8(e, CODES[op])
				ecrire8(e, fin - debut + 1)
				for i = debut, fin do
					ecrireMessage(e, tickLot, famille[i])
				end
				debut = fin + 1
			end
		end
	end
	return extraire(e)
end

function Protocole.encoderInstantane(i: Instantane): buffer
	local e = ecrivain(4096)
	ecrire32(e, i.tick)
	ecrire8(e, OP_INSTANTANE)
	ecrire32(e, i.graine)
	ecrireTexte(e, i.sousMap)
	ecrireRang(e, INDEX_PHASES[i.phase])
	ecrire32(e, i.finPhase)
	ecrire8(e, i.vague)
	ecrire16(e, i.vies)
	ecrire8(e, i.vitesse)
	ecrire8(e, if i.gel then 1 else 0)

	ecrire8(e, #i.joueurs)
	for _, joueur in i.joueurs do
		ecrireF64(e, joueur.id) -- un UserId dépasse 32 bits, et il est négatif sur un test local
		ecrire32(e, joueur.cash)
		ecrire8(e, #joueur.deck)
		for _, tour in joueur.deck do
			ecrireTexte(e, tour)
		end
	end

	ecrire16(e, #i.tours)
	for _, t in i.tours do
		ecrire16(e, t.id)
		ecrire8(e, t.joueur)
		ecrire8(e, t.iDeck)
		ecrire8(e, t.cx)
		ecrire8(e, t.cz)
		ecrire8(e, t.niveau)
		ecrireRang(e, INDEX_MODES[t.mode])
		ecrire8(e, if t.inactif then 1 else 0)
	end

	ecrire16(e, #i.ennemis)
	for _, ennemi in i.ennemis do
		ecrire16(e, ennemi.id)
		ecrire8(e, bit32.bor(borne(ennemi.mobIndex, 0x7F), if ennemi.miniBoss then 0x80 else 0))
		ecrireS(e, ennemi.s)
		local statut = ennemi.statut
		ecrire8(e, if statut then statut.masque else 0)
		ecrire8(e, if statut then statut.ralentiPct else 0)
		ecrire8(e, if statut then statut.dureeDixiemes else 0)
	end

	ecrire16(e, #i.unites)
	for _, u in i.unites do
		ecrire16(e, u.id)
		ecrire16(e, u.tid)
		ecrireS(e, u.s)
	end
	return extraire(e)
end

function Protocole.encoderCompteurs(c: Compteurs): buffer
	local e = ecrivain(1 + 4 + 1 + 4 * #c.cash + 2 + 2 + 1 + 4 * #c.coups)
	ecrire8(e, RAPIDE_COMPTEURS)
	ecrire32(e, c.tick)
	ecrire8(e, #c.cash)
	for _, cash in c.cash do
		ecrire32(e, cash)
	end
	ecrire16(e, c.partPvBoss)
	ecrire16(e, c.partBouclierBoss)
	ecrire8(e, #c.coups)
	for _, coup in c.coups do
		ecrire16(e, coup.id)
		ecrire16(e, coup.degats)
	end
	return e.b
end

-- Une tranche par RESYNC_MAX entrées, et toujours au moins une : sans ennemi, le tick seul recale l'horloge du client.
function Protocole.encoderResync(r: Resync): { buffer }
	local tranches: { buffer } = {}
	local total = #r.positions
	local debut = 1
	repeat
		local fin = math.min(debut + Protocole.RESYNC_MAX - 1, total)
		local e = ecrivain(1 + 4 + 4 * (fin - debut + 1))
		ecrire8(e, RAPIDE_RESYNC)
		ecrire32(e, r.tick)
		for i = debut, fin do
			local position = r.positions[i]
			ecrire16(e, position.id)
			ecrireS(e, position.s)
		end
		table.insert(tranches, e.b)
		debut = fin + 1
	until debut > total
	return tranches
end

-- ── Lecture : sans yield, l'ordre des RemoteEvent reste celui de l'envoi ─────────────────────────────

type Lecteur = { b: buffer, o: number }

local function lire8(l: Lecteur): number
	local v = buffer.readu8(l.b, l.o)
	l.o += 1
	return v
end

local function lire16(l: Lecteur): number
	local v = buffer.readu16(l.b, l.o)
	l.o += 2
	return v
end

local function lire32(l: Lecteur): number
	local v = buffer.readu32(l.b, l.o)
	l.o += 4
	return v
end

local function lireF64(l: Lecteur): number
	local v = buffer.readf64(l.b, l.o)
	l.o += 8
	return v
end

local function lireS(l: Lecteur): number
	return lire16(l) / Protocole.QUANTUM_S
end

local function lireTexte(l: Lecteur): string
	local n = lire8(l)
	local texte = buffer.readstring(l.b, l.o, n)
	l.o += n
	return texte
end

local function lireMessage(l: Lecteur, tickLot: number, op: string): MessageFiable
	if op == "SPAWN" then
		local id = lire16(l)
		local genre = lire8(l)
		local decalage = lire8(l)
		return {
			op = "SPAWN",
			id = id,
			mobIndex = bit32.band(genre, 0x7F),
			miniBoss = bit32.band(genre, 0x80) ~= 0,
			decalagePas = decalage,
		}
	elseif op == "INVOQUE" then
		local id = lire16(l)
		local mobIndex = lire8(l)
		local decalage = lire8(l)
		local s = lireS(l)
		return { op = "INVOQUE", id = id, mobIndex = mobIndex, decalagePas = decalage, s = s }
	elseif op == "MORT" then
		local id = lire16(l)
		local cause: "kill" | "fuite" = if lire8(l) == 1 then "fuite" else "kill"
		return { op = "MORT", id = id, cause = cause }
	elseif op == "STATUT" then
		local id = lire16(l)
		local masque = lire8(l)
		local ralenti = lire8(l)
		local duree = lire8(l)
		return { op = "STATUT", statut = { id = id, masque = masque, ralentiPct = ralenti, dureeDixiemes = duree } }
	elseif op == "CIBLE" then
		local tid = lire16(l)
		local id = lire16(l)
		return { op = "CIBLE", tid = tid, id = id }
	elseif op == "TOUR" then
		local tid = lire16(l)
		local quoi: Types.QuoiTour = QUOI_TOUR[lire8(l)]
		if quoi == "pose" then
			local joueur = lire8(l)
			local iDeck = lire8(l)
			local cx = lire8(l)
			local cz = lire8(l)
			return { op = "TOUR", tid = tid, quoi = quoi, joueur = joueur, iDeck = iDeck, cx = cx, cz = cz }
		elseif quoi == "vente" then
			return { op = "TOUR", tid = tid, quoi = quoi, joueur = 0 }
		end
		return { op = "TOUR", tid = tid, quoi = quoi, joueur = 0, valeur = lire8(l) }
	elseif op == "UNITE" then
		local id = lire16(l)
		local tid = lire16(l)
		local quoi: QuoiUnite = QUOI_UNITE[lire8(l)]
		local s = lireS(l)
		return {
			op = "UNITE",
			id = id,
			tid = tid,
			quoi = quoi,
			s = s,
			ennemi = if quoi == "bloque" then lire16(l) else nil,
		}
	elseif op == "VAGUE" then
		local vague = lire8(l)
		local phase: Types.Phase = PHASES[lire8(l)]
		local relatif = lire16(l)
		local corps = lire8(l)
		return {
			op = "VAGUE",
			vague = vague,
			phase = phase,
			finTick = if relatif > 0 then tickLot + relatif else 0,
			corps = corps,
		}
	elseif op == "VIES" then
		local vies = lire16(l)
		local perdues = lire8(l)
		return { op = "VIES", vies = vies, perdues = perdues }
	elseif op == "CAPACITE" then
		local capaciteIndex = lire8(l)
		local genre: "boss" | "tour" = if lire8(l) == 1 then "tour" else "boss"
		local sourceId = lire16(l)
		return { op = "CAPACITE", capaciteIndex = capaciteIndex, sourceGenre = genre, sourceId = sourceId }
	elseif op == "MECANIQUE" then
		local quoi: QuoiMecanique = QUOI_MECANIQUE[lire8(l)]
		local zoneIndex = lire16(l)
		return { op = "MECANIQUE", quoi = quoi, zoneIndex = zoneIndex }
	elseif op == "REFUS" then
		local idRequete = lire16(l)
		local raison: Types.Refus = REFUS[lire8(l)]
		return { op = "REFUS", idRequete = idRequete, raison = raison }
	elseif op == "HORLOGE" then
		local horloge = lire32(l)
		local tempsServeur = lireF64(l)
		local vitesse = lire8(l)
		local gel = lire8(l) == 1
		return { op = "HORLOGE", tick = horloge, tempsServeur = tempsServeur, vitesse = vitesse, gel = gel }
	end
	local victoire = lire8(l) == 1
	local vague = lire8(l)
	local vies = lire8(l)
	local cause: Types.CauseFin = CAUSES_FIN[lire8(l)]
	return { op = "FIN", resultat = { victoire = victoire, vague = vague, vies = vies, cause = cause } }
end

local function lireInstantane(l: Lecteur, tickLot: number): Instantane
	local graine = lire32(l)
	local sousMap = lireTexte(l)
	local phase: Types.Phase = PHASES[lire8(l)]
	local finPhase = lire32(l)
	local vague = lire8(l)
	local vies = lire16(l)
	local vitesse = lire8(l)
	local gel = lire8(l) == 1

	local joueurs: { { id: number, cash: number, deck: { Types.TourId } } } = {}
	for _ = 1, lire8(l) do
		local id = lireF64(l)
		local cash = lire32(l)
		local deck: { Types.TourId } = {}
		for _ = 1, lire8(l) do
			table.insert(deck, lireTexte(l))
		end
		table.insert(joueurs, { id = id, cash = cash, deck = deck })
	end

	local tours: { Types.TourReseau } = {}
	for _ = 1, lire16(l) do
		local id = lire16(l)
		local joueur = lire8(l)
		local iDeck = lire8(l)
		local cx = lire8(l)
		local cz = lire8(l)
		local niveau = lire8(l)
		local mode: Types.ModeCiblage = MODES[lire8(l)]
		local inactif = lire8(l) == 1
		table.insert(tours, {
			id = id,
			joueur = joueur,
			iDeck = iDeck,
			cx = cx,
			cz = cz,
			niveau = niveau,
			mode = mode,
			inactif = inactif,
		})
	end

	local ennemis: { { id: number, mobIndex: number, miniBoss: boolean, s: number, statut: StatutReseau? } } = {}
	for _ = 1, lire16(l) do
		local id = lire16(l)
		local genre = lire8(l)
		local s = lireS(l)
		local masque = lire8(l)
		local ralenti = lire8(l)
		local duree = lire8(l)
		local statut: StatutReseau? = nil
		if masque ~= 0 then
			statut = { id = id, masque = masque, ralentiPct = ralenti, dureeDixiemes = duree }
		end
		table.insert(ennemis, {
			id = id,
			mobIndex = bit32.band(genre, 0x7F),
			miniBoss = bit32.band(genre, 0x80) ~= 0,
			s = s,
			statut = statut,
		})
	end

	local unites: { { id: number, tid: number, s: number } } = {}
	for _ = 1, lire16(l) do
		local id = lire16(l)
		local tid = lire16(l)
		local s = lireS(l)
		table.insert(unites, { id = id, tid = tid, s = s })
	end

	return {
		tick = tickLot,
		graine = graine,
		sousMap = sousMap,
		phase = phase,
		finPhase = finPhase,
		vague = vague,
		vies = vies,
		vitesse = vitesse,
		gel = gel,
		joueurs = joueurs,
		tours = tours,
		ennemis = ennemis,
		unites = unites,
	}
end

-- Lot fiable ou instantané, même remote : Lot.instantane dit lequel des deux.
function Protocole.decoderLot(b: buffer): Lot
	local l: Lecteur = { b = b, o = 0 }
	local tickLot = lire32(l)
	local messages: { MessageFiable } = {}
	local instantane: Instantane? = nil
	local taille = buffer.len(b)
	while l.o < taille do
		local code = lire8(l)
		if code == OP_INSTANTANE then
			instantane = lireInstantane(l, tickLot)
		else
			local op = OPS[code]
			for _ = 1, lire8(l) do
				table.insert(messages, lireMessage(l, tickLot, op))
			end
		end
	end
	return { tick = tickLot, messages = messages, instantane = instantane }
end

function Protocole.decoderRapide(b: buffer): Rapide
	local l: Lecteur = { b = b, o = 0 }
	local genre = lire8(l)
	local tickLot = lire32(l)
	if genre == RAPIDE_COMPTEURS then
		local cash: { number } = {}
		for _ = 1, lire8(l) do
			table.insert(cash, lire32(l))
		end
		local partPv = lire16(l)
		local partBouclier = lire16(l)
		local coups: { { id: number, degats: number } } = {}
		for _ = 1, lire8(l) do
			local id = lire16(l)
			local degats = lire16(l)
			table.insert(coups, { id = id, degats = degats })
		end
		return {
			genre = "compteurs",
			compteurs = {
				tick = tickLot,
				cash = cash,
				partPvBoss = partPv,
				partBouclierBoss = partBouclier,
				coups = coups,
			},
		}
	end
	local positions: { { id: number, s: number } } = {}
	while l.o < buffer.len(b) do
		local id = lire16(l)
		local s = lireS(l)
		table.insert(positions, { id = id, s = s })
	end
	return { genre = "resync", resync = { tick = tickLot, positions = positions } }
end

-- ── Traduction : journal du noyau vers messages ──────────────────────────────────────────────────────

function Protocole.contexte(etat: Etat): Contexte
	local cfg = etat.cfg
	local capacitesBoss: { [string]: boolean } = {}
	for _, capacite in cfg.boss.capacites do
		capacitesBoss[capacite.id] = true
	end
	local indexZones: { [string]: number } = {}
	for i, zone in cfg.sousMap.zones do
		indexZones[zone.id] = i
	end
	local indexJoueurs: { [number]: number } = {}
	for i, joueur in etat.joueurs do
		indexJoueurs[joueur.id] = i
	end
	return {
		indexMobs = index(cfg.indexMobs),
		indexCapacites = index(cfg.indexCapacites),
		capacitesBoss = capacitesBoss,
		indexZones = indexZones,
		indexJoueurs = indexJoueurs,
		dt = cfg.temps.dt,
		vague = etat.vague,
		corps = 0,
		vies = etat.vies,
		cibles = {},
		coups = {},
		coupsOrdre = {},
	}
end

-- Renvoie les messages de tous les joueurs, puis ceux d'un seul, par UserId. tickLot : le tick du lot qui les portera.
-- Sans message : gel, que HORLOGE porte ; vagueFin, que le client n'affiche pas ; cash, que COMPTEURS porte.
function Protocole.traduire(
	c: Contexte,
	evenements: { Evenement },
	tickLot: number
): ({ MessageFiable }, { [number]: { MessageFiable } })
	local commun: { MessageFiable } = {}
	local prives: { [number]: { MessageFiable } } = {}
	for _, ev in evenements do
		if ev.type == "phase" then
			table.insert(commun, { op = "VAGUE", vague = c.vague, phase = ev.phase, finTick = ev.fin, corps = c.corps })
		elseif ev.type == "vagueDebut" then
			c.vague, c.corps = ev.vague, ev.corps
		elseif ev.type == "partieFin" then
			table.insert(commun, { op = "FIN", resultat = ev.resultat })
		elseif ev.type == "spawn" then
			local mobIndex = c.indexMobs[ev.mob] or 0
			local decalage = tickLot - ev.n
			if ev.s0 > 0 then
				table.insert(
					commun,
					{ op = "INVOQUE", id = ev.id, mobIndex = mobIndex, decalagePas = decalage, s = ev.s0 }
				)
			else
				table.insert(commun, {
					op = "SPAWN",
					id = ev.id,
					mobIndex = mobIndex,
					miniBoss = ev.genre == "miniBoss",
					decalagePas = decalage,
				})
			end
		elseif ev.type == "statut" then
			table.insert(commun, {
				op = "STATUT",
				statut = {
					id = ev.id,
					masque = MASQUES_STATUT[ev.nom] or 0,
					ralentiPct = ev.valeur * 100,
					dureeDixiemes = (ev.fin - ev.n) * c.dt * 10,
				},
			})
		elseif ev.type == "mort" then
			table.insert(commun, { op = "MORT", id = ev.id, cause = "kill" })
		elseif ev.type == "fuite" then
			c.vies = math.max(0, c.vies - ev.vies)
			table.insert(commun, { op = "MORT", id = ev.id, cause = "fuite" })
			table.insert(commun, { op = "VIES", vies = c.vies, perdues = ev.vies })
		elseif ev.type == "tour" then
			table.insert(commun, {
				op = "TOUR",
				tid = ev.tid,
				quoi = ev.quoi,
				joueur = if ev.quoi == "pose" then c.indexJoueurs[ev.joueur] or 0 else 0,
				iDeck = ev.iDeck,
				cx = ev.cx,
				cz = ev.cz,
				valeur = ev.valeur,
			})
		elseif ev.type == "capacite" then
			table.insert(commun, {
				op = "CAPACITE",
				capaciteIndex = c.indexCapacites[ev.capacite] or 0,
				sourceGenre = if c.capacitesBoss[ev.capacite] then "boss" else "tour",
				sourceId = ev.source or 0,
			})
		elseif ev.type == "unite" then
			table.insert(
				commun,
				{ op = "UNITE", id = ev.id, tid = ev.tid, quoi = ev.quoi, s = ev.s, ennemi = ev.ennemi }
			)
		elseif ev.type == "mecanique" then
			local zone = ev.zone
			table.insert(commun, {
				op = "MECANIQUE",
				quoi = ev.quoi,
				zoneIndex = if zone then c.indexZones[zone] or 0 else 0,
			})
		elseif ev.type == "refus" then
			local liste = prives[ev.joueur]
			if liste == nil then
				liste = {}
				prives[ev.joueur] = liste
			end
			table.insert(liste, { op = "REFUS", idRequete = ev.idRequete, raison = ev.raison })
		elseif ev.type == "tir" then
			if c.cibles[ev.tid] ~= ev.cible then
				c.cibles[ev.tid] = ev.cible
				table.insert(commun, { op = "CIBLE", tid = ev.tid, id = ev.cible })
			end
		elseif ev.type == "coup" then
			if c.coups[ev.id] == nil then
				c.coups[ev.id] = 0
				table.insert(c.coupsOrdre, ev.id)
			end
			c.coups[ev.id] += ev.degats
		end
	end
	return commun, prives
end

-- Vide l'agrégat de dégâts. Au-delà du plafond, les plus gros coups restent : les étiquettes vont d'abord à eux (CON-16).
local function prendreCoups(c: Contexte, coupsMax: number): { { id: number, degats: number } }
	local coups: { { id: number, degats: number } } = {}
	for _, id in c.coupsOrdre do
		table.insert(coups, { id = id, degats = c.coups[id] })
	end
	table.clear(c.coups)
	table.clear(c.coupsOrdre)
	if #coups > coupsMax then
		table.sort(coups, function(a, b)
			return a.degats > b.degats
		end)
		for i = #coups, coupsMax + 1, -1 do
			coups[i] = nil
		end
	end
	return coups
end

function Protocole.compteurs(etat: Etat, c: Contexte, coupsMax: number): Compteurs
	local cash: { number } = {}
	for _, joueur in etat.joueurs do
		table.insert(cash, joueur.cash)
	end
	local partPv, partBouclier = 0, 0
	for _, e in etat.ennemis do
		if e.genre == "boss" then
			partPv = math.round(Protocole.PART_MAX * e.pv / e.pvMax)
			partBouclier = math.round(Protocole.PART_MAX * e.bouclierPV / e.pvMax)
			break
		end
	end
	return {
		tick = etat.n,
		cash = cash,
		partPvBoss = partPv,
		partBouclierBoss = partBouclier,
		coups = prendreCoups(c, coupsMax),
	}
end

function Protocole.resync(etat: Etat): Resync
	local positions: { { id: number, s: number } } = {}
	for _, e in etat.ennemis do
		table.insert(positions, { id = e.id, s = e.s })
	end
	for _, u in etat.unites do
		table.insert(positions, { id = bit32.bor(u.id, Protocole.BIT_ALLIE), s = u.s })
	end
	return { tick = etat.n, positions = positions }
end

return Protocole
