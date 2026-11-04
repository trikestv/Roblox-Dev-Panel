--!strict
-- Exemples.luau : les cas difficiles du schéma, écrits dans les types réels. Contrat de l'étape 2, retiré à l'étape 6a.
-- Dépend de Noyau/Types seul. Valeurs de départ : cahier, audit, jamais encore passées au simulateur.
-- Échelle Monde 1 partout : un dégât de Terre ou d'Eau s'affiche × facteur, jamais écrit × facteur ici.

local Types = require("@game/ReplicatedStorage/Noyau/Types")

type Effet = Types.Effet
type Fiche = Types.Fiche
type Gabarit = Types.Gabarit
type Tour = Types.Tour
type Mob = Types.Mob
type Boss = Types.Boss
type SousMap = Types.SousMap
type ProfilVagues = Types.ProfilVagues
type ProfilAnim = Types.ProfilAnim

-- ── Briques partagées ────────────────────────────────────────────────────────────────────────────────

local PIVOT: ProfilAnim = { repos = "fixe", amplitude = 0, periodeS = 1, recul = 0.3 }
local FLOTTE: ProfilAnim = { repos = "flotte", amplitude = 0.3, periodeS = 3, recul = 0 }
local ONDULE: ProfilAnim = { repos = "ondule", amplitude = 0.3, periodeS = 1.2, recul = 0 }
local MARCHE: ProfilAnim = { repos = "marche", amplitude = 0.2, periodeS = 0.6, recul = 0 }

local EFFET_15_30 = { 0.15, 0.18, 0.21, 0.24, 0.27, 0.30 }

local function modifie(stat: Types.StatModifiable, ajout: number?, mult: number?, fixe: number?): Effet
	return {
		verbe = "modifie",
		quand = "permanent",
		cible = "soi",
		valeurs = { stat = stat :: string, ajout = ajout, mult = mult, fixe = fixe },
	}
end

local function revele(trait: string): Effet
	return { verbe = "revele", quand = "permanent", cible = "soi", valeurs = { trait = trait } }
end

local DETECTION = revele("cache")
local PORTEE_PLUS_2 = modifie("portee", 2)
local RALENTI_15: Effet = { verbe = "ralentit", quand = "impact", cible = "cible", valeurs = { pct = 0.15, duree = 1 } }
local RALENTI_AURA_10: Effet = {
	verbe = "ralentit",
	quand = "aura",
	cible = "rayon",
	valeurs = { pct = 0.10, duree = 0 },
}

-- ── Tour simple : Starter ────────────────────────────────────────────────────────────────────────────

-- Le DPS de niveau vient de montee : dégâts × m^0,5, cadence × m^0,5. Perk : portée, sans détection (ECO-16).
local starter: Gabarit = {
	id = "starter",
	rarete = "commune",
	role = "attaque",
	cout = 300,
	emprise = 1,
	placement = "sol",
	acquisition = "offerte",
	ciblageDefaut = "premier",
	anim = PIVOT,
	fiches = {
		base = {
			montee = { mode = "dps", partDegats = 0.5 },
			combat = { forme = "mono", degats = 4, cooldownS = 0.6, portee = 14, ciblesMax = 1, ignoreArmure = 0 },
			effets = {},
			perk = { PORTEE_PLUS_2 },
			ultime = {
				{ -- 1 tir sur 6 touche une 2e cible, par compteur : aucun dé en combat
					verbe = "degats",
					quand = "tir",
					cible = "voisins",
					tous = 6,
					valeurs = { mult = 1, n = 1, rayon = 12 },
				},
			},
			contres = { bouclier = 0 },
		},
	},
}

-- ── DoT : instances empilables de 4 s, option A d'ECO-8 ──────────────────────────────────────────────

