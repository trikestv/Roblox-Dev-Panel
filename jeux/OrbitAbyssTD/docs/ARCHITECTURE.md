# OrbitAbyssTD : architecture

Conception de l'étape 2, validée par l'utilisateur le 2026-11-01. Le cahier (`docs/CAHIER_DES_CHARGES.md`) fait foi ; ses écarts et les questions ouvertes sont dans `docs/DECISIONS.md`, le schéma des données dans `docs/SCHEMA_CONFIGS.md`, les types réels dans `ReplicatedStorage/Noyau/Types.luau`.

Repères : `l.N` = ligne du cahier ; `Q1` à `Q14` = questions de `DECISIONS.md` ; `ECO-`, `LAC-`, `MON-`, `CON-`, `CONX-`, `OUB-` = constats d'audit, verdict du sceptique appliqué : index dans `docs/audit/audit_index.md`, détail par id dans `docs/audit/audit.json`, faits vérifiés dans Studio, qui priment, dans `docs/audit/CORRECTIONS.md`.

## 1. Décisions structurantes

| Décision | Conséquence |
|---|---|
| Noyau pur et déterministe dans `ReplicatedStorage/Noyau` | Aucun `game`, `script`, `task`, `Instance`, `Vector3`, `Enum`, `tick`. Horloge et RNG injectés. Même code sur le serveur et sous Lune |
| Ennemis en tableaux côté serveur, sans Instance | Le serveur diffuse spawn et changements d'état, le client calcule la pose et rend avec un pool, sans Humanoid. Pas de Parallel Luau au départ |
| Horloge simulée | ×2 et ×3 = plus de pas, jamais de cooldown divisés (LAC-21, MON-10) |
| Une place, deux modes | Partie si `game.PrivateServerId ~= "" and game.PrivateServerOwnerId == 0`, téléportation par `TeleportOptions.ReservedServerId = GUID`, mode forçable en Studio. Repli sur 2 places si le spike de l'étape 1b échoue (LAC-24, CON-13) |
| Prime sur le PV sans facteur | `prime = ceil(pvSansFacteur / 5)`, économie identique dans les 3 mondes (ECO-1, LAC-02) |
| Échelle Monde 1 partout | Dégâts, PV, armure, DoT, PV d'invoqué, dégâts de piège, -5 armure : ×facteur de monde à l'affichage. Monétaire : jamais (§4.1) |
| Reçu Robux atomique | Contenu acheté et `PurchaseId` dans le même document, par le même `UpdateAsync`, avant `PurchaseGranted`. `ProcessReceipt` branché dans les deux modes, avant tout yield (MON-1, MON-4) |
| Géométrie en données | Chemin, grille, zones en Luau ; décor référencé par nom de Model (LAC-30, CON-11) |
| Langage d'effets déclaratif | Perks, ultimes, capacités, mécaniques : données, jamais de code par tour (CON-7). 23 verbes |
| Assets maîtres dans `ServerStorage` | Hors Script Sync, dans le `.rbxlx`, copiés au chargement pour le monde joué (CONX-1). Parts par code jusqu'à l'étape 6, FBX par lots ensuite |
| Découpage par bouton du panel | UI, VFX, Animation, Modèle 3D, Système : dossiers de `Client/`, messages de commit |

## 2. Arborescence

`[n]` = étape du plan (§12) qui crée le fichier. Sans suffixe = `.luau`. `X/ init` = module avec enfants. Chaque ligne donne la raison d'être du fichier ; un fichier sans besoin du cahier ou d'un constat retenu n'y figure pas.

```text
jeux/OrbitAbyssTD/
  CLAUDE.md                     règles du jeu, écarts E2, E4 et E27 compris, et §8.2 sur Clone
  NOTES.md                      mémoire du jeu, exigée par le panel
  CHANGELOG.md                  règle 1 : une entrée par mise à jour, avec sa ligne graphify
  OrbitAbyssTD.rbxlx            seule copie de ServerStorage.Assets et des réglages de place
  default.project.json          sourcemap Rojo pour luau-lsp, jamais de rojo serve
  .gitattributes                *.luau eol=lf, sinon StyLua voit tous les fichiers en écart
  .luaurc [3]                   alias game="./" : @game/... résolu sous Lune et par luau-lsp ; un "." nu, Lune le lit depuis le cwd
  .graphifyignore               assets/, balance/, docs/, tools/banc/, NOTES.md, CHANGELOG.md, CLAUDE.md (CON-21)
  docs/
    CAHIER_DES_CHARGES.md       la demande, non modifiée
    ARCHITECTURE.md             ce document
    SCHEMA_CONFIGS.md           modules de config, types, Validation
    DECISIONS.md                questions, écarts, valeurs par défaut
    audit/                      audit_index.md, audit.json (125 constats, cartes), CORRECTIONS.md (faits Studio) : résout les ids cités
  balance/report.md [6b]        rapport exigé par l.165, avec les lectures des critères
  assets/                       hors Script Sync
    recettes/ [7]               briques.py et une recette déclarative par lot, au-dessus du Constructeur (CON-3)
    lots/<Monde><Famille>/ [7, 10]  1 FBX par modèle, pour la file d'import (CON-2)
    atlas/ [7]                  rendus Blender d'icônes (CON-20)
    sons/ [7]                   WAV de synthèse, seulement si le Creator Store ne suffit pas (CON-4)
  tools/                        hors Script Sync
    banc/                       archive de l'étape 2, hors jeu : Config (57 tours, 12 sous-maps), Validation, Stats, lancer.luau,
                                proto/ (moteur, rng, bench de §4.10). Lit Noyau/Types, sans copie. Ses valeurs sont figées :
                                à l'étape 3, jeu de données complet de tests/config/banc, jusqu'à la config en lancement (6a)
    valider_config.luau [3]     lune run : Validation, code de sortie 1 si erreur
    balance_sim/ [6b]           lancer.luau (entrée), Bot.luau, Criteres.luau, Rapport.luau
    tests/ [3]                  lancer.luau, Aide, purete.luau (identifiants interdits dans Noyau/ et Config/, boucles dans
                                Noyau/) ; config/ (Exemples, retiré à 6a, Mutations, banc, reelle, negatif, cas_difficiles),
                                noyau/, protocole/ (aller_retour, charge, traduction), serveur/ (Valider, Seau, Mode, rejeu,
                                coquille : Main sur de faux services ; Recompenses, Migrations, Recus, Session),
                                client/ (horloge, intentions, silhouettes, miroir : le vrai Miroir sur les paquets de la vraie
                                Diffusion ; coquille : Main.local et toute la chaîne, Parts de @lune/roblox)
    studio/                     scripts passés à execute_luau : Stress [4] (porte 1), ControleMap (map contre config),
                                ControleManifeste (lots importés), BancEcoute (CON-4) [7]
  ServerScriptService/
    Main.server.luau [3]        existe, réécrit : ordre de démarrage unique (§8.1), seul script serveur
    Systemes/
      Mode [3]                  hub ou partie, publié par workspace:SetAttribute("Mode")
      Environnement [3]         GameId vers préfixe de store, IDs, adaptateurs réels ou bouchons (OUB-4)
      Diffusion [3]             seul créateur des remotes S→C, lots, snapshot
      DebugStudio [3]           BindableFunction : sauter vague, cash, lire l'état, avancer, rejouer une graine (CON-12), Studio seulement
      ChargeurMonde [7]         copie par tranches ServerStorage vers AssetsPartie et Workspace (CONX-1)
      Ambiance [7]              Lighting de la sous-map au chargement (l.48, LAC-44)
      Intentions/ [3]           init : seul OnServerEvent. Valider, Seau : purs, testés sous Lune (MON-11)
      Partie/ [3]               init : boucle Heartbeat, journal vers Diffusion
        Fin [5]                 récompense, écriture du profil, message gain
        Arrivee [9b]            roster, profils, retour au hub des absents et des intrus
        Tutoriel [11]           étapes, tenirPhase, drapeau Profil.tutoriel (LAC-40)
      Profil/ [8a]              init : façade. Session : verrou, pur, Store injecté. Schema : défauts, vue client.
                                Migrations : v vers fonction pure. StoreRoblox, StoreMemoire : adaptateurs.
      Recus/ [8c]               init : enveloppe ProcessReceipt, sans require de Config ni de Profil (§8.1). Appliquer : pur, applique Accord
      Passes [8c]               possession, achat en session, complément d'écran de fin (MON-13), invite de pass en partie
      Boutique [8b]             pièces, Récupérer ; [8c] bons, invites
      Decks [8b]                sauver, choisir, valider (LAC-38)
      Matchmaking/ [9b]         init : boucle. File : groupes, pur. MemoireRoblox, MemoireLocale, Teleport, TeleportBouchon
  ReplicatedStorage/
    Kit/                        copie de kit/ ; UI/Grille (rareté, désactivé) [8b], Modele3D/Preparer (néon) [7]
    Protocole.luau [3]          pur : lots en buffer, aller-retour testé sous Lune
    Noyau/                      pur, ne requiert rien hors de ce dossier
      Types [3]                 tous les types, aucune valeur
      Partie [3]                creer, pousser, pas, vider, instantane, empreinte ; automate de vague
      Rng [3]                   xoshiro128** en bit32, flux par vague
      Stats [3]                 Config vers Resolue (fiches par niveau, en pas) ; $/DPS ; affichage ×f
      Vagues [3]                profil vers file d'apparition, loi ECO-17, boss, mini-boss
      Chemin [3]                échantillons, couverture, longueur, pose(s) ; partagé avec le client
      Mouvement [3]             vitesse(ennemi, masques, n), avancer, dephasage(graine, id) ; partagés avec le client
      Ennemis [3]               création, DoT, régénération, morts, seuils
      Degats [3]                formule sans état, ordre LAC-04
      Journal [3]               émission, seul requis par tous sans cycle
      Tours [4]                 pose, amélioration, vente, boucle de tir
      Ciblage [4]               peutToucher, 4 modes, sélecteurs
      Grille [4]                cellules, emprises, plafonds, lave, cellulesPosables
      Effets [4]                23 verbes, empilement, masques(toursVues, resolue) partagée avec le client, catalogue et valider
      Unites [4]                invoqués alliés, blocage
      Economie [5]              cash, primes, fin de vague, revente, compteurs
      Recompenses [5]           pièces de fin de partie, participation p
    Config/                     pur, gelé, aucun secret ; détail dans SCHEMA_CONFIGS.md
      init [3]                  assemble, gèle, copier ; ne valide rien au require
      Validation [3]            contrôles A à J, renvoie un Rapport
      Invariants [3]            contrat chiffré avec le cahier
      IdsPublies [8a]           journal des ids sauvegardés, utile dès qu'un profil existe
      Mondes, Raretes, Traits, Gabarits, Ameliorations, Difficultes [3]
      Regles, Economie, Coop [3], Recompenses [5], Progression [3]
      Tours/ init, Espace, Terre, Eau [3, 6a]
      Mobs/ init, Espace, Terre, Eau [3, 6a]
      Boss/ init, Espace, Terre, Eau [3, 6a]
      SousMaps/ init, puis 1 fichier par sous-map, map_<monde>_<nom> [3, 6a]
      Intentions, Reseau, Debug, Environnements [3], Camera [4], Qualite [5], Textes [5]
      DecksTest [6b], Persistance [8a], Hub [8b], Monetisation [8c], Matchmaking [9b]
      VFX, Sons [6a en bouchons, 7], Modeles, Atlas [7]
    Animations/<Boss> [7, 10]   poses en données pour Rigide (CON-6)
    Modeles3D/                  existe, vide à chaque commit : aperçu EditableMesh jetable, jamais livré (CON-2)
    Client/
      Systeme/                  [Système] ModePartie, Intentions (envoi), Miroir (état décodé), Horloge (tick estimé) [3] ;
                                Placement (écran vers cellule), Camera (orbitale, avatar, bascule) [4] ; Qualite (palier) [5] ; ModeHub [8b] ;
                                Prix (GetProductInfoAsync en cache, MON-14) [8c]
      UI/                       [UI] Theme [5] ; Composants/CarteTour [8b]
        Ecrans/                 partie : Chargement [3], PanneauTour [4], HUD, DegatsFlottants, FinDePartie [5],
                                BarreBoss, Cinematique [7], Tutoriel [11] ;
                                hub : HubHUD, Selecteur, Deck, Boutique, Reglages [8b], File [9b]
      VFX/ [7]                  [VFX] PoolTirs (familles de tir), Evenements (événement vers recette), Recettes (familles d'événement),
                                Statuts (teinte, émetteur partagé), Sons (pool de voix)
      Animation/                [Animation] BoucleEnnemis [3], BoucleTours [4] : seules boucles d'image ; Rigide (poses de boss) [7] ;
                                DecorHub (portails, Kit Procedural) [8b]
      Modele3D/                 [Modèle 3D] Visuels (nom vers modèle, skin), Silhouettes (Parts jusqu'à l'étape 6), PoolModeles [3] ;
                                Prechargement (deck et boss) [7]
  StarterPlayerScripts/
    Main.local.luau [3]         existe, réécrit : attend l'attribut Mode, lance ModeHub ou ModePartie
  StarterCharacterScripts/      existe, vide, non lié : le personnage garde le comportement Roblox par défaut
```

