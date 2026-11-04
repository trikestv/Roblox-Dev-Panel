--!strict
-- Banc d'essai du schéma : petits modules regroupés ici pour aller vite ; un fichier par module dans le jeu.
local Types = require("@game/ReplicatedStorage/Noyau/Types")

local P = {}

P.Mondes = {
	space = {
		id = "space",
		ordre = 1,
		facteur = 1,
		monnaie = "eclats",
		palette = { fond = "#0B0B1E", signature = "#7B5CFF", accent = "#29E3FF" },
		portail = "portail_vortex",
		ciel = "ciel_nebuleuse",
		dossierAssets = "Espace",
	},
	earth = {
		id = "earth",
		ordre = 2,
		facteur = 2.2,
		monnaie = "ferraille",
		palette = { fond = "#8B5A3C", signature = "#E8A33D", accent = "#5C8A3A" },
		portail = "portail_arche",
		ciel = "ciel_canyon",
		dossierAssets = "Terre",
	},
	water = {
		id = "water",
		ordre = 3,
		facteur = 4.5,
		monnaie = "perles",
		palette = { fond = "#04293A", signature = "#00F5C8", accent = "#FF5FA2" },
		portail = "portail_bulle",
		ciel = "ciel_abysses",
		dossierAssets = "Eau",
	},
} :: { [string]: Types.Monde }

P.Raretes = {
	commune = {
		id = "commune",
		ordre = 1,
		couleur = "#9AA0A6",
		prixPieces = 1000,
		prixRobuxDefaut = 49,
		partiesCible = 5,
	},
	rare = { id = "rare", ordre = 2, couleur = "#3B82F6", prixPieces = 2500, prixRobuxDefaut = 149, partiesCible = 6 },
	epique = {
		id = "epique",
		ordre = 3,
		couleur = "#8B5CF6",
		prixPieces = 6000,
		prixRobuxDefaut = 349,
		partiesCible = 8,
	},
	legendaire = {
		id = "legendaire",
		ordre = 4,
		couleur = "#F5B301",
		prixPieces = 15000,
		prixRobuxDefaut = 799,
		partiesCible = 10,
	},
} :: { [string]: Types.Rarete }

P.Traits = {
	rapide = {
		id = "rapide",
		couleur = "#FFD400",
		rendu = "plein",
		icone = "ico_rapide",
		priorite = 5,
		mecanique = { type = "aucune" },
	},
	blinde = {
		id = "blinde",
		couleur = "#8C96A0",
		rendu = "plein",
		icone = "ico_blinde",
		priorite = 3,
		mecanique = { type = "aucune" },
	},
	bouclier = {
		id = "bouclier",
		couleur = "#3B82F6",
		rendu = "plein",
		icone = "ico_bouclier",
		priorite = 4,
		mecanique = { type = "bouclier", multZone = 0.5 },
	},
	cache = {
		id = "cache",
		couleur = "#8B5CF6",
		rendu = "translucide",
		icone = "ico_cache",
		priorite = 1,
		mecanique = { type = "cache" },
	},
	volant = {
		id = "volant",
		couleur = "#29E3FF",
		rendu = "contour",
		icone = "ico_volant",
		priorite = 2,
		mecanique = { type = "volant", multNonContre = 0.5 },
	},
	regeneration = {
		id = "regeneration",
		couleur = "#22C55E",
		rendu = "plein",
		icone = "ico_regen",
		priorite = 6,
		mecanique = { type = "regeneration", pctParS = 0.02 },
	},
	essaim = {
		id = "essaim",
		couleur = "#F97316",
		rendu = "plein",
		icone = "ico_essaim",
		priorite = 7,
		mecanique = { type = "essaim", multNombre = 3, diviseurPV = 4, espacementS = 0.25 },
	},
	immerge = {
		id = "immerge",
		couleur = "#14B8A6",
		rendu = "plein",
		icone = "ico_immerge",
		priorite = 8,
		mecanique = { type = "phase", cycleS = 6, dureeS = 2 },
	},
	fouisseur = {
		id = "fouisseur",
		couleur = "#A16207",
		rendu = "plein",
		icone = "ico_fouisseur",
		priorite = 9,
		mecanique = { type = "phase", cycleS = 6, dureeS = 2 },
	},
} :: { [string]: Types.Trait }

