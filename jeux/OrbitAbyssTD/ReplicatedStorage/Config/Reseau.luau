--!strict
-- Reseau : fréquences et plafonds de charge (ARCHITECTURE §5, CON-8, CON-9).
local Types = require("../Noyau/Types")

local Reseau: Types.Reseau = {
	lotHz = 10,
	compteursHz = 4,
	resyncHz = 1,
	chargeMaxNonFiable = 900,
	coupsMaxParLot = 40,
	resyncLissageS = 0.25,
}

return Reseau