Dans le `.rbxlx` seulement : `ServerStorage.Assets/<Hub|Espace|Terre|Eau>/{Tours,Mobs,Boss,Decors}`.

Créés à l'exécution, jamais sur disque : `ReplicatedStorage.Remotes`, `ReplicatedStorage.AssetsPartie`, `ServerStorage.DebugPartie`.

`require` : `"./x"`, `"../x"`, `"@self/x"` dans le noyau et la config ; `"@game/ReplicatedStorage/..."` ailleurs, seule forme contrôlée par luau-lsp hors du noyau. `Kit/` garde ses `require(script...)`, non résolus par luau-lsp : la limite est notée dans `NOTES.md`.

## 3. Flux de données

### 3.1 Partie

```text
Client                    Serveur                                      Noyau pur
Placer(iDeck, cx, cz)  →  Intentions : seau, types, bornes     →  Partie.pousser(etat, joueur, idRequete, intention)
                          Heartbeat, 1 à 3 pas par 50 ms       →  Partie.pas(etat) : 14 phases (§4.3)
                          Partie.vider(etat) ← journal         ←  { Evenement }
Miroir ← Protocole ←      Diffusion : lots 10 Hz, 4 Hz, 1 Hz
BoucleEnnemis, BoucleTours, PoolTirs, Evenements, HUD
```

1. Le client envoie une intention : jamais un prix, un dégât, un `Vector3` ni un résultat.
2. `Systemes/Intentions` filtre débit, arité, types et bornes ; `Noyau/Partie` valide les règles et journalise `refus`.
3. `Systemes/Partie` avance l'horloge simulée, puis vide le journal vers `Diffusion`.
4. Le client applique les messages dans `Miroir`, rejoue la pose avec `Noyau/Mouvement` et `Noyau/Chemin`, et les boucles d'image rendent.

### 3.2 Fin de partie

`partieFin` arrive à `Partie/Fin`. Pour chaque joueur, `Recompenses.calculer` donne pièces, `p` et déblocage. `Gain.debloque` ouvre la sous-map suivante ; au rang `Progression.rangDeblocageMonde`, il ouvre aussi le monde d'ordre `Monde.ordre + 1` (l.27), jamais par un `rang == max`, qu'une 13e map déplacerait. Paiement, déblocage et effacement de `enCours` passent dans la même écriture, forcée avant l'écran. Le message `gain` part ensuite sur `Meta`. Sans fin normale, `enCours` survit et le chargement suivant le paie comme une défaite, une seule fois (MON-9).

### 3.3 Hub et achat en pièces

Intention `AcheterPieces` → `Intentions` (mode hub, seau) → `Boutique` : profil chargé, monde débloqué, tour non possédée, pièces suffisantes → mutation de la session, sauvegarde par la file de la clé → `delta` sur `Meta`.

### 3.4 Achat Robux

Séquence de §7.3 : le reçu entre dans le profil par le même `UpdateAsync` que le contenu, `PurchaseGranted` ne part qu'après preuve d'écriture, le client est notifié ensuite.

### 3.5 Lancement d'une partie

Hub : `EntrerFile` ou `JouerSolo` → validation du profil, du déblocage et du deck → roster `P_<guid>` en MemoryStore → `TeleportAsync` avec `ReservedServerId = guid`. Partie : lecture de `P_<PrivateServerId>`, revalidation complète, copie des assets, snapshot aux clients (§8.3).

## 4. Noyau

### 4.1 Règles

1. **Hôte et noyau.** Le noyau ne lit ni temps ni hasard global et ne requiert jamais `Config` : l'hôte, serveur ou simulateur, passe une `Resolue` et une graine, puis appelle `Partie.pas`. Le simulateur balaie donc tout paramètre sans toucher au code. Sens des dépendances : `Config` requiert `Noyau`, jamais l'inverse.
2. **Temps entier.** `n` = numéro de pas. Toute échéance est un entier de pas, arrondi une fois par `Stats`. Seuls les cooldowns restent fractionnaires.
3. **Une dimension.** Ennemis et unités vivent en abscisse `s` ; portées et auras sont des tables par échantillon de chemin, 1 par stud.
4. **Le facteur de monde n'entre pas dans le pas.** Tout ce qui est à l'échelle est multiplié par le même f, et le monétaire jamais : une partie est identique à f près, f est donc une unité d'affichage, appliquée une seule fois par `Stats.affiche`. Le joueur voit exactement ce que demande le cahier. Preuve : PV et dégâts ×2,2 en flottants changent le nombre de coups pour tuer dans 1 804 cas sur 23 400 (7,7 %), et « 3 mondes égaux » tomberait. `prime = ceil(pv / 5)` s'applique directement, et f ne peut être appliqué 0 ou 2 fois (LAC-05).
5. **Tir résolu dans le pas.** Les projectiles sont cosmétiques.

### 4.2 Interface

`Partie.creer(resolue, graine, joueurs)`, `pousser(etat, joueur, idRequete, intention)`, `commander(etat, commandeHote)`, `pas(etat)`, `vider(etat) -> { Evenement }`, `instantane(etat) -> Instantane`, `empreinte(etat) -> number`. `Stats.resoudre(cfg, sousMapId, decks) -> Resolue`. Types : `Etat`, `Ennemi`, `TourPosee`, `Unite`, `JoueurPartie`, `Masques`, `Resolue`.

Ennemis denses, compaction stable : l'ordre du tableau est l'ordre d'apparition, le départage par id est gratuit. Tours pareil, avec un `tid` monotone.

### 4.3 Pas fixe

`DT = 0,05 s`. À ×2 et ×3, l'hôte exécute 2 ou 3 pas par 50 ms réelles, accumulateur sur Heartbeat, plafonné. `pas` ne lit jamais la vitesse.

1. **Commandes** vidées dans l'ordre d'arrivée, gel compris.
2. Gel ou partie finie : retour, `n` n'avance pas.
3. `n += 1`.
4. **Auras** si `auraSale` : révélations, `assombrit`, buffs, `couvre`, masques, courants.
5. **Automate** : préparation ou pause échue, hors `phaseTenue` → `debutVague` (actifs, N et k figés, `recharge`, `coulee`, file générée).
6. **Apparitions** échues tant que vivants < 200, le reste attend (CON-10). Moitié de file passée : `miVague`. Boss : `gel = true`, retour.
7. **Périodes** échues : `Ennemi.periodes` du boss, `TourPosee.prochainePeriode` d'une tour.
8. **Unités** : avance, contact, blocage.
9. **Ennemis** : `avancer` ; `s ≥ longueur` : fuite. Vies ≤ 0 : défaite immédiate.
10. **PV passifs** si `n % 10 == 0` : DoT, puis régénération.
11. **Pièges** : franchissement `sPrec < sPiege ≤ s`.
12. **Tours** par id : `pret -= 1` ; si `pret ≤ 0`, ciblage, tir, effets, `pret += cd` ; sans cible, `pret = 0`. PV décrémentés aussitôt : la tour suivante ne vise pas un mort.
13. **Résolution** : morts (prime, `mort`), seuils de PV, compaction.
14. **Fin de vague** (`restants[v] == 0`, LAC-19) : paiements, validation, pause ou victoire.

Cycle de vague (LAC-19) : préparation 20 s, apparition, combat, fin de vague, pause 10 s. Pas de chevauchement par défaut ; `loi.declenchement = "minuteur"` (ECO-17) reste balayable, `restants` étant par vague. « Prêt » agit seulement en préparation et en pause, sans prime de rapidité ; en coop, la vague part quand tous les actifs sont prêts ou à la fin du délai. La commande d'hôte `tenirPhase` suspend l'échéance de préparation et de pause tant qu'elle est active : tutoriel seulement, jamais au simulateur (LAC-40).

