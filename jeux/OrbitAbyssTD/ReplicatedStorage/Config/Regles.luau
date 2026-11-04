--!strict
-- Regles : temps, cumuls, armure, vagues, grille, plafonds (SCHEMA_CONFIGS §4.13). Valeurs de départ du simulateur.
local Types = require("../Noyau/Types")

local Regles: Types.Regles = {
	champsAFacteur = { "degats", "taux", "valeur", "pvUnite", "dpsUnite", "dpsContact", "armure", "pvBase" },
	pasSimulationS = 0.05,
	vitesses = { { mult = 1 }, { mult = 2 }, { mult = 3, pass = "pass_vitesse3x" } },
	delaiPreparationS = 20,
	delaiEntreVaguesS = 10,
	plancherDegats = 0.2,
	croissanceArmure = 1.06,
	cooldownMinS = 0.05,
	tickPVS = 0.5,
	vitesseMin = 0.2,
	couleurMobDefaut = "#FFFFFF",
	ratioBoss = 8 / 15,
	immuniteEtourdiS = 3,
	maxEnnemis = 200,
	maxAllies = 24,
	corpsBase = 6,
	corpsParVague = 1,
	croissancePV = 1.11,
	miniBoss = { periodeVagues = 10, multPV = 3, multVitesse = 0.8, vies = 20, echelle = 1.4, teinte = "#FF6B35" },
	pasGrille = 4,
	cellulesPosablesMin = 240,
	transitMinS = 30,
	transitMaxS = 50,
	plancherEfficacite = 35,
	ecartMax = 0.15,
	plafondEcartDpsDefaut = 0.15,
}

return Regles
