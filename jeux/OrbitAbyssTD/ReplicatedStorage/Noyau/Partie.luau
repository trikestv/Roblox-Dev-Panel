--!strict
-- Partie : une partie à N joueurs, au pas fixe, dans l'ordre de ARCHITECTURE §4.3. L'hôte passe une Resolue et une graine,
-- puis appelle pas : ×2 et ×3 sont plus de pas, jamais des cooldowns divisés. pas ne lit ni le temps, ni la vitesse.
-- À venir : phases 4 auras, 7 périodes, 8 unités, 11 pièges, 12 tours et miVague (étapes 4 et 6a), paiements (étape 5).
local Ennemis = require("./Ennemis")
local Journal = require("./Journal")
local Mouvement = require("./Mouvement")
local Rng = require("./Rng")
local Types = require("./Types")
local Vagues = require("./Vagues")
type Etat = Types.Etat
type Intention = Types.Intention
type JoueurPartie = Types.JoueurPartie
type Refus = Types.Refus
type Resolue = Types.Resolue
type Resultat = Types.Resultat

-- Clé en string : le solveur par défaut élargit un singleton à sa vérification de nil.
local CAUSE_FUITE: { [string]: Types.CauseFin } = { normal = "vies", miniBoss = "miniBoss", boss = "boss" }

local Partie = {}

-- ── Joueurs ──────────────────────────────────────────────────────────────────────────────────────────

local function trouverJoueur(etat: Etat, id: number): JoueurPartie?
	for _, joueur in ipairs(etat.joueurs) do
		if joueur.id == id then
			return joueur
		end
	end
	return nil
end

local function passPresent(etat: Etat): boolean
	for _, joueur in ipairs(etat.joueurs) do
		if joueur.present and joueur.pass3 then
			return true
		end
	end
	return false
end

-- Plus petite demande des actifs ; une vitesse à pass exige le pass chez un présent (LAC-21, arbitrage 14).
local function recalculerVitesse(etat: Etat)
	local demande = math.huge
	for _, joueur in ipairs(etat.joueurs) do
		if joueur.actif and joueur.demandeVitesse < demande then
			demande = joueur.demandeVitesse
		end
	end
	if demande == math.huge then
		return
	end
	local pass = passPresent(etat)
	local retenue = 0
	for _, entree in ipairs(etat.cfg.regles.vitesses) do
		if entree.mult <= demande and entree.mult > retenue and (entree.pass == nil or pass) then
			retenue = entree.mult
		end
	end
	etat.vitesse = retenue
end

