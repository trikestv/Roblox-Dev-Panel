---
name: installer-anim-vfx
description: Installe, vérifie et teste sur le PC Windows la chaîne animations + VFX du panel (prérequis, animation-mcp et son plugin Studio, skill animate-roblox-characters, keyframe-uploader, flipbooks Blender) en suivant les règles de l'utilisateur - résumé avant tout script tiers, accord avant toute config globale ou binaire, aucune clé dans un fichier, tout dans tools/ - puis test réel (impact VFX 4 couches et attaque R15 d'1 s vérifiés par screen_capture) et mise à jour Graphify. À utiliser quand l'utilisateur veut installer, réparer, mettre à jour ou tester ses outils d'animation et de VFX.
argument-hint: "[etape 1-8]"
---

# Installer la chaîne animations + VFX

Fais les étapes dans l'ordre (ou seulement celle de `$ARGUMENTS`). À chaque étape : annonce ce que tu vas lancer, montre le résultat, et tiens à jour un tableau **Installé / Échoué / À faire à la main** que tu rends à la fin.

## Règles (non négociables)

- **Revue d'abord.** La revue complète de chaque outil (code et scripts d'installation, relus sans exécution, avec sources) est dans `docs/recherche/revue-outils-anim-vfx.json`. Avant d'installer un outil, résume à l'utilisateur ce que dit la revue (ce qu'il fait, ce qu'il modifie, ses alertes). Si la version ou le commit diffère de celui épinglé ici, relis le nouveau code avant tout et signale-le.
- **Accord explicite** avant : toute écriture dans une config globale (`~/.claude.json` via `claude mcp add --scope user`, PATH, registre, `%LOCALAPPDATA%\Roblox\Plugins`), tout téléchargement de binaires (wheels, zip, exe), toute exception aux règles de `CLAUDE.md`.
- **Jamais** : `irm | iex`, `npx -y` non épinglé, `pip install` dans le Python global, une clé API dans un fichier ou dans `claude mcp add -e`, une clé demandée dans le chat. Tu ne lances jamais `rpx setup` et ne lis jamais `ROBLOX_OPEN_CLOUD_KEY`.
- Tout l'externe va dans `tools/` (ignoré par git, sauf `tools/README.md`).
- Commandes en PowerShell, depuis la racine du panel (`$Panel = (Resolve-Path .).Path`).

## 1. Prérequis (lecture seule)

```powershell
node -v; python --version; py -3 --version; uv --version; git --version
claude mcp list
Get-CimInstance Win32_VideoController | Select-Object Name, DriverVersion
dxdiag /t "$env:TEMP\dxdiag.txt"; Start-Sleep 8; Select-String -Path "$env:TEMP\dxdiag.txt" -Pattern 'Card name|DDI Version|Feature Levels'
```

Blender : cherche `blender.exe`, dans l'ordre :
```powershell
$c = @("${env:ProgramFiles(x86)}\Steam\steamapps\common\Blender\blender.exe") + (Get-ChildItem "$env:ProgramFiles\Blender Foundation\*\blender.exe" -ErrorAction SilentlyContinue).FullName
$lib = "${env:ProgramFiles(x86)}\Steam\steamapps\libraryfolders.vdf"
if (Test-Path $lib) { Select-String $lib -Pattern '"path"\s+"([^"]+)"' | ForEach-Object { $c += ($_.Matches[0].Groups[1].Value -replace '\\\\','\') + '\steamapps\common\Blender\blender.exe' } }
$c += (where.exe blender 2>$null)
$Blender = $c | Where-Object { $_ -and (Test-Path $_) } | Select-Object -First 1; $Blender; & $Blender --version | Select-Object -First 1
```

Attendu : Node ≥ 22, Python ≥ 3.10, uv, git, Blender 4.x ou 5.x, `DDI Version: 12` (ou plus) et des `Feature Levels` en `12_x`, et `Roblox_Studio` connecté (Studio ouvert, MCP activé). Rends un tableau Élément | Version trouvée | OK/manquant. Pour ce qui manque, propose la commande sans la lancer (`winget install OpenJS.NodeJS.LTS`, `Python.Python.3.13`, `astral-sh.uv`, `Git.Git`) et attends l'accord. Garde `$Blender` pour les étapes 3, 4 et 7.

