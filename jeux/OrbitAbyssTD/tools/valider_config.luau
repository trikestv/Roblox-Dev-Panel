--!strict
-- valider_config : Validation sous Lune, code de sortie 1 si erreur (SCHEMA_CONFIGS §7).
-- Depuis la racine du panel : lune run jeux/OrbitAbyssTD/tools/valider_config.luau
local process = require("@lune/process")

local Config = require("@game/ReplicatedStorage/Config")
local Validation = require("@game/ReplicatedStorage/Config/Validation")

local rapport = Validation.verifier(Config)

print(`contenu {Config.contenu} : {#rapport.erreurs} erreur(s), {#rapport.avertissements} avertissement(s)`)
for _, message in rapport.erreurs do
	print(`  ERREUR {message}`)
end

-- Les cardinalités d'un prototype se comptent par dizaines : un total par code, le premier message en exemple.
local totaux: { [string]: number } = {}
local exemples: { [string]: string } = {}
local codes: { string } = {}
for _, message in rapport.avertissements do
	local code = string.match(message, "^%S+") or "?"
	if not totaux[code] then
		table.insert(codes, code)
		exemples[code] = message
	end
	totaux[code] = (totaux[code] or 0) + 1
end
table.sort(codes)
for _, code in codes do
	print(`  alerte {code} × {totaux[code]}, par exemple : {exemples[code]}`)
end

process.exit(if #rapport.erreurs > 0 then 1 else 0)
