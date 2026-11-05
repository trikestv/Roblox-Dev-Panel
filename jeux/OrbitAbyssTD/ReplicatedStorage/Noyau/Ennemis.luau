--!strict
-- Ennemis : création, déplacement, PV passifs, morts, seuils de boss (ARCHITECTURE §4.3, phases 6, 9, 10 et 13).
-- Tableau dense, compaction stable : l'ordre du tableau est l'ordre d'apparition.
local Degats = require("./Degats")
local Journal = require("./Journal")
local Mouvement = require("./Mouvement")
local Types = require("./Types")
type Apparition = Types.Apparition
type Ennemi = Types.Ennemi
type Etat = Types.Etat
type GenreEnnemi = Types.GenreEnnemi
type Resolue = Types.Resolue
type SeuilRestant = Types.SeuilRestant

local Ennemis = {}

local SANS_SEUIL: { SeuilRestant } = table.freeze({})
local SANS_PERIODE: { number } = table.freeze({})

-- pv0 = ceil(pvBase ÷ diviseurEssaim × multDifficulté × 1,11^(v-1) × k) × multPV (LAC-06).
-- Sans facteur de monde : une partie est identique à f près, la prime aussi (ECO-1).
function Ennemis.pvInitial(cfg: Resolue, pvBase: number, diviseur: number, v: number, k: number, multPV: number): number
	return math.ceil(pvBase / diviseur * cfg.difficulte.multPV * cfg.multPVParVague[v] * k) * multPV
end

-- prime = ceil(pv0 ÷ 5). La part par joueur, ceil(prime ÷ N), revient à Noyau/Economie.
function Ennemis.prime(cfg: Resolue, pv: number): number
	return math.ceil(pv / cfg.economie.primeDiviseur)
end

-- Immergé, fouisseur : phase analytique, sans état ni événement. Ni ciblé, ni touché par son DoT (LAC-17).
function Ennemis.enPhase(cfg: Resolue, e: Ennemi, n: number): boolean
	local cycle = e.cycle
	if cycle == nil then
		return false
	end
	local phase = cfg.phases[cycle]
	return (n + e.dephasage) % phase.cyclePas >= phase.surfacePas
end

-- Phase 6 : une apparition échue devient un ennemi. s0 : invoqué par un boss, né sur lui, sans prime.
function Ennemis.apparaitre(etat: Etat, a: Apparition): Ennemi
	local cfg = etat.cfg
	local regles = cfg.regles
	local v = a.vague
	local id = etat.prochainEnnemi

	local pvBase: number, armure: number
	local vies: number, multPV: number
	local traits: { Types.TraitId }
	if a.genre == "boss" then
		local fiche = cfg.boss
		pvBase, armure, vies, multPV, traits = fiche.pvBase, fiche.armure, fiche.viesSiFuite, fiche.multPV, fiche.traits
	else
		local fiche = cfg.mobs[a.mob]
		pvBase, armure, vies, multPV, traits = fiche.pvBase, fiche.armure, fiche.vies, 1, fiche.traits
	end
	if a.genre == "miniBoss" then
		local equilibrage = cfg.sousMap.equilibrage
		multPV = regles.miniBoss.multPV
		vies = if equilibrage and equilibrage.viesMiniBoss then equilibrage.viesMiniBoss else regles.miniBoss.vies
	end

	local volant, cache, bouclier = false, false, false
	local cycle: string? = nil
	local regen, diviseur, dephasage = 0, 1, 0
	for _, trait in ipairs(traits) do
		local mecanique = cfg.traits[trait].mecanique
		if mecanique.type == "volant" then
			volant = true
		elseif mecanique.type == "cache" then
			cache = true
		elseif mecanique.type == "bouclier" then
			bouclier = true
		elseif mecanique.type == "regeneration" then
			regen = mecanique.pctParS * regles.tickPVS
		elseif mecanique.type == "essaim" then
			diviseur = mecanique.diviseurPV
		elseif mecanique.type == "phase" then
			cycle = trait
			dephasage = Mouvement.dephasage(etat.graine, id)
		end
	end

	local pv = Ennemis.pvInitial(cfg, pvBase, diviseur, v, etat.k, multPV)
	local s = a.s0 or 0
	local vBase, vMin, multControle = Mouvement.depart(cfg, a.mob, a.genre)
	local e: Ennemi = {
		id = id,
		mob = a.mob,
		vague = v,
		s = s,
		sPrec = s,
		i = math.floor(s) + 1,
		vBase = vBase,
		vMin = vMin,
		pv = pv,
		pvMax = pv,
		prime = if a.s0 then 0 else Ennemis.prime(cfg, pv),
		viesFuite = vies,
		armure = armure * cfg.multArmureParVague[v],
		traits = traits,
		regen = regen,
		multControle = multControle,
		volant = volant,
		cache = cache,
		bouclier = bouclier,
		cycle = cycle,
		genre = a.genre,
		ralVal = 0,
		ralFin = 0,
		etFin = 0,
		immFin = 0,
		marVal = 0,
		marFin = 0,
		malus = 0,
		malusFin = 0,
		accVal = 0,
		accFin = 0,
		furtifFin = 0,
		phaseFin = 0,
		dephasage = dephasage,
		dots = {},
		bouclierPV = 0,
		bloqueur = nil,
		seuils = if a.genre == "boss" then table.clone(cfg.seuilsBoss) else SANS_SEUIL,
		periodes = SANS_PERIODE,
	}
	etat.prochainEnnemi += 1
	table.insert(etat.ennemis, e)
	Journal.emettre(etat, { type = "spawn", n = etat.n, id = id, mob = a.mob, genre = a.genre, s0 = s })
	return e
