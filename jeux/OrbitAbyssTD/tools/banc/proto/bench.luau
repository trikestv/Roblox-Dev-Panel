--!strict
-- Bench du prototype : partie complète avec bot, et pire cas 200 ennemis / 80 tours.
local M = require("./moteur")

local DECK = {
	"starter",
	"rapide",
	"zone",
	"lourde",
	"sniper",
	"dot",
	"controle",
	"support",
	"debuff",
	"chaine",
	"antiair",
	"stun",
}

local function bot(E: any, profil: string)
	-- dépense tout en début de vague : pose jusqu'à 20 tours étalées, puis améliore le plus bas
	local tours = E.tours
	local poursuivre = true
	local garde = 0
	while poursuivre and garde < 100 do
		garde += 1
		poursuivre = false
		if #tours < 20 then
			local nom = DECK[#tours % #DECK + 1]
			local s = if profil == "regroupe" then 90 + (#tours * 7) % 60 else 30 + #tours * 14
			local cote = if #tours % 2 == 0 then 1 else -1
			if M.placer(E, nom, s, cote) then
				poursuivre = true
			end
		end
		if not poursuivre then
			local best = nil
			for _, t in tours do
				if t.niveau < 5 and t.def.d and (best == nil or t.niveau < best.niveau) then
					best = t
				end
			end
			if best and M.ameliorer(E, best) then
				poursuivre = true
			end
		end
	end
end

local function partie(o: any)
	local E = M.creer(o)
	local debut = os.clock()
	local dernierPhase = ""
	while E.phase ~= "fin" and E.n < 200000 do
		if E.phase ~= dernierPhase or E.n % 200 == 0 then
			dernierPhase = E.phase
			bot(E, o.profil or "regroupe")
		end
		M.pas(E)
		if o.vider then
			table.clear(E.journal)
		end
	end
	return os.clock() - debut, E
end

print("--- parties complètes (Cauchemar, 40 vagues, 320 studs) ---")
for _, o in
	{
		{ nom = "gagne (B=1.5)", pvBase = 1.5, multDiff = 3.5 },
		{ nom = "gagne (B=1.5) étalé", pvBase = 1.5, multDiff = 3.5, profil = "etale" },
		{ nom = "gagne (B=3)", pvBase = 3, multDiff = 3.5 },
		{ nom = "gagne (B=1.5) journal complet", pvBase = 1.5, multDiff = 3.5, journal = true, vider = true },
		{ nom = "sans défaite, B=60 (fuites, long)", pvBase = 60, multDiff = 3.5, sansDefaite = true },
		{
			nom = "sans défaite, B=60 journal complet",
			pvBase = 60,
			multDiff = 3.5,
			sansDefaite = true,
			journal = true,
			vider = true,
		},
		{ nom = "Facile 20 vagues B=10", pvBase = 10, multDiff = 1, multVit = 1, vagues = 20 },
	} :: { any }
do
	local durees = {}
	local E: any
	for g = 1, 9 do
		o.graine = g
		local d
		d, E = partie(o)
		durees[g] = d
	end
	table.sort(durees)
	print(
		string.format(
			"%-40s méd %7.1f ms | pas %6d | %5.1f µs/pas | vague %d vies %d | tirs %d kills %d fuites %d spawns %d",
			o.nom,
			durees[5] * 1000,
			E.n,
			durees[5] / E.n * 1e6,
			E.vague,
			E.vies,
			E.stats.tirs,
			E.stats.kills,
			E.stats.fuites,
			E.stats.spawns
		)
	)
end

print("--- déterminisme : même graine, deux exécutions ---")
do
	local _, a = partie({ pvBase = 10, multDiff = 3.5, graine = 7 })
	local _, b = partie({ pvBase = 10, multDiff = 3.5, graine = 7 })
	local _, c = partie({ pvBase = 10, multDiff = 3.5, graine = 8 })
	print(M.empreinte(a), M.empreinte(b), M.empreinte(c))
end

print("--- pire cas : 200 ennemis vivants, 80 tours, N5 ---")
local function pireCas(nom: string, rapides: boolean)
	local E: any = M.creer({ pvBase = 1e9, multDiff = 1, journal = true, longueur = 320, sansDefaite = true })
	E.cash = 1e12
	for k = 1, 80 do
		local nomT = if rapides
			then "rapide"
			else ({
				"starter",
				"rapide",
				"sniper",
				"zone",
				"lourde",
				"antiair",
				"dot",
				"controle",
				"chaine",
				"legend",
			})[(k - 1) % 10 + 1]
		local t = M.placer(E, nomT, (k * 4) % 300 + 10, if k % 2 == 0 then 1 else -1)
		for _ = 1, 5 do
			M.ameliorer(E, t)
		end
	end
	-- 200 ennemis répartis
	for i = 1, 200 do
		local e: any = {
			id = i,
			mob = 1,
			s = (i * 1.57) % 318,
			sPrec = 0,
			i = 1,
			vBase = 0.0001,
			pv = 1e12,
			pvMax = 1e12,
			prime = 1,
			viesFuite = 1,
			armure = if i % 4 == 0 then 30 else 0,
			volant = i % 5 == 0,
			cache = i % 7 == 0,
			bouclier = i % 3 == 0,
			regen = if i % 11 == 0 then 0.02 else 0,
			cycle = i % 13 == 0,
			dephasage = i % 120,
			boss = false,
			ralVal = 0,
			ralFin = 0,
			etFin = 0,
			immFin = 0,
			marVal = 0,
			marFin = 0,
			malus = 0,
			malusFin = 0,
			dots = nil,
			bloqueur = 0,
			vague = 1,
			seuils = nil,
		}
		e.i = e.s // 1 + 1
		table.insert(E.ennemis, e)
	end
	E.phase = "combat"
	E.restants = 1e9
	M.recalculerAuras(E)
	local N = 2000
	local d0 = os.clock()
	for _ = 1, N do
		M.pas(E)
		table.clear(E.journal)
	end
	local us = (os.clock() - d0) / N * 1e6
	print(
		string.format(
			"%-34s %7.1f µs/pas | %.1f %% du budget ×1 | ×3 %.1f %% | tirs/s %d",
			nom,
			us,
			us / 50000 * 100,
			3 * us / 50000 * 100,
			E.stats.tirs / (N * 0.05)
		)
	)
end
pireCas("mélange 80 tours N5", false)
pireCas("80 Rapides N5", true)

print("--- majorant d'une partie : 20 ou 80 tours N5 dès le départ, 40 vagues, personne ne meurt ---")
local function majorant(nb: number)
	local E: any = M.creer({ pvBase = 1e7, multDiff = 1, sansDefaite = true, graine = 3 })
	E.cash = 1e12
	for k = 1, nb do
		local nomT = ({
			"starter",
			"rapide",
			"sniper",
			"zone",
			"lourde",
			"antiair",
			"dot",
			"controle",
			"chaine",
			"legend",
		})[(k - 1) % 10 + 1]
		local t = M.placer(E, nomT, (k * 15) % 300 + 10, if k % 2 == 0 then 1 else -1)
		for _ = 1, 5 do
			M.ameliorer(E, t)
		end
	end
	local d0 = os.clock()
	while E.phase ~= "fin" do
		M.pas(E)
	end
	local d = os.clock() - d0
	print(
		string.format(
			"%3d tours : %7.1f ms | pas %d | %.1f µs/pas | tirs %d | spawns %d",
			nb,
			d * 1000,
			E.n,
			d / E.n * 1e6,
			E.stats.tirs,
			E.stats.spawns
		)
	)
end
majorant(20)
majorant(80)
