--!strict
-- purete : le noyau et la config restent purs, le noyau reste déterministe (ARCHITECTURE §4.1, §4.5, SCHEMA_CONFIGS §7).
-- Lit le code jeton par jeton : commentaires et chaînes ne comptent pas, un champ nommé tick non plus.
local fs = require("@lune/fs")

local Aide = require("./Aide")

type Jeton = { genre: "nom" | "chaine" | "signe", texte: string, ligne: number }
-- noyau : déterminisme et require limités à son dossier. prefixes : les seuls alias permis, pour un module pur écrit en @game.
type Regles = { noyau: boolean, prefixes: { string }? }

local function ensemble(liste: { string }): { [string]: boolean }
	local e: { [string]: boolean } = {}
	for _, v in liste do
		e[v] = true
	end
	return e
end

-- Tout ce qui lit le moteur, le temps ou le hasard global.
local INTERDITS = ensemble({
	"game",
	"workspace",
	"script",
	"plugin",
	"shared",
	"_G",
	"getfenv",
	"setfenv",
	"task",
	"wait",
	"delay",
	"spawn",
	"tick",
	"time",
	"elapsedTime",
	"os",
	"DateTime",
	"Random",
	"Instance",
	"Enum",
	"Vector2",
	"Vector3",
	"CFrame",
	"Color3",
	"UDim",
	"UDim2",
	"BrickColor",
	"TweenInfo",
	"NumberRange",
	"NumberSequence",
	"ColorSequence",
})

local function jetons(source: string): { Jeton }
	local liste: { Jeton } = {}
	local i, ligne, n = 1, 1, #source

	local function ajouter(genre: "nom" | "chaine" | "signe", texte: string)
		table.insert(liste, { genre = genre, texte = texte, ligne = ligne })
	end
	local function compterLignes(texte: string)
		local _, retours = string.gsub(texte, "\n", "")
		ligne += retours
	end
	-- p pointe sur un crochet ouvrant : renvoie la fin d'une chaîne ou d'un commentaire long, sinon nil.
	local function finLongue(p: number): number?
		local egaux = string.match(source, "^%[(=*)%[", p)
		if not egaux then
			return nil
		end
		local _, fin = string.find(source, `]{egaux}]`, p, true)
		return fin or n
	end

	local lire: (interpolation: boolean) -> ()
	lire = function(interpolation: boolean)
		local accolades = 0
		while i <= n do
			local c = string.sub(source, i, i)
			if c == "\n" then
				ligne += 1
				i += 1
			elseif string.match(c, "%s") then
				i += 1
			elseif string.sub(source, i, i + 1) == "--" then
				local fin = finLongue(i + 2)
				if fin then
					compterLignes(string.sub(source, i, fin))
					i = fin + 1
				else
					i = string.find(source, "\n", i, true) or n + 1
				end
			elseif c == "[" and finLongue(i) then
				local fin = finLongue(i) :: number
				ajouter("chaine", "")
				compterLignes(string.sub(source, i, fin))
				i = fin + 1
			elseif c == '"' or c == "'" then
				local j = i + 1
				while j <= n and string.sub(source, j, j) ~= c do
					j += if string.sub(source, j, j) == "\\" then 2 else 1
				end
				ajouter("chaine", string.sub(source, i + 1, j - 1))
				compterLignes(string.sub(source, i, j))
				i = j + 1
			elseif c == "`" then
				i += 1
				ajouter("chaine", "")
				while i <= n do
					local d = string.sub(source, i, i)
					if d == "`" then
						i += 1
						break
					elseif d == "\\" then
						i += 2
					elseif d == "{" then
						i += 1
						lire(true) -- une expression interpolée est du code
					else
						ligne += if d == "\n" then 1 else 0
						i += 1
					end
				end
			elseif string.match(c, "[%a_]") then
				local mot = string.match(source, "^[%w_]+", i) :: string
				ajouter("nom", mot)
				i += #mot
			elseif string.match(c, "%d") then
				i += #(string.match(source, "^[%w_%.]+", i) :: string)
			elseif string.sub(source, i, i + 1) == ".." then
				ajouter("signe", "..")
				i += if string.sub(source, i + 2, i + 2) == "." then 3 else 2
			else
				if interpolation and c == "{" then
					accolades += 1
				elseif interpolation and c == "}" then
					if accolades == 0 then
						i += 1
						return
					end
					accolades -= 1
				end
				ajouter("signe", c)
				i += 1
			end
		end
	end
	lire(false)
	return liste
end

-- Clé de table ou champ de type, variable locale : tick = 1, tick: number. Pas un appel de méthode comme game:X().
local function estCle(liste: { Jeton }, i: number): boolean
	local suivant = liste[i + 1]
	if not suivant or suivant.genre ~= "signe" then
		return false
	end
	if suivant.texte == "=" then
		local apres = liste[i + 2]
		return not (apres and apres.texte == "=")
	end
	if suivant.texte == ":" then
		local apres = liste[i + 3]
		return not (apres and (apres.texte == "(" or apres.texte == "{" or apres.genre == "chaine"))
	end
	return false
