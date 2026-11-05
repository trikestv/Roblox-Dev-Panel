--!strict
-- Difficultes : table 4.4 du cahier (SCHEMA_CONFIGS §4.9).
local Types = require("../Noyau/Types")

local Difficultes: { [string]: Types.Difficulte } = {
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
}

return Difficultes
