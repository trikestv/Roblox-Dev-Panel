--!strict
-- Banc d'essai du schéma : le seul calcul de $/DPS, de gains et de cases, partagé par Validation, la fiche Deck et le simulateur.
-- Pur : reçoit la config en paramètre, ne fait aucun require de Config en valeur.
local Types = require("@game/ReplicatedStorage/Noyau/Types")
type Config = Types.Config
type Tour = Types.Tour
type Fiche = Types.Fiche

local Stats = {}

function Stats.valeur(v: Types.ParNiveau, niveau: number): number
	if type(v) == "number" then
		return v
	end
	return v[niveau + 1]
end

function Stats.fiche(cfg: Config, tour: Tour): Fiche
	return cfg.Gabarits[tour.gabarit].fiches[tour.variante or "base"]
end

function Stats.coutCumule(cfg: Config, tour: Tour, niveau: number): number
	local mult = 1
	for n = 0, niveau do
		mult += cfg.Ameliorations.niveaux[n + 1].multCout
	end
	return cfg.Gabarits[tour.gabarit].cout * mult
end

-- Renvoie dégâts et cooldown de base d'une fiche qui tire, sinon nil.
function Stats.tir(combat: Types.Combat): (Types.ParNiveau?, Types.ParNiveau?)
	if combat.forme == "mono" then
		return combat.degats, combat.cooldownS
	elseif combat.forme == "zone" then
		return combat.degats, combat.cooldownS
	elseif combat.forme == "perce" then
		return combat.degats, combat.cooldownS
	elseif combat.forme == "chaine" then
		return combat.degats, combat.cooldownS
	end
	return nil, nil
end

-- Somme les patchs d'une liste d'effets sur une stat.
local function patch(effets: { Types.Effet }, stat: Types.StatModifiable, base: number): number
	local valeur = base
	for _, e in effets do
		if e.verbe == "modifie" and e.valeurs.stat == stat then
			local v = e.valeurs
			valeur = if v.fixe ~= nil then v.fixe else (valeur + (v.ajout or 0)) * (v.mult or 1)
		end
	end
	return valeur
end