-- Actif : présent, et v ≤ 3 ou intention acceptée depuis moins de 3 vagues ; sans actif, tous les présents comptent (§4.9).
local function evaluerActifs(etat: Etat)
	local v, afk = etat.vague, etat.cfg.coop.afkVagues
	local actifs, presents = 0, 0
	for _, joueur in ipairs(etat.joueurs) do
		joueur.actif = joueur.present and (v <= afk or v - joueur.derniereVagueActive < afk)
		joueur.pret = false
		actifs += if joueur.actif then 1 else 0
		presents += if joueur.present then 1 else 0
	end
	if actifs == 0 then
		for _, joueur in ipairs(etat.joueurs) do
			joueur.actif = joueur.present
		end
		actifs = presents
	end
	local multPV = etat.cfg.coop.multPV
	etat.N = actifs
	etat.k = multPV[math.clamp(actifs, 1, #multPV)]
	recalculerVitesse(etat)
end

-- ── Automate de vague ────────────────────────────────────────────────────────────────────────────────

local function debutVague(etat: Etat)
	local cfg = etat.cfg
	local v = etat.vague + 1
	etat.vague = v
	evaluerActifs(etat)
	local apparitions, corps = Vagues.generer(cfg, etat.graine, v, etat.n)
	Vagues.fusionner(etat, apparitions)
	etat.restants[v] = #apparitions
	etat.effectifs[v] = #apparitions
	etat.tues[v] = 0
	etat.phase = "combat"
	-- finPhase vaut 0 en combat sans minuteur : la fin de vague seule fait avancer l'automate.
	local minuteur = cfg.temps.minuteurPas
	etat.finPhase = if minuteur > 0 and v < cfg.difficulte.vagues then etat.n + minuteur else 0
	Journal.emettre(etat, { type = "vagueDebut", n = etat.n, vague = v, corps = corps, k = etat.k })
	Journal.emettre(etat, { type = "phase", n = etat.n, phase = "combat", fin = etat.finPhase })
end

-- En coop, la vague part quand tous les actifs sont prêts : relu à chaque pas, un départ peut compléter le compte.
local function tousPrets(etat: Etat): boolean
	local actifs = 0
	for _, joueur in ipairs(etat.joueurs) do
		if joueur.actif then
			if not joueur.pret then
				return false
			end
			actifs += 1
		end
	end
	return actifs > 0
end

-- Phase 5. tenirPhase suspend préparation et pause (LAC-40). En combat, seul le minuteur peut lancer la vague suivante.
local function automate(etat: Etat)
	local echue = etat.finPhase > 0 and etat.n >= etat.finPhase
	if etat.phase == "combat" then
		if echue then
			debutVague(etat)
		end
	elseif not etat.phaseTenue and (echue or tousPrets(etat)) then
		debutVague(etat)
	end
end

-- Phase 6. Vrai si un boss vient d'entrer : le pas s'arrête là, gelé jusqu'à finGel (LAC-08, CON-18).
local function apparitions(etat: Etat): boolean
	local maxEnnemis = etat.cfg.regles.maxEnnemis
	while etat.iFile <= #etat.file and etat.file[etat.iFile].pas <= etat.n and #etat.ennemis < maxEnnemis do
		local a = etat.file[etat.iFile]
		etat.iFile += 1
		Ennemis.apparaitre(etat, a)
		if a.genre == "boss" then
			etat.gel = true
			Journal.emettre(etat, { type = "gel", n = etat.n, boss = etat.cfg.boss.id })
			return true
		end
	end
	return false
end

local function terminer(etat: Etat, victoire: boolean, cause: Types.CauseFin)
	local resultat: Resultat = { victoire = victoire, vague = etat.vague, vies = etat.vies, cause = cause }
	etat.resultat = resultat
	etat.phase = "finie"
	etat.finPhase = 0
	Journal.emettre(etat, { type = "phase", n = etat.n, phase = "finie", fin = 0 })
	Journal.emettre(etat, { type = "partieFin", n = etat.n, resultat = resultat })
end

-- Phase 14. Une vague finit quand tous ses ennemis, invoqués compris, sont morts ou sortis (LAC-19), et dans l'ordre.
local function finDeVague(etat: Etat)
	local cfg, n = etat.cfg, etat.n
	while etat.vaguesSoldees < etat.vague and etat.restants[etat.vaguesSoldees + 1] == 0 do
		local v = etat.vaguesSoldees + 1
		etat.vaguesSoldees = v
		local validee = etat.tues[v] >= cfg.recompenses.seuilKillsVague * etat.effectifs[v]
		Journal.emettre(etat, { type = "vagueFin", n = n, vague = v, validee = validee })
	end
	if etat.phase ~= "combat" or etat.vaguesSoldees < etat.vague then
		return
	end
	if etat.vague >= cfg.difficulte.vagues then
		-- Un boss qui fuit coûte 100 vies (Q7) : il ne reste vivant ici que si la config le permet, et il n'a pas été battu.
		terminer(etat, etat.bossTue, if etat.bossTue then "victoire" else "boss")
	else
		etat.phase = "pause"
		-- Au minuteur, l'échéance de la vague suivante est déjà posée.
		etat.finPhase = if cfg.temps.minuteurPas > 0 then etat.finPhase else n + cfg.temps.pausePas
		Journal.emettre(etat, { type = "phase", n = n, phase = "pause", fin = etat.finPhase })
	end
end

-- ── Commandes ────────────────────────────────────────────────────────────────────────────────────────

local function refuser(etat: Etat, joueur: number, idRequete: number, intention: string, raison: Refus)
	Journal.emettre(etat, {
		type = "refus",
		n = etat.n,
		joueur = joueur,
		idRequete = idRequete,
		intention = intention,
		raison = raison,
	})
end

-- « Prêt » : préparation et pause seulement, sans prime de rapidité.
local function pret(etat: Etat, joueur: JoueurPartie): Refus?
	if etat.phase ~= "preparation" and etat.phase ~= "pause" then
		return "phase"
	end
	joueur.pret = true
	return nil
end

local function vitesse(etat: Etat, joueur: JoueurPartie, mult: number): Refus?
	for _, entree in ipairs(etat.cfg.regles.vitesses) do
		if entree.mult == mult then
			if entree.pass ~= nil and not passPresent(etat) then
				return "passRequis"
			end
			joueur.demandeVitesse = mult
			recalculerVitesse(etat)
			return nil
		end
	end
	return "valeur"
end

-- Sans tour posée à l'étape 3 : ce qui vise une tour la trouve inconnue, et la pose reste fermée jusqu'à l'étape 4.
local function traiterIntention(etat: Etat, joueurId: number, idRequete: number, intention: Intention)
	if etat.phase == "finie" then
		refuser(etat, joueurId, idRequete, intention.type, "finie")
		return
	end
	local joueur = trouverJoueur(etat, joueurId)
	if joueur == nil or not joueur.present then
		refuser(etat, joueurId, idRequete, intention.type, "absent")
		return
	end
	local raison: Refus?
	if intention.type == "pret" then
		raison = pret(etat, joueur)
	elseif intention.type == "vitesse" then
		raison = vitesse(etat, joueur, intention.mult)
	elseif intention.type == "placer" then
		raison = "horsDeck"
	else
		raison = "tourInconnue"
	end
	if raison then
		refuser(etat, joueurId, idRequete, intention.type, raison)
	else
		joueur.derniereVagueActive = etat.vague
	end
end

local function traiterHote(etat: Etat, commande: Types.CommandeHote)
	if commande.type == "finGel" then
		etat.gel = false
	elseif commande.type == "tenirPhase" then
		etat.phaseTenue = commande.actif
	else
		local joueur = trouverJoueur(etat, commande.joueur)
		if joueur and commande.type == "joueurPart" then
			joueur.present = false
			joueur.actif = false
		elseif joueur then
			joueur.pass3 = true
		end
		recalculerVitesse(etat)
	end
end

-- ── Interface ────────────────────────────────────────────────────────────────────────────────────────

function Partie.creer(cfg: Resolue, graine: number, joueurs: { Types.JoueurDepart }): Etat
	local equilibrage = cfg.sousMap.equilibrage
	local cash = if equilibrage and equilibrage.cashDepart then equilibrage.cashDepart else cfg.economie.cashDepart
	local vitesseDepart = cfg.regles.vitesses[1].mult
	local liste: { JoueurPartie } = {}
	for _, j in ipairs(joueurs) do
		table.insert(liste, {
			id = j.id,
			present = true,
			actif = true,
			cash = cash,
			deck = j.deck,
			pret = false,
			demandeVitesse = vitesseDepart,
			pass3 = j.pass3,
			compte = { tours = 0, economies = 0, parGabarit = {} },
			capaciteFin = 0,
			cashRecu = 0,
			investiNet = 0,
			vaguesValidees = 0,
			derniereVagueActive = 0,
		})
	end
	local finPreparation = cfg.temps.preparationPas
	local etat: Etat = {
		cfg = cfg,
		graine = graine,
		n = 0,
		gel = false,
		phase = "preparation",
		finPhase = finPreparation,
		phaseTenue = false,
		vague = 0,
		vies = cfg.economie.viesDepart,
		vitesse = vitesseDepart,
		N = #liste,
		k = cfg.coop.multPV[math.clamp(#liste, 1, #cfg.coop.multPV)],
		file = {},
		iFile = 1,
		restants = {},
		effectifs = {},
		tues = {},
		vaguesSoldees = 0,
		bossTue = false,
		prochainEnnemi = 1,
		prochaineTour = 1,
		prochaineUnite = 1,
		ennemis = {},
		tours = {},
		unites = {},
		joueurs = liste,
		cellules = table.clone(cfg.cellules),
		masques = Mouvement.masquesVides(cfg.chemin),
		auraSale = false,
		commandes = {},
		journal = {},
		visuels = true,
		resultat = nil,
	}
	Journal.emettre(etat, { type = "phase", n = 0, phase = "preparation", fin = finPreparation })
	return etat
end

function Partie.pousser(etat: Etat, joueur: number, idRequete: number, intention: Intention)
	table.insert(etat.commandes, { de = "joueur", joueur = joueur, idRequete = idRequete, intention = intention })
end

function Partie.commander(etat: Etat, commande: Types.CommandeHote)
	table.insert(etat.commandes, { de = "hote", commande = commande })
end

function Partie.pas(etat: Etat)
	-- 1. Commandes, gel compris.
	local commandes = etat.commandes
	if #commandes > 0 then
		etat.commandes = {}
		for _, c in ipairs(commandes) do
			if c.de == "joueur" then
				traiterIntention(etat, c.joueur, c.idRequete, c.intention)
			else
				traiterHote(etat, c.commande)
			end
		end
	end

	-- 2. Gel ou partie finie : n n'avance pas.
	if etat.gel or etat.phase == "finie" then
		return
	end

	etat.n += 1 -- 3.
	automate(etat) -- 5.
	if apparitions(etat) then -- 6.
		return
	end

	-- 9. Ennemis ; vies à zéro : défaite immédiate.
	local fatal = Ennemis.deplacer(etat)
	if fatal then
		terminer(etat, false, CAUSE_FUITE[fatal])
		return
	end

	Ennemis.pvPassifs(etat) -- 10.
	Ennemis.resoudre(etat) -- 13.
	finDeVague(etat) -- 14.
end

function Partie.vider(etat: Etat): { Types.Evenement }
	return Journal.vider(etat)
end

-- Snapshot : tous les clients démarrent par lui, arrivants tardifs compris. Statuts d'ennemi à partir de l'étape 4.
function Partie.instantane(etat: Etat): Types.Instantane
	local joueurs: { { id: number, cash: number, deck: { Types.TourId } } } = {}
	for _, j in ipairs(etat.joueurs) do
		table.insert(joueurs, { id = j.id, cash = j.cash, deck = j.deck })
	end
	local ennemis: { { id: number, mobIndex: number, miniBoss: boolean, s: number, statut: Types.StatutReseau? } } = {}
	for _, e in ipairs(etat.ennemis) do
		local mobIndex = table.find(etat.cfg.indexMobs, e.mob) :: number
		table.insert(ennemis, { id = e.id, mobIndex = mobIndex, miniBoss = e.genre == "miniBoss", s = e.s })
	end
	local tours: { Types.TourReseau } = {}
	for _, t in ipairs(etat.tours) do
		local rang, iDeck = 0, 0
		for i, j in ipairs(etat.joueurs) do
			if j.id == t.joueur then
				rang, iDeck = i, table.find(j.deck, t.fiche.tour) or 0
			end
		end
		table.insert(tours, {
			id = t.id,
			joueur = rang,
			iDeck = iDeck,
			cx = t.cx,
			cz = t.cz,
			niveau = t.niveau,
			mode = t.mode,
			inactif = t.sousLave or t.finInactif > etat.n,
		})
	end
	local unites: { { id: number, tid: number, s: number } } = {}
	for _, u in ipairs(etat.unites) do
		table.insert(unites, { id = u.id, tid = u.tour, s = u.s })
	end
	return {
		tick = etat.n,
		graine = etat.graine,
		sousMap = etat.cfg.sousMap.id,
		phase = etat.phase,
		finPhase = etat.finPhase,
		vague = etat.vague,
		vies = etat.vies,
		vitesse = etat.vitesse,
		gel = etat.gel,
		joueurs = joueurs,
		tours = tours,
		ennemis = ennemis,
		unites = unites,
	}
end

-- Hachage de ce qui pèse sur la simulation, bit à bit. Hors vitesse et journal : une partie à ×3 vaut une partie à ×1.
-- Hors du pas : l'hôte l'appelle quand il veut comparer deux parties.
function Partie.empreinte(etat: Etat): number
	local h = 0
	local function nombre(x: number)
		h = Rng.melanger(h, x)
	end
	local function drapeau(b: boolean)
		nombre(if b then 1 else 0)
	end
	local function nom(texte: string?)
		nombre(if texte then Rng.hacher(texte) else 0)
	end
	local function liste(valeurs: { number })
		nombre(#valeurs)
		for _, valeur in ipairs(valeurs) do
			nombre(valeur)
		end
	end

	nom(etat.cfg.sousMap.id)
	nombre(etat.graine)
	nombre(etat.n)
	drapeau(etat.gel)
	nom(etat.phase)
	nombre(etat.finPhase)
	drapeau(etat.phaseTenue)
	nombre(etat.vague)
	nombre(etat.vies)
	nombre(etat.N)
	nombre(etat.k)
	nombre(etat.vaguesSoldees)
	drapeau(etat.bossTue)
	nombre(etat.prochainEnnemi)
	liste(etat.restants)
	liste(etat.effectifs)
	liste(etat.tues)
	for i = etat.iFile, #etat.file do
		local a = etat.file[i]
		nombre(a.pas)
		nom(a.mob)
		nom(a.genre)
		nombre(a.vague)
		nombre(a.s0 or -1)
	end
	for _, e in ipairs(etat.ennemis) do
		nombre(e.id)
		nom(e.mob)
		nombre(e.vague)
		nombre(e.s)
		nombre(e.sPrec)
		nombre(e.i)
		nombre(e.vBase)
		nombre(e.vMin)
		nombre(e.pv)
		nombre(e.pvMax)
		nombre(e.prime)
		nombre(e.viesFuite)
		nombre(e.armure)
		nombre(e.regen)
		nombre(e.multControle)
		drapeau(e.volant)
		drapeau(e.cache)
		drapeau(e.bouclier)
		nom(e.cycle)
		nom(e.genre)
		nombre(e.ralVal)
		nombre(e.ralFin)
		nombre(e.etFin)
		nombre(e.immFin)
		nombre(e.marVal)
		nombre(e.marFin)
		nombre(e.malus)
		nombre(e.malusFin)
		nombre(e.accVal)
		nombre(e.accFin)
		nombre(e.furtifFin)
		nombre(e.phaseFin)
		nombre(e.dephasage)
		nombre(e.bouclierPV)
		nombre(e.bloqueur or 0)
		nombre(#e.seuils)
		nombre(#e.dots)
		for _, dot in ipairs(e.dots) do
			nombre(dot.source)
			nombre(dot.taux)
			nombre(dot.fin)
		end
	end
	for _, j in ipairs(etat.joueurs) do
		nombre(j.id)
		drapeau(j.present)
		drapeau(j.actif)
		drapeau(j.pret)
		nombre(j.cash)
	end
	return h
end

return Partie
