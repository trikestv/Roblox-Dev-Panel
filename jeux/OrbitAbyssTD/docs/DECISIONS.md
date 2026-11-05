# OrbitAbyssTD : décisions

Ce document liste ce qui attend votre réponse, ce qui s'écarte du cahier et tout ce qui a été fixé par défaut. Le reste est dans `docs/ARCHITECTURE.md` et `docs/SCHEMA_CONFIGS.md`.

Réponses de l'utilisateur le 2026-11-01 : Q1 A, Q2 A, Q3 les deux caméras au choix par un bouton, Q4 groupe. Les autres questions attendent leur échéance, et le travail avance avec la recommandation tant qu'elle ne bloque rien.

## 1. Questions

14 questions, classées par échéance : seulement ce qui change le jeu, l'argent ou votre travail manuel.

| # | Question | Échéance |
|---|---|---|
| Q1 | Acceptez-vous les écarts au cahier ? | OK de l'étape 2 |
| Q2 | Une paire perk et ultime par gabarit, ou 57 paires ? | OK de l'étape 2 |
| Q3 | Caméra et avatars en partie | OK de l'étape 2 |
| Q4 | Compte personnel ou groupe | Étape 1b |
| Q5 | Langue source | Étape 5 |
| Q6 | Durée d'une partie | Avant l'étape 6b |
| Q7 | Boss qui fuit, solidité du boss | Avant l'étape 6b |
| Q8 | Essai de `CreateAssetAsync` | Avant l'étape 7 |
| Q9 | Téléphone de référence | Avant la porte 2, étape 7 |
| Q10 | Quêtes et niveau joueur | Avant l'étape 8a |
| Q11 | Audience | Avant l'étape 8a |
| Q12 | Vente des tours en Robux | Avant l'étape 8c |
| Q13 | Prix de la vitesse ×3 et de Decks+ | Avant l'étape 8c |
| Q14 | Jouer entre amis | Avant l'étape 9b |

### Q1. Écarts au cahier

- **Question** : acceptez-vous les écarts de la section 2 ? Le `CLAUDE.md` du jeu impose que toute divergence soit tranchée avec vous.
- **Options** : A, tout accepter ; B, accepter sauf les numéros que vous refusez.
- **Réponse** : A, les 28 écarts sont acceptés (2026-11-01). E2, E4 et E27 sont portés dans le `CLAUDE.md` du jeu.
- **Impact** : chaque écart est motivé par un constat. Un écart refusé revient au texte du cahier, avec le défaut que le constat décrit.
- **Échéance** : OK de l'étape 2. Sans lui, pas d'étape 3.

### Q2. Perks et formes ultimes

- **Question** : « perk unique » (l.94) veut-il dire une paire perk et ultime par gabarit, déclinée dans les 3 mondes, ou 57 paires différentes ? Le tableau proposé est dans `SCHEMA_CONFIGS.md` §6.2. Votre réponse couvre aussi les fiches de mobs et l'affectation des mobs aux sous-maps, `SCHEMA_CONFIGS.md` §6.4 et §6.5 (CONX-5).
- **Options** : A, 19 paires, chaque tour gardant son nom et son visuel ; B, 57 paires.
- **Réponse** : A, avec le tableau proposé (2026-11-01 ; LAC-12, CON-7). La détection N3 y est sur Chaîne et DoT, pour que le deck générique puisse perdre comme l'exige l.168-169.
- **Impact** : B ajoute 38 paires à concevoir, tester et équilibrer. Les 114 modèles et leurs effets restent dus dans les deux cas. Les 3 capacités actives des Légendaires et les 24 capacités de boss sont à valider avec ce tableau (`SCHEMA_CONFIGS.md` §6.2 et §6.3).
- **Échéance** : OK de l'étape 2. Le simulateur ajustera ensuite les valeurs, pas la structure.

### Q3. Caméra et avatars en partie

- **Question** : en partie, voit-on les avatars ?
- **Options** : A, caméra orbitale bornée, aucun personnage ; B, avatars sur la carte, caméra libre.
- **Réponse** : les deux, au choix du joueur par un bouton (2026-11-01). Orbitale par défaut ; design dans `ARCHITECTURE.md` §9.
- **Impact** : le personnage existe toujours en partie, chargé par `LoadCharacterAsync` comme au hub. `CharacterAutoLoads = false` et `StreamingEnabled = false` restent valables, une seule scène vivant dans Workspace. Le sol du décor doit porter un avatar, et 4 personnages s'ajoutent aux budgets de CON-17, mesurés à la porte 1.
- **Échéance** : OK de l'étape 2.

### Q4. Propriétaire du jeu

- **Question** : le jeu est-il publié sous votre compte ou sous un groupe ?
- **Options** : A, compte personnel ; B, groupe.
- **Réponse** : B, un groupe (2026-11-01). Le groupe reste à désigner à l'étape 1b.
- **Impact** : revenus Robux, propriété des assets et des fiches produits. À décider avant tout upload, car assets et fiches appartiennent au créateur de l'expérience.
- **Échéance** : étape 1b, juste après le OK.

