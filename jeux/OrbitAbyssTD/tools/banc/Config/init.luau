--!strict
-- Banc d'essai du schéma : assemble, indexe et gèle. Ne lance jamais Validation : c'est au point d'entrée de le faire.
local Types = require("@game/ReplicatedStorage/Noyau/Types")
local Gabarits = require("@self/Gabarits")
local Mobs = require("@self/Mobs")
local Boss = require("@self/Boss")
local Tours = require("@self/Tours")
local SousMaps = require("@self/SousMaps")
local P = require("@self/Petits")

local Config = {}

-- table.freeze lève une erreur sur une table déjà gelée : deux fiches qui partagent une sous-table la feraient échouer.
function Config.geler(valeur: any): any
	if type(valeur) == "table" and not table.isfrozen(valeur) then
		table.freeze(valeur)
		for _, enfant in valeur do
			Config.geler(enfant)
		end
	end
	return valeur
end

-- Copie modifiable : sert aux balayages du simulateur et aux tests de mutation.
function Config.copier(valeur: any, dejaVu: { [any]: any }?): any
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
		copie[cle] = Config.copier(enfant, vus)
	end
	return copie
end

local function indexer<T>(liste: { T }, id: (T) -> string): { [string]: T }
	local index: { [string]: T } = {}
	for _, entree in liste do
		index[id(entree)] = entree
	end
	return index
end

local function textes(): Types.Textes
	local cles: { [string]: string } = {}
	for _, t in Tours do
		for _, suffixe in { "nom", "desc", "perk", "ultime" } do
			cles[`{t.id}.{suffixe}`] = t.id
		end
	end
	for _, m in Mobs do
		cles[`{m.id}.nom`] = m.id
	end
	for _, b in Boss do
		cles[`{b.id}.nom`] = b.id
		for _, c in b.capacites do
			cles[`{c.id}.nom`] = c.id
		end
	end
	for _, s in SousMaps do
		cles[`{s.id}.nom`] = s.id
	end
	for _, m in P.Mondes do
		cles[`monde_{m.id}.nom`] = m.id
		cles[`monnaie_{m.monnaie}.nom`] = m.monnaie
	end
	return { langueSource = "fr", cles = cles }
end

function Config.construire(contenu: Types.NiveauContenu): Types.Config
	local tours = indexer(Tours, function(t: Types.Tour): string
		return t.id
	end)
	local mobs = indexer(Mobs, function(m: Types.Mob): string
		return m.id
	end)
	local boss = indexer(Boss, function(b: Types.Boss): string
		return b.id
	end)
	local sousMaps = indexer(SousMaps, function(s: Types.SousMap): string
		return s.id
	end)
	local cfg: Types.Config = {
		contenu = contenu,
		Mondes = P.Mondes,
		Raretes = P.Raretes,
		Traits = P.Traits,
		Gabarits = Gabarits,
		Ameliorations = P.Ameliorations,
		Tours = tours,
		Mobs = mobs,
		Boss = boss,
		Difficultes = P.Difficultes,
		SousMaps = sousMaps,
		Regles = P.Regles,
		Economie = P.Economie,
		Coop = P.Coop,
		Recompenses = P.Recompenses,
		Progression = P.Progression,
		Monetisation = P.Monetisation,
		Environnements = P.Environnements,
		Debug = P.Debug,
		Hub = P.Hub,
		Intentions = P.Intentions,
		Reseau = P.Reseau,
		Persistance = P.Persistance,
		Matchmaking = P.Matchmaking,
		Camera = P.Camera,
		Atlas = P.Atlas,
		DecksTest = P.DecksTest,
		Modeles = P.Modeles,
		VFX = P.VFX,
		Sons = P.Sons,
		Qualite = P.Qualite,
		Textes = textes(),
		IdsPublies = {},
		Invariants = P.Invariants,
	}
	return Config.geler(Config.copier(cfg))
end

return Config
