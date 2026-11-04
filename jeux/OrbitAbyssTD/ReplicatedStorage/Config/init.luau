--!strict
-- Config : assemble, gèle, copie. Ne valide rien au require : Main appelle Validation.verifier après Recus.Installer (MON-4).
-- Pur, lisible par les clients, donc sans secret. Le noyau ne le requiert jamais : l'hôte lui passe une Resolue.
local Types = require("./Noyau/Types")

local Ameliorations = require("@self/Ameliorations")
local Boss = require("@self/Boss")
local Coop = require("@self/Coop")
local Debug = require("@self/Debug")
local Difficultes = require("@self/Difficultes")
local Economie = require("@self/Economie")
local Environnements = require("@self/Environnements")
local Gabarits = require("@self/Gabarits")
local Intentions = require("@self/Intentions")
local Invariants = require("@self/Invariants")
local Mobs = require("@self/Mobs")
local Mondes = require("@self/Mondes")
local Progression = require("@self/Progression")
local Raretes = require("@self/Raretes")
local Recompenses = require("@self/Recompenses")
local Regles = require("@self/Regles")
local Reseau = require("@self/Reseau")
local SousMaps = require("@self/SousMaps")
local Tours = require("@self/Tours")
local Traits = require("@self/Traits")

export type Module = Types.Config & {
	copier: (valeur: any) -> any,
	geler: (valeur: any) -> any,
}

-- table.freeze lève une erreur sur une table déjà gelée, et des fiches partagent des sous-tables : d'où isfrozen.
local function geler(valeur: any): any
	if type(valeur) == "table" and not table.isfrozen(valeur) then
		table.freeze(valeur)
		for _, enfant in valeur do
			geler(enfant)
		end
	end
	return valeur
end

-- Copie modifiable : balayages du simulateur et tests de mutation. Les tables partagées le restent.
local function copier(valeur: any, dejaVu: { [any]: any }?): any
	if type(valeur) ~= "table" then
		return valeur
	end
	local vus: { [any]: any } = dejaVu or {}
	if vus[valeur] then
		return vus[valeur]
	end
	local copie = {}
	vus[valeur] = copie
	for cle, enfant in valeur do
		copie[cle] = copier(enfant, vus)
	end
	return copie
end

-- Deux entrées de même id : la seconde garde une clé fausse, que A2 refuse. Rien n'est perdu en silence.
local function indexer<T>(listes: { { T } }): { [string]: T }
	local index: { [string]: T } = {}
	for _, liste in listes do
		for _, entree in liste do
			local id: string = (entree :: any).id
			index[if index[id] == nil then id else `{id}#doublon`] = entree
		end
	end
	return index
end

-- Modules à venir (SCHEMA_CONFIGS §1) : un bouchon vide à leur clé. Le type reste complet, Validation signale chaque bouchon
-- par un avertissement S0, et le contrôle de la section s'active avec le module.
local function bouchon(): any
	return {}
end

local donnees: Types.Config = {
	contenu = "prototype",
	Mondes = Mondes,
	Raretes = Raretes,
	Traits = Traits,
	Gabarits = Gabarits,
	Ameliorations = Ameliorations,
	Tours = indexer(Tours),
	Mobs = indexer(Mobs),
	Boss = indexer(Boss),
	Difficultes = Difficultes,
	SousMaps = indexer({ SousMaps }),
	Regles = Regles,
	Economie = Economie,
	Coop = Coop,
	Recompenses = Recompenses,
	Progression = Progression,
	Environnements = Environnements,
	Debug = Debug,
	Intentions = Intentions,
	Reseau = Reseau,
	Invariants = Invariants,
	Camera = bouchon(), -- étape 4
	Qualite = bouchon(), -- étape 5
	Textes = bouchon(), -- étape 5
	Sons = bouchon(), -- étape 6a
	VFX = bouchon(), -- étape 6a
	DecksTest = bouchon(), -- étape 6b
	Atlas = bouchon(), -- étape 7
	Modeles = bouchon(), -- étape 7
	IdsPublies = bouchon(), -- étape 8a
	Persistance = bouchon(), -- étape 8a
	Hub = bouchon(), -- étape 8b
	Monetisation = bouchon(), -- étape 8c
	Matchmaking = bouchon(), -- étape 9b
}

local module: any = donnees
module.copier = copier
module.geler = geler

return geler(module) :: Module