-- 2/1,5 + 3 × min(3 piles, 4/1,5) = 9,33 DPS, 80 $/DPS. piles = 1 donne l'option B. Tient hors de portée.
-- Perk : détection, déplacée ici pour que le deck générique n'en ait aucune (ECO-3, ECO-16).
local dot: Gabarit = {
	id = "dot",
	rarete = "epique",
	role = "attaque",
	cout = 750,
	emprise = 1,
	placement = "sol",
	acquisition = "achat",
	ciblageDefaut = "premier",
	anim = PIVOT,
	fiches = {
		base = {
			montee = { mode = "dps", partDegats = 1 }, -- coup et taux montent, cooldown et durée restent fixes
			combat = { forme = "mono", degats = 2, cooldownS = 1.5, portee = 13, ciblesMax = 1, ignoreArmure = 0 },
			effets = {
				{ verbe = "dot", quand = "impact", cible = "cible", valeurs = { taux = 3, duree = 4, piles = 3 } },
			},
			perk = { DETECTION },
			ultime = {
				{
					verbe = "dot",
					quand = "mort",
					cible = "voisins",
					valeurs = { taux = 3, duree = 4, piles = 3, n = 1, rayon = 12 },
				},
			},
			contres = { blinde = 0, bouclier = 0, essaim = 0, cache = 3 },
		},
	},
}

-- ── Support : aura de buff, ni DPS ni ciblage ────────────────────────────────────────────────────────

-- Plus forte valeur par stat, ni sur les économies, ni sur le Piège, ni sur une autre aura (LAC-34).
local support: Gabarit = {
	id = "support",
	rarete = "epique",
	role = "soutien",
	cout = 1000,
	emprise = 1,
	placement = "sol",
	acquisition = "achat",
	ciblageDefaut = "premier",
	anim = FLOTTE,
	fiches = {
		base = {
			montee = { mode = "valeurs" },
			combat = { forme = "aura", portee = 12 },
			effets = {
				{ verbe = "buff", quand = "aura", cible = "tours", valeurs = { stat = "cadence", pct = EFFET_15_30 } },
			},
			perk = { PORTEE_PLUS_2 },
			ultime = {
				{ verbe = "buff", quand = "aura", cible = "tours", valeurs = { stat = "portee", pct = 0.10 } },
			},
			contres = {},
		},
	},
}

-- ── Ferme : argent à la fin de vague, jamais de facteur ──────────────────────────────────────────────

local ferme: Gabarit = {
	id = "ferme",
	rarete = "commune",
	role = "economie",
	cout = 800,
	emprise = 1,
	placement = "sol",
	acquisition = "achat",
	ciblageDefaut = "premier",
	anim = FLOTTE,
	groupeLimite = "economie", -- 6 Ferme + Banque par joueur (Economie.economiesMaxParJoueur)
	fiches = {
		base = {
			montee = { mode = "valeurs" },
			combat = { forme = "economie" },
			effets = {
				{
					verbe = "revenu",
					quand = "finVague",
					cible = "joueur",
					valeurs = { montant = { 150, 300, 500, 750, 1100, 1600 } },
				},
			},
			perk = {
				{
					verbe = "revenu",
					quand = "finVague",
					cible = "joueur",
					si = "sansFuite",
					valeurs = { montant = 50 },
				},
			},
			ultime = { { verbe = "revenu", quand = "finVague", cible = "joueur", valeurs = { pctBonus = 0.10 } } },
			contres = {},
		},
	},
}

-- ── Piège : posé sur le chemin, déclenché par contact ────────────────────────────────────────────────

-- Franchissement sPrec < s, premier ennemi terrestre touchable, armure appliquée, recharge en début de vague.
local piege: Gabarit = {
	id = "piege",
	rarete = "commune",
	role = "soutien",
	cout = 400,
	emprise = 1,
	placement = "chemin",
	acquisition = "achat",
	ciblageDefaut = "premier",
	anim = PIVOT,
	maxParJoueur = 5,
	fiches = {
		base = {
			montee = { mode = "valeurs" },
			combat = { forme = "contact", degats = { 40, 63, 100, 159, 252, 400 }, charges = { 3, 3, 4, 4, 5, 6 } },
			effets = {},
			perk = { modifie("rayon", nil, nil, 3) },
			ultime = { { verbe = "recharge", quand = "miVague", cible = "soi", valeurs = { n = 1 } } },
			contres = {},
		},
	},
}

