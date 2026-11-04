--!strict
-- Traits : 9 traits fermés, code couleur de l.58 complété (LAC-44, CONX-6), mécanique paramétrée (SCHEMA_CONFIGS §4.3).
local Types = require("../Noyau/Types")

local Traits: { [string]: Types.Trait } = {
	rapide = {
		id = "rapide",
		couleur = "#FFD400",
		rendu = "plein",
		icone = "ico_rapide",
		priorite = 5,
		mecanique = { type = "aucune" }, -- porté par la vitesse du mob
	},
	blinde = {
		id = "blinde",
		couleur = "#8C96A0",
		rendu = "plein",
		icone = "ico_blinde",
		priorite = 3,
		mecanique = { type = "aucune" }, -- porté par l'armure du mob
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
		mecanique = { type = "phase", cycleS = 6, dureeS = 2 }, -- 4 s en surface, 2 s en phase
	},
	fouisseur = {
		id = "fouisseur",
		couleur = "#A16207",
		rendu = "plein",
		icone = "ico_fouisseur",
		priorite = 9,
		mecanique = { type = "phase", cycleS = 6, dureeS = 2 },
	},
}

return Traits