### 4.4 Journal

Événement `{ type, n, … }`, type `Evenement`, vidé par l'hôte. Visuels émis seulement si `visuels = true`, faux au simulateur.

| Événement | Serveur | Client | Simulateur |
|---|---|---|---|
| `phase, vagueDebut, vagueFin, partieFin` | persiste `enCours`, relaie | HUD | rapport |
| `gel` | chrono 3 s, puis `finGel` | cinématique | `finGel` immédiat |
| `spawn` (id, mob, genre, s0) | relaie | pool, pose | comptes |
| `statut` (id, nom, valeur, fin) | relaie | pose, teinte | non |
| `mort, fuite` | relaie | pool | causes de défaite |
| `tour` (pose, niveau, vente, mode, inactif) | relaie | modèle, masques | décompte |
| `capacite, unite, mecanique` | relaie | VFX, annonce | OUB-2 |
| `cash` (joueur, montant, raison) | au joueur | HUD | courbe |
| `refus` (joueur, idRequete, intention, raison) | au joueur | message | test échoué |
| `tir, coup` (visuels) | lots | VFX, dégâts flottants | non |

Le client n'a jamais les PV courants d'un ennemi : seule la barre de boss est exigée par l.58. Ce choix retire 7,8 Ko/s au lot de CON-8.

### 4.5 RNG et reproductibilité

`Rng` : xoshiro128** en `bit32`, identique bit à bit à une référence Python, 22 ns par tirage.

- Un flux par vague : `Rng.creer(graine, hash(sousMap), v)` (LAC-09). La composition ne dépend d'aucune action : deux decks affrontent les mêmes vagues.
- Aucun dé en combat : le hasard fixe la composition. « 1 tir sur 6 » est un compteur. Le déphasage d'un immergé est une fonction pure `Mouvement.dephasage(graine, id)`, recalculée par le client sans message.
- `graine` tirée par le serveur, 1 à 20 au simulateur.
- Même config, graine et commandes par `n` : même `empreinte` (testé sur le prototype).
- Interdits dans le pas : `pairs` sur dictionnaire, `table.sort` sans ordre total, `^`, `exp`, `sin`. `Stats` calcule les puissances à la création, par produits ou arrondies à 1e-6, pour rester insensible à libm, et les range dans `Resolue.multPVParVague` et `multArmureParVague`.
- Dictionnaires : l'ordre de parcours est le même sous Lune et en Studio, mais il dépend du contenu : un mob ajouté réordonnerait les autres et fausserait les comparaisons d'équilibrage. `purete.luau` refuse donc dans `Noyau/` `pairs`, `next` et tout `for ... in` non suivi de `ipairs(`. Seule exception : `Stats.clesTriees`, qui énumère puis trie à la création. `Resolue.indexMobs` et `indexCapacites` en sortent : même index des deux côtés du réseau.

### 4.6 Langage d'effets

`Effet = { verbe, valeurs, quand, cible, filtre?, seuils?, periodeS?, tous?, si? }`. Les 23 verbes et leurs valeurs : `SCHEMA_CONFIGS.md` §5. Une fonction par verbe, un test Lune par triplet du catalogue. `Effets.valider` applique ce catalogue (`SCHEMA_CONFIGS.md` §5) : triplet contexte, verbe, quand, cible, forme de combat, options, domaine de `trait`, bornes. Un nouveau verbe est du code, plus ou moins large selon sa classe (`SCHEMA_CONFIGS.md` §8) ; une nouvelle tour n'en demande pas.

- **Déclencheurs (12)** : `permanent, aura, tir, impact, contact, mort, seuilPV, periode, debutVague, miVague, finVague, actif`. `impact` : une fois par ennemi touché. `mort` : mort d'un ennemi qui porte un `Dot` de cette tour (`source = tid`).
- **Sélecteurs (11)** : `soi, cible, rayon, multi, chaine, perce, voisins, point, tours, joueur, carte`.
- **Filtres (5)** : `sol, volant, cache, immerge, boss`. Options : `tous` (1 fois sur k), `si` (`sansFuite`, `premierEffet`).

Inventaire exécuté sur 98 lignes (23 gabarits et contres, 2 variantes sonar, 8 traits, 23 perks, 23 formes ultimes, 3 légendaires, 12 boss à 2 capacités, 4 mécaniques), soit 113 effets : aucun verbe, déclencheur ou sélecteur inutilisé. Les 57 + 57 entrées tiennent en 46 lignes, à valider (Q2, CON-7).

**Empilement**, toutes sources et tous joueurs (LAC-33, LAC-34) :

| Effet | Règle |
|---|---|
| `ralentit, marque, accelere` | Plus forte valeur, fin la plus tardive ; aura en masque, `max` avec le statut daté |
| `buff` | Plus forte valeur par stat, `cooldown ÷ (1 + buff)` ; Invocateur et ses unités compris ; ni économies, ni Piège, ni auras |
| `etourdit, desactive, gagneTrait` | Fin = max, non additif |
| `reduitArmure` | Piles communes (5 max), fin rafraîchie |
| `dot` | Instances additives, 3 piles par couple tour-cible, la plus ancienne remplacée |
| `revenu, interets` | Additifs ; plafond par Banque |

Boss et mini-boss : ralenti et marque ×8/15 ; immunité d'étourdissement 3 s après la fin ; capacités non interrompues.

**Immunités**, filtre unique `peutToucher(source, e)` (LAC-16, LAC-17) :

| Ennemi | Ciblage, zone, rebond | DoT | Piège, blocage |
|---|---|---|---|
| Caché non révélé | source avec `revele cache` | pas d'application, tick conservé | non |
| Immergé en phase | source avec `revele` du trait | suspendu, durée qui court | non |
| Volant | oui | oui, ×0,5 | non |
| Boss | oui | oui | Piège oui, jamais bloqué |

### 4.7 Dégâts

**Niveau** (ECO-12, LAC-14, CON-15). Pour `m` = 1 / 1,7 / 3,0 / 5,4 / 9,3 / 18,3, `p` = `partDegats`, `b` = buff :

```text
c = max(cooldownMin, c0 / (m^(1-p) × (1 + b)))
d = d0 × m × (1 + b) × c / c0
```

Le DPS vaut exactement `d0/c0 × m × (1 + b)`, plancher ou non : le surplus de cadence passe en dégâts, buffs compris. `cooldownMin = 0,05 s` = 1 pas : jamais 2 tirs par pas, donc armure et plancher s'appliquent à chaque tir, sans agrégat.

`p` : Rapide 0,3 ; Starter, Anti-air 0,5 ; Zone, Chaîne, Légendaire 0,6 ; Sniper, Lourde, Foreuse 0,8 ; DoT, Invocateur 1. N5 : Rapide 12,2 dégâts à 20 tirs/s, Sniper 307 / 1,68 s, Lourde 614 / 1,40 s, Légendaire 858 / 0,47 s. Sur armure 3 à v = 20, le Rapide N5 passe à 26 %, contre 75 % tout en dégâts : « très faible contre armure » tient. Variantes réglables sans code, à trancher au simulateur : `p = 1` partout, ou Rapide à `cooldownMinS` 0,075 (CON-15).

**Coup**, dans l'ordre (LAC-04, LAC-11) :

0. `peutToucher` faux : rien.
1. **Type** : mult de trait de la source (Foreuse ×2) ; volant ×2 si `multTrait.volant`, sinon ×0,5.
2. **Bouclier trait** : ×0,5 si `zone` (Zone, rebonds, capacités ; ni perce ni Piège).
3. **Armure** : `A = max(0, armure × (1 - armurePct) - malus) × (1 - ignore)` ; `net = max(0,2 × d, d - A)`.
4. **Débuff** : × (1 + marque).
5. **BouclierPV** : absorbe `net × multBouclier` (Brouilleur ×3), le reste passe aux PV.
6. **PV** : `utile = min(reste, pv)`, `pv -= reste`.

Le DoT saute 2, 3 et 5. `armure = A0 × 1,06^(v-1)`, A0 = 3 (LAC-04). Contrepartie : -5 annule l'armure en un coup jusqu'à v ≈ 10, à juger au simulateur (ECO-15).

**Plafonds** : armure ≥ 0, vitesse ≥ 20 % de la base, cooldown ≥ 0,05 s, `utile ≤ pv`.

**Arrondis** : dégâts flottants, jamais arrondis ; `pv0 = ceil(pvBase ÷ diviseurEssaim × multDifficulté × 1,11^(v-1) × k) × multPV`, multPV valant 1, 3 (mini-boss) ou 6 (boss) (LAC-06) ; `prime = ceil(pv0 / 5)`, part `ceil(prime / N)` ; cash entier, intérêts `floor`.

**DoT** (ECO-8, option A) : instances indépendantes de 4 s, sans priorité aux mobs sans DoT. Elle garde les nombres écrits (~9 DPS, ~80 $/DPS mono), l'option B coûterait 173 $/DPS. Tick commun toutes les 0,5 s, 8 ticks par instance, maintenus hors de portée. B reste atteignable par `piles = 1`.

**Surkill** (ECO-21). Perdu, ni redistribué ni évité. Chaque tour cumule `degats` et `utiles`, d'où le $/DPS efficace du rapport à v = 1, 10, 20 et de la fiche Deck. Les bots posent les tours lourdes après les légères.

### 4.8 Règles de combat

