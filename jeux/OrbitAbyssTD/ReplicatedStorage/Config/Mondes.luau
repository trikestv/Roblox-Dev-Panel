--!strict
-- Mondes : ordre de déblocage, facteur d'affichage, monnaie, palette, dossier d'assets (cahier §3, SCHEMA_CONFIGS §4.1).
local Types = require("../Noyau/Types")

local Mondes: { [string]: Types.Monde } = {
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
}

return Mondes