local function actifs(cfg: Config, fiche: Fiche, niveau: number, avecPerk: boolean): { Types.Effet }
	local liste: { Types.Effet } = {}
	if avecPerk and niveau >= cfg.Ameliorations.niveauPerk then
		table.move(fiche.perk, 1, #fiche.perk, #liste + 1, liste)
	end
	if avecPerk and niveau >= cfg.Ameliorations.niveauUltime then
		table.move(fiche.ultime, 1, #fiche.ultime, #liste + 1, liste)
	end
	return liste
end

-- DPS nominal à l'échelle Monde 1 : mono-cible, Zone et Chaîne en convention de cibles (LAC-01).
-- Écarts compris. Sans perk par défaut (ECO-4) ; avecPerk sert au contrôle LAC-12. nil = tour sans DPS défini.
function Stats.dpsNominal(cfg: Config, tour: Tour, niveau: number, avecPerk: boolean): number?
	local fiche = Stats.fiche(cfg, tour)
	local combat = fiche.combat
	local e: Types.Ecarts = tour.ecarts or {}
	local gainDegats = 1 + (e.degats or 0)
	local gainCadence = 1 + (e.cadence or 0)
	local m = cfg.Ameliorations.niveaux[niveau + 1].multDps
	local patchs = actifs(cfg, fiche, niveau, avecPerk)

	if combat.forme == "invocation" then
		for _, effet in fiche.effets do
			if effet.verbe == "deploie" then
				local v = effet.valeurs
				return v.dpsUnite * m * gainDegats * patch(patchs, "unitesMax", v.unitesMax)
			end
		end
		return nil
	end

	local degatsBase, cooldownBase = Stats.tir(combat)
	if degatsBase == nil or cooldownBase == nil then
		return nil
	end
	local degats = Stats.valeur(degatsBase, niveau) * gainDegats
	local cooldown = Stats.valeur(cooldownBase, niveau) / gainCadence
	local partDegats = 1
	local montee = fiche.montee
	if montee.mode == "dps" then
		partDegats = montee.partDegats
		degats *= m ^ partDegats
		cooldown /= m ^ (1 - partDegats)
		local plancher = montee.cooldownMinS or cfg.Regles.cooldownMinS
		if cooldown < plancher then -- ECO-12 : le surplus de cadence passe en dégâts
			degats *= plancher / cooldown
			cooldown = plancher
		end
	end
	cooldown = patch(patchs, "cooldownS", cooldown)

	local dps = degats / cooldown
	if combat.forme == "zone" then
		dps *= combat.ciblesConvention
	elseif combat.forme == "chaine" then
		local somme = 0
		for i = 0, combat.chaineCibles - 1 do
			somme += combat.attenuation ^ i
		end
		dps *= somme
	end

	for _, effet in fiche.effets do
		if effet.verbe == "dot" and effet.quand == "impact" then
			local v = effet.valeurs
			local taux = Stats.valeur(v.taux, niveau) * gainDegats * m ^ partDegats
			local duree = v.duree
			local piles = v.piles
			dps += taux * math.min(piles, duree / cooldown)
		end
	end
	return dps
end

-- $/DPS normalisé : coût cumulé ÷ (DPS du monde ÷ facteur). Les fiches étant à l'échelle Monde 1, le facteur s'annule.
function Stats.efficacite(cfg: Config, tour: Tour, niveau: number, avecPerk: boolean): number?
	local dps = Stats.dpsNominal(cfg, tour, niveau, avecPerk)
	if dps == nil then
		return nil
	end
	return Stats.coutCumule(cfg, tour, niveau) / dps
end

-- Gain de fin de partie (MON-7), avant ×2 du pass.
function Stats.gain(cfg: Config, difficulte: Types.Difficulte, vaguesValidees: number, victoire: boolean): number
	local r = cfg.Recompenses
	if victoire then
		return math.round((r.baseVictoire + r.parVague * vaguesValidees) * difficulte.recompense * r.multVictoire)
	end
	return math.round(r.parVague * vaguesValidees * difficulte.recompense)
end

function Stats.longueurChemin(chemin: Types.Chemin): number
	local total = 0
	for i = 2, #chemin.points do
		local a, b = chemin.points[i - 1], chemin.points[i]
		total += math.sqrt((a.x - b.x) ^ 2 + (a.z - b.z) ^ 2)
	end
	return total
end

-- Temps de transit réel d'un mob à cette vitesse : courants de map compris, sans Turbine (F2).
function Stats.transit(carte: Types.SousMap, vitesse: number): number
	local pts = carte.chemin.points
	local total = 0
	for i = 2, #pts do
		local a, b = pts[i - 1], pts[i]
		local mult = 1
		for _, e in carte.mecaniques do
			if e.verbe == "courant" then
				local de, fin = e.valeurs.de, e.valeurs.a
				if de and fin and i - 1 >= de and i <= fin then
					mult = e.valeurs.mult
				end
			end
		end
		total += math.sqrt((a.x - b.x) ^ 2 + (a.z - b.z) ^ 2) / (vitesse * mult)
	end
	return total
end

local function distanceSegment(p: Types.Point, a: Types.Point, b: Types.Point): number
	local dx, dz = b.x - a.x, b.z - a.z
	local l2 = dx * dx + dz * dz
	local t = if l2 == 0 then 0 else math.clamp(((p.x - a.x) * dx + (p.z - a.z) * dz) / l2, 0, 1)
	return math.sqrt((p.x - (a.x + t * dx)) ^ 2 + (p.z - (a.z + t * dz)) ^ 2)
end

-- Une cellule est sur le chemin si son centre est à moins d'une demi-largeur d'un segment.
function Stats.surChemin(cfg: Config, carte: Types.SousMap, col: number, lig: number): boolean
	local pas = cfg.Regles.pasGrille
	local centre: Types.Point = {
		x = carte.grille.origine.x + (col + 0.5) * pas,
		z = carte.grille.origine.z + (lig + 0.5) * pas,
	}
	for i = 2, #carte.chemin.points do
		if distanceSegment(centre, carte.chemin.points[i - 1], carte.chemin.points[i]) <= carte.chemin.largeur / 2 then
			return true
		end
	end
	return false
end

-- Compte les cellules libres : ni chemin (déduit des points), ni zone interdite ou de lave.
function Stats.cellulesPosables(cfg: Config, carte: Types.SousMap): number
	local libres = 0
	for lig = 0, carte.grille.lignes - 1 do
		for col = 0, carte.grille.colonnes - 1 do
			local surChemin = Stats.surChemin(cfg, carte, col, lig)
			local dansZone = false
			for _, z in carte.zones do
				local r = z.rect
				if col >= r.col and col < r.col + r.nbCol and lig >= r.lig and lig < r.lig + r.nbLig then
					dansZone = true
					break
				end
			end
			if not surChemin and not dansZone then
				libres += 1
			end
		end
	end
	return libres
end

return Stats
