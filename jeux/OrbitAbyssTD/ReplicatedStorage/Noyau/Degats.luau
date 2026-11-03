--!strict
-- Degats : formule d'un coup et d'un tick de DoT, dans l'ordre de LAC-04 et LAC-11 (ARCHITECTURE §4.7). Sans état propre.
-- Dégâts flottants, jamais arrondis. peutToucher reste à l'appelant : Ciblage, à l'étape 4.
local Types = require("./Types")
type Ennemi = Types.Ennemi
type Frappe = Types.Frappe
type Masques = Types.Masques
type Resolue = Types.Resolue

local Degats = {}

-- Plus forte valeur active, aura et statut daté confondus. Un statut daté porte déjà le ratio de boss (LAC-34).
local function marque(e: Ennemi, masques: Masques, n: number): number
	local valeur = masques.marque[e.i] * e.multControle
	if e.marFin > n and e.marVal > valeur then
		valeur = e.marVal
	end
	return valeur
end

-- Dernière étape : le surkill est perdu, mais compté (ECO-21).
local function surPV(e: Ennemi, reste: number): number
	local utile = math.max(0, math.min(reste, e.pv))
	e.pv -= reste
	return utile
end

-- Applique un coup à e. Renvoie ce qui atteint les PV, puis la part utile, sans surkill.
function Degats.coup(cfg: Resolue, e: Ennemi, frappe: Frappe, masques: Masques, n: number): (number, number)
	local d = frappe.degats

	-- 1. Type : volant ×2 si la source a multTrait.volant, sinon ×0,5.
	local multTrait = frappe.multTrait
	if multTrait then
		for _, trait in ipairs(e.traits) do
			local mult = multTrait[trait]
			if mult then
				d *= mult
			end
		end
	end
	if e.volant and not (multTrait and multTrait.volant) then
		d *= cfg.multVolant
	end

	-- 2. Bouclier trait.
	if frappe.zone and e.bouclier then
		d *= cfg.multZone
	end

	-- 3. Armure et plancher.
	local malus = if e.malusFin > n then e.malus else 0
	local armure = math.max(0, e.armure * (1 - masques.armurePct[e.i]) - malus) * (1 - frappe.ignore)
	local net = math.max(cfg.regles.plancherDegats * d, d - armure)

	-- 4. Débuff.
	net *= 1 + marque(e, masques, n)

	-- 5. BouclierPV : PV temporaires, distincts du trait (LAC-11). Le Brouilleur les use ×3.
	local reste = net
	if e.bouclierPV > 0 then
		local usure = net * frappe.multBouclier
		if usure <= e.bouclierPV then
			e.bouclierPV -= usure
			reste = 0
		else
			reste = net - e.bouclierPV / frappe.multBouclier
			e.bouclierPV = 0
		end
	end

	-- 6. PV.
	return reste, surPV(e, reste)
end

-- Tick de DoT : saute le bouclier trait, l'armure et bouclierPV (l.79). Volant ×0,5, débuff compris.
function Degats.dot(cfg: Resolue, e: Ennemi, brut: number, masques: Masques, n: number): (number, number)
	local d = brut
	if e.volant then
		d *= cfg.multVolant
	end
	d *= 1 + marque(e, masques, n)
	return d, surPV(e, d)
end

return Degats
