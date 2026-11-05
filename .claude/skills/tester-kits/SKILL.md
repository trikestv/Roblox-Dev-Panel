---
name: tester-kits
description: Lance les tests réels des kits dans Roblox Studio via le MCP (kit/tests/TestUI, TestVFX, TestAnimation, TestModele3D) - execute_luau dans le datamodel exigé par l'en-tête de chaque test (Edit, ou Client/Server pendant un playtest start_stop_play), lecture de get_console_output, captures screen_capture selon la liste de l'en-tête, puis bilan Kit | OK/total | Échecs | Captures avec, pour chaque échec, une analyse et un correctif proposé dans kit/ (appliqué seulement après accord), relance du test et rappel de recopier le kit dans les jeux. Rappelle aussi la partie statique (check GitHub « Qualité du code »). À utiliser après une modification d'un kit, après une mise à jour de Studio, avant de copier les kits dans un jeu, ou quand un kit se comporte mal (erreur, UI ou effet invisible, animation qui ne joue pas, mesh absent).
argument-hint: "[kit : ui | vfx | animation | modele3d]"
---

# Tester les kits dans Studio

Teste les quatre kits (ou seulement celui de `$ARGUMENTS`) dans une vraie place, puis rends **un seul bilan** (§ 6). Les tests sont des chunks prêts à l'emploi : `kit/tests/Test<Kit>.luau`. Leur en-tête fait foi (datamodels, durée, avertissements attendus, passes de capture) : relis-le à chaque fois, il peut avoir changé.

## Règles

- **Tests isolés, place réelle.** Chaque test requiert un clone du kit (cache de `require` contourné, état du jeu intact), crée tout sous des dossiers `_TestsKits…` (`Archivable = false`) et les détruit à la fin, même en cas d'échec. Mais un playtest exécute aussi les scripts du jeu : **jamais une place reliée à des données de joueurs réelles** (DataStores avec « Enable Studio Access to API Services ») sans demander d'abord.
- **Ne modifie pas les fichiers de test pour une capture** : change seulement la constante (`GARDER_HUD`, `CAPTURE`, `GARDER_RIG`, `TEMPS_CAPTURE`, `GARDER_CUBE`) dans le texte envoyé à `execute_luau`.
- **Corrections dans `kit/` uniquement, après accord**, jamais dans la copie d'un jeu. Un test faux se corrige dans `kit/tests/`, en le disant ; ne jamais affaiblir une assertion pour la faire passer sans l'expliquer.
- Outils MCP : serveur `Roblox_Studio` (`mcp__Roblox_Studio__<outil>`), chaque appel prend `studio_id`. Claude ne voit que des images fixes : la fluidité d'une animation ou d'un effet se demande à l'utilisateur.

## 1. Partie statique : check GitHub « Qualité du code »

`.github/workflows/qualite.yml` tourne à chaque push ou pull request qui touche `kit/`, `tests/` ou la config Luau (et à la demande : Actions > Qualité du code > Run workflow). Il ne lance rien dans Studio : formatage (StyLua), lint (Selene, avertissements compris), types stricts (luau-lsp ; `kit/tests` est analysé au niveau plugin), et les scripts Blender exécutés dans `bpy` 5.2 (`tests/blender/run_all.py`).

- Où le lire : GitHub > onglet Actions > « Qualité du code », dernier run de la branche ; ou, si `gh` est installé et connecté, `gh run list --workflow qualite.yml -L 5` puis `gh run view <id> --log-failed`.
- Comment le lire : ouvrir le job rouge puis l'étape rouge. StyLua affiche le diff attendu ; Selene et luau-lsp donnent `fichier:ligne` et la règle ; `run_all.py` finit par un tableau (`ÉCHEC` = assertion ou exception, trace plus haut ; `SAUTÉ` = prérequis en échec). Détails : `kit/README.md`, section « Qualité du code (CI) ».
- Rouge sur un kit ou sur `kit/tests` : corriger d'abord (une erreur de type est souvent un vrai bug). Statut inconnu (pas de push récent) : le dire dans le bilan.

## 2. Choisir la place

1. **Conseillé : un jeu de test dédié**, `jeux/TestsKits/`, créé avec `/nouveau-jeu TestsKits` et les quatre kits (place vide, aucune donnée de joueur). S'il existe déjà, le réutiliser.
2. Sinon, le jeu ouvert s'il contient les kits à tester dans `ReplicatedStorage.Kit` et n'est relié à aucune donnée réelle (sinon : demander).
3. **Les tests exécutent la copie du jeu**, pas `kit/`. Avant de tester, comparer (`diff -rq kit/<Module> jeux/<Jeu>/ReplicatedStorage/Kit/<Module>`, `Ids.luau` mis à part) ; copie en retard → la mettre à jour par la procédure de `/nouveau-jeu` (§ 8, diff avant écrasement, accord), sinon on teste l'ancienne version.

## 3. Préparer Studio

1. `list_roblox_studios` → `studio_id` (plusieurs Studio : demander lequel).
2. `get_studio_state` → mode Edit attendu. Playtest en cours : demander avant de l'arrêter (c'est peut-être celui de l'utilisateur).
3. `execute_luau` (`datamodel_type` = `Edit`) pour vérifier les kits :
   ```lua
   local Kit = game:GetService("ReplicatedStorage"):FindFirstChild("Kit")
   local lignes = {}
   for _, nom in { "UI", "VFX", "Animation", "Modele3D" } do
   	local m = Kit and Kit:FindFirstChild(nom)
   	table.insert(lignes, `{nom} : {if m and m:IsA("ModuleScript") then "présent" else "ABSENT"}`)
   end
   return table.concat(lignes, "\n")
   ```
