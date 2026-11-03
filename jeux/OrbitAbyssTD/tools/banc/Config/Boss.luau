--!strict
-- Banc d'essai du schéma : 12 boss, 24 capacités LAC-10, seuils de PV à la place des intervalles (verdict LAC-10).
local Types = require("@game/ReplicatedStorage/Noyau/Types")
type Effet = Types.Effet
type Capacite = Types.Capacite

local ANIM: Types.ProfilAnim = { repos = "flotte", amplitude = 0.5, periodeS = 3, recul = 0 }
local T3 = { 0.75, 0.5, 0.25 }

local function capacite(id: string, seuils: { number }, effet: Effet): Capacite
	(effet :: any).seuils = seuils
	return { id = id, effets = { effet }, vfx = "vfx_capacite", son = "son_capacite" }
end
local function invoque(mob: string, n: number): Effet
	return {
		verbe = "invoque",
		quand = "seuilPV",
		cible = "soi",
		valeurs = { mob = mob, n = n, maxVivants = 40 },
	}
end
local function accelere(pct: number, duree: number): Effet
	return { verbe = "accelere", quand = "seuilPV", cible = "soi", valeurs = { pct = pct, duree = duree } }
end
local function bouclier(pct: number): Effet
	return { verbe = "bouclierPV", quand = "seuilPV", cible = "soi", valeurs = { pct = pct } }
end
local function desactive(n: number): Effet
	return { verbe = "desactive", quand = "seuilPV", cible = "tours", valeurs = { n = n, duree = 5, rayon = 30 } }
end
local function plonge(duree: number): Effet
	return { verbe = "gagneTrait", quand = "seuilPV", cible = "soi", valeurs = { trait = "immerge", duree = duree } }
end
local function furtif(duree: number): Effet
	return { verbe = "gagneTrait", quand = "seuilPV", cible = "soi", valeurs = { trait = "cache", duree = duree } }
end

local function boss(id: string, monde: Types.MondeId, armure: number, a: Capacite, b: Capacite): Types.Boss
	return {
		id = id,
		monde = monde,
		pvBase = 10,
		multPV = 6,
		vitesse = 4,
		armure = armure,
		viesSiFuite = 100,
		dpsContact = 40,
		couleur = "#FF2D2D",
		traits = {},
		capacites = { a, b },
		cinematique = { dureeS = 3, passableSolo = true },
		anim = ANIM,
	}
end

return {
	boss(
		"boss_space_foreuse",
		"space",
		0,
		capacite("cap_foreuse_a", { 0.5 }, accelere(0.4, 4)),
		capacite("cap_foreuse_b", { 0.75, 0.25 }, invoque("mob_space_meteorite", 4))
	),
	boss(
		"boss_space_ver",
		"space",
		1,
		capacite("cap_ver_a", T3, plonge(2)),
		capacite("cap_ver_b", { 0.5 }, invoque("mob_space_essaim_debris", 6))
	),
	boss(
		"boss_space_spectre",
		"space",
		0,
		capacite("cap_spectre_a", T3, furtif(3)),
		capacite("cap_spectre_b", T3, desactive(1))
	),
	boss(
		"boss_space_mangeur",
		"space",
		0,
		capacite("cap_mangeur_a", { 0.5 }, bouclier(0.15)),
		capacite("cap_mangeur_b", { 0.75, 0.25 }, invoque("mob_space_sentinelle", 3))
	),
	boss(
		"boss_earth_golem",
		"earth",
		0,
		capacite("cap_golem_a", { 0.5 }, bouclier(0.10)),
		capacite("cap_golem_b", { 0.25 }, invoque("mob_earth_pillard", 4))
	),
	boss(
		"boss_earth_scorpion",
		"earth",
		1,
		capacite("cap_scorpion_a", T3, desactive(1)),
		capacite("cap_scorpion_b", { 0.5 }, accelere(0.3, 4))
	),
	boss(
		"boss_earth_tank",
		"earth",
		6,
		capacite("cap_tank_a", { 0.5 }, bouclier(0.15)),
		capacite("cap_tank_b", { 0.75 }, invoque("mob_earth_rhino", 3))
	),
	boss(
		"boss_earth_titan",
		"earth",
		0,
		capacite("cap_titan_magma_a", T3, desactive(3)),
		capacite("cap_titan_magma_b", { 0.5 }, bouclier(0.15))
	),
	boss(
		"boss_water_crabe",
		"water",
		0,
		capacite("cap_crabe_a", { 0.5 }, bouclier(0.10)),
		capacite("cap_crabe_b", { 0.25 }, accelere(0.3, 4))
	),
	boss(
		"boss_water_requin",
		"water",
		1,
		capacite("cap_requin_a", T3, accelere(0.4, 4)),
		capacite("cap_requin_b", { 0.5 }, invoque("mob_water_piranhas", 6))
	),
	boss(
		"boss_water_kraken",
		"water",
		0,
		capacite("cap_kraken_fantome_a", T3, plonge(2)),
		capacite("cap_kraken_fantome_b", { 0.5 }, desactive(2))
	),
	boss(
		"boss_water_leviathan",
		"water",
		0,
		capacite("cap_leviathan_a", { 0.75, 0.25 }, invoque("mob_water_anguille", 3)),
		capacite("cap_leviathan_b", { 0.5 }, accelere(0.5, 5))
	),
} :: { Types.Boss }
