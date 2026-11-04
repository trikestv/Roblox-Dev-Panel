--!strict
-- partie : automate de vague, commandes, refus, N joueurs, gel, plafond de 200, victoire, instantané (ARCHITECTURE §4.3, §4.9, §6).
local Partie = require("@game/ReplicatedStorage/Noyau/Partie")
local Types = require("@game/ReplicatedStorage/Noyau/Types")

local Aide = require("../Aide")
local Outils = require("./Outils")

local t = Aide.test("partie")

-- Dernier refus du journal, nil s'il n'y en a pas.
local function refus(journal: { Types.Evenement }): string?
	local raison: string? = nil
	for _, e in ipairs(journal) do
		if e.type == "refus" then
			raison = e.raison
		end
	end
	return raison
end

local function pas(etat: Types.Etat, nombre: number)
	for _ = 1, nombre do
		Partie.pas(etat)
	end
end

-- Un noyau qui ne progresse plus doit faire échouer le test, pas le bloquer.
local function garde(etat: Types.Etat, limite: number)
	if etat.n > limite then
		error(`plus de {limite} pas sans atteindre l'état attendu`)
	end
end

local function pousser(etat: Types.Etat, joueur: number, intention: Types.Intention): string?
	Partie.vider(etat)
	Partie.pousser(etat, joueur, 7, intention)
	Partie.pas(etat)
	return refus(Partie.vider(etat))
end

-- ── Création ─────────────────────────────────────────────────────────────────────────────────────────

