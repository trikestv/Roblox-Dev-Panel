--!strict
-- etape3 : le critère de ARCHITECTURE §12. Station Orbitale sans tour : 6 + v corps, fuites, défaite attendue.
-- Chaque attendu se recalcule ici depuis le cahier et la config : le test ne relit pas ce que le noyau a décidé.
local Config = require("@game/ReplicatedStorage/Config")
local Partie = require("@game/ReplicatedStorage/Noyau/Partie")

local Aide = require("../Aide")
local Outils = require("./Outils")

local t = Aide.test("étape 3")

local METEORITE = Config.Mobs.mob_space_meteorite
local COMETE = Config.Mobs.mob_space_comete
local STATION = Config.SousMaps[Outils.STATION]
local LONGUEUR = 316 -- 4 × 64 + 3 × 20
local VAGUES = 20 -- table 4.4
local DT = 0.05

t.verifier(STATION.difficulte == "facile", "Station n'est plus la sous-map Facile")

local function corps(v: number): number
	return 6 + v -- cahier l.131
end

-- Pas entre deux corps de la vague v : 2,5 s en vague 1, 0,6 s en vague 20 (DECISIONS, loi de vague).
local function espacementPas(v: number): number
	return math.round((2.5 + (0.6 - 2.5) * (v - 1) / (VAGUES - 1)) / DT)
end

-- Découpe un journal en vagues : { spawns, fuites } par numéro, chaque ligne gardant le pas et le mob.
type Ligne = { n: number, id: number, mob: string, genre: string }
type ParVague = { spawns: { Ligne }, fuites: { number }, debut: number, fin: number? }

local function lire(journal: { any }): ({ [number]: ParVague }, { [number]: Ligne })
	local vagues: { [number]: ParVague } = {}
	local parId: { [number]: Ligne } = {}
	local courante = 0
	for _, e in ipairs(journal) do
		if e.type == "vagueDebut" then
			courante = e.vague
			vagues[courante] = { spawns = {}, fuites = {}, debut = e.n, fin = nil }
		elseif e.type == "vagueFin" then
			vagues[e.vague].fin = e.n
		elseif e.type == "spawn" then
			local ligne = { n = e.n, id = e.id, mob = e.mob, genre = e.genre }
			table.insert(vagues[courante].spawns, ligne)
			parId[e.id] = ligne
		elseif e.type == "fuite" then
			table.insert(vagues[courante].fuites, e.id)
		end
	end
	return vagues, parId
end

-- ── Partie réelle : 20 graines, la défaite tombe sur les fuites ──────────────────────────────────────

