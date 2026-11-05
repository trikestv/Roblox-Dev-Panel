# Installation du Roblox Dev Panel

Le panel est ce dépôt, ouvert dans Claude Code sur ton PC. Claude y pilote Roblox Studio (MCP intégré à Studio) et Blender (MCP officiel Blender Lab), écrit le code dans `jeux/<Jeu>/` (synchronisé par Script Sync) et vérifie tout lui-même. Tout tourne en local.

Windows d'abord ; les différences macOS sont en section 9. Les libellés de menus sont ceux, en anglais, des docs officielles : si Studio ou Blender est en français, ils sont traduits. Ce qui n'a pas pu être vérifié est marqué **[non vérifié]** et repris en section 11.

## Coûts

Rien n'est facturé en plus de ton accès à Claude Code (abonnement Claude Pro, Max, Team ou Enterprise, ou compte Console facturé à l'usage ; le plan gratuit ne donne pas Claude Code). Roblox Studio, Blender, Git, uv, Rokit, Selene, StyLua et les add-ons cités sont gratuits. Les outils de génération de Studio (`generate_mesh`, `generate_material`, `generate_procedural_model`) n'indiquent aucun coût dans la doc ; `generate_procedural_model` est limité à 50 modèles par 24 h glissantes. Certains assets du Creator Store sont payants : Claude n'en achète jamais et demande avant d'insérer un asset.

## 0. Vue d'ensemble

| Étape | Qui | Une fois / par jeu |
|---|---|---|
| 1. Git, Claude Code, Studio, Blender | toi | une fois |
| 2. Cloner le panel, lancer `claude`, approuver | toi | une fois |
| 3. Activer le MCP dans Studio | toi (1 interrupteur) | une fois |
| 4. Script Sync | toi (liaison des services) | par jeu, guidé par `/nouveau-jeu` |
| 5. MCP Blender | toi (add-on) + Claude (uv, serveur) | une fois |
| 6. Rokit, Selene, StyLua | Claude, après ton accord | une fois |
| 7. VS Code, Luau LSP, Graphify | toi | optionnel |
| 8. `/verifier-setup` | Claude | après chaque installation ou mise à jour |

Raccourci : après l'étape 2, tu peux dire à Claude « installe ce qui manque pour le panel » ; il lance `/verifier-setup`, puis te propose les commandes des étapes 5 et 6 avant de les exécuter.

## 1. Prérequis (Windows 10 1809+ ou Windows 11, 64 bits)

### 1.1 Git for Windows (obligatoire)

Fournit Git et **Git Bash**, dont ont besoin l'outil Bash de Claude Code, le hook de qualité Luau et les commandes des skills. Dans PowerShell :

```powershell
winget install --id Git.Git -e --source winget
```

Ferme puis rouvre PowerShell, puis `git --version`.

### 1.2 Claude Code

Installation native (sans droits admin, mise à jour automatique). Dans PowerShell :

```powershell
irm https://claude.ai/install.ps1 | iex
```

Variantes : CMD `curl -fsSL https://claude.ai/install.cmd -o install.cmd && install.cmd && del install.cmd`, ou WinGet `winget install Anthropic.ClaudeCode` (sans mise à jour automatique : `winget upgrade Anthropic.ClaudeCode`). Ouvre un **nouveau** terminal, puis :

```powershell
claude --version
claude doctor
```

`claude doctor` fait un diagnostic sans rien modifier. Le binaire est dans `%USERPROFILE%\.local\bin\claude.exe`.

### 1.3 Roblox Studio

Télécharge l'installateur par le bouton **Download Studio** de https://create.roblox.com/docs/studio/setup, lance-le, connecte-toi à ton compte Roblox. Garde Studio à jour (bouton **Update** en haut à droite quand il apparaît) : le MCP demande la dernière version.

### 1.4 Blender (Steam)

