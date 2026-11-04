--!strict
-- Progression : premier monde, règles de deck, tutoriel (SCHEMA_CONFIGS §4.15).
local Types = require("../Noyau/Types")

local Progression: Types.Progression = {
	premierMonde = "space",
	deck = { taille = 5, tailleMin = 1, legendairesMax = 1, presets = 3 },
	recuperationApresRang = 1,
	rangDeblocageMonde = 4,
	tutoriel = { sousMap = "map_space_station", vagues = 3 },
	gainsHorsPartie = 0,
}

return Progression