-- ── Invocateur : unités alliées qui remontent le chemin et bloquent ──────────────────────────────────

-- 12 DPS sur 40 PV, 1 unité toutes les 10 s, vie 20 s, 3 Invocateurs maximum (LAC-15, CON-19).
local invocateur: Gabarit = {
	id = "invocateur",
	rarete = "epique",
	role = "soutien",
	cout = 1100,
	emprise = 1,
	placement = "sol",
	acquisition = "achat",
	ciblageDefaut = "premier",
	anim = PIVOT,
	maxParJoueur = 3,
	fiches = {
		base = {
			montee = { mode = "dps", partDegats = 1 },
			combat = { forme = "invocation", portee = 12 },
			effets = {
				{
					verbe = "deploie",
					quand = "periode",
					periodeS = 10,
					cible = "soi",
					valeurs = {
						pvUnite = 40,
						dpsUnite = 12,
						vitesse = 6,
						dureeMax = 20,
						unitesMax = 1,
						blocages = 1,
						exposantPV = 0.5,
					},
				},
			},
			perk = { modifie("unitesMax", 1) },
			ultime = { modifie("uniteBlocages", nil, nil, 2) },
			contres = {},
			animUnite = MARCHE, -- modèle <id>_unite
		},
	},
}

-- ── Contre 1 : Brouilleur, Perce-Blindage, Sonar ─────────────────────────────────────────────────────

-- Trois tours, trois fiches : un gabarit porte le coût et la rareté, la variante porte le comportement.
local brouilleur: Fiche = {
	montee = { mode = "valeurs" },
	combat = {
		forme = "mono",
		degats = 3,
		cooldownS = { 1, 0.9, 0.8, 0.7, 0.6, 0.5 },
		portee = 14,
		ciblesMax = 1,
		ignoreArmure = 0,
	},
	effets = {
		{ -- retire le trait pour toujours, et ×3 sur le bouclierPV d'un boss : deux objets distincts (LAC-11)
			verbe = "retireTrait",
			quand = "impact",
			cible = "cible",
			valeurs = { trait = "bouclier", multBouclier = 3 },
		},
	},
	perk = { PORTEE_PLUS_2 },
	ultime = { RALENTI_15 },
	contres = { bouclier = 0 },
}

-- -5 armure à l'échelle Monde 1 : la tour est en Terre, elle s'affiche donc -11, face à une armure affichée 6,6.
local perceBlindage: Fiche = {
	montee = { mode = "valeurs" },
	combat = { forme = "mono", degats = 8, cooldownS = 1, portee = 14, ciblesMax = 1, ignoreArmure = 0 },
	effets = {
		{
			verbe = "reduitArmure",
			quand = "impact",
			cible = "cible",
			valeurs = { valeur = { 5, 6, 7, 8, 9, 10 }, piles = 5, duree = 5 },
		},
	},
	perk = { PORTEE_PLUS_2 },
	ultime = { RALENTI_15 },
	contres = { blinde = 0 },
}

-- Sonar : deux rôles par un seul verbe. Il révèle les immergés en aura, et ce même revele lève l'obscurité de Fosse.
local sonar: Fiche = {
	montee = { mode = "valeurs" },
	combat = { forme = "aura", portee = 14 },
	effets = { { verbe = "revele", quand = "aura", cible = "rayon", valeurs = { trait = "immerge" } } },
	perk = { PORTEE_PLUS_2 },
	ultime = { RALENTI_AURA_10 },
	contres = { immerge = 0 },
}

local contre1: Gabarit = {
	id = "contre1",
	rarete = "rare",
	role = "contre",
	cout = 800,
	emprise = 1,
	placement = "sol",
	acquisition = "achat",
	ciblageDefaut = "premier",
	anim = PIVOT,
	fiches = { brouilleur = brouilleur, perce_blindage = perceBlindage, sonar = sonar },
}

