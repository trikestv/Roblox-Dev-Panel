---
name: importer-jeu
description: Importe un jeu Roblox qui existe déjà (fichier .rbxl/.rbxlx ou jeu publié par Place ID et Universe ID) dans jeux/<Nom>/ sans rien écraser, audite la place par le MCP Studio avant Script Sync (attributs/tags, noms invalides, scripts hors sync), guide la liaison en « Keep Studio », vérifie puis écrit NOTES.md avec les intentions de l'utilisateur et crée le journal du projet (artifact privé, skill journal-projet). À utiliser dès que l'utilisateur veut reprendre, importer ou brancher sur le panel un jeu ou une place qu'il a déjà, ou après le bouton « Importer un jeu » de l'application.
argument-hint: "<Nom> [fichier <chemin .rbxl/.rbxlx> | placeId <id> universeId <id>]"
---

# Importer un jeu existant

`$ARGUMENTS` : nom du jeu dans le panel, puis la source. Lancé par le bouton **Importer un jeu** de l'application, il est suivi d'une phrase de contexte (« Source : fichier … » ou « Source : jeu publié, placeId …, universeId … ») : l'application a alors déjà créé `jeux/<Nom>/`, copié le fichier de place et lancé Studio. Commandes Bash depuis la racine du panel. Outils Studio : serveur `Roblox_Studio` (`mcp__Roblox_Studio__<outil>`), chaque appel prend `studio_id` (`list_roblox_studios`).

Principe : **Studio a raison**. Le jeu existe déjà dans Studio, le disque est vide. Rien ne doit partir de Studio vers le néant : audit d'abord, liaison ensuite, toujours **Keep Studio**.

Résultat :

```
jeux/<Nom>/
  ServerScriptService/        scripts du jeu, écrits par Script Sync à la liaison
  ReplicatedStorage/          idem (les instances non script restent dans la place)
  StarterPlayerScripts/       idem
  StarterCharacterScripts/    idem, lié seulement s'il contient un script
  assets/                     FBX et .blend (non synchronisés)
  NOTES.md                    description du jeu existant (étape 7)
  journal/                    journal du projet, artifact privé (étape 7, skill journal-projet)
  <Nom>.rbxlx                 place : copie locale, seule sauvegarde de ce qui n'est pas du script
```

Pas de kits par défaut (étape 8 : les proposer ensuite).

## 1. Nom et source

- Nom : même règle que `nouveau-jeu` : `^[A-Za-z][A-Za-z0-9_]{0,49}$` (lettres sans accent, chiffres, `_`, une lettre d'abord, 50 max), pas un nom réservé Windows (`CON`, `PRN`, `AUX`, `NUL`, `COM1`…`COM9`, `LPT1`…`LPT9`), différent des jeux existants sans tenir compte de la casse. Proposer une correction tirée du nom de la place (`Mon Obby (v2).rbxl` → `MonObbyV2`).
- Source, si `$ARGUMENTS` ne la donne pas : demander en une question. (a) **Fichier de place** : chemin absolu d'un `.rbxl` ou `.rbxlx`. (b) **Jeu publié** : Place ID (dans l'URL `roblox.com/games/<placeId>/…`) et Universe ID (Creator Dashboard › Creations › l'expérience : nombre dans l'URL `create.roblox.com/dashboard/creations/experiences/<universeId>/…`). Le compte connecté à Studio doit pouvoir modifier ce jeu.
- **Liaisons Script Sync existantes** : si la place était déjà synchronisée ailleurs (autre dossier, autre outil), ces liaisons doivent être arrêtées avant d'en créer de nouvelles (étape 4 les détecte). Si le jeu est géré par Rojo (`default.project.json` quelque part), le dire : Rojo et Script Sync ne doivent pas écrire les mêmes scripts ; demander lequel garder.

## 2. Dossier du jeu (jamais d'écrasement)

