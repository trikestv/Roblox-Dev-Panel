--!strict
-- pv_primes : PV et primes selon le cahier (l.65, l.131), arrondis de LAC-06, sans facteur de monde (E14, ECO-1, LAC-02).
-- Trois références qui ne passent pas par le noyau : des tables en fractions exactes, la formule refaite avec ^, le banc.
local Banc = require("../../banc/Config")
local Config = require("@game/ReplicatedStorage/Config")
local Ennemis = require("@game/ReplicatedStorage/Noyau/Ennemis")
local Partie = require("@game/ReplicatedStorage/Noyau/Partie")
local Stats = require("@game/ReplicatedStorage/Noyau/Stats")
local Types = require("@game/ReplicatedStorage/Noyau/Types")

local Aide = require("../Aide")
local Outils = require("./Outils")

local t = Aide.test("PV et primes")

-- Calculées en fractions exactes (fractions.Fraction, Python), sans flottant.
local METEORITE = { 10, 12, 13, 14, 16, 17, 19, 21, 24, 26, 29, 32, 35, 39, 44, 48, 54, 59, 66, 73 }
local PRIMES = { 2, 3, 3, 3, 4, 4, 4, 5, 5, 6, 6, 7, 7, 8, 9, 10, 11, 12, 14, 15 }
local COMETE = { 6, 7, 8, 9, 10, 11, 12, 13, 14, 16, 18, 19, 21, 24, 26, 29, 32, 36, 40, 44 }
local SENTINELLE_CAUCHEMAR = { 70, 96, 131, 180, 245, 335, 459, 627, 857, 1172, 1603, 2192, 2998, 4100 } -- v = 1, 4, 7…
local ESSAIM_NORMAL = { 4, 6, 9, 14, 20, 31, 46 } -- v = 1, 5, 9…

local cfg = Outils.resolue()
for v, pv in ipairs(METEORITE) do
	t.verifier(Ennemis.pvInitial(cfg, 10, 1, v, 1, 1) == pv, `Météorite, vague {v}`)
	t.verifier(Ennemis.prime(cfg, pv) == PRIMES[v], `prime de la Météorite, vague {v}`)
end
for v, pv in ipairs(COMETE) do
	t.verifier(Ennemis.pvInitial(cfg, 6, 1, v, 1, 1) == pv, `Comète, vague {v}`)
end

local function surDifficulte(id: string): Types.Resolue
	return Outils.resolue(Outils.config(function(c)
		c.SousMaps[Outils.STATION].difficulte = id
	end))
end

for i, pv in ipairs(SENTINELLE_CAUCHEMAR) do
	local v = 1 + (i - 1) * 3
	t.verifier(Ennemis.pvInitial(surDifficulte("cauchemar"), 20, 1, v, 1, 1) == pv, `Sentinelle Cauchemar, vague {v}`)
end
-- Essaim : ÷4 avant le ceil, jamais après.
for i, pv in ipairs(ESSAIM_NORMAL) do
	local v = 1 + (i - 1) * 4
	t.verifier(Ennemis.pvInitial(surDifficulte("normal"), 10, 4, v, 1, 1) == pv, `Essaim Normal, vague {v}`)
end
-- Boss et mini-boss : ×6 et ×3 sur la valeur déjà arrondie (LAC-06). Coop : k dans le ceil.
t.verifier(Ennemis.pvInitial(cfg, 10, 1, 20, 1, 6) == 438, "boss de Station en vague 20")
t.verifier(Ennemis.pvInitial(cfg, 10, 1, 10, 1, 3) == 78, "mini-boss en vague 10")
t.verifier(Ennemis.pvInitial(cfg, 10, 1, 5, 1.75, 1) == 27, "k = 1,75 en vague 5")
t.verifier(Ennemis.pvInitial(cfg, 10, 1, 20, 3.25, 1) == 237, "k = 3,25 en vague 20")
t.verifier(Ennemis.prime(cfg, 438) == 88 and Ennemis.prime(cfg, 78) == 16, "prime sur le PV final")
t.verifier(Ennemis.prime(cfg, 10) == 2 and Ennemis.prime(cfg, 11) == 3, "ceil(PV ÷ 5)")

-- Tous les mobs, toutes les difficultés, toutes les vagues, tous les k : la formule du cahier refaite ici avec ^.
do
	local cas = 0
	for _, id in ipairs(Stats.clesTriees(Config.Difficultes)) do
		local d = Config.Difficultes[id]
		local r = surDifficulte(id)
		for _, mobId in ipairs(Stats.clesTriees(Config.Mobs)) do
			local mob = Config.Mobs[mobId]
			local diviseur = if table.find(mob.traits, "essaim") then 4 else 1
			for v = 1, d.vagues do
				for _, k in ipairs(Config.Coop.multPV) do
					local exact = mob.pvBase / diviseur * d.multPV * 1.11 ^ (v - 1) * k
					local attendu = math.ceil(exact - 1e-9)
					local pv = Ennemis.pvInitial(r, mob.pvBase, diviseur, v, k, 1)
					t.verifier(pv == attendu, `{mobId}, {id}, vague {v}, k = {k} : {pv}, {attendu} attendu`)
					cas += 1
				end
			end
		end
	end
	t.verifier(cas == 8 * 115 * 4, `{cas} cas balayés`)
end

