--!strict
-- miroir : le client rejoue la partie du serveur (ARCHITECTURE §5). Vrai noyau, vraie Diffusion, vrais paquets, images à 60 Hz.
-- Écarts lus à chaque image contre l'état réel du serveur ; un pas de cet ennemi à cette vitesse sert d'unité.
local Horloge = require("@game/ReplicatedStorage/Client/Systeme/Horloge")
local Miroir = require("@game/ReplicatedStorage/Client/Systeme/Miroir")
local Protocole = require("@game/ReplicatedStorage/Protocole")
local Types = require("@game/ReplicatedStorage/Noyau/Types")

local Aide = require("../Aide")
local BancReseau = require("./BancReseau")
local Outils = require("../noyau/Outils")
local creerMonde = require("../serveur/FauxMonde")

local t = Aide.test("miroir")

local PARTIE = "@game/ServerScriptService/Systemes/Partie"
local IMAGE = BancReseau.IMAGE
local ECART_MAX_PAS = 1.25 -- le serveur saute de pas en pas, le client glisse entre deux : 1 pas d'écart, plus le lissage

local function configPartie(modifier: ((any) -> ())?): any
	return Outils.config(function(c)
		c.Debug.mode = "partie"
		if modifier then
			modifier(c)
		end
	end)
end

type Partie = { m: any, a: any, etat: Types.Etat, c: BancReseau.ClientBanc }

local function lancer(config: any?, options: BancReseau.Options?): Partie
	local m = creerMonde({ config = config or configPartie() })
	local a = m.joueur(1)
	table.insert(m.liste, a)
	m.demarrer()
	local c = BancReseau.client(m, a, options)
	m.intention(a, "Arrivee", 1)
	return { m = m, a = a, etat = m.module(PARTIE).Etat(), c = c }
end

local function demanderVitesse(p: Partie, vitesse: number)
	if vitesse == 3 then
		p.etat.joueurs[1].pass3 = true
	end
	p.m.intention(p.a, "DemanderVitesse", 2, vitesse)
end

