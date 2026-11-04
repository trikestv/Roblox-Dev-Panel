--!strict
-- Prototype jetable du noyau (scratchpad) : mesure l'ordre des opérations et les coûts.
-- Pas de game, task, Instance, Vector3, Enum. Temps = entier n. Unités Monde 1.
local Rng = require("./rng")

local DT = 0.05
local M = {}

export type Ennemi = {
	id: number,
	mob: number,
	s: number,
	sPrec: number,
	i: number,
	vBase: number,
	pv: number,
	pvMax: number,
	prime: number,
	viesFuite: number,
	armure: number,
	volant: boolean,
	cache: boolean,
	bouclier: boolean,
	regen: number,
	cycle: boolean,
	dephasage: number,
	boss: boolean,
	ralVal: number,
	ralFin: number,
	etFin: number,
	immFin: number,
	marVal: number,
	marFin: number,
	malus: number,
	malusFin: number,
	dots: { { taux: number, fin: number, tid: number } }?,
	bloqueur: number,
	vague: number,
	seuils: { number }?,
}

export type Tour = {
	id: number,
	joueur: number,
	def: any,
	niveau: number,
	x: number,
	z: number,
	couvre: { boolean },
	pret: number,
	cd: number,
	d: number,
	mode: string,
	investi: number,
	degats: number,
	utiles: number,
	tirs: number,
	buff: number,
}

-- Chemin en serpentin échantillonné à 1 stud
function M.chemin(longueur: number)
	local px, pz = table.create(longueur + 2, 0), table.create(longueur + 2, 0)
	local x, z, sens = 0, 0, 1
	local troncon = 48
	local reste = troncon
	local axeX = true
	for i = 1, longueur + 2 do
		px[i], pz[i] = x, z
		if axeX then
			x += sens
		else
			z += 1
		end
		reste -= 1
		if reste <= 0 then
			if axeX then
				axeX = false
				reste = 16
			else
				axeX = true
				sens = -sens
				reste = troncon
			end
		end
	end
	return { px = px, pz = pz, longueur = longueur, multSeg = table.create(longueur + 2, 1) }
end

local function couverture(ch: any, x: number, z: number, r: number): { boolean }
	local c = table.create(ch.longueur + 2, false)
	local r2 = r * r
	for i = 1, ch.longueur + 2 do
		local dx, dz = ch.px[i] - x, ch.pz[i] - z
		c[i] = dx * dx + dz * dz <= r2
	end
	return c
end

-- Gabarits N0
local G = {
	starter = { cout = 300, d = 4, c = 0.6, p = 14, q = 0.5 },
	rapide = { cout = 550, d = 2, c = 0.15, p = 11, q = 0.3 },
	sniper = { cout = 700, d = 30, c = 3.0, p = 35, q = 0.8, mode = "fort", perce = 3, detection = true },
	zone = { cout = 900, d = 12, c = 1.8, p = 16, q = 0.6, rayon = 6 },
	lourde = { cout = 1200, d = 60, c = 2.5, p = 18, q = 0.8, ignore = 0.5 },
	antiair = { cout = 600, d = 6, c = 0.5, p = 18, q = 0.5, antiAir = true },
	dot = { cout = 750, d = 2, c = 1.5, p = 13, q = 1.0, dot = { taux = 3, duree = 4, piles = 3 } },
	controle = { cout = 650, d = 1, c = 1.0, p = 12, q = 1.0, ralenti = { 0.35, 2 }, cibles = 3 },
	stun = { cout = 850, d = 5, c = 4.0, p = 12, q = 1.0, etourdit = 0.8 },
	chaine = { cout = 800, d = 8, c = 1.2, p = 13, q = 0.6, rebonds = 3, rRebond = 12 },
	support = { cout = 1000, p = 12, aura = "cadence", valeur = 0.15 },
	debuff = { cout = 950, p = 12, aura = "marque", valeur = 0.15 },
	legend = { cout = 4000, d = 150, c = 1.5, p = 25, q = 0.6, mode = "fort" },
}
M.G = G
local MULT = { 1, 1.7, 3.0, 5.4, 9.3, 18.3 }
local COUTS = { 0.8, 1.5, 2.5, 4.0, 7.0 }
local CDMIN = 0.05

