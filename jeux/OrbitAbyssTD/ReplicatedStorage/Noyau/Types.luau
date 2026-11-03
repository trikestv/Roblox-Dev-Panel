--!strict
-- Types.luau : tous les types d'OrbitAbyssTD, seul module de types du jeu, copie unique.
-- Le noyau ne requiert rien hors de son dossier ; Config, Protocole, serveur et client requièrent ce module.
-- Aucune valeur, aucun type Roblox : il coûte 0 à l'exécution, compile en --platform=standard, se charge sous Lune.
--
-- Conventions
-- - Identifiants ASCII stables, séparés des libellés. Un libellé vit dans Textes sous "<id>.nom".
-- - Aucun code ne découpe un identifiant : le préfixe sert à Validation, jamais à la logique.
-- - pct, part, mult : fractions ou multiplicateurs sans unité. Suffixe S : secondes de temps de partie.
-- - taux : dégâts par seconde du DoT, à l'échelle Monde 1. Les intérêts de la Banque sont un pct, monétaire, sans facteur.
-- - Longueurs en studs. cout, cash, montant, plafond : dollars de partie, jamais multipliés par le facteur de monde.
-- - Fiches et état de partie à l'échelle Monde 1. Le facteur de monde n'entre jamais dans le pas de simulation :
--   Noyau/Stats l'applique une seule fois, à l'affichage, aux champs de ChampAFacteur (ARCHITECTURE §4).
-- - Couleurs "#RRGGBB" : Color3 n'existe pas sous Lune.
-- - Ce qui pèse sur la simulation est une liste ordonnée, jamais un dictionnaire parcouru avec pairs.
-- - Le mode strict ne garantit pas le refus d'un champ en trop, et le résultat dépend du solveur : A3, E2 et D1 restent obligatoires.

-- ── Identifiants fermés : les ajouter touche le moteur ───────────────────────────────────────────────

-- Ces trois valeurs sont les clés de `worlds` dans la sauvegarde (cahier l.30).
export type MondeId = "space" | "earth" | "water"
export type RareteId = "commune" | "rare" | "epique" | "legendaire"
export type DifficulteId = "facile" | "normal" | "difficile" | "cauchemar"
export type GabaritId =
	"starter"
	| "rapide"
	| "sniper"
	| "zone"
	| "lourde"
	| "antiair"
	| "dot"
	| "controle"
	| "etourdissement"
	| "support"
	| "invocateur"
	| "ferme"
	| "banque"
	| "piege"
	| "chaine"
	| "debuff"
	| "contre1"
	| "contre2"
	| "legendaire"
export type TraitId =
	"rapide"
	| "blinde"
	| "bouclier"
	| "cache"
	| "volant"
	| "regeneration"
	| "essaim"
	| "immerge"
	| "fouisseur"
export type RoleId = "attaque" | "controle" | "soutien" | "economie" | "contre" | "legendaire"
export type ModeCiblage = "premier" | "dernier" | "plusFort" | "plusProche"
export type EnvId = "studio" | "test" | "production"
export type ModePlace = "hub" | "partie"
-- prototype : cardinalités en alerte (étapes 3 à 5) ; lancement : égalité avec le cahier ; extension : minimums.
export type NiveauContenu = "prototype" | "lancement" | "extension"

-- ── Identifiants ouverts : une entrée de config suffit ───────────────────────────────────────────────

export type TourId = string -- "tour_<monde>_<nom>", sauvegardé
export type MobId = string -- "mob_<monde>_<nom>"
export type BossId = string -- "boss_<monde>_<nom>"
export type SousMapId = string -- "map_<monde>_<nom>", sauvegardé
export type ProduitId = string -- "prod_<nom>", sauvegardé dans les reçus
export type PassId = string -- "pass_<nom>"
export type SkinId = string -- "skin_<nom>", sauvegardé
export type CapaciteId = string -- "cap_<nom>"
export type SonId = string -- "son_<nom>"
export type VfxId = string -- "vfx_<nom>"
export type ZoneId = string -- unique dans sa sous-map
export type VarianteId = string -- unique dans son gabarit
export type Couleur = string -- "#RRGGBB"

-- ── Valeurs communes ─────────────────────────────────────────────────────────────────────────────────

-- Constante, ou table d'une valeur par niveau : l'index 1 est le niveau 0. Longueur égale à la courbe.
export type ParNiveau = number | { number }
export type Point = { x: number, z: number, y: number? } -- y : visuel seulement, le moteur reste en XZ
export type RectCellules = { col: number, lig: number, nbCol: number, nbLig: number }
-- Champs multipliés par le facteur de monde à l'affichage. Validation refuse un champ d'effet non classé.
export type ChampAFacteur = "degats" | "taux" | "valeur" | "pvUnite" | "dpsUnite" | "dpsContact" | "armure" | "pvBase"

-- ── Langage d'effets (CON-7) : 22 verbes en config, le 23e (regenere) vient de Trait.mecanique ───────

export type Quand =
	"permanent"
	| "aura"
	| "tir"
	| "impact"
	| "contact"
	| "mort"
	| "seuilPV"
	| "periode"
	| "debutVague"
	| "miVague"
	| "finVague"
	| "actif"
export type Selecteur =
	"soi"
	| "cible"
	| "rayon"
	| "multi"
	| "chaine"
	| "perce"
	| "voisins"
	| "point"
	| "tours"
	| "joueur"
	| "carte"
export type Condition = "sansFuite" | "premierEffet"
-- Listes écrites en string : dans une union de tables, le solveur par défaut ne type pas un tableau de littéraux.
export type ListeFiltres = { string } -- "sol", "volant", "cache", "immerge", "boss"
-- Jamais une stat à l'échelle du monde : un perk ne touche ni dégâts ni PV (LAC-12).
export type StatModifiable =
	"portee"
	| "rayon"
	| "cooldownS"
	| "perceCibles"
	| "ciblesMax"
	| "ignoreArmure"
	| "unitesMax"
	| "uniteBlocages"
	| "plafondInterets"
	| "interetsApresBonus"
	| "capaciteCooldownS"
	| "capaciteMult"

type E<V, W> = {
	verbe: V,
	valeurs: W,
	quand: Quand,
	cible: Selecteur,
	filtre: ListeFiltres?,
	seuils: { number }?, -- quand = "seuilPV" : une fois par seuil, de 1 vers 0
	periodeS: number?, -- quand = "periode"
	tous: number?, -- 1 fois sur k, par compteur : aucun dé en combat
	si: Condition?,
}

