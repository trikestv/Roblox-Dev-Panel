--!strict
-- chemin : échantillons à 1 par stud, couverture en XZ, pose, transit, sur Station Orbitale et sur des chemins faits main.
local Chemin = require("@game/ReplicatedStorage/Noyau/Chemin")
local Config = require("@game/ReplicatedStorage/Config")
local Types = require("@game/ReplicatedStorage/Noyau/Types")

local Aide = require("../Aide")
local Outils = require("./Outils")

local t = Aide.test("chemin")

local function proche(a: number, b: number): boolean
	return math.abs(a - b) < 1e-9
end

local station = Config.SousMaps[Outils.STATION]
local chemin = Chemin.echantillonner(station.chemin.points)

t.verifier(Chemin.longueur(station.chemin.points) == 316, "longueur de Station")
t.verifier(chemin.longueur == 316, "longueur échantillonnée")
t.verifier(#chemin.px == 318 and #chemin.pz == 318 and #chemin.py == 318, "318 échantillons attendus")

-- L'échantillon i vaut l'abscisse i - 1 : les coudes tombent aux bons indices.
local COUDES = { { 1, 12, 8 }, { 65, 76, 8 }, { 85, 76, 28 }, { 149, 12, 28 }, { 317, 12, 68 }, { 318, 12, 68 } }
for _, coude in ipairs(COUDES) do
	local i, x, z = coude[1], coude[2], coude[3]
	t.verifier(chemin.px[i] == x and chemin.pz[i] == z, `échantillon {i} en {chemin.px[i]}, {chemin.pz[i]}`)
end

-- Deux échantillons voisins restent à 1 stud sur un segment, jamais plus dans un coude.
for i = 2, 317 do
	local dx, dz = chemin.px[i] - chemin.px[i - 1], chemin.pz[i] - chemin.pz[i - 1]
	t.verifier(math.sqrt(dx * dx + dz * dz) <= 1 + 1e-9, `saut entre les échantillons {i - 1} et {i}`)
end

-- pose interpole, et se borne au chemin.
do
	local x, y, z = Chemin.pose(chemin, 0)
	t.verifier(x == 12 and y == 0 and z == 8, "pose à l'entrée")
	x, y, z = Chemin.pose(chemin, 10.5)
	t.verifier(proche(x, 22.5) and z == 8, "pose à 10,5")
	x, y, z = Chemin.pose(chemin, 70)
	t.verifier(x == 76 and proche(z, 14), "pose après le premier coude")
	x, y, z = Chemin.pose(chemin, 316)
	t.verifier(x == 12 and z == 68, "pose à la sortie")
	x, y, z = Chemin.pose(chemin, 400)
	t.verifier(x == 12 and z == 68, "pose au-delà de la sortie")
	x, y, z = Chemin.pose(chemin, -3)
	t.verifier(x == 12 and z == 8, "pose avant l'entrée")
end

-- Longueur non entière : dernier intervalle plus court, l'altitude interpolée sert au rendu seulement.
do
	local points: { Types.Point } = { { x = 0, z = 0, y = 2 }, { x = 3, z = 4, y = 12 }, { x = 3, z = 4.5, y = 12 } }
	local c = Chemin.echantillonner(points)
	t.verifier(c.longueur == 5.5 and #c.px == 7, "5,5 studs : 7 échantillons")
	t.verifier(proche(c.py[1], 2) and proche(c.py[6], 12) and proche(c.py[3], 6), "altitude interpolée")
	t.verifier(proche(c.px[6], 3) and proche(c.pz[6], 4), "échantillon sur le coude")
	t.verifier(proche(c.pz[7], 4.5), "dernier échantillon sur la sortie")
	local _, _, z = Chemin.pose(c, 5.25)
	t.verifier(proche(z, 4.25), `pose dans le dernier intervalle, court : {z}`)
end

-- Couverture : distance XZ à la tour, 1 entrée par échantillon.
do
	local couvre = Chemin.couverture(chemin, 12, 8, 10)
	t.verifier(#couvre == 318, "couverture par échantillon")
	t.verifier(couvre[1] and couvre[11], "10 studs le long du chemin : à portée")
	t.verifier(not couvre[12], "11 studs : hors de portée")
	local loin = Chemin.couverture(chemin, 1000, 1000, 10)
	t.verifier(not table.find(loin, true), "tour loin du chemin : rien de couvert")
end

-- Transit : 39,5 s à 8 studs/s, et un courant ne joue que sur ses segments.
t.verifier(Chemin.transit(station, 8) == 39.5, "transit de Station")
do
	local carte: any = table.clone(station)
	carte.mecaniques = {
		{ verbe = "courant", quand = "permanent", cible = "carte", valeurs = { mult = 2, de = 1, a = 2 } },
	}
	t.verifier(proche(Chemin.transit(carte, 8), 39.5 - 4), "le courant ×2 du premier segment retire 4 s")
end

t.fin()
