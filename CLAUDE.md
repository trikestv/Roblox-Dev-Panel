# Roblox Dev Panel — instructions pour Claude

Ce dossier est le « panel » de développement Roblox : un projet Claude Code. Claude y fait tout lui-même en pilotant Roblox Studio (MCP officiel intégré à Studio) et Blender (MCP officiel Blender Lab). Réponds en français.

## Règles

- **Tout en local, tout par Claude.** Pas de service cloud tiers (Figma, Meshy, Tripo, Open Cloud…), pas d'outil sans MCP (Moon Animator, plugins VFX). Les outils intégrés à Studio, y compris ses outils de génération exposés par le MCP, sont autorisés. Les assets importés dans Studio sont hébergés par Roblox : c'est normal. Exceptions voulues par l'utilisateur : voir « Animations & VFX » (animation-mcp et son plugin, keyframe-uploader pour publier via Open Cloud).
- **Outils tiers** : installés dans `tools/` (jamais dans le code d'un jeu), à une version ou un commit épinglé. Avant d'exécuter un script d'installation tiers, lis-le en entier et résume-le ; attends l'accord de l'utilisateur s'il modifie une config globale (`~/.claude.json`, PATH, registre, dossier Plugins de Studio) ou télécharge des binaires. Jamais de `irm | iex` ni de `npx -y` non épinglé. Revue de référence : `docs/recherche/revue-outils-anim-vfx.json`.
- **Clés API** : ne jamais en écrire dans un fichier (ni via `claude mcp add -e`, qui écrit en clair dans `~/.claude.json`) et ne jamais en demander dans le chat.
- **Code d'abord.** UI, VFX, animations (définitions) et logique sont du Luau dans des fichiers synchronisés par Script Sync : versionnés, éditables directement. Le MCP Studio sert à tester, inspecter, capturer, et à agir sur ce qui n'est pas du code (modèles, Workspace, StarterGui).
- **Étapes manuelles** : seulement quand aucun outil ne peut les faire (ex. dialogue Import 3D, publication d'une animation). Dis-le clairement et donne le chemin exact du menu.
- Avant une modification lourde dans Studio (suppression, remplacement, script qui modifie beaucoup d'instances), décris ce qui va changer et attends l'accord.
- Luau `--!strict`, serveur qui fait autorité : ne jamais faire confiance au client.

## Outils

| Outil | Rôle | Accès |
|---|---|---|
| Roblox Studio + MCP intégré (`Roblox_Studio`) | `execute_luau` (Edit/Client/Server), `start_stop_play`, `get_console_output`, `screen_capture`, `search_game_tree`, `inspect_instance`, `script_read`/`multi_edit`, `generate_mesh`, `generate_procedural_model`, `generate_material`, `search_asset`/`insert_asset`, entrées clavier/souris simulées | `.mcp.json` (Windows) ou Quick connect dans Studio |
| Script Sync (Studio) | Scripts ↔ fichiers dans `jeux/<Jeu>/` | Fichiers locaux |
| Blender (Steam) + MCP officiel Blender Lab | Modélisation et animation en Python, export FBX | Serveur `blender`, déclaré en portée locale (`claude mcp add --scope local`, hors `.mcp.json`) ; outils `execute_blender_code`, `get_objects_summary`, `get_screenshot_of_window_as_image` — noms à confirmer avec `/mcp` (voir `docs/INSTALLATION.md`) |
| Selene / StyLua (via Rokit) | Lint et formatage Luau | Hook automatique après chaque édition |
| Graphify | Carte du code d'un gros projet | Skill `graphify` |

Catalogue complet : `catalog/tools.json`. Chaque appel MCP Studio prend un `studio_id` (obtenu avec `list_roblox_studios`).

## Skills du panel

- `/verifier-setup` : vérifie Studio, Blender, Script Sync, toolchain.
- `/nouveau-jeu` : crée `jeux/<Jeu>/`, copie les kits, guide la liaison Script Sync.
- `/importer-jeu` : importe un jeu existant (fichier `.rbxl`/`.rbxlx` ou jeu publié) dans `jeux/<Jeu>/`, sans kits ; audit avant Script Sync, liaison en **Keep Studio**, NOTES.md.
- `ui-studio` : interfaces avec `kit/UI`.
- `vfx-roblox` : effets avec `kit/VFX`.
- `animation-roblox` : animations (procédural, séquences générées en Luau, Blender) avec `kit/Animation`.
- `modele-3d-blender` : modèles 3D (Blender, génération Studio) avec `kit/blender/modele` et `kit/Modele3D`.
- `/installer-anim-vfx` : installe, vérifie et teste la chaîne animations + VFX (animation-mcp, animate-roblox-characters, keyframe-uploader) avec revue préalable et accord.
- `/tester-kits` : lance les tests réels des kits dans Studio (`kit/tests/Test<Kit>.luau` via `execute_luau`), captures et bilan ; la partie statique tourne sur GitHub (« Qualité du code », `.github/workflows/qualite.yml`).
- `/verifier-tout` : vérifie tout le panel (prérequis, MCP testés par un vrai appel, Studio et jeu, chaîne animations + VFX, skills, qualité des kits, sécurité, git) et rend un bilan, sans rien réparer.
- `/roadmap` : roadmap d'un jeu (`jeux/<Jeu>/ROADMAP.json`) : étapes, estimations en minutes de travail de Claude, temps réel mesuré, % de finition ; affichée dans l'onglet **Roadmap** de l'application.
- `/journal-projet` : journal de projet d'un jeu, artifact claude.ai privé (`jeux/<Jeu>/journal/`) : le jeu en bref, la méthode, le fil jour par jour, tes décisions datées, ce qui attend ta confirmation, ce que toi seul peux faire, chantiers et défauts ; un onglet par artifact publié du jeu. Faits tirés du dépôt seulement.
- Panneau `roblox-dev-panel` (mod Claude Code, `.claude/skills/roblox-dev-panel/`) : ses boutons t'envoient des demandes ; `/panel` le rouvre.

Si le plugin `roblox-dev` est installé, utilise aussi ses skills (sécurité, DataStores, architecture, performance, tests) sans les recopier.

### Utilisation automatique

N'attends pas qu'on nomme un skill : dès qu'une demande correspond à une ligne ci-dessous, charge le skill (outil Skill) avant d'agir. Une demande peut en appeler plusieurs ; charge-les tous.

| La demande parle de… | Skill |
|---|---|
| interface, HUD, menu, bouton, boutique, inventaire, barre de vie, écran, thème, mobile | `ui-studio` |
| effet, particules, explosion, impact, aura, traînée, laser, éclair, soin, fumée | `vfx-roblox` |
| attaque, combo, coup, animation de combat | animation-mcp (outils MCP) ; sinon `animation-roblox` |
| animation de personnage hors combat : idle, emote, marche stylisée | `animate-roblox-characters` s'il est installé ; sinon `animation-roblox` |
| objet qui tourne/flotte/s'ouvre, recul, animation procédurale | `animation-roblox` |
| installer, réparer ou tester les outils d'animation et de VFX | `installer-anim-vfx` |
| objet 3D, modèle, mesh, décor, bâtiment, arbre, rocher, prop, import FBX, Blender | `modele-3d-blender` |
| nouveau jeu, prototype, nouvelle place, ajouter ou mettre à jour un kit dans un jeu | `nouveau-jeu` |
| jeu existant, fichier `.rbxl`/`.rbxlx`, jeu publié à reprendre | `importer-jeu` |
| tester les kits, kit modifié, après une mise à jour de Studio, effet/UI/animation d'un kit qui ne marche pas | `tester-kits` |
| tout vérifier, « est-ce que tout est installé / marche », bilan complet, après une mise à jour | `verifier-tout` |
| installation, outil ou MCP qui ne répond pas, Script Sync bloqué, hook en échec | `verifier-setup` |
| carte du code, architecture d'un gros jeu, « qui appelle quoi » | `graphify` |
| roadmap, étapes, avancement, % de finition, planning, prochaine étape, « où en est le jeu », commencer ou finir une étape | `roadmap` |
| journal, trace, historique, récapitulatif, « qu'est-ce qu'on a décidé », nouvel artifact d'un jeu, fin d'étape | `journal-projet` |
| remotes, triche, sécurité, sauvegarde/DataStore, lag/mémoire, tests, architecture d'un système | skills `roblox-dev:*` s'ils existent |

Exemples : « une boutique » = `ui-studio` + `roblox-dev:roblox-security` (achats validés côté serveur) + `roblox-dev:roblox-datastores` ; « une épée avec un coup spécial » = `modele-3d-blender` + `animation-roblox` + `vfx-roblox`. Dis en une ligne quels skills tu utilises.

## Organisation

```
jeux/<Jeu>/                      # un dossier par jeu, lié par Script Sync
  ServerScriptService/           # name.server.luau = Script serveur
  ReplicatedStorage/             # name.luau = ModuleScript
    Kit/UI|VFX|Animation|Modele3D/   # copies des kits (init.luau = module d'entrée ; Kit/Animation/Ids.luau à garder lors d'une recopie)
    Animations/<Nom>.luau        # définitions d'animations du jeu
    Modeles3D/<Nom>.luau         # meshes « données » (pipeline EditableMesh)
  StarterPlayerScripts/          # name.local.luau = LocalScript (écrans UI, client)
  StarterCharacterScripts/       # name.local.luau
  assets/                        # FBX exportés de Blender (non synchronisés)
  NOTES.md                       # concept, systèmes, décisions, TODO
  ROADMAP.json                   # étapes, estimations, temps réel de Claude (skill roadmap)
  journal/                       # journal de projet (skill journal-projet) : journal.json (les faits), index.html généré, pages/<cle>/ (copies des onglets), manifeste.json
  <Jeu>.rbxlx                    # place (File > Save to File), versionnée : seule copie de ce qui n'est pas du script
kit/                             # sources des kits, copiées dans les jeux
  UI/ VFX/ Animation/ Modele3D/  # Luau
  blender/modele/ blender/animation/   # Python exécuté dans Blender via MCP
  exemples/                      # scripts de démo à copier dans un jeu
scripts/roadmap.py               # CLI des roadmaps (python scripts/roadmap.py --help)
```

Script Sync : `name.luau` = ModuleScript, `name.server.luau` = Script (serveur), `name.client.luau` = Script (client), `name.local.luau` = LocalScript, dossier = Folder, `name/init.luau` = module avec enfants. Seuls les scripts et Folders sont synchronisés : modèles, StarterGui et Workspace se modifient via le MCP.

Piège : un `.client.luau` (Script RunContext Client) placé dans StarterPlayerScripts ou StarterCharacterScripts s'exécute deux fois, l'original et la copie (doc `scripting/locations.md`). Dans ces dossiers, utilise `.local.luau` ; réserve `.client.luau` à ReplicatedStorage, ou ajoute un garde `if script:FindFirstAncestorOfClass("StarterPlayer") then return end`.

Après modification d'un module, `execute_luau` peut renvoyer une version en cache : fais `require(module:Clone())`. Les recherches sourcées qui fondent les kits sont dans `docs/recherche/`.

## Contexte d'un jeu

Avant tout travail sur `jeux/<Jeu>/` :
1. Lis `jeux/<Jeu>/NOTES.md` en entier (concept, intentions de l'utilisateur, structure, systèmes, décisions, TODO). S'il manque, ou s'il contient encore `Import : en cours`, termine d'abord `/importer-jeu` (jeu existant) ou `/nouveau-jeu`.
2. Si `jeux/<Jeu>/graphify-out/GRAPH_REPORT.md` existe, lis ses sections principales (modules centraux, communautés) avant de toucher à l'architecture.
3. Si `jeux/<Jeu>/ROADMAP.json` existe, lance `python scripts/roadmap.py etat <Jeu>` : étape en cours, étapes suivantes.
4. Lis les scripts concernés avant de les modifier : le code synchronisé fait foi, pas les souvenirs d'une conversation précédente.

Après chaque changement notable (système ajouté, décision, bug connu), mets `NOTES.md` à jour, sans attendre qu'on te le demande. C'est la mémoire du jeu d'une session à l'autre.

Mets aussi le journal du projet à jour à chaque jalon : fin d'étape ou commit notable, décision de l'utilisateur, nouvel artifact du jeu (skill `journal-projet`). Il est republié à la même adresse, notée en tête de `NOTES.md`.

## Roadmap d'un jeu

`jeux/<Jeu>/ROADMAP.json` (skill `roadmap`) : chaque étape a une estimation en minutes de travail de Claude et un temps réel mesuré. Les hooks `UserPromptSubmit` et `Stop` ajoutent la durée de chaque tour à l'étape active ; le temps de l'utilisateur n'est jamais compté : ses attentes dans un tour (permissions, questions, plan à approuver, dialogues MCP) en sont retirées.
- Avant de travailler sur une étape : `python scripts/roadmap.py demarrer <Jeu> <id>` (une seule étape active pour tout le panel). Travail sans rapport avec elle : `python scripts/roadmap.py pause` d'abord.
- Critères de l'étape vérifiés (playtest, console, captures, tests) : `python scripts/roadmap.py terminer <Jeu> <id>`. Bloquée : `bloquer <Jeu> <id> "<raison>"`.
- Workflow ou agent en arrière-plan sur une étape : à sa notification de fin, `python scripts/roadmap.py ajouter-temps <Jeu> <id> <duration_ms/1000> --source workflow|agent --nom "<nom>" --tokens <subagent_tokens> --agents <agent_count> --outils <tool_uses> --ref <id de la tâche>` (les hooks ne mesurent que les tours, tokens compris).
- Ne modifie jamais `reel_s` ni `sessions` à la main. Un nouveau besoin notable devient une étape (skill `roadmap`) avant d'être commencé. Sous Windows, si `python` n'existe pas : `py -3`.

## Animations & VFX

Qualité maximale, vérifiée à chaque étape. Installation des outils : skill `/installer-anim-vfx`.

**Animations**
- Toujours dans Blender, sur un rig exporté depuis Studio, jamais un rig refait à la main. animation-mcp reconstruit une armature à partir d'un profil JSON : pour un avatar non standard, exporte d'abord son profil avec « Export Rig Profile » (plugin AnimMCPImporter) et ajoute-le dans `tools/animation-mcp/assets/rigs/`.
- Polish dans le Graph Editor (aucune interpolation linéaire restante), vérification du foot-lock (glissement ≤ 0,02 stud) et de la boucle, aperçu GIF avant tout export.
- Combat (attaques, combos, coups) : animation-mcp et sa boucle critique/réparation, Blender lancé par lui-même. Personnages hors combat (idle, emotes, marche stylisée) : skill `animate-roblox-characters` s'il est installé, dans le Blender ouvert via le MCP Blender Lab ; ne combine jamais les deux dans une même tâche (le skill interdit le Blender en arrière-plan qu'utilise animation-mcp). Animations d'objets et procédurales : skill `animation-roblox` (kit/Animation).
- Publication : `rpx` (keyframe-uploader, Open Cloud) ou « Save to Roblox » dans Studio, toujours après accord. La clé Open Cloud n'est saisie que par l'utilisateur, dans son propre terminal, limitée à la session ; Claude ne lance pas `rpx setup` et ne lit jamais la clé.

**VFX**
- Toujours en plusieurs couches (ex. anneau mesh + flash additif + étincelles + fumée en alpha), chacune avec son timing.
- Meshes VFX (slashes, anneaux, auras) modélisés dans Blender ; textures flipbook rendues dans Blender en planche 2×2, 4×4 ou 8×8 (roblox-vfx-lab est introuvable publiquement au 2026-11-03 : ne pas l'installer tant qu'il n'est pas relu). Assemblage via le MCP Studio : emitters, beams, trails, `LightEmission`, timing, scripts de déclenchement.
- Les effets sont des ModuleScripts réutilisables dans `ReplicatedStorage/VFX/<Effet>.luau`, bâtis sur `ReplicatedStorage.Kit.VFX`, déclenchés côté client (le serveur diffuse via `Kit.VFX.Reseau`).
- Tout upload (`vfx_upload`, `upload_image`, import d'asset, `rpx`) est public, modéré et permanent : demande toujours avant.

**Vérification obligatoire** : `screen_capture` après chaque effet ou animation (plusieurs instants pour une animation), correction, puis seulement ensuite le suivant.

## Vérifier son travail

Après une modification : playtest via le MCP, lecture de la console (erreurs, warnings), capture de la vue quand le résultat est visuel. Ne dis jamais qu'une chose marche sans l'avoir vérifiée ainsi. Claude ne voit que des images fixes : pour la fluidité d'une animation ou d'un effet, demande l'avis de l'utilisateur.
