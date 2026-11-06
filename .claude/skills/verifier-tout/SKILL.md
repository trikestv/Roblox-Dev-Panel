---
name: verifier-tout
description: Vérifie tout le panel sur le PC Windows et rend un bilan OK/KO avec l'action à faire - prérequis, outils Luau, serveurs MCP (Roblox_Studio, blender, animation-mcp) testés par un vrai appel, Script Sync et kits dans la place ouverte, playtest, chaîne animations + VFX (versions épinglées dans tools/, plugins Studio), skills et hook du projet, qualité du code des kits, sécurité (aucune clé en clair), état git des jeux. Lecture seule, ne répare rien sans accord. À utiliser quand l'utilisateur demande de tout vérifier, si tout est installé ou si tout marche, après une installation ou une mise à jour, ou quand quelque chose ne marche plus.
argument-hint: "[domaine : prerequis | mcp | studio | anim | projet | securite | jeux]"
---

# Vérifier tout le panel

Fais tous les contrôles (ou seulement le domaine de `$ARGUMENTS` : prerequis = 1, mcp = 2, studio = 3, anim = 4, projet = 5, securite = 6, jeux = 7), puis rends **un seul bilan** (8).

## Règles

- **Lecture seule.** Ne crée, ne modifie, n'installe et ne supprime rien (ni fichier, ni instance dans la place, ni config, ni `git fetch`). Une seule exception : arrêter un playtest que tu as toi-même lancé.
- **Aucun secret affiché.** Pour une clé ou un jeton, n'indique que sa présence (`True`/`False`), jamais sa valeur. Ne lis pas `~/.claude.json` ni `settings*.json` avec Read et ne lance pas `claude mcp get` (il affiche les valeurs des variables) : utilise la commande de la section 6, qui n'affiche que des noms.
- Commandes pour l'outil PowerShell (Windows PowerShell 5.1), depuis la racine du panel : pas de `&&`, pas de `??`. L'état du shell ne persiste pas d'un appel à l'autre : garde la définition de la fonction d'aide `T` en tête de chaque bloc (une sortie « n'est pas reconnu » ou `MANQUANT` = outil absent). Si la session n'a que l'outil Bash (Git Bash), passe chaque bloc par `powershell.exe -NoProfile -Command - <<'PS'` … `PS`, avec une ligne vide après chaque instruction sur plusieurs lignes.
- Si une vérification échoue, note-la et continue. Un outil optionnel absent (animation-mcp, keyframe-uploader…) est « non installé », pas KO. Le bilan final dit ce qui manque.
- Pour Studio, reprends seulement les extraits **en lecture** de `verifier-setup` : § 5 (étapes 1 à 4) et § 7 (Blender). Pas son § 3 (test du hook) ni son § 6 (aller-retour Script Sync) : ils écrivent des fichiers.

## 1. Prérequis et outils Luau

```powershell
function T($nom, $bloc) { try { $r = & $bloc 2>&1 | Select-Object -First 1 } catch { $r = 'MANQUANT' }; if ($null -eq $r) { $r = '(aucune sortie)' }; Write-Host ('{0,-36} {1}' -f $nom, $r) }
T 'Claude Code' { claude --version }
T 'Node (>= 22, information)' { node -v }
T 'Python (>= 3.10)' { python --version }
T 'uv' { uv --version }
T 'git' { git --version }
T 'Git Bash' { if (Test-Path "$env:ProgramFiles\Git\bin\bash.exe") { & "$env:ProgramFiles\Git\bin\bash.exe" --version } else { "absent du chemin par defaut ; bash du PATH : $((Get-Command bash -ErrorAction SilentlyContinue).Source)" } }
T 'Rokit' { rokit --version }
T 'StyLua (rokit.toml : 2.6.0)' { stylua --version }
T 'Selene (rokit.toml : 0.32.0)' { selene --version }
T 'mcp.bat de Studio' { Test-Path "$env:LOCALAPPDATA\Roblox\mcp.bat" }
$b = "${env:ProgramFiles(x86)}\Steam\steamapps\common\Blender\blender.exe"
T 'Blender (5.2 LTS attendu)' { if (Test-Path $b) { & $b --version | Select-Object -First 1 } else { 'pas au chemin Steam par defaut : recherche complete dans /installer-anim-vfx 1' } }
```
- Python qui renvoie « Python was not found » ou ouvre le Microsoft Store : c'est l'alias d'exécution Windows, Python est absent (refais les commandes Python avec `py -3`).
- `bash` du PATH sous `C:\Windows\System32` : c'est WSL, pas Git Bash.
- Compare StyLua et Selene avec `rokit.toml` ; un écart se corrige, après accord, par `rokit install --no-trust-check` (voir `verifier-setup` § 8). Blender autre que 5.2 : Attention (branche LTS de Steam, `docs/INSTALLATION.md` § 1.4).