-- Durées en secondes de temps de partie, 0 = tant que dans le rayon. Noyau/Stats les convertit en pas.
export type Effet =
	E<"degats", { mult: number?, valeur: ParNiveau?, zone: boolean?, ignore: number?, rayon: number?, n: number? }>
	| E<"dot", { taux: ParNiveau, duree: number, piles: number, rayon: number?, n: number? }> -- piles = 1 : option B d'ECO-8
	| E<"ralentit", { pct: ParNiveau, duree: number, rayon: number?, n: number? }>
	| E<"etourdit", { duree: ParNiveau, dureeBoss: number?, rayon: number?, n: number? }>
	| E<"marque", { pct: ParNiveau, duree: number, rayon: number?, n: number? }>
	| E<"reduitArmure", { valeur: ParNiveau?, pct: number?, duree: number?, piles: number?, rayon: number?, n: number? }> -- valeur : à facteur
	| E<"retireTrait", { trait: string, multBouclier: number? }>
	| E<"revele", { trait: string }> -- sur "soi" : pour cette tour ; en aura : pour toutes les tours
	| E<"modifie", { stat: string, ajout: number?, mult: number?, fixe: number? }> -- stat : StatModifiable
	| E<"buff", { stat: string, pct: ParNiveau }> -- "cadence" ou "portee"
	| E<"recharge", { n: number }>
	| E<"desactive", { n: number, duree: number, rayon: number }>
	| E<
		"deploie",
		{
			pvUnite: number,
			dpsUnite: number,
			vitesse: number,
			dureeMax: number,
			unitesMax: number,
			blocages: number,
			exposantPV: number, -- PV × m^exposant, dégâts × m (LAC-15)
		}
	>
	| E<"revenu", { montant: ParNiveau?, pctBonus: number? }>
	| E<"interets", { pct: ParNiveau, plafond: ParNiveau }>
	| E<"gagneTrait", { trait: string, duree: number }> -- plonge = immerge, furtif = cache
	| E<"bouclierPV", { pct: number }> -- LAC-11, distinct du trait Bouclier
	| E<"accelere", { pct: number, duree: number }>
	| E<"invoque", { mob: MobId, n: number, maxVivants: number }>
	| E<"courant", { mult: number, de: number?, a: number? }> -- de, a : indices de points ; absents en aura de Turbine
	| E<
		"coulee",
		{ zones: { ZoneId }, periodeVagues: number, vaguesActives: number, preavisVagues: number, vagueDepart: number }
	> -- zones : dans l'ordre d'activation
	| E<"assombrit", { mult: number }> -- sauf dans le rayon d'un revele immerge

-- Légendaire : l'intention du joueur déclenche les effets en quand = "actif" (LAC-13).
export type Activation = {
	cooldownS: number,
	disponibleApresS: number,
	viseePoint: boolean,
	gainDureeParNiveau: number,
}

export type Capacite = {
	id: CapaciteId,
	effets: { Effet }, -- quand = "seuilPV" ou "periode" pour un boss, "actif" pour un Légendaire
	activation: Activation?,
	vfx: VfxId,
	son: SonId,
}

-- ── Mondes, raretés, traits ──────────────────────────────────────────────────────────────────────────

export type Monde = {
	id: MondeId,
	ordre: number,
	facteur: number, -- 1 / 2,2 / 4,5
	monnaie: string, -- clé de texte "monnaie_<id>.nom"
	palette: { fond: Couleur, signature: Couleur, accent: Couleur },
	portail: string, -- Model du hub
	ciel: string, -- Sky par défaut du monde, surchargé par Ambiance.ciel
	dossierAssets: string, -- ServerStorage.Assets/<dossier>/{Tours,Mobs,Boss,Decors}
}

export type Rarete = {
	id: RareteId,
	ordre: number,
	couleur: Couleur,
	prixPieces: number,
	prixRobuxDefaut: number, -- documentaire, jamais affiché ni contrôlé (MON-14)
	partiesCible: number, -- parties de la difficulté de même rang pour payer une tour (cahier l.42)
}

export type MecaniqueTrait =
	{ type: "aucune" } -- rapide, blindé : portés par les stats du mob
	| { type: "bouclier", multZone: number }
	| { type: "cache" }
	| { type: "volant", multNonContre: number }
	| { type: "regeneration", pctParS: number } -- verbe regenere
	| { type: "essaim", multNombre: number, diviseurPV: number, espacementS: number }
	| { type: "phase", cycleS: number, dureeS: number }

-- Code couleur (cahier l.58). plein : corps teinté ; translucide : corps teinté et transparent ; contour : corps blanc,
-- contour teinté. Deux traits : rendu du premier, contour du second.
export type RenduTrait = "plein" | "translucide" | "contour"

export type Trait = {
	id: TraitId,
	couleur: Couleur,
	rendu: RenduTrait,
	icone: string,
	priorite: number, -- départage l'ordre d'un mob à deux traits (CONX-6)
	mecanique: MecaniqueTrait,
}

-- ── Gabarits et tours ────────────────────────────────────────────────────────────────────────────────

export type Combat =
	{
		forme: "mono",
		degats: ParNiveau,
		cooldownS: ParNiveau,
		portee: number,
		ciblesMax: number,
		ignoreArmure: number,
		multTrait: { [string]: number }?, -- Anti-air, Foreuse ; une tour préfère le trait qu'elle multiplie
	}
	| {
		forme: "zone",
		degats: ParNiveau,
		cooldownS: ParNiveau,
		portee: number,
		rayon: number,
		ciblesConvention: number, -- 3 pour le $/DPS nominal (LAC-01)
	}
	| {
		forme: "perce",
		degats: ParNiveau,
		cooldownS: ParNiveau,
		portee: number,
		perceCibles: number,
		perceLongueur: number,
	}
	| {
		forme: "chaine",
		degats: ParNiveau,
		cooldownS: ParNiveau,
		portee: number,
		chaineCibles: number,
		attenuation: number,
		rayonRebond: number,
	}
	| { forme: "contact", degats: ParNiveau, charges: ParNiveau } -- pose sur le chemin, rayon 0 hors perk
	| { forme: "aura", portee: number } -- le rayon de l'aura est la portée
	| { forme: "invocation", portee: number } -- portée = rayon de pose ; cadence dans l'effet deploie
	| { forme: "economie" }

export type Montee =
	{ mode: "dps", partDegats: number, cooldownMinS: number? } -- dégâts × m^p, cadence × m^(1-p), surplus en dégâts
	| { mode: "valeurs" } -- seules les tables ParNiveau évoluent

-- Fiche complète, sans héritage ni fusion. Noyau/Stats compile combat en effet degats (forme vers sélecteur).
export type Fiche = {
	montee: Montee,
	combat: Combat,
	effets: { Effet }, -- dès le niveau 0
	perk: { Effet }, -- au niveau Ameliorations.niveauPerk
	ultime: { Effet }, -- au niveau Ameliorations.niveauUltime
	contres: { [TraitId]: number }, -- trait contré -> niveau à partir duquel il l'est (LAC-29)
	capacite: Capacite?, -- Légendaire
	animUnite: ProfilAnim?, -- Invocateur, obligatoire pour lui : profil de l'unité déployée
}

export type ProfilVfx = { famille: VfxId, couleur: Couleur, taille: number, texture: string?, impact: VfxId? }
export type ProfilSon = { base: SonId, vitesse: number, volume: number, filtre: string? }
export type ProfilAnim = {
	repos: "fixe" | "flotte" | "roule" | "marche" | "ondule",
	amplitude: number,
	periodeS: number,
	recul: number,
}

