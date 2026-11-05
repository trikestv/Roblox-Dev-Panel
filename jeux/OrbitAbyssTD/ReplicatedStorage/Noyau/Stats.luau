--!strict
-- Stats.luau : Config vers Resolue, seule forme lue par le pas (ARCHITECTURE §4.2), et calculs faits hors du pas : $/DPS,
-- cellules, affichage ×f. Pur : la config arrive en paramètre.
-- Un calcul, un propriétaire : Validation, la fiche Deck et le simulateur appellent ce module (SCHEMA_CONFIGS §1).
-- surChemin et cellulesPosables iront dans Noyau/Grille à l'étape 4.
local Chemin = require("./Chemin")
local Types = require("./Types")
type Config = Types.Config
type Tour = Types.Tour
type Fiche = Types.Fiche

local Stats = {}

-- Seule exception à la règle de ARCHITECTURE §4.5 : énumère un dictionnaire, puis trie à la création.
function Stats.clesTriees(t: { [string]: any }): { string }
	local cles: { string } = {}
	for cle in t do
		table.insert(cles, cle)
	end
	table.sort(cles)
	return cles
end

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

-- Applique les patchs d'une liste d'effets à une stat.
local function patch(effets: { Types.Effet }, stat: Types.StatModifiable, base: number): number
	local valeur = base
	for _, e in ipairs(effets) do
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
		for _, effet in ipairs(fiche.effets) do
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

	for _, effet in ipairs(fiche.effets) do
		if effet.verbe == "dot" and effet.quand == "impact" then
			local v = effet.valeurs
			local taux = Stats.valeur(v.taux, niveau) * gainDegats * m ^ partDegats
			dps += taux * math.min(v.piles, v.duree / cooldown)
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
			for _, z in ipairs(carte.zones) do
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

-- Le facteur de monde s'applique ici seulement, une fois, à l'affichage, aux champs classés (LAC-05).
-- Tout le reste, monétaire compris, passe tel quel.
function Stats.affiche(cfg: Config, monde: Types.MondeId, champ: string, valeur: number): number
	if table.find(cfg.Regles.champsAFacteur, champ :: Types.ChampAFacteur) then
		return valeur * cfg.Mondes[monde].facteur
	end
	return valeur
end

-- Une durée en pas entiers, arrondie une seule fois (ARCHITECTURE §4.1).
function Stats.enPas(secondes: number, dt: number): number
	return math.round(secondes / dt)
end

-- Arrondie à 1e-6 : le résultat ne dépend plus de la libm de la plateforme (ARCHITECTURE §4.5).
local function puissance(base: number, exposant: number): number
	return math.round(base ^ exposant * 1e6) / 1e6
end

-- 1, b, b², … par produits, dans la Resolue : ^ est interdit dans le pas.
local function puissancesParVague(base: number, vagues: number): { number }
	local liste = table.create(vagues, 1)
	for v = 2, vagues do
		liste[v] = liste[v - 1] * base
	end
	return liste
end

local DUREES: { [string]: boolean } = { duree = true, dureeBoss = true, dureeMax = true }

local function effetResolu(effet: Types.Effet, niveau: number, dt: number): Types.EffetResolu
	local source: { [string]: any } = effet.valeurs :: any
	local valeurs: { [string]: number | boolean | string } = {}
	for _, cle in ipairs(Stats.clesTriees(source)) do
		local valeur = source[cle]
		if type(valeur) == "table" then
			valeur = valeur[niveau + 1]
		end
		valeurs[cle] = if DUREES[cle] then Stats.enPas(valeur, dt) else valeur
	end
	return {
		verbe = effet.verbe,
		cible = effet.cible,
		filtre = effet.filtre,
		tous = effet.tous,
		si = effet.si,
		periodePas = if effet.periodeS then Stats.enPas(effet.periodeS, dt) else nil,
		seuils = effet.seuils,
		valeurs = valeurs,
	}
end

-- Dégâts et cooldown d'un tir, sans buff (ARCHITECTURE §4.7) : c = max(plancher, c0 ÷ m^(1-p)), d = d0 × m × c ÷ c0.
-- Le DPS vaut d0 ÷ c0 × m, plancher ou non : le surplus de cadence passe en dégâts.
local function tirDuNiveau(cfg: Config, tour: Tour, fiche: Fiche, niveau: number): (number, number)
	local degatsBase, cooldownBase = Stats.tir(fiche.combat)
	if degatsBase == nil or cooldownBase == nil then
		return 0, 0
	end
	local e: Types.Ecarts = tour.ecarts or {}
	local degats = Stats.valeur(degatsBase, niveau) * (1 + (e.degats or 0))
	local cooldown = Stats.valeur(cooldownBase, niveau) / (1 + (e.cadence or 0))
	local montee = fiche.montee
	if montee.mode == "dps" then
		local m = cfg.Ameliorations.niveaux[niveau + 1].multDps
		local plancher = montee.cooldownMinS or cfg.Regles.cooldownMinS
		local cooldownNiveau = math.max(plancher, cooldown / puissance(m, 1 - montee.partDegats))
		degats = degats * m * cooldownNiveau / cooldown
		cooldown = cooldownNiveau
	end
	return degats, cooldown