## 2. Serveurs MCP (connexion, puis vrai appel)

```powershell
claude mcp list 2>&1 | ForEach-Object { "$_" -replace '(?i)((api[-_]?key|token|secret|passw\w*|cookie|authorization)[=: ]+(bearer )?)\S+', '$1***' -replace '\?\S+', '?***' }
```
Attendus : `Roblox_Studio` et `blender` en « Connected », `animation-mcp` aussi s'il est installé (les symboles ✓/✗ peuvent s'afficher mal sous PowerShell 5.1 : lis le mot). Contrôles supplémentaires :
- Un seul serveur Studio : un doublon créé par Quick connect ou un ancien `studio-rust-mcp-server` est une Attention (`verifier-setup` § 4).
- `roblox-vfx-lab` ne doit pas apparaître. Sa revue (`docs/recherche/revue-outils-anim-vfx.json`) le déconseille : code introuvable, jamais relu.
- `blender` doit être le MCP officiel Blender Lab : `uv --directory C:\blender_mcp\mcp run blender-mcp` (`docs/INSTALLATION.md` § 5.4). `uvx blender-mcp`, `mcp-for-blender` ou `ahujasid` désignent le serveur communautaire déconseillé.
- Aucun serveur ne doit être lancé par un `npx -y` sans version.
- Ne recopie dans le bilan aucun argument masqué par `***`.

Puis fais un appel en lecture à chacun :
- **Studio** : `list_roblox_studios` (retiens le `studio_id`), puis `get_studio_state`.
- **Blender** : `execute_blender_code` (nom réel à lire dans `/mcp`) avec `import bpy; print(bpy.app.version_string)`, puis l'extrait détaillé de `verifier-setup` § 7.2.
- **animation-mcp** : un outil de liste, `list_pose_library` ou `list_styles_and_timing`. Aucun outil qui crée une session ou exporte.

Un serveur « Connected » dont l'appel échoue est noté KO, avec le message d'erreur exact.

## 3. Studio et jeu ouvert

