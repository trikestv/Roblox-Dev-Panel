---
name: verifier-setup
description: Vérifie l'installation du panel, de la plus bloquante à la moins bloquante - Git Bash, Claude Code, serveur MCP Roblox_Studio (Studio ouvert, connecté, studio_id), Script Sync (liaison des services de jeux/<Jeu>/, aller-retour disque ↔ Studio, playtest), hook StyLua/Selene via Rokit, MCP Blender officiel (Blender 5.2 LTS, add-on démarré), structure jeux/ et kit/ - puis rend un tableau Élément | État | Action. Ne répare rien sans accord. À utiliser au premier lancement, après une mise à jour de Studio, de Blender ou de Claude Code, quand un outil MCP (Studio ou Blender) ne répond pas, quand Script Sync ne propage plus, ou quand le hook de qualité Luau échoue.
argument-hint: "[jeu]"
allowed-tools: mcp__Roblox_Studio__list_roblox_studios mcp__Roblox_Studio__get_studio_state mcp__Roblox_Studio__search_game_tree mcp__Roblox_Studio__get_console_output
---

# Vérifier le setup du panel

Diagnostic en lecture seule, sauf l'aller-retour Script Sync (étape 6) : fichiers de test créés puis supprimés. **Ne rien installer ni corriger sans accord.** Tout s'enchaîne sans s'arrêter : un échec est noté, la vérification continue, et les étapes qui en dépendent passent en « Non testé ». `$ARGUMENTS` (facultatif) = nom du jeu à tester dans `jeux/`.