```bash
nom="NomDuJeu"   # remplacer
racine="jeux/$nom"
existant=$(ls -1 jeux 2>/dev/null | grep -i -x -F "$nom")
if [ -n "$existant" ] && ! grep -q "Import : en cours" "jeux/$existant/NOTES.md" 2>/dev/null; then
  echo "jeux/$existant existe déjà : rien n'est créé"
elif [ -n "$existant" ]; then
  echo "dossier préparé par l'application :"; find "jeux/$existant" -type f | sort
  find "jeux/$existant" -type f \( -name '*.luau' -o -name '*.lua' \) | head -n 5
else
  mkdir -p "$racine/ServerScriptService" "$racine/ReplicatedStorage" "$racine/StarterPlayerScripts" \
    "$racine/StarterCharacterScripts" "$racine/assets"
  touch "$racine/ServerScriptService/.gitkeep" "$racine/ReplicatedStorage/.gitkeep" \
    "$racine/StarterPlayerScripts/.gitkeep" "$racine/StarterCharacterScripts/.gitkeep" "$racine/assets/.gitkeep"
  find "$racine" | sort
fi
```

- Dossier existant **sans** la ligne `Import : en cours` dans son `NOTES.md` : c'est un vrai jeu ; ne rien créer, ne rien copier, demander un autre nom.
- Dossier préparé par l'application (ligne présente) : continuer avec lui ; s'il contient déjà un `.luau`, s'arrêter et demander (import déjà fait ?).
- Les `.gitkeep` gardent les dossiers vides dans Git ; Script Sync ignore les fichiers non Luau et ne les supprime pas (doc `scripting/sync.md`, Selective deletion).

## 3. Ouvrir la place dans Studio