export type Gabarit = {
	id: GabaritId,
	rarete: RareteId,
	role: RoleId,
	cout: number,
	emprise: number, -- 1 ou 2 cellules de côté (LAC-30)
	placement: "sol" | "chemin",
	acquisition: "offerte" | "recuperee" | "achat", -- Starter, Rapide, le reste
	ciblageDefaut: ModeCiblage,
	maxParJoueur: number?, -- LAC-35, CON-19
	groupeLimite: "economie"?,
	plafondEcartDps: number?, -- LAC-39 : Rapide 0,08, Légendaire 0,04 ; sinon Regles.plafondEcartDpsDefaut
	anim: ProfilAnim,
	fiches: { [VarianteId]: Fiche }, -- "base", ou une fiche par variante (Contre 1, Contre 2, Légendaire, sonar)
}

export type NiveauCourbe = {
	multCout: number, -- coût de CETTE amélioration, en multiple du coût de base
	multDps: number, -- DPS cumulé
	multPortee: number, -- portée cumulée, auras comprises
}
export type Ameliorations = { niveaux: { NiveauCourbe }, niveauPerk: number, niveauUltime: number }

export type Ecarts = { -- + = gain. cadence : cooldown ÷ (1 + e). Somme nulle, |e| <= 0,15 (LAC-39)
	degats: number?,
	cadence: number?,
	portee: number?,
	rayon: number?,
}

-- Une tour = une entrée. Modèles par convention dans Assets/<dossier>/Tours : <id>, <id>_ultime, et <id>_unite pour un Invocateur.
export type Tour = {
	id: TourId,
	monde: MondeId,
	gabarit: GabaritId,
	variante: VarianteId?, -- clé de Gabarit.fiches ; nil = "base"
	ecarts: Ecarts?,
	vfx: ProfilVfx,
	vfxUltime: ProfilVfx,
	son: ProfilSon,
	retire: boolean?, -- plus proposée, mais gardée pour les sauvegardes
	supplementaire: boolean?, -- hors des 19 : jamais choisie par une résolution gabarit vers tour, jamais offerte ni récupérée
}

-- ── Ennemis ──────────────────────────────────────────────────────────────────────────────────────────

export type Mob = {
	id: MobId,
	monde: MondeId,
	pvBase: number, -- avant diviseur d'essaim et avant facteur de monde
	vitesse: number, -- studs/s, avant Vitesse× de la difficulté
	armure: number, -- A0, échelle Monde 1
	vies: number, -- retirées par une fuite, par unité
	traits: { TraitId }, -- l'ordre donne rendu puis contour
	dpsContact: number, -- subi par un invoqué (LAC-15)
	couleur: Couleur?, -- sinon rendu des traits ; sans trait, Regles.couleurMobDefaut
	anim: ProfilAnim,
}

export type Boss = {
	id: BossId,
	monde: MondeId,
	pvBase: number,
	multPV: number, -- ×6 du cahier, appliqué aux PV déjà mis à l'échelle
	vitesse: number,
	armure: number,
	viesSiFuite: number, -- 100 = défaite (LAC-20), DECISIONS Q7
	dpsContact: number,
	couleur: Couleur, -- rouge (cahier l.58)
	traits: { TraitId },
	capacites: { Capacite }, -- exactement 2 (cahier l.161)
	cinematique: { dureeS: number, passableSolo: boolean },
	anim: ProfilAnim,
}

export type RegleMiniBoss = { -- LAC-08, CON-3
	periodeVagues: number,
	multPV: number,
	multVitesse: number,
	vies: number,
	echelle: number,
	teinte: Couleur,
}

-- ── Difficultés, sous-maps, vagues ───────────────────────────────────────────────────────────────────

export type Difficulte = {
	id: DifficulteId,
	rang: number,
	vagues: number,
	multPV: number,
	multVitesse: number,
	recompense: number,
	traitsMin: number,
	traitsMax: number,
	rampeVagues: number?, -- ECO-2, option : nil = multiplicateur plein dès la vague 1
	dureeCibleS: number?, -- MON-19, DECISIONS Q6
}

export type Chemin = { points: { Point }, largeur: number } -- premier point = entrée, dernier = sortie
export type Grille = { origine: Point, colonnes: number, lignes: number } -- pas dans Regles.pasGrille
export type Zone = { id: ZoneId, type: "interdite" | "lave", rect: RectCellules }

-- Pas de champ de brouillard : Lighting masque FogStart et FogEnd dès qu'un Atmosphere existe. Il passe par densite et voile.
-- Le style d'éclairage (LightingStyle, PrioritizeLightingQuality) est réglé une fois dans la place, pas par sous-map.
export type Ambiance = {
	heure: number, -- Lighting.ClockTime
	accent: Couleur,
	atmosphere: {
		densite: number,
		decalage: number,
		couleur: Couleur,
		decroissance: Couleur,
		eclat: number,
		voile: number,
	},
	bloom: { intensite: number, taille: number, seuil: number },
	correction: { luminosite: number, contraste: number, saturation: number, teinte: Couleur },
	rayons: { intensite: number, etalement: number }?, -- god rays (cahier l.54) : SunRaysEffect sous Lighting
	ciel: string?, -- nil = Monde.ciel
}

export type Declenchement = { type: "finDeVague" } | { type: "minuteur", intervalleS: number }
export type LoiVague = -- ECO-17 : balayée par le simulateur, jamais écrite en dur dans le spawner
	{ mode: "espacement", debutS: number, finS: number, declenchement: Declenchement }
	| { mode: "duree", dureeS: number, declenchement: Declenchement }

export type PoidsMob = { mob: MobId, poids: number } -- liste : pairs casserait le déterminisme
export type Tranche = { de: number, a: number, poids: { PoidsMob } }
-- Remplace le tirage de cette vague ; la somme des n vaut corpsBase + corpsParVague × vague.
export type VagueSpeciale = { vague: number, corps: { { mob: MobId, n: number } } }

export type ProfilVagues = { -- CONX-5 : 12 profils au lieu de 345 vagues
	loi: LoiVague,
	tranches: { Tranche }, -- couvrent 1..N sans trou
	speciales: { VagueSpeciale },
	partEssaimMax: number,
	miniBoss: MobId,
}

export type Equilibrage = { -- surcharges par sous-map, nil = valeur globale (LAC-07)
	cashDepart: number?,
	croissancePV: number?,
	viesMiniBoss: number?,
}

-- Une sous-map = un fichier. Géométrie, vagues, ambiance et mécaniques sont dans la même entrée.
export type SousMap = {
	id: SousMapId,
	monde: MondeId,
	rang: number, -- consécutifs de 1 à n, n = 4 en lancement : N+1 se débloque en battant N
	difficulte: DifficulteId,
	boss: BossId,
	chemin: Chemin,
	grille: Grille,
	zones: { Zone },
	departJoueurs: Point, -- apparition des avatars ; visuel seulement, le noyau l'ignore
	traits: { TraitId }, -- traits dominants, à comparer à Difficulte.traitsMin/Max
	vagues: ProfilVagues,
	mecaniques: { Effet }, -- verbes de mécanique uniquement
	equilibrage: Equilibrage?,
	deckContre: { GabaritId }, -- 6e deck de test (LAC-28)
	ambiance: Ambiance,
	musique: SonId,
	sonAmbiance: SonId,
	decor: string, -- nom du Model dans ServerStorage/Assets/<monde>/Decors
}

-- ── Règles et économie de partie ─────────────────────────────────────────────────────────────────────

export type VitessePartie = { mult: number, pass: PassId? }