### Q5. Langue source

- **Question** : dans quelle langue écrire les textes du jeu, environ 350 clés ?
- **Options** : A, français, traduction automatique de Roblox pour le reste ; B, anglais.
- **Recommandation** : A : vous relisez tout, et l'UI est testée avec la traduction automatique (CONX-8, OUB-6). B touche directement plus de joueurs.
- **Impact** : une valeur, `Textes.langueSource`, et le contenu de `Config/Textes`. Le schéma ne change pas.
- **Échéance** : étape 5, premiers textes d'UI.

### Q6. Durée d'une partie

- **Question** : quelle durée visez-vous par difficulté à ×1 ? Le cahier n'en donne pas, et elle fixe les pièces par minute et la valeur du ×3 (MON-19).
- **Options** : A, le rythme que donnent les défauts ; B, des parties plus courtes.

| Difficulté | A à ×1, calculé | A à ×3 | B, cible à ×1 |
|---|---|---|---|
| Facile | 17 à 24 min | 6 à 8 min | 12 min |
| Normal | 22 à 30 min | 7 à 10 min | 15 min |
| Difficile | 28 à 37 min | 9 à 12 min | 20 min |
| Cauchemar | 40 à 52 min | 13 à 17 min | 30 min |

- **Recommandation** : A pour la première passe, à revoir sur le rapport.
- **Impact** : avec A, les cibles de l.42 donnent 1 h 25 de jeu à ×1 pour une Commune, 6 h 40 pour une Légendaire, et environ 31 h pour une collection complète à ×1, en Cauchemar seulement. Le pass ×2 divise le grind par deux. B se règle par délais et espacements, sans code.
- **Échéance** : avant l'étape 6b. Calcul : préparation 20 s, pause 10 s, espacement 2,5 → 0,6 s, chemin de 316 studs ; borne basse si les mobs meurent à mi-chemin, borne haute s'ils vont au bout.

### Q7. Boss qui fuit, solidité du boss

- **Question** : un boss qui atteint la sortie fait-il perdre la partie ? Et si le simulateur mesure un boss tué trop vite, puis-je monter son ×6 ?
- **Options** : fuite : A, défaite (100 vies) ; B, -20 vies. Solidité : C, ×6 reste fixe ; D, hausse permise jusqu'à ×12 si la vie de boss passe sous 20 s.
- **Recommandation** : A et D. Avec B, on peut battre une sous-map sans battre son boss : le seuil bouge de moins de 6 % de ×6 à ×80 (ECO-10). Le boss ne pèse aujourd'hui que 11 à 19 % des PV de sa vague (ECO-19), mais ×6 est écrit à l.131, donc toute hausse passe par vous (OUB-2).
- **Impact** : le poids du boss dans la difficulté, et un écart à l.131 si D joue.
- **Échéance** : avant l'étape 6b.

### Q8. Essai de `CreateAssetAsync`

- **Question** : puis-je créer un mesh de test sur votre compte, pour vérifier si les couleurs survivent à une création sans dialogue ?
- **Options** : A, oui, un seul asset ; B, non, import FBX par lots.
- **Recommandation** : A. Si les couleurs de sommets survivent, l'import manuel disparaît (CON-2) ; sinon rien n'est perdu.
- **Impact** : votre travail à l'étape 7. Sans cet essai, la file d'import garde le bilan manuel global à environ 160 actions (import, produits, animations), contre 3 250 modèle par modèle.
- **Échéance** : avant l'étape 7. Studio ne le permet peut-être pas par `execute_luau` : repli sur un plugin local.

### Q9. Téléphone de référence

- **Question** : quel téléphone sert de référence ? Les budgets mobile n'ont aucun plafond officiel, et Studio ne mesure pas la mémoire d'un appareil (CON-17).
- **Options** : le téléphone le plus modeste auquel vous avez accès, de préférence Android 2 à 4 Go.
- **Recommandation** : noter modèle et mémoire dans `NOTES.md`.
- **Impact** : sans lui, la porte 2 ne se ferme pas, et vous jouez ce test vous-même.
- **Échéance** : avant la porte 2, étape 7.

### Q10. Quêtes et niveau joueur

- **Question** : l.28 cite quêtes et niveau joueur, sans règle ni étape. Les voulez-vous au lancement ?
- **Options** : A, reportés à l'étape 14, champs réservés dans le profil, 0 pièce ; B, au lancement : niveau cosmétique, 3 quêtes par jour et par monde à 75 pièces (LAC-26).
- **Recommandation** : A (MON-20, CONX-4, ECO-22).
- **Impact** : B ajoute une étape et une source de pièces de 225 par jour et par monde, à compter dans le grind du simulateur.
- **Échéance** : avant l'étape 8a, qui fige le profil.

