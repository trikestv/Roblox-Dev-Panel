--!strict
-- Invariants : contrat chiffré avec le cahier, lu par Validation. Changer une ligne demande l'accord de l'utilisateur.
local Types = require("../Noyau/Types")

local Invariants: Types.Invariants = {
	mondes = 3,
	sousMapsParMonde = 4,
	toursParMonde = 19,
	gabarits = 19,
	mobsParMonde = 8,
	vaguesTotal = 345,
	collectionPieces = 75000,
	toursMax = 20,
	economiesMax = 6,
	coutsCumules = { 1, 1.8, 3.3, 5.8, 9.8, 16.8 },
	gainsVictoire = { facile = 225, normal = 432, difficile = 788, cauchemar = 1620 },
	gabaritsParRarete = { commune = 5, rare = 6, epique = 7, legendaire = 1 },
	limites = { piege = 5, banque = 2, legendaire = 1, invocateur = 3 },
}

return Invariants
