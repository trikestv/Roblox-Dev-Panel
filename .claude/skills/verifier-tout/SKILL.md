---
name: verifier-tout
description: Vérifie tout le panel sur le PC Windows et rend un bilan OK/KO avec l'action à faire - prérequis, outils Luau, serveurs MCP (Roblox_Studio, blender, animation-mcp) testés par un vrai appel, Script Sync et kits dans la place ouverte, playtest, chaîne animations + VFX (versions épinglées dans tools/, plugins Studio), skills et hook du projet, qualité du code des kits, sécurité (aucune clé en clair), état git des jeux. Lecture seule, ne répare rien sans accord. À utiliser quand l'utilisateur demande de tout vérifier, si tout est installé ou si tout marche, après une installation ou une mise à jour, ou quand quelque chose ne marche plus.
argument-hint: "[domaine : prerequis | mcp | studio | anim | projet | securite | jeux]"
---

# Vérifier tout le panel

Fais tous les contrôles (ou seulement le domaine de `$ARGUMENTS`), puis rends **un seul bilan**.

## Règles

- **Lecture seule.** Ne crée, ne modifie, n'installe et ne supprime rien. Une seule exception : arrêter un playtest que tu as toi-même lancé.
- **Aucun secret affiché.** Pour une clé ou un jeton, n'indique que sa présence (`True`/`False`), jamais sa valeur. Ne lis pas `~/.claude.json` avec Read : utilise la commande de la section 6, qui n'affiche que des noms de variables.
- Commandes en Windows PowerShell 5.1, depuis la racine du panel : pas de `&&`, pas de `??`.
- Si une vérification échoue, note-la et continue. Le bilan final dit ce qui manque.
- Pour les contrôles Studio, charge le skill `verifier-setup` et reprends ses extraits (Script Sync, kits) au lieu de les réécrire.

Fonction d'aide, à définir une fois par session PowerShell :
```powershell
function T($nom, $bloc) { try { $r = & $bloc 2>&1 | Select-Object -First 1; Write-Host ("{0,-30} {1}" -f $nom, $r) } catch { Write-Host ("{0,-30} MANQUANT" -f $nom) } }
```

## 1. Prérequis et outils Luau

```powershell
T 'Node (>= 22)' { node -v }
T 'Python (>= 3.10)' { python --version }
T 'uv' { uv --version }
T 'git' { git --version }
T 'Rokit' { rokit --version }
T 'StyLua (rokit.toml : 2.6.0)' { stylua --version }
T 'Selene (rokit.toml : 0.32.0)' { selene --version }
$b = "${env:ProgramFiles(x86)}\Steam\steamapps\common\Blender\blender.exe"
T 'Blender (4.x ou 5.x)' { if (Test-Path $b) { & $b --version | Select-Object -First 1 } else { 'pas au chemin Steam par defaut : voir /installer-anim-vfx 1' } }
```
Compare les versions de StyLua et de Selene avec `rokit.toml` : un écart se corrige par `rokit install`.

## 2. Serveurs MCP (connexion, puis vrai appel)