do
	local etat = Outils.partie(nil, 42, 3, true)
	t.verifier(etat.n == 0 and etat.phase == "preparation" and etat.finPhase == 400, "préparation de 20 s")
	t.verifier(etat.vies == 100 and etat.vague == 0 and etat.graine == 42, "état de départ")
	t.verifier(#etat.joueurs == 3 and etat.joueurs[2].cash == 600, "cash de départ par joueur")
	t.verifier(etat.N == 3 and etat.k == 2.5, "N et k à 3 joueurs")
	t.verifier(etat.joueurs[1].pass3, "pass du roster")
	t.verifier(#etat.cellules == 24 * 20 and etat.cellules ~= etat.cfg.cellules, "cellules copiées")
	local journal = Partie.vider(etat)
	local depart = journal[1]
	t.verifier(#journal == 1 and depart.type == "phase" and depart.fin == 400, "phase de départ journalisée")
	t.verifier(#Partie.vider(etat) == 0, "vider ne vide pas")
end

-- ── Pas fixe : n compte les pas, et commande avant n ─────────────────────────────────────────────────

do
	local etat = Outils.partie()
	pas(etat, 399)
	t.verifier(etat.n == 399 and etat.phase == "preparation", "préparation échue trop tôt")
	pas(etat, 1)
	t.verifier(etat.n == 400 and etat.phase == "combat" and etat.vague == 1, "vague 1 en n = 400")
	t.verifier(#etat.ennemis == 1, "le premier corps entre avec la vague")
	t.verifier(etat.ennemis[1].s > 0, "phase 9 après la phase 6 : il avance dès son pas d'apparition")
end

-- ── « Prêt » ─────────────────────────────────────────────────────────────────────────────────────────

do
	local etat = Outils.partie()
	pas(etat, 10)
	t.verifier(pousser(etat, 1, { type = "pret" }) == nil, "pret refusé en préparation")
	t.verifier(etat.phase == "combat" and etat.n == 11, "pret solo : la vague part au pas suivant")
	t.verifier(pousser(etat, 1, { type = "pret" }) == "phase", "pret accepté en combat")
end

do
	-- En pause aussi ; sans tuer personne, on saute directement la vague par le tueur.
	local etat = Outils.partie()
	Partie.pousser(etat, 1, 1, { type = "pret" })
	while etat.phase ~= "pause" do
		garde(etat, 3000)
		Partie.pas(etat)
		for _, e in ipairs(etat.ennemis) do
			e.pv = 0
		end
	end
	t.verifier(pousser(etat, 1, { type = "pret" }) == nil, "pret refusé en pause")
	t.verifier(etat.phase == "combat" and etat.vague == 2, "pret en pause : la vague suivante part")
end

do
	-- Coop : tous les actifs. Deux joueurs, la vague attend le second, et « Prêt » retombe à chaque vague.
	local etat = Outils.partie(nil, 1, 2)
	pas(etat, 5)
	pousser(etat, 1, { type = "pret" })
	t.verifier(etat.phase == "preparation" and etat.joueurs[1].pret, "un seul prêt sur deux")
	pousser(etat, 2, { type = "pret" })
	t.verifier(etat.phase == "combat", "tous prêts : la vague part")
	t.verifier(not etat.joueurs[1].pret and not etat.joueurs[2].pret, "pret retombe au début de vague")
end

do
	-- Un départ peut compléter le compte : le dernier non prêt s'en va, la vague part.
	local etat = Outils.partie(nil, 1, 2)
	pas(etat, 5)
	pousser(etat, 1, { type = "pret" })
	t.verifier(etat.phase == "preparation", "un seul prêt sur deux")
	Partie.commander(etat, { type = "joueurPart", joueur = 2 })
	pas(etat, 1)
	t.verifier(etat.phase == "combat", "le dernier non prêt part : la vague doit partir")
end

do
	-- Prêt au tout premier pas : aucune valeur de n ne doit bloquer le départ.
	local etat = Outils.partie()
	t.verifier(pousser(etat, 1, { type = "pret" }) == nil, "pret refusé au pas 0")
	t.verifier(etat.phase == "combat" and etat.n == 1, "pret au pas 0 : la vague part au pas 1")
end

do
	-- Sans actif, « Prêt » ne peut pas valoir pour personne : la préparation court jusqu'au bout.
	local etat = Outils.partie()
	Partie.commander(etat, { type = "joueurPart", joueur = 1 })
	pas(etat, 399)
	t.verifier(etat.phase == "preparation" and etat.vague == 0, "partie sans actif : la vague part trop tôt")
	pas(etat, 1)
	t.verifier(etat.phase == "combat", "partie sans actif : la préparation ne finit pas")
end

-- ── tenirPhase : préparation et pause suspendues, tutoriel seulement ─────────────────────────────────

do
	local etat = Outils.partie()
	Partie.commander(etat, { type = "tenirPhase", actif = true })
	pas(etat, 1000)
	t.verifier(etat.phase == "preparation" and etat.n == 1000, "la phase tenue s'écoule")
	pousser(etat, 1, { type = "pret" })
	t.verifier(etat.phase == "preparation", "pret passe outre une phase tenue")
	Partie.commander(etat, { type = "tenirPhase", actif = false })
	pas(etat, 1)
	t.verifier(etat.phase == "combat", "phase tenue relâchée, échéance passée : la vague part")
end

-- ── Vitesse : plus petite demande des actifs, ×3 par pass, pas ne la lit jamais ──────────────────────

do
	local etat = Outils.partie(nil, 1, 2)
	t.verifier(etat.vitesse == 1, "vitesse de départ")
	t.verifier(pousser(etat, 1, { type = "vitesse", mult = 5 }) == "valeur", "vitesse 5 acceptée")
	t.verifier(pousser(etat, 1, { type = "vitesse", mult = 3 }) == "passRequis", "×3 sans pass accepté")
	t.verifier(pousser(etat, 1, { type = "vitesse", mult = 2 }) == nil, "×2 refusé")
	t.verifier(etat.vitesse == 1, "le second joueur reste à ×1 : plus petite demande")
	pousser(etat, 2, { type = "vitesse", mult = 2 })
	t.verifier(etat.vitesse == 2, "les deux à ×2")
	Partie.commander(etat, { type = "passAchete", joueur = 2 })
	pas(etat, 1)
	t.verifier(pousser(etat, 1, { type = "vitesse", mult = 3 }) == nil, "le pass d'un présent ouvre ×3 à tous")
	pousser(etat, 2, { type = "vitesse", mult = 3 })
	t.verifier(etat.vitesse == 3, "les deux à ×3")
	-- Le propriétaire du pass part : ×3 retombe, et il ne reste que l'autre joueur.
	Partie.commander(etat, { type = "joueurPart", joueur = 2 })
	pas(etat, 1)
	t.verifier(etat.vitesse == 2, `×3 sans pass présent : {etat.vitesse}`)
end

-- ── Refus : finie et absent partout, puis ce que l'étape 3 ferme ─────────────────────────────────────

do
	local etat = Outils.partie(nil, 1, 2)
	t.verifier(pousser(etat, 99, { type = "pret" }) == "absent", "joueur inconnu")
	Partie.commander(etat, { type = "joueurPart", joueur = 2 })
	pas(etat, 1)
	t.verifier(pousser(etat, 2, { type = "pret" }) == "absent", "joueur parti, pas de reprise (MON-9)")
	t.verifier(pousser(etat, 2, { type = "vitesse", mult = 2 }) == "absent", "joueur parti")
	t.verifier(
		pousser(etat, 1, { type = "placer", iDeck = 1, cx = 0, cz = 0 }) == "horsDeck",
		"pose fermée jusqu'à l'étape 4"
	)
	t.verifier(pousser(etat, 1, { type = "ameliorer", tid = 1 }) == "tourInconnue", "aucune tour")
	t.verifier(pousser(etat, 1, { type = "vendre", tid = 1 }) == "tourInconnue", "aucune tour")
	t.verifier(pousser(etat, 1, { type = "cibler", tid = 1, mode = "premier" }) == "tourInconnue", "aucune tour")
	t.verifier(pousser(etat, 1, { type = "capacite", tid = 1 }) == "tourInconnue", "aucune tour")
	-- Le refus porte de quoi répondre au bon joueur, à la bonne requête.
	Partie.vider(etat)
	Partie.pousser(etat, 1, 321, { type = "vendre", tid = 1 })
	Partie.pas(etat)
	local e = Partie.vider(etat)[1]
	t.verifier(e ~= nil and e.type == "refus", "refus absent")
	if e and e.type == "refus" then
		t.verifier(e.joueur == 1 and e.idRequete == 321 and e.intention == "vendre", "refus incomplet")
	end
end

-- Un refus ne compte pas pour l'AFK, une intention acceptée si.
do
	local etat = Outils.partie()
	pas(etat, 400)
	etat.vague = 7
	pousser(etat, 1, { type = "ameliorer", tid = 1 })
	t.verifier(etat.joueurs[1].derniereVagueActive == 0, "un refus compte pour l'AFK")
	pousser(etat, 1, { type = "vitesse", mult = 2 })
	t.verifier(etat.joueurs[1].derniereVagueActive == 7, "une intention acceptée ne compte pas")
end

-- ── N joueurs : actifs, k et N figés à debutVague (§4.9) ─────────────────────────────────────────────

do
	local etat = Outils.partie(nil, 1, 3)
	local k: { [number]: number } = {}
	local tueur = function(e: Types.Etat)
		for _, ennemi in ipairs(e.ennemis) do
			ennemi.pv = 0
		end
	end
	while etat.vague < 8 do
		garde(etat, 8000)
		-- Le joueur 1 reste actif ; le joueur 2 agit jusqu'à la vague 3, le joueur 3 jamais.
		if etat.phase == "pause" or etat.phase == "preparation" then
			Partie.pousser(etat, 1, 1, { type = "vitesse", mult = 1 })
			if etat.vague <= 3 then
				Partie.pousser(etat, 2, 1, { type = "vitesse", mult = 1 })
			end
		end
		Partie.pas(etat)
		for _, e in ipairs(Partie.vider(etat)) do
			if e.type == "vagueDebut" then
				k[e.vague] = e.k
			end
		end
		tueur(etat)
	end
	-- v ≤ 3 : tous. À la vague 4 le joueur 3 décroche ; le joueur 2, dernière intention en vague 3, décroche à la vague 6.
	t.verifier(k[1] == 2.5 and k[3] == 2.5, "3 actifs jusqu'à la vague 3")
	t.verifier(k[4] == 1.75 and k[5] == 1.75, `2 actifs en vagues 4 et 5 : {k[4]}, {k[5]}`)
	t.verifier(k[6] == 1 and k[7] == 1, `1 actif à partir de la vague 6 : {k[6]}`)
	t.verifier(etat.N == 1, "N figé pour la vague")
end

do
	-- k entre dans pv0, donc dans la prime : 2 joueurs, ×1,75.
	local etat = Outils.partie(nil, 1, 2)
	pas(etat, 400)
	local e = etat.ennemis[1]
	t.verifier(e.pv == 18 and e.prime == 4, `PV {e.pv}, prime {e.prime} : ceil(10 × 1,75) puis ceil(18 ÷ 5)`)
end

do
	-- Sans actif, tous les présents comptent (LAC-23) ; un absent ne compte jamais.
	local etat = Outils.partie(nil, 1, 3)
	Partie.commander(etat, { type = "joueurPart", joueur = 3 })
	etat.vague = 10
	etat.finPhase = 1
	Partie.pas(etat)
	t.verifier(etat.N == 2 and etat.k == 1.75, `sans actif : N = {etat.N}`)
	t.verifier(etat.joueurs[1].actif and not etat.joueurs[3].actif, "actifs recomptés parmi les présents")
end

do
	-- Plus personne : le pas ne casse pas, l'hôte fermera la partie.
	local etat = Outils.partie()
	Partie.commander(etat, { type = "joueurPart", joueur = 1 })
	pas(etat, 500)
	t.verifier(etat.N == 0 and etat.k == 1 and etat.vague == 1, "partie sans joueur")
end

-- ── Plafond : 200 vivants, le reste attend, sans rien perdre (CON-10) ────────────────────────────────

do
	local etat = Outils.partie(Outils.resolue(Outils.config(function(c)
		c.Regles.maxEnnemis = 4
		c.Economie.viesDepart = 100000
	end)))
	local max, spawns = 0, 0
	while etat.vague < 2 do
		garde(etat, 8000)
		Partie.pas(etat)
		max = math.max(max, #etat.ennemis)
		for _, e in ipairs(Partie.vider(etat)) do
			spawns += if e.type == "spawn" then 1 else 0
		end
	end
	t.verifier(max == 4, `{max} vivants au plus, plafond de 4`)
	t.verifier(spawns == 7 + 1, `{spawns} apparitions sur la vague 1 et l'entrée de la 2 : rien de perdu`)
end

-- ── Gel du boss ──────────────────────────────────────────────────────────────────────────────────────

do
	local etat = Outils.partie()
	local tous = function(e: Types.Etat)
		for _, ennemi in ipairs(e.ennemis) do
			ennemi.pv = 0
		end
	end
	while not etat.gel do
		garde(etat, 40000)
		Partie.pas(etat)
		tous(etat)
		Partie.vider(etat)
	end
	t.verifier(etat.vague == 20, "gel hors de la dernière vague")
	local boss = etat.ennemis[#etat.ennemis]
	t.verifier(boss.genre == "boss", "gel sans boss")
	local n, s = etat.n, boss.s
	pas(etat, 60)
	t.verifier(etat.n == n and boss.s == s and etat.gel, "le temps court pendant le gel")
	-- Les intentions restent traitées pendant le gel.
	t.verifier(
		pousser(etat, 1, { type = "vitesse", mult = 2 }) == nil and etat.vitesse == 2,
		"intention pendant le gel"
	)
	t.verifier(etat.n == n, "une intention fait avancer le gel")
	Partie.commander(etat, { type = "finGel" })
	Partie.pas(etat)
	t.verifier(not etat.gel and etat.n == n + 1 and boss.s > s, "finGel ne relance pas la partie")
end

-- ── Victoire : dernière vague finie, boss tué, vies > 0 ──────────────────────────────────────────────

do
	local etat = Outils.partie(nil, 6)
	local journal = Outils.jouer(etat, 100000, Outils.tueur(1))
	local r = etat.resultat
	t.verifier(r ~= nil and r.victoire and r.cause == "victoire", "victoire attendue")
	t.verifier(r ~= nil and r.vague == 20 and r.vies == 100, "victoire à 100 vies en vague 20")
	t.verifier(etat.bossTue, "boss non compté")
	t.verifier(Outils.compter(journal, "vagueFin") == 20, "20 fins de vague")
	t.verifier(Outils.compter(journal, "gel") == 1, "un seul gel")
	for _, e in ipairs(journal) do
		if e.type == "vagueFin" then
			t.verifier(e.validee, `vague {e.vague} non validée : tout a été tué`)
		end
	end
end

-- Vague validée : tués ≥ 50 %, compté sur l'effectif réel (MON-7).
do
	for _, tues in ipairs({ 3, 4 }) do
		local attendu = tues == 4 -- 7 corps en vague 1 : 3 tués font 43 %, 4 tués font 57 %
		local etat = Outils.partie(nil, 2)
		local restent = tues
		local journal = Outils.jouer(etat, 2000, function(e: Types.Etat)
			for _, ennemi in ipairs(e.ennemis) do
				if restent > 0 then
					ennemi.pv = 0
					restent -= 1
				end
			end
		end)
		local trouve = false
		for _, e in ipairs(journal) do
			if e.type == "vagueFin" and e.vague == 1 then
				trouve = true
				t.verifier(e.validee == attendu, `{tues} tués sur 7 : validée = {e.validee}`)
			end
		end
		t.verifier(trouve, "vague 1 jamais finie")
	end
end

-- ── Défaite immédiate : les fuites du même pas comptent, vies bornées à 0 ────────────────────────────

do
	local etat = Outils.partie(Outils.resolue(Outils.config(function(c)
		c.Economie.viesDepart = 3
	end)))
	etat.phaseTenue = true
	for _ = 1, 3 do
		Outils.placer(Outils.poser(etat, "mob_space_meteorite", 1), 315.9)
	end
	Partie.vider(etat)
	pas(etat, 1)
	local journal = Partie.vider(etat)
	t.verifier(etat.phase == "finie" and etat.vies == 0, `défaite à {etat.vies} vies`)
	t.verifier(Outils.compter(journal, "fuite") == 3, "fuites du même pas perdues")
	t.verifier(#etat.ennemis == 0, "fuites encore dans le tableau")
	t.verifier(etat.resultat ~= nil and etat.resultat.cause == "vies", "cause de défaite")
end

-- La cause dit ce qui a pris la dernière vie : mini-boss, boss.
do
	for _, cas in ipairs({
		{ "mob_space_meteorite", "miniBoss" :: Types.GenreEnnemi, "miniBoss" },
		{ "boss_space_foreuse", "boss" :: Types.GenreEnnemi, "boss" },
	}) do
		local etat = Outils.partie()
		etat.phaseTenue = true
		etat.vies = 5
		Outils.placer(Outils.poser(etat, cas[1] :: string, 10, cas[2] :: Types.GenreEnnemi), 315.99)
		pas(etat, 1)
		t.verifier(etat.resultat ~= nil and etat.resultat.cause == cas[3], `cause {cas[3]}`)
		t.verifier(etat.resultat ~= nil and etat.resultat.vague == 10, "vague de la défaite")
	end
end

-- ── Instantané ───────────────────────────────────────────────────────────────────────────────────────

do
	local etat = Outils.partie(nil, 77)
	pas(etat, 500)
	local mini = Outils.poser(etat, "mob_space_comete", 10, "miniBoss")
	Outils.placer(mini, 42)
	Partie.vider(etat)
	local i = Partie.instantane(etat)
	t.verifier(i.tick == 500 and i.graine == 77 and i.sousMap == Outils.STATION, "en-tête de l'instantané")
	t.verifier(i.phase == "combat" and i.vies == 100 and i.vague == 10, "phase, vies, vague")
	t.verifier(i.joueurs[1].id == 1 and i.joueurs[1].cash == 600, "joueurs")
	t.verifier(#i.ennemis == #etat.ennemis, "ennemis")
	local dernier = i.ennemis[#i.ennemis]
	t.verifier(dernier.id == mini.id and dernier.s == 42 and dernier.miniBoss, "mini-boss dans l'instantané")
	t.verifier(etat.cfg.indexMobs[dernier.mobIndex] == "mob_space_comete", "mobIndex")
	t.verifier(not i.ennemis[1].miniBoss, "faux mini-boss")
	t.verifier(#i.tours == 0 and #i.unites == 0, "ni tour ni unité à l'étape 3")
	t.verifier(#Partie.vider(etat) == 0, "instantane écrit dans le journal")
end

t.fin()
