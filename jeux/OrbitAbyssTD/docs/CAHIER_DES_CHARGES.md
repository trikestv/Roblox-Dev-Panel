# Prompt — OrbitAbyssTD (tower defense Roblox, 3 mondes, 12 maps)

Tu développes un tower defense Roblox complet nommé **OrbitAbyssTD** depuis mon Roblox Dev Panel. Si le jeu n'existe pas encore, lance `/nouveau-jeu OrbitAbyssTD`.

## 0. Règles permanentes (à écrire en tête du CLAUDE.md du jeu)

1. **Graphify obligatoire** : après CHAQUE mise à jour (feature, fix, asset, ré-équilibrage), lance `/graphify` sur le dossier du jeu et vérifie que `graphify-out/` (HTML + JSON + rapport) est régénéré. Une tâche n'est jamais "terminée" tant que graphify n'a pas tourné. Ajoute à chaque maj une ligne `graphify: OK <date> <résumé>` dans `CHANGELOG.md`.
2. Avant de finir une tâche : `stylua src` puis `selene src`, zéro erreur, zéro warning.
3. Luau `--!strict` dans tous les scripts.
4. Serveur autoritaire : le client n'envoie que des intentions (placer, améliorer, vendre, cibler) ; le serveur valide argent, position, cooldowns, rate limit.
5. Après chaque système : playtest via le MCP Roblox Studio, lis la console, fais une capture, corrige avant de passer à la suite.
6. Toutes les stats (tours, ennemis, vagues, maps, difficultés) sont dans des modules de config data-driven, jamais en dur dans la logique. Ajouter une tour ou une map = ajouter une entrée de config.

## 1. Outils disponibles (vus dans mon panel)

- **MCP Roblox Studio** (`run_code`, `insert_model`, `start_stop_play`, `run_script_in_play_mode`, `get_console_output`, `get_studio_mode`). Le panel affiche « échec de connexion » : diagnostique et répare la connexion (Studio ouvert, plugin MCP actif) avant toute autre étape.
- **MCP Blender** : « non configuré ». Configure-le ou donne-moi les étapes exactes ; il sert aux modèles 3D des tours, ennemis, boss et décors (export FBX → import Studio).
- **Rokit 1.2.0** (toolchain), **StyLua 2.6.0**, **Selene 0.32.0**, Rojo via Rokit.
- Skills Roblox si disponibles : `roblox-architecture`, `roblox-security`, `roblox-datastores`, `roblox-ui`, `roblox-performance`, `roblox-testing`, `luau-strict-typing`, `new-system`, `review`. Charge le skill pertinent avant chaque système.
- Les boutons du panel (UI, VFX, Animation, Modèle 3D, Système) correspondent à ce découpage : garde-le dans l'arborescence et les commits.

## 2. Concept et progression

3 mondes : **Espace** → **Terre** → **Eau**. Chaque monde contient **4 sous-maps** de difficulté croissante, chacune avec son chemin, ses mobs et son boss.

