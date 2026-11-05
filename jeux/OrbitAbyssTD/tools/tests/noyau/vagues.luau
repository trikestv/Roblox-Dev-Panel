--!strict
-- vagues : profil vers file (CONX-5), loi ECO-17, part d'essaim, vagues spéciales, mini-boss, boss, flux par vague.
local Partie = require("@game/ReplicatedStorage/Noyau/Partie")
local Types = require("@game/ReplicatedStorage/Noyau/Types")
local Vagues = require("@game/ReplicatedStorage/Noyau/Vagues")

local Aide = require("../Aide")
local Outils = require("./Outils")

local t = Aide.test("vagues")

local STATION = Outils.STATION

local function poids(...: any): { Types.PoidsMob }
	local liste = {}
	local args = { ... }
	for i = 1, #args, 2 do
		table.insert(liste, { mob = args[i], poids = args[i + 1] })
	end
	return liste
end

local function trie(file: { Types.Apparition }): boolean
	for i = 2, #file do
		if file[i].pas < file[i - 1].pas then
			return false
		end
	end
	return true
end

local function noms(file: { Types.Apparition }): string
	local liste: { string } = {}
	for _, a in ipairs(file) do
		table.insert(liste, a.mob)
	end
	return table.concat(liste, ",")
end

-- ── Reproductible : ne dépend que de la graine, de la sous-map et de v ───────────────────────────────

do
	local cfg = Outils.resolue()
	local a = Vagues.generer(cfg, 7, 5, 0)
	local b = Vagues.generer(cfg, 7, 5, 1234)
	t.verifier(noms(a) == noms(b), "la composition dépend du pas de départ")
	for i, apparition in ipairs(a) do
		t.verifier(b[i].pas - apparition.pas == 1234, "le décalage ne porte pas sur chaque apparition")
		t.verifier(apparition.vague == 5, "vague de l'apparition")
	end
	local differents = 0
	for graine = 8, 40 do
		differents += if noms((Vagues.generer(cfg, graine, 5, 0))) ~= noms(a) then 1 else 0
	end
	t.verifier(differents > 20, `{differents} compositions différentes sur 33 graines`)
end

-- ── Tranches et poids : 3 vagues sans trait, puis 80 / 20 ────────────────────────────────────────────

do
	local cfg = Outils.resolue()
	local cometes, total = 0, 0
	for graine = 1, 300 do
		for v = 1, 3 do
			for _, a in ipairs((Vagues.generer(cfg, graine, v, 0))) do
				t.verifier(a.mob == "mob_space_meteorite", `{a.mob} dans les vagues du tutoriel`)
			end
		end
		for v = 4, 9 do
			for _, a in ipairs((Vagues.generer(cfg, graine, v, 0))) do
				total += 1
				cometes += if a.mob == "mob_space_comete" then 1 else 0
			end
		end
	end
	local part = cometes / total
	t.verifier(math.abs(part - 0.2) < 0.02, `part de Comètes {part}, 0,2 attendu`)
end

-- ── Loi : espacement interpolé, durée fixe ───────────────────────────────────────────────────────────

do
	local cfg = Outils.resolue()
	local premiere = Vagues.generer(cfg, 1, 1, 0)
	t.verifier(premiere[2].pas == 50, "2,5 s entre deux corps en vague 1")
	local derniere = Vagues.generer(cfg, 1, 20, 0)
	t.verifier(derniere[2].pas == 12, "0,6 s entre deux corps en vague 20")
	-- 2,5 + (0,6 - 2,5) × 9 / 19 = 1,6 s, soit 32 pas.
	local dixieme = Vagues.generer(cfg, 1, 10, 0)
	t.verifier(dixieme[2].pas == 32, `espacement de la vague 10 : {dixieme[2].pas} pas`)
end

do
	local cfg = Outils.config(function(c)
		c.SousMaps[STATION].vagues.loi = { mode = "duree", dureeS = 16, declenchement = { type = "finDeVague" } }
	end)
	local resolue = Outils.resolue(cfg)
	for _, v in ipairs({ 2, 10 }) do
		local file, corps = Vagues.generer(resolue, 1, v, 0)
		local fin = math.round((corps - 1) * 16 / corps / 0.05)
		t.verifier(file[corps].pas == fin, `durée fixe, vague {v} : dernier corps en {file[corps].pas}, {fin} attendu`)
	end
end

-- ── Vague spéciale : remplace le tirage, telle qu'écrite ─────────────────────────────────────────────