### Q11. Audience

- **Question** : à qui s'adresse la sortie ? Sans évaluation, le jeu reste limité aux 16 ans et plus (CONX-2).
- **Options** : A, sortie 16+, puis évaluation pour ouvrir aux moins de 16 ans ; B, ouverture immédiate par dépôt de 50 000 R$ remboursables ; C, 16+ seulement.
- **Recommandation** : A. Conditions d'ouverture aux moins de 16 ans : compte vérifié, 2FA, questionnaire complet, 1 000 R$ remboursables ou abonnement de 2 mois, puis 250 parties uniques de joueurs engagés 16+ en 60 jours.
- **Impact** : public touché et délai de revenus. L'âge du compte créateur est vérifié pour toutes les audiences (MON-16).
- **Échéance** : avant l'étape 8a. La sortie elle-même est à l'étape 13.

### Q12. Vente des tours en Robux

- **Question** : comment vendre les 51 tours payantes ?

| Option | Fiches | Invite Roblox | Coût |
|---|---|---|---|
| A, 51 produits, saisie manuelle | 54 | Nomme la tour | 51 fiches à saisir, avec l'extension Chrome à essayer d'abord, sur accord |
| B, 51 produits créés par script | 54 | Nomme la tour | Exception à la règle du panel : Open Cloud en bêta, clé limitée à `developer-product:write` |
| C, 4 bons par rareté | 7 | « Bon Rare », la tour affichée par l'UI avant l'invite | Écran de solde, ventes lues par `AnalyticsService:LogEconomyEvent` |
| D, 51 passes | 54 | Nomme la tour | Contredit l.40, sans reçu à traiter |

- **Recommandation** : C, bons globaux (MON-3, CON-14). Variante : 12 bons par monde si l'isolation de l.28 doit aussi couvrir les bons. Bons `unlisted`, jamais convertis en pièces (MON-6).
- **Impact** : votre saisie, la lisibilité de l'achat, et un écart à l.40 si C. Un seul champ de config et la liste des fiches changent. Skins hors des bons, décision séparée à l'étape 14.
- **Échéance** : avant l'étape 8c.

### Q13. Prix de la vitesse ×3 et de Decks+

- **Question** : le cahier ne les fixe pas (LAC-25). Acceptez-vous aussi le statut de ×3 ? Il donne +46 à 50 % de pièces par heure sur le ×2 gratuit, et ×6 contre ×1 avec le pass Revenus ×2 : aucune stat, mais du temps vendu, à accepter explicitement (MON-10).
- **Options** : A, ×3 à 299 R$, Decks+ à 199 R$ pour 3 presets de plus par monde ; B, vos prix.
- **Recommandation** : A pour commencer, Revenus ×2 restant à 800 R$ (l.43). ×3 reste payant et se présente comme un gain de temps.
- **Impact** : revenus. Prix modifiables sur les fiches sans toucher au code, Managed Pricing étant actif par défaut sur les passes (MON-14). Pour une grille plus cohérente que celle du cahier, MON-21 propose 49 / 125 / 299 / 749 R$ ; le cahier est gardé au lancement.
- **Échéance** : avant l'étape 8c.

### Q14. Jouer entre amis

- **Question** : l.187 dit « matchmaking par sous-map » : prévoit-on un départ groupé entre amis ?
- **Options** : A, file par sous-map seulement ; B, groupe au hub : inviter, partir ensemble.
- **Recommandation** : B : un ticket de file porte déjà plusieurs joueurs, il reste un écran et une intention. Pour un jeu coop, c'est le cas d'usage courant (LAC-23).
- **Impact** : un écran de plus à l'étape 9b. Sans groupe, deux amis ne sont réunis que s'ils entrent ensemble dans la file et que rien d'autre ne les sépare.
- **Échéance** : avant l'étape 9b.

## 2. Écarts au cahier

Votre accord (Q1) couvre cette table. Une fois validés, les écarts sont notés dans `NOTES.md`, et les E2, E4 et E27 dans le `CLAUDE.md` du jeu.

