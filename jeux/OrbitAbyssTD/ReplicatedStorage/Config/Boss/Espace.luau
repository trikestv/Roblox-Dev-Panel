--!strict
-- Boss de l'Espace : table §6.3 de SCHEMA_CONFIGS. Foreuse Spatiale seule à l'étape 3, les trois autres à l'étape 6a.
-- Capacités en seuils de PV tant qu'une vie de boss n'atteint pas 2 intervalles (LAC-10). Invoqués sans prime.
local Types = require("../../Noyau/Types")

local Espace: { Types.Boss } = {
	{
		id = "boss_space_foreuse",
		monde = "space",
		pvBase = 10,
		multPV = 6,
		vitesse = 4,
		armure = 0,
		viesSiFuite = 100, -- défaite (Q7)
		dpsContact = 40,
		couleur = "#FF2D2D",
		traits = {},
		capacites = {
			{
				id = "cap_foreuse_a",
				vfx = "vfx_capacite",
				son = "son_capacite",
				effets = {
					{
						verbe = "accelere",
						quand = "seuilPV",
						seuils = { 0.5 },
						cible = "soi",
						valeurs = { pct = 0.4, duree = 4 },
					},
				},
			},
			{
				id = "cap_foreuse_b",
				vfx = "vfx_capacite",
				son = "son_capacite",
				effets = {
					{
						verbe = "invoque",
						quand = "seuilPV",
						seuils = { 0.75, 0.25 },
						cible = "soi",
						valeurs = { mob = "mob_space_meteorite", n = 4, maxVivants = 40 },
					},
				},
			},
		},
		cinematique = { dureeS = 3, passableSolo = true },
		anim = { repos = "flotte", amplitude = 0.5, periodeS = 3, recul = 0 },
	},
}

return Espace