- Dans un monde, la sous-map N+1 se débloque en battant la sous-map N.
- Le monde suivant se débloque en battant la 4e sous-map du monde courant.
- **Progression méta isolée par monde** : monnaie propre (Éclats / Ferraille / Perles), tours débloquées, niveau joueur, quêtes. Débloquer un monde = repartir de 0 sur ce monde (seule sa tour starter est offerte).
- On peut revenir à tout monde/sous-map déjà débloqué : progression intacte, et on peut y farmer sa monnaie.
- DataStore : `worlds = { space = {...}, earth = {...}, water = {...} }`, schéma versionné + migration, session lock, autosave 60 s, `BindToClose`.
- Lobby hub avec 3 portails (vortex violet, arche de canyon, bulle d'eau) ; chaque portail ouvre un sélecteur de sous-map ; un élément verrouillé affiche sa condition.
- **Coop 1 à 4 joueurs** : cash de partie individuel, vies partagées (100), chaque joueur amène son propre deck.

### Decks
- Deck de **5 tours** par monde, max 1 légendaire par deck. On ne peut équiper que les tours du monde où l'on joue.
- Écran "Deck" : collection, filtres par rôle/rareté, fiche de stats (DPS, $/DPS, portée, contres), 3 decks sauvegardables par monde.
- **Déblocage des tours (par monde)** :
  1. Au départ du monde, le joueur n'a **qu'une seule tour** : la Starter (Drone Laser / Soldat / Harponneur).
  2. Après avoir battu la **sous-map 1**, la tour Rapide (Gatling Orbitale / Mitrailleuse / Tourelle à Bulles) apparaît **gratuite dans la boutique** (bouton "Récupérer", notification + flèche vers la boutique).
  3. Toutes les autres tours s'achètent en boutique, au choix avec les **pièces du monde** gagnées en jouant (Éclats / Ferraille / Perles), ou en **Robux** via Developer Products.
- Prix boutique : Commune 1 000 pièces ou 49 R$ ; Rare 2 500 ou 149 R$ ; Épique 6 000 ou 349 R$ ; Légendaire 15 000 ou 799 R$. Pas de gacha, achat direct.
- Gains de pièces par partie : `30 + 6 × vagues survécues`, × la récompense de la difficulté (section 4.4), +50 % en cas de victoire (victoire = 225 / 432 / 788 / 1 620 pièces en Facile / Normal / Difficile / Cauchemar). Cible (victoires) : une Commune en 5 parties Facile, une Rare en 6 parties Normal, une Épique en 8 parties Difficile, une Légendaire en 10 parties Cauchemar. Collection complète d'un monde : 75 000 pièces.
- **Game pass « Revenus ×2 » (800 R$)** : double les pièces gagnées en fin de partie, dans les 3 mondes, de façon permanente. Il ne touche pas au cash $ en partie (sinon l'équilibrage des vagues et la coop seraient faussés). Vérification via `MarketplaceService:UserOwnsGamePassId` côté serveur au join, mise en cache, et `PromptGamePassPurchaseFinished` pour l'activer sans rejoin. Afficher « ×2 » à côté des gains sur l'écran de fin de partie, et proposer le pass sur cet écran aux joueurs qui ne l'ont pas.
- Achats Robux : `ProcessReceipt` idempotent (receipt enregistré dans le DataStore avant d'accorder la tour), jamais de déblocage côté client, remboursement impossible à exploiter (`roblox-security`, `roblox-datastores`).

## 3. Direction artistique (validée : low-poly néon)

Style : **low-poly stylisé + accents néon émissifs**, silhouettes lisibles de loin, une couleur signature par monde. Lighting `Future`, `Atmosphere`, `Bloom` léger, `ColorCorrection` propre à chaque sous-map, appliqués au chargement.

| Monde | Palette | Ambiance | Chemin |
|---|---|---|---|
| Espace | #0B0B1E, #7B5CFF, #29E3FF | astéroïdes facettés, nébuleuse en skybox, planète géante | rail lumineux cyan |
| Terre | #E8A33D, #5C8A3A, #8B5A3C | canyon golden hour, ruines anguleuses envahies de végétation | route fissurée |
| Eau | #04293A, #00F5C8, #FF5FA2 | coraux bioluminescents, épaves, god rays, particules | tranchée de sable |

- Chaque sous-map a une variante d'ambiance (heure, couleur d'accent, brouillard) pour qu'on la reconnaisse en une seconde.
- UI (`roblox-ui`) : cartes de tours bordées de la couleur de rareté (gris / bleu / violet / or), titres en `FredokaOne`, chiffres en `GothamBold`, boutons ≥ 44 px pour mobile.
- Code couleur ennemis : normal blanc, rapide jaune, blindé gris métal, caché violet translucide, volant contour cyan, boss rouge + barre de vie en haut d'écran avec son nom.
- Feedback : dégâts flottants, hit flash, screen shake léger sur boss, cinématique d'entrée de boss (3 s), son et VFX distincts par tour.

## 4. Équilibrage

Conventions : **Cooldown** = secondes entre deux tirs. **DPS** = dégâts / cooldown. **Efficacité** = coût total investi / DPS.

Économie de partie : cash de départ 600 $ ; bonus de fin de vague `100 + 25 × vague` ; prime de kill `ceil(PV max / 5)` ; revente à 40 % du total investi ; 20 tours posées max par joueur.

### 4.1 Gabarits de rôles (niveau 0, échelle Monde 1)

Chaque tour dérive d'un gabarit. Une tour peut s'écarter de ±15 % sur une stat seulement si elle perd autant ailleurs (ex. +15 % dégâts → −15 % portée).

| Gabarit | Coût | Dégâts | Cooldown | Portée | DPS | $/DPS | Règle |
|---|---|---|---|---|---|---|---|
| Starter | 300 | 4 | 0,6 s | 14 | 6,7 | 45 | polyvalente, faible partout |
| Rapide | 550 | 2 | 0,15 s | 11 | 13,3 | 41 | très faible contre armure |
| Sniper | 700 | 30 | 3,0 s | 35 | 10 | 70 | perce 3 ou détection, cible "le plus fort" |
| Zone | 900 | 12 | 1,8 s | 16 | 6,7/cible | ~45 sur 3 cibles | rayon 6 |
| Lourde | 1 200 | 60 | 2,5 s | 18 | 24 | 50 | ignore 50 % de l'armure |
| Anti-air | 600 | 6 | 0,5 s | 18 | 12 | 50 | ×2 dégâts sur volants |
| DoT | 750 | 2 + 3/s × 4 s | 1,5 s | 13 | ~9 | ~80 mono | DoT ignore armure et bouclier, cumulable sur plusieurs cibles |
| Contrôle | 650 | 1 | 1,0 s | 12 | — | — | ralentit 35 % pendant 2 s, non cumulable |
| Étourdissement | 850 | 5 | 4,0 s | 12 | — | — | étourdit 0,8 s, boss immunisés 3 s ensuite |
| Support | 1 000 | 0 | — | 12 | — | — | +15 % cadence aux tours dans le rayon, 1 buff max par tour |
| Invocateur | 1 100 | — | 10 s | — | ~12 équiv. | ~90 | unité de 40 PV qui marche à contre-sens et bloque |
| Ferme | 800 | — | — | — | — | — | +150 $ à chaque fin de vague |
| Banque | 1 000 | — | — | — | — | — | intérêts : +4 % du cash détenu en fin de vague, plafond 200 $ ; récompense l'épargne |
| Piège | 400 | 40 au contact | — | sur le chemin | — | — | 3 charges, rechargées à chaque vague, max 5 posés |
| Chaîne | 800 | 8 | 1,2 s | 13 | 6,7 mono, ~16 sur 3 | ~50 effectif | arc qui rebondit sur 3 cibles, −20 % par rebond |
| Débuff | 950 | 0 | — | 12 | — | — | ennemis dans le rayon subissent +15 % de dégâts (boss +8 %), non cumulable |
| Légendaire | 4 000 | 150 | 1,5 s | 25 | 100 | 40 | 1 par joueur, capacité active (cooldown 45 s) |

**Améliorations : 5 niveaux minimum pour toutes les tours (niv 0 → niv 5), règle commune** :
- Coût de chaque amélioration = coût de base × 0,8 / 1,5 / 2,5 / 4,0 / 7,0 (coût total cumulé × 1,8 / 3,3 / 5,8 / 9,8 / 16,8).
- DPS cumulé = DPS de base × 1,7 / 3,0 / 5,4 / 9,3 / 18,3. L'efficacité reste à +6 / +10 / +7 / +5 % du niveau 0, et le niveau 5 est ~8 % plus rentable (récompense l'investissement).
- Portée +10 % aux niveaux 2 et 4 ; perk unique au niveau 3 (détection, perce +2, rayon +2…) ; niveau 5 = forme ultime (nouveau modèle, nouvel effet visuel, capacité bonus).
- Contrôle / Étourdissement / Débuff / Support : chaque niveau augmente l'effet (ralentissement 35 → 55 %, étourdissement 0,8 → 1,6 s, débuff 15 → 30 %, buff cadence 15 → 30 %).
- Ferme : +150 / 300 / 500 / 750 / 1 100 / 1 600 $ par vague (rentabilisée en 4 à 11 vagues selon le niveau).
- Banque : taux 4 / 5 / 6 / 7 / 8 / 10 %, plafond 200 / 350 / 550 / 800 / 1 100 / 1 500 $.
- Ferme + Banque : max 6 au total par joueur, dont 2 Banques.
- Piège : dégâts 40 → 400, charges 3 → 6.

### 4.2 Roster : 19 tours par monde (57 au total)

17 tours = une par gabarit (Légendaire compris) + 2 tours "contre" propres à la mécanique du monde. Monde 2 : dégâts ×2,2 ; Monde 3 : dégâts ×4,5 (les PV ennemis suivent le même facteur, la difficulté vient des mécaniques). Coûts identiques partout.

| Gabarit | Espace | Terre | Eau |
|---|---|---|---|
| Starter | Drone Laser | Soldat | Harponneur |
| Rapide | Gatling Orbitale | Mitrailleuse | Tourelle à Bulles |
| Sniper | Railgun | Sniper d'Élite | Torpilleur (sonar) |
| Zone | Lance-Nova | Mortier | Charge de Profondeur (sonar) |
| Lourde | Canon Plasma | Obusier | Canon à Pression |
| Anti-air | Intercepteur | DCA | Lance-Geyser |
| DoT | Rayon Ionique | Lance-Flammes | Anémone Toxique |
| Contrôle | Puits Gravitationnel | Cryo-Canon | Tourbillon |
| Étourdissement | Pulsar EMP | Tesla | Méduse |
| Support | Relais Quantique | Commandant | Chant de Baleine |
| Invocateur | Hangar à Drones | Caserne | Banc de Dauphins |
| Ferme | Ferme Hydroponique | Ferme | Ferme à Algues |
| Banque | Banque Galactique | Banque du Village | Coffre au Trésor |
| Piège | Mine Spatiale | Mine Terrestre | Mine Marine |
| Chaîne | Arc Tachyon | Bobine Électrique | Corail Électrique |
| Débuff | Marqueur Laser | Tambour de Guerre | Encre Corrosive |
| Contre 1 | Brouilleur (casse les boucliers) | Perce-Blindage (−5 armure par coup, 5 s) | Sonar (révèle les immergés en zone) |
| Contre 2 | Radar (détection de zone) | Foreuse (frappe les fouisseurs) | Turbine (annule les courants dans son rayon) |
| Légendaire | Supernova | Titan Mécha | Kraken Allié |

Rareté : Starter/Rapide/Contrôle/Ferme/Piège = Commune ; Sniper/Zone/Anti-air/Contre 1/Banque/Chaîne = Rare ; Lourde/DoT/Étourdissement/Invocateur/Contre 2/Support/Débuff = Épique ; Légendaire = Légendaire.

### 4.3 Ennemis (traits = contres)

`PV(v) = PVbase × multDifficulté × 1,11^(v−1)` ; ennemis par vague `6 + v`. Le boss a PV ×6 sur les PV déjà mis à l'échelle et apparaît à la dernière vague (mini-boss toutes les 10 vagues).

| Trait | Contré par |
|---|---|
| Rapide | Contrôle, Étourdissement |
| Blindé (armure plate) | Lourde, Sniper, DoT, Contre armure |
| Bouclier (−50 % dégâts de zone) | Mono-cible, DoT, Brouilleur |
| Caché | Détection (Sniper, Radar, perks niv 3) |
| Volant | Anti-air (les tours sol font −50 %) |
| Régénération (2 %/s) | Burst (Lourde, Légendaire) |
| Essaim (×3 nombre, PV ÷4) | Zone, DoT |
| Immergé / fouisseur (invulnérable 2 s toutes les 6 s) | Sonar, Foreuse |

Chaque monde a 8 mobs + 4 boss. Espace : Météorite, Comète (rapide), Croiseur (bouclier), Drone Furtif (caché), Essaim de Débris (essaim), Chasseur Stellaire (volant), Vaisseau-Mère Organique (régénération), Sentinelle (bouclier + blindé). Terre : Pillard, Coureur, Rhino Blindé, Rôdeur (caché), Nuée de Scarabées, Vautour, Troll (régénération), Ver Fouisseur. Eau : Poisson-Lanterne, Barracuda (rapide), Tortue Cuirassée, Seiche (caché), Banc de Piranhas, Raie Volante (volant), Hydre (régénération), Anguille Plongeuse (immergé).

### 4.4 Sous-maps et difficultés

| Sous-map | Vagues | PV × | Vitesse × | Récompense × | Traits dominants |
|---|---|---|---|---|---|
| 1 Facile | 20 | 1,0 | 1,0 | 1 | aucun ou 1 trait |
| 2 Normal | 25 | 1,5 | 1,05 | 1,6 | 2 traits |
| 3 Difficile | 30 | 2,3 | 1,1 | 2,5 | 3 traits |
| 4 Cauchemar | 40 | 3,5 | 1,15 | 4 | 4 traits + mécanique de map |

| Monde | 1 Facile | 2 Normal | 3 Difficile | 4 Cauchemar |
|---|---|---|---|---|
| Espace | Station Orbitale — boss Foreuse Spatiale | Ceinture d'Astéroïdes — Ver des Astéroïdes | Nébuleuse Pourpre (furtifs) — Spectre Nébulaire | Horizon du Trou Noir (le chemin se courbe, ennemis accélèrent près du centre) — Mangeur d'Étoiles |
| Terre | Prairie — Golem de Pierre | Canyon — Scorpion Géant | Ville en Ruines (blindés) — Tank Rouillé | Volcan (coulées de lave qui bloquent des emplacements) — Titan de Magma |
| Eau | Lagon — Crabe Titan | Récif Corallien — Requin Cuirassé | Épave (immergés) — Kraken Fantôme | Fosse Abyssale (courants + obscurité, portée −20 % sans Sonar) — Léviathan |

Chaque boss a 2 capacités propres (ex. invoque des mobs, désactive une tour 5 s, gagne un bouclier à 50 % PV, accélère).

### 4.5 Validation obligatoire (simulateur)

Écris un simulateur hors Studio (`tools/balance_sim` en Luau via Lune ajouté par Rokit, ou Python) qui joue chaque sous-map avec 6 decks de test (générique, mono-cible, zone, contrôle + lourde, greedy économie, contre adapté à la map) et génère `balance/report.md` :
- Facile : le deck générique gagne en gardant ≥ 80 vies.
- Normal : le générique gagne avec 30–80 vies.
- Difficile : le générique perd entre 70 et 90 % des vagues ; au moins **3 decks différents** gagnent.
- Cauchemar : seuls les decks qui contrent les traits de la map gagnent ; le générique perd avant 60 % des vagues.
- Greedy (4+ économies avant la vague 8) perd avant la vague 12 en Normal et plus.
- Diversité : aucune tour présente dans plus de 60 % des decks gagnants ; aucune tour sous 35 $/DPS à aucun niveau.
- Progression gratuite : la sous-map 1 de chaque monde est gagnable avec **la Starter seule** ; la sous-map 2 avec Starter + Rapide ; chaque sous-map suivante avec les tours achetables grâce aux pièces des sous-maps précédentes (simule le grind attendu et vérifie qu'il reste sous 15 parties par sous-map).
Si un critère échoue, ajuste les configs, relance la sim, documente chaque changement dans le rapport.

## 5. Ordre de travail

Chaque étape se termine par : playtest Studio + capture, `stylua` + `selene`, **`/graphify`**, ligne dans `CHANGELOG.md`, résumé en 3 lignes.

1. Setup : réparer le MCP Studio, configurer Blender MCP, structure Rojo (`roblox-architecture`), CLAUDE.md avec les règles de la section 0.
2. Présente-moi l'arborescence des fichiers et le schéma des configs, attends mon OK.
3. Chemin + spawner de vagues + ennemis et traits (Espace, sous-map 1), avec object pooling.
4. Placement (grille, zones interdites), ciblage (premier / dernier / plus fort / plus proche), améliorations, revente, gabarits de tours.
5. Économie + HUD (cash, vies, vague, deck de 5, panneau d'amélioration, vitesse ×2).
6. Simulateur d'équilibrage + ajustements.
7. DA Espace : 4 sous-maps, lighting, modèles (Blender MCP), VFX de tirs, sons, 4 boss.
8. Lobby, portails, sélecteur de sous-maps, boutique, écran Deck, DataStore par monde.
9. Coop 1–4 joueurs (matchmaking par sous-map, vies partagées).
10. Terre puis Eau : réutilise les systèmes, ajoute seulement données, modèles et mécaniques (armure, fouisseurs, immersion, courants).
11. Polish : tutoriel sur Station Orbitale vagues 1–3, mobile, perf (`roblox-performance`, 200 ennemis max à l'écran, pas de connexions qui fuient).
12. `review` complet + `/graphify` final.

Monétisation : game pass Revenus ×2 (800 R$), tours achetables en Robux (raccourci, toutes restent obtenables en jouant), cosmétiques (skins de tours, effets de tir) et confort (vitesse ×3, emplacements de deck en plus). Aucune tour exclusive Robux, aucune amélioration de stats payante.