-- ── Contre 2 : Radar, Foreuse, Turbine ───────────────────────────────────────────────────────────────

local radar: Fiche = {
	montee = { mode = "valeurs" },
	combat = { forme = "aura", portee = 16 },
	effets = { { verbe = "revele", quand = "aura", cible = "rayon", valeurs = { trait = "cache" } } },
	perk = { PORTEE_PLUS_2 },
	ultime = { RALENTI_AURA_10 },
	contres = { cache = 0 },
}

-- Touche un fouisseur en phase, ×2, sans le révéler pour les autres : revele sur "soi" et multTrait.
local foreuse: Fiche = {
	montee = { mode = "dps", partDegats = 0.8 },
	combat = {
		forme = "mono",
		degats = 30,
		cooldownS = 3,
		portee = 14,
		ciblesMax = 1,
		ignoreArmure = 0,
		multTrait = { fouisseur = 2 },
	},
	effets = { revele("fouisseur") },
	perk = { PORTEE_PLUS_2 },
	ultime = { RALENTI_15 },
	contres = { fouisseur = 0 },
}

-- Turbine : même verbe que les courants de map, mult = 1 dans son rayon. Elle contre une mécanique, pas un trait.
local turbine: Fiche = {
	montee = { mode = "valeurs" },
	combat = { forme = "aura", portee = 14 },
	effets = { { verbe = "courant", quand = "aura", cible = "rayon", valeurs = { mult = 1 } } },
	perk = { PORTEE_PLUS_2 },
	ultime = { RALENTI_AURA_10 },
	contres = {},
}

local contre2: Gabarit = {
	id = "contre2",
	rarete = "epique",
	role = "contre",
	cout = 1000,
	emprise = 1,
	placement = "sol",
	acquisition = "achat",
	ciblageDefaut = "premier",
	anim = PIVOT,
	fiches = { radar = radar, foreuse = foreuse, turbine = turbine },
}

-- ── Légendaire : capacité active, seule à déclencher par intention du joueur ─────────────────────────

-- Dégâts en multiple du tir courant (LAC-13) : 900 au N0, 5 150 au N5, à l'échelle Monde 1.
local supernova: Fiche = {
	montee = { mode = "dps", partDegats = 0.6 },
	combat = { forme = "mono", degats = 150, cooldownS = 1.5, portee = 25, ciblesMax = 1, ignoreArmure = 0 },
	effets = {},
	perk = { modifie("capaciteCooldownS", nil, nil, 35) },
	ultime = { modifie("capaciteMult", nil, nil, 1.5) },
	contres = { regeneration = 0, bouclier = 0 },
	capacite = {
		id = "cap_supernova",
		activation = { cooldownS = 45, disponibleApresS = 15, viseePoint = true, gainDureeParNiveau = 0.2 },
		vfx = "vfx_nova",
		son = "son_nova",
		effets = {
			{ verbe = "degats", quand = "actif", cible = "point", valeurs = { mult = 6, rayon = 12, zone = true } },
		},
	},
}

local legendaire: Gabarit = {
	id = "legendaire",
	rarete = "legendaire",
	role = "legendaire",
	cout = 4000,
	emprise = 2,
	placement = "sol",
	acquisition = "achat",
	ciblageDefaut = "plusFort",
	anim = PIVOT,
	maxParJoueur = 1,
	plafondEcartDps = 0.04, -- +4,9 % au-delà, le N5 passerait sous 35 $/DPS (LAC-39)
	fiches = { supernova = supernova },
}

-- ── Entrées de tours : une ligne par tour, ajouter une tour ne touche aucun code ─────────────────────

