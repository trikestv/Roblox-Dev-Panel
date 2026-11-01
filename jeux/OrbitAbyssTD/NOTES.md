# OrbitAbyssTD

Créé le 2026-11-01 · Kits : UI, VFX, Animation, Modele3D · Place : OrbitAbyssTD.rbxlx · Plateformes visées : PC, mobile

## Concept
Tower defense coop (1 à 4 joueurs) en 3 mondes, Espace, Terre puis Eau, chacun avec 4 sous-maps de difficulté croissante et 19 tours. Style low-poly néon. La demande complète fait foi : `docs/CAHIER_DES_CHARGES.md`.

## Boucle de jeu
1. Poser et améliorer des tours pendant les vagues d'ennemis, vagues après vague.
2. Gagner des pièces du monde en fin de partie, acheter des tours et composer son deck de 5.
3. Battre la sous-map suivante, puis débloquer le monde suivant (progression repartie de zéro dans chaque monde).

## Systèmes
| Système | Côté | Fichiers | État |
|---|---|---|---|
| Points d'entrée | serveur + client | ServerScriptService/Main.server.luau, StarterPlayerScripts/Main.local.luau | fait |

## Hors Script Sync (seulement dans OrbitAbyssTD.rbxlx)
Rien pour l'instant : place Baseplate d'origine (Workspace, Lighting par défaut).

## Décisions
- 2026-11-01 : le dossier `src` du cahier des charges correspond à `jeux/OrbitAbyssTD` : Script Sync impose `jeux/<Jeu>/<Service>/`, et `/nouveau-jeu` crée cette structure.
- 2026-11-01 : Script Sync reste le seul lien vivant avec Studio. `default.project.json` sert au sourcemap (Rojo 7.7.1), avec une `syncRule` pour `.local.luau`, que Rojo ne reconnaît pas seul. Pas de `rojo serve` en parallèle.
- 2026-11-01 : Lune 0.11.1, Rojo 7.7.1 et luau-lsp 1.70.1 ajoutés à `rokit.toml` (racine du panel). luau-lsp contrôle `--!strict` hors Studio, ce que Selene ne fait pas.
- 2026-11-01 : `require("./x")`, `require("@self/x")` et `require("@game/ReplicatedStorage/x")` fonctionnent dans Studio 0.745 ; `require("./x")` et `"../x"` fonctionnent sous Lune. Un module pur peut donc être partagé tel quel entre le jeu et le simulateur.
- 2026-11-01 : `.gitattributes` local (`*.luau eol=lf`) : avec `core.autocrlf=true`, un checkout remettrait du CRLF et StyLua verrait tous les fichiers en écart.
- 2026-11-01 : MCP officiel de Studio (`mcp__Roblox_Studio__*`) pour ce projet. Les outils cités par le cahier (`run_code`, `insert_model`…) sont ceux de l'ancien `rbx-studio-mcp.exe`, utilisé par Claude Desktop : il n'a pas de capture d'écran.
- 2026-11-01 : OK de l'utilisateur sur l'étape 2. Q1 : les 28 écarts sont acceptés. Q2 : une paire perk et ultime par gabarit (19). Q3 : les deux caméras, orbitale et avatar, au choix du joueur par un bouton, orbitale par défaut. Q4 : publication sous un groupe, à désigner à l'étape 1b.
- 2026-11-01 : le personnage existe toujours en partie, pour une bascule de caméra immédiate. Il est purement visuel : le noyau l'ignore, tours et ennemis sont sans collision, et le placement ne dépend pas de sa position. `StreamingEnabled` reste à false.
- 2026-11-01 : étape 2 livrée : `docs/ARCHITECTURE.md`, `docs/SCHEMA_CONFIGS.md`, `docs/DECISIONS.md`, `docs/schema/`. Les ids de constats (`ECO-`, `LAC-`, `MON-`, `CON-`, `CONX-`, `OUB-`) se résolvent dans `docs/audit/` : `audit_index.md`, `audit.json`, `CORRECTIONS.md`. Banc de schéma et prototype du moteur dans `tools/banc/`, hors jeu, à relancer par `lune run jeux/OrbitAbyssTD/tools/banc/lancer.luau` depuis la racine du panel. Les scripts cités dans les preuves d'`audit.json` sont restés dans le scratchpad de session, et disparaissent avec lui.