- **Chemin.** Polyligne XZ rééchantillonnée : `px[i], pz[i]`, `py[i]` pour le rendu seulement, `i = floor(s) + 1`. Volants sur le même `s`, altitude au client.
- **Vitesse.** `Mouvement.vitesse(ennemi, masques, n)`, seule formule, serveur et client : `vBase × max(0,2 ; (1 - ral) × multSeg[i] × (1 + acc))`, 0 si étourdi ou bloqué.
- **Portée.** `t.couvre[i]` : distance XZ tour-échantillon ≤ portée, recalculée à chaque changement. Zone, rebond, perce et plus proche lisent `px, pz` à la demande.
- **Ciblage** (LAC-32). Recalcul à chaque tir. Premier : `s` max ; dernier : `s` min ; plus fort : `pvMax` puis `pv` ; plus proche : distance à la tour. Égalité : plus petit id. Défaut : plus fort pour Sniper et Légendaire, premier sinon. Une tour préfère le trait qu'elle multiplie. Une tour est prête à tirer dès la pose. Ralenti, étourdissement et débuff restent pleins sur volant.
- **Multi-cibles** (LAC-33). Chaîne : 3 cibles au total, jamais deux fois la même, -20 % multiplicatif par rebond. Zone : dégâts pleins dans le rayon.
- **Détection.** `revele` sur `soi` : capacité de la tour, sans révéler (Sniper, perks N3 de Chaîne et DoT, Foreuse, sonar). En `aura` : masque valable pour tous les joueurs (Radar, Sonar).
- **Immergé, fouisseur.** Phase analytique `(n + dephasage) % 120 ≥ 80`, 4 s puis 2 s, sans état ni événement.
- **Invoqué** (LAC-15, CON-19). Première unité 10 s après la pose, naît au point du chemin le plus proche, vitesse 6 vers l'entrée, disparaît à l'entrée, vie 20 s. Le Support raccourcit sa période et buffe ses unités. Au contact : bloque 1 ennemi terrestre touchable, `degats` toutes les 0,5 s (12 DPS au N0), subit 4 dps par mob. Boss : passe, inflige 40 dps. Mini-boss : bloqué.
- **Piège** (LAC-31). Cellule `chemin`, 1 charge par déclenchement, mono, armure appliquée, recharge en début de vague.
- **Horizon** (LAC-18). `courant` par segment d'un chemin en spirale, valeurs issues de `1 + 0,6 × (1 - d/60)` à moins de 60 studs du centre.
- **Volcan.** `coulee` : 3 coulées, une active 2 vagues sur 5, annoncée 1 vague avant ; tour inactive, Ferme sans paie, pose interdite, vente normale.
- **Fosse.** `courant` ×1,3 sur environ 40 % du chemin, remis à 1 dans le rayon d'une Turbine ; `assombrit` ×0,8 hors rayon d'un Sonar de tout joueur, auras comprises.
- **Boss** (LAC-08, CON-18). Entre en queue de dernière vague, hors des 6 + v. `gel = true` : plus aucun pas, `Boss.cinematique.dureeS` (3 s) réelles comptées par l'hôte quelle que soit la vitesse, intentions traitées, passage en solo seulement. Capacités en `seuilPV` tant qu'une vie de boss n'atteint pas 2 intervalles (LAC-10). `desactive` : tours d'attaque à moins de 30 studs, plus investies d'abord, à tour de rôle par joueur, jamais les économies. Fuite : 100 vies (Q7). Mini-boss : multiples de 10 hors dernière vague, remplace un corps.
- **Fin** (LAC-20, MON-7). Défaite : vies ≤ 0, immédiate. Victoire : dernière vague finie, boss tué, vies > 0. Vague validée : tués ≥ 50 %.

### 4.9 Coop à N joueurs

- `actif` = présent et (`v ≤ 3` ou intention acceptée depuis moins de 3 vagues), évalué à `debutVague` ; sans actif, tous les présents comptent (LAC-23, MON-8). N et `k(N)` = 1 / 1,75 / 2,5 / 3,25 figés pour la vague (LAC-22, à recaler : ECO-9).
- Prime : `ceil(prime / N)` à chaque actif. `k` entre dans `pv0`, donc dans la prime.
- Fin de vague, par joueur présent (LAC-37) : photo du cash, intérêts, bonus `100 + 25 × v`, Fermes. Tour posée avant l'instant de fin : payée en entier.
- Absent : tours actives et figées, ni bonus, ni Ferme, ni Banque, ni prime. Pas de retour en v1 (MON-9).
- Compteurs par joueur `cashRecu, investiNet, vaguesValidees` : alimentent `p` de MON-8 et `enCours` de MON-9.
- Vitesse (LAC-21) : `etat.vitesse` = plus petite demande des actifs ; ×3 exige un pass parmi les présents, pour que l'achat profite au groupe sans imposer le rythme.

### 4.10 Budget

Mesures du prototype, Lune 0.11.1 sur ce PC, sans dispatch d'effets ni unités : compter une marge ×2.

| Cas | Natif | Interprété |
|---|---|---|
| 200 ennemis, 80 tours N5 mêlées, 362 tirs/s | 62 µs/pas | 408 µs, 2,4 % du temps à ×3 |
| 200 ennemis, 80 Rapides N5, 1 600 tirs/s | 155 µs | 1 032 µs, 6,2 % à ×3 |
| Partie de 59 000 pas, 20 tours N5, rien ne meurt | 138 ms | 1,0 s |
| Partie avec bot, selon la vague atteinte | 4 à 60 ms | 25 à 460 ms |

80 Rapides N5 coûtent 740 000 $, hors d'atteinte. Pas d'index spatial ni de `--!native` tant que Studio ne l'exige pas.

## 5. Protocole réseau

`ReplicatedStorage.Remotes`, créé avant tout yield, jamais sur disque, sans RemoteFunction. `Protocole.luau` encode et décode ; `Diffusion` seul envoie.

| Remote | Type | Sens | Contenu |
|---|---|---|---|
| `Intention` | RemoteEvent | C→S | `(nom, idRequete, …)`, créé par `Systemes/Intentions` |
| `Partie` | RemoteEvent | S→C | buffer, lot 10 Hz temps réel et snapshot |
| `PartieRapide` | UnreliableRemoteEvent | S→C | buffer ≤ 900 o, plafond moteur 1 000, taille finale imprévisible |
| `Meta` | RemoteEvent | S→C | `MessageMeta`, dans les deux modes : profil, deltas, gain, file, refus |

Règle : changement d'état = fiable ; valeur périodique auto-réparée = non fiable.

**Lot fiable** : `u32 tick`, puis familles `u8 op, u8 n, n × enregistrement`, coalescées par lot. Au-delà de 255 enregistrements, une famille se coupe en deux familles de même op. Écriture dans cet ordre, ce qui crée avant ce qui retire : VAGUE, SPAWN, INVOQUE, TOUR, UNITE, STATUT, CIBLE, CAPACITE, MECANIQUE, MORT, VIES, REFUS, HORLOGE, FIN ; ordre du journal dans une famille. `Protocole.traduire` fait passer le journal aux messages, sans Roblox. Toute valeur est bornée à son champ à l'écriture. Abscisses en u16 au 1/64 de stud.

| Op | Octets | Enregistrement |
|---|---|---|
| SPAWN | 4 | u16 id, u8 type (bit 7 = mini-boss), u8 décalage. Vitesse, PV et déphasage : config et graine |
| INVOQUE | 6 | SPAWN + u16 s : un invoqué de boss ne naît pas à l'entrée |
| MORT | 3 | u16 id, u8 cause (kill, fuite) |
| STATUT | 5 | u16 id, u8 masque, u8 ralenti %, u8 durée en dixièmes de s |
| CIBLE | 4 | u16 tid, u16 id : « T vise C », le client rejoue à la cadence (CON-9) |
| TOUR | 3 à 7 | u16 tid, u8 quoi, puis selon le cas : joueur (rang du snapshot), iDeck, cx, cz, niveau, mode |
| UNITE | 7 ou 9 | u16 id, u16 tid, u8 quoi (nait, bloque, fin), u16 s, puis u16 idEnnemi si `bloque` |
| VAGUE | 5 | u8 vague, u8 phase, u16 fin en pas relatifs (0 = sans échéance), u8 corps |
| VIES | 3 | u16 vies, u8 perdues |
| CAPACITE | 4 | u8 capacité, u8 genre de source (boss, tour), u16 id de la source |
| MECANIQUE | 3 | u8 quoi, u16 zone |
| REFUS | 3 | u16 idRequete, u8 raison |
| HORLOGE | 14 | u32 tick, f64 `GetServerTimeNow`, u8 vitesse, u8 gel, à chaque changement et juste après un snapshot |
| FIN | 4 | u8 victoire, u8 vague, u8 vies, u8 cause |

**Non fiable**, `u8 genre` en tête :

- COMPTEURS 4 Hz : u32 tick, u8 n, cash par joueur en u32, parts de PV et de bouclier du boss en u16 (`round(65535 × pv / pvMax)`), u8 n, n ≤ 40 × (u16 id, u16 dégâts agrégés 0,25 s). 187 o. Le client n'a pas besoin de `pvMax`, inconnu de lui en coop, et le champ ne déborde pas si Q7 monte le multiplicateur.
- RESYNC 1 Hz : u32 tick, n × (u16 id, u16 s quantifié), n déduit de la taille. 805 o pour 200 ennemis. Tranches de 200 entrées maximum : unités alliées en plus, bit 15 de l'id. Une tranche part même vide : son tick recale le client.

**Snapshot** : 3,1 Ko pour 80 tours et 200 ennemis, graine comprise, sur `Partie`, en réponse à `Arrivee` : un lot à une seule famille `INSTANTANE`, suivi d'un lot HORLOGE au seul joueur, car il ne porte pas de temps serveur. Le lot en cours part avant lui : tout ce qui précède y est déjà. Une seconde `Arrivee` du même joueur est sans effet. Tous les clients démarrent par lui, arrivants tardifs compris. `Diffusion` n'envoie les lots qu'aux joueurs arrivés, sinon la file du RemoteEvent, bornée, déborde chez un client sans handler. Lots de tick antérieur ignorés ; RemoteEvent ordonnés entre instances, décodeurs sans yield.

**Pose client** : `s += Mouvement.vitesse(ennemi, masques, n) × dtSim` à chaque image, même fonction que le serveur (`EnnemiMouvement`), `Noyau/Mouvement` et `Noyau/Chemin` partagés. `Miroir` tient ce qu'elle lit : ralenti daté par STATUT ; masques recalculés par `Effets.masques(toursVues, resolue)` à chaque op TOUR, fonction pure sans `Etat`, appelée aussi par le serveur ; blocage par UNITE `bloque` et son `idEnnemi` ; accélération d'un boss déduite de CAPACITE et de la config, sans octet de plus. RESYNC corrige en 0,25 s lissées ce qui reste. Un ennemi arrivé à la sortie y attend sa MORT : seul le serveur décide d'une fuite. Tick estimé : ancre + `(GetServerTimeNow − t0) × vitesse / 0,05`. HORLOGE pose l'ancre ; entre deux, le tick de chaque paquet la recale, si le client est en retard sur lui ou en avance de plus de 0,3 s réelle, car un serveur à la peine perd des pas sans rien envoyer (accumulateur plafonné de `Systemes/Partie`). FIN l'arrête au tick du lot.