local function tour(id: string, monde: Types.MondeId, gabarit: Types.GabaritId, variante: string?, teinte: string): Tour
	return {
		id = id,
		monde = monde,
		gabarit = gabarit,
		variante = variante,
		vfx = { famille = "vfx_trait", couleur = teinte, taille = 1 },
		vfxUltime = { famille = "vfx_trait", couleur = "#FFFFFF", taille = 1.5, impact = "vfx_onde" },
		son = { base = "son_tir", vitesse = 1, volume = 1 },
	}
end

local tours: { [string]: Tour } = {
	droneLaser = tour("tour_space_drone_laser", "space", "starter", nil, "#29E3FF"),
	rayonIonique = tour("tour_space_rayon_ionique", "space", "dot", nil, "#7B5CFF"),
	relaisQuantique = tour("tour_space_relais_quantique", "space", "support", nil, "#7B5CFF"),
	fermeHydroponique = tour("tour_space_ferme_hydroponique", "space", "ferme", nil, "#29E3FF"),
	mineSpatiale = tour("tour_space_mine_spatiale", "space", "piege", nil, "#29E3FF"),
	hangarDrones = tour("tour_space_hangar_drones", "space", "invocateur", nil, "#29E3FF"),
	brouilleur = tour("tour_space_brouilleur", "space", "contre1", "brouilleur", "#29E3FF"),
	radar = tour("tour_space_radar", "space", "contre2", "radar", "#29E3FF"),
	perceBlindage = tour("tour_earth_perce_blindage", "earth", "contre1", "perce_blindage", "#E8A33D"),
	foreuse = tour("tour_earth_foreuse", "earth", "contre2", "foreuse", "#E8A33D"),
	sonar = tour("tour_water_sonar", "water", "contre1", "sonar", "#00F5C8"),
	turbine = tour("tour_water_turbine", "water", "contre2", "turbine", "#00F5C8"),
	supernova = tour("tour_space_supernova", "space", "legendaire", "supernova", "#FF5FA2"),
}

-- ── Traits : mécanique et code couleur de l.58 ───────────────────────────────────────────────────────

local traits: { [string]: Types.Trait } = {
	cache = {
		id = "cache",
		couleur = "#8B5CF6",
		rendu = "translucide", -- caché violet translucide
		icone = "ico_cache",
		priorite = 1,
		mecanique = { type = "cache" },
	},
	volant = {
		id = "volant",
		couleur = "#29E3FF",
		rendu = "contour", -- volant contour cyan, corps blanc
		icone = "ico_volant",
		priorite = 2,
		mecanique = { type = "volant", multNonContre = 0.5 },
	},
	bouclier = {
		id = "bouclier",
		couleur = "#3B82F6",
		rendu = "plein",
		icone = "ico_bouclier",
		priorite = 4,
		mecanique = { type = "bouclier", multZone = 0.5 },
	},
	blinde = {
		id = "blinde",
		couleur = "#8C96A0",
		rendu = "plein",
		icone = "ico_blinde",
		priorite = 3,
		mecanique = { type = "aucune" },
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
		mecanique = { type = "phase", cycleS = 6, dureeS = 2 }, -- 4 s en surface, 2 s en phase
	},
}

-- ── Mobs ─────────────────────────────────────────────────────────────────────────────────────────────

-- Sentinelle : deux traits, l'armure est une stat et le bouclier un trait. Rendu du Bouclier, contour du Blindé.
local sentinelle: Mob = {
	id = "mob_space_sentinelle",
	monde = "space",
	pvBase = 20,
	vitesse = 5,
	armure = 3,
	vies = 4,
	traits = { "bouclier", "blinde" },
	dpsContact = 4,
	anim = FLOTTE,
}

-- Essaim : un corps donne 3 unités de PV ÷ 4, 1 vie par unité. pvBase reste avant diviseur.
local essaimDebris: Mob = {
	id = "mob_space_essaim_debris",
	monde = "space",
	pvBase = 10,
	vitesse = 10,
	armure = 0,
	vies = 1,
	traits = { "essaim" },
	dpsContact = 4,
	anim = FLOTTE,
}

