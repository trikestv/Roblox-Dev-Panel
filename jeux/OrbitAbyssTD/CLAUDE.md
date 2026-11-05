# OrbitAbyssTD — instructions pour Claude

## Règles permanentes

1. **Graphify obligatoire** : à chaque commit ou lot de mises à jour (feature, fix, lot d'assets, série d'équilibrage), lance `/graphify . --update` depuis le dossier du jeu et vérifie que `graphify-out/` (HTML + JSON + rapport) est à jour. Une tâche n'est jamais « terminée » tant que graphify n'a pas tourné. Ajoute à chaque maj une ligne `graphify: OK <date> <résumé>` dans `CHANGELOG.md`.
2. Avant de finir une tâche : depuis la racine du panel, `stylua jeux/OrbitAbyssTD` puis `selene jeux/OrbitAbyssTD`, zéro erreur, zéro warning. (Le `src` du cahier des charges est ce dossier : Script Sync impose `jeux/<Jeu>/<Service>/`.)
3. Luau `--!strict` dans tous les scripts.
4. Serveur autoritaire : le client n'envoie que des intentions (placer, améliorer, vendre, cibler) ; le serveur valide argent, position, cooldowns, rate limit.
5. Après chaque système : playtest via le MCP Roblox Studio, lis la console, fais une capture, corrige avant de passer à la suite. Ce qui sort de Studio (téléport, reprise de verrou, achats réels) : tests Lune, puis checklist sur client publié à 2 comptes.
6. Toutes les stats (tours, ennemis, vagues, maps, difficultés) sont dans des modules de config data-driven, jamais en dur dans la logique. Ajouter une tour ou une map = ajouter une entrée de config, plus ses textes et ses assets (`docs/SCHEMA_CONFIGS.md` §8).

## Vérification dans Studio

- **Capture en Play** : si la fenêtre de Studio est minimisée, `screen_capture` renvoie un écran sombre ou bloque plus de 2 minutes, avec ou sans caméra. Vérifier d'abord la fenêtre, et la restaurer sans prendre le focus (`ShowWindow`, `SW_SHOWNOACTIVATE`). `camera_position` et `look_at_position` servent seulement à cadrer (vérifié le 2026-11-01, Studio 0.745).
- **Permissions** : `execute_luau` n'a pas le niveau de permission d'un script de jeu. Une API refusée aux scripts peut y passer : ne valider un code qu'avec un vrai playtest et sa console.
- `RunService:IsEdit()` est interdit aux scripts de jeu (capacité plugin) : utiliser `RunService:IsRunning()`.
- **Connexions** : Script Sync est le seul lien avec Studio. Rojo sert au sourcemap, jamais de `rojo serve` en parallèle.
- **Modules** : le noyau et la config se vérifient sous Lune, ou par `DebugStudio` en playtest. Jamais par `require(module:Clone())` : un module en `require("./x")` non parenté échoue, et un clone parenté crée un doublon dans un service lié.
- **`--!strict`** : Selene ne contrôle pas les types. `luau-lsp analyze` le fait sur le code du jeu, écrit en `require` par chaîne.

## Références

- `docs/CAHIER_DES_CHARGES.md` : la demande d'origine, complète et non modifiée. Elle fait foi pour le jeu, sauf les écarts acceptés dans `docs/DECISIONS.md` ; toute nouvelle divergence est tranchée avec l'utilisateur puis notée dans `NOTES.md`.
- `docs/ARCHITECTURE.md`, `docs/SCHEMA_CONFIGS.md`, `ReplicatedStorage/Noyau/Types.luau` : la conception validée, à suivre. Son plan amendé (§12) remplace la section 5 du cahier.
- `docs/DECISIONS.md` : questions ouvertes, écarts au cahier, valeurs par défaut. `docs/audit/` : détail des constats cités (`ECO-`, `LAC-`, `MON-`, `CON-`).
- `NOTES.md` : mémoire du jeu (état des systèmes, décisions, TODO), à lire en entier avant tout travail.
- `CHANGELOG.md` : une entrée par mise à jour, avec sa ligne `graphify: OK`.

## Découpage

Le code, les dossiers et les commits suivent les boutons du panel : **UI**, **VFX**, **Animation**, **Modèle 3D**, **Système**.

## Fin d'étape

Chaque étape du plan se termine par : playtest Studio + capture, `stylua` + `selene`, `/graphify`, ligne dans `CHANGELOG.md`, résumé en 3 lignes.