**Débit calculé** par client, vrais `buffer` sous Lune, surcoût par Fire 9 à 30 o (non documenté), sans compression moteur : typique ×1, 1,2 à 1,5 Ko/s ; pire cas ×1, 2,5 à 2,8 ; pire cas ×3, 3,9 à 4,2. Cible ~3 Ko/s tenue à ×1. Mesure réelle à la porte 1 : `Stats.DataReceiveKbps`, Network Simulator pour les pertes.

## 6. Intentions

`Systemes/Intentions` crée `Intention` et seul connecte `OnServerEvent` (MON-11, LAC-42). Les remotes S→C sont créées par `Diffusion`. Schémas dans `Config/Intentions`. Pipeline commun : seau global (10/s partie, 2/s hub), `idRequete` entier de 0 à 65535, sinon ignoré, nom connu, seau par intention (dans cet ordre : un nom du client ne crée jamais de seau), mode (`partie`, `hub` ou `tous`), arité, types, nombres finis par `x == x and x ~= math.huge and x ~= -math.huge`, forme de `Kit/VFX/Outils.fini` (Selene refuse `math.isfinite`), bornes en forme positive `not (x >= a and x <= b)`, entiers, chaîne ≤ 32 + `utf8.len`, enum, résolution vers Config, puis validation d'état chez le propriétaire. Dépassement : ignoré, compté, sans kick. Le profil ne reçoit que des ids de config, jamais la chaîne du client. `idRequete` suit la commande jusqu'à `Evenement.refus`, puis l'op REFUS : non contrôlé, il ferait lever `writeu16` dans `Diffusion` et couperait le lot de tous les joueurs.

| Intention | Arguments | Seau (rafale, /s) | Traitée par |
|---|---|---|---|
| `Arrivee` | | 2 ; 0,5 | `Diffusion` : snapshot |
| `Placer` | iDeck, cx, cz | 5 ; 2 | noyau `placer` |
| `Ameliorer` | tid | 10 ; 5 | noyau `ameliorer` |
| `Vendre` | tid | 5 ; 2 | noyau `vendre` |
| `Cibler` | tid, mode | 10 ; 5 | noyau `cibler` |
| `Capacite` | tid, cx?, cz? | 2 ; 1 | noyau `capacite`, cellule visée si `viseePoint` |
| `DemanderVitesse` | 1, 2 ou 3 | 2 ; 0,5 | noyau `vitesse` |
| `Pret` | | 2 ; 0,5 | noyau `pret` |
| `PasserCinematique` | | 2 ; 0,5 | hôte `finGel`, solo seulement |
| `Abandonner` | | 2 ; 0,5 | hôte `joueurPart`, puis retour au hub |
| `RetourHub` | | 2 ; 0,5 | `Teleport`, écran de fin |
| `EtapeTutoriel` | `suivant` ou `passer` | 2 ; 0,5 | `Partie/Tutoriel`, partie solo du tutoriel seulement |
| `ChoisirDeck`, `SauverDeck` | monde, preset, tours[≤ 5] | 3 ; 0,5 | `Decks` |
| `AcheterPieces`, `RecupererRapide`, `UtiliserBon` | tour ou monde | 3 ; 1 | `Boutique` |
| `DemanderInvite` | clé de produit | 2 ; 0,2 | Mode `tous` : `Boutique` au hub, `Passes` en partie, passes seulement |
| `EntrerFile`, `QuitterFile`, `JouerSolo` | sous-map | 2 ; 0,5 | `Matchmaking` |
| `Reglages` | 2 volumes, qualité, caméra | 2 ; 0,5 | `Profil`. Mode `tous` : la caméra se bascule en partie |

Refus du noyau : `finie, absent` partout ; `placer` : `horsDeck, cash, cellule, occupee, lave, plafond` ; `ameliorer` : `tourInconnue, proprietaire, niveauMax, cash` ; `vendre` : `tourInconnue, proprietaire` ; `cibler` : `tourInconnue, proprietaire, mode, sansAttaque` ; `capacite` : `tourInconnue, proprietaire, sansCapacite, recharge, point` ; `vitesse` : `valeur, passRequis` ; `pret` : `phase`.

Tout est permis à tout moment, gel compris, sauf `pret`. Vente : `floor(0,4 × investi)`, tour inactive comprise. `plafond` : 20 tours, 5 Pièges, 6 économies dont 2 Banques, 3 Invocateurs, 1 Légendaire (LAC-35, CON-19). Commandes d'hôte : `finGel`, `joueurPart`, `passAchete`, `tenirPhase`.

## 7. Persistance

### 7.1 Profil

Type `Profil`, schéma v1 (MON-12, LAC-27) : `v`, `cree`, `maj`, `worlds`, `credits`, `passes`, `skins`, `recus`, `enCours`, `tutoriel`, `reglages`, `flags`. Clé unique `User_<id>`, store préfixé par environnement. Taille sans enjeu : 97,8 Ko au pire à 1 000 reçus, soit 2,4 % des 4 Mio permis. Pas de pré-compression, la doc la déconseille.

- Profil neuf : Espace seul débloqué (LAC-27). À la création du profil et au déblocage d'un monde, dans la même écriture que le gain : `tours[starter] = 1`, `decks[1] = { tours = { starter } }`, `deckActif = 1`.
- Sous-maps indexées par id, jamais par rang. Ids inconnus conservés, jamais purgés.
- `tours[id] = 1` : la Rapide y entre par « Récupérer », disponible dès que la sous-map 1 est gagnée et la tour absente. Aucun drapeau en plus.
- `recus` : 1 000 maximum, FIFO, jamais une entrée non confirmée (§7.3).
- `passes` : dernière valeur connue, relue à chaque join (MON-13 prime sur LAC-27).
- Niveau, XP, quêtes et skins : champs réservés, vides en v1 (Q10, LAC-41).
- Migrations : table v → fonction pure. Aucun champ supprimé dans la version qui crée son remplaçant.

### 7.2 Session

`Session` est pur, Store et horloge injectés (MON-5).

- Verrou en métadonnées, dans le même `UpdateAsync` que les données : `lockId` GUID, `GetMetadata` et `GetUserIds` toujours renvoyés, TTL 180 s mesuré sur `keyInfo.UpdatedTime`.
- Autosave 60 s, décalage initial aléatoire, écrit même sans changement, ce qui rafraîchit le verrou.
- Reprise du verrou : essais 1, 2, 4, 8 puis 10 s jusqu'à 200 s, prise seulement après libération ou expiration.
- Verrou perdu ou `v` futur : lecture seule, achats et récompenses refusés.
- Chargement échoué : défauts jamais sauvegardés, ni boutique, ni file, ni invite ; bandeau, nouvel essai.
- File d'écriture par clé : une écriture en vol ; chaque demande attend une écriture commencée après elle.
- Sortie unique : `Session.fermer()`, idempotente, sauvegarde finale puis libération, mise en file derrière un chargement en vol pour ne pas laisser un verrou que personne ne rend. `PlayerRemoving` l'appelle ; `BindToClose` l'appelle aussi pour toutes les sessions ouvertes, car l'ordre des deux à l'arrêt n'est pas documenté, puis attend, 30 s maximum. Pas de libération avant téléport.
- `enCours` persisté par l'autosave. Fin normale : paiement et effacement dans la même écriture, forcée avant l'écran. Sinon payé au chargement suivant comme défaite, sans bonus ni déblocage, pass ×2 compris (MON-9). Aucun kick automatique en v1 ; un kick manuel pour triche efface `enCours` avant `Player:Kick`, donc 0 pièce.
- Restauration : jamais de Revert brut sur un profil payant. Aucun module au lancement, aucune porte privilégiée sur les serveurs. Au premier cas réel : écrire `Systemes/Profil/Admin`, appelé par le propriétaire depuis la console serveur, sans remote, API Services restant coupé en production ; il lit version saine et dernière version, reporte reçus, crédits et tours, écrit session fermée, testé sous Lune avec Store injecté (MON-12, MON-15).

### 7.3 Reçus

`Recus` branché dans les deux modes, en première instruction de `Main`. Séquence MON-1 :

1. Produit inconnu ou joueur absent : `NotProcessedYet`, journal, jamais `PurchaseGranted`.
2. Attendre la session, sortie au `PlayerRemoving` ou en lecture seule, sur la session capturée par ce handler.
3. Reçu confirmé : `PurchaseGranted`.
4. Reçu absent : sans yield, appliquer `Accord` et inscrire `recus[PurchaseId]` sur cette session. Reçu présent non confirmé : ne rien réappliquer, passer à 5.
5. Sauvegarder par la file de la clé.
6. `PurchaseGranted` seulement si cette écriture a réussi et contient ce `PurchaseId`, sinon `NotProcessedYet`. Le client est notifié ensuite.

« Confirmé » : l'id figure dans le dernier document confirmé par le Store. `Session` le tient hors document, `confirmes[id]`, jamais dans `Recu` ; la même table sert à l'éviction FIFO de §7.1. Sans elle, une écriture en échec suivie d'un rappel crédite deux bons pour un paiement.

Garde de ré-entrance par `PurchaseId` : second appel en `NotProcessedYet`. `ProcessReceipt` est gardé car le cahier le nomme ; son enveloppe est isolée pour pouvoir passer à `BindReceiptHandler` sans toucher à la logique. Tant que `Recus.Pret(dependances)` n'est pas appelé, le handler attend et ne répond jamais `PurchaseGranted`, puis rend `NotProcessedYet` au `PlayerRemoving` : une config invalide ou une erreur au démarrage bloque les ventes sans perdre d'achat.

`Config/Monetisation` associe produit et effet. Bons (7 fiches) ou 51 produits (54 fiches) ne change que cette table, décision Q12 (MON-3, CON-14). Bons `unlisted`, sans conversion en pièces (MON-6). Fiche retirée : `retire = true`, un reçu ouvert peut encore arriver. Aucune révocation outillée au lancement : un remboursement n'envoie aucun signal pour un Developer Product, et rien ne se revend (MON-15).

### 7.4 Passes et prix

`UserOwnsGamePassAsync`, 3 essais au join, relecture avant paiement si faux, `PromptGamePassPurchaseFinished` côté serveur dans les deux modes, complément unique sur l'écran de fin, carte statique avec bouton « Voir » (MON-13, MON-16). Sur l'écran de fin, l'invite passe par `DemanderInvite`, traitée par `Passes`. Prix affichés par `GetProductInfoAsync` côté client, jamais depuis la config ; carte sans prix chiffré si l'appel échoue ; `CurrencySpent` enregistré, jamais comparé (MON-14). Au démarrage du hub, fiches comparées à la config, journal seulement.