export type Regles = {
	champsAFacteur: { ChampAFacteur },
	pasSimulationS: number, -- 0,05 (LAC-21)
	vitesses: { VitessePartie }, -- ×1, ×2 gratuit, ×3 avec pass
	delaiPreparationS: number, -- LAC-19
	delaiEntreVaguesS: number,
	plancherDegats: number, -- 0,2 du brut (LAC-04)
	croissanceArmure: number, -- 1,06 par vague (LAC-04)
	cooldownMinS: number, -- 0,05 (ECO-12)
	tickPVS: number, -- 0,5 : DoT et régénération (ECO-8, CON-16)
	vitesseMin: number, -- 0,2 de la base (LAC-34)
	couleurMobDefaut: Couleur, -- blanc : mob sans trait (cahier l.58)
	ratioBoss: number, -- 8/15 sur débuff et ralenti (LAC-34)
	immuniteEtourdiS: number, -- 3
	maxEnnemis: number, -- 200 (CON-10)
	maxAllies: number, -- 24 (CON-19)
	corpsBase: number, -- 6
	corpsParVague: number, -- 1
	croissancePV: number, -- 1,11
	miniBoss: RegleMiniBoss,
	pasGrille: number, -- 4 studs
	cellulesPosablesMin: number, -- 240 (LAC-23)
	transitMinS: number, -- contrôle chemin : mob normal, Vitesse× et courants de map compris, sans Turbine
	transitMaxS: number,
	plancherEfficacite: number, -- 35 $/DPS normalisé (LAC-01, ECO-4)
	ecartMax: number, -- 0,15
	plafondEcartDpsDefaut: number, -- 0,15
}

export type Economie = {
	cashDepart: number,
	viesDepart: number,
	bonusVagueBase: number,
	bonusVagueParVague: number,
	primeDiviseur: number, -- prime = ceil(pvSansFacteur ÷ 5)
	tauxRevente: number,
	toursMaxParJoueur: number,
	economiesMaxParJoueur: number, -- Ferme + Banque
	venteConfirmeeDes: number, -- UI, LAC-36
}

export type Coop = {
	joueursMax: number,
	multPV: { number }, -- index = joueurs actifs ; recalé au simulateur (LAC-22, ECO-9)
	partagePrime: "egal" | "entier",
	afkVagues: number,
}

export type Recompenses = { -- MON-7, MON-8, MON-9
	baseVictoire: number, -- 30, victoire seulement
	parVague: number, -- 6
	multVictoire: number, -- 1,5
	multPass: number, -- 2, sur l'entier déjà arrondi
	seuilKillsVague: number, -- 0,5 : une vague compte si l'équipe en tue cette part
	seuilInvestissement: number, -- 0,5
	pMinDeblocage: number, -- 0,5
	departCoop: number, -- 0,5 (MON-9)
}

-- ── Méta-progression ─────────────────────────────────────────────────────────────────────────────────

export type ReglesDeck = {
	taille: number, -- 5
	tailleMin: number, -- 1
	legendairesMax: number, -- 1
	presets: number, -- 3
}

export type Progression = {
	premierMonde: MondeId,
	deck: ReglesDeck,
	recuperationApresRang: number, -- 1 : la tour Rapide devient gratuite après la sous-map 1 (cahier l.39)
	rangDeblocageMonde: number, -- 4 : battre ce rang débloque le monde d'ordre suivant (cahier l.27)
	tutoriel: { sousMap: SousMapId, vagues: number }, -- LAC-40
	gainsHorsPartie: number, -- 0 tant que quêtes et niveau sont reportés (ECO-22, MON-20)
}

-- ── Monétisation : le choix de MON-3 tient dans achatTour et dans la liste des fiches ────────────────

-- Une clé par univers publié. L'univers privé de l'étape 1b est déclaré "production" (CON-1) ; "test" naît à l'étape 13.
export type IdsParEnv = { test: number?, production: number? }
export type Accord =
	{ type: "credit", rarete: RareteId, n: number, monde: MondeId? } -- bon ; monde nil = global (MON-3)
	| { type: "tour", tour: TourId }
	| { type: "multRevenus", mult: number }
	| { type: "vitesseMax", mult: number }
	| { type: "presetsDeck", n: number }

export type Produit = {
	id: ProduitId,
	ids: IdsParEnv,
	prixDefautR: number, -- documentaire (MON-14)
	accorde: Accord,
	listing: "listed" | "unlisted",
	retire: boolean, -- plus proposé, reçu ouvert toujours honoré (MON-3)
}
export type Passe = { id: PassId, ids: IdsParEnv, prixDefautR: number, accorde: Accord, retire: boolean }
export type ModeAchatTour = "bons" | "produits" | "passes"

export type Monetisation = {
	achatTour: ModeAchatTour, -- DECISIONS Q12 : seul champ à changer, avec les fiches correspondantes
	produits: { [ProduitId]: Produit },
	passes: { [PassId]: Passe },
}

export type Environnements = {
	universes: { test: number?, production: number? }, -- comparés à game.GameId par le serveur
	prefixeStore: { studio: string, test: string, production: string },
}

export type Debug = { -- lu seulement si RunService:IsStudio()
	mode: "aucun" | ModePlace,
	store: "memoire" | "roblox", -- "roblox" : vrai DataStore sous le préfixe studio
	sousMap: SousMapId,
	deck: { TourId },
}

-- Hub : ni sous-map ni monde, ses réglages vivent ici (decor : Model dans ServerStorage/Assets/Hub).
export type ConfigHub = { ambiance: Ambiance, musique: SonId, sonAmbiance: SonId, decor: string }

-- ── Couche Roblox : intentions, réseau, persistance, matchmaking, caméra ─────────────────────────────

export type NomIntention =
	-- partie
	"Arrivee"
	| "Placer"
	| "Ameliorer"
	| "Vendre"
	| "Cibler"
	| "Capacite"
	| "DemanderVitesse"
	| "Pret"
	| "PasserCinematique"
	| "Abandonner"
	| "RetourHub"
	| "EtapeTutoriel"
	-- les deux modes
	| "DemanderInvite"
	-- hub
	| "ChoisirDeck"
	| "SauverDeck"
	| "AcheterPieces"
	| "RecupererRapide"
	| "UtiliserBon"
	| "EntrerFile"
	| "QuitterFile"
	| "JouerSolo"
	| "Reglages"

export type Seau = { rafale: number, parS: number } -- seau à jetons (MON-11, LAC-42)
export type ArgIntention =
	{ type: "entier", min: number, max: number }
	| { type: "enum", valeurs: { string } }
	| { type: "id", section: string } -- résolu vers une entrée de Config ; la chaîne du client n'est jamais copiée
	| { type: "liste", id: string, max: number } -- liste bornée d'ids de la même section
	| { type: "optionnel", arg: ArgIntention }
export type ModeIntention = ModePlace | "tous"
export type SchemaIntention = { mode: ModeIntention, seau: Seau, args: { ArgIntention } }
export type ConfigIntentions = {
	seauPartie: Seau, -- 10/s (LAC-42)
	seauHub: Seau, -- 2/s
	chaineMax: number, -- 32 caractères
	schemas: { [string]: SchemaIntention }, -- clé : NomIntention, contrôlée par Validation
}