Outils : Bash (Git Bash sous Windows), serveur MCP `Roblox_Studio` (`mcp__Roblox_Studio__<outil>`, chaque appel prend `studio_id`), serveur MCP `blender` (`mcp__blender__<outil>`). Lancer les commandes Bash depuis la racine du panel. Les références (commandes d'installation, menus) sont dans `docs/INSTALLATION.md`.

## 1. Shell et outils locaux

Si l'outil Bash n'existe pas dans la session (seul l'outil PowerShell est là) : Git for Windows manque ou n'est pas trouvé → ligne **KO bloquante** (le hook et les skills sont en bash). Faire les autres contrôles avec PowerShell (`git --version`, `Get-Command claude, rokit, stylua, selene, uv`), puis passer au rapport.

```bash
case "$(uname -s)" in MINGW*|MSYS*|CYGWIN*) os=windows ;; Darwin) os=macos ;; *) os=autre ;; esac
echo "os=$os bash=${BASH_VERSION}"
for outil in bash claude git rokit stylua selene uv; do
  if command -v "$outil" >/dev/null 2>&1; then
    printf '%-7s %s\n' "$outil" "$("$outil" --version 2>&1 | head -n 1)"
  elif [ -x "$HOME/.rokit/bin/$outil" ] || [ -x "$HOME/.rokit/bin/$outil.exe" ]; then
    printf '%-7s HORS_PATH (présent dans ~/.rokit/bin)\n' "$outil"
  else
    printf '%-7s ABSENT\n' "$outil"
  fi
done
```

Lecture :
- `rokit`, `stylua` ou `selene` en `HORS_PATH` : installés mais le PATH de Claude Code est périmé (Rokit écrit le PATH utilisateur ; redémarrer Claude Code, voire le PC). Attention seulement : le hook ajoute lui-même `~/.rokit/bin` à son PATH ; dans l'outil Bash, appeler `"$HOME/.rokit/bin/<outil>"` en attendant.
- `bash` absent du PATH : le hook (`bash ".../luau-qualite.sh"`) ne peut pas tourner → KO.
- `uv` absent : seul le MCP Blender en dépend.
- Versions attendues : StyLua 2.6.x, Selene 0.32.x, Rokit 1.2.x (plus récent = OK).

Fichiers des applications (appel Bash séparé : l'état du shell ne persiste pas, `os` est recalculé) :

```bash
case "$(uname -s)" in MINGW*|MSYS*|CYGWIN*) os=windows ;; Darwin) os=macos ;; *) os=autre ;; esac
if [ "$os" = windows ]; then
  lad=$(cygpath -u "$LOCALAPPDATA")
  [ -f "$lad/Roblox/mcp.bat" ] && echo "mcp.bat OK" || echo "mcp.bat ABSENT"
  studio=$(ls -t "$lad"/Roblox/Versions/*/RobloxStudioBeta.exe 2>/dev/null | head -n 1)
  [ -n "$studio" ] && echo "Studio OK $(cygpath -w "$studio")" || echo "Studio ABSENT"
  steam="/c/Program Files (x86)/Steam/steamapps/common/Blender/blender.exe"
  [ -f "$steam" ] && echo "Blender Steam OK" || echo "Blender Steam INTROUVABLE (bibliothèque Steam ailleurs ?)"
  [ -f /c/blender_mcp/mcp/pyproject.toml ] && echo "serveur blender_mcp OK" || echo "serveur blender_mcp ABSENT (C:\\blender_mcp)"
elif [ "$os" = macos ]; then
  [ -x /Applications/RobloxStudio.app/Contents/MacOS/StudioMCP ] && echo "StudioMCP OK" || echo "StudioMCP ABSENT"
  [ -d "$HOME/Library/Application Support/Steam/steamapps/common/Blender" ] && echo "Blender Steam OK" || echo "Blender Steam INTROUVABLE"
  [ -f "$HOME/blender_mcp/mcp/pyproject.toml" ] && echo "serveur blender_mcp OK" || echo "serveur blender_mcp ABSENT (~/blender_mcp)"
fi
```

Blender introuvable n'est pas bloquant si le MCP Blender répond (étape 7) : Steam peut avoir une bibliothèque sur un autre disque.

## 2. Structure du panel

```bash
for p in jeux kit/UI/init.luau kit/VFX/init.luau kit/Animation/init.luau kit/Modele3D/init.luau \
  kit/Animation/Ids.luau kit/blender/modele kit/blender/animation kit/exemples .claude/hooks/luau-qualite.sh \
  .claude/settings.json .mcp.json rokit.toml selene.toml stylua.toml catalog/tools.json docs/INSTALLATION.md; do
  [ -e "$p" ] && echo "OK      $p" || echo "ABSENT  $p"
done
echo "jeux :"; ls -d jeux/*/ 2>/dev/null || echo "  (aucun jeu : lancer /nouveau-jeu)"
git status --short | head -n 20
```

Un kit absent n'est bloquant que pour les skills qui l'utilisent. `git status` sert à repérer une copie de travail cassée ou des fichiers de test oubliés (`__VerifSync*`).

## 3. Hook de qualité Luau (StyLua puis Selene)

Tester le hook tel que Claude Code le lance, **sans modifier le PATH** (on veut voir ce que le hook voit ; il ajoute lui-même `~/.rokit/bin` et se place à la racine, où Rokit lit `rokit.toml` et Selene `selene.toml`) :

```bash
tmp=$(mktemp -d)
printf '%s\n' '--!strict' 'local Players = game:GetService("Players")' 'print(Players:GetPlayers())' > "$tmp/propre.luau"
printf '%s\n' '--!strict' 'local inutilise = 1' > "$tmp/fautif.luau"
for f in propre fautif; do
  printf '{"tool_name":"Write","tool_input":{"file_path":"%s"}}' "$tmp/$f.luau" \
    | CLAUDE_PROJECT_DIR="$PWD" bash .claude/hooks/luau-qualite.sh
  echo "$f -> code $?"
done
rm -rf "$tmp"
```

Attendu : `propre -> code 0`, puis le message Selene sur `inutilise` (`unused_variable`) et `fautif -> code 2`.
- `fautif -> code 0` : Selene n'est pas trouvé par le hook (ni dans le PATH ni dans `~/.rokit/bin`) → le lint est sauté en silence. Action : `rokit install`.
- `propre -> code 2` avec un message de Rokit (outil non installé ou « has not been marked as trusted ») : outils de `rokit.toml` pas encore installés → `rokit install --no-trust-check` depuis la racine.
- Erreur de bibliothèque standard Roblox sur `propre` (`game` inconnu) : cache absent ou mauvais binaire (`selene-light`). Action : `selene update-roblox-std` (internet requis une fois).
- Sortie qui commence par du texte de profil : le `~/.bashrc` de Git Bash affiche quelque chose ; le signaler.

## 4. Serveurs MCP vus par Claude Code

```bash
claude mcp list 2>&1
grep -n -E 'enabledMcpjsonServers|enableAllProjectMcpServers|disabledMcpjsonServers' .claude/settings.local.json 2>/dev/null || echo "pas d'approbation enregistrée dans .claude/settings.local.json"
```

Lecture des statuts : `✔ Connected` OK ; `⏸ Pending approval` → relancer `claude` dans le dossier et approuver (ou `claude mcp reset-project-choices` puis relancer) ; `✘ Failed to connect` → commande introuvable (Studio absent, `mcp.bat` absent, `uv` absent, chemin `C:\blender_mcp` faux) ; `⊘ Disabled` → `/mcp` puis enable. Attendus : `Roblox_Studio` (déclaré par `.mcp.json`, Windows) et `blender` (absent de `.mcp.json` car son chemin dépend du PC : ajouté en portée locale, `docs/INSTALLATION.md` § 5.4). `blender` absent de la liste → serveur non déclaré, KO pour les skills Blender. **Doublon** : un deuxième serveur Studio sous un autre nom (créé par Quick connect) ou un ancien `studio-rust-mcp-server` → Attention, proposer `claude mcp remove <nom> --scope <portée>`.

Si les outils `mcp__Roblox_Studio__*` ou `mcp__blender__*` manquent dans la session alors que le serveur est `✔` : `/mcp` → Reconnect (Studio ou Blender ouvert après Claude Code).

## 5. Roblox Studio

1. `list_roblox_studios` → noter nom, `studio_id`, place ID de chaque instance.
   - Aucune : Studio fermé, MCP non activé dans Studio (Assistant › … › Manage MCP Servers › Enable Studio as MCP server) ou serveur non connecté (étape 4). Les étapes 5 et 6 passent en « Non testé ».
   - Plusieurs : prendre celle dont le nom correspond à `$ARGUMENTS` ou à un dossier de `jeux/` ; sinon demander laquelle. Toujours passer ce `studio_id`.
2. `get_studio_state` → mode attendu : Edit. En Play : `start_stop_play` pour arrêter, après accord (un playtest de l'utilisateur est peut-être en cours).
3. `search_game_tree` sur `Workspace`, profondeur 1 → la liste revient (Camera, Terrain… sur une Baseplate) : lecture MCP OK.
4. `execute_luau`, `datamodel_type` = `Edit` (APIs PluginSecurity : `InstanceFileSyncService`, `StudioService:GetUserId`, `settings()` ; jamais depuis un script du jeu) :

```lua
local HttpService = game:GetService("HttpService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")
local StarterPlayer = game:GetService("StarterPlayer")
local StudioService = game:GetService("StudioService")
local Sync = game:GetService("InstanceFileSyncService")

local function essayer(f: () -> any): any
	local ok, valeur = pcall(f)
	return if ok then valeur else `erreur : {valeur}`
end

local function statut(instance: Instance?): string
	if instance == nil then
		return "absent"
	end
	local ok, valeur = pcall(Sync.GetStatus, Sync, instance)
	return if ok then tostring(valeur) else `erreur : {valeur}`
end

local statuts = {
	ServerScriptService = statut(ServerScriptService),
	ReplicatedStorage = statut(ReplicatedStorage),
	StarterPlayerScripts = statut(StarterPlayer:FindFirstChildOfClass("StarterPlayerScripts")),
	StarterCharacterScripts = statut(StarterPlayer:FindFirstChildOfClass("StarterCharacterScripts")),
}

local modulesKit: { string } = {}
local kit = ReplicatedStorage:FindFirstChild("Kit")
if kit then
	for _, enfant in kit:GetChildren() do
		table.insert(modulesKit, `{enfant.Name} ({enfant.ClassName})`)
	end
end

return HttpService:JSONEncode({
	version = version(),
	place = game.Name,
	placeId = game.PlaceId,
	utilisateur = essayer(function()
		return StudioService:GetUserId()
	end),
	langueStudio = StudioService.StudioLocaleId,
	statutsSync = statuts,
	instancesSuivies = essayer(function()
		return #Sync:GetAllInstances()
	end),
	actionArretSync = essayer(function()
		return tostring(settings().Studio.ActionOnStopSync)
	end),
	kit = modulesKit,
})
```

Lecture :
- `utilisateur` = 0 : Studio n'est connecté à aucun compte → KO (génération, insertion d'assets et publication impossibles).
- `langueStudio` ≠ `en_US` (ex. `fr_FR`) : Attention, les menus cités par les docs et skills sont en anglais ; traduire à la volée.
- `statutsSync` : `Enum.InstanceFileSyncStatus.SyncedAsRoot` attendu pour ServerScriptService, ReplicatedStorage, StarterPlayerScripts (et StarterCharacterScripts s'il contient un script). `NotSynced` → service non lié (skill `nouveau-jeu`, étape liaison). `Errored` ou `AncestorErrored` → sync arrêtée sur erreur (nom de script invalide ou en double, racine supprimée sur disque) : lire la console avec `get_console_output`.
- `instancesSuivies` = 0 alors qu'un service est lié : dossier vide ou sans script sur disque.
- `actionArretSync` = `Enum.ActionOnStopSync.DeleteLocalFiles` : Attention, un Stop Sync effacerait `jeux/<Jeu>/`. Conseiller Studio Settings (Alt+S) › Keep local files/directories after sync › conserver les fichiers.
- `kit` vide alors que `jeux/<Jeu>/ReplicatedStorage/Kit/` existe : ReplicatedStorage non lié, ou lié à un autre dossier.
- `version` : à noter dans le rapport (la doc locale correspond à Studio 0.745).

## 6. Aller-retour Script Sync (si un service est `SyncedAsRoot`)

Jeu testé : `$ARGUMENTS`, sinon le dossier de `jeux/` dont le nom correspond à la place ouverte ; si aucun ne correspond, demander. Annoncer le test (2 fichiers temporaires, supprimés à la fin).

1. **Disque → Studio** : écrire `jeux/<Jeu>/ServerScriptService/__VerifSync.server.luau` :
   ```lua
   --!strict
   print("[verifier-setup] Script Sync disque -> Studio OK")
   ```
   Puis `execute_luau` (Edit) :
   ```lua
   local s = game:GetService("ServerScriptService"):FindFirstChild("__VerifSync")
   return if s then tostring(game:GetService("InstanceFileSyncService"):GetStatus(s)) else "absent"
   ```
   Attendu : `Enum.InstanceFileSyncStatus.SyncedAsDescendant`. `absent` : refaire l'appel 2 ou 3 fois (la propagation n'est pas instantanée) ; toujours absent → KO, ServerScriptService n'est pas lié à ce dossier.
2. **Studio → disque** : `execute_luau` (Edit) :
   ```lua
   local m = Instance.new("ModuleScript")
   m.Name = "__VerifSync2"
   m.Source = "return true\n"
   m.Parent = game:GetService("ReplicatedStorage")
   return m:GetFullName()
   ```
   Puis `ls jeux/<Jeu>/ReplicatedStorage/__VerifSync2.*` → attendu `__VerifSync2.luau` (une autre extension signale le réglage File extension). Absent après 2 ou 3 essais → KO.
3. **Playtest** : `start_stop_play` (démarrer), `get_console_output` → le marqueur `[verifier-setup] Script Sync disque -> Studio OK` doit apparaître ; relever toute erreur rouge (scripts du jeu compris), puis `start_stop_play` (arrêter). `get_studio_state` doit revenir en Edit.
4. **Nettoyage, toujours, même après un échec** : `rm jeux/<Jeu>/ServerScriptService/__VerifSync.server.luau` ; `execute_luau` (Edit) :
   ```lua
   local m = game:GetService("ReplicatedStorage"):FindFirstChild("__VerifSync2")
   if m then
   	m:Destroy()
   end
   return game:GetService("ServerScriptService"):FindFirstChild("__VerifSync") == nil
   ```
   Puis `ls jeux/<Jeu>/ReplicatedStorage/__VerifSync2.luau` doit échouer. Un reste → le signaler (ne pas supprimer d'autre fichier).

## 7. Blender (MCP officiel Blender Lab)

1. `mcp__blender__execute_blender_code`, requête triviale :
   ```python
   import bpy
   print(bpy.app.version_string)
   ```
   Pas de réponse ou « connection refused » : Blender fermé, ou serveur de l'add-on non démarré (bouton Start MCP Server de l'add-on MCP, dans ses préférences ou son panneau ; activer Auto Start ; libellés non vérifiés). Outil absent : serveur `blender` non déclaré ou non approuvé (étape 4).
2. Détail :
   ```python
   import json
   import sys

   import addon_utils
   import bpy

   print(json.dumps({
       "version": bpy.app.version_string,
       "version_tuple": list(bpy.app.version),
       "binaire": bpy.app.binary_path,
       "python": sys.version.split()[0],
       "acces_internet": getattr(bpy.app, "online_access", None),
       "fbx": list(addon_utils.check("io_scene_fbx")),
       "addons_mcp": [nom for nom in bpy.context.preferences.addons.keys() if "mcp" in nom.lower()],
       "fichier": bpy.data.filepath or "(non enregistré)",
   }, ensure_ascii=False))
   ```
   Lecture : `version_tuple[:2]` ≠ `[5, 2]` → Attention (Steam est passé à une autre version : épingler la branche LTS dans Propriétés › Bêtas ; kits testés pour 5.2). `fbx` = `[.., false]` → exporteur FBX désactivé (Préférences › Add-ons › FBX format). Plus d'une entrée dans `addons_mcp` → deux copies de l'add-on : Attention. Un add-on `mcp-for-blender` (communautaire) actif → Attention : conflit de port 9876 et CVE (voir `catalog/tools.json`).
3. `mcp__blender__get_objects_summary` → la hiérarchie revient : lecture OK. Noms d'outils du serveur Blender tirés de résumés : confirmer avec `/mcp` et noter dans le rapport ceux qui diffèrent.

## 8. Rapport

Un seul tableau, trié du plus bloquant au moins bloquant (ordre ci-dessous), puis les lignes OK. États : **KO** (bloque un usage), **Attention** (marche, risque ou réglage à revoir), **OK**, **Non testé** (dépend d'un KO, en dire la cause).

| Élément | État | Action |
|---|---|---|
| … | … | … |

Ordre : 1 Git Bash / outil Bash · 2 Claude Code · 3 serveur MCP Roblox_Studio (approbation, connexion, doublons) · 4 Studio ouvert et connecté au compte · 5 liaisons Script Sync et aller-retour · 6 hook StyLua/Selene (Rokit, PATH, std Roblox) · 7 serveur MCP blender et add-on · 8 version Blender, FBX, doublons d'add-on · 9 structure `jeux/`, `kit/` · 10 optionnels (luau-lsp, Graphify, langue de Studio, réglage Stop Sync, bêtas Playtest Agent et New Device Simulator).

Colonne Action : la commande exacte ou le chemin de menu exact (repris de `docs/INSTALLATION.md`), et qui la fait : « Claude, après accord » ou « manuel ». Actions types :

- **Pas d'outil Bash** : Claude, après accord, via l'outil PowerShell : `winget install --id Git.Git -e --source winget`, puis nouvelle session Claude Code.
- **Rokit absent** : Claude, après accord, via PowerShell : `Invoke-RestMethod https://raw.githubusercontent.com/rojo-rbx/rokit/main/scripts/install.ps1 | Invoke-Expression`. Le PATH de la session reste périmé : enchaîner avec `"$HOME/.rokit/bin/rokit"` (outil Bash), puis conseiller de redémarrer Claude Code (voire le PC).
- **StyLua / Selene absents** : Claude, après accord, depuis la racine du panel : `rokit install --no-trust-check` (versions figées par `rokit.toml` : StyLua 2.6.0, Selene 0.32.0 ; montrer d'abord ce fichier, ce sont des outils tiers ; `--no-trust-check` car le terminal de Claude n'est pas interactif). Puis `selene update-roblox-std`. Préfixer par `"$HOME/.rokit/bin/"` si l'outil est `HORS_PATH`.
- **Outils hors PATH** : manuel : fermer et rouvrir Claude Code et le terminal ; si ça persiste, redémarrer le PC.
- **`⏸ Pending approval`** : manuel : quitter puis relancer `claude` dans le dossier, accepter la confiance et approuver le serveur.
- **Studio non détecté** : manuel : ouvrir Studio, Assistant › … › Manage MCP Servers › Enable Studio as MCP server, vérifier l'indicateur vert ; puis `/mcp` › Reconnect sur `Roblox_Studio`.
- **Service non lié** : manuel : clic droit sur le service › Script Sync › Sync to… (ou directement Sync to… selon la version) › dossier `jeux/<Jeu>/` (le dossier du jeu, pas le sous-dossier du service), « Keep Disk » si le dialogue de conflit s'ouvre — sauf pour un jeu importé (`/importer-jeu`) dont les scripts n'existent encore que dans Studio : « Keep Studio ».
- **Blender ne répond pas** : manuel : ouvrir Blender, démarrer le serveur de l'add-on MCP (Start MCP Server), cocher Auto Start.
- **`uv` absent** : Claude, après accord, via PowerShell : `powershell -ExecutionPolicy ByPass -c "irm https://astral.sh/uv/install.ps1 | iex"`.
- **Serveur `blender` non déclaré** : Claude, après accord, via PowerShell : `git clone https://projects.blender.org/lab/blender_mcp.git C:\blender_mcp` puis `claude mcp add --scope local blender -- uv --directory C:\blender_mcp\mcp run blender-mcp` (URL, sous-dossier `mcp` et commande `blender-mcp` repris de guides tiers, **à confirmer** : `C:\blender_mcp\mcp\pyproject.toml` doit exister), puis `/mcp` › Reconnect.

Terminer par : la liste des clics manuels qui restent, et la question « Je corrige les points KO que je peux faire moi-même ? ». Ne rien lancer avant la réponse.