end

local function niveauResolu(
	cfg: Config,
	tour: Tour,
	gabarit: Types.Gabarit,
	fiche: Fiche,
	niveau: number
): Types.NiveauResolu
	local dt = cfg.Regles.pasSimulationS
	local courbe = cfg.Ameliorations.niveaux
	local e: Types.Ecarts = tour.ecarts or {}
	local combat = fiche.combat
	local gagnes = actifs(cfg, fiche, niveau, true)

	local degats, cooldown = tirDuNiveau(cfg, tour, fiche, niveau)
	local portee, rayon, cibles, perce, ignore, charges = 0, 0, 1, 0, 0, 0
	if combat.forme == "mono" then
		portee, cibles, ignore = combat.portee, combat.ciblesMax, combat.ignoreArmure
	elseif combat.forme == "zone" then
		portee, rayon = combat.portee, combat.rayon
	elseif combat.forme == "perce" then
		portee, perce = combat.portee, combat.perceCibles
	elseif combat.forme == "chaine" then
		portee, rayon, cibles = combat.portee, combat.rayonRebond, combat.chaineCibles
	elseif combat.forme == "contact" then
		degats = Stats.valeur(combat.degats, niveau) * (1 + (e.degats or 0))
		charges = Stats.valeur(combat.charges, niveau)
	elseif combat.forme == "aura" or combat.forme == "invocation" then
		portee = combat.portee
	end

	local liste = table.clone(fiche.effets)
	table.move(gagnes, 1, #gagnes, #liste + 1, liste)
	local effets: { [string]: { Types.EffetResolu } } = {}
	for _, effet in ipairs(liste) do
		if effet.verbe ~= "modifie" then -- déjà dans les stats de ce niveau
			local groupe = effets[effet.quand] or {}
			effets[effet.quand] = groupe
			table.insert(groupe, effetResolu(effet, niveau, dt))
		end
	end

	local suivant = courbe[niveau + 2]
	return {
		coutAmelioration = if suivant then math.round(gabarit.cout * suivant.multCout) else 0,
		degats = degats,
		cooldownPas = patch(gagnes, "cooldownS", cooldown) / dt,
		portee = patch(gagnes, "portee", portee * courbe[niveau + 1].multPortee * (1 + (e.portee or 0))),
		rayon = patch(gagnes, "rayon", rayon * (1 + (e.rayon or 0))),
		cibles = patch(gagnes, "ciblesMax", cibles),
		perce = patch(gagnes, "perceCibles", perce),
		ignoreArmure = patch(gagnes, "ignoreArmure", ignore),
		charges = charges,
		effets = effets,
	}
end

local function ficheResolue(cfg: Config, tour: Tour): Types.FicheResolue
	local gabarit = cfg.Gabarits[tour.gabarit]
	local fiche = Stats.fiche(cfg, tour)
	local niveaux: { Types.NiveauResolu } = {}
	for niveau = 0, #cfg.Ameliorations.niveaux - 1 do
		table.insert(niveaux, niveauResolu(cfg, tour, gabarit, fiche, niveau))
	end
	return { tour = tour.id, gabarit = gabarit, combat = fiche.combat, niveaux = niveaux }
end

-- 0 libre, 1 chemin, 2 interdite, 3 lave ; index = col + lig × colonnes + 1.
local function cellulesResolues(cfg: Config, carte: Types.SousMap): { number }
	local colonnes, lignes = carte.grille.colonnes, carte.grille.lignes
	local cellules = table.create(colonnes * lignes, 0)
	for lig = 0, lignes - 1 do
		for col = 0, colonnes - 1 do
			if Stats.surChemin(cfg, carte, col, lig) then
				cellules[col + lig * colonnes + 1] = 1
			end
		end
	end
	for _, zone in ipairs(carte.zones) do
		local r = zone.rect
		for lig = r.lig, r.lig + r.nbLig - 1 do
			for col = r.col, r.col + r.nbCol - 1 do
				cellules[col + lig * colonnes + 1] = if zone.type == "lave" then 3 else 2
			end
		end
	end
	return cellules
end

-- Capacités du boss en seuil de PV, à plat, pct décroissants. À pct égal, l'ordre de la fiche : le tri reste total.
local function seuilsDuBoss(boss: Types.Boss, dt: number): { Types.SeuilRestant }
	local seuils: { Types.SeuilRestant } = {}
	for _, capacite in ipairs(boss.capacites) do
		for _, effet in ipairs(capacite.effets) do
			if effet.quand == "seuilPV" and effet.seuils then
				local resolu = effetResolu(effet, 0, dt)
				for _, pct in ipairs(effet.seuils) do
					local i = #seuils
					while i >= 1 and seuils[i].pct < pct do
						i -= 1
					end
					table.insert(seuils, i + 1, { pct = pct, capacite = capacite.id, effet = resolu })
				end
			end
		end
	end
	return seuils
end

-- Config, sous-map et decks vers la seule forme lue par le pas. Toute durée y est en pas, toute puissance déjà calculée.
function Stats.resoudre(cfg: Config, sousMapId: Types.SousMapId, decks: { { Types.TourId } }): Types.Resolue
	local regles = cfg.Regles
	local dt = regles.pasSimulationS
	local carte = cfg.SousMaps[sousMapId]
	local difficulte = cfg.Difficultes[carte.difficulte]
	local boss = cfg.Boss[carte.boss]
	local equilibrage = carte.equilibrage
	local croissancePV = if equilibrage and equilibrage.croissancePV
		then equilibrage.croissancePV
		else regles.croissancePV

	local phases: { [string]: Types.PhaseResolue } = {}
	local essaimPas, multZone, multVolant = 0, 1, 1
	for _, id in ipairs(Stats.clesTriees(cfg.Traits)) do
		local mecanique = cfg.Traits[id].mecanique
		if mecanique.type == "phase" then
			local cyclePas = Stats.enPas(mecanique.cycleS, dt)
			phases[id] = { cyclePas = cyclePas, surfacePas = cyclePas - Stats.enPas(mecanique.dureeS, dt) }
		elseif mecanique.type == "essaim" then
			essaimPas = Stats.enPas(mecanique.espacementS, dt)
		elseif mecanique.type == "bouclier" then
			multZone = mecanique.multZone
		elseif mecanique.type == "volant" then
			multVolant = mecanique.multNonContre
		end
	end

	local fiches: { [Types.TourId]: Types.FicheResolue } = {}
	local indexCapacites: { Types.CapaciteId } = {}
	for _, capacite in ipairs(boss.capacites) do
		table.insert(indexCapacites, capacite.id)
	end
	for _, deck in ipairs(decks) do
		for _, tourId in ipairs(deck) do
			if not fiches[tourId] then
				local tour = cfg.Tours[tourId]
				fiches[tourId] = ficheResolue(cfg, tour)
				local capacite = Stats.fiche(cfg, tour).capacite
				if capacite then
					table.insert(indexCapacites, capacite.id)
				end
			end
		end
	end
	table.sort(indexCapacites)

	-- Le boss partage l'index des mobs : SPAWN le désigne comme eux.
	local indexMobs = Stats.clesTriees(cfg.Mobs)
	table.insert(indexMobs, boss.id)
	table.sort(indexMobs)

	local declenchement = carte.vagues.loi.declenchement
	return {
		temps = {
			dt = dt,
			preparationPas = Stats.enPas(regles.delaiPreparationS, dt),
			pausePas = Stats.enPas(regles.delaiEntreVaguesS, dt),
			tickPVPas = Stats.enPas(regles.tickPVS, dt),
			essaimPas = essaimPas,
			minuteurPas = if declenchement.type == "minuteur" then Stats.enPas(declenchement.intervalleS, dt) else 0,
		},
		phases = phases,
		multZone = multZone,
		multVolant = multVolant,
		regles = regles,
		economie = cfg.Economie,
		coop = cfg.Coop,
		recompenses = cfg.Recompenses,
		sousMap = carte,
		difficulte = difficulte,
		chemin = Chemin.echantillonner(carte.chemin.points),
		cellules = cellulesResolues(cfg, carte),
		fiches = fiches,
		mobs = cfg.Mobs,
		boss = boss,
		traits = cfg.Traits,
		seuilsBoss = seuilsDuBoss(boss, dt),
		periodesBoss = {},
		multPVParVague = puissancesParVague(croissancePV, difficulte.vagues),
		multArmureParVague = puissancesParVague(regles.croissanceArmure, difficulte.vagues),
		indexMobs = indexMobs,
		indexCapacites = indexCapacites,
	}
end

return Stats