P.Ameliorations = {
	niveauPerk = 3,
	niveauUltime = 5,
	niveaux = {
		{ multCout = 0, multDps = 1, multPortee = 1 },
		{ multCout = 0.8, multDps = 1.7, multPortee = 1 },
		{ multCout = 1.5, multDps = 3, multPortee = 1.1 },
		{ multCout = 2.5, multDps = 5.4, multPortee = 1.1 },
		{ multCout = 4, multDps = 9.3, multPortee = 1.21 },
		{ multCout = 7, multDps = 18.3, multPortee = 1.21 },
	},
} :: Types.Ameliorations

P.Difficultes = {
	facile = {
		id = "facile",
		rang = 1,
		vagues = 20,
		multPV = 1,
		multVitesse = 1,
		recompense = 1,
		traitsMin = 0,
		traitsMax = 1,
	},
	normal = {
		id = "normal",
		rang = 2,
		vagues = 25,
		multPV = 1.5,
		multVitesse = 1.05,
		recompense = 1.6,
		traitsMin = 2,
		traitsMax = 2,
	},
	difficile = {
		id = "difficile",
		rang = 3,
		vagues = 30,
		multPV = 2.3,
		multVitesse = 1.1,
		recompense = 2.5,
		traitsMin = 3,
		traitsMax = 3,
	},
	cauchemar = {
		id = "cauchemar",
		rang = 4,
		vagues = 40,
		multPV = 3.5,
		multVitesse = 1.15,
		recompense = 4,
		traitsMin = 4,
		traitsMax = 4,
	},
} :: { [string]: Types.Difficulte }

P.Regles = {
	champsAFacteur = { "degats", "taux", "valeur", "pvUnite", "dpsUnite", "dpsContact", "armure", "pvBase" },
	pasSimulationS = 0.05,
	vitesses = { { mult = 1 }, { mult = 2 }, { mult = 3, pass = "pass_vitesse3x" } },
	delaiPreparationS = 20,
	delaiEntreVaguesS = 10,
	plancherDegats = 0.2,
	croissanceArmure = 1.06,
	cooldownMinS = 0.05,
	tickPVS = 0.5,
	vitesseMin = 0.2,
	couleurMobDefaut = "#FFFFFF",
	ratioBoss = 8 / 15,
	immuniteEtourdiS = 3,
	maxEnnemis = 200,
	maxAllies = 24,
	corpsBase = 6,
	corpsParVague = 1,
	croissancePV = 1.11,
	miniBoss = { periodeVagues = 10, multPV = 3, multVitesse = 0.8, vies = 20, echelle = 1.4, teinte = "#FF6B35" },
	pasGrille = 4,
	cellulesPosablesMin = 240,
	transitMinS = 30,
	transitMaxS = 50,
	plancherEfficacite = 35,
	ecartMax = 0.15,
	plafondEcartDpsDefaut = 0.15,
} :: Types.Regles

P.Economie = {
	cashDepart = 600,
	viesDepart = 100,
	bonusVagueBase = 100,
	bonusVagueParVague = 25,
	primeDiviseur = 5,
	tauxRevente = 0.4,
	toursMaxParJoueur = 20,
	economiesMaxParJoueur = 6,
	venteConfirmeeDes = 1000,
} :: Types.Economie

P.Coop = {
	joueursMax = 4,
	multPV = { 1, 1.75, 2.5, 3.25 },
	partagePrime = "egal",
	afkVagues = 3,
} :: Types.Coop

P.Recompenses = {
	baseVictoire = 30,
	parVague = 6,
	multVictoire = 1.5,
	multPass = 2,
	seuilKillsVague = 0.5,
	seuilInvestissement = 0.5,
	pMinDeblocage = 0.5,
	departCoop = 0.5,
} :: Types.Recompenses

