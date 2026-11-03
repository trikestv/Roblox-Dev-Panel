--!strict
-- Chemin : polyligne XZ rééchantillonnée, partagée par le serveur et le client (ARCHITECTURE §4.8).
-- L'échantillon i vaut l'abscisse i - 1, donc i = floor(s) + 1. py sert au rendu seulement, le moteur reste en XZ.
local Types = require("./Types")
type Point = Types.Point
type CheminEchantillons = Types.CheminEchantillons

local Chemin = {}

local function ecart(a: Point, b: Point): number
	local dx, dz = b.x - a.x, b.z - a.z
	return math.sqrt(dx * dx + dz * dz)
end

function Chemin.longueur(points: { Point }): number
	local total = 0
	for i = 2, #points do
		total += ecart(points[i - 1], points[i])
	end
	return total
end

-- 1 échantillon par stud, plus un dernier sur la sortie : pose interpole ainsi jusqu'au bout.
function Chemin.echantillonner(points: { Point }): CheminEchantillons
	local longueur = Chemin.longueur(points)
	local nombre = math.floor(longueur) + 2
	local px, pz, py = table.create(nombre, 0), table.create(nombre, 0), table.create(nombre, 0)
	local segment, debut = 2, 0
	local taille = ecart(points[1], points[2])
	for i = 1, nombre do
		local s = math.min(i - 1, longueur)
		while segment < #points and s > debut + taille do
			debut += taille
			segment += 1
			taille = ecart(points[segment - 1], points[segment])
		end
		local a, b = points[segment - 1], points[segment]
		local t = (s - debut) / taille
		px[i] = a.x + (b.x - a.x) * t
		pz[i] = a.z + (b.z - a.z) * t
		local ya, yb = a.y or 0, b.y or 0
		py[i] = ya + (yb - ya) * t
	end
	return { px = px, pz = pz, py = py, longueur = longueur }
end

-- Échantillons à portée d'un point du plan, distance XZ. Recalculé à chaque changement de portée d'une tour.
function Chemin.couverture(chemin: CheminEchantillons, x: number, z: number, rayon: number): { boolean }
	local px, pz = chemin.px, chemin.pz
	local rayon2 = rayon * rayon
	local couvre = table.create(#px, false)
	for i = 1, #px do
		local dx, dz = px[i] - x, pz[i] - z
		couvre[i] = dx * dx + dz * dz <= rayon2
	end
	return couvre
end

-- Position à l'abscisse s, bornée au chemin : x, y, z. Appelée par ennemi et par image : rien n'y est alloué.
function Chemin.pose(chemin: CheminEchantillons, s: number): (number, number, number)
	local borne = math.clamp(s, 0, chemin.longueur)
	local i = math.floor(borne) + 1
	local pas = math.min(i, chemin.longueur) - (i - 1) -- 1, sauf le dernier intervalle, plus court
	local t = if pas > 0 then (borne - (i - 1)) / pas else 0
	local px, py, pz = chemin.px, chemin.py, chemin.pz
	return px[i] + (px[i + 1] - px[i]) * t, py[i] + (py[i + 1] - py[i]) * t, pz[i] + (pz[i + 1] - pz[i]) * t
end

-- Temps de transit réel d'un mob à cette vitesse : courants de map compris, sans Turbine (F2).
function Chemin.transit(carte: Types.SousMap, vitesse: number): number
	local points = carte.chemin.points
	local total = 0
	for i = 2, #points do
		local mult = 1
		for _, e in ipairs(carte.mecaniques) do
			if e.verbe == "courant" then
				local de, fin = e.valeurs.de, e.valeurs.a
				if de and fin and i - 1 >= de and i <= fin then
					mult = e.valeurs.mult
				end
			end
		end
		total += ecart(points[i - 1], points[i]) / (vitesse * mult)
	end
	return total
end

return Chemin