| # | Ligne | Le cahier | Retenu | Raison | Constats |
|---|---|---|---|---|---|
| E1 | l.8, l.177 | `stylua src`, `selene src` | `jeux/OrbitAbyssTD` | Script Sync impose `jeux/<Jeu>/<Service>/`, déjà noté | CON-22 |
| E2 | l.7 | Graphify après chaque mise à jour | Par commit ou par lot, en `--update`, `.graphifyignore` ; une passe d'équilibrage = une passe en fin de série | Environ 670 passes sinon, dont une par asset | CON-21 |
| E3 | l.16, l.18, l.179 | `run_code`, `insert_model`, structure Rojo | MCP officiel de Studio, Script Sync ; Rojo pour le sourcemap, jamais `rojo serve` | Outils cités périmés ou incompatibles avec Script Sync | CONX-7, CON-22 |
| E4 | l.11, l.177 | Playtest MCP après chaque système | Sauf ce qui sort de Studio : tests Lune, puis checklist sur client publié, à 2 comptes | Téléport et reprise de verrou ne se testent pas en Studio | MON-2, CON-1, OUB-4 |
| E5 | l.19 | Skills `roblox-*`, `review` | `roblox-ui` et `roblox-user-interfaces` disponibles, chargés aux étapes UI. Les autres absents : constats écrits comme référence (`docs/audit/`), tests Lune, `code-review` et `security-review` | Le plugin n'est pas installé ; il ne changerait pas ces exigences | MON-17, CONX-7 |
| E6 | l.28 | Quêtes et niveau joueur | Reportés à l'étape 14, si Q10 = A | Aucune règle au cahier, source de pièces non chiffrée | MON-20, CONX-4, ECO-22 |
| E7 | l.40 | Tours en Developer Products | Bons par rareté, si Q12 = C | 7 fiches contre 54 | MON-3, CON-14 |
| E8 | l.42 | Gain `30 + 6 × vagues survécues`, +50 % si victoire | Base de 30 et +50 % réservés à la victoire ; défaite, abandon ou départ : `6 × vagues validées × récompense`. Victoires inchangées | La défaite volontaire et la sortie à v = 3 battaient la victoire en pièces par minute. Sur 20 000 tirages : 77 % avant, 0 % après | MON-7, ECO-14, LAC-20 |
| E9 | l.32, l.42 | Tout joueur présent touche le gain | En coop, participation `p`, bonus de victoire et déblocage si `p ≥ 0,5` et présent à la fin ; un absent reçoit le barème de défaite. Partie à 1 joueur : `p = 1` | Un AFK portait un compte neuf et touchait tout | MON-8, MON-9, ECO-23 |
| E10 | l.43 | `UserOwnsGamePassId` | `UserOwnsGamePassAsync` | L'API citée n'existe pas (vérifié dans Studio) | MON-13 |
| E11 | l.44 | Reçu enregistré avant d'accorder la tour | Contenu et `PurchaseId` dans le même `UpdateAsync` | Dans l'ordre du cahier, un simple départ pendant le traitement perd la tour payée, sans aucune panne | MON-1 |
| E12 | l.44 | Remboursement impossible à exploiter | Reformulé : un achat remboursé ne peut être ni transféré ni revendu. Aucun détecteur | Aucun signal n'existe pour un Developer Product | MON-15 |
| E13 | l.48, l.56 | Lighting `Future`, brouillard, appliqués au chargement | `LightingStyle = Realistic` et `PrioritizeLightingQuality = true` réglés dans la place ; Atmosphere, Bloom, ColorCorrection par sous-map ; brouillard par `densite` et `voile` | `Technology` n'est pas scriptable, l'équivalence reste à vérifier par capture | LAC-44, CONX-7 |
| E14 | l.65 | Prime `ceil(PV max / 5)` | Sur le PV sans facteur | Sinon la prime suit le facteur et les coûts non | ECO-1, LAC-02 |
| E15 | l.75 | Sniper : perce 3 ou détection | Détection dès le N0, perce 1, perce 3 au N3 | Aucun choix du joueur n'est prévu, et l.138 veut la détection | LAC-16 |
| E16 | l.79 | DoT cumulable sur plusieurs cibles | Option A : aussi empilable sur une cible, 3 piles | C'est la seule lecture qui donne les ~9 DPS et ~80 $/DPS écrits. Sinon 173 $/DPS. `piles = 1` rétablit le texte | ECO-8, LAC-33 |
| E17 | l.94 | Perk unique | Une paire par gabarit, si Q2 = A | 149 entrées sans valeur au cahier | LAC-12, CON-7, CONX-3 |
| E18 | l.123 | Perce-Blindage -5 armure | -5 à l'échelle Monde 1, donc affiché -11 en Terre | Il se compare à une armure affichée 6,6 : tout ce qui est à l'échelle suit le facteur | ECO-15, contre LAC-05 |
| E19 | l.131 | Le boss apparaît à la dernière vague | Après le dernier corps, hors des 6 + v | En tête, il est doublé par ses mobs à 4 studs/s | LAC-08 |
| E20 | l.170 | Greedy : 4+ économies avant v8 | Bot : 1 tour d'attaque puis toutes ses éco. « Sans objet » sous 4 éco. Critère inverse ajouté | 4 éco avant v8 ne se paient qu'en renonçant à la défense, le critère ne testait donc pas l'économie | ECO-6, LAC-28 |
| E21 | l.171 | Diversité : 60 % des decks gagnants | Par sous-map, Normal et Difficile, 50 gagnants, 60 % ou 85 % pour les openers, Cauchemar hors plafond | Impossible par carte avec 6 decks, vide au global | ECO-5, LAC-29 |
| E22 | l.171 | Aucune tour sous 35 $/DPS | $/DPS normalisé par le facteur, tours à DPS défini, contrôle de config. L'écran garde le $/DPS réel | Sinon faux en Terre et en Eau | LAC-01, ECO-4 |
| E23 | l.172 | Grind sous 15 parties | Ajout d'un 7e deck calculé, coût ≤ budget | Le budget ne paie aucun deck gagnant prévu | OUB-3, ECO-7 |
| E24 | l.178-190 | 12 étapes | Ajouts 1b, 6a, 6b, 8a à c, 9a et b, 13, 14. Armure dès l'étape 3 | Publication, sortie, passes et ×3 absents ; simulateur avant ses boss ; armure après ses tours | LAC-43, CON-12, CON-13, CON-1, MON-18, CONX-2, OUB-4, CON-14 |
| E25 | l.189 | 200 ennemis max à l'écran | 200 vivants, les apparitions attendent à l'entrée | Le simulateur doit appliquer la même règle | CON-10 |
| E26 | l.192 | Skins, effets de tir au lancement | Schéma réservé, contenu à l'étape 14, Robux seulement | Aucune étape ne les prévoit | LAC-41, MON-18 |
| E27 | l.12 | Ajouter une tour ou une map = ajouter une entrée | Tour : une entrée, ses textes, ses modèles, son icône, sa ligne `IdsPublies`. Map : un fichier, une ligne dans `init`, une entrée `Boss`, des textes, un décor nommé (`SCHEMA_CONFIGS.md` §8) | Lune et Studio n'ont pas de listage commun ; un modèle, une icône et un décor restent des assets | CON-11 |
| E28 | l.59 | Son et VFX distincts par tour | Distinct = reconnaissable par la forme, la couleur et le son : environ 30 bases de tir et des familles de VFX, déclinées en 57 profils | Sinon 180 recettes pour 10 dans le kit, et 146 à 227 sons | CON-5, CON-4 |