export type Reseau = {
	lotHz: number, -- 10, temps réel
	compteursHz: number, -- 4
	resyncHz: number, -- 1
	chargeMaxNonFiable: number, -- 900 octets, plafond moteur 1 000
	coupsMaxParLot: number, -- 40
	resyncLissageS: number, -- 0,25
}

export type Persistance = {
	schemaVersion: number,
	nomStore: string, -- préfixé par Environnements.prefixeStore
	autosaveS: number, -- 60
	verrouTtlS: number, -- 180
	attentesVerrouS: { number }, -- 1, 2, 4, 8, puis attenteVerrouMaxS
	attenteVerrouMaxS: number, -- 10
	chargementMaxS: number, -- 200
	fermetureMaxS: number, -- 30
	recusMax: number, -- 1 000, FIFO
}

export type Matchmaking = {
	lectureS: number, -- 2
	ticketsLus: number, -- 8 : GetRangeAsync, assez pour remplir 4 places avec des tickets de groupe
	ticketTtlS: number, -- 60
	groupeApresS: number, -- 30, ou 4 joueurs
	rosterTtlS: number, -- 900
	departMaxS: number, -- 30
	teleportEssais: number, -- 5
	teleportFloodedS: number, -- 15
}

export type ModeCamera = "orbitale" | "avatar"

export type ConfigCamera = { -- Q3 : deux modes au choix du joueur, limites orbitales déduites de la grille + marge
	modeDefaut: ModeCamera,
	toucheBascule: string, -- nom d'un Enum.KeyCode
	hauteurMin: number,
	hauteurMax: number,
	inclinaisonDeg: number,
	margeStuds: number,
	vitesseOrbite: number,
	avatarZoomMin: number,
	avatarZoomMax: number,
}

-- ── Simulateur ───────────────────────────────────────────────────────────────────────────────────────

export type DeckTest = { id: string, gabarits: { GabaritId }, bot: "standard" | "greedy" }
export type BotTest = { id: string, achat: "profondeur" | "largeur", placement: "regroupe" | "etale" }
export type Criteres = {
	facileViesMin: number,
	normalViesMin: number,
	normalViesMax: number,
	difficileMortDe: number,
	difficileMortA: number,
	difficileDecksMin: number,
	cauchemarMortAvant: number,
	greedyMortAvantVague: number,
	diversiteMax: number,
	diversiteOpeners: number,
	diversiteGagnantsMin: number, -- 50 gagnants tirés par sous-map (ECO-5)
	grindPartiesMax: number,
	ciblesParTirMin: number, -- OUB-1
	bossVieMinS: number, -- OUB-2
	bossVieMaxS: number,
	poidsTraitMin: number, -- 0,9 : sous ce poids, un trait ne compte pas dans « 4 traits » (ECO-18)
}
export type DecksTest = {
	decks: { DeckTest }, -- le 6e du cahier est SousMap.deckContre, le 7e est calculé (ECO-7, OUB-3) ; ferme_moderee : critère inverse
	bots: { BotTest },
	graines: number,
	seuilVictoire: number,
	balayagePV: number,
	criteres: Criteres,
}

-- ── Références visuelles, sons, textes ───────────────────────────────────────────────────────────────

export type CategorieModele = "tour" | "ultime" | "unite" | "mob" | "boss" | "decor" | "prop"
export type EntreeModele = { nom: string, monde: MondeId?, categorie: CategorieModele, lot: string, parties: number }
export type Modeles = { manifeste: { EntreeModele }, budgetsTriangles: { [CategorieModele]: number } }

export type FamilleVfx = { id: VfxId, type: "tir" | "evenement" } -- tir : Pool ; événement : recette du kit (CON-5)
export type SonBase = { id: SonId, assetId: number, famille: string, volume: number }
export type EntreeAtlas = { image: number, x: number, y: number, largeur: number, hauteur: number } -- icônes (CON-20), clé = id de tour

export type PalierQualite = {
	tirsVisiblesParType: number,
	etiquettesMax: number,
	agregationDegatsS: number,
	essaimGroupe: boolean,
}
export type Qualite = { haut: PalierQualite, moyen: PalierQualite, bas: PalierQualite }

export type Textes = { langueSource: "fr" | "en", cles: { [string]: string } } -- CONX-8, DECISIONS Q5

-- Contrat chiffré avec le cahier, lu par Validation. Changer une ligne demande l'accord de l'utilisateur.
export type Invariants = {
	mondes: number,
	sousMapsParMonde: number,
	toursParMonde: number,
	gabarits: number,
	mobsParMonde: number,
	vaguesTotal: number,
	collectionPieces: number,
	toursMax: number,
	economiesMax: number,
	coutsCumules: { number },
	gainsVictoire: { [string]: number },
	gabaritsParRarete: { [string]: number },
	limites: { [string]: number },
}

-- ── Racine injectée dans le noyau, jamais lue par require depuis Noyau ───────────────────────────────

export type Config = {
	contenu: NiveauContenu,
	-- Clés en string : le solveur par défaut ne propage pas le type attendu à travers un indexeur d'union de littéraux.
	Mondes: { [string]: Monde },
	Raretes: { [string]: Rarete },
	Traits: { [string]: Trait },
	Gabarits: { [string]: Gabarit },
	Ameliorations: Ameliorations,
	Tours: { [TourId]: Tour },
	Mobs: { [MobId]: Mob },
	Boss: { [BossId]: Boss },
	Difficultes: { [string]: Difficulte },
	SousMaps: { [SousMapId]: SousMap },
	Regles: Regles,
	Economie: Economie,
	Coop: Coop,
	Recompenses: Recompenses,
	Progression: Progression,
	Monetisation: Monetisation,
	Environnements: Environnements,
	Debug: Debug,
	Hub: ConfigHub,
	Intentions: ConfigIntentions,
	Reseau: Reseau,
	Persistance: Persistance,
	Matchmaking: Matchmaking,
	Camera: ConfigCamera,
	DecksTest: DecksTest,
	Modeles: Modeles,
	VFX: { [VfxId]: FamilleVfx },
	Sons: { [SonId]: SonBase },
	Atlas: { [string]: EntreeAtlas },
	Qualite: Qualite,
	Textes: Textes,
	IdsPublies: { string }, -- journal en ajout seul : ce qui est sauvegardé ne disparaît jamais
	Invariants: Invariants,
}

export type Rapport = { erreurs: { string }, avertissements: { string } }

-- ── Config résolue : produite une fois par Stats.resoudre, seule forme lue par le pas ────────────────

