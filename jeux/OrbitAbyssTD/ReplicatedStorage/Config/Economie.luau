--!strict
-- Economie : cash, vies, bonus de vague, prime, revente (cahier l.65, SCHEMA_CONFIGS §4.14). Rien n'y suit le facteur de monde.
local Types = require("../Noyau/Types")

local Economie: Types.Economie = {
	cashDepart = 600,
	viesDepart = 100,
	bonusVagueBase = 100,
	bonusVagueParVague = 25,
	primeDiviseur = 5,
	tauxRevente = 0.4,
	toursMaxParJoueur = 20,
	economiesMaxParJoueur = 6,
	venteConfirmeeDes = 1000,
}

return Economie
