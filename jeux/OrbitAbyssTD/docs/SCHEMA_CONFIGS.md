# OrbitAbyssTD : schéma des configs

Conception de l'étape 2, validée par l'utilisateur le 2026-11-01. Types réels et compilés : `ReplicatedStorage/Noyau/Types.luau`. Cas difficiles écrits dans ces types : `tools/tests/config/Exemples.luau`, retirés à l'étape 6a. Toutes les valeurs viennent du cahier ou de l'audit : **aucune n'a passé le simulateur**, l'étape 6 les ajustera.

## 1. Conventions

- **Emplacement** : `ReplicatedStorage/Config/`, `init.luau` avec enfants, pur. Tout y est lisible par les clients, donc aucun secret. Le noyau ne le requiert jamais : l'hôte lui passe une `Resolue`. Balayages et tests travaillent sur `Config.copier(cfg)`, regelée par `Config.geler` avant `Validation` (A4).
- **Échelle** : fiches à l'échelle Monde 1. `Regles.champsAFacteur` liste 8 champs (`degats`, `taux`, `valeur`, `pvUnite`, `dpsUnite`, `dpsContact`, `armure`, `pvBase`), appliqués une seule fois par `Stats.affiche`, à l'affichage. Tout champ d'effet est classé, avec ou sans facteur. Aucun champ monétaire n'a de facteur : `taux` est le seul DoT, en dégâts/s, les intérêts de la Banque s'écrivent `pct` (E2).
- **PV et prime** : `pv0 = ceil(pvBase ÷ diviseurEssaim × multDifficulté × 1,11^(v-1) × k(N)) × multPV`, multPV valant 1, 3 (mini-boss) ou 6 (boss) ; `prime = ceil(pv0 ÷ 5)`, part `ceil(prime ÷ N)`.
- **Niveaux** : `ParNiveau` vaut un nombre ou une table d'une valeur par niveau, l'index 1 étant le niveau 0.
- **Un calcul, un propriétaire** : $/DPS dans `Noyau/Stats`, gains dans `Noyau/Recompenses`, cellules dans `Noyau/Grille`, longueur dans `Noyau/Chemin`. `Validation`, la fiche Deck et le simulateur les appellent.
- **Gel** : `Config` assemble puis gèle en profondeur. `table.freeze` lève une erreur sur une table déjà gelée, et des fiches partagent des sous-tables : le gel teste donc `table.isfrozen`.
- **Déterminisme** : ce qui pèse sur la simulation est une liste. Sous Lune, le même littéral écrit dans deux ordres donne `bhfgadec` puis `habgedfc` avec `pairs`. `Tranche.poids` n'est donc pas un dictionnaire.
- **Couleurs** : chaînes `#RRGGBB`, car `Color3` n'existe pas sous Lune.
- **`contenu`** : `prototype` (cardinalités et références D3, D6, D7 en alerte, étapes 3 à 5), `lancement` (égalité avec le cahier), `extension` (minimums, pour ajouter du contenu ensuite).
- **Modules à venir** : avant l'étape de son module, `Config/init` pose un bouchon vide à sa clé. Le type `Config` reste complet, et le contrôle de la section s'active avec le module. `Validation` signale chaque bouchon par une alerte `S0`, dans tous les modes de `contenu` : une section non contrôlée reste visible.

## 2. Modules

Tous les chemins sont sous `ReplicatedStorage/Config/`. `Config/init` expose le type racine `Config`, réuni par `Noyau/Types`.

| Module | Type | Contenu | Bouton | Étape |
|---|---|---|---|---|
| `Mondes` | `{ [string]: Monde }` | 3 mondes, facteur, monnaie, palette, portail, dossier d'assets | Système | 3 |
| `Raretes` | `{ [string]: Rarete }` | Couleur, prix en pièces, prix Robux documentaire, parties cibles | Système | 3 |
| `Traits` | `{ [string]: Trait }` | 9 traits, couleur, icône, priorité, mécanique paramétrée | Système | 3 |
| `Gabarits` | `{ [string]: Gabarit }` | 19 gabarits et 27 fiches | Système | 3, 6a |
| `Ameliorations` | `Ameliorations` | Courbe de niveaux, niveau de perk, niveau d'ultime | Système | 3 |
| `Tours/<Monde>` | `{ Tour }` | 19 entrées par monde | Système | 3, 6a |
| `Mobs/<Monde>` | `{ Mob }` | 8 entrées par monde | Système | 3, 6a |
| `Boss/<Monde>` | `{ Boss }` | 4 entrées par monde | Système | 3, 6a |
| `Difficultes` | `{ [string]: Difficulte }` | Table 4.4 du cahier | Système | 3 |
| `SousMaps/<id>` | `SousMap` | Un fichier par sous-map : géométrie, vagues, mécaniques, ambiance | Système | 3, 6a |
| `Regles` | `Regles` | Temps, cumuls, armure, vagues, grille, plafonds | Système | 3 |
| `Economie` | `Economie` | Cash, vies, bonus de vague, prime, revente | Système | 3 |
| `Coop` | `Coop` | Multiplicateur de PV, partage de prime, AFK | Système | 3 |
| `Recompenses` | `Recompenses` | Formule de pièces, participation | Système | 5 |
| `Progression` | `Progression` | Premier monde, règles de deck, tutoriel | Système | 3 |
| `Intentions` | `ConfigIntentions` | Schémas et seaux des 22 intentions | Système | 3 |
| `Reseau` | `Reseau` | Fréquences, plafonds de charge | Système | 3 |
| `Debug` | `Debug` | Mode forcé en Studio | Système | 3 |
| `Environnements` | `Environnements` | Univers, préfixes de store | Système | 3 |
| `Camera` | `ConfigCamera` | Caméra de partie | UI | 4 |
| `Qualite` | `Qualite` | Paliers, quotas d'affichage | VFX | 5 |
| `Textes` | `Textes` | Langue source, clés | UI | 5 |
| `DecksTest` | `DecksTest` | 6 decks, bots, graines, critères | Système | 6b |
| `Modeles` | `Modeles` | Manifeste, budgets de triangles | Modèle 3D | 7 |
| `VFX` | `{ [string]: FamilleVfx }` | Familles de tir et d'événement, en bouchons à 6a | VFX | 6a, 7 |
| `Sons` | `{ [string]: SonBase }` | Bases sonores, en bouchons à 6a | VFX | 6a, 7 |
| `Atlas` | `{ [string]: EntreeAtlas }` | Icônes dans les atlas | UI | 7 |
| `Persistance` | `Persistance` | Version, autosave, verrou, reçus | Système | 8a |
| `Hub` | `ConfigHub` | Ambiance, musique, son d'ambiance, décor du hub | Système | 8b |
| `Monetisation` | `Monetisation` | Produits, passes, mode d'achat | Système | 8c |
| `Matchmaking` | `Matchmaking` | File, roster, téléport | Système | 9b |
| `Invariants` | `Invariants` | Contrat chiffré avec le cahier | Système | 3 |
| `IdsPublies` | `{ string }` | Journal en ajout seul des ids sauvegardés ; A6 s'active à cette étape | Système | 8a |
| `Validation` | | Contrôles de la section 7, renvoie un `Rapport` | Système | 3 |

Modèles par convention dans `ServerStorage.Assets/<dossierAssets>/Tours` : `<id>`, `<id>_ultime`, et `<id>_unite` pour un Invocateur. `Gabarit.anim`, `Mob.anim` et `Fiche.animUnite` portent les profils procéduraux (OUB-5).

## 3. Règles d'ID

- ASCII minuscule, `^[a-z][a-z0-9_]*$`, 32 caractères maximum (MON-11).
- Préfixe de famille : `tour_`, `mob_`, `boss_`, `map_`, `prod_`, `pass_`, `skin_`, `cap_`, `vfx_`, `son_`. Tours, mobs, boss et sous-maps portent aussi leur monde : `tour_space_railgun`, `mob_earth_troll`, `boss_water_kraken`, `map_space_station`.
- Mondes : `space`, `earth`, `water`, clés de `worlds` (l.30). Le cahier prime sur les exemples `espace` de LAC-44.
- Aucun code ne découpe un id : le préfixe sert à `Validation`, jamais à la logique.
- Clé de table = champ `id` de l'entrée (A2).
- Sauvegarde : uniquement des ids (monde, tour, sous-map, rareté, produit, skin), jamais un libellé. Le profil indexe les sous-maps par id, pas par rang.
- `IdsPublies` : un id publié qui disparaît est refusé. Une entrée abandonnée passe en `retire = true`.
- Libellés : dans `Textes`, sous `<id>.nom`, `.desc`, `.perk`, `.ultime`, `monde_<id>.nom`, `monnaie_<id>.nom`. 306 clés au banc, avant les textes d'UI (CONX-8).

