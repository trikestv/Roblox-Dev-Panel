--!strict
-- coquille : Main et les systèmes serveur exécutés sous Lune, sur de faux services (ARCHITECTURE §8.1). Studio reste seul juge
-- des API Roblox ; ce test joue l'ordre de démarrage et tout le chemin : remote, seaux, noyau, journal, Protocole, remote.
local Config = require("@game/ReplicatedStorage/Config")
local Protocole = require("@game/ReplicatedStorage/Protocole")

local Aide = require("../Aide")
local Outils = require("../noyau/Outils")
local creerMonde = require("./FauxMonde")

local t = Aide.test("coquille serveur")

local function configPartie(modifier: ((any) -> ())?): any
	return Outils.config(function(c)
		c.Debug.mode = "partie"
		if modifier then
			modifier(c)
		end
	end)
end

local function chercher(lots: { Protocole.Lot }, op: string): { any }
	local liste: { any } = {}
	for _, lot in lots do
		for _, message in lot.messages do
			if message.op == op then
				table.insert(liste, message)
			end
		end
	end
	return liste
end

-- ── Démarrage en partie, Studio ──────────────────────────────────────────────────────────────────────

do
	local m = creerMonde({ config = configPartie() })
	local a = m.joueur(1) -- déjà là quand Main démarre, comme en Play Solo
	table.insert(m.liste, a)
	m.demarrer()

	t.verifier(#m.alertes == 0, `démarrage : {m.alertes[1]}`)
	t.verifier(m.Players.CharacterAutoLoads == false, "CharacterAutoLoads resté actif")
	t.verifier(m.espace.attributs.Mode == "partie", "attribut Mode absent")
	local remotes = m.instance("Remotes")
	t.verifier(remotes ~= nil and remotes.Parent == m.services.ReplicatedStorage, "dossier Remotes mal placé")
	for _, nom in { "Partie", "PartieRapide", "Meta", "Intention" } do
		local remote = m.instance(nom)
		t.verifier(remote ~= nil and remote.Parent == remotes, `remote {nom} absent de Remotes`)
	end
	t.verifier(m.instance("PartieRapide").ClassName == "UnreliableRemoteEvent", "PartieRapide doit être non fiable")
	local assets = m.instance("AssetsPartie")
	t.verifier(assets ~= nil and assets.attributs.Pret == 0, "AssetsPartie sans Pret")
	t.verifier(m.instance("DebugPartie").Parent == m.services.ServerStorage, "DebugPartie mal placé")

	-- Le personnage est chargé à departJoueurs, et sur la sous-map de Debug.
	local depart = Config.SousMaps[Config.Debug.sousMap].departJoueurs
	t.verifier(a.chargements == 1, `{a.chargements} chargements de personnage`)
	local pivot = a.Character.pivot
	t.verifier(pivot ~= nil and pivot.x == depart.x and pivot.z == depart.z, "personnage hors de departJoueurs")

	-- Avant l'arrivée : rien ne tourne, rien ne part.
	m.images(120)
	t.verifier(#m.instance("Partie").envois == 0, "lot envoyé avant Arrivee")
	t.verifier(#m.instance("PartieRapide").envois == 0, "paquet rapide envoyé avant Arrivee")

	-- Arrivee : snapshot, puis HORLOGE pour ancrer le tick estimé.
	m.intention(a, "Arrivee", 1)
	local lots = m.lots(a)
	t.verifier(#lots == 2, `{#lots} envois après Arrivee`)
	local instantane = lots[1].instantane
	t.verifier(instantane ~= nil, "pas de snapshot après Arrivee")
	if instantane then
		t.verifier(instantane.tick == 0 and instantane.graine == 1234 and instantane.vies == 100, "snapshot de départ")
		t.verifier(instantane.sousMap == Config.Debug.sousMap and instantane.phase == "preparation", "snapshot")
		t.verifier(#instantane.joueurs == 1 and instantane.joueurs[1].id == 1, "roster du snapshot")
		t.verifier(Aide.egaux(instantane.joueurs[1].deck, Config.Debug.deck), "deck du snapshot")
	end
	t.verifier(lots[2].messages[1].op == "HORLOGE", "HORLOGE absente après le snapshot")

	-- Une seconde demande ne relance rien.
	m.intention(a, "Arrivee", 2)
	t.verifier(#m.lots(a) == 0, "Arrivee répétée : second snapshot")

	-- 1 s réelle : 20 pas, 4 COMPTEURS, 1 RESYNC.
	m.images(60)
	local etat = m.debug("etat")
	t.verifier(etat.n >= 19 and etat.n <= 20, `{etat.n} pas en 1 s à ×1`)
	local rapides = m.rapides(a)
	local compteurs, resync = 0, 0
	for _, paquet in rapides do
		if paquet.genre == "compteurs" then
			compteurs += 1
			t.verifier(Aide.egaux(paquet.compteurs.cash, { 600 }), "cash des COMPTEURS")
		else
			resync += 1
		end
	end
	t.verifier(compteurs >= 3 and compteurs <= 4, `{compteurs} COMPTEURS en 1 s`)
	t.verifier(resync >= 0 and resync <= 1, `{resync} RESYNC en 1 s`)

	-- Intention refusée par le noyau : au joueur, avec sa requête.
	m.intention(a, "Placer", 321, 1, 3, 4)
	m.images(12)
	local refus = chercher(m.lots(a), "REFUS")
	t.verifier(#refus == 1 and refus[1].idRequete == 321 and refus[1].raison == "horsDeck", "REFUS de Placer")

	-- Messages hostiles : ignorés, comptés, sans REFUS, sans erreur. Les seaux restent ceux de la config.
	m.images(180)
	local ignoresAvant = m.debug("etat").bilans.ignores
	m.intention(a, "Placer", 0 / 0, 1, 1, 1)
	m.intention(a, "Placer", 70000, 1, 1, 1)
	m.intention(a, 5, 1)
	m.intention(a, nil, nil)
	m.intention(a, "Inconnu", 1)
	m.intention(a, "\xFF", 1)
	m.intention(a, "Placer", 1, 0 / 0, 0, 0)
	m.intention(a, "Placer", 1, 1, 0, 0, 9)
	m.intention(a, "JouerSolo", 1, "map_space_station")
	m.intention(a, "RetourHub", 1)
	m.images(12)
	t.verifier(#chercher(m.lots(a), "REFUS") == 0, "un message hostile atteint le noyau")
	local ignores = m.debug("etat").bilans.ignores
	local function hausse(raison: string): number
		return (ignores[raison] or 0) - (ignoresAvant[raison] or 0)
	end
	t.verifier(hausse("idRequete") == 3, `{hausse("idRequete")} idRequete ignorés`) -- nil compris
	t.verifier(hausse("nom") == 2 + 1, `{hausse("nom")} noms ignorés`) -- 5, "Inconnu", "\xFF"
	t.verifier(hausse("argument") == 1 and hausse("arite") == 1, "arguments, arité")
	t.verifier(hausse("mode") == 1 and hausse("sansTraitant") == 1, "mode, sans traitant")

	-- Flot : 1 000 Placer d'un coup, 5 passent le seau de l'intention, le reste est compté.
	m.images(180)
	local avant = m.debug("etat").bilans.ignores
	local idFlot = 1000
	for _ = 1, 1000 do
		idFlot += 1
		m.intention(a, "Placer", idFlot, 1, 3, 4)
	end
	m.images(12)
	local passes = #chercher(m.lots(a), "REFUS")
	t.verifier(passes == 5, `{passes} Placer passés sur 1 000, rafale de 5`)
	local apres = m.debug("etat").bilans.ignores
	local parGlobal = (apres.seauGlobal or 0) - (avant.seauGlobal or 0)
	local parIntention = (apres.seauIntention or 0) - (avant.seauIntention or 0)
	t.verifier(parGlobal == 980, `{parGlobal} messages arrêtés par le seau global, rafale de 20`)
	t.verifier(parIntention == 15, `{parIntention} messages arrêtés par le seau de l'intention`)

	-- Vitesse ×2 : HORLOGE à tous, 2 pas par 50 ms réelles, et le noyau refuse ×3 sans pass.
	m.images(180)
	m.lots(a)
	local n0 = m.debug("etat").n
	m.intention(a, "DemanderVitesse", 40, 2)
	m.images(60)
	local horloges = chercher(m.lots(a), "HORLOGE")
	t.verifier(#horloges == 1 and horloges[1].vitesse == 2, "HORLOGE absente au changement de vitesse")
	local ecart = m.debug("etat").n - n0
	t.verifier(ecart >= 38 and ecart <= 40, `{ecart} pas en 1 s à ×2`)
	m.intention(a, "DemanderVitesse", 41, 3)
	m.images(12)
	local passRequis = chercher(m.lots(a), "REFUS")
	t.verifier(#passRequis == 1 and passRequis[1].raison == "passRequis", "×3 sans pass")

	-- Arrivant tardif : personnage, snapshot, spectateur. Le noyau ne le connaît pas.
	local b = m.joueur(2)
	m.entrer(b)
	t.verifier(b.chargements == 1, "personnage du second joueur")
	t.verifier(#m.lots(b) == 0, "lot envoyé à un joueur non arrivé")
	m.intention(b, "Arrivee", 1)
	local lotsB = m.lots(b)
	t.verifier(#lotsB == 2 and lotsB[1].instantane ~= nil, "snapshot de l'arrivant tardif")
	m.intention(b, "Pret", 9)
	m.images(12)
	local absent = chercher(m.lots(b), "REFUS")
	t.verifier(#absent == 1 and absent[1].raison == "absent", "le spectateur doit être refusé")
	t.verifier(#chercher(m.lots(a), "REFUS") == 0, "le refus d'un joueur va à un autre")

	-- Sans tour, la partie finit par les fuites, chez les deux clients.
	local garde = 0
	while m.debug("etat").phase ~= "finie" do
		m.images(60)
		garde += 1
		if garde > 900 then
			error("partie sans fin")
		end
	end
	m.images(12)
	local tousA, tousB = m.lots(a), m.lots(b)
	local finA, finB = chercher(tousA, "FIN"), chercher(tousB, "FIN")
	t.verifier(#finA == 1 and not finA[1].resultat.victoire and finA[1].resultat.cause == "vies", "FIN du joueur")
	t.verifier(#finB == 1, "FIN du spectateur")
	local fuites = 0
	for _, mort in chercher(tousA, "MORT") do
		fuites += if mort.cause == "fuite" then 1 else 0
	end
	t.verifier(fuites > 20, `{fuites} fuites relues`)
	t.verifier(#chercher(tousA, "SPAWN") > 20, "aucun SPAWN relu")
	local vies = chercher(tousA, "VIES")
	t.verifier(#vies > 0 and vies[#vies].vies == 0, "VIES finale")
	t.verifier(
		table.find(m.sorties, "[OrbitAbyssTD] partie finie : vies, vague 6, 0 vies") ~= nil,
		"fin non journalisée"
	)

	-- Partie finie : le noyau refuse, le serveur tient.
	m.intention(a, "Pret", 50)
	m.images(12)
	local finie = chercher(m.lots(a), "REFUS")
	t.verifier(#finie == 1 and finie[1].raison == "finie", "refus finie")

	-- Mort du personnage : un nouveau, au même départ, après RespawnTime.
	a.Character.humanoid.Died.feu()
	t.verifier(#m.differes == 1 and m.differes[1].duree == 5, "réapparition non programmée")
	local differe = m.differes[1]
	differe.f(table.unpack(differe.args))
	t.verifier(a.chargements == 2 and a.Character.pivot ~= nil, "réapparition")

	-- Départ : plus aucun envoi, rien qui reste.
	m.rapides(b)
	m.sortir(b)
	t.verifier(m.debug("etat").bilans.diffusion.arrives == 1, "le joueur parti reste arrivé")
	m.images(60)
	t.verifier(#m.lots(b) == 0 and #m.rapides(b) == 0, "envoi à un joueur parti")
	m.intention(b, "Pret", 51)
	t.verifier(m.debug("etat").joueurs[1].present, "joueur absent avant son départ")
	m.sortir(a)
	m.images(6)
	t.verifier(not m.debug("etat").joueurs[1].present, "départ non signalé au noyau")
	t.verifier(#m.alertes == 0, `alerte en cours de partie : {m.alertes[1]}`)
	t.verifier(m.debug("etat").bilans.diffusion.tropLongs == 0, "paquet au-delà du plafond")
end

-- ── Gel du boss : 3 s réelles, à toute vitesse ; passable en solo ────────────────────────────────────

for _, passer in { false, true } do
	local m = creerMonde({
		config = configPartie(function(c)
			c.Economie.viesDepart = 60000
		end),
	})
	local a = m.joueur(1)
	table.insert(m.liste, a)
	m.demarrer()
	m.intention(a, "Arrivee", 1)
	m.intention(a, "PasserCinematique", 2) -- hors gel : sans effet
	local garde = 0
	while not m.debug("etat").gel do
		m.debug("avancer", 200)
		garde += 1
		if garde > 2000 then
			error("boss jamais entré")
		end
	end
	local n = m.debug("etat").n
	m.lots(a)
	m.images(12)
	local gel = chercher(m.lots(a), "HORLOGE")
	t.verifier(#gel == 1 and gel[1].gel, "HORLOGE du gel")
	if passer then
		m.intention(a, "PasserCinematique", 3)
		m.images(4)
		t.verifier(m.debug("etat").n > n, "PasserCinematique en solo ne relance pas la partie")
	else
		m.images(60 * 2)
		t.verifier(m.debug("etat").gel and m.debug("etat").n == n, "le temps court pendant le gel")
		m.images(60 + 12)
		t.verifier(not m.debug("etat").gel and m.debug("etat").n > n, "gel non levé après 3 s")
	end
	m.images(12)
	local degel = chercher(m.lots(a), "HORLOGE")
	t.verifier(#degel == 1 and not degel[1].gel, "HORLOGE de fin de gel")
	t.verifier(#m.alertes == 0, `gel : {m.alertes[1]}`)
end

-- En coop, la cinématique ne se passe pas : le gel reste commun (CON-18).
do
	local m = creerMonde({
		config = configPartie(function(c)
			c.Economie.viesDepart = 60000
		end),
	})
	local a, b = m.joueur(1), m.joueur(2)
	table.insert(m.liste, a)
	table.insert(m.liste, b)
	m.demarrer()
	m.intention(a, "Arrivee", 1)
	-- Un joueur du roster pas encore arrivé ne reçoit rien, pas même son propre refus.
	m.intention(b, "Placer", 9, 1, 1, 1)
	m.images(12)
	t.verifier(#m.lots(b) == 0, "refus envoyé à un joueur non arrivé")
	local garde = 0
	while not m.debug("etat").gel do
		m.debug("avancer", 200)
		garde += 1
		if garde > 2000 then
			error("boss jamais entré")
		end
	end
	local n = m.debug("etat").n
	m.intention(a, "PasserCinematique", 2)
	m.images(12)
	t.verifier(m.debug("etat").gel and m.debug("etat").n == n, "PasserCinematique accepté en coop")
	-- Abandonner : le joueur quitte la partie sans quitter le serveur, le gel n'y change rien.
	m.intention(b, "Abandonner", 3)
	m.images(12)
	local joueurs = m.debug("etat").joueurs
	t.verifier(joueurs[1].present and not joueurs[2].present, "Abandonner sans effet")
end

-- Un arrivant tardif ne reçoit que la suite du snapshot, même si un lot attendait son échéance à son arrivée.
do
	local m = creerMonde({ config = configPartie() })
	local a, b = m.joueur(1), m.joueur(2)
	table.insert(m.liste, a)
	m.demarrer()
	m.intention(a, "Arrivee", 1)
	m.intention(a, "Pret", 2)
	m.images(12)
	m.lots(a)
	local ennemis, envois = m.debug("etat").ennemis, #m.instance("Partie").envois
	local garde = 0
	repeat
		local avant, avantEnvois = ennemis, envois
		m.images(1)
		ennemis, envois = m.debug("etat").ennemis, #m.instance("Partie").envois
		garde += 1
		if garde > 2000 then
			error("aucune apparition entre deux lots")
		end
	until ennemis > avant and envois == avantEnvois
	m.entrer(b)
	m.intention(b, "Arrivee", 1)
	local premiers = m.lots(b)
	local instantane = premiers[1].instantane
	t.verifier(instantane ~= nil and #instantane.ennemis == ennemis, "snapshot sans le dernier ennemi")
	local dernier = if instantane then instantane.ennemis[ennemis].id else 0
	m.images(12)
	local spawns = chercher(m.lots(b), "SPAWN")
	for _, spawn in spawns do
		t.verifier(spawn.id > dernier, `SPAWN {spawn.id} reçu en double par l'arrivant tardif`)
	end
	local chezA = chercher(m.lots(a), "SPAWN")
	t.verifier(#chezA >= 1 and chezA[1].id == dernier, "le lot en attente doit partir aux joueurs déjà arrivés")
end

-- Un paquet au-delà du plafond ne part pas : il est compté.
do
	local m = creerMonde({
		config = configPartie(function(c)
			c.Reseau.chargeMaxNonFiable = 10
		end),
	})
	local a = m.joueur(1)
	table.insert(m.liste, a)
	m.demarrer()
	m.intention(a, "Arrivee", 1)
	m.images(120)
	local bilan = m.debug("etat").bilans.diffusion
	t.verifier(bilan.tropLongs >= 7, `{bilan.tropLongs} COMPTEURS de 15 octets écartés en 2 s`)
	for _, paquet in m.rapides(a) do
		t.verifier(paquet.genre == "resync", "paquet au-delà du plafond envoyé")
	end
end

-- sauterVague, cash : ce que DebugStudio promet.
do
	local m = creerMonde({ config = configPartie() })
	local a = m.joueur(1)
	table.insert(m.liste, a)
	m.demarrer()
	t.verifier(m.debug("etat").phase == nil, "etat avant toute partie : pas de partie")
	t.verifier(m.debug("lancer").phase == "preparation", "lancer sans client")
	m.debug("sauterVague")
	m.images(6)
	local etat = m.debug("etat")
	t.verifier(etat.phase == "combat" and etat.vague == 1, "sauterVague en préparation")
	m.debug("sauterVague")
	m.images(6)
	etat = m.debug("etat")
	t.verifier(etat.phase == "pause" and etat.vague == 1 and etat.ennemis == 0, "sauterVague en combat")
	t.verifier(m.debug("cash", 400).joueurs[1].cash == 1000, "cash")
	t.verifier(m.debug("rejouer", 7).cause == "vies", "rejouer")
end

-- ── Hub : remotes et personnages, sans partie ────────────────────────────────────────────────────────

do
	local m = creerMonde({
		config = Outils.config(function(c)
			c.Debug.mode = "hub"
		end),
	})
	local a = m.joueur(1)
	m.demarrer()
	m.entrer(a)
	t.verifier(m.espace.attributs.Mode == "hub", "Mode hub")
	t.verifier(m.instance("Intention") ~= nil and m.instance("Meta") ~= nil, "remotes absents au hub")
	t.verifier(m.instance("AssetsPartie") == nil, "AssetsPartie au hub")
	t.verifier(a.chargements == 1 and a.Character.pivot == nil, "personnage au hub")
	m.intention(a, "Arrivee", 1)
	m.images(30)
	t.verifier(#m.lots(a) == 0, "Arrivee traitée au hub")
	t.verifier(m.debug("etat").bilans.ignores.mode == 1, "intention de partie au hub non comptée")
	t.verifier(#m.alertes == 0, `hub : {m.alertes[1]}`)
end

-- ── Hors de Studio ───────────────────────────────────────────────────────────────────────────────────

do
	-- Serveur réservé : mode partie, mais pas de roster avant l'étape 9b. Debug n'est pas lu, rien ne démarre.
	local m = creerMonde({ config = configPartie(), studio = false, gameId = 10774251279, reserve = true })
	local a = m.joueur(1)
	m.demarrer()
	m.entrer(a)
	t.verifier(m.espace.attributs.Mode == "partie", "serveur réservé")
	t.verifier(m.instance("DebugPartie") == nil, "DebugPartie hors de Studio")
	t.verifier(a.chargements == 1 and a.Character.pivot == nil, "personnage sans lancement")
	m.intention(a, "Arrivee", 1)
	m.images(30)
	t.verifier(#m.lots(a) == 0 and #m.alertes == 0, "partie fermée attendue sans roster")

	local public = creerMonde({ config = configPartie(), studio = false, gameId = 10774251279 })
	public.demarrer()
	t.verifier(public.espace.attributs.Mode == "hub", "serveur public : Debug.mode lu hors de Studio")
end

-- ── Démarrage refusé : journal, parties fermées, jamais d'erreur muette ──────────────────────────────

do
	local m = creerMonde({ config = configPartie(), studio = false, gameId = 5 })
	m.demarrer()
	t.verifier(
		#m.alertes == 1 and string.find(m.alertes[1], "démarrage interrompu", 1, true) ~= nil,
		"univers inconnu"
	)
	t.verifier(m.instance("Remotes") == nil, "univers inconnu : remotes créés")
end

do
	local m = creerMonde({
		config = configPartie(function(c)
			c.Debug.sousMap = "map_inconnue"
		end),
	})
	m.demarrer()
	t.verifier(#m.alertes >= 1 and string.find(m.alertes[1], "config invalide", 1, true) ~= nil, "config invalide")
	t.verifier(m.instance("Remotes") == nil, "config invalide : remotes créés")
	t.verifier(#m.sorties == 0, "config invalide : serveur annoncé prêt")
end

do
	local m = creerMonde({ configQuiLeve = true })
	m.demarrer()
	t.verifier(#m.alertes == 1 and string.find(m.alertes[1], "faute de config", 1, true) ~= nil, "require qui lève")
	t.verifier(m.Players.CharacterAutoLoads == false, "CharacterAutoLoads coupé avant le premier require")
end

t.fin()