## 2. VFX : roblox-vfx-lab — **ne pas installer en l'état**

La revue (2026-11-03) n'a trouvé ni le dépôt `NevelStudios/roblox-vfx-lab`, ni de paquet npm : rien à relire. La commande prévue (`npx -y github:…`) exécuterait sans confirmation le code de quiconque détient ce nom, à chaque lancement. Vérifie s'il est réapparu, sans fenêtre d'identifiants :
```powershell
$env:GIT_TERMINAL_PROMPT = '0'; $env:GCM_INTERACTIVE = 'never'; git ls-remote https://github.com/NevelStudios/roblox-vfx-lab.git HEAD
```
- Échec : note « roblox-vfx-lab indisponible » et passe. Les flipbooks se font dans Blender (étape 7) et `vfx_guide` ne peut pas être appelé.
- Succès : clone dans `tools\roblox-vfx-lab` sans rien exécuter, relis tout (`package.json`, scripts `preinstall`/`install`/`postinstall`/`prepare`, `bin`, dépendances, serveur HTTP local et son adresse d'écoute), résume, puis seulement avec accord : `git checkout <commit>`, `npm ci --ignore-scripts --prefix tools\roblox-vfx-lab`, `claude mcp add roblox-vfx-lab --scope local -- node "<chemin>\tools\roblox-vfx-lab\<bin>"`, puis appelle `vfx_guide`.

## 3. Skill animate-roblox-characters (scope projet)

Résume d'abord la revue. Points à faire valider :
- Le chemin R15 du skill exige le plugin Creator Store « Blender Animations (ultimate edition) » (asset 16708835782, code non relu). C'est une exception à la règle « pas d'outil sans MCP ».
- L'add-on Cautioned fourni (zip GPL) ouvre un serveur de synchro local `127.0.0.1:31337` en CORS `*` : ne navigue pas sur le web pendant un transfert, et arrête le serveur ensuite.
- Le skill recommande `ahujasid/blender-mcp` : **ne pas l'installer**, garder le MCP Blender Lab.
- Pillow est un wheel binaire, à installer dans un venv de `tools\` et non en global.

Méthode recommandée, sans `npx` (pas de télémétrie, pas de `.agents/`). À lancer après accord :
```powershell
git clone --depth 1 --branch v1.0.0 https://github.com/dillydog580/animate-roblox-characters.git tools\animate-roblox-characters
git -C tools\animate-roblox-characters rev-parse HEAD   # attendu 760ec0bf91b1e6e88f90287e3da582143799af59
(Get-FileHash tools\animate-roblox-characters\animate-roblox-characters\assets\blender-addons\rbx_anims_v2.6.3.zip -Algorithm SHA256).Hash   # attendu 218B5E43E414FE3FA5D8A42CC5FD162B70E66F4CB82EFD73AC5006B63895769A
Copy-Item -Recurse tools\animate-roblox-characters\animate-roblox-characters .claude\skills\animate-roblox-characters
uv venv tools\anim-gif --python 3.12
uv pip install --python tools\anim-gif\Scripts\python.exe "Pillow==12.3.0"
```
Si l'utilisateur tient à la CLI : `$env:DISABLE_TELEMETRY='1'; $env:DO_NOT_TRACK='1'; npx -y skills@1.7.6 add "dillydog580/animate-roblox-characters#v1.0.0" -a claude-code` (choisir Project). Elle écrit aussi `skills-lock.json`.
Ajoute ensuite à `.gitignore` : `.claude/skills/animate-roblox-characters/assets/external/`, `*.blend1`, `*.rbxanim`.

## 4. animation-mcp (combat)

Résume la revue : projet jeune (2 commits), **sans licence**, aucun identifiant requis. Il lance un daemon Blender sur `127.0.0.1:<port>` et un serveur HTTP sur `127.0.0.1:8973`. Défaut bloquant : sans épinglage, `uv sync` installe `mcp` 2.x et le serveur ne démarre pas. L'installeur `irm | iex` du README est interdit (il modifie `~/.codex` et `~/.cursor`, télécharge sans épinglage et lance `Invoke-Expression`).
Accord requis pour : les wheels téléchargés par `uv sync` (dont pywin32), la modification locale du `pyproject.toml`, `--scope user` (config globale ; proposer `--scope local`) et le plugin.
```powershell
git clone https://github.com/ThatGuyTHD/animation-mcp.git tools\animation-mcp
git -C tools\animation-mcp checkout --detach f6b99194df1155590c9f34d134e0073db4553935
Push-Location tools\animation-mcp
uv add --no-sync "mcp>=1.2.0,<2"; uv tree --depth 1     # mcp doit être en 1.x
uv sync --locked
uv run --locked python scripts/doctor.py
uv run --locked python -c "import animation_mcp.server; print('import serveur OK')"
$Repo = (Resolve-Path .).Path
claude mcp add animation-mcp --scope user -e ANIMMCP_ENGINE=blender -e "ANIMMCP_BLENDER_PATH=$Blender" -- uv --directory "$Repo" run --frozen animation-mcp
claude mcp get animation-mcp
$env:ANIMMCP_BLENDER_PATH = $Blender
uv run --locked python scripts/smoke_test.py --blender
Pop-Location
```
`ANIMMCP_BLENDER_PATH` est obligatoire, car Blender Steam ou 5.2 n'est pas détecté. Ce n'est qu'un chemin, pas un secret. Après `claude mcp add`, il faut redémarrer Claude Code pour que les outils apparaissent.

Plugin Studio `AnimMCPImporter` : donne ces étapes à l'utilisateur, ne les fais qu'avec accord.
- **Méthode A** (fichier) : `Copy-Item tools\animation-mcp\roblox\AnimMCPImporter.luau "$env:LOCALAPPDATA\Roblox\Plugins\AnimMCPImporter.lua"`, puis redémarrer Studio. Onglet Plugins › **AnimMCP Importer** ; accepter les permissions HTTP `127.0.0.1` et Script Injection (ou Plugins › Manage Plugins).
- **Méthode B** (officielle) : coller le contenu dans un Script de ServerStorage, Plugins › **Save as Local Plugin**, puis supprimer ce Script de la place.
- Utilisation : `export_for_roblox(serve=true)`, puis **Import Animation** (`http://127.0.0.1:8973/latest/anim.json`). Si HTTP est refusé : Game Settings › Security › Allow HTTP Requests, à remettre sur OFF avant publication si le jeu n'en a pas besoin. Attention : l'import remplace sans confirmation une séquence du même nom, et Ctrl+Z ne l'annule pas.

## 5. keyframe-uploader (publication)

Résume la revue :
- Bibliothèque standard Python seulement ; le paquet correspond au dépôt.
- **`rpx setup` stocke la clé Open Cloud en clair dans le registre** (`HKCU\Environment\ROBLOX_OPEN_CLOUD_KEY`). Elle est alors héritée par tous les processus, Claude et les MCP compris.
- Le serveur local `127.0.0.1:34567` n'a aucune authentification : à lancer seulement le temps d'une publication.
- Si rojo manque, `rpx setup` fait `rokit add rojo-rbx/rojo --global`.
- Le plugin proposé vient du Creator Store, sans code vérifiable : préfère le fichier du dépôt.

Après accord :
```powershell
New-Item -ItemType Directory -Force tools\keyframe-uploader | Out-Null
uv venv tools\keyframe-uploader\.venv --python 3.12
Set-Content -Encoding ascii tools\keyframe-uploader\requirements.txt 'keyframe-uploader==0.1.0 --hash=sha256:0c4c3d211d29ab5ec501b3a2bb628f8829454becffe129bb0b249ef1298b895e'
uv pip install --python tools\keyframe-uploader\.venv\Scripts\python.exe --require-hashes --only-binary :all: -r tools\keyframe-uploader\requirements.txt
git clone https://github.com/thezoMx/keyframe_uploader tools\keyframe-uploader\src
git -C tools\keyframe-uploader\src checkout --detach 05f16f23c8f0f349ade057a0d5afa8718d856da8   # commit relu (revue du 2026-11-03)
```
**Ne lance pas `rpx setup`** : c'est l'utilisateur qui le fait. Conseille-lui de ne pas y saisir la clé (appuyer sur Entrée à l'étape 1) et de la fournir seulement dans son propre terminal, le temps de la session :
```powershell
$k = Read-Host 'Cle Open Cloud' -AsSecureString; $env:ROBLOX_OPEN_CLOUD_KEY = [Net.NetworkCredential]::new('', $k).Password; Remove-Variable k; & tools\keyframe-uploader\.venv\Scripts\rpx.exe
```
Ctrl+C dès la fin de la publication. Plugin local, après accord : `Copy-Item tools\keyframe-uploader\src\plugin\KeyframeUploaderPlugin.server.lua "$env:LOCALAPPDATA\Roblox\Plugins\KeyframeUploader.lua"`. Appelle toujours `rpx.exe` par son chemin complet : une autre commande `rpx` peut exister dans le PATH.

## 6. Règles de travail

Vérifie que `CLAUDE.md` contient la section « Animations & VFX » (déjà ajoutée au panel) et applique-la pour la suite.

## 7. Test réel (place ouverte dans Studio)

Avant tout : lis le `NOTES.md` du jeu, fais `list_roblox_studios`, choisis un point de test devant la caméra, et prends une `screen_capture` de référence.

**7.1 Impact de tour en 4 couches.** Module `ReplicatedStorage/VFX/ImpactTour.luau` (dans `jeux/<Jeu>/` si le jeu est synchronisé), bâti sur `Kit.VFX` (`VFX.Definir`), déclenché côté client.
1. **Anneau mesh** : tore aplati low-poly modélisé dans Blender (MCP Blender Lab, `kit/blender/modele`). Le mettre en jeu demande un import ou un upload : **accord requis**. Sinon, passe par le pipeline données `kit/Modele3D` (EditableMesh, côté client, sans upload). Animation : `Size` de 0,2 à 1,6 et `Transparency` de 0 à 1 en 0,35 s ; matériau `Neon` ou `ForceField`.
2. **Flash additif flipbook** : planche 4×4 rendue dans Blender (Eevee, fond transparent, éclat radial qui s'ouvre puis s'éteint), en PNG 1024. L'upload est **public, modéré et permanent : accord requis**. Côté jeu : ParticleEmitter avec `FlipbookLayout = Grid4x4`, `FlipbookMode = OneShot`, `LightEmission = 1`, `Lifetime` d'environ 0,25 s, émis une fois. Sans accord d'upload, utilise temporairement une texture intégrée confirmée par la recherche (`docs/recherche/vfx.json`) et signale que le flipbook reste à faire.
3. **Étincelles** : recette `Etincelles` du kit (`LightEmission` haut, `Drag`, gravité).
4. **Fumée en alpha** : recette `Fumee`, avec `LightEmission = 0`, `LightInfluence = 1`, une couleur sombre et une transparence qui monte.
Timing : anneau et flash à t=0, étincelles à t=0,02, fumée de 0,05 à 1,5 s. Vérifie par `execute_luau` (Client) pour déclencher, et `screen_capture` à 0,05 / 0,2 / 0,6 s avec la caméra sur le point d'impact. Corrige (lisibilité, contraste, taille) jusqu'à ce que chaque couche se voie, et montre les captures à l'utilisateur.

**7.2 Attaque R15 d'1 s** avec animation-mcp :
- `create_rig_session` (profil R15, ou profil exporté par le plugin pour un avatar personnalisé) ;
- `compose_move` sur 1,0 s : anticipation de 0 à 0,3, contact à 0,45, récupération jusqu'à 1,0 ;
- boucle critique/réparation de l'outil jusqu'à ce qu'il ne signale plus rien ;
- `lock_feet` et `add_markers` (`Hit` à 0,45) ;
- aperçu GIF ;
- `export_for_roblox(serve=true)`, puis Import Animation dans Studio.

Joue ensuite la séquence sur un rig de test avec `Kit.Animation` (ID temporaire, sans publier). Prends une `screen_capture` à 0 / 0,25 / 0,45 / 0,75 / 1,0 s, corrige, puis montre les captures. La publication ne se fait qu'avec accord (rpx ou Save to Roblox).

## 8. Graphify et récapitulatif

Mets à jour la carte du code : onglet **Carte du code › Mettre à jour** de l'application, ou `/graphify` sur le jeu ou le panel. Python est requis.

Termine par le tableau final : **Installé** (avec version ou commit), **Échoué** (avec l'erreur exacte), **À faire à la main** (permissions de plugins, `rpx setup`, uploads en attente d'accord, redémarrages de Studio et de Claude Code). Mets à jour `tools/README.md` et `catalog/tools.json` si une version a changé.