for graine = 1, 20 do
	local etat = Outils.partie(nil, graine)
	local journal = Outils.jouer(etat, 40000)
	local vagues, parId = lire(journal)
	local nom = `graine {graine}`

	-- Défaite attendue, immédiate, sans un seul kill.
	local r = etat.resultat
	t.verifier(etat.phase == "finie" and r ~= nil, `{nom} : partie non terminée`)
	if r then
		t.verifier(not r.victoire and r.cause == "vies" and r.vies == 0, `{nom} : résultat {r.cause}, {r.vies} vies`)
		-- Avant la vague 6 : 48 vies sur les 3 premières, 42 au plus sur les 4 et 5, soit 90. Tout en Comètes dès la 4, la vague 7.
		t.verifier(r.vague >= 6 and r.vague <= 7, `{nom} : défaite en vague {r.vague}`)
	end
	t.verifier(Outils.compter(journal, "mort") == 0, `{nom} : un mob meurt sans tour`)
	t.verifier(Outils.compter(journal, "partieFin") == 1, `{nom} : partieFin absent ou répété`)

	-- Préparation de 20 s, pause de 10 s entre deux vagues (LAC-19).
	t.verifier(vagues[1].debut == 400, `{nom} : vague 1 en n = {vagues[1].debut}`)
	for v = 2, (r and r.vague or 1) do
		local fin = vagues[v - 1].fin
		t.verifier(fin ~= nil and vagues[v].debut == fin + 200, `{nom} : pause de la vague {v - 1}`)
	end

	local vies = 100
	local vaguesFinies = 0
	for v = 1, (r and r.vague or 1) do
		local vague = vagues[v]
		-- 6 + v corps, tous sortis, sur toute vague finie.
		if vague.fin then
			vaguesFinies += 1
			t.verifier(#vague.spawns == corps(v), `{nom} : vague {v}, {#vague.spawns} corps`)
			t.verifier(#vague.fuites == corps(v), `{nom} : vague {v}, {#vague.fuites} fuites`)
		end
		-- Un corps toutes les espacementPas, le premier au début de vague.
		for i, ligne in ipairs(vague.spawns) do
			local attendu = vague.debut + math.round((i - 1) * espacementPas(v))
			t.verifier(ligne.n == attendu, `{nom} : corps {i} de la vague {v} en n = {ligne.n}, {attendu} attendu`)
			t.verifier(
				ligne.mob == METEORITE.id or (v >= 4 and ligne.mob == COMETE.id),
				`{nom} : mob {ligne.mob} en vague {v}, 3 premières sans trait`
			)
		end
		-- Chaque fuite retire les vies de son mob, après le transit de son mob.
		for _, id in ipairs(vague.fuites) do
			local ligne = parId[id]
			local fiche = if ligne.mob == METEORITE.id then METEORITE else COMETE
			vies -= fiche.vies
		end
	end
	t.verifier(vies <= 0 and vies > -2, `{nom} : {vies} vies après les fuites du journal`)
	t.verifier(vaguesFinies >= 4, `{nom} : {vaguesFinies} vagues finies`)

	-- Transit : 790 déplacements pour une Météorite à 8 studs/s, 487 pour une Comète à 13, dont le premier au pas d'apparition.
	-- Un déplacement de plus au plus : 0,4 stud par pas se cumule en flottant.
	for _, e in ipairs(journal) do
		if e.type == "fuite" then
			local ligne = parId[e.id]
			local fiche = if ligne.mob == METEORITE.id then METEORITE else COMETE
			local deplacements = e.n - ligne.n + 1
			local ecart = deplacements - math.ceil(LONGUEUR / fiche.vitesse / DT)
			t.verifier(ecart >= 0 and ecart <= 1, `{nom} : {deplacements} déplacements pour {ligne.mob}`)
			t.verifier(e.vies == fiche.vies, `{nom} : {e.vies} vies pour {ligne.mob}`)
		end
	end

	-- Une partie finie n'avance plus, et refuse toute intention (§6).
	local n = etat.n
	Partie.pousser(etat, Outils.JOUEUR, 7, { type = "pret" })
	Partie.pas(etat)
	t.verifier(etat.n == n, `{nom} : n avance après la fin`)
	local refus = Partie.vider(etat)[1]
	t.verifier(refus ~= nil and refus.type == "refus" and refus.raison == "finie", `{nom} : refus finie absent`)
end

-- ── 20 vagues : avec assez de vies pour tout voir passer, mini-boss et boss compris ──────────────────

do
	local cfg = Outils.config(function(c)
		c.Economie.viesDepart = 100000
	end)
	local etat = Outils.partie(Outils.resolue(cfg), 3)
	local journal = Outils.jouer(etat, 200000)
	local vagues = lire(journal)

	for v = 1, VAGUES do
		local vague = vagues[v]
		t.verifier(vague ~= nil and vague.fin ~= nil, `vague {v} jamais finie`)
		if vague then
			local boss, mini, normaux = 0, 0, 0
			for _, ligne in ipairs(vague.spawns) do
				boss += if ligne.genre == "boss" then 1 else 0
				mini += if ligne.genre == "miniBoss" then 1 else 0
				normaux += if ligne.genre == "normal" then 1 else 0
			end
			-- Boss hors des 6 + v, en queue de dernière vague ; mini-boss à la place d'un corps, multiples de 10 hors dernière.
			t.verifier(normaux + mini == corps(v), `vague {v} : {normaux + mini} corps`)
			t.verifier(boss == (if v == VAGUES then 1 else 0), `vague {v} : {boss} boss`)
			t.verifier(mini == (if v == 10 then 1 else 0), `vague {v} : {mini} mini-boss`)
			if v == VAGUES then
				t.verifier(vague.spawns[#vague.spawns].genre == "boss", "le boss n'est pas en queue de vague")
			end
			t.verifier(#vague.fuites == #vague.spawns, `vague {v} : {#vague.fuites} fuites sur {#vague.spawns}`)
		end
	end

	-- Le boss gèle la partie une fois, et sa fuite compte 100 vies.
	t.verifier(Outils.compter(journal, "gel") == 1, "gel absent ou répété")
	local r = etat.resultat
	t.verifier(r ~= nil and not r.victoire and r.cause == "boss", "un boss qui sort ne donne pas une victoire")
	t.verifier(r ~= nil and r.vague == VAGUES, "partie finie avant la dernière vague")
end

-- ── Station sans tour perd aussi à deux joueurs : les vies sont partagées, et rien ne dépend du nombre ───

do
	local etat = Outils.partie(nil, 5, 2)
	Outils.jouer(etat, 40000)
	local r = etat.resultat
	t.verifier(r ~= nil and not r.victoire and r.cause == "vies", "défaite à 2 joueurs")
end

t.fin()