```powershell
claude mcp list
```
Attendus : `Roblox_Studio`, `blender` et `animation-mcp` en « Connected ». Contrôles supplémentaires :
- `roblox-vfx-lab` ne doit pas apparaître. Sa revue (`docs/recherche/revue-outils-anim-vfx.json`) le déconseille tant que son code n'a pas été relu.
- La commande du serveur `blender` doit pointer vers le MCP officiel Blender Lab (dossier `C:\blender_mcp\mcp` d'après `docs/INSTALLATION.md`). Si elle mentionne `ahujasid`, `mcp-for-blender` ou `blender-mcp` lancé par `uvx`, c'est le serveur communautaire déconseillé.
- Aucun serveur ne doit être lancé par un `npx -y` sans version.

Puis fais un appel en lecture à chacun :
- **Studio** : `list_roblox_studios` (retiens le `studio_id`), puis `get_studio_state`.
- **Blender** : l'outil qui exécute du Python (nom réel à lire dans `/mcp`, par exemple `execute_blender_code`), avec `import bpy; print(bpy.app.version_string)`.
- **animation-mcp** : un outil en lecture, `list_pose_library` ou `list_styles_and_timing`.

Un serveur « Connected » dont l'appel échoue est noté KO, avec le message d'erreur exact.

## 3. Studio et jeu ouvert

Avec le `studio_id` obtenu plus haut, et les extraits de `verifier-setup` :
- **Script Sync** : `InstanceFileSyncService:GetStatus` sur ServerScriptService, ReplicatedStorage et StarterPlayer.StarterPlayerScripts.
- **Kits** : liste ce qui est présent sous `ReplicatedStorage.Kit` (UI, VFX, Animation, Modele3D), puis fais `require(module:Clone())` dans un `pcall` sur chacun.
- **Jeu** : déduis le jeu du dossier lié, ou demande-le si plusieurs sont possibles, et lis son `NOTES.md` (règle « Contexte d'un jeu » de `CLAUDE.md`).
- **Playtest de contrôle** : `start_stop_play`, attends environ 5 s, `get_console_output`, puis arrête le playtest. Compte les erreurs et les warnings, et cite les 5 premières erreurs. Une capture `screen_capture` sert de témoin visuel.

## 4. Chaîne animations + VFX

Versions de référence : `tools/README.md` et `docs/recherche/revue-outils-anim-vfx.json`.
```powershell
T 'animation-mcp commit (f6b9919)' { git -C tools\animation-mcp rev-parse --short HEAD }
T 'animation-mcp mcp (1.x)' { & tools\animation-mcp\.venv\Scripts\python.exe -c "import importlib.metadata as m; print('mcp', m.version('mcp'))" }
T 'animation-mcp import serveur' { & tools\animation-mcp\.venv\Scripts\python.exe -c "import animation_mcp.server; print('import OK')" }
T 'Skill animate-roblox-characters' { Test-Path .claude\skills\animate-roblox-characters\SKILL.md }
T 'Pillow (12.3.0)' { & tools\anim-gif\Scripts\python.exe -c "import PIL; print('Pillow', PIL.__version__)" }
T 'keyframe-uploader (0.1.0)' { & tools\keyframe-uploader\.venv\Scripts\python.exe -c "import importlib.metadata as m; print('keyframe-uploader', m.version('keyframe-uploader'))" }
T 'rpx.exe' { Test-Path tools\keyframe-uploader\.venv\Scripts\rpx.exe }
Get-ChildItem "$env:LOCALAPPDATA\Roblox\Plugins" -ErrorAction SilentlyContinue | Select-Object Name, LastWriteTime
```
- **Plugins** : cherche un fichier dont le nom contient `AnimMCP` et un autre qui contient `KeyframeUploader`. Avec « Save as Local Plugin », ils peuvent porter un autre nom : signale ce que tu trouves. Les permissions (HTTP `127.0.0.1`, Script Injection) ne se lisent pas d'ici : demande à l'utilisateur de les confirmer dans Plugins › Manage Plugins.
- **Écarts** : un commit, une version de `mcp` en 2.x ou une version non épinglée est un KO, avec l'étape de `/installer-anim-vfx` qui corrige.

## 5. Projet : skills, hook, qualité du code

- **Skills** : avec Glob et Read, liste `.claude/skills/*/SKILL.md`. Pour chacun, vérifie que l'en-tête contient `name` et `description`, que la description fait au plus 1 024 caractères, et que le nom correspond au dossier. Signale aussi un dossier de skill sans `SKILL.md` ; le panneau `roblox-dev-panel` est un plugin et n'en a pas besoin.
- **Configs** : `.mcp.json` doit être un JSON valide qui déclare `Roblox_Studio`. Le hook `.claude/hooks/luau-qualite.sh` doit exister et être référencé dans `.claude/settings.json`.
- **Hook** : vérifie que Git Bash est disponible (`bash --version`), car le hook en dépend. Le hook ne se teste qu'en éditant un fichier : ne le fais pas, la vérification est en lecture seule.
- **Qualité des kits** :
```powershell
stylua --check kit *> $null; Write-Host "StyLua --check kit : code $LASTEXITCODE (0 = formaté)"
selene kit --display-style quiet 2>&1 | Select-Object -Last 4
```
  Rapporte le nombre d'erreurs et de warnings de Selene, sans corriger.
- **App de bureau** (information) : cherche `Roblox Dev Panel.exe` sous `"$env:LOCALAPPDATA\Programs"`.
- **Graphify** (information) : Python présent, et pour chaque jeu, si `jeux\<Jeu>\graphify-out\graph.html` existe.

## 6. Sécurité

```powershell
T 'Cle Open Cloud en registre' { [bool][Environment]::GetEnvironmentVariable('ROBLOX_OPEN_CLOUD_KEY', 'User') }
python -I -c "import json,os;d=json.load(open(os.path.expanduser('~/.claude.json'),encoding='utf-8'));s=set();[s.update((n,k) for k in (c.get('env') or {})) for n,c in (d.get('mcpServers') or {}).items()];[s.update((n,k) for k in (c.get('env') or {})) for p in (d.get('projects') or {}).values() for n,c in (p.get('mcpServers') or {}).items()];print(sorted(s))"
git grep -nIlE 'discord(app)?\.com/api/webhooks|ROBLOSECURITY|ROBLOX_OPEN_CLOUD_KEY\s*=\s*\S{20,}' -- . ':!docs/recherche'
```
- La clé en registre doit valoir `False`. Si c'est `True`, propose de l'effacer avec `[Environment]::SetEnvironmentVariable('ROBLOX_OPEN_CLOUD_KEY', $null, 'User')`, puis de recréer la clé sur le Creator Hub si elle a pu fuiter.
- Variables d'environnement des serveurs MCP : la commande n'affiche que des noms. Un nom qui contient `KEY`, `TOKEN`, `SECRET`, `PASS` ou `COOKIE` est une alerte, car sa valeur est en clair dans `~/.claude.json`. `ANIMMCP_ENGINE` et `ANIMMCP_BLENDER_PATH` sont normales.
- `git grep` ne doit rien lister. S'il trouve un fichier, donne seulement son chemin, jamais son contenu.

## 7. Jeux et git

```powershell
git status --short
git log --oneline "@{u}..HEAD"
Get-ChildItem jeux -Directory | ForEach-Object { $n = $_.Name; [pscustomobject]@{ Jeu = $n; Notes = (Test-Path "jeux\$n\NOTES.md"); Place = (Test-Path "jeux\$n\$n.rbxlx"); MoPlace = if (Test-Path "jeux\$n\$n.rbxlx") { [math]::Round((Get-Item "jeux\$n\$n.rbxlx").Length / 1MB, 1) } else { $null } } } | Format-Table
```
- Pour chaque jeu, vérifie que `NOTES.md` ne contient plus `Import : en cours`.
- Une place de plus de 50 Mo déclenche un avertissement de GitHub, et une de plus de 100 Mo ne peut pas être poussée : signale-le.
- Signale le travail non commité et les commits non poussés. Propose de les sauvegarder, sans le faire.

## 8. Bilan

Un tableau **Domaine | Élément | État (OK / KO / à confirmer) | Action**, du plus bloquant au moins bloquant, puis :
- les actions que Claude peut faire après accord, avec la commande ou l'étape exacte (par exemple « `/installer-anim-vfx 5` pour keyframe-uploader ») ;
- les actions manuelles : permissions des plugins, menus Studio, `rpx setup`, redémarrages ;
- une phrase de synthèse : prêt / prêt sauf X / bloqué par Y.