## 8. Modes de la place

### 8.1 Démarrage

Serveur, `Main.server.luau` :

1. `Recus.Installer()` en première instruction. `Systemes/Recus/init` ne requiert ni `Config` ni `Profil` au chargement : son handler attend `Recus.Pret(dependances)`, qui reçoit `Profil` et la table des produits. Aucun module ne cède au `require` : le `WaitForChild("Kit")` actuel disparaît (MON-4).
   Tout le reste, `require` compris, tourne dans `pcall(demarrer)` : sans callback, un reçu est auto-acquitté et perdu (doc `ProcessReceipt`) ; une faute dans une config lève donc après le branchement, `Pret` n'est jamais appelé et les reçus restent en `NotProcessedYet`.
2. `Mode.Determiner()` : partie si `game.PrivateServerId ~= "" and game.PrivateServerOwnerId == 0`, sinon hub. En Studio, `Config/Debug.mode` prime. Résultat publié par `workspace:SetAttribute("Mode", …)`, car `PrivateServerId` est `NotReplicated`.
3. `Validation.verifier(Config)` : en cas d'erreur, journal, `Recus.Pret` jamais appelé, parties fermées.
4. `Diffusion`, `Intentions`, `Profil` (`BindToClose`), `Passes`, dans les deux modes.
5. Hub : clone `Assets.Hub`, ambiance et sons de `Config/Hub`. Partie : `Arrivee`, `ChargeurMonde`, ambiance. Dans les deux modes, `LoadCharacterAsync` par joueur et à nouveau sur `Humanoid.Died`, `CharacterAutoLoads` étant coupé par `Main`, avant tout `require` ; en partie, le personnage apparaît à `SousMap.departJoueurs` (Q3).
6. `Recus.Pret(dependances)` libère les reçus en attente.

Réglages de place, par `execute_luau` en Edit après le OK, sinon à la main : `StreamingEnabled = false` (une seule scène dans Workspace, aucun foyer à gérer ; vrai par défaut dans cette place), `LightingStyle = Realistic` et `PrioritizeLightingQuality = true`, à confirmer par capture (E13), `ScreenOrientation = LandscapeSensor` (convention du skill `ui-studio`).

Client : un LocalScript hors ReplicatedFirst ne tourne qu'après le chargement, les `require` par chaîne y sont sûrs. `Main.local` attend l'attribut `Mode`. ModePartie : écran de chargement, attribut `Pret` = n puis attente de `#AssetsPartie:GetDescendants() >= n`, avec délai et retour au hub, préchargement, remotes, `Arrivee`, snapshot, HUD.

### 8.2 Studio

`Config/Debug` (mode, store, sous-map, deck), lu seulement si `RunService:IsStudio()`. `Environnement` choisit une fois adaptateurs réels ou bouchons, sans autre branche Studio dans le chemin d'accord (MON-13). `DebugStudio` expose une `BindableFunction`, car `execute_luau` n'atteint pas forcément l'état du jeu. Seul le passage hub vers partie échappe à Studio, chaque rôle se joue en mode forcé (MON-2).

Session : avant tout playtest, `GetStatus = SyncedAsRoot` sur chaque service lié ; Keep Disk dans tout conflit Script Sync ; `File > Save to File` à chaque fin de lot (CON-22).

Noyau et config se vérifient sous Lune ou par `DebugStudio` en playtest, jamais par `require(module:Clone())`, l'astuce du panel contre le cache d'`execute_luau` : un module en `require("./x")` non parenté échoue, et un clone parenté à côté crée un doublon dans un service lié.

### 8.3 Matchmaking et téléportation

12 `MemoryStoreSortedMap` `File_<sousMap>`, HashMap `Groupes`. Pas de `MemoryStoreQueue` : `ReadAsync` masque ce qu'il lit aux autres hubs, et `RemoveAsync` retire tout un lot, tickets non retenus compris. Simulé sur 6 h à 8 tickets/min et 3 hubs, tickets à 1 joueur : 1,50 joueur par groupe et 61 % de groupes solo avec la file, 3,68 et 2 % sans masquage.

1. `EntrerFile` : le hub valide profil, déblocage, deck, puis `SetAsync(clé, {ticket, joueurs, t, hub = JobId}, 60)`, clé `<t>_<ticket>`, `t` sur 10 chiffres pour que l'ordre des clés soit l'ordre d'arrivée. `QuitterFile` : `RemoveAsync(clé)`. `JouerSolo` saute la file. Tous les membres doivent avoir débloqué la sous-map (MON-8).
2. Toutes les 2 s, chaque hub lit seulement les files où il a un ticket, `GetRangeAsync(Ascending, 8)`, qui ne masque rien. Seul le hub du ticket le plus ancien forme le groupe, si 4 places ou ticket le plus ancien ≥ 30 s : GUID, écriture `P_<guid> = {sousMap, roster, decks}` (TTL 15 min), écriture conditionnelle `G_<ticket>` par ticket retenu, puis `RemoveAsync(clé)` par ticket. Si ce hub disparaît, le TTL de 60 s rend la file.
3. Chaque hub relit ses `G_<ticket>` puis `TeleportAsync(game.PlaceId, joueurs, options)` avec `ReservedServerId = guid`. `pcall`, 5 essais, 15 s si `Flooded`, `TeleportInitFailed` avec des options neuves. Aucune libération avant téléport : rien à restaurer sur échec.
4. Partie : lit `P_<PrivateServerId>`, renvoie tout joueur hors roster, recharge chaque profil et revalide déblocage et deck. `TeleportData` : affichage seulement. Départ quand tous les profils sont chargés et que tous les joueurs du roster ont envoyé `Arrivee`, délai `departMaxS` de 30 s, sinon retour au hub du joueur concerné : la préparation ne s'écoule pas derrière un écran de chargement.
5. Retour : `TeleportAsync(game.PlaceId, joueurs)` sans option.

Jamais `ReserveServerAsync`, déprécié (CON-13).

Coût calculé : `GetRangeAsync` compte les éléments rendus, 1 au minimum, soit 240 unités/min au plus par file lue. À 10 CCU sur un hub, tous en file : 300 unités/min, pour un quota de 2 200. Pire cas par hub, 12 files pleines : 2 880, couvert dès 24 joueurs à 120 unités par CCU. À recalculer à l'étape 9b. Pas de reprise en v1, ce qui garde l'idempotence par `enCours` (MON-9, contre LAC-23).

## 9. Rendu client

**Chargement** (CONX-1). Le hub ne réplique que `Assets.Hub`. En partie, `ChargeurMonde` copie par tranches decks, unités des Invocateurs (`<id>_unite`), mobs des vagues et boss vers `AssetsPartie`, décor nommé vers Workspace, puis pose `SetAttribute("Pret", n)` sur `AssetsPartie`, n étant le nombre de descendants copiés : la doc ne garantit pas l'ordre de réplication entre objets et attribut. Jusqu'à l'étape 7, `Systemes/Partie` crée le dossier vide avec `Pret = 0`. Le client précharge deck et boss. Conséquence : aucun modèle au hub, donc icônes Deck et Boutique par atlas, sans ViewportFrame.

**Instances.** Serveur sans instance d'ennemi ni de tour. Tours rendues aussi par le client : même pool, skin résolu par `visuel(tourId, niveau, skinId)`, visée sans conflit de réplication. Jusqu'à l'étape 6, `Silhouettes` construit les Parts depuis les données ; `Visuels` masque le passage aux assets.

**Pool.** `PoolModeles` précrée par sous-map des parts ancrées, sans collision ni requête, parquées loin ; `BulkMoveTo` en `FireCFrameChanged`. `Visuels.besoins` compte `corpsBase + corpsParVague × vagues` exemplaires par mob, 1 mini-boss, 1 boss ; une réserve à sec clone plutôt que de laisser un ennemi invisible.

**Caméras** (Q3). Deux modes au choix de chaque joueur, par un bouton du HUD de 44 px au moins, ou la touche de `Config/Camera` au clavier. `orbitale` : bornée à la grille, personnage immobile. `avatar` : caméra Roblox par défaut, personnage libre. Le personnage existe dans les deux modes, pour une bascule immédiate. Le choix reste côté client, mémorisé dans `Profil.reglages.camera` ; l'envoi de `Reglages` attend 5 s sans changement. Le placement passe par le même `Placement` et ne dépend jamais de la position de l'avatar. Le noyau ignore les avatars : un personnage ne bloque rien, ne subit rien et ne donne aucun droit, et tours, ennemis et unités restent sans collision. Chute hors de la carte : mort Roblox, réapparition à `departJoueurs`, sans pénalité. La cinématique de boss prend la main puis rend le mode en cours.

**Quotas**, `Config/Qualite`, paliers Haut, Moyen, Bas (CON-16, CON-17) :

- Étiquettes : 24 mobile, 64 PC, un `UI.Ecran` dédié, agrégation 0,25 s, DoT 0,5 s, priorité boss et gros coups.
- Hit flash : 1 par 100 ms par ennemi, méthode décidée par test sur FBX (`Color` sur mesh importé non documenté).
- Contour : coque `_Contour` ou pool de Highlight, comparés à la porte 2.
- Palier Bas : 1 part par ennemi, essaim groupé 3 pour 1, mise à jour une image sur deux au-delà de 100 ennemis, aucune ombre.

**VFX** (CON-5, CON-9). Familles de tir dans `PoolTirs`, profils de `Config/VFX`, ~120 émetteurs précréés, `Emit` sur attachment déplacé, Beam recyclés, 0 `Instance.new` en manche, aucune lumière, 30 tirs visibles/s par type sur PC, 10 sur mobile, à calibrer. Capacités et explosions sont déjà dans le flux ordonné : `Evenements` joue la recette du kit sans `Kit/VFX/Reseau`, qui doublerait le canal. Statuts : teinte ou émetteur partagé, jamais un émetteur par ennemi. Contrôle en playtest : `GetTagged("VFX_Actif")` reste stable.

**Son** (CON-4). Creator Store d'abord, 83 IDs, environ 250 écoutes. `BancEcoute` normalise le RMS par `AudioAnalyzer`, l'utilisateur tranche par famille. `Sons` : pool, 32 voix PC, 16 mobile, un tir par type toutes les 80 ms. Le son suit le dossier VFX.

