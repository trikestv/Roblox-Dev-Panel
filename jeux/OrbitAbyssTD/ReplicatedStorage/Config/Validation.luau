--!strict
-- Validation : contrôles A à J de SCHEMA_CONFIGS §7. Pur, sous Lune comme au démarrage du serveur, jamais lancé au require.
-- Chaque message commence par son code. Une cardinalité manquante ne reste un avertissement qu'en contenu "prototype".
-- Une section en bouchon n'est pas contrôlée : son contrôle s'active avec le module, un avertissement S0 le rappelle.
-- Le catalogue d'effets passe dans Noyau/Effets à l'étape 4, le gain de victoire dans Noyau/Recompenses à l'étape 5.
local Chemin = require("../Noyau/Chemin")
local Types = require("../Noyau/Types")
local Stats = require("../Noyau/Stats")

type Config = Types.Config
type Rapport = Types.Rapport
type Effet = Types.Effet
type Fiche = Types.Fiche
type Ensemble = { [string]: boolean }

local Validation = {}

local function ensemble(liste: { string }): Ensemble
	local e: Ensemble = {}
	for _, v in liste do
		e[v] = true
	end
	return e
end

local PREFIXES: { [string]: string } = {
	Tours = "tour_",
	Mobs = "mob_",
	Boss = "boss_",
	SousMaps = "map_",
	VFX = "vfx_",
	Sons = "son_",
}

-- Modules qui naissent en bouchon (SCHEMA_CONFIGS §1), avec les contrôles qu'ils activent.
local BOUCHONS: { { string } } = {
	{ "Camera", "aucun contrôle propre" },
	{ "Qualite", "aucun contrôle propre" },
	{ "Recompenses", "C9, C10" },
	{ "Textes", "D6" },
	{ "Sons", "D3" },
	{ "VFX", "D3" },
	{ "DecksTest", "I1, I2 des decks de test" },
	{ "Atlas", "D8" },
	{ "Modeles", "D7" },
	{ "Persistance", "J3" },
	{ "Hub", "D3, D7 du hub" },
	{ "Monetisation", "D5, H1 à H4" },
	{ "Matchmaking", "aucun contrôle propre" },
}

-- Plafond moteur des UnreliableRemoteEvent, 1 000 octets, moins la marge de ARCHITECTURE §5.
local CHARGE_NON_FIABLE_MAX = 900

-- Champs permis : le mode strict accepte un champ en trop, donc une faute sur un champ facultatif passerait.
local CHAMPS: { [string]: Ensemble } = {
	Tour = ensemble({
		"id",
		"monde",
		"gabarit",
		"variante",
		"ecarts",
		"vfx",
		"vfxUltime",
		"son",
		"retire",
		"supplementaire",
	}),
	Ecarts = ensemble({ "degats", "cadence", "portee", "rayon" }),
	ProfilVfx = ensemble({ "famille", "couleur", "taille", "texture", "impact" }),
	ProfilSon = ensemble({ "base", "vitesse", "volume", "filtre" }),
	Montee = ensemble({ "mode", "partDegats", "cooldownMinS" }),
	Capacite = ensemble({ "id", "effets", "activation", "vfx", "son" }),
	Point = ensemble({ "x", "y", "z" }),
	Ambiance = ensemble({ "heure", "accent", "atmosphere", "bloom", "correction", "rayons", "ciel" }),
	Gabarit = ensemble({
		"id",
		"rarete",
		"role",
		"cout",
		"emprise",
		"placement",
		"acquisition",
		"ciblageDefaut",
		"maxParJoueur",
		"groupeLimite",
		"plafondEcartDps",
		"anim",
		"fiches",
	}),
	Fiche = ensemble({ "montee", "combat", "effets", "perk", "ultime", "contres", "capacite", "animUnite" }),
	Mob = ensemble({
		"id",
		"monde",
		"pvBase",
		"vitesse",
		"armure",
		"vies",
		"traits",
		"dpsContact",
		"couleur",
		"anim",
	}),
	Boss = ensemble({
		"id",
		"monde",
		"pvBase",
		"multPV",
		"vitesse",
		"armure",
		"viesSiFuite",
		"dpsContact",
		"couleur",
		"traits",
		"capacites",
		"cinematique",
		"anim",
	}),
	SousMap = ensemble({
		"id",
		"monde",
		"rang",
		"difficulte",
		"boss",
		"chemin",
		"grille",
		"zones",
		"departJoueurs",
		"traits",
		"vagues",
		"mecaniques",
		"equilibrage",
		"deckContre",
		"ambiance",
		"musique",
		"sonAmbiance",
		"decor",
	}),
	Equilibrage = ensemble({ "cashDepart", "croissancePV", "viesMiniBoss" }),
	Difficulte = ensemble({
		"id",
		"rang",
		"vagues",
		"multPV",
		"multVitesse",
		"recompense",
		"traitsMin",
		"traitsMax",
		"rampeVagues",
		"dureeCibleS",
	}),
}

-- Champs permis par forme de combat, table de SCHEMA_CONFIGS §4.4.
local TIR = { "forme", "degats", "cooldownS", "portee" }
local function avecTir(champs: { string }): Ensemble
	local e = ensemble(TIR)
	for _, champ in champs do
		e[champ] = true
	end
	return e
end
local CHAMPS_COMBAT: { [string]: Ensemble } = {
	mono = avecTir({ "ciblesMax", "ignoreArmure", "multTrait" }),
	zone = avecTir({ "rayon", "ciblesConvention" }),
	perce = avecTir({ "perceCibles", "perceLongueur" }),
	chaine = avecTir({ "chaineCibles", "attenuation", "rayonRebond" }),
	contact = ensemble({ "forme", "degats", "charges" }),
	aura = ensemble({ "forme", "portee" }),
	invocation = ensemble({ "forme", "portee" }),
	economie = ensemble({ "forme" }),
}

-- Catalogue d'exécution du langage d'effets : contexte permis, champs permis.
-- F = multiplié par le facteur de monde, S = sans facteur, L = lien ou énuméré.
type DefVerbe = { contextes: Ensemble, champs: { [string]: string } }
local function verbe(contextes: { string }, champs: { [string]: string }): DefVerbe
	return { contextes = ensemble(contextes), champs = champs }
end
local VERBES: { [string]: DefVerbe } = {
	degats = verbe({ "tour", "actif" }, {
		mult = "S",
		valeur = "F",
		zone = "L",
		ignore = "S",
		rayon = "S",
		n = "S",
	}),
	dot = verbe({ "tour" }, { taux = "F", duree = "S", piles = "S", rayon = "S", n = "S" }),
	ralentit = verbe({ "tour" }, { pct = "S", duree = "S", rayon = "S", n = "S" }),
	etourdit = verbe({ "tour", "actif" }, { duree = "S", dureeBoss = "S", rayon = "S", n = "S" }),
	marque = verbe({ "tour" }, { pct = "S", duree = "S", rayon = "S", n = "S" }),
	reduitArmure = verbe({ "tour" }, { valeur = "F", pct = "S", duree = "S", piles = "S", rayon = "S", n = "S" }),
	retireTrait = verbe({ "tour" }, { trait = "L", multBouclier = "S" }),
	revele = verbe({ "tour" }, { trait = "L" }),
	modifie = verbe({ "tour" }, { stat = "L", ajout = "S", mult = "S", fixe = "S" }),
	buff = verbe({ "tour" }, { stat = "L", pct = "S" }),
	recharge = verbe({ "tour" }, { n = "S" }),
	deploie = verbe({ "tour" }, {
		pvUnite = "F",
		dpsUnite = "F",
		vitesse = "S",
		dureeMax = "S",
		unitesMax = "S",
		blocages = "S",
		exposantPV = "S",
	}),
	revenu = verbe({ "tour" }, { montant = "S", pctBonus = "S" }),
	interets = verbe({ "tour" }, { pct = "S", plafond = "S" }),
	desactive = verbe({ "boss" }, { n = "S", duree = "S", rayon = "S" }),
	gagneTrait = verbe({ "boss" }, { trait = "L", duree = "S" }),
	bouclierPV = verbe({ "boss" }, { pct = "S" }),
	accelere = verbe({ "boss" }, { pct = "S", duree = "S" }),
	invoque = verbe({ "boss" }, { mob = "L", n = "S", maxVivants = "S" }),
	courant = verbe({ "tour", "map" }, { mult = "S", de = "S", a = "S" }),
	coulee = verbe(
		{ "map" },
		{ zones = "L", periodeVagues = "S", vaguesActives = "S", preavisVagues = "S", vagueDepart = "S" }
	),
	assombrit = verbe({ "map" }, { mult = "S" }),
}

