# Roblox Dev Panel

Panel de développement Roblox piloté par Claude, 100 % en local. Le dossier est un projet Claude Code : tu l'ouvres dans Claude Code et Claude construit ton jeu en pilotant Roblox Studio (MCP officiel intégré à Studio) et Blender (MCP officiel Blender Lab). UI, VFX, animations, modèles 3D et code sont faits par Claude ; tu valides sur les captures.

## Démarrage

1. Installer et connecter les outils : [`docs/INSTALLATION.md`](docs/INSTALLATION.md) (Windows, notes macOS).
2. Ouvrir ce dossier dans Claude Code et lancer `/verifier-setup`.
3. Créer un jeu : `/nouveau-jeu MonJeu`, puis faire les 3 étapes manuelles indiquées dans Studio.
4. Demander ce que tu veux, en français : « fais un HUD avec barre de vie et boutique », « une explosion quand la caisse est détruite », « un PNJ qui salue », « un baril low-poly ».

## Contenu

| Élément | Rôle |
|---|---|
| `CLAUDE.md` | Règles et organisation que Claude suit dans ce projet |
| `.mcp.json` | Serveur MCP `Roblox_Studio` (Windows ; sur macOS, Quick connect dans Studio) |
| `.claude/skills/` | `verifier-setup`, `nouveau-jeu`, `ui-studio`, `vfx-roblox`, `animation-roblox`, `modele-3d-blender` |
| `.claude/hooks/` | StyLua + Selene après chaque édition de fichier Luau |
| `kit/` | Code réutilisable copié dans chaque jeu : UI, VFX, Animation, Modele3D, scripts Blender, démos ([`kit/README.md`](kit/README.md)) |
| `jeux/` | Un dossier par jeu, lié à Studio par Script Sync |
| `catalog/tools.json` | Outils retenus et écartés, avec statut, coût et sources |
| `docs/recherche/` | Faits et API vérifiés (doc officielle Roblox, sources Blender 5.2.3) qui fondent les kits |
| `docs/PROPOSITION.md` | Choix du produit et de l'architecture |
| `rokit.toml` | StyLua 2.6.0 et Selene 0.32.0 |

## Étapes qui restent manuelles

Aucun outil ne peut les faire : liaison Script Sync (une fois par jeu), dialogue Import 3D pour un FBX, publication d'une animation (clic droit → Save to Roblox). Le reste, Claude le fait et le vérifie (playtest, console, captures).

## État

Le code a été écrit et relu contre la référence d'API officielle, mais n'a jamais été exécuté : la session qui l'a produit ne pouvait lancer ni Studio, ni Blender, ni luau-lsp. Au premier lancement, `/verifier-setup` puis une démo par kit servent de test. Les noms des outils du MCP Blender sont à confirmer avec `/mcp`.
