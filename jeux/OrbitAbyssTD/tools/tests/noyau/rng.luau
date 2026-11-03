--!strict
-- rng : xoshiro128** comparé à la référence Python de tools/banc/proto/rng_ref.py, FNV-1a à ses vecteurs publiés.
local Rng = require("@game/ReplicatedStorage/Noyau/Rng")

local Aide = require("../Aide")

local t = Aide.test("rng")

local function suite(a: number, b: number, c: number, d: number, attendu: { number })
	local r = { a = a, b = b, c = c, d = d }
	for i, valeur in ipairs(attendu) do
		local tire = Rng.suivant(r)
		t.verifier(tire == valeur, `xoshiro128** : tirage {i} = {tire}, {valeur} attendu`)
	end
end
suite(1, 2, 3, 4, { 11520, 0, 5927040, 70819200, 2031721883, 1637235492 })
suite(0x9E3779B9, 0x243F6A88, 0xB7E15162, 0xDEADBEEF, { 2463954730, 5524658, 74256371 })

t.verifier(Rng.hacher("") == 0x811C9DC5, "FNV-1a de la chaîne vide")
t.verifier(Rng.hacher("a") == 0xE40C292C, "FNV-1a de a")
t.verifier(Rng.hacher("foobar") == 0xBF9CF968, "FNV-1a de foobar")

-- Un flux par vague : même triplet, même suite ; le moindre écart donne une autre suite.
local function premiers(graine: number, sousMap: number, v: number): string
	local r = Rng.creer(graine, sousMap, v)
	local valeurs: { number } = {}
	for i = 1, 8 do
		valeurs[i] = Rng.suivant(r)
	end
	return table.concat(valeurs, ",")
end
local station = Rng.hacher("map_space_station")
t.verifier(premiers(7, station, 3) == premiers(7, station, 3), "même triplet, autre suite")
t.verifier(premiers(7, station, 3) ~= premiers(7, station, 4), "vague sans effet sur le flux")
t.verifier(premiers(7, station, 3) ~= premiers(8, station, 3), "graine sans effet sur le flux")
t.verifier(
	premiers(7, station, 3) ~= premiers(7, Rng.hacher("map_space_ceinture"), 3),
	"sous-map sans effet sur le flux"
)
t.verifier(premiers(2 ^ 32 + 7, station, 3) == premiers(7, station, 3), "graine lue hors de 32 bits")

-- Uniforme, dans [0, 1[ : moyenne et bornes sur 200 000 tirages.
do
	local r = Rng.creer(1, station, 1)
	local somme, mini, maxi = 0, 1, 0
	for _ = 1, 200000 do
		local x = Rng.flottant(r)
		somme += x
		mini = math.min(mini, x)
		maxi = math.max(maxi, x)
	end
	t.verifier(mini >= 0 and maxi < 1, "flottant hors de [0, 1[")
	t.verifier(math.abs(somme / 200000 - 0.5) < 0.005, `moyenne {somme / 200000}`)
end

-- melanger voit un écart d'un ulp : l'empreinte compare des parties bit à bit.
do
	local x = 316.4
	local voisin = x + 2 ^ -44
	t.verifier(voisin ~= x, "le voisin doit différer de x")
	t.verifier(Rng.melanger(0, x) ~= Rng.melanger(0, voisin), "melanger aveugle à un ulp")
	t.verifier(Rng.melanger(0, x) == Rng.melanger(0, x), "melanger non reproductible")
	t.verifier(Rng.melanger(1, x) ~= Rng.melanger(0, x), "melanger ignore son accumulateur")
	local h = Rng.melanger(0, 1)
	t.verifier(math.floor(h) == h and h >= 0 and h < 2 ^ 32, "melanger hors de 32 bits")
end

t.fin()