P.Progression = {
	premierMonde = "space",
	deck = { taille = 5, tailleMin = 1, legendairesMax = 1, presets = 3 },
	recuperationApresRang = 1,
	rangDeblocageMonde = 4,
	tutoriel = { sousMap = "map_space_station", vagues = 3 },
	gainsHorsPartie = 0,
} :: Types.Progression

local function bon(rarete: Types.RareteId, prix: number): Types.Produit
	return {
		id = `prod_bon_{rarete}`,
		ids = {},
		prixDefautR = prix,
		accorde = { type = "credit", rarete = rarete, n = 1 },
		listing = "unlisted",
		retire = false,
	}
end

P.Monetisation = {
	achatTour = "bons",
	produits = {
		prod_bon_commune = bon("commune", 49),
		prod_bon_rare = bon("rare", 149),
		prod_bon_epique = bon("epique", 349),
		prod_bon_legendaire = bon("legendaire", 799),
	},
	passes = {
		pass_revenus2x = {
			id = "pass_revenus2x",
			ids = {},
			prixDefautR = 800,
			accorde = { type = "multRevenus", mult = 2 },
			retire = false,
		},
		pass_vitesse3x = {
			id = "pass_vitesse3x",
			ids = {},
			prixDefautR = 299,
			accorde = { type = "vitesseMax", mult = 3 },
			retire = false,
		},
		pass_decks = {
			id = "pass_decks",
			ids = {},
			prixDefautR = 199,
			accorde = { type = "presetsDeck", n = 3 },
			retire = false,
		},
	},
} :: Types.Monetisation

P.Environnements = {
	universes = {},
	prefixeStore = { studio = "studio_", test = "test_", production = "prod_" },
} :: Types.Environnements

P.Debug = {
	mode = "partie",
	store = "memoire",
	sousMap = "map_space_station",
	deck = { "tour_space_drone_laser" },
} :: Types.Debug

P.DecksTest = {
	decks = {
		{ id = "generique", gabarits = { "starter", "rapide", "zone", "lourde", "antiair" }, bot = "standard" },
		{ id = "mono", gabarits = { "rapide", "sniper", "lourde", "antiair", "support" }, bot = "standard" },
		{ id = "zone", gabarits = { "starter", "zone", "chaine", "dot", "support" }, bot = "standard" },
		{
			id = "controle_lourde",
			gabarits = { "starter", "controle", "etourdissement", "lourde", "sniper" },
			bot = "standard",
		},
		{ id = "greedy", gabarits = { "ferme", "banque", "starter", "rapide", "zone" }, bot = "greedy" },
		{ id = "ferme_moderee", gabarits = { "ferme", "starter", "rapide", "zone", "lourde" }, bot = "standard" },
	},
	bots = {
		{ id = "profondeur_regroupe", achat = "profondeur", placement = "regroupe" },
		{ id = "largeur_regroupe", achat = "largeur", placement = "regroupe" },
		{ id = "profondeur_etale", achat = "profondeur", placement = "etale" },
		{ id = "largeur_etale", achat = "largeur", placement = "etale" },
	},
	graines = 20,
	seuilVictoire = 0.9,
	balayagePV = 0.1,
	criteres = {
		facileViesMin = 80,
		normalViesMin = 30,
		normalViesMax = 80,
		difficileMortDe = 0.7,
		difficileMortA = 0.9,
		difficileDecksMin = 3,
		cauchemarMortAvant = 0.6,
		greedyMortAvantVague = 12,
		diversiteMax = 0.6,
		diversiteOpeners = 0.85,
		diversiteGagnantsMin = 50,
		grindPartiesMax = 15,
		ciblesParTirMin = 2.5,
		bossVieMinS = 20,
		bossVieMaxS = 45,
		poidsTraitMin = 0.9,
	},
} :: Types.DecksTest

P.Modeles = {
	manifeste = {},
	budgetsTriangles = { tour = 1300, ultime = 2000, unite = 300, mob = 300, boss = 4000, decor = 20000, prop = 800 },
} :: Types.Modeles