local function appliquerNiveau(t: Tour)
	local g = t.def
	if not g.d then
		return
	end
	local m = MULT[t.niveau + 1]
	local M2 = m * (1 + t.buff)
	local cVoulu = g.c / (m ^ (1 - g.q) * (1 + t.buff))
	local c = math.max(CDMIN, cVoulu)
	t.cd = c / DT
	t.d = g.d * M2 * (c / g.c)
end

export type E = {
	n: number,
	ch: any,
	ennemis: { Ennemi },
	tours: { Tour },
	file: { any },
	iFile: number,
	vague: number,
	vagues: number,
	vies: number,
	cash: number,
	prochainId: number,
	phase: string,
	finPhase: number,
	graine: number,
	restants: number,
	masqueMarque: { number },
	masqueRevele: { boolean },
	auraSale: boolean,
	journal: { any },
	journalActif: boolean,
	stats: any,
	bossPose: boolean,
	pvBase: number,
	multDiff: number,
	multVit: number,
	sansDefaite: boolean,
	essaimPart: number,
	h: number,
}

function M.creer(o: any): E
	local ch = M.chemin(o.longueur or 320)
	local e: E = {
		n = 0,
		ch = ch,
		ennemis = {},
		tours = {},
		file = {},
		iFile = 1,
		vague = 0,
		vagues = o.vagues or 40,
		vies = 100,
		cash = 600,
		prochainId = 1,
		phase = "preparation",
		finPhase = math.floor(20 / DT),
		graine = o.graine or 1,
		restants = 0,
		masqueMarque = table.create(ch.longueur + 2, 0),
		masqueRevele = table.create(ch.longueur + 2, false),
		auraSale = false,
		journal = {},
		journalActif = o.journal == true,
		stats = { tirs = 0, kills = 0, fuites = 0, pasMax = 0, spawns = 0, degats = 0, utiles = 0 },
		bossPose = false,
		pvBase = o.pvBase or 10,
		multDiff = o.multDiff or 3.5,
		multVit = o.multVit or 1.15,
		sansDefaite = o.sansDefaite == true,
		essaimPart = o.essaimPart or 0.25,
		h = 0,
	}
	return e
end