**Animation** (CON-6, OUB-5). 0 clip publié, aucun Humanoid. `BoucleEnnemis` et `BoucleTours`, seules boucles d'image : marche, flottement, visée, recul. Marcheurs à 4 pièces maximum, étalon Pillard avant la série Terre. `Rigide` évalue les poses de boss. `Kit/Animation/Procedural` reste au hub et au screen shake, gardé par `ReducedMotionEnabled`.

**UI.** `Client/UI/Theme` : `UI.Theme.Creer` avec `Font.fromEnum` FredokaOne et GothamBold, accents par monde. Textes par clé dans `Config/Textes`. Deck et Boutique : `Fenetre`, `Onglets`, `Grille` ; `Grille` gagne contour de rareté et état désactivé dans `kit/UI`, puis recopie. Cash et vies dans leur propre `UI.Ecran`. `BarreProgression` du boss : appels ≤ 2 Hz. La fiche Deck affiche le $/DPS réel du monde, conforme à l.63 (LAC-01), et le $/DPS efficace (ECO-21).

Exigences d'écran du cahier : carte, portail ou sous-map verrouillés affichent leur condition (l.31) ; filtres par rôle et rareté sur la collection (l.36) ; après la sous-map 1, notification et flèche vers la boutique pour la Rapide (l.39) ; « ×2 » à côté des gains sur l'écran de fin et proposition du pass à qui ne l'a pas (l.43) ; boutons d'au moins 44 px, contrôlés par `Kit/UI/Audit` (l.57). Bandeau d'inactivité en partie sur `Player.Idled` : Roblox déconnecte après 20 minutes sans entrée, et une partie Cauchemar en dure 40 à 52 à ×1 (MON-9, MON-19). Cinématique de boss : caméra dérivée du début du chemin, sans données par boss.

## 10. Pipeline des assets

**3D** (CON-2, CON-3). Recettes déclaratives au-dessus du `Constructeur`, noms `_Socle`, `_Tourelle`, `_Canon`, `_Neon`, `Bouche_Att`. Budgets : mob 300 triangles, tour 1 300, ultime 2 000, boss 4 000. Étalons tour, mob, boss validés par monde, puis planches contact. Spike `CreateAssetAsync` avant l'étape 7, avec accord, car il crée un asset (Q8) : si les couleurs survivent, l'import manuel disparaît. Le quota de 50 par 24 h ne vise que `generate_procedural_model`.

**Lots.** Essai à 20 FBX, puis montée, par file d'import. `execute_luau` lance `Configurer` en masse, range dans `ServerStorage.Assets`, contrôle le manifeste (nom, parties, ID chargé par `PreloadAsync`). Le jeu référence des noms, jamais d'ID. `Save to File` à chaque lot ; aucun asset en modération avant publication. Mini-boss : mob ×1,4 teinté, 0 modèle neuf. Bilan manuel global (import, produits, animations) : environ 160 actions contre 3 250.

**Décor.** Blender lit chemin et grille comme guide ; la map reste une entrée de config qui nomme un Model. `ControleMap` compare map posée et config (LAC-30).

**Panel.** À l'étape 7, harmoniser le skill `modele-3d-blender` : maîtres en `ServerStorage.Assets`, file d'import, conventions de noms (CON-2, CON-22).

**Images** (CON-20). 6 atlas 1024² rendus par Blender, environ 44 images avec skybox et textures. `upload_image` avec une URL 127.0.0.1 à essayer une fois ; sinon Asset Manager.

**Icône et vignettes** : rendus Blender, étape 13 (CONX-2).

## 11. Tests

1. **Lune, à chaque commit** : `purete.luau` (identifiants interdits dans `Noyau/`, `require` hors du dossier), noyau, déterminisme ×1/×2/×3, `valider_config.luau`, `Protocole` aller-retour et ≤ 900 o, `Valider` (NaN, inf, UTF-8), `Miroir` contre le vrai serveur (×1, ×2, ×3, latence, pertes, gel), `Recompenses`, `Migrations`, `Recus.Appliquer`, `Recus` (config qui lève : callback posé, réponse `NotProcessedYet` ; aucun `require` de `Config` ou `Profil` en tête de `Recus/init.luau`), `Session` (crash, écriture à issue inconnue, écriture en échec puis rappel du reçu avec crédit resté à 1, Granted perdu, deux serveurs, verrou expiré, retour rapide, départ pendant le chargement, arrêt serveur sans écriture en vol). Un test par triplet du catalogue d'effets.
2. **Playtest MCP par système**, mode forcé : console, capture avec `camera_position` et `look_at_position`, état lu par `DebugStudio`. `execute_luau` n'a pas le niveau de permission d'un script de jeu : seul un vrai playtest prouve qu'une API passe.
3. **Coop** : `StudioTestService:ExecuteMultiplayerTestAsync` (8 clients, plugin requis, non essayé). Essayer `execute_luau` en Edit, sinon plugin local déclenché par attribut, Server & Clients manuel en repli.
4. **Portes de stress** (CON-13) :
   - Porte 1, fin d'étape 4 : 200 blocs, 80 tours, ×3, 10 minutes, 4 clients avec leurs avatars. Débit, FPS, instances, chargement, mémoire Lua et nombre de connexions stables (l.189) ; Network Simulator pour les pertes.
   - Porte 2, après l'étape 7 : modèles réels, téléphone de référence (Q9), mémoire en Console développeur, coût de 560 parts par image en mélange et de 800 au pire cas. `StudioDeviceSimulatorService` sert aux captures, jamais à mesurer la mémoire.
5. **Client publié** (MON-2, CON-1), joué par l'utilisateur à 2 comptes, produits à 1 R$, vrais Robux : téléport aller-retour, verrou repris, téléport raté, achat puis départ immédiat, achat puis téléport, arrêt de serveur en partie, pass sur l'écran de fin. Claude relit ensuite les clés par `execute_luau`, à confirmer au premier essai.

**Simulateur** (`tools/balance_sim`). Il lit `etat` et n'agit que par `Partie.pousser` : un `refus` fait échouer le test. Bot appelé à chaque changement de phase puis tous les 20 pas. Profil : deck, achat `profondeur` ou `largeur` (ECO-11), placement `regroupe` ou `etale` (LAC-28), capacité dès que prête sur le groupe le plus dense, jamais `pret`. Cellules classées une fois par carte selon le chemin couvert. 12 cartes × 6 decks × 2 achats × 20 graines = 2 880 parties en placement regroupé, plus 1 440 en étalé sur Facile et Normal, soit 4 320 parties, 33 minutes au pire en séquentiel à 460 ms par partie, 66 avec la marge ×2 de §4.10. Une passe complète y ajoute le balayage ±10 % de PV (8 640), les decks tirés jusqu'à 50 gagnants sur 8 sous-maps (16 000 au moins), N = 2, 3 et 4 (8 640), les decks de progression et `ferme_moderee` : environ 38 000 parties, 5 h au pire en séquentiel. `balance_sim` découpe donc la passe par processus Lune, et une itération se limite aux 4 320 parties de base. Gagne : au moins 18 graines sur 20. Vies : médiane.

| Critère du cahier | Lecture retenue |
|---|---|
| l.166-167 Facile, Normal | Bandes du générique tenues sur les deux bots, jamais sur le meilleur : ≥ 80 vies, puis 30 à 80 vies. Aussi en placement étalé (ECO-11, LAC-28) |
| l.168 Difficile | Générique : défaite en vague k, 0,7 N ≤ k ≤ 0,9 N, sur les deux bots. Au moins 3 decks gagnent, chacun sur au moins un bot |
| l.169 Cauchemar | Seuls les decks qui contrent tous les traits gagnent, sur au moins un bot ; générique k < 0,6 N, sur les deux bots |
| l.170 Greedy | Bot : 1 tour d'attaque puis toutes ses éco ; perd avant v12 en Normal et plus ; le rapport donne le nombre d'éco, « sans objet » sous 4. Inverse : `ferme_moderee`, à 1 Ferme, bat le générique sur Difficile (ECO-6) |
| l.171 Diversité | Par sous-map, jamais poolé, Normal et Difficile, decks tirés jusqu'à `diversiteGagnantsMin` = 50 gagnants, plafond 60 % non-openers, 85 % openers, Cauchemar hors plafond (ECO-5) |
| l.171 35 $/DPS | Contrôle de config C5 et C6, $/DPS normalisé (ECO-4, LAC-01) |
| l.172 Progression | S1 Starter seule, S2 Starter + Rapide, puis 7e deck calculé, coût ≤ budget, sous 15 parties (ECO-7, OUB-3) |

Ajouts au rapport : vie de boss 20 à 45 s, chaque capacité déclenchée, part des défaites dues au boss et au mini-boss (OUB-2, ECO-19) ; cibles par tir de Zone et Chaîne ≥ 2,5 à partir de la moitié des vagues (OUB-1) ; monotonie Facile vers Cauchemar à B égal (ECO-2) ; poids de chaque trait, seuil `poidsTraitMin` = 0,9 pour compter dans « 4 traits » (ECO-18) ; $/DPS efficace à v = 1, 10, 20 avec au moins une tour achetée qui bat la Starter (ECO-21) ; minutes par partie, pièces par minute, sortie anticipée toujours sous la victoire à ×1, ×2, ×3 (MON-7, MON-19) ; cas sans tour à 0 pièce et deck minimal (MON-7) ; `p` d'un deck légitime à 1, Banque comprise (MON-8) ; N = 2, 3 et 4, 1 actif + 3 AFK (LAC-22, ECO-9, MON-8) ; résultat par bot et marge jusqu'à la falaise à ±10 % de PV (ECO-11, ECO-3) ; chaque tour du deck réellement posée avant la vague 10 (ECO-16). Quêtes et niveau comptent 0 pièce (ECO-22). `balance/report.md` tient un journal : chaque changement de config, sa raison, le critère visé (l.173).

## 12. Plan amendé

Chaque étape se termine par : playtest Studio + capture, `stylua` + `selene`, `/graphify`, ligne dans `CHANGELOG.md`, résumé en 3 lignes.