export type CheminEchantillons = { px: { number }, pz: { number }, py: { number }, longueur: number } -- 1 échantillon par stud
export type EffetResolu = {
	verbe: string,
	cible: Selecteur,
	filtre: ListeFiltres?,
	tous: number?,
	si: Condition?,
	periodePas: number?,
	seuils: { number }?,
	valeurs: { [string]: number | boolean | string }, -- valeur du niveau, durées en pas
}
export type NiveauResolu = {
	coutAmelioration: number, -- pour passer au niveau suivant, 0 au dernier
	degats: number, -- surplus de cadence compris, échelle Monde 1
	cooldownPas: number, -- seul temps resté fractionnaire
	portee: number,
	rayon: number,
	cibles: number,
	perce: number,
	ignoreArmure: number,
	charges: number,
	effets: { [string]: { EffetResolu } }, -- clé : Quand ; lecture directe, jamais parcourue avec pairs
}
export type FicheResolue = { tour: TourId, gabarit: Gabarit, combat: Combat, niveaux: { NiveauResolu } }
export type TempsResolu = { -- durées en pas entiers, arrondies une fois par Stats.resoudre (ARCHITECTURE §4.1)
	dt: number, -- secondes par pas
	preparationPas: number,
	pausePas: number,
	tickPVPas: number,
	essaimPas: number, -- entre deux unités d'un corps d'essaim
	minuteurPas: number, -- ECO-17 : 0 = la vague suivante attend la fin de celle-ci
}
export type PhaseResolue = { cyclePas: number, surfacePas: number } -- immergé, fouisseur : en phase à partir de surfacePas
export type Resolue = {
	temps: TempsResolu,
	phases: { [string]: PhaseResolue }, -- clé : trait à mécanique "phase"
	multZone: number, -- Trait bouclier, sur une attaque de zone
	multVolant: number, -- Trait volant, source sans multTrait.volant
	regles: Regles,
	economie: Economie,
	coop: Coop,
	recompenses: Recompenses,
	sousMap: SousMap,
	difficulte: Difficulte,
	chemin: CheminEchantillons,
	cellules: { number }, -- 0 libre, 1 chemin, 2 interdite, 3 lave ; index = col + lig × colonnes + 1
	fiches: { [TourId]: FicheResolue },
	mobs: { [MobId]: Mob },
	boss: Boss,
	traits: { [string]: Trait },
	seuilsBoss: { SeuilRestant }, -- pct décroissants
	periodesBoss: { { periodePas: number, effet: EffetResolu } }, -- vide jusqu'à l'étape 6a : aucun boss de l'étape 3 n'a de période
	multPVParVague: { number }, -- 1,11^(v-1), calculé ici : ^ est interdit dans le pas
	multArmureParVague: { number }, -- 1,06^(v-1)
	indexMobs: { MobId }, -- trié par id, même calcul des deux côtés : c'est le mobIndex du réseau
	indexCapacites: { CapaciteId }, -- trié par id : capaciteIndex du réseau
}

-- ── État de partie : données pures, copiables et hachables (moteur §3) ───────────────────────────────

export type RngEtat = { a: number, b: number, c: number, d: number } -- xoshiro128**
export type Phase = "preparation" | "combat" | "pause" | "finie"
export type GenreEnnemi = "normal" | "miniBoss" | "boss"

-- vague : deux vagues se chevauchent au minuteur (ECO-17). s0 : invocation de boss, sans prime.
export type Apparition = { pas: number, mob: string, genre: GenreEnnemi, vague: number, s0: number? }

export type Dot = { source: number, taux: number, fin: number } -- source : tid ; taux en dégâts/s, tick commun
export type SeuilRestant = { pct: number, capacite: CapaciteId, effet: EffetResolu }

export type Ennemi = {
	id: number, -- u16, jamais réutilisé dans une partie : l'ordre du tableau est l'ordre d'apparition
	mob: string,
	vague: number,
	s: number, -- abscisse en studs
	sPrec: number,
	i: number, -- échantillon courant
	vBase: number,
	vMin: number, -- vBase × Regles.vitesseMin : le plancher de vitesse, sans lire la config dans le pas
	pv: number,
	pvMax: number,
	prime: number, -- 0 pour un invoqué
	viesFuite: number,
	armure: number,
	traits: { TraitId }, -- la liste de la fiche, lue par multTrait
	regen: number, -- part de pvMax rendue à chaque tick de PV, 0 sans le trait
	multControle: number, -- 1, ou Regles.ratioBoss pour un boss et un mini-boss, sur les auras de ralenti et de marque
	-- drapeaux
	volant: boolean,
	cache: boolean,
	bouclier: boolean,
	cycle: string?, -- "immerge" ou "fouisseur"
	genre: GenreEnnemi,
	-- statuts : valeur et pas de fin
	ralVal: number,
	ralFin: number,
	etFin: number,
	immFin: number,
	marVal: number,
	marFin: number,
	malus: number, -- reduitArmure, piles communes
	malusFin: number,
	accVal: number,
	accFin: number,
	furtifFin: number,
	phaseFin: number,
	dephasage: number, -- Mouvement.dephasage(graine, id) : le client le recalcule, rien sur le réseau
	dots: { Dot },
	bouclierPV: number,
	bloqueur: number?, -- id d'unité
	seuils: { SeuilRestant },
	periodes: { number }, -- échéances, une par entrée de Resolue.periodesBoss ; vide hors boss
}

-- Ce que lit Mouvement.vitesse : le serveur passe son Ennemi, Miroir tient les mêmes champs, donc une seule formule.
export type EnnemiMouvement = {
	vBase: number,
	vMin: number,
	multControle: number,
	s: number,
	sPrec: number,
	i: number,
	ralVal: number,
	ralFin: number,
	etFin: number,
	accVal: number,
	accFin: number,
	bloqueur: number?,
}

export type TourPosee = {
	id: number, -- tid : u16 monotone, jamais réutilisé (CIBLE et TOUR sur le réseau)
	joueur: number,
	fiche: FicheResolue,
	niveau: number,
	cx: number,
	cz: number,
	x: number,
	z: number,
	couvre: { boolean }, -- par échantillon, recalculé à chaque changement de portée
	pret: number, -- pas avant le prochain tir, 0 à la pose
	prochainePeriode: number, -- pas de l'effet quand = periode, un seul par fiche ; pose + période pour un Invocateur
	cd: number, -- cooldown courant, buff compris
	d: number, -- dégâts courants, buff compris
	buff: number,
	mode: ModeCiblage,
	investi: number,
	charges: number,
	finInactif: number,
	sousLave: boolean,
	tirsDepuis: number, -- compteur des effets en tous = k
	-- compteurs du rapport : surkill et $/DPS efficace (ECO-21)
	degats: number,
	utiles: number,
	tirs: number,
	touches: number,
}

export type Unite = {
	id: number,
	tour: number, -- tid
	s: number,
	pv: number,
	dps: number,
	vitesse: number,
	fin: number,
	blocagesMax: number,
	bloques: { number }, -- ids d'ennemis
}

export type CompteJoueur = {
	tours: number,
	economies: number,
	parGabarit: { [string]: number }, -- lu par Grille à la pose, face à Gabarit.maxParJoueur
}

export type JoueurPartie = {
	id: number, -- UserId sous Roblox, 1..N au simulateur
	present: boolean, -- faux pour toujours après un départ : pas de reprise en v1 (MON-9)
	actif: boolean, -- évalué à debutVague
	cash: number,
	deck: { TourId },
	pret: boolean,
	demandeVitesse: number,
	pass3: boolean,
	compte: CompteJoueur,
	capaciteFin: number, -- la pose d'une Légendaire conserve son cooldown (LAC-35)
	cashRecu: number, -- p de MON-8
	investiNet: number,
	vaguesValidees: number,
	derniereVagueActive: number,
}