P.VFX = {
	vfx_trait = { id = "vfx_trait", type = "tir" },
	vfx_onde = { id = "vfx_onde", type = "evenement" },
	vfx_nova = { id = "vfx_nova", type = "evenement" },
	vfx_capacite = { id = "vfx_capacite", type = "evenement" },
} :: { [string]: Types.FamilleVfx }

local function son(id: string): Types.SonBase
	return { id = id, assetId = 1, famille = "tir", volume = 1 }
end
P.Sons = {
	son_tir = son("son_tir"),
	son_nova = son("son_nova"),
	son_seisme = son("son_seisme"),
	son_kraken = son("son_kraken"),
	son_capacite = son("son_capacite"),
	son_musique = son("son_musique"),
	son_ambiance = son("son_ambiance"),
} :: { [string]: Types.SonBase }

P.Qualite = {
	haut = { tirsVisiblesParType = 30, etiquettesMax = 64, agregationDegatsS = 0.25, essaimGroupe = false },
	moyen = { tirsVisiblesParType = 20, etiquettesMax = 40, agregationDegatsS = 0.25, essaimGroupe = false },
	bas = { tirsVisiblesParType = 10, etiquettesMax = 24, agregationDegatsS = 0.25, essaimGroupe = true },
} :: Types.Qualite

-- Contrat chiffré avec le cahier : changer une ligne = accord de l'utilisateur, noté dans NOTES.md.
P.Invariants = {
	mondes = 3,
	sousMapsParMonde = 4,
	toursParMonde = 19,
	gabarits = 19,
	mobsParMonde = 8,
	vaguesTotal = 345,
	collectionPieces = 75000,
	toursMax = 20,
	economiesMax = 6,
	coutsCumules = { 1, 1.8, 3.3, 5.8, 9.8, 16.8 },
	gainsVictoire = { facile = 225, normal = 432, difficile = 788, cauchemar = 1620 },
	gabaritsParRarete = { commune = 5, rare = 6, epique = 7, legendaire = 1 },
	limites = { piege = 5, banque = 2, legendaire = 1, invocateur = 3 },
} :: Types.Invariants

local TID: Types.ArgIntention = { type = "entier", min = 1, max = 65535 }
local COL: Types.ArgIntention = { type = "entier", min = 0, max = 255 }
local PLACER: Types.Seau = { rafale = 5, parS = 2 }
local AMELIORER: Types.Seau = { rafale = 10, parS = 5 }
local CAPACITE: Types.Seau = { rafale = 2, parS = 1 }
local VOTE: Types.Seau = { rafale = 2, parS = 0.5 }
local ACHETER: Types.Seau = { rafale = 3, parS = 1 }
local INVITE: Types.Seau = { rafale = 2, parS = 0.2 }
local DECK: Types.Seau = { rafale = 3, parS = 0.5 }
local FILE: Types.Seau = { rafale = 2, parS = 0.5 }
local TOUR: Types.ArgIntention = { type = "id", section = "Tours" }
local MONDE: Types.ArgIntention = { type = "id", section = "Mondes" }
local MAP: Types.ArgIntention = { type = "id", section = "SousMaps" }
local PRESET: Types.ArgIntention = { type = "entier", min = 1, max = 6 }

