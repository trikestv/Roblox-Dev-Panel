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