-- Plus grand écart de ce client à cet instant, en pas de chaque ennemi. Tout ennemi du client doit être cohérent avec sa fiche.
local function ecartPas(p: Partie, c: BancReseau.ClientBanc): number
	local miroir = c.miroir :: Miroir.Miroir
	local etat = p.etat
	local pire = 0
	for _, e in etat.ennemis do
		local v = miroir.ennemis[e.id]
		if v then
			local acceleration = if e.accFin > etat.n then 1 + e.accVal else 1
			local parPas = e.vBase * etat.cfg.temps.dt * math.max(etat.vitesse, 1) * acceleration
			pire = math.max(pire, math.abs(v.s - e.s) / parPas)
			if v.vBase ~= e.vBase or v.vMin ~= e.vMin or v.multControle ~= e.multControle then
				t.verifier(false, `ennemi {e.id} : vitesses de base différentes du serveur`)
			end
			if v.mob ~= e.mob or v.genre ~= e.genre then
				t.verifier(false, `ennemi {e.id} : {v.mob} {v.genre}, {e.mob} {e.genre} au serveur`)
			end
		end
	end
	local longueur = etat.cfg.chemin.longueur
	for id, v in miroir.ennemis do
		if not (v.s >= 0 and v.s <= longueur and v.i >= 1 and v.i <= #etat.cfg.chemin.px) then
			t.verifier(false, `ennemi {id} hors du chemin : s = {v.s}, i = {v.i}`)
		end
	end
	return pire
end

local function image(p: Partie, nombre: number?)
	for _ = 1, nombre or 1 do
		p.m.images(1)
		p.c.image(IMAGE)
	end
end

-- Après la fin, les paquets encore en route arrivent : le client doit finir exactement où le serveur a fini.
local function comparerFin(p: Partie, nom: string)
	image(p, 60)
	local miroir = p.c.miroir :: Miroir.Miroir
	local etat = p.etat
	local attendu = etat.resultat :: Types.Resultat
	local recu = miroir.resultat
	t.verifier(recu ~= nil and recu.victoire == attendu.victoire and recu.cause == attendu.cause, `{nom} : résultat`)
	t.verifier(recu ~= nil and recu.vague == attendu.vague, `{nom} : vague du résultat`)
	t.verifier(recu ~= nil and recu.vies == math.min(attendu.vies, 255), `{nom} : vies du résultat, un u8 de FIN`)
	t.verifier(miroir.phase == "finie" and miroir.finPhase == 0, `{nom} : phase`)
	t.verifier(miroir.vies == etat.vies and miroir.vague == etat.vague, `{nom} : vies, vague`)
	t.verifier(miroir.horloge.gel and miroir.horloge.ancreTick == etat.n, `{nom} : horloge non arrêtée à la fin`)
	local vivants = 0
	for id in miroir.ennemis do
		vivants += 1
		t.verifier(Outils.ennemi(etat, id) ~= nil, `{nom} : ennemi {id} encore vivant au client`)
	end
	t.verifier(vivants == #etat.ennemis, `{nom} : {vivants} vivants, {#etat.ennemis} au serveur`)
	t.verifier(p.c.entrees == etat.prochainEnnemi - 1, `{nom} : {p.c.entrees} entrées sur {etat.prochainEnnemi - 1}`)
	t.verifier(p.c.sorties == p.c.entrees - vivants, `{nom} : {p.c.sorties} sorties sur {p.c.entrees - vivants}`)
end

-- ── Une partie sans tour, de bout en bout : la formule du serveur suffit, à toute vitesse, à toute latence courante ──────────

local CAS: { { vitesse: number, latence: number, decalage: number? } } = {
	{ vitesse = 1, latence = 0 },
	{ vitesse = 1, latence = 0.05 },
	{ vitesse = 1, latence = 0.15 },
	{ vitesse = 2, latence = 0.05 },
	{ vitesse = 2, latence = 0.15 },
	{ vitesse = 3, latence = 0.05 },
	{ vitesse = 3, latence = 0.15 },
}

for _, cas in CAS do
	local nom = `×{cas.vitesse}, {cas.latence * 1000} ms`
	local p = lancer(nil, { latence = cas.latence })
	demanderVitesse(p, cas.vitesse)
	p.m.intention(p.a, "Pret", 3)
	local pire, images = 0, 0
	while p.etat.phase ~= "finie" do
		image(p)
		images += 1
		if p.c.miroir then
			pire = math.max(pire, ecartPas(p, p.c))
		end
	end
	t.verifier(pire <= ECART_MAX_PAS, `{nom} : {pire} pas d'écart au serveur`)
	t.verifier(p.etat.vitesse == cas.vitesse, `{nom} : vitesse non appliquée`)
	t.verifier(p.etat.resultat ~= nil and p.etat.resultat.cause == "vies", `{nom} : défaite attendue`)
	t.verifier(images > 2000, `{nom} : {images} images`)
	comparerFin(p, nom)
end

-- Heure serveur du client décalée : un écart constant, le temps du décalage, sans dérive.
for _, decalage in { 0.03, -0.03 } do
	local p = lancer(nil, { latence = 0.05, decalage = decalage })
	p.m.intention(p.a, "Pret", 3)
	local pire = 0
	while p.etat.phase ~= "finie" do
		image(p)
		if p.c.miroir then
			pire = math.max(pire, ecartPas(p, p.c))
		end
	end
	local attendu = ECART_MAX_PAS + math.abs(decalage) / p.etat.cfg.temps.dt
	t.verifier(pire <= attendu, `décalage {decalage} : {pire} pas, {attendu} permis`)
end

-- Latence au-delà de la bande de l'horloge : le client montre la partie avec ce retard, sans osciller ni dériver.
do
	local latence = 0.4
	local p = lancer(nil, { latence = latence })
	p.m.intention(p.a, "Pret", 3)
	local pire = 0
	local recalages = 0
	local ancre = 0
	while p.etat.phase ~= "finie" do
		image(p)
		local miroir = p.c.miroir
		if miroir then
			pire = math.max(pire, ecartPas(p, p.c))
			if miroir.horloge.ancreTick < ancre then
				recalages += 1 -- en arrière : ce serait une oscillation
			end
			ancre = miroir.horloge.ancreTick
		end
	end
	local attendu = ECART_MAX_PAS + latence / p.etat.cfg.temps.dt
	t.verifier(pire <= attendu, `latence {latence} s : {pire} pas, {attendu} permis`)
	t.verifier(recalages <= 1, `latence {latence} s : {recalages} recalages en arrière`)
	comparerFin(p, "grande latence")
end

-- ── Vitesse changée en pleine vague : HORLOGE suit, le client rattrape en moins d'une seconde ────────────────────────────────

do
	local p = lancer(nil, { latence = 0.05 })
	p.m.intention(p.a, "Pret", 3)
	image(p, 300)
	t.verifier(#p.etat.ennemis > 0, "vitesse : aucun ennemi")
	for _, vitesse in { 2, 3, 1 } do
		demanderVitesse(p, vitesse)
		-- Le temps qu'HORLOGE arrive, puis que RESYNC recale ce qui reste.
		image(p, 90)
		t.verifier(p.etat.vitesse == vitesse, `vitesse {vitesse} non appliquée`)
		local miroir = p.c.miroir :: Miroir.Miroir
		t.verifier(miroir.horloge.vitesse == vitesse, `vitesse {vitesse} : HORLOGE non reçue`)
		local pire = 0
		for _ = 1, 60 do
			image(p)
			pire = math.max(pire, ecartPas(p, p.c))
		end
		t.verifier(pire <= ECART_MAX_PAS, `vitesse {vitesse} : {pire} pas d'écart après le changement`)
	end
end

-- ── Paquets non fiables perdus ou doublés : rien ne dérive, seuls les recalages manquent ─────────────────────────────────────

do
	local nom = "moitié des paquets perdue"
	local p = lancer(nil, {
		latence = 0.05,
		perdre = function(i: number): boolean
			return i % 2 == 0
		end,
	})
	p.m.intention(p.a, "Pret", 3)
	local pire = 0
	while p.etat.phase ~= "finie" do
		image(p)
		if p.c.miroir then
			pire = math.max(pire, ecartPas(p, p.c))
		end
	end
	t.verifier(pire <= ECART_MAX_PAS, `{nom} : {pire} pas`)
	comparerFin(p, nom)
end

do
	local nom = "aucun paquet non fiable"
	local p = lancer(nil, {
		latence = 0.05,
		perdre = function(): boolean
			return true
		end,
	})
	p.m.intention(p.a, "Pret", 3)
	local pire = 0
	while p.etat.phase ~= "finie" do
		image(p)
		if p.c.miroir then
			pire = math.max(pire, ecartPas(p, p.c))
		end
	end
	t.verifier(pire <= ECART_MAX_PAS, `{nom} : {pire} pas`)
	comparerFin(p, nom)
end

do
	-- Un paquet sur quatre arrive 0,4 s plus tard, donc derrière les suivants : il ne doit rien défaire.
	local nom = "paquets doublés"
	local p = lancer(nil, {
		latence = 0.05,
		gigue = function(i: number): number
			return if i % 4 == 0 then 0.4 else 0
		end,
	})
	p.m.intention(p.a, "Pret", 3)
	local pire = 0
	while p.etat.phase ~= "finie" do
		image(p)
		if p.c.miroir then
			pire = math.max(pire, ecartPas(p, p.c))
		end
	end
	t.verifier(pire <= ECART_MAX_PAS, `{nom} : {pire} pas`)
	comparerFin(p, nom)
end

-- ── Partie complète : mini-boss, boss, gel, invocations, accélération, victoire ──────────────────────────────────────────────

do
	local function config()
		return configPartie(function(c)
			c.Economie.viesDepart = 60000
		end)
	end
	local p = lancer(config(), { latence = 0.05 })
	local etat = p.etat
	p.m.intention(p.a, "Pret", 3)

	local tardif: BancReseau.ClientBanc? = nil
	local b = p.m.joueur(2)
	local tickGel = 0
	local gelVu, bossVu, accelereVu, miniVu, invoques = false, false, false, false, 0
	local pire, pireTardif = 0, 0
	local arreteAuGel = true
	-- Images avant de compter à nouveau : le client apprend gel et dégel un lot plus tard, RESYNC rattrape ensuite.
	local RATTRAPAGE = 90
	local apresTransitoire = 0
	local gelAvant = false
	while etat.phase ~= "finie" do
		image(p)
		if tardif then
			tardif.image(IMAGE)
		end
		if gelAvant and not etat.gel then
			apresTransitoire = RATTRAPAGE
		end
		gelAvant = etat.gel
		for _, e in etat.ennemis do
			if e.genre == "boss" then
				bossVu = true
				e.pv -= e.pvMax * 0.002
			elseif e.genre == "miniBoss" then
				miniVu = true
			elseif e.prime == 0 then
				invoques = math.max(invoques, e.id)
			end
		end

		local miroir = p.c.miroir
		if miroir then
			if etat.gel then
				if not gelVu then
					gelVu = true
					tickGel = etat.n
					apresTransitoire = RATTRAPAGE
					-- Un client qui arrive pendant le gel démarre gelé.
					p.m.entrer(b)
					p.m.intention(b, "Arrivee", 1)
					tardif = BancReseau.client(p.m, b, { latence = 0.05 })
				end
			end
			if apresTransitoire > 0 then
				apresTransitoire -= 1
			else
				pire = math.max(pire, ecartPas(p, p.c))
				if tardif and tardif.miroir then
					pireTardif = math.max(pireTardif, ecartPas(p, tardif))
				end
			end
			if etat.gel and apresTransitoire == 1 then
				t.verifier(miroir.horloge.gel, "gel : HORLOGE non reçue")
				t.verifier(Horloge.lire(miroir.horloge, p.c.maintenant()) == tickGel, "gel : le tick du client court")
				arreteAuGel = arreteAuGel and Horloge.simule(miroir.horloge, 1) == 0
				local vt = tardif
				if vt and vt.miroir then
					t.verifier((vt.miroir :: Miroir.Miroir).horloge.gel, "gel : arrivant tardif non gelé")
				end
			end
			for _, e in etat.ennemis do
				if e.genre == "boss" and e.accFin > etat.n then
					local v = miroir.ennemis[e.id]
					if v and v.accFin > etat.n then
						accelereVu = true
						t.verifier(v.accVal == e.accVal, "accélération du boss")
						t.verifier(math.abs(v.accFin - e.accFin) <= 4, `fin d'accélération : {v.accFin}, {e.accFin}`)
					end
				end
			end
		end
	end
	t.verifier(pire <= ECART_MAX_PAS, `partie complète : {pire} pas d'écart hors gel`)
	t.verifier(pireTardif <= ECART_MAX_PAS, `partie complète, arrivant tardif : {pireTardif} pas d'écart`)
	t.verifier(gelVu and bossVu and arreteAuGel, "partie complète : gel du boss")
	t.verifier(miniVu, "partie complète : pas de mini-boss")
	t.verifier(invoques > 0, "partie complète : pas d'invoqué")
	t.verifier(accelereVu, "partie complète : accélération jamais vue du client")
	t.verifier(etat.resultat ~= nil and etat.resultat.victoire, "partie complète : victoire attendue")
	comparerFin(p, "partie complète")
end

-- ── Pannes : le serveur perd des pas, le client gèle ─────────────────────────────────────────────────────────────────────────

do
	local p = lancer(nil, { latence = 0.05 })
	p.m.intention(p.a, "Pret", 3)
	image(p, 360)
	local miroir = p.c.miroir :: Miroir.Miroir

	-- Serveur figé 1 s : l'accumulateur plafonné jette 0,75 s de pas, le client a continué à glisser.
	for _ = 1, 60 do
		p.m.temps += IMAGE
		p.c.image(IMAGE)
	end
	t.verifier(ecartPas(p, p.c) > 15, "le serveur figé doit laisser le client en avance")
	p.m.services.RunService.Heartbeat.feu(1)
	image(p, 45) -- RESYNC part au réveil : latence, puis 0,25 s de lissage
	local pire = 0
	for _ = 1, 60 do
		image(p)
		pire = math.max(pire, ecartPas(p, p.c))
	end
	t.verifier(pire <= ECART_MAX_PAS, `serveur figé : {pire} pas d'écart après le recalage`)
	local tickClient = Horloge.lire(miroir.horloge, p.c.maintenant())
	t.verifier(math.abs(tickClient - p.etat.n) <= 7, `serveur figé : tick {tickClient}, {p.etat.n} au serveur`)

	-- Client figé 1 s : une seule image, longue, et tout le monde est à sa place.
	p.m.images(60)
	p.c.image(1)
	image(p, 2)
	t.verifier(ecartPas(p, p.c) <= ECART_MAX_PAS, "client figé : écart après la longue image")
end

-- ── Messages fabriqués : ce qu'une partie sans tour ne provoque pas ──────────────────────────────────────────────────────────

do
	local resolue = Outils.resolue()
	local reseau = Outils.config().Reseau
	local mob = table.find(resolue.indexMobs, "mob_space_meteorite") :: number
	local instantane: Types.Instantane = {
		tick = 100,
		graine = 7,
		sousMap = Outils.STATION,
		phase = "combat",
		finPhase = 0,
		vague = 2,
		vies = 90,
		vitesse = 1,
		gel = false,
		joueurs = { { id = 1, cash = 700, deck = {} } },
		tours = {},
		ennemis = {
			{ id = 5, mobIndex = mob, miniBoss = false, s = 40 },
			{ id = 6, mobIndex = 0, miniBoss = false, s = 41 }, -- index inconnu du serveur : écrit 0, jamais d'erreur
			{ id = 7, mobIndex = mob, miniBoss = true, s = 42 },
		},
		unites = {},
	}
	local m = Miroir.creer(resolue, reseau, instantane, 1000)
	t.verifier(m.graine == 7 and m.tick == 100 and m.vies == 90 and m.vague == 2, "état du snapshot")
	t.verifier(Aide.egaux(m.cash, { 700 }), "cash du snapshot")
	t.verifier(m.ennemis[5] ~= nil and m.ennemis[6] == nil and #m.entrees == 2, "ennemis du snapshot")
	t.verifier(m.ennemis[7].genre == "miniBoss" and m.ennemis[5].genre == "normal", "genre du snapshot")
	t.verifier(m.ennemis[5].s == 40 and m.ennemis[5].i == 41, "abscisse du snapshot")

	local function lot(tickLot: number, messages: { Types.MessageFiable }): Protocole.Lot
		return { tick = tickLot, messages = messages, instantane = nil }
	end

	-- Lot de tick antérieur : ignoré.
	Miroir.appliquerLot(m, lot(99, { { op = "VIES", vies = 1, perdues = 1 } }), 1000)
	t.verifier(m.vies == 90 and m.tick == 100, "lot de tick antérieur appliqué")

	-- MORT inconnue, SPAWN à index inconnu, TOUR de l'étape 4 : sans effet ni erreur.
	Miroir.appliquerLot(
		m,
		lot(101, {
			{ op = "MORT", id = 999, cause = "kill" },
			{ op = "SPAWN", id = 8, mobIndex = 0, miniBoss = false, decalagePas = 0 },
			{ op = "TOUR", tid = 1, quoi = "pose", joueur = 1, iDeck = 1, cx = 1, cz = 1 },
			{ op = "CAPACITE", capaciteIndex = 999, sourceGenre = "boss", sourceId = 5 },
			{ op = "CAPACITE", capaciteIndex = 1, sourceGenre = "boss", sourceId = 999 },
			{ op = "CAPACITE", capaciteIndex = 1, sourceGenre = "tour", sourceId = 5 },
		}),
		1000.05
	)
	t.verifier(m.ennemis[8] == nil and #m.sorties == 0, "message sans effet attendu")
	t.verifier(m.ennemis[5].accFin == 0, "une capacité sans effet de mouvement n'accélère pas")

	-- Un invoqué né près de la sortie et reçu en retard n'est jamais placé au-delà.
	Miroir.appliquerLot(m, lot(101, { { op = "INVOQUE", id = 9, mobIndex = mob, decalagePas = 255, s = 310 } }), 1000.1)
	local tard = m.ennemis[9]
	t.verifier(tard ~= nil and tard.s == resolue.chemin.longueur, "INVOQUE très en retard hors du chemin")
	t.verifier(tard.i == math.floor(resolue.chemin.longueur) + 1, "échantillon d'un INVOQUE très en retard")
	Miroir.appliquerLot(m, lot(102, { { op = "MORT", id = 9, cause = "fuite" } }), 5000)
	t.verifier(m.ennemis[9] == nil and #m.sorties == 1 and m.sorties[1].id == 9, "MORT retire et signale")

	-- RESYNC : une unité alliée (bit 15), un ennemi inconnu, ignorés ; un paquet plus vieux, ignoré.
	local m2 = Miroir.creer(resolue, reseau, instantane, 1000)
	local e = m2.ennemis[5]
	local rapide: Protocole.Rapide = {
		genre = "resync",
		resync = {
			tick = 100,
			positions = {
				{ id = 5, s = 50 },
				{ id = 5 + Protocole.BIT_ALLIE, s = 3 },
				{ id = 77, s = 3 },
			},
		},
	}
	Miroir.appliquerRapide(m2, rapide, 1000)
	t.verifier(e.ecart == 10 and math.abs(e.ecartV - 40) < 1e-9, "RESYNC : 10 studs à rattraper en 0,25 s")
	Miroir.appliquerRapide(m2, { genre = "resync", resync = { tick = 99, positions = { { id = 5, s = 1 } } } }, 1000)
	t.verifier(e.ecart == 10, "RESYNC plus vieux appliqué")

	-- Lissage : 0,25 s pile, jamais au-delà de la cible.
	local gel: Types.MessageFiable = { op = "HORLOGE", tick = 100, tempsServeur = 1000, vitesse = 1, gel = true }
	Miroir.appliquerLot(m2, lot(100, { gel }), 1000)
	Miroir.avancer(m2, 0.1, 1000.1)
	t.verifier(math.abs(e.s - 44) < 1e-9, `lissage à 0,1 s : {e.s}`)
	Miroir.avancer(m2, 0.1, 1000.2)
	t.verifier(math.abs(e.s - 48) < 1e-9, `lissage à 0,2 s : {e.s}`)
	Miroir.avancer(m2, 0.1, 1000.3)
	t.verifier(math.abs(e.s - 50) < 1e-9 and e.ecart == 0, `lissage terminé : {e.s}, reste {e.ecart}`)
	t.verifier(e.i == 51, "échantillon suivi pendant le lissage")

	-- COMPTEURS : appliqués, et un paquet plus vieux ignoré.
	local compteurs: Types.Compteurs =
		{ tick = 101, cash = { 800 }, partPvBoss = 30000, partBouclierBoss = 5, coups = {} }
	Miroir.appliquerRapide(m2, { genre = "compteurs", compteurs = compteurs }, 1000.3)
	t.verifier(Aide.egaux(m2.cash, { 800 }) and m2.partPvBoss == 30000 and m2.partBouclierBoss == 5, "COMPTEURS")
	local vieux: Types.Compteurs = { tick = 100, cash = { 1 }, partPvBoss = 0, partBouclierBoss = 0, coups = {} }
	Miroir.appliquerRapide(m2, { genre = "compteurs", compteurs = vieux }, 1000.3)
	t.verifier(Aide.egaux(m2.cash, { 800 }), "COMPTEURS plus vieux appliqués")

	-- Tranches d'un même RESYNC : même tick, toutes appliquées.
	local m3 = Miroir.creer(resolue, reseau, instantane, 1000)
	Miroir.appliquerRapide(m3, { genre = "resync", resync = { tick = 100, positions = { { id = 5, s = 41 } } } }, 1000)
	Miroir.appliquerRapide(m3, { genre = "resync", resync = { tick = 100, positions = { { id = 7, s = 43 } } } }, 1000)
	t.verifier(m3.ennemis[5].ecart == 1 and m3.ennemis[7].ecart == 1, "tranches d'un même RESYNC")

	-- FIN : plus rien ne bouge, même si le temps court.
	Miroir.appliquerLot(
		m3,
		lot(110, { { op = "FIN", resultat = { victoire = false, vague = 2, vies = 0, cause = "vies" } } }),
		1000.5
	)
	local avant = m3.ennemis[5].s
	Miroir.avancer(m3, 0.5, 1001)
	t.verifier(m3.resultat ~= nil and m3.horloge.gel and m3.horloge.ancreTick == 110, "FIN arrête l'horloge")
	t.verifier(m3.ennemis[5].s == avant + 1, "FIN : seul le lissage en cours se termine")

	-- Un ennemi rendu à la sortie y attend sa MORT, sans dépasser le chemin ni l'échantillon.
	local m4 = Miroir.creer(resolue, reseau, instantane, 1000)
	local bout = m4.ennemis[5]
	bout.s, bout.i = resolue.chemin.longueur - 0.1, math.floor(resolue.chemin.longueur - 0.1) + 1
	Miroir.avancer(m4, 1, 1001)
	t.verifier(bout.s == resolue.chemin.longueur, "sortie : s borné")
	t.verifier(
		bout.i >= 1 and bout.i <= #resolue.chemin.px and m4.ennemis[5] == bout,
		"sortie : pas de fuite décidée ici"
	)

	-- Un lot en avance sur l'horloge du client : le tick la recale avant toute naissance, sinon l'abscisse serait négative.
	local m6 = Miroir.creer(resolue, reseau, instantane, 1000)
	Miroir.appliquerLot(
		m6,
		lot(130, { { op = "SPAWN", id = 9, mobIndex = mob, miniBoss = false, decalagePas = 0 } }),
		1000
	)
	local ne = m6.ennemis[9]
	t.verifier(ne.s > 0 and ne.s < 1 and ne.i == 1, `naissance en avance sur l'horloge : s = {ne.s}`)
	t.verifier(Horloge.lire(m6.horloge, 1000) == 130, "lot en avance : horloge recalée")

	-- Chaque paquet recale aussi : une tranche vide de RESYNC comme COMPTEURS.
	local m7 = Miroir.creer(resolue, reseau, instantane, 1000)
	Miroir.appliquerRapide(m7, { genre = "resync", resync = { tick = 130, positions = {} } }, 1000)
	t.verifier(Horloge.lire(m7.horloge, 1000) == 130, "une tranche vide de RESYNC recale l'horloge")
	local m8 = Miroir.creer(resolue, reseau, instantane, 1000)
	local enAvance: Types.Compteurs = { tick = 130, cash = { 1 }, partPvBoss = 0, partBouclierBoss = 0, coups = {} }
	Miroir.appliquerRapide(m8, { genre = "compteurs", compteurs = enAvance }, 1000)
	t.verifier(Horloge.lire(m8.horloge, 1000) == 130, "COMPTEURS recale l'horloge")

	-- Tout reste sur le chemin si RESYNC vise au-delà des bornes.
	local m5 = Miroir.creer(resolue, reseau, instantane, 1000)
	local borne = m5.ennemis[5]
	borne.ecart, borne.ecartV = -500, -5000
	Miroir.avancer(m5, 0.2, 1000.2)
	t.verifier(borne.s == 0 and borne.i == 1, "correction bornée à l'entrée")
	borne.ecart, borne.ecartV = 5000, 50000
	Miroir.avancer(m5, 0.2, 1000.4)
	t.verifier(borne.s == resolue.chemin.longueur, "correction bornée à la sortie")
	t.verifier(borne.i == math.floor(resolue.chemin.longueur) + 1, "échantillon borné à la sortie")
end

t.fin()
