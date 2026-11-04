--!strict
-- Ameliorations : courbe commune, perk au niveau 3, forme ultime au niveau 5 (cahier l.91-94, SCHEMA_CONFIGS §4.5).
-- multCout : coût de CETTE amélioration. multDps et multPortee : cumulés, l'index 1 est le niveau 0.
local Types = require("../Noyau/Types")

local Ameliorations: Types.Ameliorations = {
	niveauPerk = 3,
	niveauUltime = 5,
	niveaux = {
		{ multCout = 0, multDps = 1, multPortee = 1 },
		{ multCout = 0.8, multDps = 1.7, multPortee = 1 },
		{ multCout = 1.5, multDps = 3, multPortee = 1.1 },
		{ multCout = 2.5, multDps = 5.4, multPortee = 1.1 },
		{ multCout = 4, multDps = 9.3, multPortee = 1.21 },
		{ multCout = 7, multDps = 18.3, multPortee = 1.21 },
	},
}

return Ameliorations