## 3. Valeurs par défaut

Tout ce que le cahier ne définit pas. Chaque valeur vit en config et se change sans code, sauf mention contraire. Valeurs de jeu : point de départ du simulateur.

### Temps et vagues

| Sujet | Valeur | Source |
|---|---|---|
| Pas de simulation | 0,05 s, ×2 et ×3 = 2 ou 3 pas | LAC-21, MON-10 |
| Cycle | Préparation 20 s, pause 10 s, pas de chevauchement, « Prêt » sans prime | LAC-19 |
| ×2, ×3 | ×2 gratuit, ×3 par pass, aucun effet sur les gains | LAC-21 |
| Cinématique | Temps gelé 3 s réelles, passable en solo seulement, sans cinématique pour un mini-boss | CON-18 |
| Loi de vague | Espacement interpolé 2,5 → 0,6 s, fin de vague ; durée et minuteur balayés | ECO-17, LAC-07, ECO-2 |
| Rampe de difficulté, cash par difficulté | Désactivés ; balayés si la loi ne suffit pas, `β` 0,15 | ECO-2, ECO-3, LAC-07 |
| Composition | 12 profils pondérés, générateur à graine | CONX-5, LAC-09 |
| Parts par trait | Départ ECO-3, pas de « 40 % dominant » | ECO-3 |
| Plafond d'ennemis | 200 vivants, invocations comptées, `maxVivants` 40 | CON-10 |
| Part d'essaim | 1/4 maximum | CONX-5 |
| Tutoriel | Station Orbitale, vagues 1 à 3 sans trait, première partie solo, phase tenue jusqu'à la fin de chaque étape, bouton Passer, désactivé en coop | LAC-40 |

### Combat

| Sujet | Valeur | Source |
|---|---|---|
| Facteur de monde | Affichage seulement, le pas reste à l'échelle Monde 1 | LAC-05, décision de départ |
| Armure | `A0 × 1,06^(v-1)` ; 3 pour Sentinelle, Rhino, Tortue ; boss 0, 1 ou 6 | LAC-04, CON-15 |
| Plancher de dégâts | 20 % du brut | LAC-04 |
| Ordre des modificateurs | Type, bouclier, armure, débuff, bouclier PV, PV | LAC-04, LAC-11 |
| Bouclier | Trait : ×0,5 en zone, retiré par Brouilleur. Boss : PV temporaires, ×3 par Brouilleur | LAC-11 |
| Montée de niveau | `partDegats` par gabarit, surplus de cadence en dégâts, plancher 0,05 s | ECO-12, LAC-14, CON-15 |
| Valeurs par niveau | Ralenti 35 à 55 %, étourdi 0,8 à 1,6 s, débuff et buff 15 à 30 %, boss 8 à 16 %, Piège géométrique | LAC-14 |
| Détection | `revele` sur soi, ou aura valable pour tous les joueurs | LAC-16 |
| Phase | Cycle 6 s, 4 s en surface, 2 s immergé, déphasage par (graine, id) | LAC-17 |
| Volants | Même chemin, ×2 anti-air, ×0,5 autres, DoT compris ; Piège et invoqué sans effet | LAC-32 |
| Ciblage | 4 modes, départage par id, recalcul à chaque tir, portée en XZ | LAC-32 |
| Multi-cibles | Contrôle 3 cibles, Étourdissement 1, rebond 12 studs, perce 24 studs | LAC-33 |
| Cumuls | Plus forte valeur et durée la plus longue, immunité boss 3 s, ratio 8/15, vitesse min 20 % | LAC-34 |
| Tick PV | 0,5 s, DoT et régénération | ECO-8, CON-16 |
| Essaim | ×3, PV ÷4 du cahier, 1 vie par unité. ÷3 à tester | ECO-18, LAC-06 |
| Régénération | 2 %/s du cahier. 8 à 12 %/s à tester | ECO-18 |
| Contre Essaim du DoT | Gardé, jugé sur la table de poids des traits ; `cible = rayon` l'élargirait sans code | ECO-8, ECO-18 |
| Surkill | Perdu ; compteurs par tour pour le $/DPS efficace | ECO-21 |
| Écarts ±15 % | Aucun au premier passage, plafond Rapide +8 %, Légendaire +4 % | LAC-39 |

