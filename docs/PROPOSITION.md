# Roblox Dev Panel — Proposition

> Recherche du 2026-10-30. Statut : proposition à valider, rien n'est implémenté.
> Limite de la recherche : `create.roblox.com` et plusieurs sites n'étaient pas accessibles en lecture directe depuis la session cloud ; les informations viennent de résultats de recherche web (extraits de pages officielles, DevForum, docs.rs, GitHub). Les points marqués **(à vérifier)** reposent sur une source secondaire ou non datée.

## 1. Résumé et recommandation

**Recommandation : une application desktop Tauri 2 (« le Panel ») + un petit plugin Studio compagnon qui lui parle en `localhost`.**

- Le Panel regroupe un catalogue d'outils classés par catégorie (UI, 3D, scripting, animation, audio, VFX, tests, déploiement, données, analytics, IA), installe et lance les outils CLI (Rokit, Rojo, Lune, rbxcloud…), et appelle Open Cloud directement depuis son backend Rust (pas de CORS, clés API dans le trousseau de l'OS).
- Le plugin Studio compagnon reçoit des actions du Panel (insérer un asset uploadé, afficher l'état du projet) ; Roblox autorise explicitement les plugins à joindre `localhost`/`127.0.0.1`.
- Le Panel ne réimplémente pas l'IA dans Studio : il aide à brancher le **serveur MCP officiel de Studio** sur Claude Code / Cursor / VS Code et vérifie que la connexion marche.

Pourquoi pas les autres formes : un plugin seul ne peut ni afficher de pages web ni lancer de programmes ; une web app ne peut pas appeler `apis.roblox.com` depuis le navigateur (CORS) sans un backend qui détiendrait les clés des utilisateurs, et ne peut pas lancer d'outils locaux. Détail en §3.

## 2. Catalogue des outils

Niveaux d'intégration possibles dans le Panel :
- **Lien** : fiche + bouton qui ouvre le site / la page Creator Store.
- **Lancement** : le Panel installe, détecte la version, lance l'outil ou ouvre un projet avec.
- **Profonde** : le Panel appelle l'API/CLI/MCP de l'outil et affiche le résultat dans son interface.

### 2.1 Officiel Roblox

| Outil | Usage | Prix | Lien | Intégration |
|---|---|---|---|---|
| Roblox Studio | Éditeur principal ; nécessite Windows ou macOS et WebView2 | Gratuit | [roblox.fandom (prérequis)](https://roblox.fandom.com/wiki/Roblox_Studio) | Lancement (ouvrir Studio / une place) |
| Studio MCP server | Serveur MCP intégré à Studio : explorer le DataModel, lire/éditer les scripts, exécuter du Luau, piloter les playtests, lire la console, capturer la vue, générer/insérer des assets. Activé depuis Assistant → Manage MCP Servers ; clients cités : Claude Code, Claude Desktop, Cursor, Codex CLI, Gemini CLI, VS Code. L'ancien repo `studio-rust-mcp-server` n'est plus développé. | Gratuit | [docs MCP](https://create.roblox.com/docs/studio/mcp), [ancien repo](https://github.com/Roblox/studio-rust-mcp-server), [guide tiers](https://www.obby.fun/blog/roblox-studio-mcp) | Profonde (assistant de configuration + test de connexion) |
| Script Sync (bêta) | Synchronise Script/LocalScript/ModuleScript/Folder avec des fichiers sur disque, dans les deux sens ; 128 instances racine max, 10 000 scripts chacune. Ne remplace pas Rojo (pas de sourcemaps). | Gratuit | [docs Script Sync](https://create.roblox.com/docs/scripting/sync), [annonce DevForum](https://devforum.roblox.com/t/studio-script-sync-now-in-beta/4065468) | Lien + guide |
| Guide « Build with a coding harness » | Recette officielle Script Sync + MCP + Cursor/VS Code (mis à jour juillet 2026) | Gratuit | [docs](https://create.roblox.com/docs/ai/coding-harness) | Lien (le Panel automatise ses étapes) |
| Assistant (agentique) | Depuis avril 2026 : planification, Mesh Generation (objets 3D texturés, basé sur Cube), Procedural Model Generation (modèles éditables par code) ; connexion à des LLM externes (à vérifier) | Inclus dans Studio | [The Next Web, 16/04/2026](https://thenextweb.com/news/roblox-ai-assistant-agentic-tools-planning-procedural-models), [Cube](https://corp.roblox.com/newsroom/2025/03/introducing-roblox-cube), [MoguraVR](https://www.moguravr.com/roblox-studio-mcp-server-agentic-update/) | Lien (fonctionne dans Studio) |
| Material Generator | Matériaux PBR générés par texte (diffuse/normal/roughness) — détails 2026 non officiels (à vérifier) | Inclus dans Studio | [DevForum bêta](https://devforum.roblox.com/t/material-generator-beta/2224446) | Lien |
| Open Cloud — Assets API | Upload/mise à jour d'assets en une requête HTTP (`apis.roblox.com/assets/v1`), 20 Mo max par asset ; clé API (`x-api-key`) ou OAuth 2.0 (`asset:read`, `asset:write`, bêta) | Gratuit | [guide assets](https://create.roblox.com/docs/cloud/guides/usage-assets), [OpenAPI](https://create.roblox.com/docs/cloud/openapi.json) | Profonde (glisser-déposer → upload → asset ID) |
| Open Cloud — Luau Execution | Exécute du Luau headless dans une place (tests CI) ; scope `universe.place.luau-execution-session:write`, 5 tâches/min par propriétaire de clé ; une clé sans le bon scope peut renvoyer « succès » sans rien faire | Gratuit | [docs](https://create.roblox.com/docs/cloud/reference/features/luau-execution.md) | Profonde (lancer les tests, afficher les logs) |
| Open Cloud — Analytics Query (bêta) | Requêtes de métriques par universe, scope `universe.analytics:read` ; 30 requêtes POST/min | Gratuit | [test DevForum juillet 2026](https://devforum.roblox.com/t/open-cloud-analytics-query-api-is-live-beta-%E2%80%94-tested-documented-with-a-client/4753664), [MCP communautaire](https://glama.ai/mcp/servers/frrazer/roblox-analytics-mcp) | Profonde (tableau de bord local) — phase 2 |
| Creator Analytics (Dashboard) | KPI, événements custom (`AnalyticsService`), funnels, dashboards custom (20 par jeu, pas encore dans Open Cloud) | Gratuit | [dashboard](https://create.roblox.com/docs/en-us/production/analytics/analytics-dashboard.md), [custom dashboards](https://devforum.roblox.com/t/analytics-custom-dashboards-to-save-organize-and-share-custom-charts/4844585) | Lien |
| Creator Store / Toolbox | Modèles, plugins, 100 000+ sons et musiques gratuits ; recherche via `catalog.roblox.com/v1/search/items/details` ou Toolbox Service Open Cloud (scope `creator-store-product:read`, à vérifier) | Gratuit / payant selon asset | [docs API store](https://create.roblox.com/docs/projects/assets/api), [audio](https://create.roblox.com/docs/en-us/audio/assets), [DevForum toolbox](https://devforum.roblox.com/t/how-to-use-roblox-api-toolbox-service-to-get-audios-from-creator-store/3676957) | Profonde (recherche dans le Panel) — phase 2 |
| Roblox Blender Plugin | Lie le compte Roblox et envoie des objets de Blender vers Studio (via Open Cloud) | Gratuit, open source | [docs](https://create.roblox.com/docs/art/modeling/roblox-blender-plugin), [GitHub](https://github.com/Roblox/roblox-blender-plugin) | Lancement (détecter Blender, installer l'add-on) |

### 2.2 Scripting, toolchain, qualité (communauté)

| Outil | Usage | Prix / licence | Lien | Intégration |
|---|---|---|---|---|
| Rokit | Gestionnaire de toolchain (remplace Foreman/Aftman), recommandé par la doc Roblox ; v1.2.0 | Gratuit, open source | [README](https://docs.rs/crate/rokit/latest/source/README.md), [doc Roblox outils tiers](https://create.roblox.com/docs/projects/external-tools.md) | Profonde (le Panel lit/écrit `rokit.toml`, installe tout) |
| Rojo | Projet sur disque ↔ Studio, sourcemaps ; 7.6.1 dans la doc Roblox, 7.7.0 citée en sept. 2026 (à vérifier) | Gratuit, open source | [rojo.space](https://rojo.space/docs/v7/rojo-alternatives/) | Lancement (`rojo serve`, statut) |
| Argon | Alternative à Rojo : CLI + extension VS Code + plugin, sync bidirectionnelle | Gratuit, open source | [DevForum](https://devforum.roblox.com/t/argon-vs-code-sync-plugin/2021776/) | Lancement |
| Wally | Gestionnaire de paquets historique ; maintenance 2026 non confirmée | Gratuit | [wally-index](https://github.com/UpliftGames/wally-index), [fork Gamefam](https://github.com/Gamefam/wally) | Lancement (`wally install`) |
| pesde | Gestionnaire de paquets Roblox/Lune, lit aussi Wally et Git ; v0.7.3 | Gratuit, open source | [docs.rs](https://docs.rs/pesde) | Lancement |
| Lune | Runtime Luau hors Roblox (scripts d'outillage) ; 0.10.4–0.10.5 | Gratuit, open source | [doc Roblox outils tiers](https://create.roblox.com/docs/projects/external-tools.md) | Lancement (exécuter des scripts du projet) |
| luau-lsp | Autocomplétion/typage Luau dans l'éditeur ; statut non vérifié dans cette recherche | Gratuit | [GitHub](https://github.com/JohnnyMorganz/luau-lsp) | Lien |
| Selene | Linter Luau (Kampfkarren) ; date de release non vérifiée | Gratuit, open source | [sponsors Kampfkarren](https://github.com/sponsors/Kampfkarren) | Profonde (lint du projet, erreurs dans le Panel) |
| StyLua | Formatter Luau (Kampfkarren) ; date de release non vérifiée | Gratuit, open source | [sponsors Kampfkarren](https://github.com/sponsors/Kampfkarren) | Profonde (formater) |
| darklua | Transformation/minification Luau ; 0.19.0 (juin 2026) | Gratuit, open source | [GitHub](https://github.com/seaofvoices/darklua) | Lancement |
| roblox-ts | TypeScript → Luau ; 3.0.0 | Gratuit, open source | [GitHub](https://github.com/roblox-ts/roblox-ts), [docs](https://roblox-ts.com/docs/) | Lien (option de template) |
| ProfileStore | Sauvegarde joueur (session lock, autosave), successeur de ProfileService | Gratuit | [DevForum](https://devforum.roblox.com/t/profilestore/3190543) | Lien (snippet d'installation) |

### 2.3 UI

| Outil | Usage | Prix | Lien | Intégration |
|---|---|---|---|---|
| Figma | Maquettes UI | Freemium | figma.com | Lien |
| UILint v2 | Plugin Figma + plugin Studio : import de la hiérarchie (pas d'images aplaties) ; Smart/Live Sync payants | Gratuit + options payantes | [DevForum](https://devforum.roblox.com/t/plugin-uilint-v2-import-figma-ui-into-roblox-studio/4765869) | Lien |
| roimport | Figma → Roblox, dégradés exportés en images | Gratuit | [DevForum](https://devforum.roblox.com/t/free-figma-to-roblox-plugin-roimport/4731967) | Lien |
| FigmaForge | Exporte des tranches PNG, upload via Open Cloud, produit un `.rbxmx` | Open source | [GitHub](https://github.com/RaRdq/FigmaRobloxForge) | Lien |
| GuiForge | Éditeur UI web + import Figma, export React-Lua (bêta) | Non précisé | [DevForum](https://devforum.roblox.com/t/guiforge-roblox-ui-editorfigma-export/4834077) | Lien |
| Fusion | Bibliothèque UI réactive (Luau) | Gratuit | [npm @rbxts/fusion](https://www.npmjs.com/package/%40rbxts%2Ffusion), [creation.dev](https://www.creation.dev/tools/scripting-libraries) | Lien (paquet Wally/pesde) |
| React-Luau / Vide | Alternatives déclaratives ; extension Luix (VS Code) pour l'édition | Gratuit | [Luix](https://marketplace.visualstudio.com/items?itemName=ericplane.luix-roblox) | Lien |

### 2.4 3D, textures

| Outil | Usage | Prix | Lien | Intégration |
|---|---|---|---|---|
| Blender + Roblox Blender Plugin | Modélisation, rigs, export FBX ; R15 : plugin presse-papiers souvent plus fiable que FBX (source secondaire) | Gratuit | [docs](https://create.roblox.com/docs/art/modeling/roblox-blender-plugin), [Nilo](https://nilo.io/articles/export-animation-blender-roblox) | Lancement |
| Mesh Generation (Assistant/Cube) | Génération de mesh texturé dans Studio | Inclus | [The Next Web](https://thenextweb.com/news/roblox-ai-assistant-agentic-tools-planning-procedural-models) | Lien |
| Meshy | Texte/image → 3D, export glb/fbx/obj/usdz/stl ; API en crédits (Text to 3D preview = 20 crédits) | Payant (crédits) | [pricing API](https://docs.meshy.ai/api/pricing) | Profonde possible (API → FBX → Assets API) — phase 3 |
| Tripo | Texte/image → 3D, export GLB/FBX/OBJ ; 1 crédit = 0,01 $ | Payant (crédits) | [comparatif Sloyd](https://sloyd.ai/blog/3d-ai-price-comparison) | Profonde possible — phase 3 |
| SurfaceAppearance | PBR sur MeshPart (pas sur Part classique) | Inclus | [DevForum](https://devforum.roblox.com/t/surfaceappearance-studio-beta-released/663449) | Lien (doc) |

### 2.5 Animation, VFX, audio

| Outil | Usage | Prix | Lien | Intégration |
|---|---|---|---|---|
| Moon Animator 2 | Animation dans Studio (créateur xsixx) | 29,99 $ une fois (source secondaire, à vérifier) | [thetoolstrunk](https://thetoolstrunk.com/how-much-is-moon-animator/) | Lien (Creator Store) |
| VFX Forge | Système VFX, API Studio `shared.vfx`, module Emit, compatible Moon Animator | Non précisé | [DevForum](https://devforum.roblox.com/t/plugin-vfx-forge-an-advanced-custom-vfx-system/3867553) | Lien |
| Sine VFX | Plugin VFX (emit, compteur de particules) | 5 $ | [DevForum](https://devforum.roblox.com/t/plugin-sine-vfx-a-vfx-plugin-for-roblox-studio/4803771) | Lien |
| Effect Designer Suite | Plugin VFX open source | Gratuit | [DevForum](https://devforum.roblox.com/t/effect-designer-suite-%E2%80%94-vfx-tooling-assets-and-more/4754553) | Lien |
| Audio Creator Store | 100 000+ sons/musiques gratuits ; seuls les effets sonores sont distribuables sur le store (réponse staff DevForum) | Gratuit | [docs audio](https://create.roblox.com/docs/en-us/audio/assets) | Profonde (recherche + upload via Assets API) — phase 2 |

### 2.6 Tests, déploiement

| Outil | Usage | Prix | Lien | Intégration |
|---|---|---|---|---|
| rbxcloud | CLI/SDK Open Cloud ; `publish` d'un `.rbxl` vers une place ; clé via `RBXCLOUD_API_KEY` ; v0.17.0 | Gratuit, open source | [docs.rs](https://docs.rs/crate/rbxcloud/latest) | Profonde (bouton « Publier ») |
| Roblox/place-ci-cd-demo | Implémentation de référence CI avec Luau Execution | Gratuit | [docs Luau Execution](https://create.roblox.com/docs/cloud/reference/features/luau-execution.md) | Lien + template GitHub Actions |
| Aether | Lance des tests TestEZ sur Roblox Cloud, aide GitHub Actions ; maintenance non vérifiée | Gratuit | [PyPI](https://pypi.org/project/roblox-aether/) | Lancement |
| Mantle | Déploiement déclaratif ; non trouvé dans cette recherche (à vérifier) | — | — | — |

## 3. Formes de produit comparées

| Forme | Faisable | Bloquant |
|---|---|---|
| **Plugin Studio seul** | UI Luau dans un `DockWidgetPluginGui`, appels HTTP (y compris `localhost`) après autorisation de l'utilisateur, intégration directe au DataModel. | Pas de navigateur intégré (aucune API WebView trouvée) ; ne peut pas lancer de programmes (Rokit, Rojo, Blender) ; stockage de clés API dans un plugin = risque ; catalogue limité à du texte et des images uploadées. |
| **Web app / hub** | Catalogue, recherche, liens, comptes ; partageable sans installation. | `apis.roblox.com` appelé depuis le navigateur échoue en CORS (rapports DevForum) → il faut un backend proxy qui manipule les clés ou les tokens OAuth des utilisateurs (responsabilité sécurité, coût serveur, revue OAuth Roblox). Aucun accès aux outils locaux. |
| **Desktop Electron** | Tout le possible : processus locaux, HTTP sans CORS, trousseau OS. | ~85–200 Mo par installation (sources secondaires). |
| **Desktop Tauri 2** | Même périmètre qu'Electron via le backend Rust ; WebView système ; plugins officiels (shell, store, Stronghold chiffré). | Rust à apprendre côté backend ; rendu WebView différent selon l'OS. Bundle annoncé ~3–10 Mo (sources secondaires). |
| **Combinaison retenue : Tauri + plugin compagnon** | Le Panel fait tout ce qui demande l'OS ou Open Cloud ; le plugin fait ce qui demande Studio (insérer, sélectionner, afficher). Roblox documente cette architecture (plugin ↔ logiciel local via `localhost`, logiciel distribué séparément). | Deux livrables à maintenir ; l'utilisateur doit approuver l'accès HTTP du plugin à `localhost` une fois. |

Pourquoi Tauri plutôt qu'Electron : l'app est surtout un lanceur/catalogue avec peu de logique lourde ; la taille et la RAM comptent pour un outil ouvert en permanence à côté de Studio. Electron reste un plan B valable si tu préfères tout en TypeScript.

## 4. Architecture recommandée

```
┌──────────────────────────── Roblox Dev Panel (Tauri 2) ────────────────────────────┐
│ Front : React + TypeScript + Vite + Tailwind                                       │
│   Catalogue · Projet · Assets · Tests/Publish · Config IA (MCP)                     │
│ Back Rust :                                                                         │
│   catalog   → tools.json versionné dans le repo (mis à jour par PR)                 │
│   toolchain → lit/écrit rokit.toml, lance rokit/rojo/lune/selene/stylua/rbxcloud    │
│   opencloud → client HTTP (reqwest) : Assets, Luau Execution, Analytics             │
│   secrets   → clés API dans le trousseau OS (crate keyring) ou Stronghold           │
│   bridge    → petit serveur HTTP sur 127.0.0.1:<port>, jeton aléatoire par session  │
└──────────────────────┬──────────────────────────────────┬──────────────────────────┘
                       │ HTTP localhost (polling)          │ HTTPS
              ┌────────▼────────┐                 ┌───────▼────────┐
              │ Plugin compagnon │                 │ apis.roblox.com │
              │ (Luau, Studio)   │                 │ (Open Cloud)    │
              └────────┬────────┘                 └────────────────┘
                       │
              Roblox Studio ◄── MCP officiel ──► Claude Code / Cursor / VS Code
```

- **Catalogue** : fichier `catalog/tools.json` (nom, catégorie, usage, prix, licence, URL, niveau d'intégration, commande de détection, date de vérification). Il sert aussi de README généré et pourrait alimenter une page web statique plus tard.
- **Clés API** : jamais dans un fichier du projet ni dans le plugin ; une clé par usage (assets, luau-execution, analytics) avec le minimum de scopes.
- **Bridge** : le plugin interroge le Panel (`HttpService:RequestAsync` vers `127.0.0.1`) ; le Panel n'accepte que les requêtes portant le jeton affiché dans le Panel et collé une fois dans le plugin.
- **Repo** : monorepo `app/` (Tauri), `plugin/` (Luau, géré avec Rojo), `catalog/`, `docs/`. CI GitHub Actions : build Tauri Windows/macOS, Selene + StyLua sur le plugin.

## 5. Fonctionnalités par priorité

**MVP (v0.1)**
1. Catalogue filtrable par catégorie, avec prix, licence, lien et date de vérification.
2. Détection des outils installés (Studio, Blender, Rokit, Rojo, Lune, Selene, StyLua) et de leurs versions.
3. Nouveau projet : génère un template Rojo + Rokit + Selene + StyLua (+ Wally ou pesde au choix), puis `rokit install`.
4. Boutons de lancement : ouvrir Studio, `rojo serve`, lint, format, avec sortie console dans le Panel.
5. Assistant MCP : explique et vérifie l'activation du MCP Studio et la config du client IA choisi.

**v0.2**
6. Upload d'assets (images, meshes FBX, audio) par glisser-déposer via Assets API → asset ID copié.
7. Plugin compagnon : insérer l'asset uploadé dans Studio, statut de connexion.
8. Publish d'une place avec rbxcloud (choix saved/published), historique local.

**v0.3**
9. Tests cloud via Luau Execution (TestEZ ou autre), logs dans le Panel, template GitHub Actions.
10. Recherche Creator Store (modèles, sons) depuis le Panel.
11. Tableau d'analytics via Analytics Query API (bêta).

**Plus tard**
12. Génération 3D via Meshy/Tripo (clé de l'utilisateur) → upload automatique.
13. Pipeline Figma → Roblox (intégration d'un des outils §2.3 après test).
14. Catalogue communautaire (contributions par PR, votes).

## 6. Risques et limites

- **Clés Open Cloud** : une clé fuitée donne accès aux places/assets selon ses scopes. Trousseau OS, scopes minimaux, restriction IP quand possible, jamais de clé dans le plugin ni dans Git.
- **OAuth 2.0** : nécessaire seulement si d'autres personnes utilisent le Panel sur leurs comptes sans créer leur clé. Il exige un créateur vérifié par ID, une revue avec vidéo de démo, des scopes justifiés ; en mode privé l'app serait limitée à 10 utilisateurs (à vérifier) ; le support tiers des Assets API est en bêta. → Clés API d'abord.
- **APIs en bêta** : Script Sync, Analytics Query, OAuth tiers peuvent changer ; prévoir des modules isolés.
- **Luau Execution** : une clé sans le bon scope peut répondre « succès » sans effet ; toujours relire le résultat ; 5 tâches/min.
- **Plugin + localhost** : Roblox signale que le logiciel compagnon peut poser des risques de sécurité ; d'où le jeton et l'écoute sur `127.0.0.1` uniquement.
- **Licences** : le Panel ne redistribue aucun plugin payant (Moon Animator, Sine VFX) ni asset tiers ; il ne fait que des liens. Les assets du Creator Store sont soumis aux conditions Roblox ; la musique n'est pas distribuable comme les effets sonores.
- **Outils communautaires** : maintenance variable (Wally non confirmé en 2026, plusieurs plugins Figma récents). Chaque fiche porte une date de vérification.
- **Plateformes** : Studio ne tourne que sur Windows et macOS ; le Panel ciblera ces deux OS.
- **Fiabilité de cette recherche** : plusieurs prix et versions viennent de sources secondaires (marqués « à vérifier ») ; à revalider avant d'écrire `tools.json`.

## 7. Questions à trancher

1. **Forme** : valides-tu desktop Tauri + plugin compagnon, ou préfères-tu commencer par un simple hub web (catalogue de liens, sans intégration) ?
2. **Public** : outil pour toi seul / ton équipe (clés API) ou app publique (OAuth + revue Roblox) ?
3. **OS** : Windows seulement, ou Windows + macOS dès le MVP ?
4. **Stack front** : React + TypeScript te convient, ou tu veux autre chose (Svelte, Vue) ? Rust côté backend te pose-t-il problème (sinon Electron) ?
5. **Toolchain du template** : Rojo ou Argon ? Wally ou pesde ? Luau strict ou roblox-ts ?
6. **IA** : quel client utilises-tu avec le MCP Studio (Claude Code, Cursor, VS Code…) ?
7. **Priorités** : l'ordre MVP → v0.3 te convient-il, ou une fonctionnalité (upload d'assets, publish, analytics) doit-elle passer avant ?
8. **Langue de l'interface** : français, anglais, ou les deux ?
