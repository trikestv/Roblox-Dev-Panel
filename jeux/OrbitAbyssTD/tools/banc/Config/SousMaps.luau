--!strict
-- Banc d'essai du schéma : 12 sous-maps avec un chemin abstrait commun (LAC-43). Le jeu aura un fichier par sous-map.
local Types = require("@game/ReplicatedStorage/Noyau/Types")
type SousMap = Types.SousMap
type Effet = Types.Effet

local AMBIANCE: Types.Ambiance = {
	heure = 14,
	accent = "#7B5CFF",
	atmosphere = {
		densite = 0.3,
		decalage = 0,
		couleur = "#7B5CFF",
		decroissance = "#29E3FF",
		eclat = 0,
		voile = 0,
	},
	bloom = { intensite = 0.4, taille = 24, seuil = 1.5 },
	correction = { luminosite = 0, contraste = 0.1, saturation = 0.1, teinte = "#FFFFFF" },
}

-- Serpentin de 316 studs dans une grille de 24 × 20 cellules.
local function serpentin(): { Types.Point }
	return {
		{ x = 12, z = 8 },
		{ x = 76, z = 8 },
		{ x = 76, z = 28 },
		{ x = 12, z = 28 },
		{ x = 12, z = 48 },
		{ x = 76, z = 48 },
		{ x = 76, z = 68 },
		{ x = 12, z = 68 },
	}
end

local function carte(
	id: string,
	monde: Types.MondeId,
	rang: number,
	difficulte: Types.DifficulteId,
	boss: string,
	traits: { Types.TraitId },
	mobsPoids: { Types.PoidsMob },
	miniBoss: string,
	deckContre: { Types.GabaritId },
	mecaniques: { Effet },
	zones: { Types.Zone }
): SousMap
	local vagues: { [string]: number } = { facile = 20, normal = 25, difficile = 30, cauchemar = 40 }
	return {
		id = id,
		monde = monde,
		rang = rang,
		difficulte = difficulte,
		boss = boss,
		chemin = { points = serpentin(), largeur = 8 },
		grille = { origine = { x = 0, z = 0 }, colonnes = 24, lignes = 20 },
		zones = zones,
		departJoueurs = { x = 4, z = 4 },
		traits = traits,
		vagues = {
			loi = { mode = "espacement", debutS = 2.5, finS = 0.6, declenchement = { type = "finDeVague" } },
			tranches = {
				{ de = 1, a = 3, poids = { mobsPoids[1] } },
				{ de = 4, a = vagues[difficulte], poids = mobsPoids },
			},
			speciales = {},
			partEssaimMax = 0.25,
			miniBoss = miniBoss,
		},
		mecaniques = mecaniques,
		deckContre = deckContre,
		ambiance = AMBIANCE,
		musique = "son_musique",
		sonAmbiance = "son_ambiance",
		decor = `decor_{id}`,
	}
end

local function p(mob: string, poids: number): Types.PoidsMob
	return { mob = mob, poids = poids }
end

local function courant(de: number, a: number, mult: number): Effet
	return { verbe = "courant", quand = "permanent", cible = "carte", valeurs = { mult = mult, de = de, a = a } }
end
local spirale: { Effet } = { courant(4, 6, 1.3), courant(6, 8, 1.3) }
local volcan: { Effet } = {
	{
		verbe = "coulee",
		quand = "debutVague",
		cible = "carte",
		valeurs = {
			zones = { "coulee_1", "coulee_2", "coulee_3" },
			periodeVagues = 5,
			vaguesActives = 2,
			preavisVagues = 1,
			vagueDepart = 5,
		},
	},
}
local coulees: { Types.Zone } = {
	{ id = "coulee_1", type = "lave", rect = { col = 0, lig = 0, nbCol = 3, nbLig = 1 } },
	{ id = "coulee_2", type = "lave", rect = { col = 21, lig = 0, nbCol = 3, nbLig = 1 } },
	{ id = "coulee_3", type = "lave", rect = { col = 0, lig = 19, nbCol = 3, nbLig = 1 } },
}
local fosse: { Effet } = {
	courant(2, 4, 1.3),
	courant(6, 7, 1.3),
	{ verbe = "assombrit", quand = "permanent", cible = "carte", valeurs = { mult = 0.8 } },
}