local function emettre(E: E, ty: string, a: any, b: any, c: any)
	if E.journalActif then
		local j = E.journal
		j[#j + 1] = { ty, E.n, a, b, c }
	end
end

local PUISS = table.create(60, 1)
local PUISSA = table.create(60, 1)
for i = 2, 60 do
	PUISS[i] = PUISS[i - 1] * 1.11
	PUISSA[i] = PUISSA[i - 1] * 1.06
end

local function genererVague(E: E, v: number)
	local r = Rng.creer(E.graine, 3173424654, v)
	local corps = 6 + v
	local esp = 1.0 + (0.5 - 1.0) * (v - 1) / (E.vagues - 1)
	local t = E.n + 2
	local file = E.file
	E.iFile = 1
	table.clear(file)
	for _ = 1, corps do
		local tir = Rng.flottant(r)
		local dep = Rng.entier(r, 120)
		local nb, trait = 1, "normal"
		if tir < E.essaimPart then
			nb, trait = 3, "essaim"
		elseif tir < 0.40 then
			trait = "cache"
		elseif tir < 0.55 then
			trait = "volant"
		elseif tir < 0.70 then
			trait = "blinde"
		elseif tir < 0.80 then
			trait = "bouclier"
		elseif tir < 0.90 then
			trait = "regen"
		end
		for u = 1, nb do
			file[#file + 1] = { t = t + (u - 1) * 5, trait = trait, dep = dep, v = v, boss = false }
		end
		t += math.floor(esp / DT)
	end
	if v == E.vagues then
		file[#file + 1] = { t = t, trait = "normal", dep = 0, v = v, boss = true }
	end
	E.restants = #file
end

local function apparaitre(E: E, f: any)
	local v = f.v
	local base = E.pvBase * E.multDiff * PUISS[v]
	local tr = f.trait
	local vit = 8
	local volant, cache, bouclier, regen, cycle = false, false, false, 0, false
	local armure = 0
	local viesF = 2
	if tr == "essaim" then
		base = base / 4
		vit = 10
		viesF = 1
	elseif tr == "cache" then
		base *= 0.8
		vit = 9
		cache = true
	elseif tr == "volant" then
		base *= 0.8
		vit = 10
		volant = true
	elseif tr == "blinde" then
		base *= 1.5
		vit = 6
		viesF = 3
		armure = 8 * PUISSA[v]
	elseif tr == "bouclier" then
		base *= 1.5
		vit = 7
		viesF = 3
		bouclier = true
	elseif tr == "regen" then
		base *= 2
		vit = 6
		viesF = 3
		regen = 0.02
	end
	local pv0 = math.ceil(base)
	if f.boss then
		pv0 *= 6
		vit = 4
		viesF = 100
	end
	local en: Ennemi = {
		id = E.prochainId,
		mob = 1,
		s = 0,
		sPrec = 0,
		i = 1,
		vBase = vit * E.multVit,
		pv = pv0,
		pvMax = pv0,
		prime = math.ceil(pv0 / 5),
		viesFuite = viesF,
		armure = armure,
		volant = volant,
		cache = cache,
		bouclier = bouclier,
		regen = regen,
		cycle = cycle,
		dephasage = f.dep,
		boss = f.boss,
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
		vague = v,
		seuils = nil,
	}
	E.prochainId += 1
	local l = E.ennemis
	l[#l + 1] = en
	E.stats.spawns += 1
	emettre(E, "spawn", en.id, tr, f.dep)
end

local function touchable(E: E, t: Tour, e: Ennemi): boolean
	if e.pv <= 0 then
		return false
	end
	if e.cache and not t.def.detection and not E.masqueRevele[e.i] then
		return false
	end
	if e.cycle and (E.n + e.dephasage) % 120 >= 80 and not t.def.toucheImmerge then
		return false
	end
	return true
end

local function frapper(E: E, t: Tour, e: Ennemi, brut: number, zone: boolean)
	local d = brut
	local g = t.def
	if e.volant then
		d *= if g.antiAir then 2 else 0.5
	end
	if zone and e.bouclier then
		d *= 0.5
	end
	local a = e.armure
	if a > 0 then
		local mal = if e.malusFin > E.n then e.malus else 0
		a = math.max(0, a - mal) * (1 - (g.ignore or 0))
		d = math.max(0.2 * d, d - a)
	end
	local mar = E.masqueMarque[e.i]
	if e.marFin > E.n and e.marVal > mar then
		mar = e.marVal
	end
	if mar > 0 then
		d *= 1 + (if e.boss then mar * 8 / 15 else mar)
	end
	local utile = if d < e.pv then d else e.pv
	e.pv -= d
	t.degats += d
	t.utiles += utile
	if E.journalActif then
		emettre(E, "coup", t.id, e.id, d)
	end
end

local function choisir(E: E, t: Tour): Ennemi?
	local ens = E.ennemis
	local couvre = t.couvre
	local mode = t.mode
	local meilleur: Ennemi? = nil
	if mode == "premier" then
		local ms = -1
		for k = 1, #ens do
			local e = ens[k]
			if e.s > ms and couvre[e.i] and touchable(E, t, e) then
				ms = e.s
				meilleur = e
			end
		end
	else -- plus fort
		local mp, mc = -1, -1
		for k = 1, #ens do
			local e = ens[k]
			if couvre[e.i] and touchable(E, t, e) then
				if e.pvMax > mp or (e.pvMax == mp and e.pv > mc) then
					mp, mc = e.pvMax, e.pv
					meilleur = e
				end
			end
		end
	end
	return meilleur
end

local function tirer(E: E, t: Tour, c: Ennemi)
	local g = t.def
	t.tirs += 1
	E.stats.tirs += 1
	local d = t.d
	local n = E.n
	emettre(E, "tir", t.id, c.id, nil)
	local ch = E.ch
	if g.rayon then
		local x0, z0, r2 = ch.px[c.i], ch.pz[c.i], g.rayon * g.rayon
		local ens = E.ennemis
		for k = 1, #ens do
			local e = ens[k]
			local dx, dz = ch.px[e.i] - x0, ch.pz[e.i] - z0
			if dx * dx + dz * dz <= r2 and touchable(E, t, e) then
				frapper(E, t, e, d, true)
			end
		end
	elseif g.rebonds then
		local courant = c
		local vus: { Ennemi } = { c }
		frapper(E, t, c, d, false)
		local dd = d
		for _ = 2, g.rebonds do
			dd *= 0.8
			local x0, z0, r2 = ch.px[courant.i], ch.pz[courant.i], g.rRebond * g.rRebond
			local best, bd = nil, math.huge
			local ens = E.ennemis
			for k = 1, #ens do
				local e = ens[k]
				if not table.find(vus, e) and touchable(E, t, e) then
					local dx, dz = ch.px[e.i] - x0, ch.pz[e.i] - z0
					local dist = dx * dx + dz * dz
					if dist <= r2 and dist < bd then
						best, bd = e, dist
					end
				end
			end
			if not best then
				break
			end
			frapper(E, t, best, dd, true)
			vus[#vus + 1] = best
			courant = best
		end
	elseif g.perce then
		frapper(E, t, c, d, false)
		local ens = E.ennemis
		local reste = g.perce - 1
		-- perce : les suivants sur le chemin dans 24 studs (prototype : distance en abscisse)
		for k = 1, #ens do
			if reste <= 0 then
				break
			end
			local e = ens[k]
			if e ~= c and math.abs(e.s - c.s) <= 24 and touchable(E, t, e) then
				frapper(E, t, e, d, false)
				reste -= 1
			end
		end
	else
		frapper(E, t, c, d, false)
	end
	-- effets impact
	if g.ralenti then
		local fin = n + math.floor(g.ralenti[2] / DT)
		local val = if c.boss then g.ralenti[1] * 8 / 15 else g.ralenti[1]
		if val > c.ralVal or c.ralFin <= n then
			c.ralVal = val
		end
		if fin > c.ralFin then
			c.ralFin = fin
		end
		emettre(E, "statut", c.id, "ralenti", fin)
	end
	if g.etourdit then
		if c.immFin <= n then
			local fin = n + math.floor(g.etourdit / DT)
			if fin > c.etFin then
				c.etFin = fin
			end
			if c.boss then
				c.immFin = fin + 60
			end
			emettre(E, "statut", c.id, "etourdi", fin)
		end
	end
	if g.dot then
		local dots = c.dots
		if not dots then
			dots = {}
			c.dots = dots
		end
		assert(dots, "dots")
		local nb = 0
		local ancien = 0
		for k = 1, #dots do
			if dots[k].tid == t.id then
				nb += 1
				if ancien == 0 then
					ancien = k
				end
			end
		end
		local m = MULT[t.niveau + 1]
		local inst = { taux = g.dot.taux * m * 0.5, fin = n + math.floor(g.dot.duree / DT), tid = t.id }
		if nb >= g.dot.piles then
			dots[ancien] = inst
		else
			dots[#dots + 1] = inst
		end
	end
end

function M.recalculerAuras(E: E)
	E.auraSale = false
	local mm = E.masqueMarque
	table.clear(mm)
	local L = E.ch.longueur + 2
	for i = 1, L do
		mm[i] = 0
	end
	for _, t in E.tours do
		if t.def.aura == "marque" then
			local c = couverture(E.ch, t.x, t.z, t.def.p)
			for i = 1, L do
				if c[i] and t.def.valeur > mm[i] then
					mm[i] = t.def.valeur
				end
			end
		end
	end
	for _, t in E.tours do
		if t.def.d then
			local b = 0
			for _, s in E.tours do
				if s.def.aura == "cadence" then
					local dx, dz = s.x - t.x, s.z - t.z
					if dx * dx + dz * dz <= s.def.p * s.def.p and s.def.valeur > b then
						b = s.def.valeur
					end
				end
			end
			if b ~= t.buff then
				t.buff = b
				appliquerNiveau(t)
			end
		end
	end
end

function M.pas(E: E)
	if E.phase == "fin" then
		return
	end
	E.n += 1
	local n = E.n
	if E.auraSale then
		M.recalculerAuras(E)
	end
	-- automate
	if E.phase ~= "combat" then
		if n >= E.finPhase then
			E.vague += 1
			E.phase = "combat"
			genererVague(E, E.vague)
			emettre(E, "vague", E.vague, nil, nil)
		end
	end
	if E.phase == "combat" then
		-- apparitions
		local f = E.file
		local i = E.iFile
		while i <= #f and f[i].t <= n and #E.ennemis < 200 do
			apparaitre(E, f[i])
			i += 1
		end
		E.iFile = i
	end
	local ens = E.ennemis
	local ch = E.ch
	local multSeg = ch.multSeg
	local L = ch.longueur
	-- déplacement
	local nbE = #ens
	for k = 1, nbE do
		local e = ens[k]
		if e.etFin <= n and e.bloqueur == 0 then
			local m = multSeg[e.i]
			if e.ralFin > n then
				m *= 1 - e.ralVal
			end
			if m < 0.2 then
				m = 0.2
			end
			local s = e.s + e.vBase * m * DT
			e.sPrec = e.s
			e.s = s
			if s >= L then
				E.vies -= e.viesFuite
				E.stats.fuites += 1
				e.pv = -1e9
				e.prime = 0
				emettre(E, "fuite", e.id, e.viesFuite, nil)
			else
				e.i = s // 1 + 1
			end
		end
	end
	if E.vies <= 0 and not E.sansDefaite then
		E.phase = "fin"
		return
	end
	-- PV passifs toutes les 0,5 s
	if n % 10 == 0 then
		for k = 1, nbE do
			local e = ens[k]
			local dots = e.dots
			if dots then
				local j = 1
				local total = 0
				for q = 1, #dots do
					local inst = dots[q]
					if inst.fin > n then
						total += inst.taux
						dots[j] = inst
						j += 1
					end
				end
				for q = #dots, j, -1 do
					dots[q] = nil
				end
				if total > 0 then
					if e.volant then
						total *= 0.5
					end
					e.pv -= total
				end
			end
			if e.regen > 0 and e.pv > 0 then
				e.pv = math.min(e.pvMax, e.pv + e.regen * e.pvMax * 0.5)
			end
		end
	end
	-- tours
	local tours = E.tours
	if nbE > 0 then
		for k = 1, #tours do
			local t = tours[k]
			if t.def.d then
				local p = t.pret - 1
				if p <= 0 then
					local c = choisir(E, t)
					if c then
						tirer(E, t, c)
						p += t.cd
					else
						p = 0
					end
				end
				t.pret = p
			end
		end
	else
		for k = 1, #tours do
			local t = tours[k]
			if t.pret > 0 then
				t.pret -= 1
			end
		end
	end
	-- morts : compaction stable
	local j = 1
	for k = 1, #ens do
		local e = ens[k]
		if e.pv > 0 then
			if j ~= k then
				ens[j] = e
			end
			j += 1
		else
			E.restants -= 1
			if e.prime > 0 then
				E.cash += e.prime
				E.stats.kills += 1
				emettre(E, "mort", e.id, e.prime, nil)
			end
		end
	end
	for k = #ens, j, -1 do
		ens[k] = nil
	end
	-- fin de vague
	if E.phase == "combat" and E.restants <= 0 and E.iFile > #E.file then
		local bonus = 100 + 25 * E.vague
		E.cash += bonus
		emettre(E, "vagueFin", E.vague, E.vies, nil)
		if E.vague >= E.vagues then
			E.phase = "fin"
		else
			E.phase = "pause"
			E.finPhase = n + 200
		end
	end
end

function M.placer(E: E, nom: string, s: number, cote: number): Tour?
	local g = G[nom]
	if E.cash < g.cout then
		return nil
	end
	local ch = E.ch
	local i = math.clamp(s, 1, ch.longueur)
	local x, z = ch.px[i] + 6 * cote, ch.pz[i] + 6
	local t: Tour = {
		id = #E.tours + 1,
		joueur = 1,
		def = g,
		niveau = 0,
		x = x,
		z = z,
		couvre = couverture(ch, x, z, g.p),
		pret = 0,
		cd = 1,
		d = 0,
		mode = g.mode or "premier",
		investi = g.cout,
		degats = 0,
		utiles = 0,
		tirs = 0,
		buff = 0,
	}
	appliquerNiveau(t)
	E.cash -= g.cout
	local l = E.tours
	l[#l + 1] = t
	E.auraSale = true
	return t
end

function M.ameliorer(E: E, t: Tour): boolean
	if t.niveau >= 5 then
		return false
	end
	local cout = math.floor(t.def.cout * COUTS[t.niveau + 1])
	if E.cash < cout then
		return false
	end
	E.cash -= cout
	t.investi += cout
	t.niveau += 1
	appliquerNiveau(t)
	return true
end

function M.empreinte(E: E): string
	local h = 0
	local function m(x: number)
		h = (h * 31 + (math.floor(x * 1000) % 1000003)) % 2147483647
	end
	m(E.n)
	m(E.vies)
	m(E.cash)
	m(E.vague)
	for _, t in E.tours do
		m(t.niveau)
		m(t.degats)
		m(t.tirs)
	end
	return string.format("%d/%d/%d/%d/%d", E.n, E.vague, E.vies, E.cash, h)
end

return M