-- Catalogue (E1) : un effet n'existe que sous un triplet contexte, verbe, quand, cible listé ici.
local TRIPLETS = ensemble({
	"tour degats impact rayon",
	"tour degats tir voisins",
	"tour dot impact cible",
	"tour dot mort voisins",
	"tour ralentit impact cible",
	"tour ralentit impact rayon",
	"tour ralentit aura rayon",
	"tour etourdit impact cible",
	"tour etourdit impact chaine",
	"tour marque impact cible",
	"tour marque impact rayon",
	"tour marque aura rayon",
	"tour reduitArmure impact cible",
	"tour reduitArmure impact rayon",
	"tour reduitArmure aura rayon",
	"tour retireTrait impact cible",
	"tour revele permanent soi",
	"tour revele aura rayon",
	"tour modifie permanent soi",
	"tour buff aura tours",
	"tour recharge miVague soi",
	"tour deploie periode soi",
	"tour revenu finVague joueur",
	"tour interets finVague joueur",
	"tour courant aura rayon",
	"actif degats actif point",
	"actif degats actif multi",
	"actif etourdit actif rayon",
	"actif etourdit actif multi",
	"boss accelere seuilPV soi",
	"boss accelere periode soi",
	"boss bouclierPV seuilPV soi",
	"boss bouclierPV periode soi",
	"boss gagneTrait seuilPV soi",
	"boss gagneTrait periode soi",
	"boss invoque seuilPV soi",
	"boss invoque periode soi",
	"boss desactive seuilPV tours",
	"boss desactive periode tours",
	"map courant permanent carte",
	"map assombrit permanent carte",
	"map coulee debutVague carte",
})
-- Formes de combat permises, verbes qui en exigent une.
local FORMES: { [string]: Ensemble } = {
	deploie = ensemble({ "invocation" }),
	recharge = ensemble({ "contact" }),
	revenu = ensemble({ "economie" }),
	interets = ensemble({ "economie" }),
}
local CIBLES_ENNEMIS = ensemble({ "cible", "rayon", "multi", "chaine", "perce", "voisins", "point" })
local QUAND_DE_SI: { [string]: string } = { sansFuite = "finVague", premierEffet = "impact" }
local REVELE_SOI = ensemble({ "cache", "immerge", "fouisseur" })
local REVELE_AURA = ensemble({ "cache", "immerge" })
local GAGNE_TRAIT = ensemble({ "cache", "immerge", "fouisseur" })

-- Bornes (A5), incluses. PETIT tient lieu de borne stricte au-dessus de 0.
local PETIT = 1e-6
local BORNES: { [string]: { number } } = {
	mult = { PETIT, 20 },
	valeur = { PETIT, math.huge },
	ignore = { 0, 1 },
	rayon = { PETIT, 100 },
	n = { 1, 100 },
	taux = { PETIT, math.huge },
	duree = { 0, 600 },
	dureeBoss = { 0, 600 },
	piles = { 1, 100 },
	pct = { PETIT, 1 },
	pctBonus = { PETIT, 1 },
	montant = { PETIT, math.huge },
	plafond = { PETIT, math.huge },
	multBouclier = { PETIT, 100 },
	pvUnite = { PETIT, math.huge },
	dpsUnite = { PETIT, math.huge },
	vitesse = { PETIT, 100 },
	dureeMax = { PETIT, 600 },
	unitesMax = { 1, 100 },
	blocages = { 1, 100 },
	exposantPV = { 0, 1 },
	maxVivants = { 1, 200 },
	periodeVagues = { 2, 100 },
	vaguesActives = { 1, 100 },
	preavisVagues = { 0, 100 },
	vagueDepart = { 1, 100 },
}
local BORNES_VERBE: { [string]: { number } } = {
	["courant.mult"] = { PETIT, 3 },
	["assombrit.mult"] = { PETIT, 1 },
}

local CHAMPS_EFFET = ensemble({ "verbe", "valeurs", "quand", "cible", "filtre", "seuils", "periodeS", "tous", "si" })
local FILTRES = ensemble({ "sol", "volant", "cache", "immerge", "boss" })
local STATS = ensemble({
	"portee",
	"rayon",
	"cooldownS",
	"perceCibles",
	"ciblesMax",
	"ignoreArmure",
	"unitesMax",
	"uniteBlocages",
	"plafondInterets",
	"interetsApresBonus",
	"capaciteCooldownS",
	"capaciteMult",
})

local function compter(t: { [any]: any }): number
	local n = 0
	for _ in t do
		n += 1
	end
	return n
end

local clesTriees = Stats.clesTriees

-- Une section vide est un bouchon : son contrôle s'active avec le module.
local function actif(section: any): boolean
	return next(section) ~= nil
end

-- Gain d'une victoire (MON-7), avant ×2 du pass. Noyau/Recompenses le remplace à l'étape 5.
local function gainVictoire(cfg: Config, d: Types.Difficulte): number
	local r = cfg.Recompenses
	return math.round((r.baseVictoire + r.parVague * d.vagues) * d.recompense * r.multVictoire)
end

-- Parcourt tout l'arbre : nombres finis, tables gelées.
local function parcourir(
	valeur: any,
	chemin: string,
	visite: { [any]: boolean },
	surNombre: (string, number) -> (),
	surTable: (string, any) -> ()
)
	if type(valeur) == "number" then
		surNombre(chemin, valeur)
	elseif type(valeur) == "table" and not visite[valeur] then
		visite[valeur] = true
		surTable(chemin, valeur)
		for cle, enfant in valeur do
			parcourir(enfant, `{chemin}.{cle}`, visite, surNombre, surTable)
		end
	end
end

