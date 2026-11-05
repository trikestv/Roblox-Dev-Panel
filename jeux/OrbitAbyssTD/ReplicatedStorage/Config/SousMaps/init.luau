--!strict
-- SousMaps : une ligne par sous-map : Lune et Studio n'ont pas de listage commun (CON-11). Les 11 autres : étape 6a.
local Types = require("../Noyau/Types")

local SousMaps: { Types.SousMap } = {
	require("@self/map_space_station"),
}

return SousMaps