-- Anguille Plongeuse : phase analytique, sans état ni message, déphasage dérivé de (graine, id).
local anguille: Mob = {
	id = "mob_water_anguille",
	monde = "water",
	pvBase = 12,
	vitesse = 8,
	armure = 0,
	vies = 3,
	traits = { "immerge" },
	dpsContact = 4,
	anim = ONDULE,
}

-- ── Boss : 2 capacités en seuils de PV tant qu'une vie de boss n'atteint pas 2 intervalles (LAC-10) ──

local mangeurEtoiles: Boss = {
	id = "boss_space_mangeur",
	monde = "space",
	pvBase = 10,
	multPV = 6,
	vitesse = 4,
	armure = 0,
	viesSiFuite = 100,
	dpsContact = 40,
	couleur = "#FF2D2D", -- boss rouge (l.58), barre en haut d'écran
	traits = {},
	capacites = {
		{
			id = "cap_mangeur_bouclier",
			vfx = "vfx_capacite",
			son = "son_capacite",
			effets = {
				{ -- 15 % des PV max en PV temporaires, sans régénération, traversés par le DoT
					verbe = "bouclierPV",
					quand = "seuilPV",
					seuils = { 0.5 },
					cible = "soi",
					valeurs = { pct = 0.15 },
				},
			},
		},
		{
			id = "cap_mangeur_sentinelles",
			vfx = "vfx_capacite",
			son = "son_capacite",
			effets = {
				{ -- invoqués sans prime, comptés dans les 200 ennemis vivants
					verbe = "invoque",
					quand = "seuilPV",
					seuils = { 0.75, 0.25 },
					cible = "soi",
					valeurs = { mob = "mob_space_sentinelle", n = 3, maxVivants = 40 },
				},
			},
		},
	},
	cinematique = { dureeS = 3, passableSolo = true },
	anim = { repos = "flotte", amplitude = 0.5, periodeS = 3, recul = 0 },
}

-- ── Tables de vagues : tranches pondérées et vagues spéciales, jamais 345 lignes écrites ─────────────

-- Station Orbitale : 3 vagues sans trait pour le tutoriel, 20 vagues, loi par espacement interpolé.
local vaguesStation: ProfilVagues = {
	loi = { mode = "espacement", debutS = 2.5, finS = 0.6, declenchement = { type = "finDeVague" } },
	tranches = {
		{ de = 1, a = 3, poids = { { mob = "mob_space_meteorite", poids = 1 } } },
		{
			de = 4,
			a = 20,
			poids = { { mob = "mob_space_meteorite", poids = 8 }, { mob = "mob_space_comete", poids = 2 } },
		},
	},
	speciales = {},
	partEssaimMax = 0.25,
	miniBoss = "mob_space_meteorite", -- le mob le plus lourd du pool (LAC-08)
}

-- Fosse Abyssale : le pool se durcit par tranches, deux vagues spéciales remplacent le tirage.
local vaguesFosse: ProfilVagues = {
	loi = { mode = "espacement", debutS = 2.5, finS = 0.6, declenchement = { type = "finDeVague" } },
	tranches = {
		{
			de = 1,
			a = 5,
			poids = { { mob = "mob_water_lanterne", poids = 7 }, { mob = "mob_water_raie", poids = 3 } },
		},
		{
			de = 6,
			a = 15,
			poids = {
				{ mob = "mob_water_lanterne", poids = 5 },
				{ mob = "mob_water_anguille", poids = 3 },
				{ mob = "mob_water_raie", poids = 2 },
			},
		},
		{
			de = 16,
			a = 30,
			poids = {
				{ mob = "mob_water_lanterne", poids = 4 },
				{ mob = "mob_water_anguille", poids = 2 },
				{ mob = "mob_water_seiche", poids = 2 },
				{ mob = "mob_water_raie", poids = 2 },
			},
		},
		{
			de = 31,
			a = 40,
			poids = {
				{ mob = "mob_water_lanterne", poids = 3 },
				{ mob = "mob_water_anguille", poids = 2 },
				{ mob = "mob_water_seiche", poids = 2 },
				{ mob = "mob_water_raie", poids = 2 },
				{ mob = "mob_water_hydre", poids = 1 },
			},
		},
	},
	speciales = {
		{ vague = 25, corps = { { mob = "mob_water_anguille", n = 31 } } },
		{ vague = 35, corps = { { mob = "mob_water_raie", n = 20 }, { mob = "mob_water_seiche", n = 21 } } },
	},
	partEssaimMax = 0.25,
	miniBoss = "mob_water_hydre",
}