### Mobs, boss, tours

| Sujet | Valeur | Source |
|---|---|---|
| Fiches des 24 mobs | `SCHEMA_CONFIGS.md` §6.4 | LAC-06 |
| Vies par fuite | 1 à 4 selon le mob, 2 pour un normal | LAC-06, ECO-10 |
| Mini-boss | Mob le plus lourd du pool, PV ×3, vitesse ×0,8, 20 vies à caler, modèle ×1,4 teinté, multiples de 10 sauf la dernière | LAC-08, CON-3 |
| Boss | PV de base 10, ×6, vitesse 4 ; 2 capacités en seuils de PV | LAC-08, LAC-10 |
| Contre 1, Contre 2 | Fiches LAC-03, 800 et 1 000 $ | LAC-03, CONX-3 |
| Capacités actives | Disponibles après 15 s, cooldown 45 s, Supernova ×6, Kraken ×2 sur 5 ennemis, Titan 1,5 s | LAC-13 |
| Invocateur | Rayon 12, unité vers l'entrée à 6 studs/s, vie 20 s, 3 par joueur, 24 alliés au total | LAC-15, CON-19 |
| Piège | Premier ennemi terrestre touchable, mono, armure appliquée, recharge en début de vague, 1 par cellule | LAC-31 |
| Mécaniques Cauchemar | Horizon, Volcan, Fosse, `SCHEMA_CONFIGS.md` §6.5 | LAC-18 |
| Plafonds | 20 tours, Pièges vides compris, unités exclues ; 6 éco dont 2 Banques ; Légendaire reposable, cooldown conservé | LAC-35 |
| Revente | `floor(0,4 × investi)`, à tout moment, confirmation au-delà de 1 000 $ | LAC-36 |
| Fin de vague | Photo du cash, intérêts, bonus, Fermes ; plafond par Banque ; Ferme sous la lave sans paie | LAC-37 |
| Banque | Plafonds du cahier. 210 à 2 200 $ à tester, elle est dominée par la Ferme | ECO-13 |

### Géométrie

| Sujet | Valeur | Source |
|---|---|---|
| Unités | Studs ; grille de 4 studs ; 240 cellules posables minimum | LAC-30, LAC-23 |
| Emprise | 1 cellule, Lourde et Légendaire 2 × 2 | LAC-30 |
| Chemin | Une entrée, une sortie, 300 à 340 studs, largeur 8, transit 30 à 50 s | LAC-30 |
| Densité | Espacement de fin 0,6 s : 4,8 studs entre mobs, 3 cibles au rayon 6 ; alerte G9 | OUB-1, ECO-10 |

### Coop

| Sujet | Valeur | Source |
|---|---|---|
| PV | k(N) = 1 / 1,75 / 2,5 / 3,25, N figé par vague, à recaler avec un bot coop | LAC-22, ECO-9 |
| Prime | Partagée à parts égales entre actifs ; bonus, Ferme et Banque par joueur | LAC-22, ECO-9 |
| AFK | Aucune intention depuis 3 vagues : absent | LAC-23 |
| Départ | Tours actives et figées, gain de défaite, `departCoop` 0,5, 1 supprimerait la dissuasion | MON-9, MON-8 |
| Reprise | Pas en v1 | MON-9 |
| Vitesse | Plus petite demande des actifs, ×3 dès qu'un présent a le pass | LAC-21 |
| File | Par sous-map, mondiale, 30 s ou 4 joueurs, tous les membres ont débloqué | LAC-23, MON-8 |

### Méta

