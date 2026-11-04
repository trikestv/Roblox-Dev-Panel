--!strict
-- lancer : joue tous les tests Lune, code de sortie 1 si l'un échoue (ARCHITECTURE §11).
-- Depuis la racine du panel : lune run jeux/OrbitAbyssTD/tools/tests/lancer.luau
-- Un test est un script dont le nom commence par une minuscule ; une majuscule désigne un module qu'ils partagent.
local fs = require("@lune/fs")
local process = require("@lune/process")

local Aide = require("./Aide")

local RACINE = Aide.racine()
local TESTS = `{RACINE}/tools/tests`

local scripts: { string } = { `{TESTS}/purete.luau`, `{RACINE}/tools/valider_config.luau` }
for _, dossier in { "config", "noyau", "protocole", "serveur", "client" } do
	local chemin = `{TESTS}/{dossier}`
	if fs.isDir(chemin) then
		local noms = fs.readDir(chemin)
		table.sort(noms)
		for _, nom in noms do
			if string.match(nom, "^%l[%w_]*%.luau$") then
				table.insert(scripts, `{chemin}/{nom}`)
			end
		end
	end
end

local echecs = 0
for _, script in scripts do
	local court = string.sub(script, #RACINE + 2)
	local resultat = process.exec("lune", { "run", script })
	if resultat.ok then
		local derniere = string.match(resultat.stdout, "([^\n]+)\n*$") or ""
		print(`OK     {court} : {derniere}`)
	else
		echecs += 1
		print(`ÉCHEC  {court}, code {resultat.code}`)
		print(resultat.stdout)
		print(resultat.stderr)
	end
end

print(`{#scripts - echecs} tests réussis sur {#scripts}`)
process.exit(if echecs > 0 then 1 else 0)
