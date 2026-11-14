---
name: nouveau-jeu
description: Crée un nouveau jeu dans jeux/<NomDuJeu>/ (dossiers ServerScriptService, ReplicatedStorage, StarterPlayerScripts, StarterCharacterScripts au nommage Script Sync), y copie les kits demandés (UI, VFX, Animation, Modele3D) dans ReplicatedStorage/Kit/, écrit les scripts d'entrée Main.server.luau (Script serveur) et Main.local.luau (LocalScript client), les dossiers assets/, ReplicatedStorage/Animations et ReplicatedStorage/Modeles3D et un NOTES.md, guide les 3 étapes manuelles dans Studio (nouvelle place, File > Save to File, liaison Script Sync de chaque service) puis vérifie par le MCP Studio (search_game_tree, InstanceFileSyncService, playtest sans erreur) et crée le journal du projet (artifact privé, skill journal-projet). Sert aussi à ajouter un kit à un jeu existant ou à mettre à jour la copie d'un kit (diff avant écrasement). À utiliser dès que l'utilisateur veut commencer un jeu, un prototype ou une place, ou recopier un kit modifié dans un jeu.
argument-hint: "<NomDuJeu> [UI] [VFX] [Animation] [Modele3D]"
---

# Nouveau jeu

Jeu qui existe déjà (fichier `.rbxl`/`.rbxlx`, jeu publié) : utiliser `/importer-jeu`, pas ce skill (ici le disque fait foi et la liaison se fait en Keep Disk, ce qui effacerait les scripts d'une place existante).

`$ARGUMENTS` : nom du jeu puis kits voulus (ex. `ChasseAuTresor UI VFX`). Commandes Bash lancées depuis la racine du panel. Outils Studio : serveur `Roblox_Studio` (`mcp__Roblox_Studio__<outil>`), chaque appel prend `studio_id` (`list_roblox_studios`).

Résultat :

```
jeux/<NomDuJeu>/
  ServerScriptService/Main.server.luau     Script RunContext Server : point d'entrée serveur
  ReplicatedStorage/Kit/<Module>/init.luau ModuleScript du kit, ses modules en enfants
  ReplicatedStorage/Animations/.gitkeep    si kit Animation : définitions <Nom>.luau (skill animation-roblox)
  ReplicatedStorage/Modeles3D/.gitkeep     si kit Modele3D : meshes « données » <Nom>.luau (skill modele-3d-blender)
  StarterPlayerScripts/Main.local.luau     LocalScript : point d'entrée client (écrans UI en .local.luau à côté)
  StarterCharacterScripts/.gitkeep         vide pour l'instant
  assets/.gitkeep                          FBX et .blend exportés de Blender (non synchronisés)
  NOTES.md                                 concept, boucle, systèmes, décisions, TODO
  journal/                                 journal du projet, artifact privé (section 6, étape 5, skill journal-projet)
  <NomDuJeu>.rbxlx                         place, enregistrée par l'utilisateur (étape 5), versionnée
```

## 1. Nom et kits

- Nom : lettres sans accent, chiffres, `_` ; commence par une lettre ; 50 caractères max ; pas d'espace (il sert de nom de dossier, de fichier `.rbxlx` et de préfixe de logs) ; différent des jeux existants (`list_roblox_studios` identifie une place locale par son seul nom). Proposer une correction si besoin (`Chasse au trésor` → `ChasseAuTresor`).
- `jeux/<NomDuJeu>/` ne doit pas exister. S'il existe : ne rien écraser, proposer « Ajouter ou mettre à jour un kit » (section 8).
- Kits disponibles = dossiers de `kit/` qui ont un `init.luau` (`kit/blender/` et `kit/exemples/` ne se copient jamais) :
  ```bash
  for d in kit/*/; do [ -f "${d}init.luau" ] && basename "$d"; done
  ```
  Attendus : `Animation`, `Modele3D`, `UI`, `VFX`. Si l'utilisateur n'a rien précisé, demander en une question, avec une proposition tirée du concept : UI (écrans, HUD), VFX (effets), Animation (personnages, PNJ, objets animés), Modele3D (modèles importés ou générés, meshes depuis Blender). Ne copier que les kits demandés.

## 2. Arborescence et copie des kits

```bash
nom="NomDuJeu"            # remplacer
kits="UI VFX"             # kits demandés, séparés par des espaces
racine="jeux/$nom"
if [ -e "$racine" ]; then
  echo "$racine existe déjà : rien n'est créé"
else
  mkdir -p "$racine/ServerScriptService" "$racine/ReplicatedStorage/Kit" "$racine/StarterPlayerScripts" \
    "$racine/StarterCharacterScripts" "$racine/assets"
  for k in $kits; do
    if [ -f "kit/$k/init.luau" ]; then cp -R "kit/$k" "$racine/ReplicatedStorage/Kit/$k"; else echo "kit/$k introuvable"; fi
  done
  case " $kits " in *" Animation "*) mkdir -p "$racine/ReplicatedStorage/Animations" && touch "$racine/ReplicatedStorage/Animations/.gitkeep" ;; esac
  case " $kits " in *" Modele3D "*) mkdir -p "$racine/ReplicatedStorage/Modeles3D" && touch "$racine/ReplicatedStorage/Modeles3D/.gitkeep" ;; esac
  touch "$racine/StarterCharacterScripts/.gitkeep" "$racine/assets/.gitkeep"
  echo "fichiers non .luau dans les kits :"; find "$racine/ReplicatedStorage/Kit" -type f ! -name '*.luau'
  find "$racine" -type f | sort
fi
```

Un fichier autre que `.luau` dans un kit est ignoré par Script Sync : le signaler, ne pas le supprimer de `kit/`. Les `.gitkeep` gardent les dossiers vides dans Git ; Script Sync les ignore, et un dossier sans script n'apparaît dans Studio qu'à son premier module (`Animations`, `Modeles3D`). `assets/` ne porte le nom d'aucun service : jamais synchronisé. `cp` ne déclenche pas le hook StyLua/Selene : les kits sont déjà formatés.

## 3. Scripts d'entrée

Écrire avec l'outil Write (le hook formate et lint chaque fichier), en remplaçant `NomDuJeu` et en **gardant seulement les blocs des kits copiés**. Un seul script par côté : les systèmes du jeu seront des ModuleScripts requis ici (doc `scripting/locations.md`, Recommendations). Un `require` sans variable charge le kit dès le démarrage, pour qu'une erreur de chargement sorte tout de suite dans la console ; dès qu'un système s'en sert, en faire une locale (`local UI = require(...)`) — une locale inutilisée ferait échouer Selene (`unused_variable`).

`jeux/<NomDuJeu>/ServerScriptService/Main.server.luau` :

```lua
--!strict
-- Point d'entrée serveur de NomDuJeu (Script RunContext Server, seul script serveur du jeu).
-- Les systèmes vont dans des ModuleScripts (ServerScriptService/Systemes/<Nom>.luau) requis puis démarrés ici.
-- Le serveur fait autorité : il valide tout ce que les clients envoient (type, portée, cooldown, droits).

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Kit = ReplicatedStorage:WaitForChild("Kit")

-- [VFX] crée les remotes de diffusion ; ensuite Reseau.Diffuser(...) seulement après validation gameplay.
local Reseau = require(Kit:WaitForChild("VFX"):WaitForChild("Reseau") :: ModuleScript)
Reseau.Initialiser()

-- [Animation] PNJ et modèles animés côté serveur : Animation.Pour(humanoidDuPnj).
require(Kit:WaitForChild("Animation") :: ModuleScript)

-- [Modele3D] copies de modèles préparés (Modele3D.Dupliquer) et ancres de meshes « données » (Modele3D.PoserAncre).
require(Kit:WaitForChild("Modele3D") :: ModuleScript)

print("[NomDuJeu] serveur prêt")
```

Le kit UI n'est jamais requis côté serveur (il construit des interfaces client).

`jeux/<NomDuJeu>/StarterPlayerScripts/Main.local.luau` (LocalScript : un `.client.luau` dans StarterPlayerScripts tournerait deux fois, l'original et sa copie [scripting/locations.md]) :

```lua
--!strict
-- Point d'entrée client de NomDuJeu (LocalScript, copié dans PlayerScripts de chaque joueur).
-- Le client affiche et envoie des intentions ; le serveur décide.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Kit = ReplicatedStorage:WaitForChild("Kit")

-- [UI] interfaces (skill ui-studio) : écrans construits ici ou dans des modules requis ici.
require(Kit:WaitForChild("UI") :: ModuleScript)

-- [VFX] rend les effets diffusés par le serveur (Reseau.Diffuser côté serveur).
local ReseauVFX = require(Kit:WaitForChild("VFX"):WaitForChild("Reseau") :: ModuleScript)
ReseauVFX.Ecouter()

-- [Animation] animations du personnage local : Animation.Pour(humanoid).
require(Kit:WaitForChild("Animation") :: ModuleScript)

-- [Modele3D] visuels des ancres posées par le serveur : Modele3D.SuivreAncres(), un seul appel par client et
-- seulement quand ReplicatedStorage/Modeles3D contient un module (sinon WaitForChild attend sans fin).
require(Kit:WaitForChild("Modele3D") :: ModuleScript)

print(`[NomDuJeu] client prêt ({Players.LocalPlayer.Name})`)
```

Si aucun kit n'est copié : garder seulement l'en-tête et le `print` ; retirer alors `local Kit = …` et le `local ReplicatedStorage = …` devenus inutiles.

## 4. NOTES.md

Écrire `jeux/<NomDuJeu>/NOTES.md`, rempli avec ce que l'utilisateur a déjà dit ; « À définir » sinon. Pas de remplissage.

```markdown
# NomDuJeu

Créé le AAAA-MM-JJ · Kits : UI, VFX · Place : NomDuJeu.rbxlx · Plateformes visées : PC, mobile, console

## Concept
En 2 ou 3 phrases : ce que fait le joueur, où, et pourquoi c'est amusant. Public visé.

## Boucle de jeu
1. Action de base (répétée toutes les quelques secondes)
2. Récompense / progression (toutes les quelques minutes)
3. Objectif de session et raison de revenir

## Systèmes
| Système | Côté | Fichiers | État |
|---|---|---|---|
| Points d'entrée | serveur + client | ServerScriptService/Main.server.luau, StarterPlayerScripts/Main.local.luau | fait |

## Hors Script Sync (seulement dans NomDuJeu.rbxlx)
Ce qui a été créé dans Studio et ne vit pas en fichiers : modèles, Workspace, Lighting, StarterGui, assets insérés (avec leurs IDs).

## Décisions
- AAAA-MM-JJ : décision — raison.

## TODO
- [ ] …
```

## 5. Étapes manuelles dans Studio (3, inévitables)

Aucune API ne crée une place sur disque ni une liaison Script Sync (`InstanceFileSyncService` ne fait que lire l'état). Donner le chemin absolu du dossier : `cygpath -w "$PWD/jeux/$nom"` (Windows) ou `echo "$PWD/jeux/$nom"` (macOS). Dire à l'utilisateur, mot pour mot :

1. **Nouvelle place** : dans Studio, page d'accueil › **New Experience** (modèle Baseplate).
2. **Enregistrer** : **File › Save to File**, aller dans `<chemin du dossier>`, nom `NomDuJeu.rbxlx`, type `.rbxlx`, Save.
3. **Lier Script Sync**, pour chacun de ces services dans l'Explorer : **ServerScriptService**, **ReplicatedStorage**, **StarterPlayer › StarterPlayerScripts** : clic droit › **Script Sync › Sync to…** (selon la version, **Sync to…** est directement dans le menu) › choisir le dossier `jeux\NomDuJeu` lui-même (pas le sous-dossier du service : Script Sync apparie seul les dossiers qui portent le nom du service) › Save. Si un dialogue de conflit s'ouvre : **Keep Disk** (« Keep Studio » donnerait raison à la place vide et supprimerait les fichiers créés ici).
   StarterCharacterScripts : le lier de la même façon seulement quand il contiendra un script (un dossier sans script n'est pas synchronisé).

Si le menu Script Sync n'existe pas : mettre Studio à jour (bouton Update) ; sur une ancienne version, File › Beta Features › Script Sync, Save, redémarrer Studio. Les liaisons sont mémorisées et reprennent seules à la réouverture de la place (réglage Auto resume sync on place open).

Attendre que l'utilisateur confirme, puis vérifier.

## 6. Vérification par le MCP

1. `list_roblox_studios` → l'instance nommée comme la place (une place locale sans place ID est listée par son nom) → `studio_id`. `get_studio_state` → Edit.
2. `search_game_tree` sur `ReplicatedStorage.Kit` (profondeur 2) → un ModuleScript par kit copié, avec ses enfants ; puis sur `ServerScriptService` → un Script `Main`, et sur `StarterPlayer.StarterPlayerScripts` → un LocalScript `Main`.
3. `execute_luau`, `datamodel_type` = `Edit` (InstanceFileSyncService est PluginSecurity : jamais depuis un script du jeu) :
   ```lua
   local Sync = game:GetService("InstanceFileSyncService")
   local ReplicatedStorage = game:GetService("ReplicatedStorage")
   local ServerScriptService = game:GetService("ServerScriptService")
   local sps = game:GetService("StarterPlayer"):FindFirstChildOfClass("StarterPlayerScripts")
   local lignes: { string } = {}
   local function noter(nom: string, instance: Instance?)
   	table.insert(lignes, `{nom} = {if instance then tostring(Sync:GetStatus(instance)) else "absent"}`)
   end
   noter("ServerScriptService", ServerScriptService)
   noter("ReplicatedStorage", ReplicatedStorage)
   noter("StarterPlayerScripts", sps)
   noter("Main serveur", ServerScriptService:FindFirstChild("Main"))
   noter("Main client", if sps then sps:FindFirstChild("Main") else nil)
   noter("Kit", ReplicatedStorage:FindFirstChild("Kit"))
   local kit = ReplicatedStorage:FindFirstChild("Kit")
   if kit then
   	for _, module in kit:GetChildren() do
   		if module:IsA("ModuleScript") then
   			-- Clone : require met en cache par environnement Luau ; un clone est une instance neuve, donc relue.
   			local clone = module:Clone()
   			local ok, erreur = pcall(require, clone)
   			clone:Destroy()
   			table.insert(lignes, `require {module.Name} = {if ok then "OK" else tostring(erreur)}`)
   		end
   	end
   end
   return table.concat(lignes, "\n")
   ```
   Attendu : les 3 services en `SyncedAsRoot`, `Main` et `Kit` en `SyncedAsDescendant`, chaque `require` OK. `NotSynced` → liaison manquante (refaire l'étape 5.3 pour ce service). `absent` alors que le service est `SyncedAsRoot` → probablement mauvais dossier choisi à la liaison (sous-dossier au lieu de `jeux\NomDuJeu`) : vérifier avec clic droit › Script Sync › Reveal in Explorer ; sinon Script Sync › Stop Sync sur ce service en gardant les fichiers, puis relier.
4. Playtest : `start_stop_play` (démarrer), `get_console_output` → `[NomDuJeu] serveur prêt` et `[NomDuJeu] client prêt (…)`, aucune erreur ni warning venant du jeu ; `start_stop_play` (arrêter). Une erreur : la corriger sur disque, relancer le playtest (il part de simulations neuves, sans cache de `require`).
5. **Journal du projet** (skill `journal-projet`), seulement si `jeux/NomDuJeu/journal/journal.json` n'existe pas encore :
   1. `python .claude/skills/journal-projet/scripts/construire.py NomDuJeu --initialiser` (sous Windows, `py -3` si `python` manque) : `journal/journal.json` squelette tiré de `NOTES.md` (titre, concept), `url` nulle.
   2. Compléter dans `journal.json` : `jeu_en_bref` (concept, boucle de jeu, où il en est) d'après `NOTES.md` ; `methode` (qui décide quoi, comment une étape se termine) d'après `NOTES.md` et les règles du panel (`CLAUDE.md`) ; une première entrée du `fil` (la création du jeu, datée, source `NOTES.md`) ; les décisions déjà datées de `NOTES.md`. Chaque entrée avec sa source ; rien d'inventé (une section vide affiche « Rien pour l'instant. »).
   3. `python .claude/skills/journal-projet/scripts/construire.py NomDuJeu` : valide et génère `journal/index.html`.
   4. `python .claude/skills/journal-projet/scripts/construire.py NomDuJeu --publication`, puis première publication avec l'outil Artifact (privé par défaut) : `file_path`, `root` et `files` du JSON, `title` « Journal NomDuJeu », `icon: "book"`.
   5. `python .claude/skills/journal-projet/scripts/construire.py NomDuJeu --marquer-publie <url>`, puis noter l'adresse dans `NOTES.md`, sur la ligne qui suit le titre : « Journal du projet : <url> (skill `journal-projet`, sources dans `journal/`) ».
   Format, onglets et mises à jour : skill `journal-projet`. Ensuite, le journal est mis à jour à chaque jalon et republié à la même adresse.
6. Résumé à l'utilisateur : arborescence créée, kits copiés, statuts, résultat du playtest, lien du journal. Proposer un commit (`jeux/NomDuJeu/`, `journal/` compris, `.rbxlx` compris : il est versionné, contrairement au `.gitignore` du starter Roblox), sans le faire sans accord. Le `.rbxlx` est la seule sauvegarde de ce qui n'est pas du script (modèles, StarterGui, Workspace) : le dire, et rappeler de le réenregistrer (File › Save to File, même fichier) après chaque changement fait dans Studio.
7. Proposer la roadmap : `/roadmap NomDuJeu` (ou onglet **Roadmap** de l'application › **Générer**) bâtit les étapes de la version 1 à partir du concept de `NOTES.md`, avec estimations et pourcentage de finition. La création du jeu est sa première étape, déjà terminée.

## 7. Règles pour la suite du jeu

- Scripts : `name.luau` ModuleScript, `name.server.luau` Script serveur, `name.client.luau` Script client, `name.local.luau` LocalScript, dossier = Folder, `name/init.luau` = module avec enfants. Noms uniques dans un dossier, valides sous Windows (pas de `\ / : * ? " < > |`).
- StarterPlayerScripts et StarterCharacterScripts : `.local.luau` uniquement (écrans UI, contrôles). Un `.client.luau` y tourne deux fois ; le réserver à ReplicatedStorage.
- Données du jeu : animations dans `ReplicatedStorage/Animations/<Nom>.luau`, meshes « données » dans `ReplicatedStorage/Modeles3D/<Nom>.luau`, sources 3D dans `assets/`. IDs d'animations publiées : `ReplicatedStorage/Kit/Animation/Ids.luau` (copie du jeu, jamais écrasée).
- Pas d'attributs ni de tags sur les scripts (Script Sync ne les écrit pas : perte possible). Pas d'instances autres que scripts et Folders dans les services liés : les RemoteEvents sont créés par le serveur à l'exécution, les modèles vont dans ServerStorage ou Workspace (modifiés par le MCP, sauvegardés dans le `.rbxlx`).
- Ne jamais supprimer sur disque un dossier racine lié (`jeux/<Jeu>/ServerScriptService`…) : d'abord Script Sync › Stop Sync dans Studio. Les fichiers à l'intérieur se suppriment normalement.
- Rouvrir le jeu plus tard sans clic : Claude peut lancer `"<dernier dossier %LOCALAPPDATA%\Roblox\Versions\…>\RobloxStudioBeta.exe" --task EditFile --localPlaceFile "<chemin absolu>\NomDuJeu.rbxlx"` (doc `studio/cli.md`), détaché (PowerShell `Start-Process`) ; Script Sync reprend seul.

## 8. Ajouter ou mettre à jour un kit dans un jeu existant

Ajouter un kit absent : section 2 pour ce seul kit (`cp -R "kit/$k" "jeux/$nom/ReplicatedStorage/Kit/$k"`, plus `ReplicatedStorage/Animations/` ou `ReplicatedStorage/Modeles3D/` avec son `.gitkeep` pour Animation ou Modele3D), puis ajouter son bloc dans les deux `Main`, puis section 6.

Mettre à jour une copie après une modification de `kit/<Module>/` — **diff avant d'écraser** :

```bash
nom="NomDuJeu"; k="UI"
diff -ru "kit/$k" "jeux/$nom/ReplicatedStorage/Kit/$k"
```

Lecture : lignes `-` = version du kit (source), lignes `+` = copie du jeu ; `Only in kit/…` = fichier nouveau du kit ; `Only in jeux/…` = fichier retiré du kit ou ajouté dans le jeu. Résumer à l'utilisateur, fichier par fichier. Si la copie du jeu a des modifications propres (lignes `+` qui ne viennent pas d'une ancienne version du kit) : demander s'il faut les reporter dans `kit/` (profitent à tous les jeux) ou les garder (ce fichier n'est alors pas écrasé).

Après accord, copier fichier par fichier, sauf les fichiers à garder (**`Animation/Ids.luau` du jeu est toujours gardé** : il contient les IDs publiés du jeu) :

```bash
nom="NomDuJeu"; k="UI"
garder=""   # fichiers du jeu à ne pas écraser, relatifs au kit, séparés par des espaces (ex. "./Theme.luau")
[ "$k" = Animation ] && garder="./Ids.luau $garder"
dest="jeux/$nom/ReplicatedStorage/Kit/$k"
(cd "kit/$k" && find . -type f -name '*.luau') | while read -r f; do
  case " $garder " in *" $f "*) echo "gardé : $f"; continue ;; esac
  mkdir -p "$(dirname "$dest/$f")"
  cp "kit/$k/$f" "$dest/$f"
done
diff -ru "kit/$k" "$dest"   # ne doit plus montrer que les fichiers gardés
```

- Animation : comparer les clés de `kit/Animation/Ids.luau` et de la copie du jeu ; ajouter dans le jeu les clés nouvelles avec `""`, sans toucher aux IDs existants.
- Fichiers `Only in jeux/…` retirés du kit : les supprimer avec `rm` après accord (un module orphelin resterait requérable).
- Studio ouvert et lié : Script Sync propage. Studio fermé : à la réouverture, le dialogue de conflit s'ouvre → **Keep Disk**.
- Puis section 6, étapes 3 et 4 (require en Edit sur un clone, playtest).
