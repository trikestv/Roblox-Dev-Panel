--!strict
-- ennemis : un test par trait, armure par vague, DoT, régénération, morts, seuils de boss (ARCHITECTURE §4.3, §4.6, §4.7).
local Config = require("@game/ReplicatedStorage/Config")
local Ennemis = require("@game/ReplicatedStorage/Noyau/Ennemis")
local Partie = require("@game/ReplicatedStorage/Noyau/Partie")
local Types = require("@game/ReplicatedStorage/Noyau/Types")

local Aide = require("../Aide")
local Outils = require("./Outils")

local t = Aide.test("ennemis")

local function proche(a: number, b: number): boolean
	return math.abs(a - b) < 1e-9
end

-- Avance de n pas sans laisser l'automate lancer une vague : les tests posent leurs ennemis eux-mêmes.
local function avancer(etat: Types.Etat, pas: number)
	Partie.commander(etat, { type = "tenirPhase", actif = true })
	for _ = 1, pas do
		Partie.pas(etat)
	end
end

-- ── Fiches ───────────────────────────────────────────────────────────────────────────────────────────

do
	local etat = Outils.partie()
	-- Chaque mob d'Espace, tel que la table §6.4 l'écrit, vitesses de Facile.
	local FICHES: { { any } } = {
		{ "mob_space_meteorite", 10, 8, 2, 0 },
		{ "mob_space_comete", 6, 13, 1, 0 },
		{ "mob_space_croiseur", 15, 7, 3, 0 },
		{ "mob_space_drone_furtif", 8, 9, 2, 0 },
		{ "mob_space_essaim_debris", 3, 10, 1, 0 }, -- 10 ÷ 4, arrondi au-dessus
		{ "mob_space_chasseur", 8, 10, 2, 0 },
		{ "mob_space_vaisseau_mere", 20, 6, 3, 0 },
		{ "mob_space_sentinelle", 20, 5, 4, 3 },
	}
	for _, f in ipairs(FICHES) do
		local e = Outils.poser(etat, f[1], 1)
		t.verifier(e.pv == f[2] and e.pvMax == f[2], `{f[1]} : {e.pv} PV`)
		t.verifier(e.vBase == f[3], `{f[1]} : vitesse {e.vBase}`)
		t.verifier(e.vMin == f[3] * 0.2, `{f[1]} : plancher {e.vMin}`)
		t.verifier(e.viesFuite == f[4], `{f[1]} : {e.viesFuite} vies`)
		t.verifier(e.armure == f[5], `{f[1]} : armure {e.armure}`)
		t.verifier(e.multControle == 1 and e.genre == "normal", `{f[1]} : mob normal`)
		t.verifier(e.s == 0 and e.i == 1, `{f[1]} : né à l'entrée`)
	end
end

-- Drapeaux des traits, lus depuis Trait.mecanique.
do
	local etat = Outils.partie()
	local furtif = Outils.poser(etat, "mob_space_drone_furtif", 1)
	local volant = Outils.poser(etat, "mob_space_chasseur", 1)
	local sentinelle = Outils.poser(etat, "mob_space_sentinelle", 1)
	local meteorite = Outils.poser(etat, "mob_space_meteorite", 1)
	t.verifier(furtif.cache and not furtif.volant, "Drone Furtif caché")
	t.verifier(volant.volant and not volant.cache, "Chasseur volant")
	t.verifier(sentinelle.bouclier and sentinelle.armure > 0, "Sentinelle : bouclier et armure")
	t.verifier(not (meteorite.cache or meteorite.volant or meteorite.bouclier), "Météorite sans trait")
	t.verifier(meteorite.regen == 0 and meteorite.cycle == nil, "Météorite sans mécanique")
end

-- Armure A0 × 1,06^(v-1), par produits, sur Sentinelle.
do
	local etat = Outils.partie()
	for v = 1, 20 do
		local e = Outils.poser(etat, "mob_space_sentinelle", v)
		t.verifier(math.abs(e.armure - 3 * 1.06 ^ (v - 1)) < 1e-9, `armure de la vague {v} : {e.armure}`)
	end
