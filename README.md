# Roblox Dev Panel

Panel de développement Roblox piloté par Claude, 100 % en local. Le dossier est un projet Claude Code : tu l'ouvres dans Claude Code et Claude construit ton jeu en pilotant Roblox Studio (MCP officiel intégré à Studio) et Blender (MCP officiel Blender Lab). UI, VFX, animations, modèles 3D et code sont faits par Claude ; tu valides sur les captures.

## Démarrage

1. Installer et connecter les outils : [`docs/INSTALLATION.md`](docs/INSTALLATION.md) (Windows, notes macOS).
2. Ouvrir ce dossier dans Claude Code et lancer `/verifier-setup`.
3. Créer un jeu : `/nouveau-jeu MonJeu`, puis faire les 3 étapes manuelles indiquées dans Studio. Jeu déjà existant (fichier `.rbxl`/`.rbxlx` ou jeu publié) : `/importer-jeu MonJeu` (ou **Importer un jeu…** dans l'application), qui audite la place avant de la lier par Script Sync.
4. Demander ce que tu veux, en français : « fais un HUD avec barre de vie et boutique », « une explosion quand la caisse est détruite », « un PNJ qui salue », « un baril low-poly ».

## Le panneau

En ouvrant ce dossier dans Claude Code (app Claude ou terminal) sur ton PC, un panneau **Roblox Dev Panel** s'affiche à côté de la conversation. Il se recharge seul depuis `.claude/skills/roblox-dev-panel/`. `/panel` le rouvre.

| Zone | Ce qu'elle fait |
|---|---|
| Jeu | Choix du jeu courant parmi `jeux/` |
| Studio | État de la connexion MCP ; **Ouvrir Studio** (sur `jeux/<Jeu>/<Jeu>.rbxlx` si la place existe), **Playtest**, **Capture**, **Console** (demandés à Claude) |
| Blender | État du MCP Blender ; **Ouvrir Blender** (Steam), **Vérifier Blender** |
| Créer | **UI**, **VFX**, **Animation**, **Modèle 3D**, **Système** : préremplit ta demande à Claude pour le jeu choisi |
| Projet | **Nouveau jeu** (nom → `/nouveau-jeu`), **Journal du projet** (`/journal-projet <Jeu>` pour le jeu choisi), **Vérifier le setup**, **Actualiser** |
| Outils | Versions de Rokit, StyLua, Selene |

Studio et Blender restent des fenêtres à part : aucune app ne peut les intégrer. Le panneau les ouvre et Claude les pilote par MCP.

Si le panneau n'apparaît pas, installe-le comme plugin (après fusion de la branche dans `main`) :

```bash
/plugin install roblox-dev-panel --marketplace trikestv/Roblox-Dev-Panel
```

Dans l'app Claude : bouton + à côté de la zone de saisie, Plugins, Add marketplace `trikestv/Roblox-Dev-Panel`, puis Add plugin.

## Journal du projet

Chaque jeu a son journal : un artifact claude.ai privé qui garde la trace de sa construction (le jeu en bref, la méthode, le fil jour par jour, tes décisions datées avec tes mots, ce qui attend ta confirmation, ce que toi seul peux faire, chantiers et défauts connus) et un onglet par artifact publié du jeu (roadmap, aperçus, maquettes). Claude le crée avec le jeu et le republie à la même adresse à chaque jalon ; `/journal-projet <Jeu>` le met à jour à la demande. Faits tirés du dépôt seulement ; sources dans `jeux/<Jeu>/journal/`.

## Application Windows (.exe)

Une application de bureau **Roblox Dev Panel** réunit tout dans une fenêtre : le terminal Claude Code au centre, tes jeux à gauche, l'état de Studio et de Blender et les boutons d'action à droite. Studio et Blender restent des fenêtres à part, lancées par l'application.

| Onglet du centre | Ce qu'il fait |
|---|---|
| Terminal | Claude Code lancé dans le dossier du panel |
| Carte du code | Graphe Graphify du jeu choisi (`jeux/<Jeu>/graphify-out/graph.html`), servi hors ligne par l'app (vis-network local) ; **Générer** / **Mettre à jour** demandent `/graphify` à Claude, **Rapport** affiche `GRAPH_REPORT.md`, rechargement automatique quand Graphify réécrit la carte. Python 3 requis |
| Roadmap | Roadmap du jeu choisi (`jeux/<Jeu>/ROADMAP.json`) : pourcentage de finition en haut, étapes par phase avec temps estimé et temps réel du travail de Claude (mesuré par les hooks du chrono), étape en cours avec indicateur « Claude travaille » ; **Générer**, **Mettre à jour** et **Commencer** demandent `/roadmap` à Claude, mise à jour automatique |

Téléchargement : page **Releases** du dépôt GitHub › **Roblox Dev Panel (dernière version)** (https://github.com/trikestv/Roblox-Dev-Panel/releases/tag/panel-derniere), installateur `Setup` ou version `Portable`. Elle est remplacée à chaque build dont l'autotest réussit. Application non signée : au premier lancement, SmartScreen › **Informations complémentaires** › **Exécuter quand même**. Détails, prérequis et dépannage : [`app/README.md`](app/README.md).

## Contenu

| Élément | Rôle |
|---|---|
| `CLAUDE.md` | Règles et organisation que Claude suit dans ce projet |
| `.mcp.json` | Serveur MCP `Roblox_Studio` (Windows ; sur macOS, Quick connect dans Studio) |
| `.claude/skills/` | `verifier-setup`, `nouveau-jeu`, `importer-jeu`, `ui-studio`, `vfx-roblox`, `animation-roblox`, `modele-3d-blender`, `journal-projet` (journal de projet d'un jeu, artifact claude.ai), et le panneau `roblox-dev-panel` |
| `.claude/hooks/` | StyLua + Selene après chaque édition de fichier Luau |
| `kit/` | Code réutilisable copié dans chaque jeu : UI, VFX, Animation, Modele3D, scripts Blender, démos ([`kit/README.md`](kit/README.md)) |
| `jeux/` | Un dossier par jeu, lié à Studio par Script Sync ; `jeux/<Jeu>/journal/` = sources de son journal de projet |
| `app/` | Application Windows (Electron) : terminal Claude, carte du code Graphify, roadmap + panel ([`app/README.md`](app/README.md)) |
| `catalog/tools.json` | Outils retenus et écartés, avec statut, coût et sources |
| `docs/recherche/` | Faits et API vérifiés (doc officielle Roblox, sources Blender 5.2.3) qui fondent les kits |
| `docs/PROPOSITION.md` | Choix du produit et de l'architecture |
| `rokit.toml` | StyLua 2.6.0 et Selene 0.32.0 |

## Étapes qui restent manuelles

Aucun outil ne peut les faire : liaison Script Sync (une fois par jeu), dialogue Import 3D pour un FBX, publication d'une animation (clic droit → Save to Roblox). Le reste, Claude le fait et le vérifie (playtest, console, captures).

## État

Le code a été écrit et relu contre la référence d'API officielle, mais n'a jamais été exécuté : la session qui l'a produit ne pouvait lancer ni Studio, ni Blender, ni luau-lsp. Au premier lancement, `/verifier-setup` puis une démo par kit servent de test. Les noms des outils du MCP Blender sont à confirmer avec `/mcp`.
