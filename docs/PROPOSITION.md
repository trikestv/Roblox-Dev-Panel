# Roblox Dev Panel — Proposition (v2, 2026-10-30)

> La v1 (recherche initiale : app desktop Tauri + Open Cloud) est dans l'historique git. Cette v2 reflète les décisions prises avec l'utilisateur.

## Décision

**Le panel est un projet Claude Code, en local, où Claude fait tout lui-même.** Il pilote Roblox Studio par son MCP officiel intégré et Blender par le MCP officiel Blender Lab. Pas d'application à part, pas de cloud tiers, pas d'outil sans MCP.

Exigences de l'utilisateur qui ont mené là :
1. Développer avec Claude : Claude est l'interface, un panel à boutons ferait doublon.
2. Tout en local, sur PC, dans Studio et Blender (version Steam) : ni Open Cloud, ni Figma, ni générateur 3D en ligne.
3. Tout doit être faisable par Claude : les outils sans MCP ni API sont écartés.

## Architecture

```
Claude Code (PC de l'utilisateur, ce dossier)
 ├─ CLAUDE.md + skills (.claude/skills)      → méthodes et règles
 ├─ MCP Roblox_Studio (stdio, intégré à Studio) → execute_luau, playtest, console, captures,
 │                                              entrées simulées, generate_mesh/procedural_model/material
 ├─ MCP blender (add-on Blender Lab)          → Python dans Blender (modélisation, poses, export)
 ├─ Script Sync (Studio)                      → jeux/<Jeu>/ ↔ scripts de la place
 └─ Hook StyLua + Selene (Rokit)              → qualité Luau à chaque édition
```

Principe « code d'abord » : UI, VFX, définitions d'animations et données de meshes sont du Luau versionné, éditable par Claude sans clic. Le MCP sert à tester (playtest, console, captures) et à agir sur ce qui n'est pas du code.

## Ce qui est construit

| Domaine | Kit | Skill | Méthode de Claude |
|---|---|---|---|
| UI | `kit/UI` (11 composants, thèmes, audit) | `ui-studio` | Écrans en LocalScript, vérifiés par capture et clics simulés, aperçu multi-appareils |
| VFX | `kit/VFX` (10 recettes, réseau validé) | `vfx-roblox` | Effets construits par code, déclenchés côté client, vérifiés par captures |
| Animation | `kit/Animation` + `kit/blender/animation` | `animation-roblox` | Poses R15 en données Luau → animation, test par ID temporaire ; Blender pour les animations longues ; procédural pour les objets |
| 3D | `kit/Modele3D` + `kit/blender/modele` | `modele-3d-blender` | Génération Studio (procédurale, mesh IA), modélisation Python dans Blender, export FBX ou données EditableMesh, préparation automatique |
| Installation | — | `verifier-setup`, `nouveau-jeu` | Contrôle de l'environnement, création d'un jeu avec les kits |

Recherches sourcées (doc officielle Roblox, version Studio 0.745 ; sources Blender 5.2.3) : `docs/recherche/`. Catalogue des outils : `catalog/tools.json`.

## Écartés

| Outil | Raison |
|---|---|
| Figma | Fichiers dans le cloud ; MCP local réservé aux sièges payants |
| Moon Animator 2 | Ni MCP ni API : Claude ne peut pas le piloter |
| VFX Forge, Sine VFX | Plugins sans MCP (leur API `shared` est peut-être appelable par `execute_luau`, non vérifié) |
| Meshy, Tripo, Open Cloud | Services cloud, clés API |
| mcp-for-blender (communautaire) | Repli seulement : CVE publiées en 2026 |

## Limites et risques

- **Code non exécuté.** Il a été relu contre la référence d'API officielle (2 passes : construction puis revue critique, 58 points examinés, 11 importants corrigés), mais jamais lancé. Premier lancement = phase de test (`/verifier-setup`, puis une démo par kit).
- **MCP Blender non confirmé.** `blender.org` était inaccessible pendant la recherche : installation et noms d'outils viennent de guides tiers, à confirmer avec `/mcp`.
- **Comportements non documentés** que les kits contournent avec un repli : aperçu d'animation en mode Edit (`StepAnimations`), réplication d'un ID d'animation temporaire, centrage d'un MeshPart issu d'un EditableMesh.
- **Étapes manuelles restantes** : liaison Script Sync (une fois par jeu), dialogue Import 3D pour un FBX, publication d'une animation.
- **Claude ne voit que des images fixes** : la fluidité d'une animation ou d'un effet se juge par l'utilisateur.
- **Script Sync est en bêta** ; les noms de menus peuvent changer avec les mises à jour de Studio.

## Suite

1. Installer (`docs/INSTALLATION.md`), lancer `/verifier-setup`, confirmer les outils du MCP Blender.
2. `/nouveau-jeu Test`, copier les démos, corriger ce que le premier vrai lancement révèle.
3. Ensuite seulement : premier vrai jeu.

Pistes plus tard : skill audio (Toolbox via `search_asset`/`insert_asset`), skill de tests (exécution de tests Luau en playtest), skill de publication.
