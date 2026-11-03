--!strict
-- Gabarits : 19 gabarits, 27 fiches, table 4.1 du cahier, perks N3 et ultimes N5 de SCHEMA_CONFIGS §6.
-- Une Fiche est complète, sans héritage. Une tour vaut gabarit, fiche et écarts : ajouter une tour ne touche aucun code.
-- Échelle Monde 1 partout : aucune valeur n'est écrite × facteur.
local Types = require("../Noyau/Types")
type Fiche = Types.Fiche
type Effet = Types.Effet

local PIVOT: Types.ProfilAnim = { repos = "fixe", amplitude = 0, periodeS = 1, recul = 0.3 }
local FLOTTE: Types.ProfilAnim = { repos = "flotte", amplitude = 0.3, periodeS = 3, recul = 0 }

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
local function ralentit(pct: number, duree: number): Effet
	return { verbe = "ralentit", quand = "impact", cible = "cible", valeurs = { pct = pct, duree = duree } }
end
local function etourdit(duree: Types.ParNiveau): Effet
	return { verbe = "etourdit", quand = "impact", cible = "cible", valeurs = { duree = duree } }
end

local DETECTION = revele("cache")
local RALENTI_15 = ralentit(0.15, 1)
local RALENTI_AURA_10: Effet = {
	verbe = "ralentit",
	quand = "aura",
	cible = "rayon",
	valeurs = { pct = 0.10, duree = 0 },
}
local PORTEE_PLUS_2 = modifie("portee", 2)

local EFFET_15_30 = { 0.15, 0.18, 0.21, 0.24, 0.27, 0.30 }

-- Sniper et Zone ont une fiche "sonar" pour Torpilleur et Charge de Profondeur (LAC-17).
local sniper: Fiche = {
	montee = { mode = "dps", partDegats = 0.8 },
	combat = { forme = "perce", degats = 30, cooldownS = 3.0, portee = 35, perceCibles = 1, perceLongueur = 24 },
	effets = { DETECTION },
	perk = { modifie("perceCibles", 2) },
	ultime = { { verbe = "marque", quand = "impact", cible = "cible", valeurs = { pct = 0.10, duree = 3 } } },
	contres = { cache = 0, blinde = 0, bouclier = 0 },
}
local sniperSonar: Fiche = table.clone(sniper)
sniperSonar.effets = { DETECTION, revele("immerge") }
sniperSonar.contres = { cache = 0, blinde = 0, bouclier = 0, immerge = 0 }

local zone: Fiche = {
	montee = { mode = "dps", partDegats = 0.6 },
	combat = { forme = "zone", degats = 12, cooldownS = 1.8, portee = 16, rayon = 6, ciblesConvention = 3 },
	effets = {},
	perk = { modifie("rayon", 2) },
	ultime = { ralentit(0.20, 1) },
	contres = { essaim = 0 },
}
local zoneSonar: Fiche = table.clone(zone)
zoneSonar.effets = { revele("immerge") }
zoneSonar.contres = { essaim = 0, immerge = 0 }

local legendaire: Fiche = {
	montee = { mode = "dps", partDegats = 0.6 },
	combat = { forme = "mono", degats = 150, cooldownS = 1.5, portee = 25, ciblesMax = 1, ignoreArmure = 0 },
	effets = {},
	perk = { modifie("capaciteCooldownS", nil, nil, 35) },
	ultime = { modifie("capaciteMult", nil, nil, 1.5) },
	contres = { regeneration = 0, bouclier = 0 },
}
local function legendaireAvec(capacite: Types.Capacite): Fiche
	local fiche = table.clone(legendaire)
	fiche.capacite = capacite
	return fiche
end
local function activation(viseePoint: boolean): Types.Activation
	return { cooldownS = 45, disponibleApresS = 15, viseePoint = viseePoint, gainDureeParNiveau = 0.2 }
end

