--!strict
-- reelle : la config du jeu, en prototype. Acceptée, gelée, conforme au critère de l'étape 3, et toute faute y est refusée.
local Chemin = require("@game/ReplicatedStorage/Noyau/Chemin")
local Config = require("@game/ReplicatedStorage/Config")
local Stats = require("@game/ReplicatedStorage/Noyau/Stats")
local Validation = require("@game/ReplicatedStorage/Config/Validation")

local Aide = require("../Aide")

local t = Aide.test("config réelle")

-- Acceptée.
local rapport = Validation.verifier(Config)
t.verifier(#rapport.erreurs == 0, `config refusée : {rapport.erreurs[1]}`)
t.verifier(Config.contenu == "prototype", "contenu différent de prototype")

-- Gelée en profondeur, et la copie reste libre.
do
	local premier = Config.SousMaps.map_space_station.chemin.points[1]
	t.verifier(table.isfrozen(Config), "racine non gelée")
	t.verifier(table.isfrozen(premier), "feuille non gelée")
	local ecrit = pcall(function()
		(premier :: any).x = 0
	end)
	t.verifier(not ecrit, "écriture acceptée sur une config gelée")

	local copie = Config.copier(Config)
	copie.Regles.pasGrille = 8
	t.verifier(Config.Regles.pasGrille == 4, "la copie partage ses tables avec la config")
	t.verifier(not table.isfrozen(copie.Regles), "copie gelée")
	t.verifier(copie.Recompenses ~= copie.Camera, "deux bouchons partagent la même table")
	t.verifier(Aide.aErreur(Validation.verifier(copie), "A4"), "A4 : copie non gelée acceptée")
end

-- Station Orbitale : ce que joue le critère de l'étape 3.
do
	local s = Config.SousMaps.map_space_station
	local d = Config.Difficultes[s.difficulte]
	local boss = Config.Boss[s.boss]
	t.verifier(d.vagues == 20 and d.multPV == 1 and d.multVitesse == 1, "Facile différent de la table 4.4")
	t.verifier(
		Chemin.transit(s, Config.Mobs.mob_space_meteorite.vitesse) == 39.5,
		"transit de Station différent de 39,5 s"
	)
	t.verifier(Stats.cellulesPosables(Config, s) >= Config.Regles.cellulesPosablesMin, "trop peu de cellules posables")
	t.verifier(boss.multPV == 6 and #boss.capacites == 2, "boss différent de l.131 et l.161")
	t.verifier(Config.Regles.corpsBase == 6 and Config.Regles.corpsParVague == 1, "6 + v différent du cahier")
	t.verifier(Config.Economie.viesDepart == 100 and Config.Economie.cashDepart == 600, "vies ou cash de départ")
	t.verifier(Config.Mobs.mob_space_sentinelle.armure == 3, "armure de départ absente du contenu")
	t.verifier(Config.Tours[Config.Debug.deck[1]] ~= nil, "Debug.deck hors des tours")
	t.verifier(Config.Environnements.universes.production == 10774251279, "univers publié de l'étape 1b")
end

-- Les 22 intentions de ARCHITECTURE §6, sections résolues.
do
	local n = 0
	for _ in Config.Intentions.schemas do
		n += 1
	end
	t.verifier(n == 22, `{n} intentions, 22 attendues`)
end

-- Fautes injectées dans une copie : chacune refusée avec son code, même en prototype.
local FAUTES: { { any } } = {
	{
		"A2",
		"clé différente de l'id",
		function(c)
			c.Mobs.mob_space_comete.id = "mob_space_autre"
		end,
	},
	{
		"A3",
		"champ facultatif mal écrit",
		function(c)
			c.Tours.tour_space_drone_laser.ecart = { degats = 0.1 }
		end,
	},
	{
		"A3",
		"champ inconnu dans un combat",
		function(c)
			c.Gabarits.starter.fiches.base.combat.portees = 14
		end,
	},
	{
		"A5",
		"NaN",
		function(c)
			c.Mobs.mob_space_comete.pvBase = 0 / 0
		end,
	},
	{
		"A5",
		"infini",
		function(c)
			c.Boss.boss_space_foreuse.vitesse = math.huge
		end,
	},
	{
		"A7",
		"couleur mal écrite",
		function(c)
			c.Mondes.space.palette.fond = "bleu"
		end,
	},
	{
		"A8",
		"rapide plus lent qu'un normal",
		function(c)
			c.Mobs.mob_space_comete.vitesse = 5
		end,
	},
	{
		"B5",
		"rareté changée",
		function(c)
			c.Gabarits.sniper.rarete = "epique"
		end,
	},
	{
		"C1",
		"table de 5 valeurs",
		function(c)
			c.Gabarits.ferme.fiches.base.effets[1].valeurs.montant = { 150, 300, 500, 750, 1100 }
		end,
	},
	{
		"C2",
		"courbe modifiée",
		function(c)
			c.Ameliorations.niveaux[3].multCout = 2
		end,
	},
	{
		"C3",
		"écart de 20 %",
		function(c)
			c.Tours.tour_space_drone_laser.ecarts = { degats = 0.2, portee = -0.2 }
		end,
	},
	{
		"C5",
		"tour sous 35 $/DPS",
		function(c)
			c.Gabarits.starter.cout = 100
		end,
	},
	{
		"C8",
		"plafond de tours différent du cahier",
		function(c)
			c.Economie.toursMaxParJoueur = 30
		end,
	},
	{
		"C14",
		"emprise 3",
		function(c)
			c.Gabarits.lourde.emprise = 3
		end,
	},
	{
		"D1",
		"tour de débogage inconnue",
		function(c)
			c.Debug.deck = { "tour_space_absente" }
		end,
	},
	{
		"D2",
		"fiche inconnue",
		function(c)
			c.Tours.tour_space_drone_laser.variante = "absente"
		end,
	},
	{
		"D4",
		"boss absent de son monde",
		function(c)
			c.SousMaps.map_space_station.boss = "boss_earth_golem"
		end,
	},
	{
		"D4",
		"invocation d'un mob inconnu",
		function(c)
			c.Boss.boss_space_foreuse.capacites[2].effets[1].valeurs.mob = "mob_earth_pillard"
		end,
	},
	{
		"E1",
		"verbe de boss sur une tour",
		function(c)
			c.Gabarits.starter.fiches.base.ultime =
				{ { verbe = "accelere", quand = "impact", cible = "soi", valeurs = { pct = 0.3, duree = 2 } } }
		end,
	},
	{
		"E2",
		"valeur non classée",
		function(c)
			c.Gabarits.rapide.fiches.base.ultime[1].valeurs.pvMax = 3
		end,
	},
	{
		"E5",
		"contre sans effet",
		function(c)
			c.Gabarits.rapide.fiches.base.contres = { cache = 0 }
		end,
	},
	{
		"E6",
		"désactivation sur un boss de sous-map 1",
		function(c)
			c.Boss.boss_space_foreuse.capacites[1].effets[1] = {
				verbe = "desactive",
				quand = "seuilPV",
				seuils = { 0.5 },
				cible = "tours",
				valeurs = { n = 1, duree = 5, rayon = 30 },
			}
		end,
	},
	{
		"F1",
		"point hors grille",
		function(c)
			c.SousMaps.map_space_station.chemin.points[2].x = 900
		end,
	},
	{
		"F2",
		"transit trop court",
		function(c)
			local chemin = c.SousMaps.map_space_station.chemin
			chemin.points = { chemin.points[1], chemin.points[2] }
		end,
	},
	{
		"F3",
		"trop peu de cellules",
		function(c)
			c.SousMaps.map_space_station.zones =
				{ { id = "mur", type = "interdite", rect = { col = 0, lig = 0, nbCol = 24, nbLig = 12 } } }
		end,
	},
	{
		"G1",
		"trou dans les tranches",
		function(c)
			c.SousMaps.map_space_station.vagues.tranches[2].de = 5
		end,
	},
	{
		"G2",
		"mob inconnu dans une tranche",
		function(c)
			c.SousMaps.map_space_station.vagues.tranches[2].poids[1].mob = "mob_space_absent"
		end,
	},
	{
		"G2",
		"mini-boss qui n'est pas le plus lourd",
		function(c)
			c.SousMaps.map_space_station.vagues.miniBoss = "mob_space_comete"
		end,
	},
	{
		"G4",
		"trait dominant sans mob",
		function(c)
			c.SousMaps.map_space_station.traits = { "volant" }
		end,
	},
	{
		"G5",
		"trait dans le tutoriel",
		function(c)
			c.SousMaps.map_space_station.vagues.tranches[1].poids[1].mob = "mob_space_comete"
		end,
	},
	{
		"G7",
		"espacement croissant",
		function(c)
			c.SousMaps.map_space_station.vagues.loi.finS = 9
		end,
	},
	{
		"G7",
		"loi par durée nulle",
		function(c)
			c.SousMaps.map_space_station.vagues.loi =
				{ mode = "duree", dureeS = 0, declenchement = { type = "finDeVague" } }
		end,
	},
	{
		"G10",
		"vague spéciale de somme fausse",
		function(c)
			c.SousMaps.map_space_station.vagues.speciales =
				{ { vague = 5, corps = { { mob = "mob_space_meteorite", n = 3 } } } }
		end,
	},
	{
		"I1",
		"deck contre à 4 tours",
		function(c)
			table.remove(c.SousMaps.map_space_station.deckContre)
		end,
	},
	{
		"I3",
		"deck contre sans réponse",
		function(c)
			c.SousMaps.map_space_station.deckContre = { "starter", "zone", "lourde", "sniper", "dot" }
		end,
	},
	{
		"J1",
		"intention sans schéma",
		function(c)
			c.Intentions.schemas.Placer = nil
		end,
	},
	{
		"J1",
		"section d'argument inconnue",
		function(c)
			c.Intentions.schemas.ChoisirDeck.args[1] = { type = "id", section = "Inconnue" }
		end,
	},
	{
		"J2",
		"charge non fiable trop grande",
		function(c)
			c.Reseau.chargeMaxNonFiable = 1000
		end,
	},
}
for _, faute in FAUTES do
	local code, nom, faire = faute[1], faute[2], faute[3]
	local copie = Config.copier(Config)
	faire(copie)
	local r = Validation.verifier(Config.geler(copie))
	t.verifier(Aide.aErreur(r, code), `faute non détectée [{code}] {nom} : {r.erreurs[1]}`)
end

-- Un bouchon devenu module active son contrôle : C9 sur des Recompenses fausses, valeurs de SCHEMA_CONFIGS §4.14.
do
	local function avecRecompenses(parVague: number): any
		local copie = Config.copier(Config)
		copie.Recompenses = {
			baseVictoire = 30,
			parVague = parVague,
			multVictoire = 1.5,
			multPass = 2,
			seuilKillsVague = 0.5,
			seuilInvestissement = 0.5,
			pMinDeblocage = 0.5,
			departCoop = 0.5,
		}
		return Validation.verifier(Config.geler(copie))
	end
	local justes = avecRecompenses(6)
	t.verifier(#justes.erreurs == 0, `Recompenses justes refusées : {justes.erreurs[1]}`)
	t.verifier(Aide.aErreur(avecRecompenses(7), "C9"), "C9 inactif une fois le module posé")
end

t.fin()