end

-- Mini-boss : PV ×3, vitesse ×0,8, 20 vies, ratio de boss, jamais de cinématique.
do
	local etat = Outils.partie()
	local e = Outils.poser(etat, "mob_space_meteorite", 10, "miniBoss")
	t.verifier(e.pv == 26 * 3, `mini-boss à {e.pv} PV`)
	t.verifier(proche(e.vBase, 6.4), `mini-boss à {e.vBase} studs/s`)
	t.verifier(e.viesFuite == 20, "mini-boss à 20 vies")
	t.verifier(e.prime == 16, `prime de mini-boss {e.prime}`)
	t.verifier(e.multControle == 8 / 15, "ratio de boss sur un mini-boss")
	t.verifier(not etat.gel, "un mini-boss ne gèle rien")
end

-- Boss : ×6 sur les PV déjà mis à l'échelle, 100 vies, vitesse 4, seuils décroissants.
do
	local etat = Outils.partie()
	local e = Outils.poser(etat, "boss_space_foreuse", 20, "boss")
	t.verifier(e.pv == 73 * 6, `boss à {e.pv} PV`)
	t.verifier(e.vBase == 4 and e.viesFuite == 100, "boss : vitesse et vies")
	t.verifier(e.multControle == 8 / 15, "ratio de boss")
	t.verifier(#e.seuils == 3 and e.seuils[1].pct == 0.75, "seuils du boss")
	t.verifier(e.seuils ~= etat.cfg.seuilsBoss, "seuils partagés avec la Resolue")
end

-- ── Régénération, 2 %/s par tick de 0,5 s ────────────────────────────────────────────────────────────

do
	local etat = Outils.partie()
	local e = Outils.poser(etat, "mob_space_vaisseau_mere", 1)
	e.vBase, e.vMin = 0, 0
	e.pv = 10 -- 20 PV max : 0,2 PV par tick
	avancer(etat, 9)
	t.verifier(e.pv == 10, "rien avant le tick")
	avancer(etat, 1)
	t.verifier(proche(e.pv, 10.2), `tick de régénération : {e.pv}`)
	avancer(etat, 10)
	t.verifier(proche(e.pv, 10.4), `une seconde : 2 % de plus : {e.pv}`)
	e.pv = 19.95
	avancer(etat, 10)
	t.verifier(e.pv == 20, `plafonné à pvMax : {e.pv}`)
	e.pv = 0
	avancer(etat, 10)
	t.verifier(Outils.ennemi(etat, e.id) == nil, "un mort ne se régénère pas")
end

-- ── Phase : immergé et fouisseur, 4 s en surface, 2 s en phase, déphasage propre à chacun ────────────

do
	local cfg = Outils.config(function(c)
		c.Mobs.mob_space_chasseur.traits = { "immerge" }
		c.Mobs.mob_space_croiseur.traits = { "fouisseur" }
	end)
	local etat = Outils.partie(Outils.resolue(cfg), 9)
	local plonge = Outils.poser(etat, "mob_space_chasseur", 1)
	local fouit = Outils.poser(etat, "mob_space_croiseur", 1)
	local autre = Outils.poser(etat, "mob_space_chasseur", 1)
	t.verifier(plonge.cycle == "immerge" and fouit.cycle == "fouisseur", "cycle lu du trait")
	t.verifier(plonge.dephasage ~= autre.dephasage, "déphasage commun à deux immergés")
	local phase, bascules = 0, 0
	local avant = Ennemis.enPhase(etat.cfg, plonge, 0)
	for n = 1, 1200 do
		local en = Ennemis.enPhase(etat.cfg, plonge, n)
		phase += if en then 1 else 0
		bascules += if en ~= avant then 1 else 0
		avant = en
	end
	t.verifier(phase == 400, `{phase} pas en phase sur 1 200, 400 attendus`)
	t.verifier(bascules == 20, `{bascules} bascules sur 10 cycles`)
	t.verifier(
		not Ennemis.enPhase(etat.cfg, Outils.poser(etat, "mob_space_meteorite", 1), 0),
		"sans cycle : jamais en phase"
	)
end

-- ── DoT : tick commun, 8 ticks par instance, suspendu en phase ───────────────────────────────────────

-- Pose une instance au pas `depart` et compte les ticks qui entament les PV.
local function ticks(depart: number): number
	local etat = Outils.partie()
	avancer(etat, depart)
	local e = Outils.poser(etat, "mob_space_meteorite", 1)
	e.vBase, e.vMin = 0, 0
	e.pv, e.pvMax = 1000, 1000
	e.dots = { { source = 1, taux = 3, fin = etat.n + 80 } }
	local compte, avant = 0, e.pv
	for _ = 1, 200 do
		avancer(etat, 1)
		if e.pv ~= avant then
			compte += 1
			t.verifier(proche(avant - e.pv, 1.5), `tick de {avant - e.pv}, 1,5 attendu`)
			avant = e.pv
		end
	end
	t.verifier(#e.dots == 0, "instance échue encore présente")
	return compte
end
for _, depart in ipairs({ 10, 11, 13, 19, 20 }) do
	t.verifier(ticks(depart) == 8, `DoT posé en n = {depart} : {ticks(depart)} ticks`)
end

-- 3 piles additives ; sur volant ×0,5 ; armure et bouclier sans effet.
do
	local etat = Outils.partie()
	local e = Outils.poser(etat, "mob_space_sentinelle", 1)
	e.vBase, e.vMin = 0, 0
	e.pv, e.pvMax = 1000, 1000
	for _ = 1, 3 do
		table.insert(e.dots, { source = 1, taux = 3, fin = 80 })
	end
	avancer(etat, 10)
	t.verifier(proche(e.pv, 1000 - 3 * 1.5), `3 piles sur une Sentinelle : {e.pv}`)
	local v = Outils.poser(etat, "mob_space_chasseur", 1)
	v.vBase, v.vMin = 0, 0
	v.pv, v.pvMax = 1000, 1000
	v.dots = { { source = 1, taux = 3, fin = 80 } }
	avancer(etat, 10)
	t.verifier(proche(v.pv, 1000 - 0.75), `DoT sur volant : {v.pv}`)
end

-- En phase : le DoT ne mord pas, et sa durée court (LAC-17).
do
	local cfg = Outils.config(function(c)
		c.Mobs.mob_space_chasseur.traits = { "immerge" }
	end)
	local etat = Outils.partie(Outils.resolue(cfg), 9)
	local e = Outils.poser(etat, "mob_space_chasseur", 1)
	e.vBase, e.vMin = 0, 0
	e.pv, e.pvMax = 1000, 1000
	e.dots = { { source = 1, taux = 4, fin = 600 } }
	local attendus = 0
	for _ = 1, 600 do
		local n = etat.n + 1
		if n % 10 == 0 and not Ennemis.enPhase(etat.cfg, e, n) then
			attendus += 1
		end
		avancer(etat, 1)
	end
	t.verifier(attendus > 0 and attendus < 60, `{attendus} ticks hors phase sur 60`)
	t.verifier(proche(e.pv, 1000 - attendus * 2), `DoT suspendu en phase : {e.pv}, {attendus} ticks attendus`)
	t.verifier(#e.dots == 0, "la durée ne court pas en phase")
end

-- ── Morts ────────────────────────────────────────────────────────────────────────────────────────────

do
	local etat = Outils.partie()
	local a = Outils.poser(etat, "mob_space_meteorite", 1)
	local b = Outils.poser(etat, "mob_space_comete", 1)
	local c = Outils.poser(etat, "mob_space_croiseur", 1)
	Partie.vider(etat)
	b.pv = 0
	avancer(etat, 1)
	t.verifier(#etat.ennemis == 2 and etat.ennemis[1] == a and etat.ennemis[2] == c, "compaction stable")
	t.verifier(etat.restants[1] == 2 and etat.tues[1] == 1, "compteurs de la vague")
	local mort = Partie.vider(etat)[1]
	t.verifier(mort ~= nil and mort.type == "mort" and mort.id == b.id, "événement mort")
	if mort and mort.type == "mort" then
		t.verifier(mort.prime == 2, `prime {mort.prime} : ceil(6 ÷ 5)`)
	end
end

-- ── Boss : capacités à leur seuil, dans l'ordre, une seule fois ──────────────────────────────────────

do
	local etat = Outils.partie()
	local boss = Outils.poser(etat, "boss_space_foreuse", 20, "boss")
	Outils.placer(boss, 100)
	Partie.vider(etat)
	local pvMax = boss.pvMax

	boss.pv = pvMax * 0.76
	avancer(etat, 1)
	t.verifier(#Partie.vider(etat) == 0, "rien au-dessus de 75 %")

	-- Seuil 0,75 : 4 Météorites invoquées sur le boss, sans prime, en plus de la vague.
	boss.pv = pvMax * 0.75
	avancer(etat, 1)
	local j = Partie.vider(etat)
	t.verifier(Outils.compter(j, "capacite") == 1, "capacité à 75 %")
	local premiere = j[1]
	t.verifier(premiere.type == "capacite" and premiere.capacite == "cap_foreuse_b", "capacité B à 75 %")
	t.verifier(premiere.type == "capacite" and premiere.source == boss.id, "capacité sans sa source")
	t.verifier(etat.restants[20] == 5 and etat.effectifs[20] == 5, "invoqués comptés dans la vague")
	Partie.commander(etat, { type = "tenirPhase", actif = false })
	local s = boss.s
	Partie.pas(etat)
	j = Partie.vider(etat)
	t.verifier(Outils.compter(j, "spawn") == 4, `{Outils.compter(j, "spawn")} invoqués apparus`)
	t.verifier(#etat.ennemis == 5, "boss et invoqués")
	for k = 2, 5 do
		local e = etat.ennemis[k]
		t.verifier(e.prime == 0 and e.mob == "mob_space_meteorite", "invoqué sans prime")
		t.verifier(math.abs(e.s - s) < 2, `invoqué né sur le boss : {e.s} contre {s}`)
		t.verifier(e.pv == 73, `invoqué aux PV de la vague : {e.pv}`)
	end

	-- Seuil 0,5 : accélère de 40 % pendant 4 s.
	boss.pv = pvMax * 0.5
	avancer(etat, 1)
	j = Partie.vider(etat)
	local seconde = j[1]
	t.verifier(seconde.type == "capacite" and seconde.capacite == "cap_foreuse_a", "capacité A à 50 %")
	t.verifier(boss.accVal == 0.4 and boss.accFin == etat.n + 80, `accélération jusqu'à {boss.accFin}`)

	-- Un seul coup qui traverse un seuil ne le rejoue pas ; un coup qui en traverse deux joue les deux, dans l'ordre.
	avancer(etat, 1)
	t.verifier(Outils.compter(Partie.vider(etat), "capacite") == 0, "seuil rejoué")
	t.verifier(#boss.seuils == 1, "seuil restant")
end

-- Un coup de 100 % à 20 % déclenche 75, 50 et 25 dans l'ordre décroissant ; maxVivants borne l'invocation.
do
	local cfg = Outils.config(function(c)
		c.Boss.boss_space_foreuse.capacites[2].effets[1].valeurs.maxVivants = 5
	end)
	local etat = Outils.partie(Outils.resolue(cfg), 1)
	local boss = Outils.poser(etat, "boss_space_foreuse", 20, "boss")
	Partie.vider(etat)
	boss.pv = boss.pvMax * 0.2
	avancer(etat, 1)
	local noms: { string } = {}
	for _, e in ipairs(Partie.vider(etat)) do
		if e.type == "capacite" then
			table.insert(noms, e.capacite)
		end
	end
	t.verifier(
		table.concat(noms, ",") == "cap_foreuse_b,cap_foreuse_a,cap_foreuse_b",
		`ordre {table.concat(noms, ",")}`
	)
	t.verifier(#etat.file == 5, `{#etat.file} invoqués en file, plafond de 5`)
end

-- La config réelle garde ses valeurs : un test ne fausse rien.
t.verifier(table.isfrozen(Config.Mobs.mob_space_comete), "Config dégelée")

t.fin()
