--!strict
-- Banc d'essai du schéma : 24 mobs, valeurs de départ LAC-06, armure LAC-04.
local Types = require("@game/ReplicatedStorage/Noyau/Types")
type Mob = Types.Mob

local MARCHE: Types.ProfilAnim = { repos = "marche", amplitude = 0.2, periodeS = 0.6, recul = 0 }
local FLOTTE: Types.ProfilAnim = { repos = "flotte", amplitude = 0.3, periodeS = 2, recul = 0 }
local ONDULE: Types.ProfilAnim = { repos = "ondule", amplitude = 0.3, periodeS = 1.2, recul = 0 }

local function mob(
	id: string,
	monde: Types.MondeId,
	pvBase: number,
	vitesse: number,
	armure: number,
	vies: number,
	traits: { Types.TraitId },
	anim: Types.ProfilAnim
): Mob
	return {
		id = id,
		monde = monde,
		pvBase = pvBase,
		vitesse = vitesse,
		armure = armure,
		vies = vies,
		traits = traits,
		dpsContact = 4,
		anim = anim,
	}
end

return {
	mob("mob_space_meteorite", "space", 10, 8, 0, 2, {}, FLOTTE),
	mob("mob_space_comete", "space", 6, 13, 0, 1, { "rapide" }, FLOTTE),
	mob("mob_space_croiseur", "space", 15, 7, 0, 3, { "bouclier" }, FLOTTE),
	mob("mob_space_drone_furtif", "space", 8, 9, 0, 2, { "cache" }, FLOTTE),
	mob("mob_space_essaim_debris", "space", 10, 10, 0, 1, { "essaim" }, FLOTTE),
	mob("mob_space_chasseur", "space", 8, 10, 0, 2, { "volant" }, FLOTTE),
	mob("mob_space_vaisseau_mere", "space", 20, 6, 0, 3, { "regeneration" }, FLOTTE),
	mob("mob_space_sentinelle", "space", 20, 5, 3, 4, { "bouclier", "blinde" }, FLOTTE),

	mob("mob_earth_pillard", "earth", 10, 8, 0, 2, {}, MARCHE),
	mob("mob_earth_coureur", "earth", 6, 13, 0, 1, { "rapide" }, MARCHE),
	mob("mob_earth_rhino", "earth", 15, 6, 3, 3, { "blinde" }, MARCHE),
	mob("mob_earth_rodeur", "earth", 8, 9, 0, 2, { "cache" }, MARCHE),
	mob("mob_earth_scarabees", "earth", 10, 10, 0, 1, { "essaim" }, MARCHE),
	mob("mob_earth_vautour", "earth", 8, 10, 0, 2, { "volant" }, FLOTTE),
	mob("mob_earth_troll", "earth", 20, 6, 0, 3, { "regeneration" }, MARCHE),
	mob("mob_earth_ver", "earth", 12, 8, 0, 3, { "fouisseur" }, ONDULE),

	mob("mob_water_lanterne", "water", 10, 8, 0, 2, {}, ONDULE),
	mob("mob_water_barracuda", "water", 6, 13, 0, 1, { "rapide" }, ONDULE),
	mob("mob_water_tortue", "water", 15, 6, 3, 3, { "blinde" }, ONDULE),
	mob("mob_water_seiche", "water", 8, 9, 0, 2, { "cache" }, ONDULE),
	mob("mob_water_piranhas", "water", 10, 10, 0, 1, { "essaim" }, ONDULE),
	mob("mob_water_raie", "water", 8, 10, 0, 2, { "volant" }, ONDULE),
	mob("mob_water_hydre", "water", 20, 6, 0, 3, { "regeneration" }, ONDULE),
	mob("mob_water_anguille", "water", 12, 8, 0, 3, { "immerge" }, ONDULE),
} :: { Mob }
