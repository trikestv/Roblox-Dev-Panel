--!strict
-- mouvement : la seule formule de vitesse, vBase × max(0,2 ; (1 - ral) × multSeg × (1 + acc)), 0 si étourdi ou bloqué.
local Mouvement = require("@game/ReplicatedStorage/Noyau/Mouvement")
local Types = require("@game/ReplicatedStorage/Noyau/Types")

local Aide = require("../Aide")
local Outils = require("./Outils")

local t = Aide.test("mouvement")

local cfg = Outils.resolue()

local function ennemi(): Types.EnnemiMouvement
	return {
		vBase = 10,
		vMin = 10 * cfg.regles.vitesseMin,
		multControle = 1,
		s = 5,
		sPrec = 5,
		i = 6,
		ralVal = 0,
		ralFin = 0,
		etFin = 0,
		accVal = 0,
		accFin = 0,
		bloqueur = nil,
	}
end

local function proche(a: number, b: number): boolean
	return math.abs(a - b) < 1e-9
end

local masques = Mouvement.masquesVides(cfg.chemin)
local N = 100

t.verifier(#masques.multSeg == #cfg.chemin.px, "un masque par échantillon")
t.verifier(Mouvement.vitesse(ennemi(), masques, N) == 10, "vitesse de base")

-- Ralenti daté : actif jusqu'à ralFin exclu.
do
	local e = ennemi()
	e.ralVal, e.ralFin = 0.35, N + 1
	t.verifier(proche(Mouvement.vitesse(e, masques, N), 6.5), "ralenti de 35 %")
	t.verifier(Mouvement.vitesse(e, masques, N + 1) == 10, "ralenti échu à ralFin")
end

-- Plancher de 20 % de la base (LAC-34), accélération comprise dans le produit.
do
	local e = ennemi()
	e.ralVal, e.ralFin = 0.95, N + 10
	t.verifier(proche(Mouvement.vitesse(e, masques, N), 2), "plancher de 20 %")
	e.accVal, e.accFin = 2, N + 10
	t.verifier(proche(Mouvement.vitesse(e, masques, N), 2), "0,05 × 3 reste sous le plancher")
	e.ralVal = 0.5
	t.verifier(proche(Mouvement.vitesse(e, masques, N), 15), "(1 - 0,5) × (1 + 2) × 10")
end

-- Étourdi ou bloqué : 0, sous le plancher.
do
	local e = ennemi()
	e.etFin = N + 1
	t.verifier(Mouvement.vitesse(e, masques, N) == 0, "étourdi")
	t.verifier(Mouvement.vitesse(e, masques, N + 1) == 10, "étourdissement échu à etFin")
	local b = ennemi()
	b.bloqueur = 3
	t.verifier(Mouvement.vitesse(b, masques, N) == 0, "bloqué")
end

-- Accélération et courant.
do
	local e = ennemi()
	e.accVal, e.accFin = 0.4, N + 1
	t.verifier(proche(Mouvement.vitesse(e, masques, N), 14), "accélération de 40 %")
	t.verifier(Mouvement.vitesse(e, masques, N + 1) == 10, "accélération échue")
	local courant = Mouvement.masquesVides(cfg.chemin)
	courant.multSeg[6] = 1.3
	t.verifier(proche(Mouvement.vitesse(ennemi(), courant, N), 13), "courant lu sur l'échantillon de l'ennemi")
	e.i = 7
	t.verifier(Mouvement.vitesse(e, courant, N + 1) == 10, "courant d'un autre échantillon")
end

-- Aura de ralenti : plus forte valeur avec le statut daté, ×8/15 sur un boss (LAC-34).
do
	local aura = Mouvement.masquesVides(cfg.chemin)
	aura.ralenti[6] = 0.5
	local e = ennemi()
	t.verifier(proche(Mouvement.vitesse(e, aura, N), 5), "aura de 50 %")
	e.ralVal, e.ralFin = 0.35, N + 5
	t.verifier(proche(Mouvement.vitesse(e, aura, N), 5), "le statut plus faible ne s'ajoute pas")
	e.ralVal = 0.6
	t.verifier(proche(Mouvement.vitesse(e, aura, N), 4), "le statut plus fort l'emporte")
	local boss = ennemi()
	boss.multControle = cfg.regles.ratioBoss
	t.verifier(proche(Mouvement.vitesse(boss, aura, N), 10 * (1 - 0.5 * 8 / 15)), "aura ×8/15 sur un boss")
end

-- avancer : un pas, et la sortie détectée.
do
	local e = ennemi()
	t.verifier(not Mouvement.avancer(e, masques, N, 0.05, 316), "avancer sur le chemin")
	t.verifier(proche(e.s, 5.5) and e.sPrec == 5 and e.i == 6, "s, sPrec, i après un pas")
	e.s, e.i = 7.9, 8
	t.verifier(not Mouvement.avancer(e, masques, N, 0.05, 316), "avancer d'un échantillon")
	t.verifier(e.i == 9, `changement d'échantillon : i = {e.i}`)
	e.s, e.i = 315.8, 316
	t.verifier(Mouvement.avancer(e, masques, N, 0.05, 316), "sortie atteinte")
	t.verifier(e.i == 316, "i reste sur un échantillon valide à la sortie")
end

-- dephasage : pur, recalculé par le client sans message.
do
	local a = Mouvement.dephasage(12, 7)
	t.verifier(a == Mouvement.dephasage(12, 7), "dephasage non reproductible")
	t.verifier(a ~= Mouvement.dephasage(12, 8), "dephasage indépendant de l'id")
	t.verifier(a ~= Mouvement.dephasage(13, 7), "dephasage indépendant de la graine")
	t.verifier(math.floor(a) == a and a >= 0, "dephasage entier")
	-- Réparti sur le cycle : un déphasage commun viderait le trait de son sens.
	local vus: { [number]: boolean } = {}
	local distincts = 0
	for id = 1, 400 do
		local d = Mouvement.dephasage(1, id) % 120
		if not vus[d] then
			vus[d] = true
			distincts += 1
		end
	end
	t.verifier(distincts > 90, `{distincts} déphasages distincts sur 120`)
end

t.fin()