-- Entrée de Partie.creer : le roster revalidé par l'hôte.
export type JoueurDepart = { id: number, deck: { TourId }, pass3: boolean }

-- Ce qu'une source apporte à un coup : Degats ignore d'où il vient.
export type Frappe = {
	degats: number,
	zone: boolean, -- Zone, rebonds, capacités ; ni perce ni Piège (LAC-11)
	ignore: number, -- part de l'armure ignorée
	multTrait: { [string]: number }?,
	multBouclier: number, -- 1, ou 3 pour le Brouilleur sur bouclierPV
}

export type Masques = { -- par échantillon, recalculés si Etat.auraSale
	marque: { number },
	ralenti: { number },
	armurePct: { number },
	reveleCache: { boolean },
	reveleImmerge: { boolean },
	multSeg: { number },
}

export type CauseFin = "victoire" | "vies" | "boss" | "miniBoss" -- ce qui a retiré la dernière vie (OUB-2)
export type Resultat = {
	victoire: boolean,
	vague: number,
	vies: number,
	cause: CauseFin,
}

export type Etat = {
	cfg: Resolue,
	graine: number,
	n: number,
	gel: boolean,
	phase: Phase,
	finPhase: number,
	phaseTenue: boolean, -- tutoriel : préparation et pause ne s'échoient pas (LAC-40)
	vague: number,
	vies: number,
	vitesse: number, -- lue par l'hôte, jamais par pas
	N: number, -- joueurs actifs, figé pour la vague
	k: number, -- multiplicateur de PV coop, figé pour la vague
	file: { Apparition },
	iFile: number,
	restants: { number }, -- par vague : à venir ou vivants
	effectifs: { number }, -- par vague, invoqués compris : base de la vague validée
	tues: { number }, -- par vague
	vaguesSoldees: number, -- dernière vague dont la fin est passée, dans l'ordre
	bossTue: boolean,
	prochainEnnemi: number,
	prochaineTour: number,
	prochaineUnite: number,
	ennemis: { Ennemi },
	tours: { TourPosee },
	unites: { Unite },
	joueurs: { JoueurPartie },
	cellules: { number },
	masques: Masques,
	auraSale: boolean,
	commandes: { Commande },
	journal: { Evenement },
	visuels: boolean, -- faux au simulateur : ni tir ni coup dans le journal
	resultat: Resultat?,
}

-- ── Intentions et commandes ──────────────────────────────────────────────────────────────────────────

export type Intention =
	{ type: "placer", iDeck: number, cx: number, cz: number }
	| { type: "ameliorer", tid: number }
	| { type: "vendre", tid: number }
	| { type: "cibler", tid: number, mode: ModeCiblage }
	| { type: "capacite", tid: number, cx: number?, cz: number? } -- cellule visée si Activation.viseePoint
	| { type: "vitesse", mult: number }
	| { type: "pret" }

export type Refus =
	"finie"
	| "absent"
	| "horsDeck"
	| "cash"
	| "cellule"
	| "occupee"
	| "lave"
	| "plafond"
	| "tourInconnue"
	| "proprietaire"
	| "niveauMax"
	| "mode"
	| "sansAttaque"
	| "sansCapacite"
	| "recharge"
	| "point"
	| "valeur"
	| "passRequis"
	| "phase"

export type CommandeHote =
	{ type: "finGel" }
	| { type: "joueurPart", joueur: number }
	| { type: "passAchete", joueur: number }
	| { type: "tenirPhase", actif: boolean } -- tutoriel, jamais au simulateur (LAC-40)

export type Commande =
	{ de: "joueur", joueur: number, idRequete: number, intention: Intention } -- mise en file par Partie.pousser
	| { de: "hote", commande: CommandeHote }

-- ── Journal : vidé par l'hôte à chaque pas ───────────────────────────────────────────────────────────

export type QuoiTour = "pose" | "niveau" | "vente" | "mode" | "inactif"
export type RaisonCash = "depart" | "prime" | "bonus" | "ferme" | "interets" | "vente" | "achat"

export type Evenement =
	{ type: "phase", n: number, phase: Phase, fin: number }
	| { type: "vagueDebut", n: number, vague: number, corps: number, k: number }
	| { type: "vagueFin", n: number, vague: number, validee: boolean }
	| { type: "partieFin", n: number, resultat: Resultat }
	| { type: "gel", n: number, boss: BossId }
	| { type: "spawn", n: number, id: number, mob: string, genre: GenreEnnemi, s0: number }
	| { type: "statut", n: number, id: number, nom: string, valeur: number, fin: number }
	| { type: "mort", n: number, id: number, prime: number }
	| { type: "fuite", n: number, id: number, vies: number }
	| {
		type: "tour",
		n: number,
		tid: number,
		quoi: QuoiTour,
		joueur: number,
		valeur: number?,
		iDeck: number?, -- iDeck, cx, cz : pose seulement, l'op TOUR les porte
		cx: number?,
		cz: number?,
	}
	| { type: "capacite", n: number, capacite: CapaciteId, source: number? }
	| { type: "unite", n: number, id: number, tid: number, quoi: "nait" | "bloque" | "fin", s: number, ennemi: number? }
	| { type: "mecanique", n: number, quoi: "preavis" | "active" | "fin", zone: ZoneId? }
	| { type: "cash", n: number, joueur: number, montant: number, raison: RaisonCash }
	| { type: "refus", n: number, joueur: number, idRequete: number, intention: string, raison: Refus }
	| { type: "tir", n: number, tid: number, cible: number } -- visuels seulement
	| { type: "coup", n: number, id: number, tid: number, degats: number } -- visuels seulement

-- ── Fin de partie ────────────────────────────────────────────────────────────────────────────────────

-- Entrée de Noyau/Recompenses : aussi le contenu de Profil.enCours, donc persisté à chaque autosave.
export type BilanJoueur = {
	partie: string, -- PrivateServerId ou GUID Studio
	sousMap: SousMapId,
	coop: boolean, -- plus d'un joueur au lancement : solo, p = 1 et départ sans departCoop
	vaguesValidees: number,
	cashRecu: number,
	investiNet: number,
}
export type Gain = {
	pieces: number, -- pass ×2 compris
	complementPass: number, -- versé une fois si le pass est acheté sur l'écran de fin (MON-13)
	p: number, -- participation (MON-8)
	debloque: boolean, -- victoire, présent à la fin, p >= pMinDeblocage : sous-map suivante, ou monde suivant au rang de déblocage
}

-- ── Protocole : messages décodés, format binaire dans Protocole.luau ─────────────────────────────────

