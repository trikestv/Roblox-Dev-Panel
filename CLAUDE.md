# Roblox Dev Panel — instructions pour Claude

Ce dossier est le « panel » de développement Roblox : un projet Claude Code qui regroupe les outils, skills et workflows. Réponds en français.

## Règles

- **Tout en local.** Pas d'Open Cloud, pas de clé API, pas de service tiers en ligne (Figma, Meshy, Tripo…). Seuls Roblox Studio, Blender et les outils en ligne de commande locaux sont utilisés. Les assets importés dans Studio sont hébergés par Roblox : c'est normal et inévitable, ce n'est pas une exception à la règle.
- **Studio est la source de vérité** pour tout ce qui n'est pas un script (UI, modèles, animations, VFX). Les scripts sont synchronisés sur disque par Script Sync dans `jeux/<nom-du-jeu>/`.
- Avant une modification lourde dans Studio (suppression, remplacement d'un modèle, script qui modifie beaucoup d'instances), décris ce qui va changer et attends mon accord.
- Code Luau en `--!strict`, côté serveur faisant autorité : ne jamais faire confiance au client.

## Outils disponibles

| Outil | Rôle | Accès pour Claude |
|---|---|---|
| Roblox Studio + MCP intégré | Explorer le DataModel, lire/éditer les scripts, exécuter du Luau, lancer un playtest, lire la console, capturer la vue | MCP `roblox-studio` (voir `.mcp.json`) |
| Script Sync (bêta Studio) | Scripts ↔ fichiers dans `jeux/` | Fichiers locaux |
| Blender (Steam) + MCP officiel Blender Lab | Modélisation, rig, animation, export FBX | MCP `blender` (configuré par l'utilisateur, voir `docs/INSTALLATION.md`) |
| Selene / StyLua (via Rokit) | Lint et formatage Luau | Hook automatique après chaque édition |
| Graphify | Carte du code d'un jeu (avant un refactor, pour comprendre un projet) | Skill `graphify` |

Le catalogue complet, avec ce qui est installé ou non, est dans `catalog/tools.json`.

## Skills du panel

- `/verifier-setup` : vérifie que Studio, Blender, Script Sync et la toolchain sont prêts.
- `ui-studio` : construire une UI directement dans Studio.
- `modele-3d-blender` : modèle Blender → Studio.
- `animation-roblox` : animations sans plugin payant (éditeur Studio, Blender, animation procédurale).
- `vfx-roblox` : particules, beams, trails, effets.

Si le plugin `roblox-dev` est installé, utilise aussi ses skills (sécurité des remotes, DataStores, architecture, performance, tests) ; ne les recopie pas.

## Organisation d'un jeu

```
jeux/<nom-du-jeu>/
  ServerScriptService/
  ReplicatedStorage/
  StarterPlayer/StarterPlayerScripts/
  StarterPlayer/StarterCharacterScripts/
  NOTES.md          # idée du jeu, systèmes, décisions, TODO
```

Les dossiers sont liés aux services du même nom par Script Sync. StarterGui, Workspace et les modèles ne sont pas synchronisés : Claude les modifie via le MCP Studio.

## Vérifier son travail

Après une modification dans Studio : lancer un playtest via le MCP, lire la console (erreurs, warnings), et capturer la vue quand le résultat est visuel (UI, modèle, VFX). Ne dis pas qu'une chose marche sans l'avoir vérifiée de cette façon.