-- Une vraie partie : chaque ennemi apparu porte les PV et la prime de sa vague.
do
	local etat = Outils.partie(nil, 11)
	local vus = 0
	while etat.phase ~= "finie" do
		Partie.pas(etat)
		for _, e in ipairs(Partie.vider(etat)) do
			if e.type == "spawn" then
				local ennemi = Outils.ennemi(etat, e.id)
				t.verifier(ennemi ~= nil, "ennemi apparu absent du tableau")
				if ennemi then
					local table_ = if e.mob == "mob_space_comete" then COMETE else METEORITE
					t.verifier(
						ennemi.pvMax == table_[ennemi.vague],
						`{e.mob}, vague {ennemi.vague} : {ennemi.pvMax} PV`
					)
					t.verifier(ennemi.prime == math.ceil(ennemi.pvMax / 5), `prime de {e.mob}`)
					vus += 1
				end
			end
		end
	end
	t.verifier(vus >= 7 + 8 + 9 + 10 + 11, `{vus} ennemis contrôlés : au moins les 5 vagues finies`)
end

-- Le journal paie ce que l'ennemi portait : la prime de mort est celle de sa vague.
do
	local etat = Outils.partie(nil, 4)
	local journal = Outils.jouer(etat, 100000, Outils.tueur(1))
	local vagueDe: { [number]: number } = {}
	local mobDe: { [number]: string } = {}
	local courante = 0
	local morts = 0
	for _, e in ipairs(journal) do
		if e.type == "vagueDebut" then
			courante = e.vague
		elseif e.type == "spawn" then
			vagueDe[e.id] = courante
			mobDe[e.id] = if e.genre == "normal" then e.mob else e.genre
		elseif e.type == "mort" and mobDe[e.id] == "mob_space_meteorite" then
			morts += 1
			t.verifier(e.prime == PRIMES[vagueDe[e.id]], `prime {e.prime} en vague {vagueDe[e.id]}`)
		end
	end
	t.verifier(morts > 50, `{morts} morts contrôlées`)
end

-- ── Prime identique dans les 3 mondes ────────────────────────────────────────────────────────────────

-- Même partie, rejouée en Terre et en Eau : PV, primes et empreinte ne bougent pas, seul l'affichage ×f change.
do
	local primes: { [string]: string } = {}
	local empreintes: { [string]: number } = {}
	for _, monde in ipairs({ "space", "earth", "water" }) do
		local r = Outils.resolue(Outils.config(function(c)
			c.SousMaps[Outils.STATION].monde = monde
		end))
		local etat = Outils.partie(r, 9)
		local liste: { number } = {}
		for _, e in ipairs(Outils.jouer(etat, 100000, Outils.tueur(7))) do
			if e.type == "mort" then
				table.insert(liste, e.prime)
			end
		end
		t.verifier(#liste > 100, `{monde} : {#liste} morts`)
		primes[monde] = table.concat(liste, ",")
		empreintes[monde] = Partie.empreinte(etat)
	end
	t.verifier(primes.earth == primes.space, "primes différentes en Terre")
	t.verifier(primes.water == primes.space, "primes différentes en Eau")
	t.verifier(
		empreintes.earth == empreintes.space and empreintes.water == empreintes.space,
		"parties différentes selon le monde"
	)
end

-- Facteurs faussés : le pas n'en lit aucun, un facteur changé ne change pas la partie.
do
	local etat = Outils.partie(
		Outils.resolue(Outils.config(function(c)
			c.Mondes.space.facteur = 7
		end)),
		9
	)
	local reference = Outils.partie(nil, 9)
	Outils.jouer(etat, 40000)
	Outils.jouer(reference, 40000)
	t.verifier(Partie.empreinte(etat) == Partie.empreinte(reference), "le facteur de monde entre dans le pas")
end

-- Sur le banc, les 3 mondes réels : Météorite, Pillard, Poisson-Lanterne ont la même fiche, donc la même prime à toute vague.
do
	local banc: any = Banc.construire("lancement")
	local CAS = {
		{ "map_space_station", "mob_space_meteorite", "space" },
		{ "map_earth_prairie", "mob_earth_pillard", "earth" },
		{ "map_water_lagon", "mob_water_lanterne", "water" },
	}
	for v = 1, 20 do
		local attendu = PRIMES[v]
		for _, cas in ipairs(CAS) do
			local r = Stats.resoudre(banc, cas[1], {})
			local mob = banc.Mobs[cas[2]]
			t.verifier(mob ~= nil, `{cas[2]} absent du banc`)
			local pv = Ennemis.pvInitial(r, mob.pvBase, 1, v, 1, 1)
			t.verifier(pv == METEORITE[v], `{cas[2]}, vague {v} : {pv} PV à l'échelle Monde 1`)
			t.verifier(Ennemis.prime(r, pv) == attendu, `{cas[2]}, vague {v} : prime différente`)
			-- Le joueur voit PV ×f, comme le demande le cahier, et la même prime partout.
			local affiche = Stats.affiche(banc, cas[3] :: Types.MondeId, "pvBase", pv)
			t.verifier(math.abs(affiche - pv * banc.Mondes[cas[3]].facteur) < 1e-9, "PV affiché sans son facteur")
			t.verifier(Stats.affiche(banc, cas[3] :: Types.MondeId, "prime", attendu) == attendu, "prime affichée ×f")
		end
	end
end

t.fin()