export type StatutReseau = { id: number, masque: number, ralentiPct: number, dureeDixiemes: number }
export type MessageFiable =
	{ op: "SPAWN", id: number, mobIndex: number, miniBoss: boolean, decalagePas: number }
	| { op: "INVOQUE", id: number, mobIndex: number, decalagePas: number, s: number }
	| { op: "MORT", id: number, cause: "kill" | "fuite" }
	| { op: "STATUT", statut: StatutReseau }
	| { op: "CIBLE", tid: number, id: number }
	| { op: "TOUR", tid: number, quoi: QuoiTour, joueur: number, iDeck: number?, cx: number?, cz: number?, valeur: number? }
	| { op: "UNITE", id: number, tid: number, quoi: "nait" | "bloque" | "fin", s: number, ennemi: number? } -- ennemi : si bloque
	| { op: "VAGUE", vague: number, phase: Phase, finTick: number, corps: number }
	| { op: "VIES", vies: number, perdues: number }
	| { op: "CAPACITE", capaciteIndex: number, sourceGenre: "boss" | "tour", sourceId: number }
	| { op: "MECANIQUE", quoi: "preavis" | "active" | "fin", zoneIndex: number }
	| { op: "REFUS", idRequete: number, raison: Refus }
	| { op: "HORLOGE", tick: number, tempsServeur: number, vitesse: number, gel: boolean }
	| { op: "FIN", resultat: Resultat }

export type Compteurs = {
	tick: number,
	cash: { number }, -- par joueur, ordre du snapshot
	partPvBoss: number, -- u16 : round(65535 × pv / pvMax), le client ne connaît pas pvMax
	partBouclierBoss: number, -- même échelle, sur pvMax
	coups: { { id: number, degats: number } }, -- agrégés sur 0,25 s
}
export type Resync = { tick: number, positions: { { id: number, s: number } } } -- unités alliées : bit 15 de id

-- Une tour telle qu'un client la reçoit. joueur : rang dans Instantane.joueurs, le même que dans COMPTEURS.
export type TourReseau = {
	id: number,
	joueur: number,
	iDeck: number,
	cx: number,
	cz: number,
	niveau: number,
	mode: ModeCiblage,
	inactif: boolean,
}

export type Instantane = { -- snapshot : tous les clients démarrent par lui
	tick: number,
	graine: number,
	sousMap: SousMapId,
	phase: Phase,
	finPhase: number,
	vague: number,
	vies: number,
	vitesse: number,
	gel: boolean,
	joueurs: { { id: number, cash: number, deck: { TourId } } },
	tours: { TourReseau },
	ennemis: { { id: number, mobIndex: number, miniBoss: boolean, s: number, statut: StatutReseau? } },
	unites: { { id: number, tid: number, s: number } },
}

-- ── Profil : clé User_<id>, le contenu acheté et le PurchaseId dans le même document ─────────────────

export type MapProfil = { victoires: number, meilleure: number }
export type DeckSauve = { tours: { TourId } } -- libellé dans Textes, par index de preset : jamais une chaîne du joueur
export type Quetes = { date: string, liste: { string } } -- champs réservés, vides en v1 (DECISIONS Q10)

export type MondeProfil = {
	debloque: boolean,
	pieces: number,
	niveau: number, -- réservé
	xp: number, -- réservé
	maps: { [SousMapId]: MapProfil }, -- par id, jamais par rang
	tours: { [TourId]: number }, -- 1 = possédée ; la Rapide y entre par Récupérer
	decks: { DeckSauve },
	deckActif: number,
	quetes: Quetes?,
}

-- PurchaseId, produit, R$ payés, date, canal. « Confirmé » n'est pas ici : Session le tient hors document (ARCHITECTURE §7.3).
export type Recu = { id: string, p: number, r: number, t: number, c: string }
export type Reglages = {
	volumeMusique: number,
	volumeEffets: number,
	qualite: "auto" | "haut" | "moyen" | "bas",
	camera: ModeCamera,
}

export type Profil = {
	v: number,
	cree: number,
	maj: number,
	worlds: { space: MondeProfil, earth: MondeProfil, water: MondeProfil },
	credits: { [string]: number }, -- "<rarete>", ou "<monde>_<rarete>" si les bons sont par monde
	passes: { [string]: boolean }, -- dernière valeur connue, relue à chaque join (MON-13)
	skins: { possedes: { [SkinId]: number }, equipes: { [TourId]: SkinId } }, -- réservé
	recus: { Recu }, -- 1 000 maximum, FIFO, jamais une entrée non confirmée
	enCours: BilanJoueur?, -- payé comme défaite au chargement suivant s'il survit à la partie (MON-9)
	tutoriel: boolean,
	reglages: Reglages,
	flags: { [string]: boolean },
}

export type VueMonde = {
	debloque: boolean,
	pieces: number,
	maps: { [SousMapId]: MapProfil },
	tours: { [TourId]: number },
	decks: { DeckSauve },
	deckActif: number,
}
export type VueProfil = {
	worlds: { [string]: VueMonde },
	credits: { [string]: number },
	passes: { [string]: boolean },
	tutoriel: boolean,
	reglages: Reglages,
}

-- Remote Meta, dans les deux modes : tout ce qui n'est pas la simulation.
export type MessageMeta =
	{ nom: "profil", vue: VueProfil } -- 2 Ko maximum
	| { nom: "delta", chemin: { string }, valeur: number | boolean | string } -- 200 octets maximum
	| { nom: "gain", gain: Gain } -- écran de fin, envoyé après l'écriture du profil
	| { nom: "file", etat: "absent" | "enFile" | "groupe" | "teleport", places: number, attenteS: number }
	| { nom: "refus", intention: string, raison: string }
	| { nom: "profilIndisponible" } -- bandeau : ni boutique, ni file, ni invite

-- ── Adaptateurs injectés : réels sous Roblox, en mémoire sous Lune et en Studio ──────────────────────

export type MetaVerrou = { lockId: string }
export type LectureProfil = { profil: Profil?, meta: MetaVerrou?, majSecondes: number } -- majSecondes : keyInfo.UpdatedTime
export type TransformProfil = (LectureProfil) -> (Profil?, MetaVerrou?) -- sans yield, nil annule
export type StoreProfil = {
	mettreAJour: (cle: string, transform: TransformProfil) -> (boolean, Profil?, string?),
}
export type HorlogeInjectee = { maintenant: () -> number, attendre: (secondes: number) -> () }

export type RosterPartie = { sousMap: SousMapId, joueurs: { number }, decks: { [string]: { TourId } } }
-- hub : JobId ; seul le hub du ticket le plus ancien forme le groupe.
export type TicketFile = { ticket: string, joueurs: { number }, t: number, hub: string }
export type MemoireMatchmaking = {
	ajouter: (sousMap: SousMapId, ticket: TicketFile) -> boolean,
	lire: (sousMap: SousMapId, n: number) -> { TicketFile },
	retirer: (sousMap: SousMapId, cles: { string }) -> boolean, -- clés <t>_<ticket> de la SortedMap
	ecrireGroupe: (ticket: string, guid: string) -> boolean, -- écriture conditionnelle
	lireGroupe: (ticket: string) -> string?,
	ecrireRoster: (guid: string, roster: RosterPartie) -> boolean,
	lireRoster: (guid: string) -> RosterPartie?,
}
export type TeleportAdaptateur = {
	versPartie: (joueurs: { number }, guid: string) -> boolean,
	versHub: (joueurs: { number }) -> boolean,
}
export type MarketplaceAdaptateur = { -- réel, ou bouchon en Studio et sous Lune (OUB-4)
	possedePasse: (userId: number, idPasse: number) -> (boolean, boolean), -- réussite, possession
	inviterProduit: (userId: number, idProduit: number) -> (),
	inviterPasse: (userId: number, idPasse: number) -> (),
}

return {}