Chemin Windows du dossier : `cygpath -w "$PWD/jeux/$nom"`. Studio : dernier `RobloxStudioBeta.exe` de `%LOCALAPPDATA%\Roblox\Versions\` (doc `studio/cli.md`) :

```bash
studio=$(ls -t "$(cygpath -u "$LOCALAPPDATA")"/Roblox/Versions/*/RobloxStudioBeta.exe 2>/dev/null | head -n 1)
echo "$(cygpath -w "$studio")"
```

Lancement détaché (outil PowerShell, ou `powershell -NoProfile -Command` depuis Bash), seulement si l'application ne l'a pas déjà fait :

### (a) Fichier de place

1. Copier sans écraser : `cp -n "<chemin source>" "jeux/$nom/$nom.<ext>"` (extension en minuscules), puis vérifier que la copie existe et a la même taille. Le fichier d'origine n'est jamais modifié.
2. Ouvrir **la copie** (pas l'original, sinon Ctrl+S enregistrerait ailleurs) :
   `Start-Process -FilePath "<RobloxStudioBeta.exe>" -ArgumentList '--task','EditFile','--localPlaceFile','"<chemin absolu Windows de la copie>"'`
3. Si c'est un `.rbxl` (binaire) : dans Studio, **File › Save to File As…**, dossier `jeux\<Nom>`, nom `<Nom>.rbxlx`, type `.rbxlx`, Save. Le `.rbxlx` (texte) devient la place du jeu : versionnable, différences lisibles dans Git. Après vérification, proposer de supprimer `jeux/<Nom>/<Nom>.rbxl` (l'original reste à sa place), sans le faire sans accord.

### (b) Jeu publié

1. `Start-Process -FilePath "<RobloxStudioBeta.exe>" -ArgumentList '--task','EditPlace','--placeId','<placeId>','--universeId','<universeId>'` (ouvre la dernière version publiée en édition ; Studio demande de se connecter si besoin).
2. Dans Studio : **File › Save to File As…**, dossier `jeux\<Nom>`, nom `<Nom>.rbxlx`, type `.rbxlx`, Save : copie locale de tout ce qui n'est pas du script.
3. Mode de travail, à faire choisir et noter dans NOTES.md :
   - **Place publiée** (conseillé si le jeu est en ligne ou en Team Create) : on continue d'ouvrir le jeu par `EditPlace`, les liaisons Script Sync sont faites sur cette place, la publication reste **File › Publish to Roblox**. Le `.rbxlx` est une sauvegarde à réenregistrer (Save to File As, même fichier) après chaque changement fait dans Studio. Le bouton **Ouvrir Studio** du panel ouvre le `.rbxlx`, pas la place publiée : pour rouvrir le jeu publié, Claude relance la commande ci-dessus (IDs dans NOTES.md).
   - **Fichier local** : on travaille sur `jeux/<Nom>/<Nom>.rbxlx` (bouton Ouvrir Studio) ; publier demande **File › Publish to Roblox As…** et de choisir l'expérience existante. Script Sync se lie alors sur le fichier local.

Puis `list_roblox_studios` → l'instance de la place (nom du fichier local, ou nom du jeu publié) → `studio_id` ; `get_studio_state` → Edit. Deux instances de la même place ouvertes : demander laquelle fermer.

## 4. Audit avant Script Sync (lecture seule)

Services liés ensuite : **ServerScriptService**, **ReplicatedStorage**, **StarterPlayer › StarterPlayerScripts**, **StarterPlayer › StarterCharacterScripts**. Script Sync n'écrit que les `Script`, `LocalScript`, `ModuleScript` et `Folder`, et ignore tout le reste (doc `scripting/sync.md`, Key tips) : un script rangé dans un Model, un Tool, un ScreenGui ou un autre service ne sera jamais sur disque.

`execute_luau`, `datamodel_type` = `Edit` (InstanceFileSyncService et `Source` sont réservés aux plugins ; ce code ne modifie rien) :

```lua
--!strict
-- Audit d'import (lecture seule) : ce que Script Sync écrirait, et ce qu'il risque de perdre.
local HttpService = game:GetService("HttpService")
local StarterPlayer = game:GetService("StarterPlayer")
local Sync = game:GetService("InstanceFileSyncService")

local MAX = 60 -- exemples gardés par catégorie (les totaux comptent tout)

local racines: { [string]: Instance? } = {
	ServerScriptService = game:GetService("ServerScriptService"),
	ReplicatedStorage = game:GetService("ReplicatedStorage"),
	StarterPlayerScripts = StarterPlayer:FindFirstChildOfClass("StarterPlayerScripts"),
	StarterCharacterScripts = StarterPlayer:FindFirstChildOfClass("StarterCharacterScripts"),
}

local listes: { [string]: { string } } = {
	attributsOuTags = {},
	doublons = {},
	nomsInvalides = {},
	horsSync = {},
	melanges = {},
	paquets = {},
}
local totaux: { [string]: number } = {}
local scriptsParRacine: { [string]: number } = {}
local horsSyncParService: { [string]: number } = {}
local statutsSync: { [string]: string } = {}
local synchronise: { [Instance]: boolean } = {}

local function noter(categorie: string, texte: string)
	totaux[categorie] = (totaux[categorie] or 0) + 1
	local liste = listes[categorie]
	if #liste < MAX then
		table.insert(liste, texte)
	end
end

local function estScript(i: Instance): boolean
	return i:IsA("LuaSourceContainer")
end

local function estSynchronisable(i: Instance): boolean
	return estScript(i) or i.ClassName == "Folder"
end

local RESERVES: { [string]: boolean } = { CON = true, PRN = true, AUX = true, NUL = true }
for n = 1, 9 do
	RESERVES[`COM{n}`] = true
	RESERVES[`LPT{n}`] = true
end
local SUFFIXES = { "%.server$", "%.client$", "%.local$", "%.legacy$", "%.plugin$", "%.luau?$" }

-- Nom utilisable comme fichier Windows et relu à l'identique par Script Sync.
local function problemeNom(nom: string): string?
	if nom == "" then
		return "nom vide"
	end
	if string.find(nom, '[<>:"/\\|%?%*%c]') then
		return "caractère interdit sous Windows"
	end
	local dernier = string.sub(nom, -1)
	if dernier == "." or dernier == " " then
		return "finit par un point ou une espace"
	end
	local base = string.upper(string.match(nom, "^[^%.]*") or "")
	if RESERVES[base] then
		return "nom réservé Windows"
	end
	local bas = string.lower(nom)
	if bas == "init" then
		return "« init » est réservé au module d'un dossier"
	end
	for _, motif in SUFFIXES do
		if string.find(bas, motif) then
			return "suffixe relu comme un type de script"
		end
	end
	return nil
end

local function resume(i: Instance): string
	local attributs: { string } = {}
	for cle in i:GetAttributes() do
		table.insert(attributs, cle)
	end
	local tags = i:GetTags()
	if #attributs == 0 and #tags == 0 then
		return ""
	end
	return `attributs [{table.concat(attributs, ", ")}] tags [{table.concat(tags, ", ")}]`
end

-- Parcourt ce que Script Sync suivrait : Folders et scripts, récursivement.
local function parcourir(conteneur: Instance, racine: string)
	local parNom: { [string]: { string } } = {}
	local autres: { string } = {}
	for _, enfant in conteneur:GetChildren() do
		if estSynchronisable(enfant) then
			synchronise[enfant] = true
			if estScript(enfant) then
				scriptsParRacine[racine] = (scriptsParRacine[racine] or 0) + 1
			end
			local cle = string.lower(enfant.Name)
			parNom[cle] = parNom[cle] or {}
			table.insert(parNom[cle], `{enfant.Name} ({enfant.ClassName})`)
			local probleme = problemeNom(enfant.Name)
			if probleme then
				noter("nomsInvalides", `{enfant:GetFullName()} : {probleme}`)
			end
			local marques = resume(enfant)
			if marques ~= "" then
				noter("attributsOuTags", `{enfant:GetFullName()} ({enfant.ClassName}) : {marques}`)
			end
			parcourir(enfant, racine)
		elseif enfant:IsA("PackageLink") then
			noter("paquets", `{conteneur:GetFullName()} ({conteneur.ClassName}) : paquet {enfant.PackageId}`)
		else
			table.insert(autres, enfant.ClassName)
		end
	end
	for _, noms in parNom do
		if #noms > 1 then
			noter("doublons", `{conteneur:GetFullName()} : {table.concat(noms, " / ")}`)
		end
	end
	if #autres > 0 then
		local exemples = table.concat(autres, ", ", 1, math.min(#autres, 4))
		noter("melanges", `{conteneur:GetFullName()} ({conteneur.ClassName}) : {#autres} non script ({exemples}…)`)
	end
end

for nom, instance in racines do
	if instance then
		local ok, statut = pcall(Sync.GetStatus, Sync, instance)
		statutsSync[nom] = if ok then tostring(statut) else `erreur : {statut}`
		scriptsParRacine[nom] = 0
		parcourir(instance, nom)
	else
		statutsSync[nom] = "absent"
	end
end

-- Scripts que Script Sync n'écrira pas (autres services, Models, Tools, ScreenGuis…).
for _, service in game:GetChildren() do
	local ok, descendants = pcall(service.GetDescendants, service)
	if ok then
		for _, d in descendants do
			if estScript(d) and not synchronise[d] then
				horsSyncParService[service.Name] = (horsSyncParService[service.Name] or 0) + 1
				noter("horsSync", `{d:GetFullName()} ({d.ClassName}) dans {(d.Parent :: Instance).ClassName}`)
			end
		end
	end
end

local okSuivies, nbSuivies = pcall(function(): number
	return #Sync:GetAllInstances()
end)
local okArret, arretSync = pcall(function(): string
	return tostring((settings() :: any).Studio.ActionOnStopSync)
end)

return HttpService:JSONEncode({
	place = game.Name,
	placeId = game.PlaceId,
	universeId = game.GameId,
	statutsSync = statutsSync,
	instancesDejaSuivies = if okSuivies then nbSuivies else "erreur",
	actionArretSync = if okArret then arretSync else "inconnu",
	scriptsParRacine = scriptsParRacine,
	horsSyncParService = horsSyncParService,
	totaux = totaux,
	listes = listes,
})
```

Si la sortie est tronquée : baisser `MAX`, ou relancer en ne gardant qu'une racine. Avant la liaison, lancer aussi un **playtest de référence** (`start_stop_play` démarrer, `get_console_output`, `start_stop_play` arrêter) et noter les erreurs et warnings déjà présents : ils ne compteront pas comme régressions à l'étape 6.

### Rapport d'audit (à rendre avant toute liaison)

Un tableau Risque | Où (exemples) | Conséquence | Correction proposée, puis la question « J'applique ces corrections ? ». **Ne rien modifier sans accord.** Pour chaque correction acceptée, montrer d'abord la liste exacte des instances touchées (règle des modifications lourdes de `CLAUDE.md`), l'appliquer avec `execute_luau` (Edit), relancer l'audit.

| Constat | Conséquence | Correction proposée |
|---|---|---|
| `statutsSync` ≠ `NotSynced` ou `instancesDejaSuivies` > 0 | la place est déjà liée à un autre dossier ; la liaison reprendrait là-bas (Auto resume sync on place open) | manuel, avant tout : clic droit sur chaque service lié › **Script Sync** › **Stop Sync**, en **gardant** les fichiers (ne pas choisir **Delete file(s)** / **Delete folder(s)**) ; si `actionArretSync` = `DeleteLocalFiles`, régler d'abord Studio Settings (Alt+S) › **Keep local files/directories after sync** pour garder les fichiers. Relancer l'audit : tout doit être `NotSynced` |
| `attributsOuTags` | Script Sync ignore attributs et tags : perte possible si le script est recréé depuis le disque (doc sync.md) | les lire dans le code (`GetAttribute`, `HasTag`) ; les déplacer sur une instance non script (Configuration, modèle) ou en constantes dans un ModuleScript, et adapter le code qui les lit ; sinon ne pas lier ce dossier |
| `doublons` (casse ignorée : Windows ne distingue pas `Shop` et `shop`) | Script Sync s'arrête en erreur sur le service | renommer l'un des deux (suffixe explicite) et mettre à jour les `require`/`WaitForChild` qui le citent (chercher le nom dans les `Source`) |
| `nomsInvalides` | idem, ou fichier relu comme un autre type (`Truc.server` ModuleScript → Script) | renommer (`Admin:Panel` → `AdminPanel`), mêmes mises à jour de références |
| `horsSync` | ces scripts restent seulement dans la place (`.rbxlx`) : pas sur disque, pas de Git, pas de Graphify | par défaut, les laisser (un LocalScript de ScreenGui, un Script de Tool ou de modèle dépend de son parent) et les lister dans NOTES.md ; Claude les lit et les modifie par `script_read` / `multi_edit`. Proposer de déplacer seulement la logique réutilisable vers un ModuleScript de ReplicatedStorage ou ServerScriptService, requis par le script resté sur place. `ServerStorage` ou `ReplicatedFirst` sans autre chose que des scripts et Folders : proposer de les lier aussi (même procédure, étape 5) |
| `melanges` | Script Sync ignore les instances non script (RemoteEvent, modèles, valeurs) : elles restent dans la place et ne sont pas supprimées (doc sync.md, Selective deletion), mais la doc déconseille ces dossiers mixtes | pour un service racine (RemoteEvents dans ReplicatedStorage), accepter et le noter ; pour un Folder ou un script parent d'autres instances, proposer de ranger les non-scripts à part, ou de laisser ce sous-arbre hors sync ; ne jamais supprimer ces instances |
| `paquets` | le PackageLink n'est pas écrit sur disque ; une mise à jour du paquet réécrit ses scripts, et une modification depuis le disque modifie la copie du paquet | signaler, ne pas modifier les scripts d'un paquet depuis le disque ; si le paquet est en AutoUpdate, le dire |
| `scriptsParRacine` > 10 000 | au-delà de la limite de Script Sync par racine (doc sync.md, Limits) | lier des sous-dossiers séparément |

Exemple de correction (après accord, liste montrée d'abord) : déplacer les attributs d'un script vers un `Configuration` frère, sans rien supprimer :

```lua
--!strict
local cible = game:GetService("ServerScriptService"):FindFirstChild("NomDuScript") -- chemin exact tiré de l'audit
assert(cible and cible:IsA("LuaSourceContainer"), "script introuvable")
local config = Instance.new("Configuration")
config.Name = `{cible.Name}Config`
local copies = 0
for cle, valeur in cible:GetAttributes() do
	config:SetAttribute(cle, valeur)
	copies += 1
end
config.Parent = cible.Parent
return `{config:GetFullName()} : {copies} attributs copiés ; à retirer du script après mise à jour du code`
```

Le retrait des attributs du script et la mise à jour du code qui les lit se font ensuite, une fois le code adapté et relu avec l'utilisateur.

## 5. Liaison Script Sync (manuel) — **Keep Studio**

Aucune API ne crée une liaison (`InstanceFileSyncService` ne fait que lire). Dire à l'utilisateur, mot pour mot, avec le chemin `cygpath -w "$PWD/jeux/$nom"` :

Pour **ServerScriptService**, **ReplicatedStorage**, **StarterPlayer › StarterPlayerScripts**, et **StarterPlayer › StarterCharacterScripts** s'il contient un script (`scriptsParRacine` > 0), dans l'Explorer : clic droit › **Sync to…** (selon la version, dans le sous-menu **Script Sync**) › choisir le dossier `jeux\<Nom>` lui-même (pas le sous-dossier du service : Script Sync apparie seul les dossiers qui portent le nom du service, comme pour `nouveau-jeu`) › **Save**.

Le dialogue de conflit s'ouvre (« Script Sync shows a detailed resolution dialog. The dialog lists which scripts will be added, modified, or deleted on each side so you can understand the impact of choosing **Keep Studio** vs. **Keep Disk** », doc `scripting/sync.md`) : lire la liste, puis choisir **Keep Studio**. **Jamais Keep Disk** : le disque ne contient que des dossiers vides, Keep Disk remplacerait les scripts du jeu par ce vide et les supprimerait de Studio. Si le dialogue annonce des suppressions côté Studio, cliquer sur Cancel et prévenir Claude.

Lier un service à la fois, en commençant par le plus petit (`scriptsParRacine`), et vérifier après chacun (étape 6, point 1) avant de passer au suivant. Les liaisons sont mémorisées et reprennent à la réouverture de la place ; le réglage **Resume conflicted sync on place open** doit rester **Do not resume** (il évite qu'un conflit se règle seul).

Attendre que l'utilisateur confirme.

## 6. Vérification

1. `execute_luau` (Edit) : statut de chaque racine (API `InstanceFileSyncService:GetStatus(instance)` → `Enum.InstanceFileSyncStatus`) et scripts suivis :
   ```lua
   --!strict
   local HttpService = game:GetService("HttpService")
   local StarterPlayer = game:GetService("StarterPlayer")
   local Sync = game:GetService("InstanceFileSyncService")
   local racines: { [string]: Instance? } = {
   	ServerScriptService = game:GetService("ServerScriptService"),
   	ReplicatedStorage = game:GetService("ReplicatedStorage"),
   	StarterPlayerScripts = StarterPlayer:FindFirstChildOfClass("StarterPlayerScripts"),
   	StarterCharacterScripts = StarterPlayer:FindFirstChildOfClass("StarterCharacterScripts"),
   }
   local resultat: { [string]: { statut: string, scriptsSuivis: number, erreurs: { string } } } = {}
   for nom, racine in racines do
   	if racine then
   		local suivis = 0
   		local erreurs: { string } = {}
   		for _, d in racine:GetDescendants() do
   			if d:IsA("LuaSourceContainer") then
   				local statut = Sync:GetStatus(d)
   				if statut == Enum.InstanceFileSyncStatus.SyncedAsDescendant then
   					suivis += 1
   				elseif statut ~= Enum.InstanceFileSyncStatus.NotSynced and #erreurs < 20 then
   					table.insert(erreurs, `{d:GetFullName()} : {statut}`)
   				end
   			end
   		end
   		resultat[nom] = { statut = tostring(Sync:GetStatus(racine)), scriptsSuivis = suivis, erreurs = erreurs }
   	end
   end
   return HttpService:JSONEncode(resultat)
   ```
   Attendu : chaque service lié en `SyncedAsRoot`, `scriptsSuivis` = `scriptsParRacine` de l'audit, `erreurs` vide. `Errored` / `AncestorErrored` : nom en double ou invalide non corrigé → `get_console_output`, corriger (étape 4), Script Sync reprend. Les scripts `NotSynced` sous une racine liée sont ceux rangés dans un Model, un Tool… (`horsSync`).
2. Disque : le même nombre de fichiers par service (le réglage File extension peut donner `.lua`) :
   ```bash
   nom="NomDuJeu"
   for s in ServerScriptService ReplicatedStorage StarterPlayerScripts StarterCharacterScripts; do
     printf '%-24s %s\n' "$s" "$(find "jeux/$nom/$s" -type f \( -name '*.luau' -o -name '*.lua' \) 2>/dev/null | wc -l)"
   done
   ```
   Écart : lister les deux côtés (`find … | sort` et `GetFullName` des scripts suivis) et trouver les manquants avant d'aller plus loin.
3. `search_game_tree` sur chaque service lié (profondeur 2) : les scripts sont toujours là, côté Studio.
4. Playtest : `start_stop_play` (démarrer), `get_console_output`, `start_stop_play` (arrêter). Comparer avec le playtest de référence : **aucune nouvelle erreur ni warning**. Une erreur nouvelle vient presque toujours d'une correction de l'étape 4 (renommage, attribut déplacé) : la corriger sur disque, relancer.
5. Réenregistrer la place : **File › Save to File** (fichier local) ou **Save to File As…** sur `jeux\<Nom>\<Nom>.rbxlx` (place publiée), pour que la copie locale contienne les corrections.

## 7. NOTES.md du jeu existant

Lire le code sur disque (Grep/Read dans `jeux/<Nom>/`) et, pour les scripts `horsSync`, par `script_read`. Inventaire complémentaire, `execute_luau` (Edit), lecture seule :

```lua
--!strict
local HttpService = game:GetService("HttpService")
local remotes: { string } = {}
local signaux: { [string]: { string } } = {}
local motifs: { [string]: string } = {
	DataStore = "DataStoreService",
	MemoryStore = "MemoryStoreService",
	Achats = "MarketplaceService",
	Http = "HttpService",
	Teleport = "TeleportService",
	Messaging = "MessagingService",
	RequireParId = "require%s*%(%s*%d+", -- module chargé par ID : à auditer (porte dérobée possible)
	CodeDynamique = "loadstring", -- getfenv/setfenv aussi suspects
	Webhook = "webhooks?/", -- URL secrète à ne pas versionner
}
local nbScripts, nbLignes = 0, 0
for _, service in game:GetChildren() do
	local ok, descendants = pcall(service.GetDescendants, service)
	if ok then
		for _, d in descendants do
			if d:IsA("RemoteEvent") or d:IsA("RemoteFunction") or d:IsA("UnreliableRemoteEvent") then
				if #remotes < 150 then
					table.insert(remotes, `{d:GetFullName()} ({d.ClassName})`)
				end
			elseif d:IsA("LuaSourceContainer") then
				local okSource, source = pcall(function(): string
					return (d :: any).Source
				end)
				if okSource then
					nbScripts += 1
					nbLignes += select(2, string.gsub(source, "\n", "\n")) + 1
					for nom, motif in motifs do
						if string.find(source, motif) then
							signaux[nom] = signaux[nom] or {}
							if #signaux[nom] < 30 then
								table.insert(signaux[nom], d:GetFullName())
							end
						end
					end
				end
			end
		end
	end
end
return HttpService:JSONEncode({ scripts = nbScripts, lignes = nbLignes, remotes = remotes, signaux = signaux })
```

Écrire `jeux/<Nom>/NOTES.md` (remplacer le fichier provisoire de l'application ; supprimer la ligne `Import : en cours`). Ce qui est déduit du code est marqué « (déduit) » ; ce qui reste inconnu : « À confirmer ». Pas de remplissage.

```markdown
# Nom

Importé le AAAA-MM-JJ · Source : fichier `<nom d'origine>` | jeu publié placeId <id>, universeId <id> · Mode : place publiée | fichier local · Place : Nom.rbxlx · Kits : aucun

## Concept (déduit)
2 ou 3 phrases tirées des scripts, des noms de remotes et de l'UI.

## Intentions (utilisateur)
Réponses aux questions de l'étape « Ce que le code ne dit pas ».

## Structure
| Service | Scripts sur disque | Hors Script Sync (seulement dans la place) |
|---|---|---|

## Systèmes
| Système | Côté | Fichiers | Remarques |
|---|---|---|---|

## Remotes
| Remote | Créé par | Validé côté serveur ? |
|---|---|---|

## Données
DataStores (noms, clés, sauvegarde à la sortie et BindToClose ?), achats (MarketplaceService), téléportations.

## Hors Script Sync
Scripts `horsSync` (chemins), modèles, StarterGui, Workspace, paquets (IDs) : vivent seulement dans Nom.rbxlx.

## Risques
- Sécurité : remotes sans validation, confiance au client, `require(<ID>)`, `loadstring`, webhooks ou clés dans le code (à sortir du dépôt avant tout commit).
- Données : sauvegardes sans retry, sans session lock, sans BindToClose.
- Script Sync : attributs ou tags restants, dossiers mixtes, paquets.
- Erreurs du playtest de référence.

## Décisions
- AAAA-MM-JJ : import (corrections appliquées : …).

## TODO
- [ ] …
```

**Ce que le code ne dit pas.** Le code donne la structure, pas l'intention. Pose ces questions en un seul message, courtes, et note les réponses dans « Intentions (utilisateur) » :
1. Le but du jeu et la boucle de jeu, en deux phrases.
2. Ce qui marche bien aujourd'hui, et ce qui est cassé ou à refaire.
3. Les priorités des prochaines sessions.
4. Ce qu'il ne faut pas toucher (systèmes fragiles, données de joueurs, monétisation en place).
5. Les plateformes visées (PC, mobile, console) et le style visuel.
Si l'utilisateur ne répond pas à tout, garde « (à préciser) » : ne devine pas.

**Journal du projet** (skill `journal-projet`), une fois `NOTES.md` écrit et la ligne `Import : en cours` retirée, seulement si `jeux/<Nom>/journal/journal.json` n'existe pas encore :

1. `python .claude/skills/journal-projet/scripts/construire.py <Nom> --initialiser` (sous Windows, `py -3` si `python` manque) : `journal/journal.json` squelette tiré de `NOTES.md` (titre, concept), `url` nulle.
2. Compléter dans `journal.json` : `jeu_en_bref` (concept, boucle de jeu, où il en est ; ce qui est déduit du code reste marqué « (déduit) ») d'après `NOTES.md` ; `methode` (qui décide quoi, comment une étape se termine) d'après `NOTES.md` et les règles du panel (`CLAUDE.md`) ; une première entrée du `fil` (l'import, daté, source `NOTES.md`) ; les décisions déjà datées de `NOTES.md`. Chaque entrée avec sa source ; rien d'inventé (une section vide affiche « Rien pour l'instant. »).
3. `python .claude/skills/journal-projet/scripts/construire.py <Nom>` : valide et génère `journal/index.html`.
4. `python .claude/skills/journal-projet/scripts/construire.py <Nom> --publication`, puis première publication avec l'outil Artifact (privé par défaut) : `file_path`, `root` et `files` du JSON, `title` « Journal <Nom> », `icon: "book"`.
5. `python .claude/skills/journal-projet/scripts/construire.py <Nom> --marquer-publie <url>`, puis noter l'adresse dans `NOTES.md`, sur la ligne qui suit le titre : « Journal du projet : <url> (skill `journal-projet`, sources dans `journal/`) ».
Format, onglets et mises à jour : skill `journal-projet`. Ensuite, le journal est mis à jour à chaque jalon et republié à la même adresse.

Puis résumer à l'utilisateur : services liés et statuts, nombre de scripts Studio = disque, corrections appliquées, scripts restés hors sync, erreurs du playtest (anciennes et nouvelles), lien du journal. Proposer un commit de `jeux/<Nom>/` (`journal/` et le `.rbxlx` compris ; au-delà de 50 Mo, GitHub avertit, au-delà de 100 Mo il refuse : le signaler), seulement après accord et après avoir vérifié qu'aucun secret (webhook, clé) n'est dans les fichiers.

## 8. Suites possibles (proposer, ne rien lancer sans accord)

- **Kits** : copier UI, VFX, Animation ou Modele3D avec la procédure du skill `nouveau-jeu`, section 8 « Ajouter ou mettre à jour un kit dans un jeu existant » (`cp -R "kit/$k" "jeux/$nom/ReplicatedStorage/Kit/$k"`). Le jeu n'a pas de `Main.server.luau` / `Main.local.luau` : brancher le kit dans le point d'entrée existant que l'utilisateur désigne, ou créer ces deux scripts seulement s'il le veut.
- **Carte du code** : onglet **Carte du code** de l'application › **Générer**, ou `/graphify jeux/<Nom>` (sortie déplacée dans `jeux/<Nom>/graphify-out/`) : vue d'ensemble des modules et de leurs liens, utile pour un gros jeu repris.
- **Roadmap** : `/roadmap <Nom>` (ou onglet **Roadmap** › **Générer**) : étapes jusqu'à la version 1 tirées des intentions de `NOTES.md`, sans inventer de contenu ; ce qui existe déjà est marqué terminé, « non mesuré ».
- **Audit roblox-dev** (si le plugin `roblox-dev` est installé) : `roblox-dev:roblox-security` sur les remotes, `roblox-dev:roblox-datastores` sur les sauvegardes, `roblox-dev:roblox-performance`, `roblox-dev:roblox-architecture` pour un plan de rangement.

## 9. Règles pour la suite

Mêmes règles que `nouveau-jeu`, section 7 (nommage Script Sync, `.local.luau` dans les dossiers Starter, pas d'attributs ni de tags sur les scripts, Stop Sync avant de supprimer un dossier racine sur disque). Les scripts qui restent hors sync se modifient par le MCP (`script_read`, `multi_edit`) et ne sont sauvegardés que par la place : la réenregistrer après chaque changement.