## 4. Types, module par module

### 4.1 `Monde`

| Champ | Type | Rôle |
|---|---|---|
| `id` | `MondeId` | `space`, `earth`, `water` |
| `ordre` | number | Ordre de déblocage |
| `facteur` | number | 1 / 2,2 / 4,5, affichage seulement |
| `monnaie` | string | Clé de texte de la monnaie |
| `palette` | `{ fond, signature, accent }` | Couleurs du monde |
| `portail` | string | Model du hub |
| `ciel` | string | Sky par défaut du monde (CON-20), surchargé par `Ambiance.ciel` |
| `dossierAssets` | string | `Espace`, `Terre`, `Eau` |

```luau
earth = { id = "earth", ordre = 2, facteur = 2.2, monnaie = "ferraille",
	palette = { fond = "#8B5A3C", signature = "#E8A33D", accent = "#5C8A3A" },
	portail = "portail_arche", ciel = "ciel_canyon", dossierAssets = "Terre" }
```

### 4.2 `Rarete`

| Champ | Type | Rôle |
|---|---|---|
| `id`, `ordre` | `RareteId`, number | `commune` à `legendaire` |
| `couleur` | `Couleur` | Bordure de carte (l.57) |
| `prixPieces` | number | 1 000 / 2 500 / 6 000 / 15 000 |
| `prixRobuxDefaut` | number | 49 / 149 / 349 / 799, documentaire, jamais affiché ni contrôlé (MON-14) |
| `partiesCible` | number | 5 / 6 / 8 / 10 parties de la difficulté de même rang (l.42) |

```luau
rare = { id = "rare", ordre = 2, couleur = "#3B82F6", prixPieces = 2500, prixRobuxDefaut = 149, partiesCible = 6 }
```

### 4.3 `Trait`, `MecaniqueTrait`

| Champ | Type | Rôle |
|---|---|---|
| `id` | `TraitId` | 9 traits fermés |
| `couleur`, `icone` | `Couleur`, string | Code couleur complété (LAC-44, CONX-6) ; `icone` : clé d'`Atlas` |
| `rendu` | `plein`, `translucide`, `contour` | l.58 : Caché translucide, Volant en contour sur corps blanc. Deux traits : rendu du premier, contour du second |
| `priorite` | number | Départage l'ordre d'un mob à deux traits |
| `mecanique` | union par `type` | `aucune`, `bouclier { multZone }`, `cache`, `volant { multNonContre }`, `regeneration { pctParS }`, `essaim { multNombre, diviseurPV, espacementS }`, `phase { cycleS, dureeS }` |

```luau
immerge = { id = "immerge", couleur = "#14B8A6", rendu = "plein", icone = "ico_immerge", priorite = 8,
	mecanique = { type = "phase", cycleS = 6, dureeS = 2 } }
```

### 4.4 `Gabarit`, `Fiche`, `Combat`, `Montee`

Une tour vaut gabarit, fiche et écarts. Une `Fiche` est complète, sans héritage. `combat` est une union par `forme`, compilée par `Stats` en effet `degats`.

`Gabarit` :

| Champ | Type | Rôle |
|---|---|---|
| `id`, `rarete`, `role` | `GabaritId`, `RareteId`, `RoleId` | Rôles : LAC-38 |
| `cout` | number | Table 4.1, Contre 1 800 $, Contre 2 1 000 $ |
| `emprise` | number | 1 ou 2 cellules de côté : Lourde et Légendaire à 2 |
| `placement` | `sol` ou `chemin` | Piège sur le chemin |
| `acquisition` | `offerte`, `recuperee`, `achat` | Starter, Rapide, le reste |
| `ciblageDefaut` | `ModeCiblage` | `plusFort` pour Sniper et Légendaire |
| `maxParJoueur` | number? | 5 Pièges, 2 Banques, 3 Invocateurs, 1 Légendaire |
| `groupeLimite` | `"economie"`? | Ferme + Banque, 6 au total |
| `plafondEcartDps` | number? | Rapide 0,08, Légendaire 0,04 |
| `anim` | `ProfilAnim` | Profil procédural |
| `fiches` | `{ [VarianteId]: Fiche }` | `base`, ou une fiche par variante |

`Fiche` :

| Champ | Type | Rôle |
|---|---|---|
| `montee` | `Montee` | `{ mode = "dps", partDegats, cooldownMinS? }` ou `{ mode = "valeurs" }` |
| `combat` | `Combat` | `mono`, `zone`, `perce`, `chaine`, `contact`, `aura`, `invocation`, `economie` |
| `effets` | `{ Effet }` | Dès le niveau 0 |
| `perk`, `ultime` | `{ Effet }` | Aux niveaux 3 et 5 |
| `contres` | `{ [TraitId]: number }` | Trait contré, niveau à partir duquel il l'est (LAC-29) |
| `capacite` | `Capacite`? | Légendaire |
| `animUnite` | `ProfilAnim`? | Invocateur, obligatoire pour lui : profil de l'unité |

`Combat`, champs par forme :

| Forme | Champs |
|---|---|
| `mono` | `degats, cooldownS, portee, ciblesMax, ignoreArmure, multTrait?` |
| `zone` | `degats, cooldownS, portee, rayon, ciblesConvention` |
| `perce` | `degats, cooldownS, portee, perceCibles, perceLongueur` |
| `chaine` | `degats, cooldownS, portee, chaineCibles, attenuation, rayonRebond` |
| `contact` | `degats, charges` |
| `aura` | `portee`, qui est le rayon de l'aura |
| `invocation` | `portee`, rayon de pose ; cadence dans l'effet `deploie` |
| `economie` | aucun |

```luau
dot = { id = "dot", rarete = "epique", role = "attaque", cout = 750, emprise = 1, placement = "sol",
	acquisition = "achat", ciblageDefaut = "premier", anim = PIVOT,
	fiches = { base = {
		montee = { mode = "dps", partDegats = 1 },
		combat = { forme = "mono", degats = 2, cooldownS = 1.5, portee = 13, ciblesMax = 1, ignoreArmure = 0 },
		effets = { { verbe = "dot", quand = "impact", cible = "cible", valeurs = { taux = 3, duree = 4, piles = 3 } } },
		perk = { DETECTION },
		ultime = { { verbe = "dot", quand = "mort", cible = "voisins", valeurs = { taux = 3, duree = 4, piles = 3, n = 1, rayon = 12 } } },
		contres = { blinde = 0, bouclier = 0, essaim = 0, cache = 3 },
	} } }
```

### 4.5 `Ameliorations`, `NiveauCourbe`

| Champ | Type | Rôle |
|---|---|---|
| `niveaux` | `{ NiveauCourbe }` | Longueur libre, 6 minimum |
| `niveaux[i].multCout` | number | Coût de CETTE amélioration : 0 / 0,8 / 1,5 / 2,5 / 4 / 7 |
| `niveaux[i].multDps` | number | Cumulé : 1 / 1,7 / 3 / 5,4 / 9,3 / 18,3 |
| `niveaux[i].multPortee` | number | Cumulé, auras comprises : ×1,1 aux N2 et N4 |
| `niveauPerk`, `niveauUltime` | number | 3 et 5 |

```luau
{ niveauPerk = 3, niveauUltime = 5, niveaux = { { multCout = 0, multDps = 1, multPortee = 1 }, --[[ ... ]] } }
```

### 4.6 `Tour`, `Ecarts`, profils

| Champ | Type | Rôle |
|---|---|---|
| `id`, `monde`, `gabarit` | | Une entrée par tour |
| `variante` | `VarianteId`? | Clé de `Gabarit.fiches`, nil = `base` |
| `ecarts` | `Ecarts`? | `degats, cadence, portee, rayon`, |e| ≤ 0,15, somme nulle (LAC-39). Aucun au premier passage |
| `vfx`, `vfxUltime` | `ProfilVfx` | `famille, couleur, taille, texture?, impact?` |
| `son` | `ProfilSon` | `base, vitesse, volume, filtre?` |
| `retire` | boolean? | Plus proposée, gardée pour les sauvegardes |
| `supplementaire` | boolean? | Tour hors des 19 : jamais choisie par une résolution gabarit vers tour (`DeckTest.gabarits`, `deckContre`, Starter, `RecupererRapide`), jamais offerte ni récupérée |

`ecarts.cadence` plutôt que cooldown : -15 % de cooldown ferait +17,6 % de DPS.