local Gabarits: { [string]: Types.Gabarit } = {
	starter = {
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
					{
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
	},
	rapide = {
		id = "rapide",
		rarete = "commune",
		role = "attaque",
		cout = 550,
		emprise = 1,
		placement = "sol",
		acquisition = "recuperee",
		ciblageDefaut = "premier",
		anim = PIVOT,
		plafondEcartDps = 0.08,
		fiches = {
			base = {
				montee = { mode = "dps", partDegats = 0.3 },
				combat = { forme = "mono", degats = 2, cooldownS = 0.15, portee = 11, ciblesMax = 1, ignoreArmure = 0 },
				effets = {},
				perk = { modifie("ignoreArmure", nil, nil, 0.25) },
				ultime = { RALENTI_15 },
				contres = { bouclier = 0 },
			},
		},
	},
	sniper = {
		id = "sniper",
		rarete = "rare",
		role = "attaque",
		cout = 700,
		emprise = 1,
		placement = "sol",
		acquisition = "achat",
		ciblageDefaut = "plusFort",
		anim = PIVOT,
		fiches = { base = sniper, sonar = sniperSonar },
	},
	zone = {
		id = "zone",
		rarete = "rare",
		role = "attaque",
		cout = 900,
		emprise = 1,
		placement = "sol",
		acquisition = "achat",
		ciblageDefaut = "premier",
		anim = PIVOT,
		fiches = { base = zone, sonar = zoneSonar },
	},
	lourde = {
		id = "lourde",
		rarete = "epique",
		role = "attaque",
		cout = 1200,
		emprise = 2,
		placement = "sol",
		acquisition = "achat",
		ciblageDefaut = "premier",
		anim = PIVOT,
		fiches = {
			base = {
				montee = { mode = "dps", partDegats = 0.8 },
				combat = {
					forme = "mono",
					degats = 60,
					cooldownS = 2.5,
					portee = 18,
					ciblesMax = 1,
					ignoreArmure = 0.5,
				},
				effets = {},
				perk = { modifie("ignoreArmure", nil, nil, 0.75) },
				ultime = { etourdit(0.3) },
				contres = { blinde = 0, regeneration = 0, bouclier = 0 },
			},
		},
	},
	antiair = {
		id = "antiair",
		rarete = "rare",
		role = "attaque",
		cout = 600,
		emprise = 1,
		placement = "sol",
		acquisition = "achat",
		ciblageDefaut = "premier",
		anim = PIVOT,
		fiches = {
			base = {
				montee = { mode = "dps", partDegats = 0.5 },
				combat = {
					forme = "mono",
					degats = 6,
					cooldownS = 0.5,
					portee = 18,
					ciblesMax = 1,
					ignoreArmure = 0,
					multTrait = { volant = 2 },
				},
				effets = {},
				perk = { PORTEE_PLUS_2 },
				ultime = {
					{
						verbe = "degats",
						quand = "impact",
						cible = "rayon",
						filtre = { "volant" },
						valeurs = { mult = 1, rayon = 3, zone = true },
					},
				},
				contres = { volant = 0 },
			},
		},
	},
	dot = {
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
				montee = { mode = "dps", partDegats = 1 },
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
	},
	controle = {
		id = "controle",
		rarete = "commune",
		role = "controle",
		cout = 650,
		emprise = 1,
		placement = "sol",
		acquisition = "achat",
		ciblageDefaut = "premier",
		anim = PIVOT,
		fiches = {
			base = {
				montee = { mode = "valeurs" },
				combat = { forme = "mono", degats = 1, cooldownS = 1, portee = 12, ciblesMax = 3, ignoreArmure = 0 },
				effets = {
					{
						verbe = "ralentit",
						quand = "impact",
						cible = "cible",
						valeurs = { pct = { 0.35, 0.39, 0.43, 0.47, 0.51, 0.55 }, duree = 2 },
					},
				},
				perk = { modifie("ciblesMax", 2) },
				ultime = {
					{
						verbe = "etourdit",
						quand = "impact",
						cible = "cible",
						si = "premierEffet",
						valeurs = { duree = 0.5 },
					},
				},
				contres = { rapide = 0 },
			},
		},
	},
	etourdissement = {
		id = "etourdissement",
		rarete = "epique",
		role = "controle",
		cout = 850,
		emprise = 1,
		placement = "sol",
		acquisition = "achat",
		ciblageDefaut = "premier",
		anim = PIVOT,
		fiches = {
			base = {
				montee = { mode = "valeurs" },
				combat = { forme = "mono", degats = 5, cooldownS = 4, portee = 12, ciblesMax = 1, ignoreArmure = 0 },
				effets = { etourdit({ 0.8, 0.96, 1.12, 1.28, 1.44, 1.6 }) },
				perk = { modifie("ciblesMax", 1) },
				ultime = { modifie("cooldownS", nil, 0.75) },
				contres = { rapide = 0 },
			},
		},
	},
	support = {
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
					{
						verbe = "buff",
						quand = "aura",
						cible = "tours",
						valeurs = { stat = "cadence", pct = EFFET_15_30 },
					},
				},
				perk = { PORTEE_PLUS_2 },
				ultime = {
					{ verbe = "buff", quand = "aura", cible = "tours", valeurs = { stat = "portee", pct = 0.10 } },
				},
				contres = {},
			},
		},
	},
	invocateur = {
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
				animUnite = { repos = "marche", amplitude = 0.2, periodeS = 0.6, recul = 0 },
			},
		},
	},
	ferme = {
		id = "ferme",
		rarete = "commune",
		role = "economie",
		cout = 800,
		emprise = 1,
		placement = "sol",
		acquisition = "achat",
		ciblageDefaut = "premier",
		anim = FLOTTE,
		groupeLimite = "economie",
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
	},
	banque = {
		id = "banque",
		rarete = "rare",
		role = "economie",
		cout = 1000,
		emprise = 1,
		placement = "sol",
		acquisition = "achat",
		ciblageDefaut = "premier",
		anim = FLOTTE,
		groupeLimite = "economie",
		maxParJoueur = 2,
		fiches = {
			base = {
				montee = { mode = "valeurs" },
				combat = { forme = "economie" },
				effets = {
					{
						verbe = "interets",
						quand = "finVague",
						cible = "joueur",
						valeurs = {
							pct = { 0.04, 0.05, 0.06, 0.07, 0.08, 0.10 },
							plafond = { 200, 350, 550, 800, 1100, 1500 },
						},
					},
				},
				perk = { modifie("plafondInterets", nil, 1.1) },
				ultime = { modifie("interetsApresBonus", nil, nil, 1) },
				contres = {},
			},
		},
	},
	piege = {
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
	},
	chaine = {
		id = "chaine",
		rarete = "rare",
		role = "attaque",
		cout = 800,
		emprise = 1,
		placement = "sol",
		acquisition = "achat",
		ciblageDefaut = "premier",
		anim = PIVOT,
		fiches = {
			base = {
				montee = { mode = "dps", partDegats = 0.6 },
				combat = {
					forme = "chaine",
					degats = 8,
					cooldownS = 1.2,
					portee = 13,
					chaineCibles = 3,
					attenuation = 0.8,
					rayonRebond = 12,
				},
				effets = {},
				perk = { DETECTION },
				ultime = {
					{ verbe = "etourdit", quand = "impact", cible = "chaine", valeurs = { duree = 0.2 } },
				},
				contres = { essaim = 0, cache = 3 },
			},
		},
	},
	debuff = {
		id = "debuff",
		rarete = "epique",
		role = "controle",
		cout = 950,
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
					{ verbe = "marque", quand = "aura", cible = "rayon", valeurs = { pct = EFFET_15_30, duree = 0 } },
				},
				perk = { PORTEE_PLUS_2 },
				ultime = { { verbe = "reduitArmure", quand = "aura", cible = "rayon", valeurs = { pct = 0.25 } } },
				contres = {},
			},
		},
	},
	contre1 = {
		id = "contre1",
		rarete = "rare",
		role = "contre",
		cout = 800,
		emprise = 1,
		placement = "sol",
		acquisition = "achat",
		ciblageDefaut = "premier",
		anim = PIVOT,
		fiches = {
			brouilleur = {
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
					{
						verbe = "retireTrait",
						quand = "impact",
						cible = "cible",
						valeurs = { trait = "bouclier", multBouclier = 3 },
					},
				},
				perk = { PORTEE_PLUS_2 },
				ultime = { RALENTI_15 },
				contres = { bouclier = 0 },
			},
			perce_blindage = {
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
			},
			sonar = {
				montee = { mode = "valeurs" },
				combat = { forme = "aura", portee = 14 },
				effets = { { verbe = "revele", quand = "aura", cible = "rayon", valeurs = { trait = "immerge" } } },
				perk = { PORTEE_PLUS_2 },
				ultime = { RALENTI_AURA_10 },
				contres = { immerge = 0 },
			},
		},
	},
	contre2 = {
		id = "contre2",
		rarete = "epique",
		role = "contre",
		cout = 1000,
		emprise = 1,
		placement = "sol",
		acquisition = "achat",
		ciblageDefaut = "premier",
		anim = PIVOT,
		fiches = {
			radar = {
				montee = { mode = "valeurs" },
				combat = { forme = "aura", portee = 16 },
				effets = { { verbe = "revele", quand = "aura", cible = "rayon", valeurs = { trait = "cache" } } },
				perk = { PORTEE_PLUS_2 },
				ultime = { RALENTI_AURA_10 },
				contres = { cache = 0 },
			},
			foreuse = {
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
			},
			turbine = {
				montee = { mode = "valeurs" },
				combat = { forme = "aura", portee = 14 },
				effets = { { verbe = "courant", quand = "aura", cible = "rayon", valeurs = { mult = 1 } } },
				perk = { PORTEE_PLUS_2 },
				ultime = { RALENTI_AURA_10 },
				contres = {},
			},
		},
	},
	legendaire = {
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
		plafondEcartDps = 0.04,
		fiches = {
			supernova = legendaireAvec({
				id = "cap_supernova",
				activation = activation(true),
				vfx = "vfx_nova",
				son = "son_nova",
				effets = {
					{
						verbe = "degats",
						quand = "actif",
						cible = "point",
						valeurs = { mult = 6, rayon = 12, zone = true },
					},
				},
			}),
			titan = legendaireAvec({
				id = "cap_titan",
				activation = activation(false),
				vfx = "vfx_onde",
				son = "son_seisme",
				effets = {
					{
						verbe = "etourdit",
						quand = "actif",
						cible = "rayon",
						valeurs = { duree = 1.5, dureeBoss = 0.5, rayon = 14 },
					},
				},
			}),
			kraken = legendaireAvec({
				id = "cap_kraken",
				activation = activation(true),
				vfx = "vfx_onde",
				son = "son_kraken",
				effets = {
					{ verbe = "etourdit", quand = "actif", cible = "multi", valeurs = { duree = 3, n = 5 } },
					{ verbe = "degats", quand = "actif", cible = "multi", valeurs = { mult = 2, n = 5 } },
				},
			}),
		},
	},
}

return Gabarits
