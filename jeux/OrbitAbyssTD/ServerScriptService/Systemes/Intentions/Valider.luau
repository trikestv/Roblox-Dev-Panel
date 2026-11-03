--!strict
-- Valider : le pipeline commun des intentions, pur, testé sous Lune (ARCHITECTURE §6, MON-11, LAC-42).
-- Tout ce qui vient d'un client est hostile : type, nombre fini, bornes en forme positive, entier, UTF-8, puis résolution.
-- Le résultat ne contient que des nombres vérifiés et des chaînes de la config, jamais une chaîne ou une table du client.
local Types = require("@game/ReplicatedStorage/Noyau/Types")

export type Sections = { [string]: { [string]: any } } -- ce qu'un argument id peut désigner, par nom de section
export type Contexte = { intentions: Types.ConfigIntentions, sections: Sections, mode: Types.ModePlace }
export type Raison = "idRequete" | "nom" | "mode" | "arite" | "argument"

local ID_REQUETE_MAX = 65535 -- writeu16 de l'op REFUS

local Valider = {}

local function fini(x: number): boolean
	return x == x and x ~= math.huge and x ~= -math.huge
end

function Valider.entier(x: unknown, min: number, max: number): boolean
	if type(x) ~= "number" or not fini(x) or not (x >= min and x <= max) then
		return false
	end
	return x % 1 == 0
end

function Valider.chaine(x: unknown, max: number): boolean
	return type(x) == "string" and #x <= max and utf8.len(x) ~= nil
end

local function resoudreId(contexte: Contexte, section: string, x: unknown): string?
	local entrees = contexte.sections[section]
	if entrees == nil or not Valider.chaine(x, contexte.intentions.chaineMax) then
		return nil
	end
	local entree = entrees[x :: string]
	return if entree then entree.id else nil
end

-- Le compte s'arrête au premier élément de trop. Puis 1..taille doivent être tous valides : ni trou, ni clé en plus.
local function resoudreListe(contexte: Contexte, section: string, max: number, x: unknown): { string }?
	if type(x) ~= "table" then
		return nil
	end
	local liste = x :: { [any]: unknown }
	local taille = 0
	for _ in liste do
		taille += 1
		if taille > max then
			return nil
		end
	end
	local ids: { string } = table.create(taille)
	for i = 1, taille do
		local id = resoudreId(contexte, section, liste[i])
		if id == nil then
			return nil
		end
		ids[i] = id
	end
	return ids
end

-- Renvoie (valide, valeur sûre).
local function resoudre(contexte: Contexte, arg: Types.ArgIntention, x: unknown): (boolean, any)
	if arg.type == "entier" then
		return Valider.entier(x, arg.min, arg.max), x
	elseif arg.type == "enum" then
		local rang = if type(x) == "string" then table.find(arg.valeurs, x) else nil
		return rang ~= nil, if rang then arg.valeurs[rang] else nil
	elseif arg.type == "id" then
		local id = resoudreId(contexte, arg.section, x)
		return id ~= nil, id
	elseif arg.type == "liste" then
		local ids = resoudreListe(contexte, arg.id, arg.max, x)
		return ids ~= nil, ids
	end
	if x == nil then
		return true, nil
	end
	return resoudre(contexte, arg.arg, x)
end

-- Sections d'ids d'une config. Monetisation mêle produits et passes : DemanderInvite ne dit pas lequel des deux il vise.
function Valider.sections(cfg: Types.Config): Sections
	local produits: { [string]: any } = cfg.Monetisation.produits or {} -- bouchon jusqu'à l'étape 8c
	local passes: { [string]: any } = cfg.Monetisation.passes or {}
	local monetisation = table.clone(produits)
	for id, passe in passes do
		monetisation[id] = passe
	end
	return { Tours = cfg.Tours, Mondes = cfg.Mondes, SousMaps = cfg.SousMaps, Monetisation = monetisation }
end

-- idRequete suit la commande jusqu'à l'op REFUS, nom désigne le seau : tous deux passent avant le seau par intention.
function Valider.entete(contexte: Contexte, nom: unknown, idRequete: unknown): (Types.SchemaIntention?, Raison?)
	if not Valider.entier(idRequete, 0, ID_REQUETE_MAX) then
		return nil, "idRequete"
	end
	if not Valider.chaine(nom, contexte.intentions.chaineMax) then
		return nil, "nom"
	end
	local schema = contexte.intentions.schemas[nom :: string]
	if schema == nil then
		return nil, "nom"
	end
	return schema, nil
end

-- Mode, arité, arguments. L'arité passe avant toute copie ; un argument obligatoire absent échoue à sa résolution.
function Valider.corps(contexte: Contexte, schema: Types.SchemaIntention, ...: unknown): ({ any }?, Raison?)
	if schema.mode ~= "tous" and schema.mode ~= contexte.mode then
		return nil, "mode"
	end
	local attendus = schema.args
	if select("#", ...) > #attendus then
		return nil, "arite"
	end
	local recus = { ... }
	local valeurs: { any } = table.create(#attendus)
	for i, arg in attendus do
		local valide, valeur = resoudre(contexte, arg, recus[i])
		if not valide then
			return nil, "argument"
		end
		valeurs[i] = valeur
	end
	return valeurs, nil
end

return Valider
