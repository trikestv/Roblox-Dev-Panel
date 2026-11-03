--!strict
-- negatif : preuve de bout en bout. Sur une copie jetable du jeu, valider_config rend 0 sur la config saine, 1 sur une config
-- fausse. Seule la copie est modifiée : un fichier faux dans ReplicatedStorage partirait aussitôt vers Studio par Script Sync.
local fs = require("@lune/fs")
local process = require("@lune/process")

local Aide = require("../Aide")

local t = Aide.test("config fausse refusée")
local RACINE = Aide.racine()
local TEMP = `{process.env.TEMP or process.env.TMPDIR or "/tmp"}/orbitabysstd_negatif_{os.time()}`

local function preparer()
	if fs.isDir(TEMP) then
		fs.removeDir(TEMP)
	end
	fs.writeDir(`{TEMP}/ReplicatedStorage`)
	fs.writeDir(`{TEMP}/tools`)
	fs.copy(`{RACINE}/ReplicatedStorage/Config`, `{TEMP}/ReplicatedStorage/Config`)
	fs.copy(`{RACINE}/ReplicatedStorage/Noyau`, `{TEMP}/ReplicatedStorage/Noyau`)
	fs.copy(`{RACINE}/.luaurc`, `{TEMP}/.luaurc`)
	fs.copy(`{RACINE}/tools/valider_config.luau`, `{TEMP}/tools/valider_config.luau`)
end

local function valider(): (number, string)
	local r = process.exec("lune", { "run", `{TEMP}/tools/valider_config.luau` })
	return r.code, r.stdout .. r.stderr
end

-- Remplace la première occurrence, en texte brut. Une faute qui ne s'applique pas ne prouverait rien.
local function fausser(fichier: string, avant: string, apres: string)
	local chemin = `{TEMP}/ReplicatedStorage/Config/{fichier}`
	local texte = fs.readFile(chemin)
	local debut, fin = string.find(texte, avant, 1, true)
	t.verifier(debut ~= nil, `{fichier} : « {avant} » introuvable`)
	if debut and fin then
		fs.writeFile(chemin, string.sub(texte, 1, debut - 1) .. apres .. string.sub(texte, fin + 1))
	end
end

local FAUTES: { { string } } = {
	-- fichier, texte d'origine, texte faux, code attendu dans la sortie
	{ "SousMaps/map_space_station.luau", "mob_space_comete", "mob_space_absent", "G2" },
	{ "Mobs/Espace.luau", "pvBase = 10", "pvBase = 0 / 0", "A5" },
	{ "Tours/Espace.luau", "tour_space_lance_nova", "tour_space_drone_laser", "A2" },
	{ "Gabarits.luau", 'rarete = "commune"', 'rarete = "rare"', "B5" },
	{ "Economie.luau", "toursMaxParJoueur = 20", "toursMaxParJoueur = 30", "C8" },
	{ "Regles.luau", "pasGrille = 4", "pasGrille = ", "" }, -- ne compile plus : le require lève
}

local ok, erreur = pcall(function()
	preparer()
	local code, sortie = valider()
	t.verifier(code == 0, `copie saine refusée, code {code} : {sortie}`)
	for _, faute in FAUTES do
		preparer()
		fausser(faute[1], faute[2], faute[3])
		code, sortie = valider()
		t.verifier(code == 1, `{faute[1]} : code {code} sur une config fausse, 1 attendu : {sortie}`)
		t.verifier(string.find(sortie, faute[4], 1, true) ~= nil, `{faute[1]} : {faute[4]} absent : {sortie}`)
	end
end)
t.verifier(ok, `test interrompu : {erreur}`)

if fs.isDir(TEMP) then
	fs.removeDir(TEMP)
end

t.fin()