```luau
{ id = "tour_water_torpilleur", monde = "water", gabarit = "sniper", variante = "sonar",
	ecarts = { degats = 0.10, portee = -0.10 },
	vfx = { famille = "vfx_projectile", couleur = "#00F5C8", taille = 1 },
	vfxUltime = { famille = "vfx_projectile", couleur = "#FFFFFF", taille = 1.5, impact = "vfx_onde" },
	son = { base = "son_tir_lourd", vitesse = 0.9, volume = 1 } }
```

### 4.7 `Mob`

| Champ | Type | Rôle |
|---|---|---|
| `id`, `monde` | | |
| `pvBase` | number | Avant diviseur d'essaim et avant facteur |
| `vitesse` | number | Studs/s, avant Vitesse× |
| `armure` | number | A0, Monde 1 |
| `vies` | number | Retirées par une fuite, par unité |
| `traits` | `{ TraitId }` | L'ordre donne rendu puis contour |
| `dpsContact` | number | Subi par un invoqué (LAC-15), 4 |
| `couleur` | `Couleur`? | Sinon rendu des traits ; sans trait, `Regles.couleurMobDefaut`, blanc |
| `anim` | `ProfilAnim` | `repos, amplitude, periodeS, recul` |

```luau
{ id = "mob_space_sentinelle", monde = "space", pvBase = 20, vitesse = 5, armure = 3, vies = 4,
	traits = { "bouclier", "blinde" }, dpsContact = 4, anim = FLOTTE }
```

### 4.8 `Boss`, `Capacite`, `Activation`

| Champ | Type | Rôle |
|---|---|---|
| `id`, `monde`, `pvBase`, `vitesse`, `armure`, `dpsContact`, `traits`, `anim` | | Comme un mob ; `dpsContact` 40 |
| `multPV` | number | ×6 du cahier |
| `couleur` | `Couleur` | Rouge (l.58) |
| `viesSiFuite` | number | 100 = défaite (Q7) |
| `capacites` | `{ Capacite }` | Exactement 2 (l.161) |
| `cinematique` | `{ dureeS, passableSolo }` | 3 s, passable seulement en solo |

`Capacite` : `id, effets, activation?, vfx, son`. `Activation`, Légendaire seulement : `cooldownS, disponibleApresS, viseePoint, gainDureeParNiveau`.

```luau
{ id = "cap_mangeur_sentinelles", vfx = "vfx_capacite", son = "son_capacite", effets = {
	{ verbe = "invoque", quand = "seuilPV", seuils = { 0.75, 0.25 }, cible = "soi",
		valeurs = { mob = "mob_space_sentinelle", n = 3, maxVivants = 40 } } } }
```

### 4.9 `Difficulte`

| Champ | Type | Rôle |
|---|---|---|
| `id`, `rang` | | `facile` à `cauchemar` |
| `vagues` | number | 20 / 25 / 30 / 40 |
| `multPV`, `multVitesse`, `recompense` | number | Table 4.4 |
| `traitsMin`, `traitsMax` | number | 0-1, 2, 3, 4 |
| `rampeVagues` | number? | Option ECO-2, nil = multiplicateur plein dès la vague 1 |
| `dureeCibleS` | number? | Q6 |

```luau
cauchemar = { id = "cauchemar", rang = 4, vagues = 40, multPV = 3.5, multVitesse = 1.15, recompense = 4, traitsMin = 4, traitsMax = 4 }
```

### 4.10 `SousMap` et ses types

| Champ | Type | Rôle |
|---|---|---|
| `id`, `monde`, `rang`, `difficulte`, `boss` | | Rangs consécutifs de 1 à n, n = 4 en `lancement` ; N+1 se débloque en battant N |
| `chemin` | `Chemin` | `points` (`{ x, z, y? }`, y visuel seulement), `largeur` |
| `grille` | `Grille` | `origine, colonnes, lignes`, pas dans `Regles.pasGrille`. Les cellules de chemin se déduisent des points, donc aucun désaccord possible |
| `zones` | `{ Zone }` | `id, type (interdite, lave), rect (col, lig, nbCol, nbLig)` |
| `departJoueurs` | `Point` | Apparition des avatars. Visuel seulement : le noyau l'ignore |
| `traits` | `{ TraitId }` | Traits dominants |
| `vagues` | `ProfilVagues` | §4.11 |
| `mecaniques` | `{ Effet }` | Verbes de mécanique uniquement |
| `equilibrage` | `Equilibrage`? | `cashDepart?, croissancePV?, viesMiniBoss?` par sous-map (LAC-07) |
| `deckContre` | `{ GabaritId }` | 6e deck de test (LAC-28) |
| `ambiance` | `Ambiance` | §4.12 |
| `musique`, `sonAmbiance` | `SonId` | |
| `decor` | string | Nom du Model dans `Assets/<monde>/Decors` |

Exemple complet : `fosseAbyssale` dans `tools/tests/config/Exemples.luau`.

### 4.11 `ProfilVagues`

345 vagues tiennent en 12 profils (CONX-5). Aucune graine en config : le noyau la dérive.

| Champ | Type | Rôle |
|---|---|---|
| `loi` | `LoiVague` | `{ mode = "espacement", debutS, finS, declenchement }` ou `{ mode = "duree", dureeS, declenchement }`. `declenchement` : `finDeVague` ou `{ type = "minuteur", intervalleS }` (ECO-17) |
| `tranches` | `{ Tranche }` | `de, a, poids`, couvrent 1..N sans trou |
| `tranches[i].poids` | `{ PoidsMob }` | Liste `{ mob, poids }`, jamais un dictionnaire |
| `speciales` | `{ VagueSpeciale }` | `vague, corps = { { mob, n } }`, remplace le tirage |
| `partEssaimMax` | number | 1/4 par défaut (CONX-5) |
| `miniBoss` | `MobId` | Mob le plus lourd du pool (LAC-08) |

```luau
{ loi = { mode = "espacement", debutS = 2.5, finS = 0.6, declenchement = { type = "finDeVague" } },
	tranches = { { de = 1, a = 3, poids = { { mob = "mob_space_meteorite", poids = 1 } } }, --[[ ... ]] },
	speciales = {}, partEssaimMax = 0.25, miniBoss = "mob_space_meteorite" }
```

La densité (OUB-1) reste dérivée, `vitesse × espacement`, contrôlée en alerte. Trancher OUB-1 change une valeur, pas le schéma.

### 4.12 `Ambiance`

`heure, accent, atmosphere { densite, decalage, couleur, decroissance, eclat, voile }, bloom { intensite, taille, seuil }, correction { luminosite, contraste, saturation, teinte }, rayons? { intensite, etalement }, ciel?`. `rayons` : god rays de l.54, `SunRaysEffect` sous Lighting. `ciel` absent : `Monde.ciel`. Pas de champ brouillard : la doc indique que les propriétés de brouillard sont masquées dès qu'un `Atmosphere` existe, il passe par `densite` et `voile`. `LightingStyle = Realistic` et `PrioritizeLightingQuality = true` sont réglés une fois dans la place, pas par sous-map.

```luau
{ heure = 0, accent = "#00F5C8",
	atmosphere = { densite = 0.6, decalage = 0.1, couleur = "#04293A", decroissance = "#00F5C8", eclat = 0, voile = 0.35 },
	bloom = { intensite = 0.5, taille = 24, seuil = 1.2 },
	correction = { luminosite = -0.05, contraste = 0.15, saturation = 0.1, teinte = "#BFFFF1" },
	rayons = { intensite = 0.2, etalement = 0.8 } }
```

### 4.13 `Regles`

| Champ | Valeur | Source |
|---|---|---|
| `champsAFacteur` | 8 champs | LAC-05, ECO-15 |
| `pasSimulationS` | 0,05 | LAC-21 |
| `vitesses` | `{ mult = 1 }, { mult = 2 }, { mult = 3, pass = "pass_vitesse3x" }` | LAC-21 |
| `delaiPreparationS`, `delaiEntreVaguesS` | 20, 10 | LAC-19 |
| `plancherDegats` | 0,2 | LAC-04 |
| `croissanceArmure` | 1,06 | LAC-04 |
| `cooldownMinS` | 0,05 | ECO-12 |
| `tickPVS` | 0,5 | ECO-8, CON-16 |
| `vitesseMin` | 0,2 | LAC-34 |
| `couleurMobDefaut` | `#FFFFFF` | l.58 |
| `ratioBoss` | 8/15 | LAC-34 |
| `immuniteEtourdiS` | 3 | l.81 |
| `maxEnnemis`, `maxAllies` | 200, 24 | CON-10, CON-19 |
| `corpsBase`, `corpsParVague` | 6, 1 | l.131 |
| `croissancePV` | 1,11 | l.131 |
| `miniBoss` | `periodeVagues = 10, multPV = 3, multVitesse = 0.8, vies = 20, echelle = 1.4, teinte` | LAC-08, CON-3 |
| `pasGrille`, `cellulesPosablesMin` | 4, 240 | LAC-30, LAC-23 |
| `transitMinS`, `transitMaxS` | 30, 50, courants de map compris, sans Turbine | LAC-30 |
| `plancherEfficacite` | 35 | LAC-01, ECO-4 |
| `ecartMax`, `plafondEcartDpsDefaut` | 0,15, 0,15 | LAC-39 |