| Sujet | Valeur | Source |
|---|---|---|
| Vagues validées | ≥ 50 % de kills | MON-7 |
| Profil | Schéma v1, clé `User_<id>`, 1 000 reçus FIFO | MON-12, LAC-27 |
| Session | Autosave 60 s, verrou 180 s, attente 200 s, `BindToClose` 30 s | MON-5 |
| Pass | Relu à chaque join, relecture avant paiement, complément unique sur l'écran de fin | MON-13 |
| Prix affichés | `GetProductInfoAsync`, jamais la config | MON-14 |
| Bon inutile | Reste en solde, aucune conversion en pièces | MON-6 |
| Double achat | Refus avant invite ; reçu arrivé quand même : bon crédité | LAC-25, MON-6 |
| Decks | 1 à 5 tours distinctes, 3 presets sans nom libre, Decks+ = presets, figé au lancement, alerte UI sans tour ≤ 600 $ | LAC-38 |
| Boutique | Visible une fois le monde débloqué, achats de tours au hub ; Rapide jamais vendue, récupérée après S1 ; passes aussi sur l'écran de fin, carte statique | LAC-25, MON-16 |
| Aléatoire payant | Aucun, cosmétiques compris ; aucun appel `PolicyService` au lancement | MON-16 |
| Bonus de 1re victoire | Non retenu. Revient vers vous si le grind dépasse 15 parties | ECO-7 |
| Cosmétiques | Robux seulement, par tour, hors `worlds`, 99 à 299 R$ | LAC-41 |
| Prix Robux des tours | Cahier gardé au lancement, ordre d'achat suivi | MON-21 |
| Intentions | 10/s en partie, 2/s au hub, seaux par intention, jamais de kick automatique | LAC-42, MON-11 |
| Environnements | Univers unique privé jusqu'à l'étape 13, API Services actif ; préfixes de store | CON-1, MON-2 |
| Topologie, repli | 2 places si le spike 1b échoue | LAC-24 |

### Art et rendu

| Sujet | Valeur | Source |
|---|---|---|
| Palette de traits | Normal blanc, boss rouge, caché translucide, volant en contour ; bouclier bleu, régénération vert, essaim orange, immergé teal ; 2 traits : rendu du premier, contour du second ; validés par capture | l.58, LAC-44, CONX-6 |
| Polices | FredokaOne et GothamBold, disponibles (vérifié dans Studio) | l.57 |
| Animation | 0 clip publié, marcheurs à 4 pièces maximum, étalon Pillard | CON-6, OUB-5 |
| VFX | Pool de tir, familles d'événement par recettes, 0 `Instance.new` en manche | CON-5, CON-9 |
| Son | Creator Store d'abord, 83 IDs, environ 250 écoutes, RMS normalisé | CON-4 |
| Quotas | Étiquettes 24 mobile, 64 PC, 30 tirs visibles/s PC, 10 mobile, paliers Haut, Moyen, Bas | CON-16, CON-17 |
| 3D | Recettes, budgets 300 / 1 300 / 2 000 / 4 000 triangles, étalons puis planches | CON-3, CON-2 |
| Assets | `ServerStorage.Assets`, copiés pour le monde joué, icônes par atlas | CONX-1, CON-20, CON-22 |
| Réseau | Lots 10 Hz, compteurs 4 Hz, resync 1 Hz, tours rendues par le client | CON-8, CON-9, CON-13 |

### Simulateur

| Sujet | Valeur | Source |
|---|---|---|
| Decks | Générique sans détection ni contre ; 5 decks, plus le contre par sous-map, plus le 7e calculé ; `ferme_moderee` pour le critère inverse | ECO-16, LAC-28, OUB-3, ECO-6 |
| Bots | 2 achats, 2 placements ; « perd » sur les deux, « gagne » sur au moins un, bandes du générique sur les deux | ECO-11, LAC-28, ECO-3 |
| Graines | 20 par cas, gagne à 18, vies en médiane, balayage de PV ±10 % | LAC-28, ECO-11 |
| Lectures des critères | `ARCHITECTURE.md` §11 | LAC-29 |
| Boss | Vie médiane 20 à 45 s, capacités déclenchées | OUB-2, ECO-19 |
| Quêtes et niveau | 0 pièce | ECO-22 |

## 4. Travail manuel prévu

Ce qu'aucun outil ne peut faire à votre place. Claude prépare les listes et les valeurs.

