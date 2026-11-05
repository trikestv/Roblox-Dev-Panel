--!strict
-- Coop : multiplicateur de PV par joueurs actifs, partage de prime, AFK (LAC-22, ECO-9, à recaler par bot coop).
local Types = require("../Noyau/Types")

local Coop: Types.Coop = {
	joueursMax = 4,
	multPV = { 1, 1.75, 2.5, 3.25 },
	partagePrime = "egal",
	afkVagues = 3,
}

return Coop