end

-- Phase 9. Une fuite sort l'ennemi du tableau aussitôt, sans prime.
-- Renvoie le genre de celui qui a pris la dernière vie, nil tant qu'il en reste : la défaite est à l'appelant.
function Ennemis.deplacer(etat: Etat): GenreEnnemi?
	local ennemis, masques, n = etat.ennemis, etat.masques, etat.n
	local dt, longueur = etat.cfg.temps.dt, etat.cfg.chemin.longueur
	local fatal: GenreEnnemi? = nil
	local gardes = 0
	for k = 1, #ennemis do
		local e = ennemis[k]
		if Mouvement.avancer(e, masques, n, dt, longueur) then
			etat.restants[e.vague] -= 1
			Journal.emettre(etat, { type = "fuite", n = n, id = e.id, vies = e.viesFuite })
			local vies = math.max(0, etat.vies - e.viesFuite)
			if vies == 0 and etat.vies > 0 then
				fatal = e.genre
			end
			etat.vies = vies
		else
			gardes += 1
			ennemis[gardes] = e
		end
	end
	for k = #ennemis, gardes + 1, -1 do
		ennemis[k] = nil
	end
	return fatal
end

-- Une instance vaut 8 ticks quel que soit le pas de sa pose : le tick qui tombe sur sa fin compte (ECO-8).
-- En phase, le DoT est suspendu et sa durée court (LAC-17).
local function ticksDot(etat: Etat, e: Ennemi)
	local cfg, n = etat.cfg, etat.n
	local suspendu = Ennemis.enPhase(cfg, e, n)
	local dots = e.dots
	local gardes = 0
	for k = 1, #dots do
		local dot = dots[k]
		if not suspendu and dot.fin >= n then
			Degats.dot(cfg, e, dot.taux * cfg.regles.tickPVS, etat.masques, n)
		end
		if dot.fin > n then
			gardes += 1
			dots[gardes] = dot
		end
	end
	for k = #dots, gardes + 1, -1 do
		dots[k] = nil
	end
end

-- Phase 10 : tick commun, DoT puis régénération.
function Ennemis.pvPassifs(etat: Etat)
	if etat.n % etat.cfg.temps.tickPVPas ~= 0 then
		return
	end
	for _, e in ipairs(etat.ennemis) do
		if #e.dots > 0 then
			ticksDot(etat, e)
		end
		if e.regen > 0 and e.pv > 0 then
			e.pv = math.min(e.pvMax, e.pv + e.regen * e.pvMax)
		end
	end
end

-- Invoqués vivants ou encore en file : un invoqué n'a pas de prime, un mob en a toujours une.
local function invoques(etat: Etat): number
	local total = 0
	for _, e in ipairs(etat.ennemis) do
		if e.prime == 0 then
			total += 1
		end
	end
	for i = etat.iFile, #etat.file do
		if etat.file[i].s0 then
			total += 1
		end
	end
	return total
end

-- Une capacité de boss à son seuil de PV. Verbes de la Foreuse Spatiale, les autres arrivent à l'étape 6a.
local function declencher(etat: Etat, boss: Ennemi, seuil: SeuilRestant)
	local n = etat.n
	local effet = seuil.effet
	local valeurs = effet.valeurs
	if effet.verbe == "accelere" then
		Mouvement.accelerer(boss, valeurs.pct :: number, valeurs.duree :: number, n)
	elseif effet.verbe == "invoque" then
		local place = (valeurs.maxVivants :: number) - invoques(etat)
		for _ = 1, math.min(valeurs.n :: number, place) do
			local a: Apparition =
				{ pas = n, mob = valeurs.mob :: string, genre = "normal", vague = boss.vague, s0 = boss.s }
			table.insert(etat.file, a)
			etat.restants[boss.vague] += 1
			etat.effectifs[boss.vague] += 1
		end
	end
	Journal.emettre(etat, { type = "capacite", n = n, capacite = seuil.capacite, source = boss.id })
end

-- Phase 13 : morts, seuils de PV, compaction. La prime part avec l'événement mort : son paiement revient à Noyau/Economie.
function Ennemis.resoudre(etat: Etat)
	local ennemis = etat.ennemis
	local gardes = 0
	for k = 1, #ennemis do
		local e = ennemis[k]
		if e.pv <= 0 then
			etat.restants[e.vague] -= 1
			etat.tues[e.vague] += 1
			etat.bossTue = etat.bossTue or e.genre == "boss"
			Journal.emettre(etat, { type = "mort", n = etat.n, id = e.id, prime = e.prime })
		else
			local seuils = e.seuils
			while #seuils > 0 and e.pv <= seuils[1].pct * e.pvMax do
				declencher(etat, e, table.remove(seuils, 1) :: SeuilRestant)
			end
			gardes += 1
			ennemis[gardes] = e
		end
	end
	for k = #ennemis, gardes + 1, -1 do
		ennemis[k] = nil
	end
end

return Ennemis