4. `get_console_output` une fois : erreurs déjà présentes avant les tests (à ne pas leur attribuer).

## 4. Lancer les tests

| Test | Datamodels (conseillé en gras) | Durée |
|---|---|---|
| `TestUI.luau` | **Client**, Edit ; jamais Server | ~15 s |
| `TestVFX.luau` | **Client**, Server (même playtest), Edit | ~20 s |
| `TestAnimation.luau` | **Server**, Edit ; Client facultatif | ~10 s |
| `TestModele3D.luau` | **Edit**, Server ; Client facultatif | ~5 s |

Pour chaque test :

1. Lire le fichier en entier (Read) : en-tête (contextes, avertissements attendus, captures) et code.
2. Passer **le contenu complet du fichier, inchangé**, comme code d'`execute_luau`, avec le `datamodel_type` voulu.
   - Edit : directement.
   - Client / Server : `start_stop_play` (démarrer), `get_studio_state` jusqu'à ce que les datamodels Client et Server soient prêts, puis les passes Client et Server de tous les tests dans ce même playtest, puis `start_stop_play` (arrêter). Après une correction du kit, toujours relancer un nouveau playtest.
3. Noter le résumé renvoyé : `Test<Kit> : <ok>/<total> OK — <contexte>` (+ `ignorés : …`), puis une ligne `- <cas> : <message>` par échec. « Ignoré » n'est pas un échec : le cas ne s'applique pas à ce contexte (raison donnée) ; vérifier qu'il a été couvert dans l'autre contexte.
4. `get_console_output` après chaque passe : séparer les avertissements attendus, listés dans l'en-tête (`[VFX]` des appels refusés exprès, `[Modele3D] CubeCasse`, module `Absent`…), des autres erreurs et avertissements, à reporter.
5. `execute_luau` sans réponse ou en délai dépassé : le chunk tourne peut-être encore (attentes). Attendre ~30 s, lire la console, puis relancer : chaque test supprime les restes de la passe précédente au démarrage.

## 5. Captures (liste de l'en-tête de chaque test)

Faire chaque passe de capture dans le contexte indiqué, comparer l'image à la description attendue de l'en-tête et dire ce qu'on voit ; un écart = échec « capture ». Puis la passe de nettoyage, toujours.

- **UI** (Client ou Edit) : `GARDER_HUD = true` → `screen_capture` → HUD attendu (panneau, barres, trois boutons, notification) → relancer avec `false`. Survol et appui : `user_mouse_input` sur « Jouer » pendant la passe `true`.
- **VFX** (Client ou Edit) : `CAPTURE = 0.05` → capture ; `CAPTURE = 0.3` → capture ; `CAPTURE = nil` (nettoie, rend la caméra et sa position). Le test place la caméra lui-même.
- **Animation** (Edit) : `GARDER_RIG = true` avec `TEMPS_CAPTURE = 0`, puis `0.45`, puis `1.0` ; capturer avec les vues « Face » et « TroisQuarts » renvoyées ; finir par `GARDER_RIG = false`.
- **Modele3D** (Edit) : `GARDER_CUBE = true` → capture avec la vue renvoyée → relancer avec `false`.

Caméra : si le schéma de `screen_capture` accepte une position et une cible, passer celles renvoyées par le test ; sinon, `execute_luau` (même datamodel) : mémoriser `workspace.CurrentCamera.CFrame`, poser `CFrame.lookAt(position, cible)` (en Client : `CameraType = Scriptable`), capturer, puis rendre CFrame et `CameraType`.

Pour finir, `search_game_tree` : plus aucun `_TestsKits…` dans Workspace, StarterGui ni PlayerGui.

## 6. Bilan

| Kit | OK/total | Échecs | Captures |
|---|---|---|---|
| UI | Client `<ok>/<total>` · Edit `<ok>/<total>` (`<n>` ignorés) | `<n>` (cas listés dessous) | HUD conforme / écarts |
| VFX, Animation, Modele3D | idem, un contexte par passe lancée | … | … |

Une ligne par kit (chaque contexte lancé, ignorés compris), plus une ligne « Qualité du code » (statut du dernier run, § 1). Ensuite, pour chaque échec (test, capture ou console) :

1. **Constat** : cas, contexte, message exact.
2. **Analyse** : relire le code du kit concerné et le cas de test ; dire s'il s'agit d'un bug du kit, d'un test faux, ou de l'environnement (droits d'`execute_luau`, comportement de Studio changé après une mise à jour : le noter comme tel).
3. **Correctif proposé** : diff dans `kit/<Module>/` (ou `kit/tests/` si le test est faux), appliqué **seulement après accord**.
4. Après correction : recopier le kit dans la place de test (procédure de mise à jour de `/nouveau-jeu`), nouveau playtest si besoin, relancer le test concerné dans le même contexte, puis le test complet du kit ; mettre le tableau à jour.
5. Rappeler de **recopier le kit corrigé dans chaque jeu** avec la procédure de mise à jour de `/nouveau-jeu` (diff avant écrasement, `Kit/Animation/Ids.luau` du jeu toujours conservé), et que le push déclenche le check « Qualité du code ».

Si la place est un jeu du panel (`jeux/TestsKits/` par exemple), noter dans son `NOTES.md` la date, la version de Studio si connue et le bilan.