do
	local cfg = Outils.config(function(c)
		c.SousMaps[STATION].vagues.speciales = {
			{ vague = 5, corps = { { mob = "mob_space_croiseur", n = 6 }, { mob = "mob_space_comete", n = 5 } } },
		}
	end)
	local resolue = Outils.resolue(cfg)
	local file = Vagues.generer(resolue, 1, 5, 0)
	t.verifier(#file == 11, `{#file} corps en vague spéciale`)
	t.verifier(
		file[1].mob == "mob_space_croiseur" and file[6].mob == "mob_space_croiseur",
		"ordre de la vague spéciale"
	)
	t.verifier(file[7].mob == "mob_space_comete" and file[11].mob == "mob_space_comete", "ordre de la vague spéciale")
	t.verifier(noms((Vagues.generer(resolue, 2, 5, 0))) == noms(file), "une vague spéciale dépend de la graine")
end

-- ── Essaim : 3 unités à 0,25 s, PV ÷ 4, part plafonnée, file triée ───────────────────────────────────

do
	local resolue = Outils.resolue(Outils.config(function(c)
		c.SousMaps[STATION].vagues.tranches = {
			{ de = 1, a = 20, poids = poids("mob_space_essaim_debris", 3, "mob_space_meteorite", 1) },
		}
	end))
	local base, plafond, corps = 0, 0, 0
	for graine = 1, 50 do
		for _, v in ipairs({ 2, 9, 14, 19 }) do
			local file: { Types.Apparition }
			file, corps = Vagues.generer(resolue, graine, v, 0)
			t.verifier(trie(file), `file non triée, vague {v}`)
			local unites = 0
			for _, a in ipairs(file) do
				unites += if a.mob == "mob_space_essaim_debris" then 1 else 0
			end
			local max = math.floor(0.25 * corps)
			t.verifier(unites % 3 == 0, `{unites} unités d'essaim`)
			t.verifier(unites / 3 <= max, `{unites / 3} corps d'essaim sur {corps}, {max} au plus`)
			t.verifier(#file == corps + unites * 2 / 3, `{#file} unités pour {corps} corps`)
			plafond += if unites / 3 == max then 1 else 0
			base += 1
		end
	end
	t.verifier(plafond > base * 0.9, `plafond atteint {plafond} fois sur {base}, poids d'essaim de 3 sur 4`)
end

do
	local resolue = Outils.resolue(Outils.config(function(c)
		c.SousMaps[STATION].vagues.tranches = { { de = 1, a = 20, poids = poids("mob_space_essaim_debris", 1) } }
		c.SousMaps[STATION].vagues.partEssaimMax = 1
	end))
	local file = Vagues.generer(resolue, 1, 2, 100)
	t.verifier(#file == 24, `{#file} unités pour 8 corps d'essaim`)
	t.verifier(file[1].pas == 100 and file[2].pas == 105 and file[3].pas == 110, "0,25 s entre deux unités d'un corps")
	t.verifier(trie(file), "file triée")
end

-- Durée courte : les unités d'un essaim se mêlent au corps suivant, la file reste triée et stable.
do
	local resolue = Outils.resolue(Outils.config(function(c)
		c.SousMaps[STATION].vagues.loi = { mode = "duree", dureeS = 2, declenchement = { type = "finDeVague" } }
		c.SousMaps[STATION].vagues.tranches = { { de = 1, a = 20, poids = poids("mob_space_essaim_debris", 1) } }
		c.SousMaps[STATION].vagues.partEssaimMax = 1
	end))
	t.verifier(trie((Vagues.generer(resolue, 3, 12, 0))), "unités mêlées : file non triée")
end

-- ── Mini-boss et boss : le dernier corps, multiples de 10 hors dernière vague ────────────────────────

do
	-- Normal : 25 vagues, mini-boss en 10 et 20, jamais en 25 (LAC-08).
	local resolue = Outils.resolue(Outils.config(function(c)
		c.SousMaps[STATION].difficulte = "normal"
		c.SousMaps[STATION].vagues.tranches[2].a = 25
	end))
	for v = 1, 25 do
		local file, corps = Vagues.generer(resolue, 4, v, 0)
		local mini, boss = 0, 0
		for _, a in ipairs(file) do
			mini += if a.genre == "miniBoss" then 1 else 0
			boss += if a.genre == "boss" then 1 else 0
		end
		t.verifier(mini == (if v == 10 or v == 20 then 1 else 0), `{mini} mini-boss en vague {v}`)
		t.verifier(boss == (if v == 25 then 1 else 0), `{boss} boss en vague {v}`)
		t.verifier(#file == corps + boss, `vague {v} : {#file} apparitions pour {corps} corps`)
		if mini == 1 then
			t.verifier(file[#file].genre == "miniBoss", "le mini-boss n'est pas le dernier corps")
			t.verifier(file[#file].mob == "mob_space_meteorite", "mob du mini-boss")
		end
		if boss == 1 then
			local queue = file[#file]
			t.verifier(queue.genre == "boss" and queue.mob == "boss_space_foreuse", "boss en queue de vague")
			t.verifier(queue.pas > file[#file - 1].pas, "boss après le dernier corps")
		end
	end
end

-- Un boss reste derrière la dernière unité d'essaim, même si l'espacement est plus court que l'essaim.
do
	local resolue = Outils.resolue(Outils.config(function(c)
		c.SousMaps[STATION].vagues.tranches = { { de = 1, a = 20, poids = poids("mob_space_essaim_debris", 1) } }
		c.SousMaps[STATION].vagues.partEssaimMax = 1
		c.SousMaps[STATION].vagues.loi = { mode = "duree", dureeS = 1, declenchement = { type = "finDeVague" } }
	end))
	local file = Vagues.generer(resolue, 1, 20, 0)
	t.verifier(file[#file].genre == "boss" and trie(file), "boss avant une unité d'essaim")
end

-- ── Minuteur : la vague suivante part à l'échéance, même si la précédente combat (ECO-17) ────────────

do
	local resolue = Outils.resolue(Outils.config(function(c)
		c.SousMaps[STATION].vagues.loi = {
			mode = "espacement",
			debutS = 2.5,
			finS = 0.6,
			declenchement = { type = "minuteur", intervalleS = 15 },
		}
		c.Economie.viesDepart = 100000
	end))
	t.verifier(resolue.temps.minuteurPas == 300, "minuteur en pas")
	local etat = Outils.partie(resolue, 2)
	local journal = Outils.jouer(etat, 60000)

	local debuts: { number } = {}
	local fins: { number } = {}
	local spawns = 0
	for _, e in ipairs(journal) do
		if e.type == "vagueDebut" then
			debuts[e.vague] = e.n
		elseif e.type == "vagueFin" then
			table.insert(fins, e.vague)
		elseif e.type == "spawn" then
			spawns += 1
		end
	end
	t.verifier(#debuts == 20, `{#debuts} vagues au minuteur`)
	for v = 2, 20 do
		t.verifier(
			debuts[v] == debuts[v - 1] + 300,
			`vague {v} partie {debuts[v] - debuts[v - 1]} pas après la précédente`
		)
	end
	-- Ni apparition perdue, ni vague soldée deux fois ou dans le désordre.
	local attendues = 1 -- le boss
	for v = 1, 20 do
		attendues += 6 + v
	end
	t.verifier(spawns == attendues, `{spawns} apparitions, {attendues} attendues`)
	t.verifier(#fins == 20, `{#fins} fins de vague`)
	for i, v in ipairs(fins) do
		t.verifier(v == i, `fin de vague {v} en position {i}`)
	end
	-- Sans tour, les vagues se chevauchent : à 15 s d'écart pour 39,5 s de transit, toute vague part avant la fin de la précédente.
	t.verifier(Outils.compter(journal, "phase") >= 20, "automate sans phase")
	local r = etat.resultat
	t.verifier(r ~= nil and not r.victoire and r.cause == "boss", "fin de partie au minuteur")
end

-- Au minuteur, une vague nettoyée laisse une pause jusqu'à l'échéance, sans la déplacer.
do
	local resolue = Outils.resolue(Outils.config(function(c)
		c.SousMaps[STATION].vagues.loi = {
			mode = "espacement",
			debutS = 0.5,
			finS = 0.5,
			declenchement = { type = "minuteur", intervalleS = 15 },
		}
	end))
	local etat = Outils.partie(resolue, 2)
	local premier = 0
	local tueur = function(e: Types.Etat)
		for _, ennemi in ipairs(e.ennemis) do
			ennemi.pv = 0
		end
	end
	local journal = Outils.jouer(etat, 1200, tueur)
	local debuts: { number } = {}
	local pauses = 0
	for _, e in ipairs(journal) do
		if e.type == "vagueDebut" then
			table.insert(debuts, e.n)
		elseif e.type == "phase" and e.phase == "pause" then
			pauses += 1
			premier = if premier == 0 then e.fin else premier
		end
	end
	t.verifier(debuts[2] == debuts[1] + 300, `échéance déplacée : {debuts[2] - debuts[1]} pas`)
	t.verifier(pauses >= 1 and premier == debuts[2], "pause jusqu'à l'échéance du minuteur")
end

-- ── fusionner : le reste de la file d'abord, trié, stable ────────────────────────────────────────────

do
	local etat = Outils.partie()
	local function a(pas: number, mob: string): Types.Apparition
		return { pas = pas, mob = mob, genre = "normal", vague = 1 }
	end
	etat.file = { a(1, "passe"), a(10, "x"), a(20, "y") }
	etat.iFile = 2
	Vagues.fusionner(etat, { a(10, "u"), a(15, "v"), a(30, "w") })
	t.verifier(etat.iFile == 1, "iFile remis au début")
	t.verifier(noms(etat.file) == "x,u,v,y,w", `fusion : {noms(etat.file)}`)
end

-- Une partie sans minuteur ne déborde jamais d'une vague sur l'autre.
do
	local etat = Outils.partie(nil, 8)
	while etat.phase ~= "finie" do
		Partie.pas(etat)
		t.verifier(etat.iFile <= #etat.file + 1, "iFile hors de la file")
	end
end

t.fin()
