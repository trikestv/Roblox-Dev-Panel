--!strict
-- Aide : le peu que partagent les tests. Un test est un script Lune : code de sortie 0 s'il passe, 1 sinon.
local process = require("@lune/process")

local Aide = {}

export type Test = {
	verifier: (condition: boolean, message: string) -> (),
	fin: () -> (),
}

-- Racine du jeu, quel que soit le dossier d'où Lune est lancé.
function Aide.racine(): string
	local script = string.gsub(debug.info(1, "s"), "\\", "/")
	return (string.gsub(script, "/tools/tests/Aide$", ""))
end

function Aide.test(nom: string): Test
	local total, echecs = 0, 0
	return {
		verifier = function(condition: boolean, message: string)
			total += 1
			if not condition then
				echecs += 1
				print(`  ÉCHEC {message}`)
			end
		end,
		fin = function()
			print(`{nom} : {total - echecs} contrôles réussis sur {total}`)
			process.exit(if echecs > 0 then 1 else 0)
		end,
	}
end

-- Égalité profonde. tolerance : écart permis sur un nombre, pour une abscisse quantifiée.
function Aide.egaux(a: any, b: any, tolerance: number?): boolean
	if type(a) ~= "table" or type(b) ~= "table" then
		if tolerance and type(a) == "number" and type(b) == "number" then
			return math.abs(a - b) <= tolerance
		end
		return a == b
	end
	for cle, valeur in a do
		if not Aide.egaux(valeur, b[cle], tolerance) then
			return false
		end
	end
	for cle in b do
		if a[cle] == nil then
			return false
		end
	end
	return true
end

-- Vrai si le rapport contient une erreur de ce code.
function Aide.aErreur(rapport: { erreurs: { string } }, code: string): boolean
	for _, message in rapport.erreurs do
		if string.sub(message, 1, #code + 1) == `{code} ` then
			return true
		end
	end
	return false
end

return Aide
