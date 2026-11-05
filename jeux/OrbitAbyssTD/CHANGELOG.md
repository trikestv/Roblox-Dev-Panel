# Changelog

## 2026-11-05 — Kits : recopie des versions corrigées

- UI, VFX, Animation, Modele3D recopiés depuis `kit/` (commit 7543ea6) après comparaison : 13 fichiers, tous d'anciennes versions du kit, aucune modification propre au jeu ; `Kit/Animation/Ids.luau` gardé.
- Correctifs apportés : pose en fin de piste (Apercu), lecteur détruit à Health = 0 (Joueur), Recul sur AnimationConstraint (Procedural), CollisionFidelity relue après écriture (Preparer), message EditableMesh (MeshDepuisDonnees), annotations de type du CI.
- Contrôles : 31 suites Lune vertes, `stylua` et `selene` sans erreur ni warning. Playtest Studio à faire à la réouverture de la place (conflit Script Sync : Keep Disk).

graphify: OK 2026-11-05 recopie des kits : `graphify update`, AST seul, 722 nœuds, 1337 arêtes, 47 communautés (noms à rafraîchir par `graphify label`).

## 2026-11-01 — Étape 2 : architecture et schéma des configs

- Audit du cahier des charges : 125 constats, archivés dans `docs/audit/`.
- `docs/ARCHITECTURE.md`, `docs/SCHEMA_CONFIGS.md`, `docs/DECISIONS.md` ; schéma réel dans `docs/schema/` (`--!strict`) ; banc de validation dans `tools/banc/`.
- Validé par l'utilisateur : les 28 écarts au cahier, 19 paires perk et ultime, deux caméras au choix par un bouton, publication sous un groupe.
- `CLAUDE.md` du jeu : règles 1, 5 et 6 ajustées (écarts E2, E4, E27). `.graphifyignore` limité au code.
- Playtest de contrôle : console propre, liaisons Script Sync intactes.

graphify: OK 2026-11-01 étape 2 : `--update`, aucun fichier de code modifié ; la conception reste hors du graphe par l'écart E2.

## 2026-11-01 — Étape 1 : setup

- Jeu créé avec `/nouveau-jeu` (kits UI, VFX, Animation, Modele3D), place `OrbitAbyssTD.rbxlx`, Script Sync lié sur ServerScriptService, ReplicatedStorage et StarterPlayerScripts.
- MCP Studio officiel connecté (`Enable Studio as MCP server`) ; serveur `blender` déclaré en portée locale, 26 outils.
- Toolchain : Lune, Rojo et luau-lsp ajoutés à `rokit.toml` ; `default.project.json` pour le sourcemap.
- `CLAUDE.md` du jeu avec les règles permanentes ; cahier des charges enregistré dans `docs/CAHIER_DES_CHARGES.md`.
- Kits (source et copie) : correction de `RunService:IsEdit()`, 5 erreurs Selene corrigées, formatage StyLua.
- Playtest : `serveur prêt` et `client prêt`, console sans erreur ni warning, capture du personnage en Play.

graphify: OK 2026-11-01 étape 1 setup : 442 nœuds, 838 arêtes, 24 communautés ; extraction partielle du Luau (36 fichiers sur 44), 125 arêtes `require(script.Parent.X)` non résolues.
