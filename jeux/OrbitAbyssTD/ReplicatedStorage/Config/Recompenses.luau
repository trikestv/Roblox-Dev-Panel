--!strict
-- Recompenses : formule de pièces et participation (SCHEMA_CONFIGS §4.14, MON-7, MON-8, MON-9).
-- Présent dès l'étape 3 : le noyau lit seuilKillsVague pour valider une vague. Le calcul des gains reste à l'étape 5.
local Types = require("../Noyau/Types")

local Recompenses: Types.Recompenses = {
	baseVictoire = 30,
	parVague = 6,
	multVictoire = 1.5,
	multPass = 2,
	seuilKillsVague = 0.5,
	seuilInvestissement = 0.5,
	pMinDeblocage = 0.5,
	departCoop = 0.5,
}

return Recompenses
