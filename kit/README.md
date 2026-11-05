# Kits

Code réutilisable que `/nouveau-jeu` copie dans `jeux/<Jeu>/ReplicatedStorage/Kit/<Module>/`. Dans Studio : `ReplicatedStorage.Kit.UI`, `.VFX`, `.Animation`, `.Modele3D`. Chaque `init.luau` est le module d'entrée ; ses enfants se requièrent par `script.X` ou `script.Parent.X`, donc un clone non parenté fonctionne (`require(Kit.UI:Clone())` contre le cache de `execute_luau`).

Ne modifie pas la copie d'un jeu sans reporter la modification ici (ou l'inverse) : `/nouveau-jeu` compare avant d'écraser. Exception : `Kit/Animation/Ids.luau`, propre à chaque jeu.

## UI (`kit/UI`) — skill `ui-studio`

| API | Rôle |
|---|---|
| `UI.Theme`, `UI.DefinirTheme` | Thèmes sombre et clair (couleurs, polices, tailles, rayons, durées) ; changement à chaud |
| `UI.Ecran` | ScreenGui (zones sûres, couches HUD/menus) |
| `UI.Panneau`, `UI.Texte`, `UI.Bouton` | Briques de base (variantes primaire, secondaire, danger, fantôme) |
| `UI.BarreProgression`, `UI.Onglets`, `UI.Fenetre`, `UI.Notification`, `UI.Grille` | Barre de vie/XP, onglets, fenêtre modale, notifications, grille d'inventaire |
| `UI.Creer`, `UI.Appliquer`, `UI.Nettoyeur`, `UI.Anim` | Création d'instances, nettoyage, tweens |
| `UI.Audit`, `UI.Contraste` | Contrôle des contrastes et tailles tactiles |
| `UI.ModeApercu`, `UI.NettoyerApercu`, `UI.DefinirParent` | Construction en mode Edit (UI statique) |

Chaque composant renvoie une poignée `{ Instance, ..., Detruire }` ; les méthodes s'appellent avec un point.

## VFX (`kit/VFX`) — skill `vfx-roblox`

- `VFX.Jouer(nom, cible, options?)` : recettes `Impact`, `Explosion`, `Etincelles`, `Aura`, `Ramassage`, `Soin`, `Fumee`, `Trainee`, `Rayon`, `Eclair` ; renvoie une poignée (`Arreter`).
- `VFX.Emettre`, `VFX.Definir`, `VFX.Existe`, `VFX.Lister`, `VFX.Precharger`, `VFX.FigerTout`, `VFX.NettoyerTout`.
- `Reseau` : `Initialiser` + `Diffuser` côté serveur, `Ecouter` côté client (arguments validés).

## Animation (`kit/Animation`) — skill `animation-roblox`

- `Sequence.Creer(def)` : définition Luau (poses R15 par image, easing, marqueurs) → animation ; `Miroir`, `EnTable`/`DepuisTable`, `Lire`, `AjouterMarqueurs`, `IdTemporaire` (test sans publier).
- `Poses` : angles et animations d'exemple (Salut, Attaque, Idle, Saut de joie).
- `Apercu` : rig de test, pose à un instant donné, caméras de capture.
- `Joueur.Pour(humanoid)` : charger, jouer, arrêter, marqueurs, nettoyage.
- `Procedural` : `Tourner`, `Flotter`, `Pulser`, `Porte`, `Recul`.
- `Ids` : noms → `rbxassetid://` après publication.

## Modele3D (`kit/Modele3D`) — skill `modele-3d-blender`

- `Configurer`, `Dupliquer` (Preparer) : collisions, ancrage, pivot à la base, rangement.
- `Analyser` (Rapport) : tailles en studs, triangles, problèmes.
- `Construire`, `PoserAncre`, `SuivreAncres` (MeshDepuisDonnees) : meshes low-poly stockés en données Luau, reconstruits par EditableMesh côté client.

## Scripts Blender (`kit/blender`)

Exécutés dans Blender 5.2 via le MCP Blender (`runpy.run_path(...)` puis appel de fonction ; voir les skills).

- `modele/` : `inspecter.py`, `nettoyer.py`, `generateurs.py` (caisse, baril, rocher, arbre, clôture, pilier, mur), `exporter_fbx.py`, `exporter_luau.py`.
- `animation/` : `rig_r15_info.py`, `rig_depuis_studio.py`, `poser_cles.py` (définition ↔ action Blender), `exporter_animation_fbx.py`.

## Démos (`kit/exemples`)

| Fichier | Où le copier |
|---|---|
| `DemoUI.client.luau`, `DemoVFX.client.luau`, `DemoAnimation.client.luau` | `jeux/<Jeu>/ReplicatedStorage/` |
| `DemoVFX.server.luau`, `DemoAnimation.server.luau`, `DemoModele3D.server.luau` | `jeux/<Jeu>/ServerScriptService/` |

À retirer avant publication.

## Qualité du code (CI)

Le workflow `.github/workflows/qualite.yml` (« Qualité du code ») se lance à chaque push ou pull request qui touche `kit/`, `tests/`, `selene.toml`, `stylua.toml` ou `rokit.toml`, et à la demande (Actions > Run workflow). Deux jobs :

- **Luau (StyLua, Selene, luau-lsp strict)** : `stylua --check`, `selene kit` (les avertissements comptent, comme le hook local), puis `luau-lsp analyze` en mode strict avec les définitions Roblox et une sourcemap Rojo (`tests/ci/kits.project.json` : kits dans `ReplicatedStorage.Kit`, démos dans `ServerScriptService.Exemples`, `kit/tests` dans `ServerStorage.KitTests`). Deux passes : niveau script de jeu (définitions `None`) pour tout le code, et niveau plugin (`PluginSecurity`) pour ce qui ne tourne que par `execute_luau` (`kit/Animation/Apercu.luau`, `kit/tests`).
- **Blender 5.2 (scripts du kit)** : `bpy==5.2.3` sans interface, puis `python tests/blender/run_all.py`, qui exécute vraiment chaque générateur, le nettoyage, l'inspection et les exports FBX/Luau, construit un rig R15 depuis `tests/blender/fixtures/`, pose une animation et vérifie l'aller-retour définition ↔ Blender.

**Lire un check rouge** : ouvrir le job en échec, puis l'étape en rouge. StyLua affiche le diff attendu, Selene et luau-lsp donnent `fichier:ligne` et la règle, et `run_all.py` finit par un tableau récapitulatif (`ÉCHEC` = assertion ou exception, avec sa trace plus haut ; `SAUTÉ` = son prérequis a échoué). En local : `stylua kit` corrige le formatage, et `python tests/blender/run_all.py` relance les tests Blender (Python 3.13 + `pip install -r tests/blender/requirements.txt`).

**Corriger** : toujours dans `kit/`, jamais dans la copie d'un jeu. Ensuite, recopier le kit dans chaque jeu avec la procédure de mise à jour de `/nouveau-jeu` (diff avant écrasement, `Kit/Animation/Ids.luau` conservé).