### 4.14 `Economie`, `Coop`, `Recompenses`

`Economie` : `cashDepart = 600, viesDepart = 100, bonusVagueBase = 100, bonusVagueParVague = 25, primeDiviseur = 5, tauxRevente = 0.4, toursMaxParJoueur = 20, economiesMaxParJoueur = 6, venteConfirmeeDes = 1000`.

`Coop` : `joueursMax = 4, multPV = { 1, 1.75, 2.5, 3.25 }, partagePrime = "egal", afkVagues = 3`.

`Recompenses` : `baseVictoire = 30, parVague = 6, multVictoire = 1.5, multPass = 2, seuilKillsVague = 0.5, seuilInvestissement = 0.5, pMinDeblocage = 0.5, departCoop = 0.5`.

Pièces (MON-7, MON-8, MON-9), dans cet ordre :

1. `p = min(1, investiNet / (seuilInvestissement × cashRecu))` ; partie à 1 joueur (`BilanJoueur.coop` faux) : `p = 1`.
2. Victoire, présent à la dernière vague et `p ≥ pMinDeblocage` : `round((30 + 6 × N) × récompense × 1,5)`, soit 225 / 432 / 788 / 1 620. Sinon barème de défaite : `round(6 × vaguesValidees × récompense)`.
3. Départ en coop encore en cours : `round(gain × departCoop)`.
4. `gain = round(gain × p)`.
5. Pass : gain × 2, sur l'entier.

Déblocage : mêmes conditions qu'à l'étape 2. `BilanJoueur.coop` est écrit à la création de `enCours`, à partir du roster : le hub qui paie un `enCours` resté présent distingue ainsi un abandon solo d'un départ en coop.

### 4.15 `Progression`, `ReglesDeck`

