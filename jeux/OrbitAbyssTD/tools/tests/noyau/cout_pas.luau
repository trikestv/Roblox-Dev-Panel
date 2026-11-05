--!strict
-- cout_pas : coût d'un pas à 200 ennemis vivants, mobs et traits mêlés (ARCHITECTURE §4.10). Sans tours : étape 4.
-- Ne juge pas une machine : le plafond large attrape seulement un coût qui change d'ordre de grandeur.
local Partie = require("@game/ReplicatedStorage/Noyau/Partie")
local Stats = require("@game/ReplicatedStorage/Noyau/Stats")

local Aide = require("../Aide")
local Outils = require("./Outils")

local t = Aide.test("coût d'un pas")

local PLAFOND_US = 2000 -- 4 % du budget d'un pas à ×1 ; le pas sans tour en est loin
local PAS = 4000

local etat = Outils.partie(nil, 3)
local noms = Stats.clesTriees(etat.cfg.mobs)
for i = 1, 200 do
	local e = Outils.poser(etat, noms[i % #noms + 1], 10)
	Outils.placer(e, (i * 1.57) % 300)
	e.vBase, e.vMin = 0.001, 0.0002 -- restent sur le chemin, mais passent par toute la formule
	if i % 5 == 0 then
		for _ = 1, 3 do
			table.insert(e.dots, { source = 1, taux = 0, fin = 1000000 })
		end
	end
	e.pv, e.pvMax = 1e9, 1e9
end
etat.phase = "combat"
etat.finPhase = 0
Partie.vider(etat)

local debut = os.clock()
for _ = 1, PAS do
	Partie.pas(etat)
end
local microsecondes = (os.clock() - debut) / PAS * 1e6

t.verifier(#etat.ennemis == 200, `{#etat.ennemis} ennemis à la fin de la mesure`)
t.verifier(etat.n == PAS, "la mesure n'a pas tout joué")
t.verifier(microsecondes < PLAFOND_US, `{microsecondes} µs par pas, plafond de {PLAFOND_US}`)
print(
	string.format(
		"200 ennemis : %.1f µs par pas, %.2f %% du budget à ×3",
		microsecondes,
		microsecondes * 3 / 50000 * 100
	)
)

t.fin()