Avec le `studio_id` obtenu plus haut :
- **État** : `get_studio_state` doit être en Edit. Si un playtest tourne déjà, il est à l'utilisateur : ne l'arrête pas, demande-lui de le faire, et saute le playtest de contrôle.
- **Script Sync, compte, kits présents** : l'extrait `execute_luau` (Edit) de `verifier-setup` § 5 étape 4, avec sa grille de lecture (`SyncedAsRoot` attendu pour ServerScriptService, ReplicatedStorage, StarterPlayerScripts).
- **Kits chargeables** : `execute_luau` (Edit). Une copie hors du DataModel évite le module en cache ; elle est détruite aussitôt :
```lua
local kit = game:GetService("ReplicatedStorage"):FindFirstChild("Kit")
if kit == nil then
	return "ReplicatedStorage.Kit absent"
end
local lignes: { string } = {}
for _, m in kit:GetChildren() do
	if m:IsA("ModuleScript") then
		local copie = m:Clone()
		if copie == nil then
			table.insert(lignes, `{m.Name} : non clonable (Archivable = false)`)
			continue
		end
		local ok, err = pcall(require, copie)
		copie:Destroy()
		table.insert(lignes, `{m.Name} : {if ok then "OK" else tostring(err)}`)
	else
		table.insert(lignes, `{m.Name} : {m.ClassName}, pas un module`)
	end
end
return table.concat(lignes, "\n")
```
- **Jeu** : le dossier de `jeux/` dont le nom correspond à la place ouverte (sinon demande), et lis son `NOTES.md` (règle « Contexte d'un jeu » de `CLAUDE.md`).
- **Playtest de contrôle** : avant, cherche (Grep) `DataStoreService`, `MemoryStoreService`, `MessagingService` ou `MarketplaceService` dans `jeux/<Jeu>/` et sa place `.rbxlx`. S'il y en a, demande l'accord : avec l'accès aux API activé dans Studio, un playtest écrit dans les vraies données. Puis `start_stop_play` (démarrer), `get_console_output` après quelques secondes, `screen_capture` comme témoin, `start_stop_play` (arrêter) et `get_studio_state` doit revenir en Edit. Compte les erreurs et les warnings, cite les 5 premières erreurs.

## 4. Chaîne animations + VFX

Versions de référence : `tools/README.md` et `docs/recherche/revue-outils-anim-vfx.json`.
```powershell
function T($nom, $bloc) { try { $r = & $bloc 2>&1 | Select-Object -First 1 } catch { $r = 'MANQUANT' }; if ($null -eq $r) { $r = '(aucune sortie)' }; Write-Host ('{0,-36} {1}' -f $nom, $r) }
T 'animation-mcp commit (f6b99194df11...)' { git -C tools\animation-mcp rev-parse HEAD }
T 'animation-mcp pyproject mcp<2' { Select-String -Path tools\animation-mcp\pyproject.toml -Pattern 'mcp>=1.2.0,<2' -SimpleMatch -Quiet }
T 'animation-mcp uv.lock' { Test-Path tools\animation-mcp\uv.lock }
T 'animation-mcp mcp (1.x)' { & tools\animation-mcp\.venv\Scripts\python.exe -I -c "import importlib.metadata as m; print('mcp', m.version('mcp'))" }
T 'animation-mcp import serveur' { & tools\animation-mcp\.venv\Scripts\python.exe -I -c "import animation_mcp.server; print('import OK')" }
T 'animate-roblox-characters (760ec0bf...)' { git -C tools\animate-roblox-characters rev-parse HEAD }
T 'Skill animate-roblox-characters' { Test-Path .claude\skills\animate-roblox-characters\SKILL.md }
T 'Pillow (12.3.0)' { & tools\anim-gif\Scripts\python.exe -I -c "import PIL; print('Pillow', PIL.__version__)" }
T 'keyframe-uploader (0.1.0)' { & tools\keyframe-uploader\.venv\Scripts\python.exe -I -c "import importlib.metadata as m; print('keyframe-uploader', m.version('keyframe-uploader'))" }
T 'keyframe-uploader src (05f16f23...)' { git -C tools\keyframe-uploader\src rev-parse HEAD }
T 'rpx.exe' { Test-Path tools\keyframe-uploader\.venv\Scripts\rpx.exe }
Get-ChildItem "$env:LOCALAPPDATA\Roblox\Plugins" -ErrorAction SilentlyContinue | Select-Object Name, LastWriteTime
```
- Attendus : `f6b99194df1155590c9f34d134e0073db4553935`, `760ec0bf91b1e6e88f90287e3da582143799af59`, `05f16f23c8f0f349ade057a0d5afa8718d856da8`.
- **Plugins** : noms attendus `AnimMCPImporter.lua` et `KeyframeUploader.lua`. Avec « Save as Local Plugin », ils peuvent porter un autre nom (`.rbxmx`) : signale ce que tu trouves. Ce qui ne se lit pas d'ici, à faire confirmer par l'utilisateur dans Plugins › Manage Plugins : les permissions (HTTP `127.0.0.1`, Script Injection) et le plugin Creator Store « Blender Animations (ultimate edition) » requis par le chemin R15 d'animate-roblox-characters.
- **Écarts** : un autre commit, `mcp` en 2.x ou une version non épinglée est un KO, avec l'étape qui corrige : `/installer-anim-vfx 3` (skill, Pillow), `4` (animation-mcp, plugin AnimMCPImporter), `5` (keyframe-uploader).

## 5. Projet : skills, hook, qualité du code

- **Skills** : avec Glob et Read, liste `.claude/skills/*/SKILL.md`. Pour chacun : en-tête avec `name` et `description`, nom en minuscules, chiffres et tirets (64 caractères au plus) identique au dossier, description de 1 024 caractères au plus. Signale un dossier de skill sans `SKILL.md`, sauf `roblox-dev-panel`, qui est un plugin (dossier `.claude-plugin`).
- **Configs, hook, qualité des kits** :
```powershell
function T($nom, $bloc) { try { $r = & $bloc 2>&1 | Select-Object -First 1 } catch { $r = 'MANQUANT' }; if ($null -eq $r) { $r = '(aucune sortie)' }; Write-Host ('{0,-36} {1}' -f $nom, $r) }
T '.mcp.json valide, Roblox_Studio' { [bool]((Get-Content .mcp.json -Raw | ConvertFrom-Json).mcpServers.Roblox_Studio) }
T 'Hook luau-qualite.sh present' { Test-Path .claude\hooks\luau-qualite.sh }
T 'Hook reference dans settings.json' { (Get-Content .claude\settings.json -Raw) -match 'luau-qualite\.sh' }
if (Get-Command stylua -ErrorAction SilentlyContinue) { stylua --check kit *> $null; Write-Host "StyLua --check kit : code $LASTEXITCODE (0 = formate, 1 = a formater)" } else { Write-Host 'StyLua MANQUANT' }
if (Get-Command selene -ErrorAction SilentlyContinue) { selene --display-style quiet kit 2>&1 | Select-Object -Last 4 } else { Write-Host 'Selene MANQUANT' }
```
  Selene finit par `Results:` puis le nombre d'erreurs, de warnings et d'erreurs d'analyse : rapporte-les, sans corriger. Erreur sur la bibliothèque standard Roblox : `verifier-setup` § 3. Le hook lui-même ne se teste qu'en éditant un fichier : ne le fais pas.
- **App de bureau** (information) : `Get-ChildItem "$env:LOCALAPPDATA\Programs" -Recurse -Depth 2 -Filter 'Roblox Dev Panel.exe' -ErrorAction SilentlyContinue | Select-Object FullName`. Absente : peut-être la version portable, ou non installée.
- **Graphify** (information) : `python -I -c "import importlib.metadata as m; print(m.version('graphifyy'))"`, et pour chaque jeu, si `jeux\<Jeu>\graphify-out\graph.html` existe.
- **Roadmap** : `python scripts/roadmap.py valider --tous` (une roadmap invalide est un KO, avec le message de la CLI), puis le chrono :
```powershell
function T($nom, $bloc) { try { $r = & $bloc 2>&1 | Select-Object -First 1 } catch { $r = 'MANQUANT' }; if ($null -eq $r) { $r = '(aucune sortie)' }; Write-Host ('{0,-36} {1}' -f $nom, $r) }
T 'Hooks du chrono dans settings.json' { (Get-Content .claude\settings.json -Raw) -match 'roadmap-chrono\.sh' }
T 'Python 3.10+ (python)' { python -c "import sys; print(sys.version_info >= (3, 10))" }
T 'Python 3.10+ (py -3)' { py -3 -c "import sys; print(sys.version_info >= (3, 10))" }
```
  Le hook prend le premier Python 3.10+ parmi `python3`, `python` et `py -3`. Aucun `True` : le chrono se tait et le temps réel des étapes n'est pas mesuré (KO, installer Python 3.10+). En information, l'étape active : `python scripts/roadmap.py etat <Jeu>` pour chaque jeu qui a un `ROADMAP.json`.

## 6. Sécurité

```powershell
function T($nom, $bloc) { try { $r = & $bloc 2>&1 | Select-Object -First 1 } catch { $r = 'MANQUANT' }; if ($null -eq $r) { $r = '(aucune sortie)' }; Write-Host ('{0,-36} {1}' -f $nom, $r) }
T 'Cle Open Cloud User/Machine/session' { '{0}/{1}/{2}' -f ([bool][Environment]::GetEnvironmentVariable('ROBLOX_OPEN_CLOUD_KEY', 'User')), ([bool][Environment]::GetEnvironmentVariable('ROBLOX_OPEN_CLOUD_KEY', 'Machine')), ([bool]$env:ROBLOX_OPEN_CLOUD_KEY) }
@'
import json, os, re
def lire(p):
    try:
        with open(os.path.expanduser(p), encoding='utf-8') as f:
            return json.load(f)
    except FileNotFoundError:
        return None
    except Exception as e:
        print(p, ': illisible', type(e).__name__)
        return None
susp = re.compile(r'api[-_]?key|token|secret|passw|cookie|roblosecurity|bearer', re.I)
d = lire('~/.claude.json') or {}
blocs = [('user', d.get('mcpServers'))]
blocs += [('local ' + p, v.get('mcpServers')) for p, v in (d.get('projects') or {}).items()]
blocs.append(('projet .mcp.json', (lire('.mcp.json') or {}).get('mcpServers')))
for portee, serveurs in blocs:
    for nom, c in (serveurs or {}).items():
        ligne = ' '.join([str(c.get('command') or c.get('url') or '')] + [str(a) for a in c.get('args') or []])
        print(portee, '|', nom, '| env:', sorted(c.get('env') or {}), '| headers:', sorted(c.get('headers') or {}), '| valeur suspecte dans commande/url:', bool(susp.search(ligne)))
for p in ('~/.claude/settings.json', '.claude/settings.json', '.claude/settings.local.json'):
    s = lire(p) or {}
    print(p, '| env:', sorted(s.get('env') or {}))
'@ | python -I -
git grep --untracked -IlE 'discord(app)?\.com/api/webhooks/[0-9]+/[A-Za-z0-9_-]{20,}|WARNING:-DO-NOT-SHARE-TH[I]S|ROBLOX_OPEN_CLOUD_KEY[[:space:]]*[=:][[:space:]]*.?[A-Za-z0-9+/_-]{40,}' -- .
```
- Clé Open Cloud : `False/False/False` attendu. Un `True` est une alerte : la clé est héritée par Claude et les MCP. Propose à l'utilisateur de l'effacer lui-même (`[Environment]::SetEnvironmentVariable('ROBLOX_OPEN_CLOUD_KEY', $null, 'User')`, ou fermer le terminal pour la session), puis de la révoquer et la recréer sur le Creator Hub si elle a pu fuiter.
- Script Python : il n'affiche que des portées, des noms de serveurs, de variables et d'en-têtes. Un nom qui contient `KEY`, `TOKEN`, `SECRET`, `PASS` ou `COOKIE`, un en-tête `Authorization` ou `valeur suspecte … True` est une alerte : la valeur est en clair dans `~/.claude.json` ou un `settings.json`. `ANIMMCP_ENGINE` et `ANIMMCP_BLENDER_PATH` sont normales. Si `python` est l'alias du Store, remplace-le par `py -3`.
- `git grep` (fichiers suivis et non suivis hors `.gitignore`) ne doit rien lister. S'il trouve un fichier, donne seulement son chemin, jamais son contenu.

## 7. Jeux et git

```powershell
git status --short
git log --oneline "@{u}..HEAD"
Get-ChildItem jeux -Directory -ErrorAction SilentlyContinue | ForEach-Object {
  $n = $_.Name; $notes = "jeux\$n\NOTES.md"
  $place = Get-Item "jeux\$n\$n.rbxlx", "jeux\$n\$n.rbxl" -ErrorAction SilentlyContinue | Select-Object -First 1
  [pscustomobject]@{ Jeu = $n; Notes = (Test-Path $notes); ImportEnCours = [bool](Select-String -Path $notes -Pattern 'Import : en cours' -SimpleMatch -Quiet -ErrorAction SilentlyContinue); Place = $place.Name; Mo = if ($place) { [math]::Round($place.Length / 1MB, 1) } else { $null } }
} | Format-Table -AutoSize
```
- `@{u}..HEAD` compare avec le dernier état connu du dépôt distant (pas de `git fetch`) ; « no upstream » = branche jamais poussée.
- Aucun jeu listé : `jeux/` vide, rien à vérifier. `Notes` à `False` ou `ImportEnCours` à `True` : `/importer-jeu` ou `/nouveau-jeu` à terminer. Une place `.rbxl` seule (binaire) : à réenregistrer en `.rbxlx`.
- Une place de plus de 50 Mo déclenche un avertissement de GitHub, et une de plus de 100 Mo ne peut pas être poussée : signale-le.
- Signale le travail non commité et les commits non poussés. Propose de les sauvegarder, sans le faire.

## 8. Bilan

Un tableau **Domaine | Élément | État (OK / KO / non installé / à confirmer) | Action**, du plus bloquant au moins bloquant, puis :
- les actions que Claude peut faire après accord, avec la commande ou l'étape exacte (par exemple « `/installer-anim-vfx 5` pour keyframe-uploader ») ;
- les actions manuelles : permissions des plugins, menus Studio, `rpx setup`, redémarrages ;
- une phrase de synthèse : prêt / prêt sauf X / bloqué par Y.