Installe Blender depuis Steam (application 365670). Épingle la version LTS pour que Steam ne passe pas seul à 5.3 (nouveau dossier de configuration, add-on MCP à réinstaller, API Python qui peut changer) : **Bibliothèque › clic droit sur Blender › Propriétés › Bêtas** › branche **v5.2 - Stable - LTS** [non vérifié : le libellé peut être « v5.2 - Stable - Stable »]. Lance Blender une fois. Version attendue : 5.2.x (5.2.3 au 2026-10-30).

## 2. Cloner le panel et l'ouvrir dans Claude Code

Choisis un dossier court, sans espace et hors OneDrive :

```powershell
mkdir C:\Dev
cd C:\Dev
git clone https://github.com/trikestv/Roblox-Dev-Panel.git
cd Roblox-Dev-Panel
claude
```

Au premier lancement :
1. Connecte-toi dans le navigateur (compte Claude).
2. **Dialogue de confiance du dossier** : accepte. Sans cela, les hooks et les permissions du projet (`.claude/settings.json`) ne sont pas appliqués.
3. **Approbation des serveurs MCP du projet** (`.mcp.json`) : approuve `Roblox_Studio`, seul serveur déclaré (le serveur `blender` dépend de chemins propres à ton PC : il est ajouté en portée locale à l'étape 5.4). Le choix est écrit dans `.claude/settings.local.json` (non versionné). Pour revenir sur un refus : `claude mcp reset-project-choices`, puis relance `claude`.

Extrait de `.mcp.json` (serveur Studio, Windows) :

```json
"Roblox_Studio": { "command": "cmd.exe", "args": ["/c", "%LOCALAPPDATA%\\Roblox\\mcp.bat"] }
```

`%LOCALAPPDATA%` est développé par `cmd.exe`, pas par Claude Code.

## 3. Activer le MCP dans Studio

1. Ouvre Studio et une place (n'importe laquelle).
2. **Assistant** › **…** › **Manage MCP Servers** › active **Enable Studio as MCP server**.
3. Sous cet interrupteur, un **indicateur vert** affiche le nombre de clients connectés : il doit passer à 1 quand Claude Code est lancé dans le panel.
4. Dans Claude Code : `/mcp` → `Roblox_Studio` doit être connecté. Studio ouvert après Claude Code : `/mcp` › **Reconnect** sur `Roblox_Studio`.

Sous Windows, **n'active pas** aussi Quick connect pour Claude Code : `.mcp.json` suffit, et ce que Quick connect écrit (nom, portée) n'est pas documenté, d'où un risque de doublon. `claude mcp list` doit montrer un seul serveur Studio.

Avertissement officiel : un client MCP peut lire et modifier les places ouvertes. Ne connecte que des clients de confiance.

Réglages conseillés, une fois :
- **File › Beta Features** : coche **Playtest Agent** (outil MCP `subagent`, type `playtest`) et **New Device Simulator** (tests mobile et console), **Save**, redémarre Studio.
- **Studio Settings** (Alt+S) › Script Sync : laisse **Auto resume sync on place open** activé ; règle **Keep local files/directories after sync** pour garder les fichiers (sinon un Stop Sync peut effacer `jeux/<Jeu>/`).

## 4. Script Sync

Script Sync relie chaque service de Studio à un dossier de `jeux/<Jeu>/` : un fichier `.luau` écrit par Claude apparaît dans Studio, et inversement. Il est sorti de bêta (juin 2026) ; si le menu **Script Sync** n'apparaît pas au clic droit dans l'Explorer, mets Studio à jour, ou sur une ancienne version active-le dans **File › Beta Features › Script Sync**, Save, redémarrage.

La liaison se fait par jeu, guidée par `/nouveau-jeu` :
1. Nouvelle place, puis **File › Save to File** › `jeux\<Jeu>\<Jeu>.rbxlx`.
2. Dans l'Explorer, pour **ServerScriptService**, **ReplicatedStorage** et **StarterPlayer › StarterPlayerScripts** (et StarterCharacterScripts quand il contient un script) : clic droit › **Script Sync › Sync to…** (ou directement **Sync to…** selon la version) › choisis le dossier `jeux\<Jeu>` lui-même, **pas** le sous-dossier du service (Script Sync apparie seul les dossiers qui portent le nom des services) › Save.
3. Dialogue de conflit : **Keep Disk** (le disque est la source, versionnée par Git).

La liaison est mémorisée et reprend seule à la réouverture de la place. Claude vérifie l'état par `execute_luau` : `game:GetService("InstanceFileSyncService"):GetStatus(service)` doit valoir `SyncedAsRoot`. Seuls Script, LocalScript, ModuleScript et Folder sont synchronisés ; modèles, StarterGui et Workspace sont modifiés par le MCP et sauvegardés dans le `.rbxlx`.

Nommage sur disque : `name.luau` ModuleScript · `name.server.luau` Script serveur · `name.client.luau` Script client · `name.local.luau` LocalScript · dossier = Folder · `name/init.luau` = module avec enfants. Dans StarterPlayerScripts et StarterCharacterScripts, utilise `.local.luau` : un `.client.luau` y tourne deux fois (l'original et sa copie).

## 5. MCP Blender officiel (Blender Lab)

Deux morceaux : un **add-on** dans Blender (serveur local sur `localhost:9876`, Blender ≥ 5.1) et un **serveur MCP** en Python lancé par Claude Code via `uv`. Le nom du serveur dans Claude Code doit être **`blender`** : les skills appellent `mcp__blender__execute_blender_code`. Sources : page https://www.blender.org/lab/mcp-server/ et dépôt https://projects.blender.org/lab/blender_mcp (non consultables depuis la session de rédaction : étapes reprises de guides tiers).

> **À confirmer sur ton PC** (rien de cette section n'a pu être vérifié à la source) : (1) Blender 5.2 LTS embarque peut-être déjà l'add-on (la page Lab annonçait « To be released in Blender 5.2 LTS ») : regarde d'abord dans **Edit › Preferences › Add-ons** si un add-on **MCP** existe avant d'en installer un ; (2) les libellés « Start MCP Server », « Auto Start », « Server is running » ; (3) l'URL du dépôt, le sous-dossier `mcp` qui doit contenir un `pyproject.toml`, et le nom de commande `blender-mcp` (le `README` du dépôt cloné fait foi) ; (4) la liste des outils, visible dans `/mcp` une fois connecté. Si un point diffère, dis-le à Claude : il adapte les commandes et `/verifier-setup` signale l'écart.

### 5.1 uv

Claude peut le faire après accord. PowerShell :

```powershell
powershell -ExecutionPolicy ByPass -c "irm https://astral.sh/uv/install.ps1 | iex"
```

Nouveau terminal, puis `uv --version`.

### 5.2 Add-on dans Blender (manuel)

1. **Edit › Preferences › Get Extensions**, cherche **MCP** (dépôt Blender Lab), **Install**. Si Blender demande **Allow Online Access**, accepte. Autre voie : télécharge le zip depuis https://www.blender.org/lab/mcp-server/#addon puis **Install from Disk**.
2. Active l'add-on. Dans ses réglages : Host `localhost`, Port `9876`, coche **Auto Start**.
3. Clique **Start MCP Server** : le statut doit indiquer que le serveur tourne (« Server is running »).

N'installe l'add-on qu'une fois : deux copies (dépôt Lab et zip) ne peuvent pas être actives ensemble.

### 5.3 Serveur MCP

Claude peut le faire après accord. PowerShell :

```powershell
git clone https://projects.blender.org/lab/blender_mcp.git C:\blender_mcp
uv --directory C:\blender_mcp\mcp run blender-mcp
```

Le premier lancement télécharge les dépendances (une quarantaine de paquets PyPI) puis attend un client : **Ctrl+C** pour l'arrêter. C'est Claude Code qui le lancera ensuite.

### 5.4 Déclarer le serveur à Claude Code

`.mcp.json` ne déclare pas `blender` (chemin propre à chaque PC). Claude peut le faire après accord ; depuis le dossier du panel, en PowerShell :

```powershell
claude mcp add --scope local blender -- uv --directory C:\blender_mcp\mcp run blender-mcp
```

Si `uv` n'est pas trouvé au démarrage du serveur (PATH périmé), remplace `uv` par son chemin absolu, donné par `(Get-Command uv).Source`.

### 5.5 Vérifier

Blender ouvert, serveur de l'add-on démarré, puis dans Claude Code : `/mcp` → `blender` connecté et ses outils listés (`execute_blender_code`, `get_objects_summary`, `get_screenshot_of_window_as_image`…). Puis `/verifier-setup`.

À ne pas faire :
- `uvx blender-mcp` : ce paquet PyPI est le projet **communautaire** (renommé mcp-for-blender), pas le serveur officiel.
- Deux serveurs Blender en même temps : l'add-on communautaire utilise le même port 9876. Le communautaire n'est qu'un repli si l'officiel est cassé (CVE connues, voir `catalog/tools.json`).

Sécurité : le serveur exécute le Python généré **sans garde-fou** (rien n'empêche la suppression ou l'envoi de fichiers) et l'add-on n'a pas d'authentification. Travaille sur des copies de tes `.blend`, ferme Blender quand tu ne t'en sers pas.

Variante : le connecteur Blender de Claude Desktop marche aussi avec Claude Code, mais doit être ajouté à la main avec `claude mcp add` ; son lien avec le serveur Blender Lab n'est pas confirmé **[non vérifié]**.

## 6. Rokit, Selene, StyLua

Le hook `.claude/hooks/luau-qualite.sh` formate (StyLua) puis vérifie (Selene, `std = "roblox"`) chaque `.luau` que Claude écrit ; si Selene trouve un problème, Claude le voit et corrige. Outil absent = étape sautée sans message.

Claude peut faire cette section après accord. Rokit, dans PowerShell :

```powershell
Invoke-RestMethod https://raw.githubusercontent.com/rojo-rbx/rokit/main/scripts/install.ps1 | Invoke-Expression
```

Rokit ajoute `%USERPROFILE%\.rokit\bin` au PATH utilisateur et demande de redémarrer l'ordinateur ; fermer et rouvrir Claude Code et le terminal suffit peut-être **[non vérifié]**. Puis, dans le dossier du panel :

```powershell
rokit install
```

`rokit.toml`, à la racine du panel, fige les versions : StyLua 2.6.0 (`JohnnyMorganz/StyLua`), Selene 0.32.0 (`Kampfkarren/selene`), Lune 0.11.1 (`lune-org/lune`, scripts hors Studio), Rojo 7.7.1 (`rojo-rbx/rojo`, sourcemap seulement : Script Sync reste le lien avec Studio) et luau-lsp 1.70.1 (`JohnnyMorganz/luau-lsp`, contrôle de `--!strict` hors Studio). Rokit demande de marquer chaque outil comme « trusted » : réponds oui. Lancé par Claude (terminal non interactif), c'est `rokit install --no-trust-check` ; si le PATH n'est pas encore à jour, Claude appelle `~/.rokit/bin/rokit`. Rokit cherche `rokit.toml` à partir du dossier courant : lance `stylua` et `selene` depuis le panel (le hook le fait).

Puis, toujours dans le dossier du panel :

```powershell
stylua --version
selene --version
selene update-roblox-std
```

`selene update-roblox-std` télécharge la bibliothèque standard Roblox (internet requis une fois ; ensuite un cache de 6 h, réutilisé hors ligne).

## 7. Optionnel

- **VS Code** (https://code.visualstudio.com) pour relire le code à côté de Claude, avec les extensions **Luau Language Server** (`JohnnyMorganz.luau-lsp`), **selene** (`Kampfkarren.selene-vscode`) et **StyLua** (`JohnnyMorganz.stylua`), plus le plugin Studio compagnon **Luau Language Server Companion** (asset 10913122509, Creator Store) pour que l'autocomplétion connaisse l'arbre du jeu. Claude n'en a pas besoin.
- **Graphify** (skill `/graphify`) : carte du code d'un gros jeu (`/graphify jeux/<Jeu>`). Demande Python ≥ 3.10 et `pip install graphifyy` (paquet tiers exécuté en local). Sous Windows, vérifie que `python3` dans Git Bash lance bien Python et pas le Microsoft Store **[non vérifié]**.

## 8. Vérifier

Dans Claude Code, dans le dossier du panel :

```
/verifier-setup
```

Claude contrôle Git Bash, Claude Code, les serveurs MCP, Studio (connexion au compte, Script Sync), le hook, Blender et la structure du panel, puis rend un tableau **Élément | État | Action** du plus bloquant au moins bloquant. Il ne corrige rien sans ton accord. Ensuite : `/nouveau-jeu MonJeu UI VFX`.

## 9. macOS

- **Git** : `brew install git` (ou les outils en ligne de commande Xcode).
- **Claude Code** : `curl -fsSL https://claude.ai/install.sh | bash`, ou `brew install --cask claude-code`.
- **Studio** : `RobloxStudio.dmg`, même page de téléchargement qu'en 1.3.
- **MCP Studio** : binaire `/Applications/RobloxStudio.app/Contents/MacOS/StudioMCP`, sans `cmd.exe`. L'entrée Windows de `.mcp.json` échoue sur Mac : surcharge-la en portée locale avec le même nom (local passe avant project) :
  ```bash
  claude mcp add --scope local Roblox_Studio -- /Applications/RobloxStudio.app/Contents/MacOS/StudioMCP
  ```
  Autre voie : Quick connect (Assistant Settings › MCP Servers › Quick connect › Claude Code), puis `claude mcp list` pour vérifier qu'il n'y a qu'un serveur Studio.
- **uv** : `curl -LsSf https://astral.sh/uv/install.sh | sh`.
- **Serveur Blender** (Claude Code ne développe pas `$HOME` dans la config MCP ; `sh` le fait) :
  ```bash
  git clone https://projects.blender.org/lab/blender_mcp.git ~/blender_mcp
  claude mcp add --scope local blender -- sh -c 'cd "$HOME/blender_mcp/mcp" && exec uv run blender-mcp'
  ```
  Si `uv` est introuvable au démarrage : remplace-le par son chemin absolu (`which uv`).
- **Rokit** : `curl -sSf https://raw.githubusercontent.com/rojo-rbx/rokit/main/scripts/install.sh | bash`, puis `rokit install` dans le dossier du panel (section 6).
- **Divers** : hooks lancés par `sh -c` (pas besoin de Git Bash) ; Script Sync › Reveal in Finder ; Studio Settings : ⌥S ; Blender Steam dans `~/Library/Application Support/Steam/steamapps/common/Blender` **[non vérifié]**.

## 10. Dépannage

**`Roblox_Studio` absent de `/mcp` ou de `claude mcp list`**
- `⏸ Pending approval` : quitte et relance `claude` dans le dossier, accepte la confiance, approuve. Refus enregistré par erreur : `claude mcp reset-project-choices`.
- `⊘ Disabled` : `/mcp` › enable. Une clé `disabledMcpjsonServers` dans `.claude/settings.local.json` le rejette toujours : la retirer.
- `.mcp.json` modifié à la main : vérifie la syntaxe JSON (virgules, accolades), puis relance Claude Code.

**Studio non détecté (`✘ Failed to connect`, `list_roblox_studios` vide)**
- Studio ouvert ? **Enable Studio as MCP server** activé ? Studio à jour ?
- Le fichier existe ? PowerShell : `Test-Path "$env:LOCALAPPDATA\Roblox\mcp.bat"`.
- Redémarre Studio **et** Claude Code, ou `/mcp` › Reconnect `Roblox_Studio` (Studio ouvert après Claude Code).
- Nom d'utilisateur Windows avec un espace : `cmd /c %LOCALAPPDATA%…` peut couper le chemin **[non vérifié]** ; repli : Quick connect.
- Ancien serveur open source `studio-rust-mcp-server` et son plugin installés : les retirer (`claude mcp remove <nom> --scope <portée>`), il n'est plus développé.

**Plusieurs fenêtres Studio**
Chaque outil MCP prend un `studio_id`. Claude appelle `list_roblox_studios` (nom, ID d'instance, place ID) et cible la bonne fenêtre ; une place locale sans place ID n'est listée que par son nom, d'où un nom de fichier `.rbxlx` unique par jeu. Les tutoriels qui citent `set_active_studio` sont périmés (outil supprimé).

**Conflits Script Sync**
- Dialogue à l'ouverture ou à la reprise : il liste les ajouts, modifications et suppressions des deux côtés. **Keep Disk** en général (le disque est versionné) ; **Keep Studio** seulement si tu as modifié des scripts dans Studio pendant que la sync était arrêtée.
- Sync en erreur (`Errored`) : nom de script en double ou caractère interdit (`\ / : * ? " < > |`) ; corrige le nom, la sync reprend.
- Ne supprime jamais sur disque un dossier racine lié (`jeux/<Jeu>/ServerScriptService`…) : d'abord clic droit › Script Sync › Stop Sync dans Studio.
- Pas d'attributs ni de tags sur les scripts : Script Sync ne les écrit pas.
- Team Create : Script Sync ajoute un suffixe numérique aux nouveaux noms ; évitez d'éditer le même script à deux.

**Le hook ne marche pas (code non formaté, Selene muet)**
- Il demande Git Bash. Sans Git for Windows, Claude Code passe par PowerShell et le hook bash échoue. Installe Git (1.1), ou si Git est installé ailleurs, ajoute dans `.claude/settings.local.json` : `{ "env": { "CLAUDE_CODE_GIT_BASH_PATH": "C:\\Program Files\\Git\\bin\\bash.exe" } }`, puis nouvelle session.
- `stylua` ou `selene` introuvables par le hook : le hook ajoute déjà `~/.rokit/bin` à son PATH, donc les outils ne sont pas installés → `rokit install` dans le dossier du panel (section 6).
- Dossier non approuvé (dialogue de confiance refusé) : les hooks du projet ne tournent pas.
- Diagnostic : `claude --debug` (journal dans `~/.claude/debug/`), `/hooks` pour voir les hooks chargés.

**Blender : add-on non connecté**
- Blender ouvert et **Start MCP Server** cliqué (ou Auto Start coché) ?
- Port 9876 pris par un autre add-on (mcp-for-blender communautaire) : désactive-le.
- Deux copies de l'add-on MCP : n'en garder qu'une.
- Blender mis à jour vers une autre version (nouveau dossier de configuration) : réinstalle l'extension MCP ; épingle la branche LTS (1.4).
- `✘ Failed to connect` sur `blender` : `uv` introuvable (chemin absolu) ou dossier `C:\blender_mcp\mcp` absent.
- Premier démarrage trop long (téléchargement des dépendances) : lance une fois la commande de 5.3 à la main, ou démarre Claude Code avec un délai plus long : PowerShell `$env:MCP_TIMEOUT=60000; claude`.

**Rokit dans Claude** : message « has not been marked as trusted » → `rokit install --no-trust-check` dans le dossier du panel.

**Selene signale `game` ou `workspace` inconnus** : bibliothèque standard Roblox absente → `selene update-roblox-std` (internet requis).

## 11. Points non vérifiés

- Libellés exacts de l'add-on Blender (« Start MCP Server », « Auto Start »), nécessité d'**Allow Online Access**, présence de l'add-on dans Get Extensions : blender.org et projects.blender.org n'étaient pas joignables pendant la rédaction.
- Liste exacte des outils du serveur Blender Lab (selon les sources, 15 ou 26 outils) : à confirmer avec `/mcp`.
- Libellé de la branche Steam LTS de Blender.
- Ce que Quick connect écrit pour Claude Code (nom, portée).
- Comportement de `cmd /c %LOCALAPPDATA%\Roblox\mcp.bat` avec un espace dans le nom d'utilisateur.
- Présence résiduelle de Script Sync dans File › Beta Features (la doc `ai/coding-harness.md` le dit encore ; l'annonce de sortie dit le contraire).
- Redémarrage du PC exigé par Rokit (un redémarrage de Claude Code suffit peut-être).
- Graphify sous Windows (`python3` dans Git Bash).
