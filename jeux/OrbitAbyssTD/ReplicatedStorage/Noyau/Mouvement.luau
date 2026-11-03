--!strict
-- Mouvement : la seule formule de vitesse, partagée par le serveur et le client (ARCHITECTURE §4.8, §5).
-- Le client rejoue la pose avec le même calcul : rien de ce qui se déduit ici ne passe sur le réseau.
local Rng = require("./Rng")
local Types = require("./Types")
type EnnemiMouvement = Types.EnnemiMouvement
type Masques = Types.Masques

local Mouvement = {}

-- Masques sans effet : aucune aura, aucun courant. Les auras de tours les recalculent à l'étape 4.
function Mouvement.masquesVides(chemin: Types.CheminEchantillons): Masques
	local nombre = #chemin.px
	return {
		marque = table.create(nombre, 0),
		ralenti = table.create(nombre, 0),
		armurePct = table.create(nombre, 0),
		reveleCache = table.create(nombre, false),
		reveleImmerge = table.create(nombre, false),
		multSeg = table.create(nombre, 1),
	}
end

-- vBase, vMin et multControle d'un ennemi. SPAWN ne les porte pas : le client les recalcule ici, avec le même calcul.
function Mouvement.depart(cfg: Types.Resolue, mob: string, genre: Types.GenreEnnemi): (number, number, number)
	local regles = cfg.regles
	local vitesse = if genre == "boss" then cfg.boss.vitesse else cfg.mobs[mob].vitesse
	if genre == "miniBoss" then
		vitesse *= regles.miniBoss.multVitesse
	end
	local vBase = vitesse * cfg.difficulte.multVitesse
	return vBase, vBase * regles.vitesseMin, if genre == "normal" then 1 else regles.ratioBoss
end

-- Capacité accelere d'un boss : plus forte valeur active, fin la plus tardive. CAPACITE la rejoue chez le client.
function Mouvement.accelerer(e: EnnemiMouvement, pct: number, dureePas: number, n: number)
	e.accVal = if e.accFin > n then math.max(e.accVal, pct) else pct
	e.accFin = math.max(e.accFin, n + dureePas)
end

-- vBase × max(plancher ; (1 - ralenti) × courant × (1 + accélération)), 0 si étourdi ou bloqué.
-- Ralenti et accélération : plus forte valeur active, aura et statut daté confondus (LAC-34).
function Mouvement.vitesse(e: EnnemiMouvement, masques: Masques, n: number): number
	if e.etFin > n or e.bloqueur ~= nil then
		return 0
	end
	local i = e.i
	local ralenti = masques.ralenti[i] * e.multControle
	if e.ralFin > n and e.ralVal > ralenti then
		ralenti = e.ralVal
	end
	local mult = (1 - ralenti) * masques.multSeg[i]
	if e.accFin > n then
		mult *= 1 + e.accVal
	end
	local v = e.vBase * mult
	return if v > e.vMin then v else e.vMin
end

-- Avance d'un pas de dt secondes. Vrai si l'ennemi atteint la sortie : i reste alors sur le dernier échantillon lu.
function Mouvement.avancer(e: EnnemiMouvement, masques: Masques, n: number, dt: number, longueur: number): boolean
	local s = e.s + Mouvement.vitesse(e, masques, n) * dt
	e.sPrec = e.s
	e.s = s
	if s >= longueur then
		return true
	end
	e.i = math.floor(s) + 1
	return false
end

-- Pur, recalculé par le client sans message : un entier sur 32 bits, lu modulo le cycle du trait.
function Mouvement.dephasage(graine: number, id: number): number
	return Rng.melanger(Rng.melanger(0, graine), id)
end

return Mouvement