P.Intentions = {
	seauPartie = { rafale = 20, parS = 10 },
	seauHub = { rafale = 6, parS = 2 },
	chaineMax = 32,
	schemas = {
		Arrivee = { mode = "partie", seau = VOTE, args = {} },
		Placer = { mode = "partie", seau = PLACER, args = { { type = "entier", min = 1, max = 5 }, COL, COL } },
		Ameliorer = { mode = "partie", seau = AMELIORER, args = { TID } },
		Vendre = { mode = "partie", seau = PLACER, args = { TID } },
		Cibler = {
			mode = "partie",
			seau = AMELIORER,
			args = { TID, { type = "enum", valeurs = { "premier", "dernier", "plusFort", "plusProche" } } },
		},
		Capacite = {
			mode = "partie",
			seau = CAPACITE,
			args = { TID, { type = "optionnel", arg = COL }, { type = "optionnel", arg = COL } },
		},
		DemanderVitesse = { mode = "partie", seau = VOTE, args = { { type = "entier", min = 1, max = 3 } } },
		Pret = { mode = "partie", seau = VOTE, args = {} },
		PasserCinematique = { mode = "partie", seau = VOTE, args = {} },
		Abandonner = { mode = "partie", seau = VOTE, args = {} },
		RetourHub = { mode = "partie", seau = VOTE, args = {} },
		EtapeTutoriel = {
			mode = "partie",
			seau = VOTE,
			args = { { type = "enum", valeurs = { "suivant", "passer" } } },
		},
		ChoisirDeck = { mode = "hub", seau = DECK, args = { MONDE, PRESET } },
		SauverDeck = {
			mode = "hub",
			seau = DECK,
			args = { MONDE, PRESET, { type = "liste", id = "Tours", max = 5 } },
		},
		AcheterPieces = { mode = "hub", seau = ACHETER, args = { TOUR } },
		RecupererRapide = { mode = "hub", seau = ACHETER, args = { MONDE } },
		DemanderInvite = { mode = "tous", seau = INVITE, args = { { type = "id", section = "Monetisation" } } },
		UtiliserBon = { mode = "hub", seau = ACHETER, args = { TOUR } },
		EntrerFile = { mode = "hub", seau = FILE, args = { MAP } },
		QuitterFile = { mode = "hub", seau = FILE, args = {} },
		JouerSolo = { mode = "hub", seau = FILE, args = { MAP } },
		Reglages = {
			mode = "tous",
			seau = FILE,
			args = {
				{ type = "entier", min = 0, max = 100 },
				{ type = "entier", min = 0, max = 100 },
				{ type = "enum", valeurs = { "auto", "haut", "moyen", "bas" } },
				{ type = "enum", valeurs = { "orbitale", "avatar" } },
			},
		},
	},
} :: Types.ConfigIntentions

P.Reseau = {
	lotHz = 10,
	compteursHz = 4,
	resyncHz = 1,
	chargeMaxNonFiable = 900,
	coupsMaxParLot = 40,
	resyncLissageS = 0.25,
} :: Types.Reseau

P.Persistance = {
	schemaVersion = 1,
	nomStore = "Profils",
	autosaveS = 60,
	verrouTtlS = 180,
	attentesVerrouS = { 1, 2, 4, 8 },
	attenteVerrouMaxS = 10,
	chargementMaxS = 200,
	fermetureMaxS = 30,
	recusMax = 1000,
} :: Types.Persistance

P.Matchmaking = {
	lectureS = 2,
	ticketsLus = 8,
	ticketTtlS = 60,
	groupeApresS = 30,
	rosterTtlS = 900,
	departMaxS = 30,
	teleportEssais = 5,
	teleportFloodedS = 15,
} :: Types.Matchmaking

P.Camera = {
	modeDefaut = "orbitale",
	toucheBascule = "C",
	hauteurMin = 40,
	hauteurMax = 110,
	inclinaisonDeg = 55,
	margeStuds = 12,
	vitesseOrbite = 1,
	avatarZoomMin = 8,
	avatarZoomMax = 40,
} :: Types.ConfigCamera

P.Atlas = {} :: { [string]: Types.EntreeAtlas }

P.Hub = {
	ambiance = {
		heure = 21,
		accent = "#7B5CFF",
		atmosphere = {
			densite = 0.3,
			decalage = 0,
			couleur = "#7B5CFF",
			decroissance = "#29E3FF",
			eclat = 0,
			voile = 0,
		},
		bloom = { intensite = 0.4, taille = 24, seuil = 1.5 },
		correction = { luminosite = 0, contraste = 0.1, saturation = 0.1, teinte = "#FFFFFF" },
	},
	musique = "son_musique",
	sonAmbiance = "son_ambiance",
	decor = "decor_hub",
} :: Types.ConfigHub

return P
