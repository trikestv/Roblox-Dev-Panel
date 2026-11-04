--!strict
-- Station Orbitale : sous-map 1 de l'Espace, Facile. Géométrie, vagues, ambiance et mécaniques tiennent dans cette entrée.
-- Chemin abstrait du banc, un serpentin de 316 studs, soit 39,5 s de transit à 8 studs/s (LAC-30). Le décor suivra à l'étape 7.
local Types = require("../../Noyau/Types")

local Station: Types.SousMap = {
	id = "map_space_station",
	monde = "space",
	rang = 1,
	difficulte = "facile",
	boss = "boss_space_foreuse",
	chemin = {
		largeur = 8,
		points = {
			{ x = 12, z = 8 },
			{ x = 76, z = 8 },
			{ x = 76, z = 28 },
			{ x = 12, z = 28 },
			{ x = 12, z = 48 },
			{ x = 76, z = 48 },
			{ x = 76, z = 68 },
			{ x = 12, z = 68 },
		},
	},
	grille = { origine = { x = 0, z = 0 }, colonnes = 24, lignes = 20 },
	zones = {},
	departJoueurs = { x = 4, z = 4 },
	traits = { "rapide" },
	vagues = {
		loi = { mode = "espacement", debutS = 2.5, finS = 0.6, declenchement = { type = "finDeVague" } },
		tranches = {
			{ de = 1, a = 3, poids = { { mob = "mob_space_meteorite", poids = 1 } } }, -- tutoriel : sans trait
			{
				de = 4,
				a = 20,
				poids = { { mob = "mob_space_meteorite", poids = 8 }, { mob = "mob_space_comete", poids = 2 } },
			},
		},
		speciales = {},
		partEssaimMax = 0.25,
		miniBoss = "mob_space_meteorite", -- le mob le plus lourd du pool (LAC-08)
	},
	mecaniques = {},
	deckContre = { "starter", "controle", "etourdissement", "zone", "lourde" },
	ambiance = {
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
	},
	musique = "son_musique_station",
	sonAmbiance = "son_ambiance_station",
	decor = "decor_map_space_station",
}

return Station