| Étape | Action | Chemin |
|---|---|---|
| 1b | Publier la place, privée | File > Publish to Roblox |
| 1b | Autoriser l'accès API en Studio | File > Experience Settings > Security > Enable Studio Access to API Services |
| 1b | Spike de téléport, à 2 comptes | Client publié, second compte en Edit ou early tester (10 amis maximum) |
| Toutes | Enregistrer la place après tout changement hors scripts | File > Save to File |
| Toutes | Dans un conflit Script Sync | Keep Disk |
| 3 | Si l'écriture par script échoue | Workspace > StreamingEnabled |
| 7, 10 | Importer les lots, preset « Claude Blender », Creator vérifié | File > Import, file d'import |
| 7, 10 | Images et WAV, sauf si `upload_image` accepte 127.0.0.1 | Asset Manager |
| 7 | Écoutes par famille, environ 250, planches contact | Banc d'écoute, Studio |
| 7 | Porte 2, téléphone de référence | Application Roblox, Console développeur |
| 8c | Créer produits et passes, copier les ID | Creator Hub > Creations > le jeu > Monetization > Developer Products et Passes, ⋯ > Copy Asset ID |
| 8c | Masquer les bons du Shop | Monetization > Shop > Item catalog > Hide from Shop |
| 8c, 9b | Tests à 2 comptes, achats réels à 1 R$ | Client publié, checklist 5 de `ARCHITECTURE.md` §11 |
| 13 | Déclarer le modèle RTBF | Configurations > Data stores manager > RTBF Deletion > Create Template, Standard Key, `User_{UserId}` |
| 13 | Vérification, 2FA, frais ou abonnement, questionnaire, audience | Maturity & Compliance Questionnaire, puis Audience > Reach |
| 13 | Contrôle des prix | Dynamic Price Check |
| Toutes | Jugement de la fluidité : Claude ne voit que des images fixes | Playtest |

## 5. Propositions d'audit non retenues

Pour chacune, ce qui est fait à la place.

| Constat | Proposition | Sort |
|---|---|---|
| ECO-3 | Assouplir les bandes de vies | Non : bandes strictes gardées, le verdict montre qu'elles tiennent sans détection dans le générique |
| ECO-3 | Prime freinée, γ ≈ 1,06, décision laissée à l'utilisateur | Non par défaut : γ = 1,11 gardé, la croissance de l.131. Revient vers vous seulement si le simulateur ne tient pas les bandes |
| ECO-3 | Départ à B ≈ 3-8, s ≈ 10 | Non : PV 10 et vitesse 8 de §6.4 au départ ; B et s sont balayés à l'étape 6b |
| ECO-4 | Critère séparé pour Support et Débuff | Non : hors C5, ils sont jugés par le $/DPS efficace et les decks du simulateur |
| ECO-9 | PV × N | Non : k(N) de LAC-22, recalé par bot coop, arbitrage 24 de `ARCHITECTURE.md` |
| ECO-14 | `vaguesMin` par difficulté | Non : MON-7 rend ce seuil inutile |
| ECO-15 | Armure de base au-dessus de 5 | Non : A0 = 3, voir ECO-20 |
| ECO-20 | Armure 8, plancher 10 % | Non : Starter, Rapide, Anti-air et Chaîne seraient au plancher dès v = 1. A0 = 3 et 20 % de LAC-04 |
| ECO-23 | Part minimale de dégâts | Non : `p` mesuré sur l'argent (MON-8) |
| LAC-08 | Barre au-dessus du mini-boss | Non : le client n'a pas les PV ennemis, arbitrage 7. Mini-boss reconnu à l'échelle ×1,4 et à la teinte |
| LAC-20 | Base de 30 au prorata des vagues | Non : MON-7 |
| LAC-23 | Reprise de partie et `ReservedServerId` persisté | Non en v1 : casse l'idempotence par `enCours` (MON-9) |
| LAC-26 | Quêtes et niveau au lancement | Option B de Q10 |
| LAC-28 | Sniper dans le générique | Non : ECO-16 |
| LAC-38 | Fiche Deck en $/DPS normalisé | Non : $/DPS réel (LAC-01 ajusté, l.63) |
| MON-3 | Préférence de tour 120 s en mémoire, bon dépensé dans la même mutation | Non : le reçu crédite, le joueur dépense par `UtiliserBon`. `DemanderInvite` ne porte que la clé de produit |
| MON-7 | Compteur serveur de pièces par heure | Non : signal sans action. Le simulateur borne les pièces par minute, `AnalyticsService` suit les ventes |
| MON-10 | Vote à la majorité ou à l'unanimité | Non : plus petite demande |
| MON-12, MON-15 | Commande de restauration ou de révocation livrée au lancement | Non : rien sur les serveurs, `Admin` écrit au premier cas réel, mêmes règles, console serveur, arbitrage 25 de `ARCHITECTURE.md` |
| CON-1 | Second univers avant tout upload | Non : créé à l'étape 13 |
| CON-11 | Chemin et grille exportés de Blender | Non : données Luau d'abord, l'exporteur reste optionnel |
| CON-15 | Tout en dégâts à cooldown fixe | Variante au simulateur, `partDegats` par défaut |
| CON-18 | `camera[]` dans `Boss.cinematique`, passage après un premier visionnage | Non : caméra dérivée du début du chemin, passage en solo seulement, verdict de CON-18 |
| OUB-1 | Vitesse 5 studs/s ou rayon de Zone recalé | Non au départ : l'espacement suffit à d = 4,8 studs ; le rayon 6 est écrit à l.76 |