| Étape | Contenu | Boutons | Critère vérifiable |
|---|---|---|---|
| 2 | OK sur l'arborescence, les configs, Q1 à Q3 ; commit du dossier du jeu, sur accord, avant l'étape 3 (CON-22) | | OK écrit, noté dans `NOTES.md` ; dossier suivi par Git, `.rbxlx` compris |
| 1b, manuel | Propriétaire, publication privée, API Services, PlaceId et UniverseId dans `NOTES.md`, contrôle Script Sync. Spike par script jetable : téléport réservé vers la même place, aller-retour | Système | Téléport aller-retour réussi à 2 comptes. Si échec : 2 places (LAC-24), seuls `Mode` et une liaison changent |
| 3 | Noyau, horloge simulée, armure et traits, Partie à N joueurs, protocole, pools, silhouettes. Réglages de place | Système, Modèle 3D | `tools/tests/noyau/etape3.luau` joue Station Orbitale sans tour : 6 + v corps, fuites, défaite attendue. Même graine : même `empreinte` sous Lune et en Studio |
| 4 | Placement, ciblage, tours, gabarits, les deux caméras et leur bouton ; porte 1 | Système, UI | 4 modes de ciblage, amélioration, revente et bascule de caméra en playtest ; porte 1 tenue |
| 5 | Économie, HUD, écran de fin, calcul de récompense | UI, Système | Gains 225 / 432 / 788 / 1 620 sous Lune ; vitesse ×2 sans écart d'`empreinte` |
| 6a | Langage d'effets complet : perks, N5, boss, mécaniques (Trou Noir, lave, obscurité, courants, immersion) ; 57 tours et 12 sous-maps en données, chemins abstraits ; `VFX` et `Sons` en bouchons ; spirale d'Horizon recalée (F2) | Système | `contenu = "lancement"`, Validation 0 erreur, D7 reporté à l'étape 7, un test par triplet du catalogue |
| 6b | Simulateur, passe 1 : Espace sans art, 11 autres indicatives | Système | `balance/report.md` sur Espace, Q6 et Q7 tranchées |
| 7 | DA Espace, lots, VFX, sons, 4 boss ; passe 2 ; porte 2 | Modèle 3D, VFX, Animation, UI | Étalons validés, manifeste vert, porte 2 tenue sur téléphone |
| 8a | Profil, sous Lune d'abord | Système | Scénarios `Session` verts, 0 perte, 0 doublon |
| 8b | Hub, portails, Deck, boutique en pièces | UI, Système | Parcours complet avec `StoreMemoire`, puis store réel sous préfixe studio ; carte verrouillée avec sa condition, filtres, notification et flèche après S1, boutons ≥ 44 px |
| 8c, nouveau | Fiches, reçus deux modes, passes, ×3, Decks+ | Système, UI | Le pass acheté sur l'écran de fin s'applique sans rejoin, « ×2 » affiché à côté des gains ; checklist 5 du §11 |
| 9a | Coop en manche, `StudioTestService` | Système | 4 clients, prime partagée, vies communes, joueur qui part |
| 9b | Matchmaking et téléport, bouchon puis client publié | Système, UI | Téléport par file à 2 comptes, intrus renvoyé au hub |
| 10 | Terre puis Eau : données, modèles, art des mécaniques ; passe 3 sur 12 maps | Tous | Tous les critères de §11 sur 12 sous-maps |
| 11 | Tutoriel, mobile, perf finale | UI, Système | Tutoriel sans stat modifiée, phase tenue jusqu'à la fin de chaque étape ; 200 ennemis tenus sur le téléphone ; mémoire Lua et compte de connexions stables sur 10 minutes |
| 12 | `code-review`, `security-review`, Graphify final | | Aucun constat bloquant ouvert |
| 13, nouveau, manuel | Univers de test, API Services coupé en production, prix finaux, Dynamic Price Check, modération, RTBF, icône, questionnaire, sortie, évaluation | | Jeu public, aucun asset en attente |
| 14, après lancement | Cosmétiques (`Config/Cosmetiques`, type `Cosmetique`, `Accord.skin`, contrôle H5) ; quêtes et niveau si retenus. `Profil.skins` et `visuel(tourId, niveau, skinId)` réservés dès 8a | | |

Armure et bouclier entrent à l'étape 3, pas à l'étape 10 : Sentinelle, Lourde et Rapide en dépendent en Espace (LAC-43, CON-12). Les 12 chemins et grilles sont des données avant la première passe. Horloge simulée à l'étape 3, car cooldowns et DoT s'y écrivent (MON-10). Une place ou deux se tranche ici, pas aux étapes 8 ou 9 (MON-4). Publication privée à 1b, pas à la sortie (CON-1, MON-16). La sortie publique est une étape à part (CONX-2).

## 13. Arbitrages d'intégration

Contradictions entre spécialistes, tranchées ici. Les arbitrages 12 et 13 ont été rejoués sur le banc complet, `tools/banc/lancer.luau` : 0 erreur, 0 alerte, 108 mutations sur 108 refusées, luau-lsp strict 0 erreur.

| # | Contradiction | Tranché | Raison |
|---|---|---|---|
| 1 | Types dans `Noyau/` (moteur) ou `Config/` (données), `Stats` requérant `../Config/Types` | Un seul `Noyau/Types` | « Le noyau ne requiert rien hors de son dossier » devient un test d'une ligne |
| 2 | `Mobs/`, `SousMaps/<id>` (données) ou `Ennemis/`, `Maps/`, `Vagues/` (production) | Données | Une map reste une entrée (règle 6). `Palettes` dans `Mondes`, `Budgets` dans `Modeles` |
| 3 | Tour : `tid` (moteur) ou `slot` u8 (production) | `tid` u16 monotone | Compaction stable comme les ennemis, pas de liste de slots libres. CIBLE 4 o, débit recalculé : pire cas ×1 de 2,5 à 2,8 Ko/s |
| 4 | Placement : `{tour, cx, cz}` ou `(iDeck, cx, cy)` | `(iDeck, cx, cz)` | Jamais de chaîne du client, le moteur est en XZ |
| 5 | `Capacite(slot)` sans point visé | `Capacite(tid, cx?, cz?)` | Supernova et Kraken visent un point (LAC-13) |
| 6 | Événements sans op réseau : invocation hors entrée, unités, mécaniques, fin | Ops `INVOQUE`, `UNITE`, `MECANIQUE`, `FIN`, bit mini-boss dans SPAWN | Le client ne pouvait pas les rendre |
| 7 | PV ennemis à 10 Hz (moteur) ou aucun (production) | Aucun | Seule la barre de boss est exigée (l.58) |
| 8 | Déphasage dans `spawn` (moteur) ou dérivé de la graine (production) | `Mouvement.dephasage(graine, id)` | Pur, 0 octet |
| 9 | Remote `Hub` (production) utilisé aussi en partie | `Meta` | Le gain de fin passe par lui dans les deux modes |
| 10 | `Partage/Protocole` | `ReplicatedStorage/Protocole.luau` | Un dossier pour un seul fichier n'a pas de raison d'être |
| 11 | Gains : MON-7, LAC-20 et ECO-14 ajustés divergent | MON-7 | 0,0 % de sorties gagnantes sur 20 000 tirages ; `vaguesMin` devient inutile |
| 12 | Détection N3 sur Starter et Anti-air (LAC-12) contre générique sans détection (ECO-3, ECO-16, l.169) | Détection N3 sur Chaîne et DoT, portée +2 sur Starter et Anti-air | Le générique contient les deux : il aurait contré tous les traits sur Terre S3, Espace S4 et Eau S4. Règle aussi LAC-39 contre LAC-12 : Chaîne remonte de 37,3 à 45,1 $/DPS avec perk. La Chaîne étant Rare, le trou Caché des S3 se comble dans le budget de progression (OUB-3) |
| 13 | Eau S3 : Immergé + Blindé + Rapide (LAC-09 ajusté) contre ECO-16 et ECO-18 | Immergé + Blindé + Caché | Avec le générique d'ECO-16, la Charge de Profondeur couvre l'immergé : il gardait le seul trou « rapide », le même que `mono` et `zone`. Le motif du verdict, le Sniper du générique de LAC-28, ne vaut plus |
| 14 | Vitesse coop : minimum (LAC-21), vote (MON-10), unanimité (CON-15) | Minimum, sans champ de config | Le minimum vaut l'unanimité, sans minuteur ni écran. `regleVitesse` et `VoteVitesse` supprimés |
| 15 | Retour de joueur : `joueurRevient` (moteur, LAC-23) ou pas de reprise (MON-9) | Pas de reprise | L'idempotence par `enCours` casse avec la reprise |
| 16 | Participation : `degatsUtiles` (ECO-23) ou argent (MON-8) | Argent | Confirmé sans réserve, et ne punit pas la Banque si `p` est testé. Champ supprimé |
| 17 | Remotes VFX créées par `Reseau.Initialiser` (MON-11 ajusté) ou aucun canal VFX (production) | Aucun | `Evenements` lit le flux ordonné ; `Diffusion` seul crée les remotes S→C |
| 18 | `ids.test` lu en Studio (données) contre univers unique jusqu'à l'étape 13 (CON-1 ajusté) | Studio lit les ids de l'univers ouvert | L'univers privé de 1b est `production` ; `test` naît à l'étape 13 |
| 19 | Fiche Deck : $/DPS normalisé (LAC-38) ou réel (LAC-01 ajusté) | Réel | Sinon le calcul à l'écran est faux en Terre (l.63). Le normalisé reste à `Validation` |
| 20 | Diversité par monde (LAC-29) ou par sous-map (ECO-5 ajusté) | Par sous-map | Poolés, les plafonds ne peuvent pas se déclencher |
| 21 | Mini-boss hors du pool (banc) ou mob le plus lourd du pool (LAC-08) | Dans le pool | Sinon un trait non annoncé entre en Facile |
| 22 | `Stats` calcule gains et cellules (données) | `Recompenses.calculer`, `Grille.cellulesPosables`, `Chemin.longueur` | Un calcul, un propriétaire. `Validation` les appelle |
| 23 | `fileDelaiS` dans `Coop` | Dans `Matchmaking` | Il ne sert qu'à la file |
| 24 | Coop : PV × N (ECO-9) ou k(N) = 1 / 1,75 / 2,5 / 3,25 (LAC-22) | k(N), recalé par bot coop | Un groupe de rencontre reste un peu plus à l'aise que le solo. Un groupe coordonné peut atteindre ×5,2 à N = 4 (ECO-9) : le bot coop tranche à l'étape 9a |
| 25 | Restauration : commande serveur livrée (MON-12, MON-15) ou aucun outil (Admin sans point d'entrée) | Rien au lancement, `Admin` écrit au premier cas réel, depuis la console serveur | Pas de code mort ni de porte privilégiée ; Studio exigerait API Services sur le jeu public, déconseillé par la doc |
| 26 | Départ coop dans `BilanJoueur` : `coop` ou `multDepart` | `coop` | Le même champ porte `p = 1` en solo, et `departCoop` reste une valeur de config |
