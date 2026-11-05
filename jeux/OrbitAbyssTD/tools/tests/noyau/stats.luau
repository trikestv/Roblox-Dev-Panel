--!strict
-- stats : Config vers Resolue. Formules de niveau de ARCHITECTURE §4.7, durées en pas, puissances, index, affichage ×f.
-- Le banc sert de jeu de données complet tant que la config n'a que 5 tours : voir tests/config/banc.luau.
local Banc = require("../../banc/Config")
local Config = require("@game/ReplicatedStorage/Config")
local Stats = require("@game/ReplicatedStorage/Noyau/Stats")
local Types = require("@game/ReplicatedStorage/Noyau/Types")

local Aide = require("../Aide")
local Outils = require("./Outils")

local t = Aide.test("stats")

local banc: any = Banc.construire("lancement")

local function proche(a: number, b: number, marge: number?): boolean
	return math.abs(a - b) <= (marge or 1e-9)
end

-- ── Durées et constantes résolues ────────────────────────────────────────────────────────────────────

do
	local r = Outils.resolue()
	t.verifier(r.temps.dt == 0.05, "pas de 0,05 s")
	t.verifier(r.temps.preparationPas == 400 and r.temps.pausePas == 200, "délais de 20 s et 10 s")
	t.verifier(r.temps.tickPVPas == 10, "tick de PV de 0,5 s")
	t.verifier(r.temps.essaimPas == 5 and r.temps.minuteurPas == 0, "essaim, minuteur")
	t.verifier(r.phases.immerge.cyclePas == 120 and r.phases.immerge.surfacePas == 80, "phase de 2 s sur 6")
	t.verifier(r.phases.fouisseur.cyclePas == 120, "fouisseur")
	t.verifier(r.phases.rapide == nil, "phase sur un trait sans mécanique")
	t.verifier(r.multZone == 0.5 and r.multVolant == 0.5, "multiplicateurs de trait")
	t.verifier(r.sousMap.id == Outils.STATION and r.difficulte.id == "facile", "sous-map et difficulté")
	t.verifier(r.boss.id == "boss_space_foreuse", "boss de la sous-map")
	t.verifier(#r.chemin.px == 318 and r.chemin.longueur == 316, "chemin échantillonné")
	t.verifier(Stats.enPas(0.6, 0.05) == 12, "enPas arrondit le flottant")
end

-- Puissances par produits, une par vague, jamais de ^ dans le pas.
do
	local r = Outils.resolue()
	t.verifier(#r.multPVParVague == 20 and #r.multArmureParVague == 20, "une entrée par vague")
	t.verifier(r.multPVParVague[1] == 1 and r.multArmureParVague[1] == 1, "1 en vague 1")
	for v = 1, 20 do
		t.verifier(proche(r.multPVParVague[v], 1.11 ^ (v - 1)), `multPV de la vague {v}`)
		t.verifier(proche(r.multArmureParVague[v], 1.06 ^ (v - 1)), `multArmure de la vague {v}`)
	end
end

-- Surcharges par sous-map (LAC-07).
do
	local cfg = Outils.config(function(c)
		c.SousMaps[Outils.STATION].equilibrage = { croissancePV = 2, cashDepart = 900, viesMiniBoss = 7 }
	end)
	local r = Outils.resolue(cfg)
	t.verifier(r.multPVParVague[3] == 4, "croissancePV de la sous-map")
	local etat = Outils.partie(r)
	t.verifier(etat.joueurs[1].cash == 900, "cashDepart de la sous-map")
	t.verifier(Outils.poser(etat, "mob_space_meteorite", 10, "miniBoss").viesFuite == 7, "viesMiniBoss de la sous-map")
end

-- ── Index du réseau : triés, boss compris, mêmes des deux côtés ──────────────────────────────────────

do
	local r = Outils.resolue()
	t.verifier(table.find(r.indexMobs, "boss_space_foreuse") ~= nil, "le boss hors de l'index")
	t.verifier(#r.indexMobs == 9, `{#r.indexMobs} entrées, 8 mobs et 1 boss`)
	for i = 2, #r.indexMobs do
		t.verifier(r.indexMobs[i - 1] < r.indexMobs[i], "indexMobs non trié")
	end
	t.verifier(table.concat(r.indexCapacites, ",") == "cap_foreuse_a,cap_foreuse_b", "indexCapacites")
	local deux = Outils.resolue()
	t.verifier(table.concat(r.indexMobs, ",") == table.concat(deux.indexMobs, ","), "index instable")
	-- Un Légendaire dans un deck ajoute sa capacité, triée.
	local legendaire = Stats.resoudre(banc, "map_space_station", { { "tour_space_supernova" } })
	t.verifier(#legendaire.indexCapacites == 3, "capacité de Légendaire hors de l'index")
	for i = 2, #legendaire.indexCapacites do
		t.verifier(legendaire.indexCapacites[i - 1] < legendaire.indexCapacites[i], "indexCapacites non trié")
	end
end

-- Cellules : mêmes comptes que Stats.cellulesPosables.
do
	local r = Outils.resolue()
	local libres, chemin = 0, 0
	for _, c in ipairs(r.cellules) do
		libres += if c == 0 then 1 else 0
		chemin += if c == 1 then 1 else 0
	end
	t.verifier(#r.cellules == 480, "24 × 20 cellules")
	t.verifier(libres == Stats.cellulesPosables(Config, r.sousMap), `{libres} cellules libres`)
	t.verifier(chemin > 0 and libres + chemin == 480, "chemin et libres couvrent la grille")
	local avecZones = Stats.resoudre(banc, "map_earth_volcan", {})
	local lave = 0
	for _, c in ipairs(avecZones.cellules) do
		lave += if c == 3 then 1 else 0
	end
	t.verifier(lave > 0, "zones de lave absentes des cellules")
end

-- ── Fiches par niveau : les nombres de §4.7 ──────────────────────────────────────────────────────────

-- Tour d'un gabarit dans le banc, fiche résolue.
local function fiche(gabarit: string): Types.FicheResolue
	for _, id in ipairs(Stats.clesTriees(banc.Tours)) do
		local tour = banc.Tours[id]
		if tour.gabarit == gabarit and tour.monde == "space" and not tour.supplementaire then
			return Stats.resoudre(banc, "map_space_station", { { id } }).fiches[id]
		end
	end
	error(`gabarit {gabarit} absent du banc`)
end

local N5: { { any } } = {
	{ "rapide", 12.2, 0.05 }, -- 20 tirs/s, plancher de cooldown
	{ "sniper", 307, 1.68 },
	{ "lourde", 614, 1.40 },
	{ "legendaire", 858, 0.47 },
}
for _, cas in ipairs(N5) do
	local niveau = fiche(cas[1]).niveaux[6]
	local cooldown = niveau.cooldownPas * 0.05
	t.verifier(proche(niveau.degats, cas[2], cas[2] * 0.002), `{cas[1]} N5 : {niveau.degats} dégâts`)
	t.verifier(proche(cooldown, cas[3], 0.005), `{cas[1]} N5 : {cooldown} s`)
end

-- Le DPS vaut exactement d0 ÷ c0 × m, plancher ou non : le surplus de cadence passe en dégâts.
for _, gabarit in ipairs({ "starter", "rapide", "sniper", "lourde", "antiair", "legendaire", "zone", "chaine" }) do
	local f = fiche(gabarit)
	local combat: any = f.combat
	local dps0 = combat.degats / combat.cooldownS
	for l = 1, 6 do
		local niveau = f.niveaux[l]
		local dps = niveau.degats / (niveau.cooldownPas * 0.05)
		local attendu = dps0 * Config.Ameliorations.niveaux[l].multDps
		t.verifier(proche(dps, attendu, attendu * 1e-5), `{gabarit} N{l - 1} : {dps} DPS, {attendu} attendus`)
		t.verifier(niveau.cooldownPas >= 1 - 1e-9, `{gabarit} N{l - 1} : plus d'un tir par pas`)
	end
end

-- dpsNominal et la fiche résolue parlent du même tir : Validation et le pas ne divergent pas.
do
	for _, id in ipairs(Stats.clesTriees(Config.Tours)) do
		local tour = Config.Tours[id]
		local f = Stats.resoudre(Config, Outils.STATION, { { id } }).fiches[id]
		if f.combat.forme == "mono" and f.gabarit.id ~= "controle" and f.gabarit.id ~= "etourdissement" then
			for l = 1, 6 do
				local nominal = Stats.dpsNominal(Config, tour, l - 1, false) :: number
				local niveau = f.niveaux[l]
				local dps = niveau.degats / (niveau.cooldownPas * 0.05)
				t.verifier(proche(dps, nominal, nominal * 1e-5), `{id} N{l - 1} : {dps} contre {nominal}`)
			end
		end
	end
end

-- Starter : coût des améliorations, portée, perk et ultime.
do
	local f = fiche("starter")
	local couts = { 240, 450, 750, 1200, 2100, 0 }
	local total = 300
	for l, cout in ipairs(couts) do
		t.verifier(f.niveaux[l].coutAmelioration == cout, `coût depuis N{l - 1} : {f.niveaux[l].coutAmelioration}`)
		total += cout
	end
	t.verifier(total == 5040, "coût cumulé × 16,8")
	t.verifier(proche(f.niveaux[1].portee, 14) and proche(f.niveaux[3].portee, 15.4), "portée +10 % au N2")
	t.verifier(proche(f.niveaux[4].portee, 17.4), `perk N3, portée +2 : {f.niveaux[4].portee}`)
	t.verifier(proche(f.niveaux[5].portee, 14 * 1.21 + 2), "portée +10 % au N4, perk compris")
	t.verifier(f.niveaux[5].effets.tir == nil and #f.niveaux[6].effets.tir == 1, "ultime au N5 seulement")
	t.verifier(f.niveaux[6].effets.tir[1].tous == 6, "tous conservé")
	t.verifier(f.niveaux[1].effets.permanent == nil, "modifie résolu dans les stats, pas en effet")
end

-- Effets : valeur du niveau, durées en pas, filtres et seuils conservés.
do
	local controle = fiche("controle")
	local base, ultime = controle.niveaux[1].effets.impact[1], controle.niveaux[6].effets.impact[1]
	t.verifier(base.verbe == "ralentit" and base.valeurs.pct == 0.35, "ralenti du N0")
	t.verifier(ultime.valeurs.pct == 0.55, "ralenti du N5")
	t.verifier(base.valeurs.duree == 40, `durée en pas : {base.valeurs.duree}`)
	t.verifier(controle.niveaux[1].cibles == 3, "Contrôle : 3 cibles")
	t.verifier(controle.niveaux[4].cibles == 5, `perk N3, +2 cibles : {controle.niveaux[4].cibles}`)
	local ferme = fiche("ferme")
	t.verifier(ferme.niveaux[1].effets.finVague[1].valeurs.montant == 150, "revenu de la Ferme au N0")
	t.verifier(ferme.niveaux[6].effets.finVague[1].valeurs.montant == 1600, "revenu de la Ferme au N5")
	local piege = fiche("piege")
	t.verifier(piege.niveaux[1].degats == 40 and piege.niveaux[1].charges == 3, "Piège au N0")
	t.verifier(piege.niveaux[6].degats == 400 and piege.niveaux[6].charges == 6, "Piège au N5")
	local sniper = fiche("sniper")
	t.verifier(sniper.niveaux[1].perce == 1 and sniper.niveaux[4].perce == 3, "perce 1 puis 3 au N3")
	local lourde = fiche("lourde")
	t.verifier(lourde.niveaux[1].ignoreArmure == 0.5 and lourde.niveaux[4].ignoreArmure == 0.75, "Lourde : ignore")
	local etourdit = fiche("etourdissement")
	t.verifier(
		proche(etourdit.niveaux[6].cooldownPas * 0.05, 3),
		`cooldown -25 % au N5 : {etourdit.niveaux[6].cooldownPas}`
	)
end

-- Écarts : gain et perte d'une tour par rapport à sa fiche (LAC-39).
do
	local cfg = Outils.config(function(c)
		c.Tours.tour_space_drone_laser.ecarts = { degats = 0.1, portee = -0.1 }
	end)
	local f = Outils.resolue(cfg).fiches.tour_space_drone_laser
	local sansEcart = Outils.resolue().fiches.tour_space_drone_laser
	t.verifier(proche(f.niveaux[1].degats, sansEcart.niveaux[1].degats * 1.1), "écart de dégâts")
	t.verifier(proche(f.niveaux[1].portee, sansEcart.niveaux[1].portee * 0.9), "écart de portée")
end

-- Les 12 sous-maps et les 57 tours du banc se résolvent, sans NaN.
do
	local tours = Stats.clesTriees(banc.Tours)
	for _, id in ipairs(Stats.clesTriees(banc.SousMaps)) do
		local r = Stats.resoudre(banc, id, { tours })
		t.verifier(#r.multPVParVague == r.difficulte.vagues, `{id} : une entrée par vague`)
		t.verifier(r.chemin.longueur > 0, `{id} : chemin`)
		t.verifier(#r.seuilsBoss >= 1, `{id} : aucun seuil de boss`)
		for i = 2, #r.seuilsBoss do
			t.verifier(r.seuilsBoss[i - 1].pct >= r.seuilsBoss[i].pct, `{id} : seuils non décroissants`)
		end
	end
	local r = Stats.resoudre(banc, "map_space_station", { tours })
	for _, id in ipairs(tours) do
		for _, niveau in ipairs(r.fiches[id].niveaux) do
			t.verifier(niveau.degats == niveau.degats and niveau.cooldownPas == niveau.cooldownPas, `{id} : NaN`)
		end
	end
end

-- ── Seuils du boss ───────────────────────────────────────────────────────────────────────────────────

do
	local r = Outils.resolue()
	t.verifier(#r.seuilsBoss == 3, "3 seuils pour la Foreuse")
	t.verifier(r.seuilsBoss[1].pct == 0.75 and r.seuilsBoss[1].capacite == "cap_foreuse_b", "seuil de 75 %")
	t.verifier(r.seuilsBoss[2].pct == 0.5 and r.seuilsBoss[2].capacite == "cap_foreuse_a", "seuil de 50 %")
	t.verifier(r.seuilsBoss[3].pct == 0.25 and r.seuilsBoss[3].capacite == "cap_foreuse_b", "seuil de 25 %")
	t.verifier(r.seuilsBoss[2].effet.valeurs.duree == 80, "accélération de 4 s, en pas")
	t.verifier(r.seuilsBoss[1].effet.valeurs.mob == "mob_space_meteorite", "mob invoqué")
end

-- ── Affichage ×f : une seule fois, sur un champ classé, jamais sur le monétaire ──────────────────────

t.verifier(Stats.affiche(Config, "space", "degats", 10) == 10, "×1 en Espace")
t.verifier(proche(Stats.affiche(Config, "earth", "degats", 10), 22), "×2,2 en Terre")
t.verifier(proche(Stats.affiche(Config, "water", "pvBase", 10), 45), "×4,5 en Eau")
t.verifier(Stats.affiche(Config, "water", "prime", 10) == 10, "la prime n'a pas de facteur")
t.verifier(Stats.affiche(Config, "earth", "cout", 300) == 300, "un coût n'a pas de facteur")
t.verifier(Stats.affiche(Config, "earth", "vitesse", 8) == 8, "une vitesse n'a pas de facteur")

t.fin()
