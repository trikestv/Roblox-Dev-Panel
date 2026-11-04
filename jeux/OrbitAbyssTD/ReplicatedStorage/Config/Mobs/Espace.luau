--!strict
-- Mobs de l'Espace : valeurs de départ LAC-06, armure A0 de LAC-04, table §6.4 de SCHEMA_CONFIGS.
-- pvBase : avant diviseur d'essaim et avant facteur. Essaim : 1 vie par unité, 3 unités par corps, PV ÷ 4 (Traits).
local Types = require("../../Noyau/Types")

local FLOTTE: Types.ProfilAnim = { repos = "flotte", amplitude = 0.3, periodeS = 3, recul = 0 }

local Espace: { Types.Mob } = {
	{
		id = "mob_space_meteorite",
		monde = "space",
		pvBase = 10,
		vitesse = 8,
		armure = 0,
		vies = 2,
		traits = {},
		dpsContact = 4,
		anim = FLOTTE,
	},
	{
		id = "mob_space_comete",
		monde = "space",
		pvBase = 6,
		vitesse = 13,
		armure = 0,
		vies = 1,
		traits = { "rapide" },
		dpsContact = 4,
		anim = FLOTTE,
	},
	{
		id = "mob_space_croiseur",
		monde = "space",
		pvBase = 15,
		vitesse = 7,
		armure = 0,
		vies = 3,
		traits = { "bouclier" },
		dpsContact = 4,
		anim = FLOTTE,
	},
	{
		id = "mob_space_drone_furtif",
		monde = "space",
		pvBase = 8,
		vitesse = 9,
		armure = 0,
		vies = 2,
		traits = { "cache" },
		dpsContact = 4,
		anim = FLOTTE,
	},
	{
		id = "mob_space_essaim_debris",
		monde = "space",
		pvBase = 10,
		vitesse = 10,
		armure = 0,
		vies = 1,
		traits = { "essaim" },
		dpsContact = 4,
		anim = FLOTTE,
	},
	{
		id = "mob_space_chasseur",
		monde = "space",
		pvBase = 8,
		vitesse = 10,
		armure = 0,
		vies = 2,
		traits = { "volant" },
		dpsContact = 4,
		anim = FLOTTE,
	},
	{
		id = "mob_space_vaisseau_mere",
		monde = "space",
		pvBase = 20,
		vitesse = 6,
		armure = 0,
		vies = 3,
		traits = { "regeneration" },
		dpsContact = 4,
		anim = FLOTTE,
	},
	{ -- deux traits : rendu du Bouclier, contour du Blindé. L'armure est une stat, le bouclier un trait.
		id = "mob_space_sentinelle",
		monde = "space",
		pvBase = 20,
		vitesse = 5,
		armure = 3,
		vies = 4,
		traits = { "bouclier", "blinde" },
		dpsContact = 4,
		anim = FLOTTE,
	},
}

return Espace
