--!strict
-- Intentions : schémas et seaux des 22 intentions (ARCHITECTURE §6, MON-11, LAC-42). Lu par Systemes/Intentions.
-- Jamais de kick : un dépassement est ignoré et compté. La chaîne d'un client n'est jamais copiée : "id" la résout vers Config.
local Types = require("../Noyau/Types")

-- Seaux par intention : rafale, jetons par seconde.
local PLACER: Types.Seau = { rafale = 5, parS = 2 }
local AMELIORER: Types.Seau = { rafale = 10, parS = 5 }
local CAPACITE: Types.Seau = { rafale = 2, parS = 1 }
local ACTION: Types.Seau = { rafale = 2, parS = 0.5 }
local ACHETER: Types.Seau = { rafale = 3, parS = 1 }
local INVITE: Types.Seau = { rafale = 2, parS = 0.2 }
local DECK: Types.Seau = { rafale = 3, parS = 0.5 }

-- Arguments communs.
local TID: Types.ArgIntention = { type = "entier", min = 1, max = 65535 }
local CELLULE: Types.ArgIntention = { type = "entier", min = 0, max = 255 }
local TOUR: Types.ArgIntention = { type = "id", section = "Tours" }
local MONDE: Types.ArgIntention = { type = "id", section = "Mondes" }
local MAP: Types.ArgIntention = { type = "id", section = "SousMaps" }
local PRESET: Types.ArgIntention = { type = "entier", min = 1, max = 6 } -- 3 presets, 3 de plus avec Decks+

local Intentions: Types.ConfigIntentions = {
	seauPartie = { rafale = 20, parS = 10 },
	seauHub = { rafale = 6, parS = 2 },
	chaineMax = 32,
	schemas = {
		Arrivee = { mode = "partie", seau = ACTION, args = {} },
		Placer = {
			mode = "partie",
			seau = PLACER,
			args = { { type = "entier", min = 1, max = 5 }, CELLULE, CELLULE },
		},
		Ameliorer = { mode = "partie", seau = AMELIORER, args = { TID } },
		Vendre = { mode = "partie", seau = PLACER, args = { TID } },
		Cibler = {
			mode = "partie",
			seau = AMELIORER,
			args = { TID, { type = "enum", valeurs = { "premier", "dernier", "plusFort", "plusProche" } } },
		},
		Capacite = {
			mode = "partie",
			seau = CAPACITE,
			args = { TID, { type = "optionnel", arg = CELLULE }, { type = "optionnel", arg = CELLULE } },
		},
		DemanderVitesse = { mode = "partie", seau = ACTION, args = { { type = "entier", min = 1, max = 3 } } },
		Pret = { mode = "partie", seau = ACTION, args = {} },
		PasserCinematique = { mode = "partie", seau = ACTION, args = {} },
		Abandonner = { mode = "partie", seau = ACTION, args = {} },
		RetourHub = { mode = "partie", seau = ACTION, args = {} },
		EtapeTutoriel = {
			mode = "partie",
			seau = ACTION,
			args = { { type = "enum", valeurs = { "suivant", "passer" } } },
		},
		ChoisirDeck = { mode = "hub", seau = DECK, args = { MONDE, PRESET } },
		SauverDeck = {
			mode = "hub",
			seau = DECK,
			args = { MONDE, PRESET, { type = "liste", id = "Tours", max = 5 } },
		},
		AcheterPieces = { mode = "hub", seau = ACHETER, args = { TOUR } },
		RecupererRapide = { mode = "hub", seau = ACHETER, args = { MONDE } },
		UtiliserBon = { mode = "hub", seau = ACHETER, args = { TOUR } },
		DemanderInvite = { mode = "tous", seau = INVITE, args = { { type = "id", section = "Monetisation" } } },
		EntrerFile = { mode = "hub", seau = ACTION, args = { MAP } },
		QuitterFile = { mode = "hub", seau = ACTION, args = {} },
		JouerSolo = { mode = "hub", seau = ACTION, args = { MAP } },
		Reglages = {
			mode = "tous",
			seau = ACTION,
			args = {
				{ type = "entier", min = 0, max = 100 },
				{ type = "entier", min = 0, max = 100 },
				{ type = "enum", valeurs = { "auto", "haut", "moyen", "bas" } },
				{ type = "enum", valeurs = { "orbitale", "avatar" } },
			},
		},
	},
}

return Intentions