local function verifier(cfg: Config): Rapport
	local rapport: Rapport = { erreurs = {}, avertissements = {} }
	local function erreur(code: string, message: string)
		table.insert(rapport.erreurs, `{code} {message}`)
	end
	local function alerte(code: string, message: string)
		table.insert(rapport.avertissements, `{code} {message}`)
	end
	local function cardinal(code: string, message: string)
		if cfg.contenu == "prototype" then
			alerte(code, message)
		else
			erreur(code, message)
		end
	end
	-- lancement : égalité avec le cahier ; extension : minimum, le contenu peut dépasser ; prototype : simple alerte.
	local function borne(code: string, trouve: number, attendu: number, message: string)
		if cfg.contenu == "extension" then
			if trouve < attendu then
				erreur(code, `{message} : {trouve} trouvés, {attendu} au minimum`)
			end
		elseif trouve ~= attendu then
			cardinal(code, `{message} : {trouve} trouvés, {attendu} attendus`)
		end
	end
	local function verifierChamps(nom: string, entree: { [string]: any }, id: string)
		for cle in entree do
			if not CHAMPS[nom][cle] then
				erreur("A3", `{nom} {id} : champ inconnu « {cle} »`)
			end
		end
	end

	for _, bouchon in BOUCHONS do
		if not actif((cfg :: any)[bouchon[1]]) then
			alerte("S0", `{bouchon[1]} en bouchon, contrôles inactifs : {bouchon[2]}`)
		end
	end
	local vfxActifs, sonsActifs = actif(cfg.VFX), actif(cfg.Sons)
	local function exigerVfx(id: string, message: string)
		if vfxActifs and not cfg.VFX[id] then
			cardinal("D3", message)
		end
	end
	local function exigerSon(id: string, message: string)
		if sonsActifs and not cfg.Sons[id] then
			cardinal("D3", message)
		end
	end

	local nNiveaux = #cfg.Ameliorations.niveaux
	local niveaux = cfg.Ameliorations.niveaux

	-- A. Forme
	local vus: Ensemble = {}
	local function verifierId(id: string, prefixe: string, monde: string?)
		if not string.match(id, "^[a-z][a-z0-9_]*$") or #id > 32 then
			erreur("A1", `id mal formé : {id}`)
		end
		if string.sub(id, 1, #prefixe) ~= prefixe then
			erreur("A1", `id sans préfixe {prefixe} : {id}`)
		end
		if monde and string.sub(id, 1, #prefixe + #monde + 1) ~= `{prefixe}{monde}_` then
			erreur("A1", `id sans son monde {monde} : {id}`)
		end
		if vus[id] then
			erreur("A1", `id en double : {id}`)
		end
		vus[id] = true
	end
	for _, nom in clesTriees(PREFIXES) do
		local prefixe = PREFIXES[nom]
		local tableau = ((cfg :: any)[nom]) :: { [string]: any }
		for _, cle in clesTriees(tableau) do
			local entree = tableau[cle]
			if entree.id ~= cle then
				erreur("A2", `{nom} : clé {cle} différente de l'id {entree.id}`)
			end
			verifierId(cle, prefixe, entree.monde)
		end
	end
	for _, section in { "Mondes", "Raretes", "Traits", "Gabarits", "Difficultes" } do
		local tableau = ((cfg :: any)[section]) :: { [string]: any }
		for cle, entree in tableau do
			if entree.id ~= cle then
				erreur("A2", `{section} : clé {cle} différente de l'id {entree.id}`)
			end
		end
	end
	local CHAMPS_COULEUR =
		ensemble({ "couleur", "accent", "fond", "signature", "teinte", "decroissance", "couleurMobDefaut" })
	parcourir(cfg, "cfg", {}, function(chemin, n)
		if n ~= n or n == math.huge or n == -math.huge then
			erreur("A5", `nombre invalide : {chemin}`)
		end
	end, function(chemin, t)
		if not table.isfrozen(t) then
			erreur("A4", `table non gelée : {chemin}`)
		end
		for cle, valeur in t do
			if type(cle) == "string" and CHAMPS_COULEUR[cle] then
				if type(valeur) ~= "string" or not string.match(valeur, "^#%x%x%x%x%x%x$") then
					erreur("A7", `couleur invalide : {chemin}.{cle}`)
				end
			end
		end
	end)
	local produits: { [string]: Types.Produit } = cfg.Monetisation.produits or {}
	for _, id in cfg.IdsPublies do
		if not (cfg.Tours[id] or cfg.SousMaps[id] or produits[id]) then
			erreur("A6", `id publié disparu : {id}`)
		end
	end

	for _, id in clesTriees(cfg.Traits) do
		local m = cfg.Traits[id].mecanique
		local ok = true
		if m.type == "bouclier" then
			ok = m.multZone > 0 and m.multZone <= 1
		elseif m.type == "volant" then
			ok = m.multNonContre > 0 and m.multNonContre <= 1
		elseif m.type == "regeneration" then
			ok = m.pctParS > 0 and m.pctParS < 1
		elseif m.type == "essaim" then
			ok = m.multNombre >= 1 and m.diviseurPV > 0 and m.espacementS > 0
		elseif m.type == "phase" then
			ok = m.cycleS > 0 and m.dureeS > 0 and m.dureeS < m.cycleS
		end
		if not ok then
			erreur("A5", `trait {id} : mécanique hors bornes`)
		end
	end
	for _, monetaire in { "revenu", "interets" } do
		for cle in VERBES[monetaire].champs do
			if table.find(cfg.Regles.champsAFacteur, cle :: any) then
				erreur("E2", `champ monétaire {monetaire}.{cle} dans Regles.champsAFacteur`)
			end
		end
	end

	-- B. Cardinalités
	borne("B1", compter(cfg.Mondes), cfg.Invariants.mondes, "mondes")
	local parRarete: { [string]: number } = {}
	for _, id in clesTriees(cfg.Gabarits) do
		local g = cfg.Gabarits[id]
		parRarete[g.rarete] = (parRarete[g.rarete] or 0) + 1
		verifierChamps("Gabarit", g :: any, id)
	end
	borne("B5", compter(cfg.Gabarits), cfg.Invariants.gabarits, "gabarits")
	for rarete, attendu in cfg.Invariants.gabaritsParRarete do
		local trouve = parRarete[rarete] or 0
		if trouve < attendu or (cfg.contenu ~= "extension" and trouve ~= attendu) then
			erreur("B5", `rareté {rarete} : {attendu} gabarits attendus, {trouve} trouvés`)
		end
	end
	-- Un gabarit dont toutes les tours sont supplémentaires est hors contrat : permis en extension, refusé par B5 sinon.
	local gabaritsDuContrat: Ensemble = {}
	for _, t in cfg.Tours do
		if not t.retire and not t.supplementaire then
			gabaritsDuContrat[t.gabarit] = true
		end
	end
	local vaguesTotal = 0
	for mondeId in cfg.Mondes do
		local gabaritsVus: { [string]: number } = {}
		local nTours = 0
		for _, t in cfg.Tours do
			if t.monde == mondeId and not t.retire then
				nTours += 1
				if not t.supplementaire then
					gabaritsVus[t.gabarit] = (gabaritsVus[t.gabarit] or 0) + 1
				end
			end
		end
		borne("B4", nTours, cfg.Invariants.toursParMonde, `{mondeId} : tours`)
		for gabaritId in cfg.Gabarits do
			local n = gabaritsVus[gabaritId] or 0
			if n ~= 1 and (gabaritsDuContrat[gabaritId] or cfg.contenu ~= "extension") then
				cardinal("B4", `{mondeId} : {n} tours non supplémentaires pour le gabarit {gabaritId}, 1 attendue`)
			end
		end
		local nMobs, nBoss, rangs = 0, 0, {} :: { [number]: boolean }
		for _, m in cfg.Mobs do
			if m.monde == mondeId then
				nMobs += 1
			end
		end
		for _, b in cfg.Boss do
			if b.monde == mondeId then
				nBoss += 1
			end
		end
		for _, s in cfg.SousMaps do
			if s.monde == mondeId then
				if rangs[s.rang] then
					erreur("B2", `{mondeId} : rang {s.rang} en double`)
				end
				rangs[s.rang] = true
				vaguesTotal += cfg.Difficultes[s.difficulte] and cfg.Difficultes[s.difficulte].vagues or 0
			end
		end
		borne("B3", nMobs, cfg.Invariants.mobsParMonde, `{mondeId} : mobs`)
		borne("B3", nBoss, cfg.Invariants.sousMapsParMonde, `{mondeId} : boss`)
		local rangMax = 0
		for rang in rangs do
			rangMax = math.max(rangMax, rang)
		end
		for rang = 1, rangMax do
			if not rangs[rang] then
				cardinal("B2", `{mondeId} : rangs non consécutifs, {rang} absent`)
			end
		end
		borne("B2", rangMax, cfg.Invariants.sousMapsParMonde, `{mondeId} : rang maximal`)
	end
	borne("B7", vaguesTotal, cfg.Invariants.vaguesTotal, "vagues")

	-- C. Courbe et équilibrage
	if nNiveaux < 6 then
		erreur("C2", "courbe : 6 niveaux minimum")
	end
	local cumul = 1
	for i, n in niveaux do
		cumul += n.multCout
		local attendu = cfg.Invariants.coutsCumules[i]
		if attendu and math.abs(cumul - attendu) > 1e-9 then
			erreur("C2", `courbe : coût cumulé {cumul} au niveau {i - 1}, {attendu} attendu`)
		end
		if i > 1 and n.multDps <= niveaux[i - 1].multDps then
			erreur("C2", `courbe : multDps non croissant au niveau {i - 1}`)
		end
	end
	if cfg.Ameliorations.niveauPerk >= nNiveaux or cfg.Ameliorations.niveauUltime >= nNiveaux then
		erreur("C2", "courbe : niveau de perk ou d'ultime hors courbe")
	end

	local function verifierParNiveau(v: any, ou: string)
		if type(v) == "table" and #v ~= nNiveaux then
			erreur("C1", `{ou} : {nNiveaux} valeurs attendues, {#v} trouvées`)
		end
	end

	local function statDeFiche(fiche: Fiche): Ensemble
		local e: Ensemble = {}
		local c = fiche.combat
		if c.forme == "mono" or c.forme == "zone" or c.forme == "perce" or c.forme == "chaine" then
			e.degats, e.cadence, e.portee = true, true, true
		elseif c.forme == "aura" then
			e.portee = true
		elseif c.forme == "contact" then
			e.degats = true
		end
		if c.forme == "zone" then
			e.rayon = true
		end
		if c.forme == "invocation" then
			e.degats, e.cadence, e.portee = true, true, true
		end
		return e
	end

	-- Détection et contres
	local function revele(liste: { Effet }, trait: string, soiSeulement: boolean?): boolean
		for _, e in liste do
			if e.verbe == "revele" and e.valeurs.trait == trait and (not soiSeulement or e.cible == "soi") then
				return true
			end
		end
		return false
	end
	local function multSur(fiche: Fiche, trait: string): boolean
		local c = fiche.combat
		return c.forme == "mono" and c.multTrait ~= nil and (c.multTrait[trait] or 1) > 1
	end
	local function listesJusque(fiche: Fiche, niveau: number): { Effet }
		local liste: { Effet } = table.clone(fiche.effets)
		if niveau >= cfg.Ameliorations.niveauPerk then
			table.move(fiche.perk, 1, #fiche.perk, #liste + 1, liste)
		end
		if niveau >= cfg.Ameliorations.niveauUltime then
			table.move(fiche.ultime, 1, #fiche.ultime, #liste + 1, liste)
		end
		return liste
	end

	-- E. Effets
	local function verifierEffet(e: Effet, contexte: string, ou: string, fiche: Fiche?)
		local def = VERBES[e.verbe]
		if not def then
			erreur("E1", `{ou} : verbe inconnu {e.verbe}`)
			return
		end
		if not def.contextes[contexte] then
			erreur("E1", `{ou} : verbe {e.verbe} interdit en contexte {contexte}`)
		end
		local triplet = `{contexte} {e.verbe} {e.quand} {e.cible}`
		if not TRIPLETS[triplet] then
			erreur("E1", `{ou} : hors catalogue : {triplet}`)
		end
		if fiche then
			local formes = FORMES[e.verbe]
			if formes and not formes[fiche.combat.forme] then
				erreur("E1", `{ou} : verbe {e.verbe} interdit sur la forme {fiche.combat.forme}`)
			end
			if e.quand == "aura" and fiche.combat.forme ~= "aura" then
				erreur("E1", `{ou} : quand = aura sur la forme {fiche.combat.forme}`)
			end
		end
		if e.tous ~= nil and e.quand ~= "tir" and e.quand ~= "impact" then
			erreur("E1", `{ou} : tous interdit en quand = {e.quand}`)
		end
		if e.si ~= nil and QUAND_DE_SI[e.si] ~= e.quand then
			erreur("E1", `{ou} : si = {e.si} interdit en quand = {e.quand}`)
		end
		if e.filtre ~= nil and not CIBLES_ENNEMIS[e.cible] then
			erreur("E1", `{ou} : filtre interdit sur la cible {e.cible}`)
		end
		if e.cible == "rayon" and e.quand ~= "aura" and (e.valeurs :: any).rayon == nil then
			erreur("E1", `{ou} : cible rayon sans valeurs.rayon hors aura`)
		end
		if e.periodeS ~= nil and e.periodeS <= 0 then
			erreur("A5", `{ou} : periodeS doit être positif`)
		end
		if e.tous ~= nil and e.tous < 2 then
			erreur("A5", `{ou} : tous doit valoir au moins 2`)
		end
		for cle in e :: any do
			if not CHAMPS_EFFET[cle] then
				erreur("E2", `{ou} : champ {cle} inconnu pour un effet`)
			end
		end
		for cle, valeur in e.valeurs :: any do
			local genre = def.champs[cle]
			if genre == nil then
				erreur("E2", `{ou} : valeur {cle} non classée pour le verbe {e.verbe}`)
			elseif genre == "F" and not table.find(cfg.Regles.champsAFacteur, cle :: any) then
				erreur("E2", `{ou} : valeur {cle} absente de Regles.champsAFacteur`)
			elseif genre ~= "L" then
				verifierParNiveau(valeur, `{ou}.{cle}`)
				local b = BORNES_VERBE[`{e.verbe}.{cle}`] or (e.verbe ~= "modifie" and BORNES[cle] or nil)
				if b then
					for _, x in (if type(valeur) == "table" then valeur else { valeur }) :: { number } do
						if x < b[1] or x > b[2] then
							erreur("A5", `{ou} : {cle} = {x} hors de [{b[1]}, {b[2]}]`)
						end
					end
				end
			end
		end
		if (e.quand == "seuilPV") ~= (e.seuils ~= nil) or (e.quand == "periode") ~= (e.periodeS ~= nil) then
			erreur("E8", `{ou} : quand = {e.quand} incohérent avec seuils ou periodeS`)
		end
		local filtre: { string } = e.filtre or {}
		for _, f in filtre do
			if not FILTRES[f] then
				erreur("D1", `{ou} : filtre inconnu {f}`)
			end
		end
		if e.verbe == "modifie" then
			local v = e.valeurs
			local nb = (if v.ajout then 1 else 0) + (if v.mult then 1 else 0) + (if v.fixe then 1 else 0)
			if nb ~= 1 then
				erreur("E2", `{ou} : modifie exige un seul de ajout, mult, fixe`)
			end
			if not STATS[v.stat] then
				erreur("E3", `{ou} : stat inconnue {v.stat}`)
			elseif fiche then
				local c = fiche.combat
				local s = v.stat
				local ok = true
				if s == "portee" then
					ok = c.forme ~= "contact" and c.forme ~= "economie"
				elseif s == "rayon" then
					ok = c.forme == "zone" or c.forme == "contact"
				elseif s == "perceCibles" then
					ok = c.forme == "perce"
				elseif s == "ciblesMax" or s == "ignoreArmure" then
					ok = c.forme == "mono"
				elseif s == "unitesMax" or s == "uniteBlocages" then
					ok = c.forme == "invocation"
				elseif s == "capaciteCooldownS" or s == "capaciteMult" then
					ok = fiche.capacite ~= nil
				elseif s == "cooldownS" then
					local _, cd = Stats.tir(c)
					ok = cd ~= nil
				elseif s == "plafondInterets" or s == "interetsApresBonus" then
					ok = false
					for _, x in fiche.effets do
						ok = ok or x.verbe == "interets"
					end
				end
				if not ok then
					erreur("E3", `{ou} : la stat {s} n'existe pas sur cette fiche`)
				end
			end
		end
		if e.verbe == "revele" or e.verbe == "retireTrait" or e.verbe == "gagneTrait" then
			local trait = e.valeurs.trait
			if not cfg.Traits[trait] then
				erreur("D1", `{ou} : trait inconnu {trait}`)
			end
			local permis = if e.verbe == "retireTrait"
				then trait == "bouclier"
				elseif e.verbe == "gagneTrait" then GAGNE_TRAIT[trait]
				elseif e.cible == "soi" then REVELE_SOI[trait]
				else REVELE_AURA[trait]
			if not permis then
				erreur("E1", `{ou} : trait {trait} interdit pour {e.verbe} sur {e.cible}`)
			end
		end
		if e.verbe == "buff" and e.valeurs.stat ~= "cadence" and e.valeurs.stat ~= "portee" then
			erreur("E3", `{ou} : buff sur {e.valeurs.stat}`)
		end
		if e.verbe == "degats" and (e.valeurs.mult == nil) == (e.valeurs.valeur == nil) then
			erreur("E2", `{ou} : degats exige mult ou valeur, pas les deux`)
		end
	end

	local function verifierCapacite(cap: Types.Capacite, contexte: string, ou: string)
		verifierChamps("Capacite", cap :: any, cap.id)
		verifierId(cap.id, "cap_")
		exigerVfx(cap.vfx, `{ou} : vfx inconnu {cap.vfx}`)
		exigerSon(cap.son, `{ou} : son inconnu {cap.son}`)
		local quandAttendu = if contexte == "actif" then { actif = true } else { seuilPV = true, periode = true }
		for _, e in cap.effets do
			if not (quandAttendu :: any)[e.quand] then
				erreur("E1", `{ou} : effet de capacité en quand = {e.quand}`)
			end
			verifierEffet(e, contexte, ou)
			local seuils: { number } = e.seuils or {}
			local precedent = 1
			for _, s in seuils do
				if s <= 0 or s >= precedent then
					erreur("E6", `{ou} : seuils de PV non décroissants dans ]0, 1[`)
				end
				precedent = s
			end
		end
		if (contexte == "actif") ~= (cap.activation ~= nil) then
			erreur("E4", `{ou} : activation réservée aux Légendaires, obligatoire pour eux`)
		end
		local act = cap.activation
		if act and (act.cooldownS <= 0 or act.disponibleApresS < 0 or act.gainDureeParNiveau < 0) then
			erreur("A5", `{ou} : activation hors bornes`)
		end
	end

	-- Fiches, une seule fois chacune
	for _, gabaritId in clesTriees(cfg.Gabarits) do
		local g = cfg.Gabarits[gabaritId]
		for _, varianteId in clesTriees(g.fiches) do
			local fiche = g.fiches[varianteId]
			local ou = `{gabaritId}/{varianteId}`
			verifierChamps("Fiche", fiche :: any, ou)
			verifierChamps("Montee", fiche.montee :: any, ou)
			local champsCombat = CHAMPS_COMBAT[fiche.combat.forme]
			if not champsCombat then
				erreur("E1", `{ou} : forme de combat inconnue {fiche.combat.forme}`)
				continue
			end
			for cle in fiche.combat :: any do
				if not champsCombat[cle] then
					erreur("A3", `Combat {ou} : champ inconnu « {cle} »`)
				end
			end
			for _, e in fiche.effets do
				verifierEffet(e, "tour", `{ou}.effets`, fiche)
			end
			for _, e in fiche.perk do
				verifierEffet(e, "tour", `{ou}.perk`, fiche)
			end
			for _, e in fiche.ultime do
				verifierEffet(e, "tour", `{ou}.ultime`, fiche)
			end
			if fiche.capacite then
				verifierCapacite(fiche.capacite, "actif", ou)
			end
			local periodes = 0
			for _, liste in { fiche.effets, fiche.perk, fiche.ultime } do
				for _, e in liste do
					if e.quand == "periode" then
						periodes += 1
					end
				end
			end
			if periodes > 1 then
				erreur("E8", `{ou} : plus d'un effet en quand = periode`)
			end
			local forme = fiche.combat.forme
			if (g.placement == "chemin") ~= (forme == "contact") then
				erreur("C14", `{ou} : placement chemin réservé à la forme contact, et obligatoire pour elle`)
			end
			if fiche.montee.mode == "dps" and (forme == "aura" or forme == "economie" or forme == "contact") then
				erreur("C14", `{ou} : montee dps sur une forme sans dégâts`)
			end
			if (forme == "invocation") ~= (fiche.animUnite ~= nil) then
				erreur("C14", `{ou} : animUnite réservée à l'Invocateur, obligatoire pour lui`)
			end
			local cb = fiche.combat :: any
			if cb.portee ~= nil and cb.portee <= 0 then
				erreur("C14", `{ou} : portée négative ou nulle`)
			end
			if cb.ignoreArmure ~= nil and (cb.ignoreArmure < 0 or cb.ignoreArmure > 1) then
				erreur("C14", `{ou} : ignoreArmure hors de [0, 1]`)
			end
			if cb.ciblesMax ~= nil and cb.ciblesMax < 1 then
				erreur("C14", `{ou} : ciblesMax inférieur à 1`)
			end
			if cb.charges ~= nil then
				for _, x in (if type(cb.charges) == "table" then cb.charges else { cb.charges }) :: { number } do
					if x < 1 then
						erreur("C14", `{ou} : charges inférieures à 1`)
					end
				end
			end
			if (g.role == "legendaire") ~= (fiche.capacite ~= nil) then
				erreur("E4", `{ou} : capacité active réservée aux Légendaires, obligatoire pour eux`)
			end
			local c0 = fiche.combat
			if c0.forme == "mono" and c0.multTrait then
				for trait in c0.multTrait do
					if not cfg.Traits[trait] then
						erreur("D1", `{ou} : multTrait sur un trait inconnu {trait}`)
					end
				end
			end
			local c = fiche.combat :: any
			for _, cle in { "degats", "cooldownS", "charges" } do
				if c[cle] ~= nil then
					verifierParNiveau(c[cle], `{ou}.combat.{cle}`)
				end
			end
			local m = fiche.montee
			if m.mode == "dps" then
				if m.partDegats < 0 or m.partDegats > 1 then
					erreur("C7", `{ou} : partDegats hors de [0, 1]`)
				end
				if m.cooldownMinS and m.cooldownMinS < cfg.Regles.cooldownMinS then
					erreur("C7", `{ou} : cooldownMinS sous le plancher global`)
				end
			end
			for trait, niveau in fiche.contres do
				if not cfg.Traits[trait] then
					erreur("D1", `{ou} : contre d'un trait inconnu {trait}`)
				else
					local effets = listesJusque(fiche, niveau)
					local ok = true
					if trait == "cache" or trait == "fouisseur" or trait == "immerge" then
						ok = revele(effets, trait)
					elseif trait == "volant" then
						ok = multSur(fiche, "volant")
					end
					if not ok then
						erreur("E5", `{ou} : se dit contre de {trait} au niveau {niveau} sans en avoir l'effet`)
					end
				end
			end
		end
		if g.emprise ~= 1 and g.emprise ~= 2 then
			erreur("C14", `{gabaritId} : emprise hors de 1 ou 2`)
		end
		if g.cout <= 0 then
			erreur("C14", `{gabaritId} : coût nul ou négatif`)
		end
		if g.groupeLimite and g.role ~= "economie" then
			erreur("C14", `{gabaritId} : groupeLimite réservé au rôle economie`)
		end
		if
			(g.acquisition == "offerte") ~= (gabaritId == "starter")
			or (g.acquisition == "recuperee") ~= (gabaritId == "rapide")
		then
			erreur("C14", `{gabaritId} : acquisition offerte réservée à starter, recuperee à rapide`)
		end
		local limite = cfg.Invariants.limites[gabaritId]
		if limite and g.maxParJoueur ~= limite then
			erreur("C8", `{gabaritId} : maxParJoueur {limite} attendu`)
		end
		if not cfg.Raretes[g.rarete] then
			erreur("D1", `{gabaritId} : rareté inconnue`)
		end
	end
	if
		cfg.Economie.economiesMaxParJoueur ~= cfg.Invariants.economiesMax
		or cfg.Economie.toursMaxParJoueur ~= cfg.Invariants.toursMax
	then
		erreur("C8", "plafonds de tours ou d'économies différents du cahier")
	end

	-- Tours
	for _, id in clesTriees(cfg.Tours) do
		local t = cfg.Tours[id]
		verifierChamps("Tour", t :: any, id)
		if not cfg.Mondes[t.monde] then
			erreur("D1", `{id} : monde inconnu`)
		end
		local g = cfg.Gabarits[t.gabarit]
		if not g then
			erreur("D1", `{id} : gabarit inconnu {t.gabarit}`)
			continue
		end
		local fiche = g.fiches[t.variante or "base"]
		if not fiche then
			erreur("D2", `{id} : fiche inconnue {t.variante or "base"}`)
			continue
		end
		for _, p in { t.vfx, t.vfxUltime } do
			verifierChamps("ProfilVfx", p :: any, id)
			exigerVfx(p.famille, `{id} : famille vfx inconnue {p.famille}`)
			if p.impact then
				exigerVfx(p.impact, `{id} : impact vfx inconnu {p.impact}`)
			end
		end
		verifierChamps("ProfilSon", t.son :: any, id)
		exigerSon(t.son.base, `{id} : son inconnu {t.son.base}`)

		-- ±15 % (LAC-39)
		local somme, gain = 0, 1
		if t.ecarts then
			verifierChamps("Ecarts", t.ecarts :: any, id)
			local existantes = statDeFiche(fiche)
			for stat, e in t.ecarts :: { [string]: number } do
				if math.abs(e) > cfg.Regles.ecartMax + 1e-9 then
					erreur("C3", `{id} : écart {stat} hors de ±{cfg.Regles.ecartMax}`)
				end
				if CHAMPS.Ecarts[stat] and not existantes[stat] then
					erreur("C3", `{id} : écart sur {stat}, stat absente de la fiche`)
				end
				somme += e
				if stat == "degats" or stat == "cadence" then
					gain *= 1 + e
				end
			end
			if math.abs(somme) > 1e-9 then
				erreur("C3", `{id} : somme des écarts non nulle ({somme})`)
			end
		end
		local plafond = g.plafondEcartDps or cfg.Regles.plafondEcartDpsDefaut
		if gain - 1 > plafond + 1e-9 then
			erreur("C4", `{id} : écart de DPS {gain - 1} au-delà de {plafond} (LAC-39)`)
		end

		-- $/DPS (LAC-01, ECO-4, LAC-12)
		if g.role ~= "contre" or Stats.dpsNominal(cfg, t, 0, false) ~= nil then
			for niveau = 0, nNiveaux - 1 do
				local eff = Stats.efficacite(cfg, t, niveau, false)
				if eff and eff < cfg.Regles.plancherEfficacite then
					erreur("C5", `{id} niveau {niveau} : {eff} $/DPS sous le plancher`)
				end
				local effPerk = Stats.efficacite(cfg, t, niveau, true)
				if effPerk and effPerk < cfg.Regles.plancherEfficacite then
					erreur("C6", `{id} niveau {niveau} : {effPerk} $/DPS sous le plancher avec perk`)
				end
			end
		end
	end

	if #cfg.Coop.multPV ~= cfg.Coop.joueursMax then
		erreur("C12", "Coop.multPV : une valeur par nombre de joueurs attendue")
	end
	for _, g in cfg.Gabarits do
		local r = cfg.Raretes[g.rarete]
		if g.acquisition == "achat" and (not r or r.prixPieces <= 0) then
			erreur("C13", `{g.id} : tour sans prix en pièces, exclusivité Robux interdite (cahier l.192)`)
		end
	end

	-- Gains et prix (cahier l.41-42)
	local collection: { [string]: number } = {}
	for _, t in cfg.Tours do
		local g = cfg.Gabarits[t.gabarit]
		if g and g.acquisition == "achat" and not t.retire then
			collection[t.monde] = (collection[t.monde] or 0) + cfg.Raretes[g.rarete].prixPieces
		end
	end
	for monde, total in collection do
		borne("C11", total, cfg.Invariants.collectionPieces, `{monde} : pièces de la collection`)
	end
	for _, id in clesTriees(cfg.Difficultes) do
		local d = cfg.Difficultes[id]
		verifierChamps("Difficulte", d :: any, id)
		if actif(cfg.Recompenses) then
			local gain = gainVictoire(cfg, d)
			if gain ~= cfg.Invariants.gainsVictoire[id] then
				erreur("C9", `{id} : victoire à {gain} pièces, {cfg.Invariants.gainsVictoire[id]} attendues`)
			end
			for _, r in cfg.Raretes do
				if r.ordre == d.rang then
					if gain * r.partiesCible < r.prixPieces or gain * (r.partiesCible - 1) >= r.prixPieces then
						erreur("C10", `{r.id} : cible de {r.partiesCible} parties {id} non tenue`)
					end
				end
			end
		end
	end

	-- Mobs et boss
	local mobsEmployes: Ensemble = {}
	local vitesseNormale: { [string]: number } = {}
	for _, m in cfg.Mobs do
		if #m.traits == 0 then
			vitesseNormale[m.monde] = m.vitesse
		end
	end
	for _, id in clesTriees(cfg.Mobs) do
		local m = cfg.Mobs[id]
		verifierChamps("Mob", m :: any, id)
		for _, t in m.traits do
			if not cfg.Traits[t] then
				erreur("D1", `{id} : trait inconnu {t}`)
			end
		end
		if m.pvBase <= 0 or m.vitesse <= 0 or m.armure < 0 or m.vies < 1 then
			erreur("A5", `{id} : stats hors bornes`)
		end
		if table.find(m.traits, "blinde") and m.armure <= 0 then
			erreur("A8", `{id} : blindé sans armure`)
		end
		if table.find(m.traits, "rapide") and m.vitesse <= (vitesseNormale[m.monde] or 0) then
			erreur("A8", `{id} : rapide plus lent que le mob normal du monde`)
		end
	end
	for _, id in clesTriees(cfg.Boss) do
		local b = cfg.Boss[id]
		verifierChamps("Boss", b :: any, id)
		if
			b.pvBase <= 0
			or b.multPV < 1
			or b.vitesse <= 0
			or b.armure < 0
			or b.viesSiFuite < 1
			or b.dpsContact <= 0
		then
			erreur("A5", `{id} : stats hors bornes`)
		end
		if #b.capacites ~= 2 then
			erreur("E6", `{id} : 2 capacités attendues (cahier l.161)`)
		end
		for _, cap in b.capacites do
			verifierCapacite(cap, "boss", id)
			for _, e in cap.effets do
				if e.verbe == "invoque" then
					mobsEmployes[e.valeurs.mob] = true
					local m = cfg.Mobs[e.valeurs.mob]
					if not m or m.monde ~= b.monde then
						erreur("D4", `{id} : invoque {e.valeurs.mob}, absent de son monde`)
					end
				end
			end
		end
	end

	-- F, G. Sous-maps
	local bossUtilises: Ensemble = {}
	for _, id in clesTriees(cfg.SousMaps) do
		local s = cfg.SousMaps[id]
		verifierChamps("SousMap", s :: any, id)
		if s.equilibrage then
			verifierChamps("Equilibrage", s.equilibrage :: any, id)
		end
		local d = cfg.Difficultes[s.difficulte]
		if not d then
			erreur("D1", `{id} : difficulté inconnue`)
			continue
		end
		for _, autre in cfg.SousMaps do
			local da = cfg.Difficultes[autre.difficulte]
			if autre.monde == s.monde and autre.rang < s.rang and da and da.rang > d.rang then
				erreur("G3", `{id} : plus facile que {autre.id}, de rang inférieur`)
			end
		end
		local b = cfg.Boss[s.boss]
		if not b or b.monde ~= s.monde then
			erreur("D4", `{id} : boss {s.boss} absent de son monde`)
		end
		if bossUtilises[s.boss] then
			erreur("B6", `boss {s.boss} utilisé deux fois`)
		end
		bossUtilises[s.boss] = true
		exigerSon(s.musique, `{id} : musique inconnue {s.musique}`)
		exigerSon(s.sonAmbiance, `{id} : ambiance sonore inconnue {s.sonAmbiance}`)
		verifierChamps("Ambiance", s.ambiance :: any, id)

		if b and s.rang == 1 then
			for _, cap in b.capacites do
				for _, e in cap.effets do
					if e.verbe == "desactive" or (e.verbe == "gagneTrait" and e.valeurs.trait == "cache") then
						erreur("E6", `{id} : {e.verbe} interdit sur un boss de sous-map 1 (LAC-10)`)
					end
				end
			end
		end

		-- Géométrie
		local pts = s.chemin.points
		if #pts < 2 then
			erreur("F1", `{id} : chemin trop court`)
		end
		if s.chemin.largeur <= 0 then
			erreur("F1", `{id} : chemin sans largeur`)
		end
		local depart = s.departJoueurs
		local pas = cfg.Regles.pasGrille
		if
			depart.x < s.grille.origine.x
			or depart.z < s.grille.origine.z
			or depart.x > s.grille.origine.x + s.grille.colonnes * pas
			or depart.z > s.grille.origine.z + s.grille.lignes * pas
		then
			erreur("F1", `{id} : departJoueurs hors de la grille`)
		end
		local largeurMax = s.grille.origine.x + s.grille.colonnes * cfg.Regles.pasGrille
		local hauteurMax = s.grille.origine.z + s.grille.lignes * cfg.Regles.pasGrille
		verifierChamps("Point", depart :: any, `{id}.departJoueurs`)
		for i, p in pts do
			verifierChamps("Point", p :: any, `{id}.chemin[{i}]`)
			if p.x < s.grille.origine.x or p.x > largeurMax or p.z < s.grille.origine.z or p.z > hauteurMax then
				erreur("F1", `{id} : point {i} hors de la grille`)
			end
			if i > 1 and pts[i - 1].x == p.x and pts[i - 1].z == p.z then
				erreur("F1", `{id} : segment nul au point {i}`)
			end
		end
		local vitesseMob = vitesseNormale[s.monde]
		if vitesseMob == nil then
			erreur("F2", `{id} : aucun mob sans trait dans son monde, transit incalculable`)
		else
			local transit = Chemin.transit(s, vitesseMob * d.multVitesse)
			if transit < cfg.Regles.transitMinS or transit > cfg.Regles.transitMaxS then
				erreur("F2", `{id} : transit de {transit} s hors bornes`)
			end
		end
		local posables = Stats.cellulesPosables(cfg, s)
		if posables < cfg.Regles.cellulesPosablesMin then
			erreur("F3", `{id} : {posables} cellules posables, {cfg.Regles.cellulesPosablesMin} attendues`)
		end
		local zones: Ensemble = {}
		for _, z in s.zones do
			if zones[z.id] then
				erreur("F4", `{id} : zone {z.id} en double`)
			end
			zones[z.id] = true
			local r = z.rect
			if r.col < 0 or r.lig < 0 or r.col + r.nbCol > s.grille.colonnes or r.lig + r.nbLig > s.grille.lignes then
				erreur("F4", `{id} : zone {z.id} hors de la grille`)
			end
			if r.nbCol < 1 or r.nbLig < 1 then
				erreur("F4", `{id} : zone {z.id} vide`)
			end
			for lig = r.lig, r.lig + r.nbLig - 1 do
				for col = r.col, r.col + r.nbCol - 1 do
					if Stats.surChemin(cfg, s, col, lig) then
						erreur("F4", `{id} : zone {z.id} sur le chemin en {col}, {lig}`)
					end
				end
			end
		end
		for _, e in s.mecaniques do
			verifierEffet(e, "map", `{id}.mecaniques`)
			if e.verbe == "coulee" then
				for _, z in e.valeurs.zones do
					if not zones[z] then
						erreur("F5", `{id} : coulée sur une zone inconnue {z}`)
					end
				end
				for _, z in s.zones do
					if table.find(e.valeurs.zones, z.id) and z.type ~= "lave" then
						erreur("F5", `{id} : coulée sur la zone {z.id}, qui n'est pas de la lave`)
					end
				end
				if e.valeurs.vaguesActives >= e.valeurs.periodeVagues then
					erreur("F5", `{id} : vaguesActives doit rester sous periodeVagues`)
				end
			elseif e.verbe == "courant" then
				local de, a = e.valeurs.de, e.valeurs.a
				if not de or not a or de < 1 or a > #pts or de >= a then
					erreur("F6", `{id} : segment de courant invalide`)
				end
			end
		end
		if s.difficulte == "cauchemar" and #s.mecaniques == 0 then
			erreur("E7", `{id} : mécanique de map obligatoire en Cauchemar`)
		end

		-- Vagues
		local v = s.vagues
		local attendu = 1
		local traitsPresents: Ensemble = {}
		for _, tranche in v.tranches do
			if tranche.de ~= attendu then
				erreur("G1", `{id} : tranche commençant en {tranche.de}, {attendu} attendu`)
			end
			if tranche.a < tranche.de or #tranche.poids == 0 then
				erreur("G1", `{id} : tranche vide en vague {tranche.de}`)
			end
			attendu = tranche.a + 1
			local total, essaim = 0, 0
			for _, p in tranche.poids do
				mobsEmployes[p.mob] = true
				if p.poids <= 0 then
					erreur("G1", `{id} : poids négatif ou nul pour {p.mob}`)
				end
				local m = cfg.Mobs[p.mob]
				if not m or m.monde ~= s.monde then
					erreur("G2", `{id} : mob {p.mob} absent de son monde`)
				else
					if s.rang == 1 and tranche.de <= cfg.Progression.tutoriel.vagues and #m.traits > 0 then
						erreur("G5", `{id} : trait dans les vagues du tutoriel`)
					end
					total += p.poids
					for _, t in m.traits do
						traitsPresents[t] = true
						if t == "essaim" then
							essaim += p.poids
						end
					end
				end
			end
			if total > 0 and essaim / total > v.partEssaimMax + 1e-9 then
				erreur("G6", `{id} : part d'essaim au-delà de {v.partEssaimMax}`)
			end
		end
		if attendu ~= d.vagues + 1 then
			erreur("G1", `{id} : tranches jusqu'à {attendu - 1}, {d.vagues} attendues`)
		end
		for _, sp in v.speciales do
			local somme = 0
			for _, c in sp.corps do
				somme += c.n
				mobsEmployes[c.mob] = true
				local m = cfg.Mobs[c.mob]
				if not m or m.monde ~= s.monde then
					erreur("G2", `{id} : vague spéciale {sp.vague}, mob {c.mob} absent de son monde`)
				end
			end
			if somme ~= cfg.Regles.corpsBase + cfg.Regles.corpsParVague * sp.vague then
				erreur("G10", `{id} : vague spéciale {sp.vague}, {somme} corps`)
			end
			if sp.vague % cfg.Regles.miniBoss.periodeVagues == 0 then
				erreur(
					"G10",
					`{id} : vague spéciale {sp.vague} sur un multiple de {cfg.Regles.miniBoss.periodeVagues}`
				)
			end
		end
		if #s.traits < d.traitsMin or #s.traits > d.traitsMax then
			erreur("G3", `{id} : {#s.traits} traits dominants, {d.traitsMin} à {d.traitsMax} attendus`)
		end
		for _, t in s.traits do
			if not traitsPresents[t] then
				erreur("G4", `{id} : trait dominant {t} sans mob dans les tranches`)
			end
		end
		local mb = cfg.Mobs[v.miniBoss]
		if not mb or mb.monde ~= s.monde then
			erreur("G2", `{id} : mini-boss {v.miniBoss} absent de son monde`)
		end
		local pvMax, dansPool = 0, false
		for _, tranche in v.tranches do
			for _, p in tranche.poids do
				local m = cfg.Mobs[p.mob]
				if m and m.pvBase > pvMax and #m.traits <= 2 then
					pvMax = m.pvBase
				end
				dansPool = dansPool or p.mob == v.miniBoss
			end
		end
		if not dansPool or (mb and mb.pvBase ~= pvMax) then
			erreur("G2", `{id} : mini-boss hors du pool ou pas le plus lourd (LAC-08)`)
		end
		local loi = v.loi
		if loi.mode == "espacement" then
			if loi.finS > loi.debutS or loi.finS <= 0 then
				erreur("G7", `{id} : espacement de fin incohérent`)
			end
			local combatZone = cfg.Gabarits.zone and cfg.Gabarits.zone.fiches.base.combat
			if vitesseMob and combatZone and combatZone.forme == "zone" then
				local d0 = vitesseMob * d.multVitesse * loi.finS
				if d0 > combatZone.rayon then
					local texte = string.format("%.1f", d0)
					alerte(
						"G9",
						`{id} : {texte} studs entre corps en fin de vague, rayon Zone {combatZone.rayon} (OUB-1)`
					)
				end
			end
		elseif loi.dureeS <= 0 then
			erreur("G7", `{id} : durée de vague nulle ou négative`)
		end
		local declenchement = loi.declenchement
		if declenchement.type == "minuteur" and declenchement.intervalleS <= 0 then
			erreur("G7", `{id} : minuteur de vague nul ou négatif`)
		end
		local corpsMax = cfg.Regles.corpsBase + cfg.Regles.corpsParVague * d.vagues
		local mecaEssaim = cfg.Traits.essaim and cfg.Traits.essaim.mecanique
		local essaimMax = if mecaEssaim and mecaEssaim.type == "essaim" then mecaEssaim.multNombre else 1
		local pire = math.ceil(corpsMax * (1 + v.partEssaimMax * (essaimMax - 1)))
		if pire > cfg.Regles.maxEnnemis then
			alerte("G8", `{id} : {pire} ennemis dans la dernière vague`)
		end

		-- Deck contre (LAC-29)
		for _, t in s.traits do
			local couvert = false
			for _, gabaritId in s.deckContre do
				for _, tour in cfg.Tours do
					if tour.monde == s.monde and tour.gabarit == gabaritId and not tour.supplementaire then
						local fiche = Stats.fiche(cfg, tour)
						if fiche and fiche.contres[t :: Types.TraitId] ~= nil then
							couvert = true
						end
					end
				end
			end
			if not couvert then
				erreur("I3", `{id} : deck contre sans réponse au trait {t}`)
			end
		end
	end
	for _, b in cfg.Boss do
		if not bossUtilises[b.id] then
			cardinal("B6", `boss {b.id} sans sous-map`)
		end
	end
	for _, id in clesTriees(cfg.Mobs) do
		if not mobsEmployes[id] then
			cardinal("G11", `{id} : ni pool, ni vague spéciale, ni invoque`)
		end
	end

	-- H. Monétisation
	local mon = cfg.Monetisation
	local bons: { [string]: number } = {}
	local tourParProduit: { [string]: number } = {}
	local fichesProduits: { [string]: Types.Produit } = if actif(mon) then mon.produits else {}
	local fichesPasses: { [string]: Types.Passe } = if actif(mon) then mon.passes else {}
	for _, id in clesTriees(fichesProduits) do
		local p = mon.produits[id]
		if string.sub(id, 1, 5) ~= "prod_" or p.id ~= id then
			erreur("A1", `produit mal nommé : {id}`)
		end
		local a = p.accorde
		if a.type == "credit" then
			if not cfg.Raretes[a.rarete] then
				erreur("D5", `{id} : rareté inconnue`)
			end
			if a.monde and not cfg.Mondes[a.monde] then
				erreur("D5", `{id} : monde inconnu`)
			end
			if not p.retire then
				bons[a.rarete] = (bons[a.rarete] or 0) + 1
			end
		elseif a.type == "tour" then
			if not cfg.Tours[a.tour] then
				erreur("D5", `{id} : tour inconnue {a.tour}`)
			end
			if not p.retire then
				tourParProduit[a.tour] = (tourParProduit[a.tour] or 0) + 1
			end
		end
	end
	for _, id in clesTriees(fichesPasses) do
		local p = mon.passes[id]
		if string.sub(id, 1, 5) ~= "pass_" or p.id ~= id then
			erreur("A1", `pass mal nommé : {id}`)
		end
		if p.accorde.type == "tour" and not p.retire then
			tourParProduit[p.accorde.tour] = (tourParProduit[p.accorde.tour] or 0) + 1
		end
	end
	if actif(mon) then
		if mon.achatTour == "bons" then
			for rarete in cfg.Raretes do
				if not bons[rarete] then
					erreur("H1", `mode bons : aucun bon actif pour {rarete}`)
				end
			end
		else
			for _, t in cfg.Tours do
				local g = cfg.Gabarits[t.gabarit]
				if g and g.acquisition == "achat" and not t.retire and tourParProduit[t.id] ~= 1 then
					cardinal("H1", `mode {mon.achatTour} : {t.id} sans fiche Robux unique`)
				end
			end
		end
		for _, env in { "test", "production" } do
			local vus2: { [number]: string } = {}
			local function controler(id: string, ids: Types.IdsParEnv, retire: boolean)
				local asset = (ids :: any)[env]
				if asset then
					if vus2[asset] then
						erreur("H2", `{env} : {id} et {vus2[asset]} partagent l'asset {asset}`)
					end
					vus2[asset] = id
				elseif env == "production" and cfg.Environnements.universes.production and not retire then
					erreur("H3", `{id} sans id de production`)
				end
			end
			for _, id in clesTriees(mon.produits) do
				controler(id, mon.produits[id].ids, mon.produits[id].retire)
			end
			for _, id in clesTriees(mon.passes) do
				controler(id, mon.passes[id].ids, mon.passes[id].retire)
			end
		end
		local passVus: Ensemble = {}
		for _, p in mon.passes do
			if not p.retire then
				passVus[p.accorde.type] = true
			end
		end
		for _, attendu in { "multRevenus", "vitesseMax", "presetsDeck" } do
			if not passVus[attendu] then
				erreur("H4", `pass manquant : {attendu}`)
			end
		end
		for _, vitesse in cfg.Regles.vitesses do
			if vitesse.pass and not mon.passes[vitesse.pass] then
				erreur("H4", `vitesse ×{vitesse.mult} : pass inconnu {vitesse.pass}`)
			end
		end
	end

	-- I. Decks de test
	local decks: Ensemble = {}
	local function verifierDeck(id: string, gabarits: { Types.GabaritId })
		if #gabarits ~= cfg.Progression.deck.taille then
			erreur("I1", `deck {id} : {cfg.Progression.deck.taille} gabarits attendus`)
		end
		local dejaVus: Ensemble = {}
		local legendaires, ouverture = 0, false
		for _, gabaritId in gabarits do
			local g = cfg.Gabarits[gabaritId]
			if not g then
				erreur("D1", `deck {id} : gabarit inconnu {gabaritId}`)
				continue
			end
			if dejaVus[gabaritId] then
				erreur("I1", `deck {id} : {gabaritId} en double`)
			end
			dejaVus[gabaritId] = true
			if g.rarete == "legendaire" then
				legendaires += 1
			end
			ouverture = ouverture or g.cout <= cfg.Economie.cashDepart
		end
		if legendaires > cfg.Progression.deck.legendairesMax then
			erreur("I1", `deck {id} : plus d'un Légendaire`)
		end
		if not ouverture then
			erreur("I1", `deck {id} : aucune tour posable avec le cash de départ (LAC-28)`)
		end
	end
	for _, s in cfg.SousMaps do
		verifierDeck(`contre/{s.id}`, s.deckContre)
	end
	if actif(cfg.DecksTest) then
		for _, deck in cfg.DecksTest.decks do
			decks[deck.id] = true
			verifierDeck(deck.id, deck.gabarits)
		end
		for _, attendu in { "generique", "mono", "zone", "controle_lourde", "greedy" } do
			if not decks[attendu] then
				erreur("I1", `deck de test manquant : {attendu}`)
			end
		end
		for _, deck in cfg.DecksTest.decks do
			if deck.id == "generique" then
				for _, gabaritId in deck.gabarits do
					local g = cfg.Gabarits[gabaritId]
					if g and g.role == "contre" then
						erreur("I2", `générique : tour Contre interdite (ECO-16)`)
					end
					if g then
						for _, fiche in g.fiches do
							if revele(fiche.effets, "cache") then
								erreur(
									"I2",
									`générique : {gabaritId} a la détection dès le niveau 0 (ECO-3, ECO-16)`
								)
							elseif revele(fiche.perk, "cache") then
								erreur("I2", `générique : {gabaritId} gagne la détection au niveau 3`)
							end
						end
					end
				end
			end
		end
	end

	-- D. Textes (CONX-8)
	local textesActifs = actif(cfg.Textes)
	local function exigerTexte(cle: string)
		if textesActifs and not cfg.Textes.cles[cle] then
			cardinal("D6", `texte manquant : {cle}`)
		end
	end
	for id in cfg.Tours do
		exigerTexte(`{id}.nom`)
		exigerTexte(`{id}.desc`)
		exigerTexte(`{id}.perk`)
		exigerTexte(`{id}.ultime`)
	end
	for _, section in { cfg.Mobs, cfg.Boss, cfg.SousMaps } :: { { [string]: any } } do
		for id in section do
			exigerTexte(`{id}.nom`)
		end
	end
	for _, b in cfg.Boss do
		for _, cap in b.capacites do
			exigerTexte(`{cap.id}.nom`)
		end
	end
	for _, m in cfg.Mondes do
		exigerTexte(`monde_{m.id}.nom`)
		exigerTexte(`monnaie_{m.monnaie}.nom`)
	end

	-- Modèles (seulement à partir de l'étape 7)
	if actif(cfg.Modeles) and #cfg.Modeles.manifeste > 0 then
		local noms: Ensemble = {}
		for _, m in cfg.Modeles.manifeste do
			noms[m.nom] = true
		end
		for id, t in cfg.Tours do
			if not noms[id] or not noms[`{id}_ultime`] then
				cardinal("D7", `{id} : modèle absent du manifeste`)
			end
			local fiche = Stats.fiche(cfg, t)
			if fiche and fiche.combat.forme == "invocation" and not noms[`{id}_unite`] then
				cardinal("D7", `{id} : modèle d'unité absent du manifeste`)
			end
		end
		for _, section in { cfg.Mobs, cfg.Boss } :: { { [string]: any } } do
			for id in section do
				if not noms[id] then
					cardinal("D7", `{id} : modèle absent du manifeste`)
				end
			end
		end
		for _, s in cfg.SousMaps do
			if not noms[s.decor] then
				cardinal("D7", `{s.id} : décor absent du manifeste`)
			end
			if s.ambiance.ciel and not noms[s.ambiance.ciel] then
				cardinal("D7", `{s.id} : ciel absent du manifeste`)
			end
		end
		for _, m in cfg.Mondes do
			if not noms[m.portail] or not noms[m.ciel] then
				cardinal("D7", `{m.id} : portail ou ciel absent du manifeste`)
			end
		end
		if actif(cfg.Hub) and not noms[cfg.Hub.decor] then
			cardinal("D7", "décor du hub absent du manifeste")
		end
	end

	-- Icônes (seulement à partir de l'étape 7)
	if compter(cfg.Atlas) > 0 then
		for id in cfg.Tours do
			if not cfg.Atlas[id] then
				cardinal("D8", `{id} : icône absente de l'atlas`)
			end
		end
		for id, t in cfg.Traits do
			if not cfg.Atlas[t.icone] then
				cardinal("D8", `trait {id} : icône absente de l'atlas`)
			end
		end
	end

	-- J. Couche Roblox
	local NOMS = {
		"Arrivee",
		"Placer",
		"Ameliorer",
		"Vendre",
		"Cibler",
		"Capacite",
		"DemanderVitesse",
		"Pret",
		"PasserCinematique",
		"Abandonner",
		"RetourHub",
		"ChoisirDeck",
		"SauverDeck",
		"AcheterPieces",
		"RecupererRapide",
		"DemanderInvite",
		"UtiliserBon",
		"EntrerFile",
		"QuitterFile",
		"JouerSolo",
		"Reglages",
		"EtapeTutoriel",
	}
	for _, nom in NOMS do
		if not cfg.Intentions.schemas[nom] then
			erreur("J1", `intention sans schéma : {nom}`)
		end
	end
	if compter(cfg.Intentions.schemas) ~= #NOMS then
		erreur("J1", "intention inconnue dans les schémas")
	end
	local function verifierArg(nom: string, arg: Types.ArgIntention)
		local section: string? = nil
		if arg.type == "id" then
			section = arg.section
		elseif arg.type == "liste" then
			section = arg.id
		elseif arg.type == "optionnel" then
			verifierArg(nom, arg.arg)
		end
		if section and (cfg :: any)[section] == nil then
			erreur("J1", `intention {nom} : section inconnue {section}`)
		end
	end
	for _, nom in clesTriees(cfg.Intentions.schemas) do
		for _, arg in cfg.Intentions.schemas[nom].args do
			verifierArg(nom, arg)
		end
	end
	if cfg.Reseau.chargeMaxNonFiable > CHARGE_NON_FIABLE_MAX then
		erreur("J2", `charge non fiable au-delà de {CHARGE_NON_FIABLE_MAX} octets`)
	end
	local per = cfg.Persistance
	if actif(per) and not (per.autosaveS < per.verrouTtlS and per.verrouTtlS < per.chargementMaxS) then
		erreur("J3", "autosave < TTL du verrou < attente de chargement exigé (MON-5)")
	end

	-- Références diverses
	if not cfg.SousMaps[cfg.Progression.tutoriel.sousMap] or not cfg.SousMaps[cfg.Debug.sousMap] then
		erreur("D1", "tutoriel ou partie de test sur une sous-map inconnue")
	end
	for _, id in cfg.Debug.deck do
		if not cfg.Tours[id] then
			erreur("D1", `Debug.deck : tour inconnue {id}`)
		end
	end
	if actif(cfg.Hub) then
		exigerSon(cfg.Hub.musique, "hub : musique inconnue")
		exigerSon(cfg.Hub.sonAmbiance, "hub : ambiance sonore inconnue")
	end

	return rapport
end

-- Un plantage de Validation est un refus, jamais un passage.
function Validation.verifier(cfg: Config): Rapport
	local ok, resultat = pcall(verifier, cfg)
	if ok then
		return resultat
	end
	return { erreurs = { `Z0 Validation a planté : {resultat}` }, avertissements = {} }
end

return Validation