local M = {
	carte(
		"map_space_station",
		"space",
		1,
		"facile",
		"boss_space_foreuse",
		{ "rapide" },
		{ p("mob_space_meteorite", 8), p("mob_space_comete", 2) },
		"mob_space_meteorite",
		{ "starter", "controle", "etourdissement", "zone", "lourde" },
		{},
		{}
	),
	carte(
		"map_space_ceinture",
		"space",
		2,
		"normal",
		"boss_space_ver",
		{ "rapide", "essaim" },
		{ p("mob_space_meteorite", 6), p("mob_space_comete", 2), p("mob_space_essaim_debris", 2) },
		"mob_space_meteorite",
		{ "starter", "controle", "zone", "dot", "lourde" },
		{},
		{}
	),
	carte("map_space_nebuleuse", "space", 3, "difficile", "boss_space_spectre", { "cache", "bouclier", "rapide" }, {
		p("mob_space_meteorite", 5),
		p("mob_space_drone_furtif", 2),
		p("mob_space_croiseur", 2),
		p("mob_space_comete", 2),
	}, "mob_space_croiseur", { "starter", "sniper", "controle", "contre1", "dot" }, {}, {}),
	carte(
		"map_space_horizon",
		"space",
		4,
		"cauchemar",
		"boss_space_mangeur",
		{ "cache", "volant", "bouclier", "blinde" },
		{
			p("mob_space_meteorite", 6),
			p("mob_space_drone_furtif", 3),
			p("mob_space_chasseur", 3),
			p("mob_space_sentinelle", 2),
			p("mob_space_vaisseau_mere", 1),
		},
		"mob_space_sentinelle",
		{ "antiair", "sniper", "lourde", "contre1", "contre2" },
		spirale,
		{}
	),
	carte(
		"map_earth_prairie",
		"earth",
		1,
		"facile",
		"boss_earth_golem",
		{ "rapide" },
		{ p("mob_earth_pillard", 8), p("mob_earth_coureur", 2) },
		"mob_earth_pillard",
		{ "starter", "controle", "etourdissement", "zone", "lourde" },
		{},
		{}
	),
	carte(
		"map_earth_canyon",
		"earth",
		2,
		"normal",
		"boss_earth_scorpion",
		{ "essaim", "regeneration" },
		{ p("mob_earth_pillard", 6), p("mob_earth_scarabees", 2), p("mob_earth_troll", 2) },
		"mob_earth_troll",
		{ "starter", "zone", "dot", "lourde", "legendaire" },
		{},
		{}
	),
	carte("map_earth_ville", "earth", 3, "difficile", "boss_earth_tank", { "blinde", "cache", "volant" }, {
		p("mob_earth_pillard", 5),
		p("mob_earth_rhino", 2),
		p("mob_earth_rodeur", 2),
		p("mob_earth_vautour", 2),
	}, "mob_earth_rhino", { "antiair", "sniper", "lourde", "contre1", "dot" }, {}, {}),
	carte(
		"map_earth_volcan",
		"earth",
		4,
		"cauchemar",
		"boss_earth_titan",
		{ "blinde", "fouisseur", "volant", "cache" },
		{
			p("mob_earth_pillard", 4),
			p("mob_earth_rhino", 2),
			p("mob_earth_ver", 2),
			p("mob_earth_vautour", 2),
			p("mob_earth_rodeur", 2),
		},
		"mob_earth_rhino",
		{ "antiair", "sniper", "lourde", "contre1", "contre2" },
		volcan,
		coulees
	),
	carte(
		"map_water_lagon",
		"water",
		1,
		"facile",
		"boss_water_crabe",
		{ "rapide" },
		{ p("mob_water_lanterne", 8), p("mob_water_barracuda", 2) },
		"mob_water_lanterne",
		{ "starter", "controle", "etourdissement", "zone", "lourde" },
		{},
		{}
	),
	carte(
		"map_water_recif",
		"water",
		2,
		"normal",
		"boss_water_requin",
		{ "essaim", "volant" },
		{ p("mob_water_lanterne", 6), p("mob_water_piranhas", 2), p("mob_water_raie", 2) },
		"mob_water_lanterne",
		{ "antiair", "zone", "dot", "lourde", "starter" },
		{},
		{}
	),
	carte("map_water_epave", "water", 3, "difficile", "boss_water_kraken", { "immerge", "blinde", "cache" }, {
		p("mob_water_lanterne", 5),
		p("mob_water_anguille", 2),
		p("mob_water_tortue", 2),
		p("mob_water_seiche", 2),
	}, "mob_water_tortue", { "starter", "controle", "contre1", "lourde", "sniper" }, {}, {}),
	carte(
		"map_water_fosse",
		"water",
		4,
		"cauchemar",
		"boss_water_leviathan",
		{ "immerge", "cache", "volant", "regeneration" },
		{
			p("mob_water_lanterne", 4),
			p("mob_water_anguille", 2),
			p("mob_water_seiche", 2),
			p("mob_water_raie", 2),
			p("mob_water_hydre", 2),
		},
		"mob_water_hydre",
		{ "antiair", "sniper", "contre1", "lourde", "legendaire" },
		fosse,
		{}
	),
}

return M