-- ── Sous-map : Fosse Abyssale, une entrée porte géométrie, vagues, ambiance et mécaniques ────────────

-- 308 studs de tranchée, 30,3 s de transit réel à 8 studs/s × 1,15, courants compris (F2). ×1,3 sur 128 studs, soit 42 % du chemin.
-- Obscurité : portée ×0,8 pour toute tour hors du rayon d'un Sonar, auras comprises.
local fosseAbyssale: SousMap = {
	id = "map_water_fosse",
	monde = "water",
	rang = 4,
	difficulte = "cauchemar",
	boss = "boss_water_leviathan",
	chemin = {
		largeur = 8,
		points = {
			{ x = 12, z = 8, y = 0 },
			{ x = 84, z = 8, y = -2 },
			{ x = 84, z = 28, y = -4 },
			{ x = 20, z = 28, y = -6 },
			{ x = 20, z = 48, y = -8 },
			{ x = 84, z = 48, y = -10 },
			{ x = 84, z = 68, y = -12 },
			{ x = 36, z = 68, y = -14 },
		},
	},
	grille = { origine = { x = 0, z = 0 }, colonnes = 24, lignes = 20 },
	zones = { { id = "gouffre", type = "interdite", rect = { col = 0, lig = 16, nbCol = 5, nbLig = 4 } } },
	departJoueurs = { x = 4, z = 4 },
	traits = { "immerge", "cache", "volant", "regeneration" },
	vagues = vaguesFosse,
	mecaniques = {
		{ verbe = "courant", quand = "permanent", cible = "carte", valeurs = { mult = 1.3, de = 3, a = 4 } },
		{ verbe = "courant", quand = "permanent", cible = "carte", valeurs = { mult = 1.3, de = 5, a = 6 } },
		{ verbe = "assombrit", quand = "permanent", cible = "carte", valeurs = { mult = 0.8 } },
	},
	deckContre = { "antiair", "sniper", "contre1", "lourde", "legendaire" },
	ambiance = {
		heure = 0,
		accent = "#00F5C8",
		atmosphere = {
			densite = 0.6,
			decalage = 0.1,
			couleur = "#04293A",
			decroissance = "#00F5C8",
			eclat = 0,
			voile = 0.35,
		},
		bloom = { intensite = 0.5, taille = 24, seuil = 1.2 },
		correction = { luminosite = -0.05, contraste = 0.15, saturation = 0.1, teinte = "#BFFFF1" },
		rayons = { intensite = 0.2, etalement = 0.8 }, -- god rays de l.54 ; ciel absent : celui du monde
	},
	musique = "son_musique_fosse",
	sonAmbiance = "son_ambiance_fosse",
	decor = "decor_map_water_fosse",
}

return {
	traits = traits,
	gabarits = {
		starter = starter,
		dot = dot,
		support = support,
		ferme = ferme,
		piege = piege,
		invocateur = invocateur,
		contre1 = contre1,
		contre2 = contre2,
		legendaire = legendaire,
	},
	tours = tours,
	mobs = { sentinelle = sentinelle, essaimDebris = essaimDebris, anguille = anguille },
	boss = { mangeurEtoiles = mangeurEtoiles },
	vagues = { station = vaguesStation, fosse = vaguesFosse },
	sousMaps = { fosseAbyssale = fosseAbyssale },
}
