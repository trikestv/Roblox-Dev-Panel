--!strict
-- Environnements : univers et préfixes de store (OUB-4, CON-1). L'univers privé de l'étape 1b est déclaré production.
-- "test" naît à l'étape 13. Studio lit les ids de l'univers ouvert.
local Types = require("../Noyau/Types")

local Environnements: Types.Environnements = {
	universes = { production = 10774251279 },
	prefixeStore = { studio = "studio_", test = "test_", production = "prod_" },
}

return Environnements
