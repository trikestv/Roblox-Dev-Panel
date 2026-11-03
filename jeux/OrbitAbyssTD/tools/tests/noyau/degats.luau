--!strict
-- degats : ordre LAC-04 et LAC-11, chaque étape isolée par des nombres calculés à la main (ARCHITECTURE §4.7).
local Degats = require("@game/ReplicatedStorage/Noyau/Degats")
local Types = require("@game/ReplicatedStorage/Noyau/Types")

local Aide = require("../Aide")
local Outils = require("./Outils")

local t = Aide.test("dégâts")

local function proche(a: number, b: number): boolean
	return math.abs(a - b) < 1e-9
end

local function frappe(degats: number, options: { [string]: any }?): Types.Frappe
	local o: { [string]: any } = options or {}
	return {
		degats = degats,
		zone = o.zone == true,
		ignore = o.ignore or 0,
		multTrait = o.multTrait,
		multBouclier = o.multBouclier or 1,
	}
end

-- Un ennemi neuf, aux PV larges et à l'armure donnée.
local function cible(armure: number?): (Types.Etat, Types.Ennemi)
	local etat = Outils.partie()
	local e = Outils.poser(etat, "mob_space_meteorite", 1)
	e.pv, e.pvMax, e.armure = 1000, 1000, armure or 0
	return etat, e
end

local function coup(etat: Types.Etat, e: Types.Ennemi, f: Types.Frappe): (number, number)
	return Degats.coup(etat.cfg, e, f, etat.masques, etat.n)
end

-- 3. Armure et plancher de 20 % du brut.
do
	local etat, e = cible(3)
	t.verifier(proche(coup(etat, e, frappe(10)), 7), "10 sur armure 3 : 7")
	t.verifier(proche(e.pv, 993), "PV après le coup")
	local etat2, e2 = cible(3)
	t.verifier(proche(coup(etat2, e2, frappe(2)), 0.4), "2 sur armure 3 : plancher de 0,4")
	local etat3, e3 = cible(0)
	t.verifier(proche(coup(etat3, e3, frappe(10)), 10), "sans armure : brut entier")
end

-- Ignore : A = armure × (1 - ignore). Malus et aura d'armure, avant l'ignore.
do
	local etat, e = cible(3)
	t.verifier(proche(coup(etat, e, frappe(10, { ignore = 0.5 })), 8.5), "ignore 50 %")
	e.malus, e.malusFin = 2, etat.n + 1
	t.verifier(proche(coup(etat, e, frappe(10)), 9), "malus 2 sur armure 3")
	t.verifier(proche(coup(etat, e, frappe(10, { ignore = 0.5 })), 9.5), "malus, puis ignore")
	e.malusFin = etat.n
	t.verifier(proche(coup(etat, e, frappe(10)), 7), "malus échu à malusFin")
	e.malus, e.malusFin = 5, etat.n + 1
	t.verifier(proche(coup(etat, e, frappe(10)), 10), "malus au-delà de l'armure : A reste à 0")
	e.malusFin = 0
	etat.masques.armurePct[e.i] = 0.5
	t.verifier(proche(coup(etat, e, frappe(10)), 8.5), "aura d'armure -50 %")
end

-- Plancher appliqué par coup : sur armure 3 à v = 20, le Rapide N5 passe à 26 %, contre 75 % tout en dégâts (§4.7).
do
	local armure = 3 * 1.06 ^ 19
	local etat, e = cible(armure)
	local rapide = coup(etat, e, frappe(12.2)) / 12.2
	t.verifier(math.abs(rapide - 0.26) < 0.005, `Rapide N5 à {rapide}`)
	local toutDegats = coup(etat, e, frappe(36.6)) / 36.6
	t.verifier(math.abs(toutDegats - 0.75) < 0.005, `tout en dégâts à {toutDegats}`)
end

-- 1. Type : volant ×0,5, sauf source à multTrait.volant, ×2 ; autre trait multiplié (Foreuse).
do
	local etat, e = cible(0)
	e.volant = true
	e.traits = { "volant" }
	t.verifier(proche(coup(etat, e, frappe(10)), 5), "volant : ×0,5")
	t.verifier(proche(coup(etat, e, frappe(10, { multTrait = { volant = 2 } })), 20), "Anti-air : ×2, sans ×0,5")
	t.verifier(proche(coup(etat, e, frappe(10, { multTrait = { fouisseur = 2 } })), 5), "multTrait d'un autre trait")
	local etat2, f = cible(0)
	f.traits = { "fouisseur" }
	t.verifier(proche(coup(etat2, f, frappe(10, { multTrait = { fouisseur = 2 } })), 20), "Foreuse sur fouisseur : ×2")
