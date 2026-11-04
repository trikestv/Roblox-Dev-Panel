--!strict
-- Debug : lu seulement si RunService:IsStudio() (SCHEMA_CONFIGS §4.17, ARCHITECTURE §8.2).
local Types = require("../Noyau/Types")

local Debug: Types.Debug = {
	mode = "partie",
	store = "memoire",
	sousMap = "map_space_station",
	deck = { "tour_space_drone_laser" },
}

return Debug