end

-- Stats.clesTriees est la seule exception à la règle des boucles : ses lignes sont vidées, leur numéro reste juste.
local function sansClesTriees(source: string): string
	local debut = string.find(source, "\nfunction Stats.clesTriees", 1, true)
	local fin = debut and string.find(source, "\nend\n", debut, true)
	if not debut or not fin then
		return source
	end
	local retours = string.gsub(string.sub(source, debut, fin + 4), "[^\n]", "")
	return string.sub(source, 1, debut - 1) .. retours .. string.sub(source, fin + 5)
end

local function aliasPermis(chemin: string, regles: Regles): boolean
	local prefixes: { string } = regles.prefixes or {}
	for _, prefixe in prefixes do
		if string.sub(chemin, 1, #prefixe) == prefixe then
			return true
		end
	end
	return false
end

local function analyser(source: string, regles: Regles): { string }
	local fautes: { string } = {}
	local liste = jetons(sansClesTriees(source))
	local function faute(j: Jeton, message: string)
		table.insert(fautes, `ligne {j.ligne} : {message}`)
	end
	for i, j in liste do
		if j.genre == "nom" then
			local prec = liste[i - 1]
			local champ = prec ~= nil and prec.genre == "signe" and (prec.texte == "." or prec.texte == ":")
			if INTERDITS[j.texte] and not champ and not estCle(liste, i) then
				faute(j, `identifiant interdit {j.texte}`)
			end
			if champ and (j.texte == "random" or j.texte == "randomseed") and liste[i - 2].texte == "math" then
				faute(j, "hasard global, le RNG est injecté")
			end
			if j.texte == "require" and not champ then
				local ouvrante, chemin, fermante = liste[i + 1], liste[i + 2], liste[i + 3]
				if
					not ouvrante
					or ouvrante.texte ~= "("
					or not chemin
					or chemin.genre ~= "chaine"
					or not fermante
					or fermante.texte ~= ")"
				then
					faute(j, "require sans chemin littéral")
				elseif regles.noyau and not string.match(chemin.texte, "^%./[%w_]+$") then
					faute(j, `require hors du dossier : {chemin.texte}`)
				elseif
					string.sub(chemin.texte, 1, 1) == "@"
					and string.sub(chemin.texte, 1, 6) ~= "@self/"
					and not aliasPermis(chemin.texte, regles)
				then
					faute(j, `require hors du pur : {chemin.texte}`)
				end
			end
			if regles.noyau then
				if (j.texte == "pairs" or j.texte == "next") and not champ and not estCle(liste, i) then
					faute(j, `{j.texte} interdit : l'ordre dépend du contenu`)
				end
				if j.texte == "for" then
					local k = i + 1
					while liste[k] and liste[k].texte ~= "in" and liste[k].texte ~= "=" and liste[k].texte ~= "do" do
						k += 1
					end
					if liste[k] and liste[k].texte == "in" then
						local a, b = liste[k + 1], liste[k + 2]
						if not (a and a.texte == "ipairs" and b and b.texte == "(") then
							faute(j, "for in sans ipairs : l'ordre dépend du contenu")
						end
					end
				end
			end
		end
	end
	return fautes
end

local t = Aide.test("pureté")

-- Auto-contrôle : un filtre qui ne refuse rien passerait pour un code pur.
local NOYAU: Regles = { noyau = true }
local CONFIG: Regles = { noyau = false }
local SERVEUR: Regles = { noyau = false, prefixes = { "@game/ReplicatedStorage/Noyau/" } } -- Valider, Seau
local CLIENT: Regles =
	{ -- Miroir, Horloge, Intentions : testés sous Lune, l'heure serveur et le remote arrivent en paramètre
		noyau = false,
		prefixes = {
			"@game/ReplicatedStorage/Noyau/",
			"@game/ReplicatedStorage/Protocole",
			"@game/ReplicatedStorage/Client/Systeme/Horloge",
		},
	}
local REFUSES: { { any } } = {
	{ 'local m = require("@game/ServerScriptService/Systemes/Diffusion")', SERVEUR },
	{ "local c = os.clock()", SERVEUR },
	{ 'local m = require("@game/ReplicatedStorage/Kit/UI")', CLIENT },
	{ 'local m = require("@game/ReplicatedStorage/Client/Modele3D/PoolModeles")', CLIENT },
	{ "local t = workspace:GetServerTimeNow()", CLIENT },
	{ "local x = tick()", CONFIG },
	{ "local n = game:GetService('Players')", CONFIG },
	{ "local s = script.Parent", CONFIG },
	{ "task.wait(1)", CONFIG },
	{ "local p = Instance.new('Part')", CONFIG },
	{ "local v = Vector3.new(0, 0, 0)", CONFIG },
	{ "local k = Enum.KeyCode.C", CONFIG },
	{ "local a = 'x' .. tick()", CONFIG },
	{ "local c = `valeur {tick()}`", CONFIG },
	{ "local r = math.random(1, 6)", CONFIG },
	{ "local o = os.clock()", CONFIG },
	{ "if tick == 3 then end", CONFIG },
	{ "local m = require(chemin)", CONFIG },
	{ 'local m = require("@game/ReplicatedStorage/Kit/UI")', CONFIG },
	{ 'local m = require("../Config/Regles")', NOYAU },
	{ 'local m = require("@self/Types")', NOYAU },
	{ "for k, v in pairs(t) do end", NOYAU },
	{ "for k, v in t do end", NOYAU },
	{ "for k: string, v: number in next, t do end", NOYAU },
	{ "local k = next(t)", NOYAU },
}
local ACCEPTES: { { any } } = {
	{ 'local m = require("@game/ReplicatedStorage/Noyau/Types")', SERVEUR },
	{ 'local m = require("@game/ReplicatedStorage/Protocole")', CLIENT },
	{ "-- tick() et game:GetService dans un commentaire\nlocal x = 1", NOYAU },
	{ "--[[ task.wait() ]] local x = 1", NOYAU },
	{ "local s = 'tick() game Instance'", NOYAU },
	{ "local s = [[ Enum.KeyCode ]]", NOYAU },
	{ "local s = `sans code {x} tick`", NOYAU },
	{ "local t = { tick = 1, game = 2 }", NOYAU },
	{ "type T = { tick: number, script: string }", NOYAU },
	{ "local a = x.tick + y.game", NOYAU },
	{ "for i, v in ipairs(t) do end", NOYAU },
	{ "for i = 1, 3 do end", NOYAU },
	{ 'local m = require("./Types")', NOYAU },
	{ 'local m = require("../Noyau/Types")', CONFIG },
	{ 'local m = require("@self/Mondes")', CONFIG },
	{ "for k, v in pairs(t) do end", CONFIG },
	{ "\nfunction Stats.clesTriees(t)\n\tfor k in t do\n\tend\nend\n", NOYAU },
}
for _, cas in REFUSES do
	t.verifier(#analyser(cas[1], cas[2]) > 0, `auto-contrôle, devait être refusé : {cas[1]}`)
end
for _, cas in ACCEPTES do
	local fautes = analyser(cas[1], cas[2])
	t.verifier(#fautes == 0, `auto-contrôle, devait passer : {cas[1]} ({fautes[1]})`)
end

local function fichiers(dossier: string, liste: { string }): { string }
	if fs.isDir(dossier) then
		for _, nom in fs.readDir(dossier) do
			local chemin = `{dossier}/{nom}`
			if fs.isDir(chemin) then
				fichiers(chemin, liste)
			elseif string.match(nom, "%.luau$") then
				table.insert(liste, chemin)
			end
		end
	end
	return liste
end

local RACINE = Aide.racine()
local REPLICATED = `{RACINE}/ReplicatedStorage`

local function controler(chemin: string, regles: Regles)
	local source = fs.readFile(chemin)
	t.verifier(string.sub(source, 1, 9) == "--!strict", `{chemin} : --!strict absent de la première ligne`)
	for _, message in analyser(source, regles) do
		t.verifier(false, `{chemin}, {message}`)
	end
end

local noyau = fichiers(`{REPLICATED}/Noyau`, {})
local config = fichiers(`{REPLICATED}/Config`, {})
t.verifier(#noyau > 0 and #config > 0, "aucun fichier trouvé dans Noyau ou Config")
for _, chemin in noyau do
	controler(chemin, NOYAU)
end
for _, chemin in config do
	controler(chemin, CONFIG)
end
if fs.isFile(`{REPLICATED}/Protocole.luau`) then
	controler(`{REPLICATED}/Protocole.luau`, CONFIG)
end
for _, nom in { "Valider", "Seau" } do
	controler(`{RACINE}/ServerScriptService/Systemes/Intentions/{nom}.luau`, SERVEUR)
end
for _, nom in { "Miroir", "Horloge", "Intentions" } do
	controler(`{REPLICATED}/Client/Systeme/{nom}.luau`, CLIENT)
end

-- Modeles3D reste vide à chaque commit : aperçu EditableMesh jetable, jamais livré (CON-2).
for _, nom in fs.readDir(`{REPLICATED}/Modeles3D`) do
	t.verifier(nom == ".gitkeep", `ReplicatedStorage/Modeles3D doit rester vide : {nom}`)
end

t.fin()