end

-- 2. Bouclier trait : ×0,5 sur une attaque de zone, avant l'armure. Mono-cible et perce passent.
do
	local etat, e = cible(3)
	e.bouclier = true
	t.verifier(proche(coup(etat, e, frappe(12, { zone = true })), 3), "(12 × 0,5) - 3, jamais (12 - 3) × 0,5")
	t.verifier(proche(coup(etat, e, frappe(12)), 9), "mono-cible : bouclier sans effet")
	e.bouclier = false
	t.verifier(proche(coup(etat, e, frappe(12, { zone = true })), 9), "zone sans bouclier")
end

-- 4. Débuff après l'armure ; statut daté ou aura, la plus forte valeur ; aura ×8/15 sur boss et mini-boss.
do
	local etat, e = cible(3)
	e.marVal, e.marFin = 0.15, etat.n + 1
	t.verifier(proche(coup(etat, e, frappe(10)), 7 * 1.15), "(10 - 3) × 1,15")
	e.marFin = etat.n
	t.verifier(proche(coup(etat, e, frappe(10)), 7), "marque échue")
	etat.masques.marque[e.i] = 0.3
	e.marVal, e.marFin = 0.15, etat.n + 1
	t.verifier(proche(coup(etat, e, frappe(10)), 7 * 1.3), "aura plus forte que le statut")
	e.marFin = 0
	e.multControle = etat.cfg.regles.ratioBoss
	t.verifier(proche(coup(etat, e, frappe(10)), 7 * (1 + 0.3 * 8 / 15)), "aura sur boss : ×8/15")
end

-- 5. BouclierPV : absorbe, le reste passe. Le Brouilleur l'use ×3.
do
	local etat, e = cible(0)
	e.bouclierPV = 30
	t.verifier(proche(coup(etat, e, frappe(10)), 0), "absorbé entier")
	t.verifier(proche(e.bouclierPV, 20) and e.pv == 1000, "bouclier entamé, PV intacts")
	t.verifier(proche(coup(etat, e, frappe(25)), 5), "le reste passe aux PV")
	t.verifier(e.bouclierPV == 0 and proche(e.pv, 995), "bouclier vidé")
	local etat2, f = cible(0)
	f.bouclierPV = 30
	t.verifier(proche(coup(etat2, f, frappe(10, { multBouclier = 3 })), 0), "Brouilleur : 30 d'usure")
	t.verifier(f.bouclierPV == 0, "Brouilleur : bouclier vidé")
	local etat3, g = cible(0)
	g.bouclierPV = 15
	t.verifier(proche(coup(etat3, g, frappe(10, { multBouclier = 3 })), 5), "Brouilleur : 5 de net usent 15")
end

-- 6. PV : surkill perdu, mais compté (ECO-21).
do
	local etat, e = cible(0)
	e.pv = 4
	local inflige, utile = coup(etat, e, frappe(10))
	t.verifier(inflige == 10 and utile == 4 and e.pv == -6, "surkill compté à part")
	local _, encore = coup(etat, e, frappe(10))
	t.verifier(encore == 0, "un mort ne rapporte aucun utile")
end

-- DoT : saute bouclier, armure et bouclierPV ; volant ×0,5 ; débuff compté.
do
	local etat, e = cible(50)
	e.bouclier = true
	e.bouclierPV = 100
	local inflige = Degats.dot(etat.cfg, e, 3, etat.masques, etat.n)
	t.verifier(inflige == 3 and e.pv == 997 and e.bouclierPV == 100, "DoT : ni armure, ni bouclier")
	e.volant = true
	t.verifier(proche(Degats.dot(etat.cfg, e, 3, etat.masques, etat.n), 1.5), "DoT sur volant : ×0,5")
	e.volant = false
	e.marVal, e.marFin = 0.2, etat.n + 1
	t.verifier(proche(Degats.dot(etat.cfg, e, 3, etat.masques, etat.n), 3.6), "DoT et débuff")
end

t.fin()