## Faits vérifiés dans Studio 0.745, 2026-11-01

Ils priment sur l'audit.

- `Enum.Font.GothamBold` et `Enum.Font.FredokaOne` existent et s'affichent, accents compris, après un court chargement. `Enum.Font.Montserrat` a pour nom d'item `Gotham`.
- `MarketplaceService.UserOwnsGamePassAsync`, `BindReceiptHandler`, `GetProductInfoAsync` existent ; `UserOwnsGamePassId` n'existe pas.
- `StudioTestService.ExecuteMultiplayerTestAsync` et `AssetService.CreateAssetAsync` existent, non essayés : le second crée un asset, il faut l'accord de l'utilisateur.
- `Lighting.Technology` n'est pas lisible, même en contexte plugin. `LightingStyle` (actuel Soft) et `PrioritizeLightingQuality` (actuel true) sont lisibles, et `LightingStyle` s'écrit en Edit par `execute_luau`.
- `Workspace.StreamingEnabled` vaut true par défaut dans cette place.
- `RunService:IsEdit()` est refusé aux scripts de jeu ; `IsRunning()` passe.
- `execute_luau` n'a pas le niveau de permission d'un script de jeu : seul un vrai playtest prouve qu'une API passe.
- Studio est connecté par le MCP officiel, Script Sync est lié sur ServerScriptService, ReplicatedStorage et StarterPlayerScripts. StarterCharacterScripts n'est pas lié.

## Bugs connus et pièges
- Corrigé le 2026-11-01 : `RunService:IsEdit()` provoquait une erreur dans les scripts de jeu (capacité plugin, Studio 0.745), ce qui arrêtait `Main.server` à `Reseau.Initialiser()`. Remplacé par `IsRunning()` dans `kit/` et la copie du jeu.
- `screen_capture` en Play renvoie un écran sombre, ou bloque plus de 2 minutes, quand la fenêtre de Studio est minimisée, avec ou sans caméra. Fenêtre restaurée sans focus : capture correcte dans les deux cas. Une capture sombre du 2026-11-01 sans caméra, fenêtre non minimisée, reste inexpliquée.
- `require(module:Clone())`, l'astuce du panel contre le cache d'`execute_luau`, échoue sur un module en `require("./x")` non parenté, et un clone parenté crée un doublon dans un service lié. Noyau et config se vérifient sous Lune ou par `DebugStudio` en playtest. À porter dans `CLAUDE.md` après le OK.
- `stylua --check` en grand volume dans un pipe Git Bash plante (`I/O error`) : rediriger la sortie vers un fichier.
- `luau-lsp` ne résout pas les `require(... :WaitForChild(...) :: ModuleScript)` du kit, ni ceux des deux `Main` : le contrôle `--!strict` ne couvre que le code du jeu écrit en `require` par chaîne.
- Graphify lit le `.luau` comme du Lua : les annotations de type comptent comme des erreurs de syntaxe (36 fichiers sur 44 extraits partiellement au 2026-11-01), et les `require(script.Parent.X)` restent en arêtes pendantes (125). Le graphe est un plan, pas un inventaire complet du code.

## TODO
- [x] Étape 1 : MCP Studio, MCP Blender, structure, CLAUDE.md du jeu.
- [ ] Redémarrer Claude Code pour charger `blender` (déclaré après le démarrage de la session de création) : nécessaire seulement à partir de l'étape 7.
- [x] Étape 2 : arborescence et schéma des configs présentés à l'utilisateur le 2026-11-01.
- [x] Étape 2 : OK reçu, écarts portés dans `CLAUDE.md`.
- [ ] Étape 1b (manuelle) : désigner le groupe, publier en privé, activer API Services, noter PlaceId et UniverseId ici, tester le téléport aller-retour à 2 comptes.
- [ ] Étape 3 : noyau, horloge simulée, armure et traits, partie à N joueurs, protocole, pools, silhouettes.
