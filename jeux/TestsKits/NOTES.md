# TestsKits

Créé le 2026-11-05 · Kits : UI, VFX, Animation, Modele3D · Place : TestsKits.rbxl (copie locale ; place cloud 126662503002412) · Plateformes visées : PC, mobile, console

## Concept
Place bac à sable pour essayer les kits du panel (UI, VFX, Animation, Modele3D) dans un vrai jeu lié par Script Sync. Pas un jeu destiné à être publié.

## Boucle de jeu
À définir (place de test).

## Systèmes
| Système | Côté | Fichiers | État |
|---|---|---|---|
| Points d'entrée | serveur + client | ServerScriptService/Main.server.luau, StarterPlayerScripts/Main.local.luau | fait |

## Hors Script Sync (seulement dans TestsKits.rbxl)
Rien pour l'instant (place Baseplate).

## Décisions
- 2026-11-05 : les quatre kits copiés — la place sert à les tester ensemble.
- 2026-11-05 : place en `.rbxl` (binaire) et non `.rbxlx` — « New Experience » crée désormais une place cloud (placeId 126662503002412), et sa commande Fichier › Télécharger une copie ne propose que `.rbxl`. La copie locale est faite par Claude (clics simulés sur ce menu).

## TODO
- [x] Créer la place, la sauvegarder sur disque, lier Script Sync (ServerScriptService, ReplicatedStorage, StarterPlayerScripts : SyncedAsRoot)
- [x] Vérifier par le MCP Studio : 4 kits requis OK, playtest sans erreur (2026-11-05)
- [x] Lancer /tester-kits (2026-11-05, Studio mis à jour le jour même, version-fee454b8e2094ba9)
- [x] Corriger les échecs ci-dessous (après accord), recopier les kits, relancer — tout vert le 2026-11-05 (voir « Après correctifs »)
- [ ] Activer Allow Mesh / Image APIs (Paramètres d'expérience > Sécurité) pour tester EditableMesh en Client/Server
- [ ] Aura : juger à l'œil en playtest (screen_capture ne montre pas les particules en jeu)

## Bilan /tester-kits du 2026-11-05
| Kit | Edit | Client | Server | Captures |
|---|---|---|---|---|
| UI | 21/21 (1 ignoré) | 22/22 | — | HUD conforme |
| VFX | 25/25 (1 ignoré) | 26/26 | 6/6 | Impact, Explosion, Éclair conformes ; Aura : grains violets invisibles aux deux instants |
| Animation | 16/19 (3 ignorés) | — | 18/22 | Salut 0 s et 0,45 s conformes ; 1,0 s quasi identique à 0,45 s |
| Modele3D | 8/10 | — | 8/10 | cubes conformes (couleurs, taille, pas de trou) |

Échecs : Animation (marqueur SautDeJoie, Apercu.Poser après une pose à t ≥ longueur, pistes encore listées juste après Detruire, Died non reçu en Server, Recul de joint qui dérive sur AnimationConstraint) ; Modele3D (CollisionFidelity non modifiable par script depuis la MAJ Studio, lisible en jeu, EditableMesh désactivé dans les réglages de sécurité de la place). Détails dans la conversation du 2026-11-05.

### Après correctifs (2026-11-05)
| Kit | Edit | Client | Server |
|---|---|---|---|
| UI | 21/21 | 22/22 | — |
| VFX | 25/25 | 26/26 | 6/6 |
| Animation | 20/20 | 22/22 | 22/22 |
| Modele3D | 10/10 | 4/4 (EditableMesh ignoré : API désactivée) | 9/9 (idem) |

Causes trouvées (comportements de Studio du 2026-11-05) : piste amenée à t ≥ Length bloquée dans l'Animator en Edit ; Stop(0) ne retire la piste qu'au pas suivant ; Died non émis si Health = 0 dans la frame de création ; AnimationConstraint arrondit Transform (relu ≠ écrit) ; CollisionFidelity non modifiable par script (seulement à la création, CreateMeshPartAsync) et lisible en jeu.

Méthode : sources des tests copiées temporairement dans ReplicatedStorage/SourcesTests (supprimé ensuite) ; Edit = loadstring(Source) avec constantes remplacées, Client/Server = require d'un clone (loadstring bloqué côté client).