`premierMonde = "space"`, `deck = { taille = 5, tailleMin = 1, legendairesMax = 1, presets = 3 }`, `recuperationApresRang = 1`, `rangDeblocageMonde = 4` (l.27 : monde d'ordre suivant, lu par `Partie/Fin`), `tutoriel = { sousMap = "map_space_station", vagues = 3 }`, `gainsHorsPartie = 0` tant que quêtes et niveau sont reportés.

### 4.16 `Monetisation`, `Produit`, `Passe`, `Accord`

| Champ | Type | Rôle |
|---|---|---|
| `achatTour` | `bons`, `produits`, `passes` | Q12 : seul champ à changer, avec les fiches correspondantes |
| `produits`, `passes` | dictionnaires par id | Une fiche par asset Roblox |
| `Produit.ids`, `Passe.ids` | `IdsParEnv` | `{ test?, production? }`, un par univers |
| `prixDefautR` | number | Documentaire (MON-14) |
| `accorde` | `Accord` | `credit { rarete, n, monde? }`, `tour`, `multRevenus`, `vitesseMax`, `presetsDeck` ; `skin` à l'étape 14 |
| `Produit.listing` | `listed`, `unlisted` | Bons en `unlisted` (MON-6) |
| `retire` | boolean | Plus proposé, reçu ouvert toujours honoré |

Le reçu applique `accorde`, sans connaître le mode. Banc passé avec 4 bons, 12 bons (`monde` renseigné), 51 produits et 51 passes : seuls `achatTour` et les fiches changent. Avec 51 produits, un doublon crédite un bon de la rareté : pas de pièces, donc pas le taux de MON-6.

```luau
prod_bon_rare = { id = "prod_bon_rare", ids = { production = 1234 }, prixDefautR = 149,
	accorde = { type = "credit", rarete = "rare", n = 1 }, listing = "unlisted", retire = false }
```

### 4.17 `Environnements`, `Debug`, `Hub`

`Environnements` : `universes = { test?, production? }`, comparés à `game.GameId` ; `prefixeStore = { studio, test, production }`. L'univers privé de l'étape 1b est déclaré `production` ; `test` naît à l'étape 13 (CON-1). Studio lit les ids de l'univers ouvert, ses achats sont simulés.

`Debug`, lu seulement si `IsStudio` : `mode` (`aucun`, `hub`, `partie`), `store` (`memoire`, `roblox`), `sousMap`, `deck`.

`Hub`, type `ConfigHub`, étape 8b : `ambiance, musique, sonAmbiance, decor`. Le hub n'est ni un monde ni une sous-map.

Cosmétiques : `Config/Cosmetiques`, le type `Cosmetique`, `Accord.skin` et le contrôle H5 arrivent à l'étape 14 avec leur contenu (E26). Seuls `Profil.skins` et le paramètre `skinId` de `visuel(tourId, niveau, skinId)` sont réservés dès maintenant (LAC-41).

### 4.18 Couche Roblox

`ConfigIntentions` : `seauPartie, seauHub, chaineMax = 32, schemas`. `SchemaIntention` : `mode` (`partie`, `hub`, `tous`), `seau { rafale, parS }`, `args`. `ArgIntention` : `entier { min, max }`, `enum { valeurs }`, `id { section }`, `liste { id, max }`, `optionnel { arg }`. Table des 22 intentions : `ARCHITECTURE.md` §6.

```luau
Placer = { mode = "partie", seau = { rafale = 5, parS = 2 }, args = {
	{ type = "entier", min = 1, max = 5 }, { type = "entier", min = 0, max = 255 }, { type = "entier", min = 0, max = 255 } } }
```

`Reseau` : `lotHz = 10, compteursHz = 4, resyncHz = 1, chargeMaxNonFiable = 900, coupsMaxParLot = 40, resyncLissageS = 0.25`.

`Persistance` : `schemaVersion = 1, nomStore = "Profils", autosaveS = 60, verrouTtlS = 180, attentesVerrouS = { 1, 2, 4, 8 }, attenteVerrouMaxS = 10, chargementMaxS = 200, fermetureMaxS = 30, recusMax = 1000`.

`Matchmaking` : `lectureS = 2, ticketsLus = 8, ticketTtlS = 60, groupeApresS = 30, rosterTtlS = 900, departMaxS = 30, teleportEssais = 5, teleportFloodedS = 15`.

`ConfigCamera`, à recaler sur le prototype en blocs : `modeDefaut = "orbitale", toucheBascule = "C", hauteurMin = 40, hauteurMax = 110, inclinaisonDeg = 55, margeStuds = 12, vitesseOrbite = 1, avatarZoomMin = 8, avatarZoomMax = 40`. Limites orbitales déduites de la grille.

### 4.19 `DecksTest`

| Champ | Rôle |
|---|---|
| `decks` | `{ id, gabarits, bot }`, le 6e du cahier est `SousMap.deckContre`, le 7e est calculé (ECO-7, OUB-3) |
| `bots` | 4 combinaisons `achat` (`profondeur`, `largeur`) × `placement` (`regroupe`, `etale`) |
| `graines`, `seuilVictoire`, `balayagePV` | 20, 0,9, 0,1 |
| `criteres` | `facileViesMin = 80, normalViesMin = 30, normalViesMax = 80, difficileMortDe = 0.7, difficileMortA = 0.9, difficileDecksMin = 3, cauchemarMortAvant = 0.6, greedyMortAvantVague = 12, diversiteMax = 0.6, diversiteOpeners = 0.85, diversiteGagnantsMin = 50, grindPartiesMax = 15, ciblesParTirMin = 2.5, bossVieMinS = 20, bossVieMaxS = 45, poidsTraitMin = 0.9` |

Decks : `generique` Starter, Rapide, Zone, Lourde, Anti-air (ECO-16) ; `mono` Rapide, Sniper, Lourde, Anti-air, Support ; `zone` Starter, Zone, Chaîne, DoT, Support ; `controle_lourde` Starter, Contrôle, Étourdissement, Lourde, Sniper ; `greedy` Ferme, Banque, Starter, Rapide, Zone ; `ferme_moderee` Ferme, Starter, Rapide, Zone, Lourde, pour le critère inverse d'ECO-6, hors des 6 decks du cahier. Règle : au moins une tour ≤ cash de départ (LAC-28).

### 4.20 Références visuelles et textes

`Modeles` : `manifeste = { { nom, monde?, categorie, lot, parties } }`, `budgetsTriangles = { tour = 1300, ultime = 2000, unite = 300, mob = 300, boss = 4000, decor = 20000, prop = 800 }`.

`FamilleVfx` : `id, type` (`tir` : `PoolTirs`, `evenement` : recette du kit, CON-5). `SonBase` : `id, assetId, famille, volume`. `EntreeAtlas` : `image, x, y, largeur, hauteur` ; clé = id de tour, ou `Trait.icone`.

`Qualite` : `haut`, `moyen`, `bas`, chacun `tirsVisiblesParType, etiquettesMax, agregationDegatsS, essaimGroupe`.

`Textes` : `langueSource` (Q5), `cles`.

`Invariants` : `mondes, sousMapsParMonde, toursParMonde, gabarits, mobsParMonde, vaguesTotal, collectionPieces, toursMax, economiesMax, coutsCumules, gainsVictoire, gabaritsParRarete, limites`. Changer une ligne demande l'accord de l'utilisateur.

## 5. Langage d'effets

`Effet = { verbe, valeurs, quand, cible, filtre?, seuils?, periodeS?, tous?, si? }`, union par verbe construite avec l'alias générique `E<V, W>` : `valeurs` est contrôlé à la compilation pour chaque verbe. Déclencheurs, sélecteurs, filtres, empilement et immunités : `ARCHITECTURE.md` §4.6.

22 verbes en config, tous employés au banc ; `regenere`, le 23e, vient de `Trait.mecanique`.

| # | Verbe | Valeurs | Sources |
|---|---|---|---|
| 1 | `degats` | `mult` ou `valeur`, `zone?, ignore?, rayon?, n?` | Combat compilé, Piège, Supernova, Kraken, N5 Starter et Anti-air |
| 2 | `dot` | `taux, duree, piles, rayon?, n?` | DoT, propagation N5 |
| 3 | `ralentit` | `pct, duree, rayon?, n?` | Contrôle, 8 N5 |
| 4 | `etourdit` | `duree, dureeBoss?, rayon?, n?` | Étourdissement, N5, Titan, Kraken |
| 5 | `marque` | `pct, duree, rayon?, n?` | Débuff, N5 Sniper |
| 6 | `reduitArmure` | `valeur` ou `pct`, `duree?, piles?, rayon?, n?` | Perce-Blindage, N5 Débuff |
| 7 | `retireTrait` | `trait, multBouclier?` | Brouilleur |
| 8 | `revele` | `trait` | Sniper, Radar, Sonar, Foreuse, variantes sonar, perks détection |
| 9 | `modifie` | `stat`, un seul de `ajout, mult, fixe` | Perks et N5 passifs, résolu par `Stats` |
| 10 | `buff` | `stat` (`cadence`, `portee`), `pct` | Support |
| 11 | `recharge` | `n` | Piège |
| 12 | `desactive` | `n, duree, rayon` | Boss |
| 13 | `deploie` | `pvUnite, dpsUnite, vitesse, dureeMax, unitesMax, blocages, exposantPV` | Invocateur |
| 14 | `revenu` | `montant` ou `pctBonus` | Ferme |
| 15 | `interets` | `pct, plafond` | Banque |
| 16 | `regenere` | `pct` | `Trait.mecanique` |
| 17 | `gagneTrait` | `trait, duree` | Immergé, fouisseur, plonge, furtif |
| 18 | `bouclierPV` | `pct` | Boss, distinct du trait Bouclier (LAC-11) |
| 19 | `accelere` | `pct, duree` | Boss |
| 20 | `invoque` | `mob, n, maxVivants` | Boss, sans prime |
| 21 | `courant` | `mult, de?, a?` | Horizon, Fosse, Turbine (mult 1) |
| 22 | `coulee` | `zones` (dans l'ordre d'activation), `periodeVagues, vaguesActives, preavisVagues, vagueDepart` | Volcan |
| 23 | `assombrit` | `mult` | Fosse, sauf rayon de `revele immerge` |

`StatModifiable` : `portee, rayon, cooldownS, perceCibles, ciblesMax, ignoreArmure, unitesMax, uniteBlocages, plafondInterets, interetsApresBonus, capaciteCooldownS, capaciteMult`. Jamais une stat à l'échelle du monde : un perk ne touche ni dégâts ni PV.

Ne sont pas des verbes : zone, chaîne, perce (sélecteurs) ; anti-air, ×2, ignore armure (valeurs) ; Rapide, Blindé, Bouclier, Caché, Volant, Essaim (données lues par `Degats`, `Ciblage`, `Vagues`).

Une capacité vaut `{ id, effets, activation?, vfx, son }` : `seuilPV` ou `periode` pour un boss, `actif` pour un Légendaire. Par défaut `seuilPV` (verdict LAC-10).

**Catalogue.** Porté par `Noyau/Effets`, contrôlé par E1. Un effet n'existe que sous un triplet listé ici : 42 lignes, un test Lune par ligne. Les 106 effets du banc y tiennent, et tout ajout à cette table est une décision.

| Contexte | Verbes | `quand` / `cible` permis |
|---|---|---|
| tour | `degats` | `impact/rayon`, `tir/voisins` |
| tour | `dot` | `impact/cible`, `mort/voisins` |
| tour | `ralentit`, `marque`, `reduitArmure` | `impact/cible`, `impact/rayon`, `aura/rayon` |
| tour | `etourdit` | `impact/cible`, `impact/chaine` |
| tour | `retireTrait` | `impact/cible` |
| tour | `revele` | `permanent/soi`, `aura/rayon` |
| tour | `modifie` | `permanent/soi` |
| tour | `buff` | `aura/tours` |
| tour | `courant` | `aura/rayon` |
| tour | `recharge` | `miVague/soi`, forme `contact` |
| tour | `deploie` | `periode/soi`, forme `invocation` |
| tour | `revenu`, `interets` | `finVague/joueur`, forme `economie` |
| actif | `degats` | `actif/point`, `actif/multi` |
| actif | `etourdit` | `actif/rayon`, `actif/multi` |
| boss | `accelere`, `bouclierPV`, `gagneTrait`, `invoque` | `seuilPV/soi`, `periode/soi` |
| boss | `desactive` | `seuilPV/tours`, `periode/tours` |
| map | `courant`, `assombrit` | `permanent/carte` |
| map | `coulee` | `debutVague/carte` |

- **Formes** : `quand = aura` exige la forme `aura`. Au plus un effet en `periode` par fiche, `TourPosee` n'ayant qu'une échéance.
- **Rayon** : `cible = rayon` lit la portée en `aura`, `valeurs.rayon` obligatoire ailleurs.
- **Options** : `tous` en `tir` ou `impact` seulement ; `si = sansFuite` en `finVague`, `si = premierEffet` en `impact` ; `filtre` sur une cible d'ennemis seulement (`cible, rayon, multi, chaine, perce, voisins, point`).
- **Domaine de `trait`** : `revele` cache, immerge, fouisseur sur `soi`, cache et immerge en aura, `Masques` n'ayant rien d'autre ; `retireTrait` bouclier ; `gagneTrait` cache, immerge, fouisseur.
- **Bornes**, A5, `]0` = strictement positif : `pct`, `pctBonus` `]0, 1]` ; `mult` `]0, 20]`, `courant.mult` `]0, 3]`, `assombrit.mult` `]0, 1]` ; `ignore`, `exposantPV` `[0, 1]` ; `valeur`, `taux`, `montant`, `plafond`, `pvUnite`, `dpsUnite`, `multBouclier` `]0` ; `rayon` `]0, 100]` ; `vitesse` `]0, 100]` ; `duree`, `dureeBoss` `[0, 600]`, 0 = tant que dans le rayon ; `dureeMax` `]0, 600]` ; `n`, `piles`, `unitesMax`, `blocages` `[1, 100]` ; `maxVivants` `[1, 200]` ; `periodeVagues` `[2, 100]` ; `vaguesActives`, `vagueDepart` `[1, 100]` ; `preavisVagues` `[0, 100]` ; `periodeS` `]0` ; `tous` au moins 2.

## 6. Contenu à valider

### 6.1 Gabarits

Coûts, dégâts, cooldowns et portées : table 4.1, inchangés.

| Gabarit | Rareté | Forme | p | Propre |
|---|---|---|---|---|
| starter | commune | mono | 0,5 | offerte |
| rapide | commune | mono | 0,3 | récupérée, écart DPS +8 % |
| sniper | rare | perce | 0,8 | détection N0, perce 1 puis 3 au N3, longueur 24, fiche `sonar` |
| zone | rare | zone | 0,6 | convention 3 cibles, fiche `sonar` |
| lourde | épique | mono | 0,8 | ignore 50 %, emprise 2 |
| antiair | rare | mono | 0,5 | `multTrait` volant ×2 |
| dot | épique | mono | 1 | 3/s, 4 s, 3 piles |
| controle | commune | mono | valeurs | 3 cibles, 35 → 55 % |
| etourdissement | épique | mono | valeurs | 0,8 → 1,6 s |
| support | épique | aura | valeurs | 15 → 30 % |
| invocateur | épique | invocation | 1 | 40 PV, 12 DPS, 20 s, max 3 |
| ferme | commune | economie | valeurs | 150 → 1 600 $ |
| banque | rare | economie | valeurs | 4 → 10 %, max 2 |
| piege | commune | contact | valeurs | 40 → 400, 3 → 6 charges, max 5 |
| chaine | rare | chaine | 0,6 | 3 cibles, -20 %, rebond 12 |
| debuff | épique | aura | valeurs | 15 → 30 % |
| contre1 | rare | 3 fiches | | 800 $ |
| contre2 | épique | 3 fiches | | 1 000 $ |
| legendaire | légendaire | mono | 0,6 | 3 fiches, emprise 2, max 1, écart DPS +4 % |

Fiches Contre (LAC-03, CONX-3) :

| Fiche | Tour | Dégâts | Cooldown | Portée | Effet, progression |
|---|---|---|---|---|---|
| brouilleur | Brouilleur | 3 | 1,0 → 0,5 s | 14 | `retireTrait` bouclier, ×3 sur `bouclierPV` |
| perce_blindage | Perce-Blindage | 8 | 1,0 s | 14 | `reduitArmure` 5 → 10, 5 piles, 5 s |
| sonar | Sonar | 0 | | 14 | `revele` immergé en aura |
| radar | Radar | 0 | | 16 | `revele` caché en aura |
| foreuse | Foreuse | 30 | 3,0 s | 14 | `revele` fouisseur sur soi, ×2, p = 0,8 |
| turbine | Turbine | 0 | | 14 | `courant` ×1 en aura |

Torpilleur et Charge de Profondeur prennent la fiche `sonar` de leur gabarit (`revele` immergé sur `soi`, LAC-17). Les trois Légendaires ne diffèrent que par `capacite`.

### 6.2 Perks N3 et formes ultimes N5 (Q2)

Une paire par gabarit, déclinée dans les 3 mondes avec nom et visuel propres (LAC-12, CON-7). Aucune perk ne fait passer une tour sous 35 $/DPS nominal, test inclus. Seule la Légendaire a une capacité active.

| Gabarit | Perk N3 | Ultime N5, passif |
|---|---|---|
| Starter | portée +2 | 1 tir sur 6 touche une 2e cible |
| Rapide | ignore 25 % d'armure | ralentit 15 % 1 s |
| Sniper | perce +2 | cible marquée +10 % 3 s |
| Zone | rayon +2 | ralentit 20 % 1 s |
| Lourde | ignore 75 % d'armure | étourdit 0,3 s |
| Anti-air | portée +2 | rayon 3 sur volants |
| DoT | détection | se propage à 1 voisin à la mort |
| Contrôle | +2 cibles | immobilise 0,5 s au premier effet |
| Étourdissement | +1 cible | cooldown -25 % |
| Support | rayon +2 | +10 % de portée aux tours buffées |
| Invocateur | +1 unité | l'unité bloque 2 ennemis |
| Ferme | +50 $ si vague sans fuite | +10 % du bonus de vague |
| Banque | plafond +10 % | intérêts calculés après bonus et Fermes |
| Piège | rayon 3 | recharge 1 charge à mi-vague |
| Chaîne | détection | étourdit 0,2 s |
| Débuff | rayon +2 | -25 % d'armure |
| Contre 1 | portée ou rayon +2 | Brouilleur, Perce-Blindage : ralentit 15 % 1 s au coup ; Sonar : ralentit 10 % dans son rayon |
| Contre 2 | portée ou rayon +2 | Foreuse : ralentit 15 % 1 s au coup ; Radar, Turbine : ralentit 10 % dans leur rayon |
| Légendaire | cooldown 45 → 35 s | capacité ×1,5 |

Capacités actives (LAC-13) : disponibles 15 s après la pose, cooldown 45 s en temps de partie, durées ×(1 + 0,2 × niveau), dégâts en multiples du tir courant, exclues du $/DPS nominal.

| Légendaire | Capacité |
|---|---|
| Supernova | `degats` 6 × dégâts du niveau, rayon 12 au point visé, attaque de zone : 900 au N0, 5 150 au N5, échelle Espace |
| Titan Mécha | `etourdit` 1,5 s, rayon 14, boss 0,5 s avec immunité standard |
| Kraken Allié | `etourdit` 3 s et `degats` 2 × dégâts du niveau, sur 5 ennemis au point visé |

### 6.3 Boss

PV de base 10, ×6, vitesse 4, `dpsContact` 40, 100 vies si fuite. Capacités en `seuilPV` (verdict LAC-10) ; un « tous les X s » de LAC-10 devient 75, 50 et 25 %. Invoqués sans prime, `maxVivants` 40. `desactive` : durée 5 s, rayon 30. Pas de furtif ni de désactivation en sous-map 1.

| Sous-map | Boss | Armure | Capacité A | Capacité B |
|---|---|---|---|---|
| Station Orbitale | Foreuse Spatiale | 0 | accélère +40 % 4 s à 50 % | 4 Météorites à 75 et 25 % |
| Ceinture d'Astéroïdes | Ver des Astéroïdes | 1 | plonge 2 s à 75, 50, 25 % | 6 Essaims de Débris à 50 % |
| Nébuleuse Pourpre | Spectre Nébulaire | 0 | furtif 3 s à 75, 50, 25 % | désactive 1 tour à 75, 50, 25 % |
| Horizon du Trou Noir | Mangeur d'Étoiles | 0 | bouclier 15 % à 50 % | 3 Sentinelles à 75 et 25 % |
| Prairie | Golem de Pierre | 0 | bouclier 10 % à 50 % | 4 Pillards à 25 % |
| Canyon | Scorpion Géant | 1 | désactive 1 tour à 75, 50, 25 % | accélère +30 % 4 s à 50 % |
| Ville en Ruines | Tank Rouillé | 6 | bouclier 15 % à 50 % | 3 Rhinos à 75 % |
| Volcan | Titan de Magma | 0 | désactive 3 tours à 75, 50, 25 % | bouclier 15 % à 50 % |
| Lagon | Crabe Titan | 0 | bouclier 10 % à 50 % | accélère +30 % 4 s à 25 % |
| Récif Corallien | Requin Cuirassé | 1 | accélère +40 % 4 s à 75, 50, 25 % | 6 Piranhas à 50 % |
| Épave | Kraken Fantôme | 0 | plonge 2 s à 75, 50, 25 % | désactive 2 tours à 50 % |
| Fosse Abyssale | Léviathan | 0 | 3 Anguilles à 75 et 25 % | accélère +50 % 5 s à 50 % |

### 6.4 Mobs

Valeurs de départ LAC-06, A0 de LAC-04, `dpsContact` 4. Essaim : `pvBase` avant ÷4, 1 vie par unité, 3 unités par corps.

| Archétype | PV | Vitesse | Armure | Vies | Espace | Terre | Eau |
|---|---|---|---|---|---|---|---|
| Normal | 10 | 8 | 0 | 2 | Météorite | Pillard | Poisson-Lanterne |
| Rapide | 6 | 13 | 0 | 1 | Comète | Coureur | Barracuda |
| Bouclier | 15 | 7 | 0 | 3 | Croiseur | | |
| Blindé | 15 | 6 | 3 | 3 | | Rhino Blindé | Tortue Cuirassée |
| Bouclier + Blindé | 20 | 5 | 3 | 4 | Sentinelle | | |
| Caché | 8 | 9 | 0 | 2 | Drone Furtif | Rôdeur | Seiche |
| Essaim | 10 | 10 | 0 | 1 | Essaim de Débris | Nuée de Scarabées | Banc de Piranhas |
| Volant | 8 | 10 | 0 | 2 | Chasseur Stellaire | Vautour | Raie Volante |
| Régénération | 20 | 6 | 0 | 3 | Vaisseau-Mère Organique | Troll | Hydre |
| Immergé ou fouisseur | 12 | 8 | 0 | 3 | | Ver Fouisseur | Anguille Plongeuse |

### 6.5 Sous-maps

Traits de LAC-09 ajusté, sauf Eau S3 (arbitrage 13 de `ARCHITECTURE.md`). Parts de départ d'ECO-3 (S1 16 % rapides ; S3 environ 10 à 14 % par trait ; S4 21 % cachés, 21 % volants, 11 % sentinelles, 7 % régénération), pas les 40 % de LAC-09, issus d'un modèle sans bots. Poids en tranches 4 et plus, 3 premières vagues de chaque S1 sans trait.

| Sous-map | Traits dominants | Pool, poids | Mini-boss | Deck contre (gabarits) |
|---|---|---|---|---|
| Station Orbitale | rapide | Météorite 8, Comète 2 | Météorite | starter, controle, etourdissement, zone, lourde |
| Ceinture d'Astéroïdes | rapide, essaim | Météorite 6, Comète 2, Essaim 2 | Météorite | starter, controle, zone, dot, lourde |
| Nébuleuse Pourpre | caché, bouclier, rapide | Météorite 5, Drone 2, Croiseur 2, Comète 2 | Croiseur | starter, sniper, controle, contre1, dot |
| Horizon du Trou Noir | caché, volant, bouclier, blindé | Météorite 6, Drone 3, Chasseur 3, Sentinelle 2, Vaisseau-Mère 1 | Sentinelle | antiair, sniper, lourde, contre1, contre2 |
| Prairie | rapide | Pillard 8, Coureur 2 | Pillard | starter, controle, etourdissement, zone, lourde |
| Canyon | essaim, régénération | Pillard 6, Scarabées 2, Troll 2 | Troll | starter, zone, dot, lourde, legendaire |
| Ville en Ruines | blindé, caché, volant | Pillard 5, Rhino 2, Rôdeur 2, Vautour 2 | Rhino | antiair, sniper, lourde, contre1, dot |
| Volcan | blindé, fouisseur, volant, caché | Pillard 4, Rhino 2, Ver 2, Vautour 2, Rôdeur 2 | Rhino | antiair, sniper, lourde, contre1, contre2 |
| Lagon | rapide | Lanterne 8, Barracuda 2 | Lanterne | starter, controle, etourdissement, zone, lourde |
| Récif Corallien | essaim, volant | Lanterne 6, Piranhas 2, Raie 2 | Lanterne | antiair, zone, dot, lourde, starter |
| Épave | immergé, blindé, caché | Lanterne 5, Anguille 2, Tortue 2, Seiche 2 | Tortue | starter, controle, contre1, lourde, sniper |
| Fosse Abyssale | immergé, caché, volant, régénération | Lanterne 4, Anguille 2, Seiche 2, Raie 2, Hydre 2 | Hydre | antiair, sniper, contre1, lourde, legendaire |

Vaisseau-Mère reste hors des traits dominants d'Horizon, qui garde 4 traits : il porte les 7 % de régénération et le 8e mob du monde (G11). Les tranches de `Exemples.luau` sont plus fines que cette table, qui donne le pool final. Mécaniques Cauchemar : Horizon `courant` par segment ; Volcan `coulee` sur 3 zones `lave`, période 5, 2 vagues actives, préavis 1 ; Fosse `courant` ×1,3 et `assombrit` ×0,8 (LAC-18).

**Couverture par deck**, calculée sur le banc avec les `contres` des fiches. Trait non contré au niveau 5 :

| Sous-map | générique | mono | zone | contrôle + lourde |
|---|---|---|---|---|
| Nébuleuse Pourpre | caché, rapide | rapide | rapide | |
| Ville en Ruines | caché | | volant | volant |
| Épave | caché | | | |
| Horizon du Trou Noir | caché | | volant | volant |
| Volcan | fouisseur, caché | fouisseur | fouisseur, volant | fouisseur, volant |
| Fosse Abyssale | caché | | volant, régénération | volant |

Le générique garde un trou Caché sur tous les S3 et S4, comme l'exigent ECO-3 et ECO-16 ; le `deckContre` n'a de trou nulle part. Seuls Caché, Blindé et Volant mordent vraiment (ECO-18), ce que `balance/report.md` vérifiera avec la table de poids des traits.

## 7. Validation

`Validation.verifier(cfg)` renvoie `{ erreurs, avertissements }`, pur, environ 3 ms sous Lune. Un plantage vaut refus (Z0). Lancement : `lune run jeux/OrbitAbyssTD/tools/valider_config.luau` depuis la racine du panel, code de sortie 1 si erreur.

**Démarrage** : `Config` ne valide rien au `require`. `Main` appelle `Recus.Installer()` d'abord (MON-4), `Systemes/Recus/init` ne requérant ni `Config` ni `Profil`, puis fait tout le reste dans `pcall(demarrer)`, validation comprise. En cas d'erreur, levée au `require` comprise, `Recus.Pret` n'est jamais appelé : reçus en attente, parties fermées. Un reçu sans callback serait auto-acquitté et perdu.

- **A, forme** : A1 format, préfixe, monde, unicité. A2 clé = `id`. A3 champ inconnu. A4 gel de tout l'arbre. A5 nombres finis ; bornes du catalogue d'effets (§5), de `Mob`, `Boss`, `Activation`, `Trait.mecanique` (`multZone`, `multNonContre` `]0, 1]`, `pctParS` `]0, 1[`, `multNombre` au moins 1, `diviseurPV`, `espacementS`, `cycleS` positifs, `dureeS` dans `]0, cycleS[`). A6 `IdsPublies` présents, à partir de l'étape 8a. A7 couleurs `#RRGGBB`. A8 cohérence trait-stat : `blinde` ⇒ armure > 0 ; `rapide` ⇒ vitesse > mob normal du monde.
- **B, cardinalités** : B1 mondes. B2 rangs uniques et consécutifs de 1 à n, n = 4 en `lancement`. B3 8 mobs, 4 boss. B4 19 tours par monde, exactement 1 tour non `supplementaire` par couple monde, gabarit ; un gabarit dont toutes les tours sont supplémentaires est hors contrat, permis en `extension`. B5 19 gabarits, rareté 5 / 6 / 7 / 1, minimums en `extension`. B6 un boss par sous-map. B7 345 vagues.
- **C, équilibrage** : C1 longueur des `ParNiveau`. C2 cumuls 1,8 à 16,8, `multDps` croissant, 6 niveaux minimum. C3 écarts sur dégâts, cadence, portée, rayon seulement, |e| ≤ 0,15, somme nulle, stat présente sur la fiche. C4 plafonds LAC-39 sur l'écart de DPS réel, produit dégâts × cadence : Rapide +8 %, Légendaire +4 %, autres +15 %. C5 $/DPS normalisé ≥ 35 sur 6 niveaux, sans perk (LAC-01, ECO-4). C6 idem avec perk et passif (LAC-12). C7 `partDegats`, `cooldownMinS`. C8 plafonds Piège, Banque, Légendaire, Invocateur, économies, 20 tours. C9 gains 225 / 432 / 788 / 1 620. C10 cibles de grind l.42. C11 collection 75 000. C12 `Coop.multPV` complet. C13 aucune tour sans prix en pièces. C14 cohérence du gabarit : `emprise` dans {1, 2} ; `placement = chemin` ⇔ forme `contact` ; `cout` > 0 ; `groupeLimite` ⇒ rôle `economie` ; `offerte` et `recuperee` réservés à starter et rapide ; `montee.dps` ⇒ forme à dégâts ou invocation ; `animUnite` ⇔ forme `invocation` ; `ignoreArmure` dans [0, 1] ; `portee` > 0 ; `ciblesMax`, `charges` au moins 1.
- **D, références** : D1 trait, filtre, rareté, gabarit, difficulté, sous-map, `Debug.deck`. D2 fiche existante. D3 vfx (famille, impact), sons (tours, capacités, musique, ambiance, hub). D4 boss et mobs invoqués du bon monde. D5 cibles des `accorde`. D6 textes. D7 manifeste, à partir de l'étape 7 : tours, ultimes, unités, mobs, boss, décors, portails, ciels. D8 `Trait.icone` et icône de chaque tour dans `Atlas`, à partir de l'étape 7. D3, D6 et D7 restent des alertes en `prototype`.
- **E, effets** (`Effets.valider`) : E1 catalogue de §5 : verbe et contexte, triplet `quand` et `cible`, forme de combat, options, domaine de `trait`. E2 valeurs permises et classées ; aucun champ d'un verbe monétaire (`revenu`, `interets`) dans `champsAFacteur`. E3 stat de `modifie` connue et présente sur la fiche. E4 capacité et `activation` réservées aux Légendaires, obligatoires pour eux. E5 `contres` prouvés par l'effet : `revele` pour caché, immergé, fouisseur, `multTrait` pour volant. E6 2 capacités, seuils décroissants, ni furtif ni désactivation en sous-map 1. E7 mécanique obligatoire en difficulté Cauchemar, quel que soit le rang. E8 `seuils` et `periodeS` cohérents avec `quand`, un seul effet en `periode` par fiche.
- **F, géométrie** : F1 points et `departJoueurs` dans la grille, pas de segment nul, largeur positive. F2 transit réel de 30 à 50 s, `multSeg` compris par `Noyau/Chemin`, sans Turbine. F3 240 cellules posables. F4 zones dans la grille, `nbCol` et `nbLig` au moins 1, aucune cellule de chemin dans une zone. F5 coulées sur zones de type `lave`, `vaguesActives < periodeVagues`. F6 indices de `courant`.
- **G, vagues** : G1 tranches de 1 à N sans trou, sans tranche vide, poids positifs. G2 mobs du bon monde, tranches et vagues spéciales, mini-boss le plus lourd du pool. G3 nombre de traits, difficulté non décroissante. G4 chaque trait dominant a un mob. G5 vagues du tutoriel sans trait. G6 part d'essaim. G7 loi cohérente. G8 pic face à 200 ennemis (alerte). G9 densité face au rayon de Zone (alerte). G10 vague spéciale : somme des `n` = corps de la vague, jamais sur un multiple de 10. G11 chaque mob d'un monde apparaît dans au moins un pool, une vague spéciale ou un `invoque`.
- **H, monétisation** : H1 fiches conformes à `achatTour`. H2 un asset par fiche et par environnement : le reçu désigne un seul accord. H3 ids de production complets dès que l'univers est déclaré. H4 les 3 passes et la vitesse ×3. H5 cosmétiques reliés, à l'étape 14. Les prix Robux ne sont jamais contrôlés (MON-14).
- **I, decks** : I1 5 gabarits distincts, 1 Légendaire maximum, une tour ≤ cash de départ. I2 générique sans tour Contre ni détection, ni au N0 ni en perk : erreur, car ECO-3 n'a trouvé aucune famille valide sur deux bots avec une détection. I3 `deckContre` couvre les traits de la map.
- **J, couche Roblox** : J1 22 intentions, chacune avec son schéma. J2 charge non fiable ≤ 900 octets. J3 autosave < TTL du verrou < attente de chargement (MON-5).

Hors `Validation`, dans `tools/tests/` : `purete.luau` refuse dans `Noyau/` tout identifiant interdit, tout `require` hors du dossier, `pairs`, `next` et tout `for ... in` non suivi de `ipairs(`, sauf dans `Stats.clesTriees` ; `ReplicatedStorage/Modeles3D` vide. En Studio : `ControleMap`, `ControleManifeste`.

## 8. Ajouter du contenu

**Une tour** : une entrée `Tours/<Monde>`, `supplementaire = true` si le gabarit existe déjà dans ce monde ; une fiche dans `Gabarits` si le comportement est neuf ; 4 clés de `Textes` ; 2 lignes de `Modeles.manifeste` et 2 modèles après l'étape 6, 3 pour un Invocateur ; une icône d'`Atlas`, clé = id de tour ; `IdsPublies` à la publication ; une fiche produit si `achatTour = "produits"`.

**Un gabarit** : une ligne de `GabaritId`, un accord de l'utilisateur si le contrat des 19 change. En `extension`, un gabarit dont les tours sont toutes supplémentaires passe B4 et B5 : c'est la voie d'un prix ou d'une rareté propres, `cout` et `rarete` ne se surchargeant pas par tour.

**Une map** : un fichier, une ligne dans `SousMaps/init.luau` (Lune et Studio n'ont pas de listage commun), une entrée `Boss`, ses textes, un décor. Le banc passe les trois en `extension` avec 0 erreur. En `lancement`, une 20e tour est refusée : le cahier fixe 19.

**Un verbe** : le coût dépend de sa classe.

| Classe | Ce qu'elle touche |
|---|---|
| Statut | `Types`, catalogue, `Effets`, tests |
| Mouvement | La ligne au-dessus, plus `Ennemi`, `Mouvement`, `Protocole`, client |
| Économie | Statut, plus `RaisonCash`, `Economie`, compte de `p` (MON-8) |
| Géométrie | Statut, plus `Chemin`, `Partie`, `Protocole`, client, décor |

Quatre extensions chiffrées sur copie, 11 lignes de types et 4 de `Validation`, 0 erreur. Rien n'est ajouté avant une demande réelle.

| Verbe | Classe | Valeurs | Points durs |
|---|---|---|---|
| `attire` | Mouvement | `vitesse, duree`, boss exclus, sans facteur | u16 d'abscisse dans STATUT ; `s` peut décroître, donc Piège armé sur le `s` maximal atteint |
| `partPrime` | Économie | `pct`, en `mortAPortee`, 13e déclencheur | `RaisonCash` de plus, compté dans `cashRecu` ; `JoueurPartie.resteCash`, car `floor(5 % × prime)` vaut 0 sous 20 $ ; à trancher : assiette et part coop |
| `ressuscite` | Statut | `n, pctPV, maxVivants` | `Etat.dernieresMorts` en anneau, rempli à la phase 13, sans prime ; le moins cher, `Apparition.s0` et INVOQUE existent |
| `inverseChemin` | Géométrie | `vague, preavisVagues`, sur le modèle de `coulee` | `Etat.cheminInverse`, échantillons inverses précalculés ; G7 le refuse avec une loi `minuteur`, des ennemis vivant au basculement |

## 9. Essais réalisés

- `Types.luau` et `Exemples.luau` : StyLua, Selene, luau-lsp `--platform=standard` en `--!strict`, 0 erreur. 6 fautes injectées dans une copie (rareté hors union, nombre en chaîne, verbe inconnu, champ absent, loi incomplète, rang en chaîne) : 6 refus.
- `Exemples.luau` chargé sous Lune, contrôles rejoués dessus : ids, `ParNiveau`, $/DPS, `contres` prouvés, seuils, 302 cellules posables, chemin de 308 studs, transit réel de 30,3 s, courants compris, sur 41,6 % du chemin, tranches, vagues spéciales.
- Banc complet, `tools/banc/lancer.luau`, qui lit `Noyau/Types` sans copie depuis l'étape 3, contrôles de §7 écrits : 19 gabarits, 27 fiches, 57 tours, 24 mobs, 12 boss, 12 sous-maps. 0 erreur, 0 alerte, 108 mutations sur 108 refusées, luau-lsp strict 0 erreur. Passe aussi avec 4 bons, 12 bons, 51 produits et 51 passes, et en `extension` avec une 20e tour, un 20e gabarit et une 13e map. Géométrie du banc abstraite : la spirale réelle d'Horizon, 316,8 studs, donne 26,0 s et sera refusée par F2 tant que l'étape 6a n'aura pas recalé le rayon de LAC-18 ou porté le chemin à environ 370 studs, au-delà des 340 de LAC-30.
- Erreurs volontaires de la critique rejouées sur ce banc : combinaisons d'effets 24 refusées sur 25, bornes 24 sur 24, gabarits 21 sur 21, ID inexistants 35 sur 39, unicité 4 sur 6. Le reste est sans objet : icône, décor, portail, ciel, contrôlés à partir de l'étape 7 ; boss en `periode` et `maxParJoueur` générique, désormais pris en charge ; `gelCinematiqueS`, supprimé.
- $/DPS minimum, plancher 35 : Légendaire 36,7, Rapide 37,9, Starter et Zone 41,3, Chaîne 45,1, Lourde et Anti-air 45,9, Sniper 64,3. Avec plafond d'écart : 35,3, 35,1, 35,9.
- Le mode strict ne refuse pas un champ en trop hors union (`varainte` passe avec les deux solveurs). Sur `Effet`, une union, le résultat dépend du solveur : le solveur par défaut refuse `rayonn` dans `valeurs`, V2 l'accepte et refuse à l'inverse `bouclierr` dans `contres`. Chacun attrape 22 cas sur 31, pas tout à fait les mêmes. A3, E2 et D1 restent obligatoires quel que soit le solveur, avec des champs obligatoires partout où c'est possible.
- Le solveur par défaut ne propage pas le type attendu à travers un indexeur d'union de littéraux, ni dans un tableau de littéraux à l'intérieur d'une union. `Config` emploie donc des clés `string`, et les listes de traits dans les effets sont des `string`, contrôlées par `Validation`.
