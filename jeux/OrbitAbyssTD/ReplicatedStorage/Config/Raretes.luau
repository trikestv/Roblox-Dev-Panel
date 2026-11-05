--!strict
-- Raretes : bordure de carte, prix en pièces, prix Robux documentaire, parties cibles (cahier l.41-42, SCHEMA_CONFIGS §4.2).
local Types = require("../Noyau/Types")

local Raretes: { [string]: Types.Rarete } = {
	commune = {
		id = "commune",
		ordre = 1,
		couleur = "#9AA0A6",
		prixPieces = 1000,
		prixRobuxDefaut = 49,
		partiesCible = 5,
	},
	rare = {
		id = "rare",
		ordre = 2,
		couleur = "#3B82F6",
		prixPieces = 2500,
		prixRobuxDefaut = 149,
		partiesCible = 6,
	},
	epique = {
		id = "epique",
		ordre = 3,
		couleur = "#8B5CF6",
		prixPieces = 6000,
		prixRobuxDefaut = 349,
		partiesCible = 8,
	},
	legendaire = {
		id = "legendaire",
		ordre = 4,
		couleur = "#F5B301",
		prixPieces = 15000,
		prixRobuxDefaut = 799,
		partiesCible = 10,
	},
}

return Raretes
