# Roblox Dev Panel — application Windows

Application de bureau (`.exe`) qui réunit tout le panel dans une seule fenêtre :

- **au centre**, deux onglets : le terminal **Claude Code**, lancé automatiquement dans ton dossier `Roblox-Dev-Panel`, et la **Carte du code** (graphe Graphify du jeu choisi) ;
- **à gauche**, tes jeux (`jeux/`), la création d'un nouveau jeu (`/nouveau-jeu`) et l'ouverture des dossiers ;
- **à droite**, l'état de **Roblox Studio** et de **Blender** (MCP connecté ? fenêtre ouverte ?), les boutons **Ouvrir Studio**, **Playtest**, **Capture**, **Console**, **Ouvrir Blender**, les raccourcis **Créer** (UI, VFX, Animation, Modèle 3D, Système), **Vérifier le setup** et les versions de Rokit, StyLua et Selene.

Studio et Blender restent des fenêtres à part (aucune application ne peut les intégrer) : le panel les lance, affiche leur état, et Claude les pilote par MCP. Le bouton « deux colonnes » de la barre du haut place le panel à gauche et Studio à droite de l'écran.

Le champ **Nouveau jeu** accepte les noms du skill `/nouveau-jeu` : une lettre d'abord, puis lettres sans accent, chiffres ou `_`, sans espace, 50 caractères au plus (ex. `ChasseAuTresor`).

Les boutons **Playtest**, **Capture**, **Console**, **Vérifier** et **Vérifier le setup** envoient une demande toute prête à Claude. Les boutons **Créer** la préremplissent seulement : tu la termines dans le terminal, puis Entrée.

## Carte du code (Graphify)

L'onglet **Carte du code** affiche le graphe interactif produit par le skill `/graphify` (paquet Python `graphifyy`) : modules, fonctions et liens entre fichiers du jeu, regroupés en communautés. Le terminal continue de tourner quand l'onglet est caché.

- **Générer** : demande à Claude de lancer `/graphify jeux/<Jeu>` depuis la racine du panel, puis de déplacer le `graphify-out/` produit vers `jeux/<Jeu>/graphify-out/` (un `graphify-out/` déjà présent à la racine est mis de côté en `graphify-out.panel` puis remis). Sans jeu choisi : `/graphify .` sur tout le panel, sortie dans `graphify-out/`.
- **Mettre à jour** : pareil avec `--update` (seuls les fichiers modifiés sont relus) ; Claude ramène d'abord `jeux/<Jeu>/graphify-out/` à la racine, car il contient le manifeste.
- **Rapport** : affiche `GRAPH_REPORT.md` dans un panneau latéral (texte brut mis en forme, jamais interprété comme HTML).
- **Ouvrir dans le navigateur** : ouvre `graph.html` dans le navigateur par défaut (là, vis-network est chargé depuis Internet).
- **Recharger** : relit la carte.

Affichage : la carte de `jeux/<Jeu>/graphify-out/`, sinon celle de `graphify-out/` à la racine du panel. Le panel surveille ces dossiers (et leur apparition ou déplacement) : dès que Graphify réécrit `graph.html`, `graph.json` ou `GRAPH_REPORT.md`, la carte et le rapport se rechargent seuls. `graphify-out/` est ignoré par Git.

Hors ligne, auto-hébergé : `graph.html` (écrit par `graphify.export.to_html`) a tout en ligne (données, scripts, styles) sauf **vis-network 9.1.6**, chargé depuis unpkg. Le panel sert la page par son propre schéma `carte://` et remplace cette balise par une copie locale (`vis-network` épinglé en 9.1.6 dans `package.json`, même fichier que l'empreinte SRI de graphify, vérifié par la CI). La page tourne dans une `<iframe sandbox="allow-scripts">` avec une CSP sans aucun accès réseau ; `carte://` ne sert que les fichiers de `graphify-out/` du jeu choisi et du panel (pas de fichiers cachés, pas de `..`, pas de lien symbolique qui sort du dossier).

Prérequis : **Python 3** (`winget install Python.Python.3.13` dans PowerShell, puis **Redémarrer** le terminal). Si `python3` ouvre le Microsoft Store, désactive l'alias dans **Paramètres › Applications › Paramètres avancés des applications › Alias d'exécution d'application**. Au premier lancement, Graphify installe `graphifyy` avec pip.

## Télécharger

L'exécutable est construit par GitHub Actions (workflow `.github/workflows/build-panel.yml`) à chaque modification de `app/`.

1. Sur GitHub, onglet **Actions**, workflow **Application Windows**.
2. Ouvre la dernière exécution réussie (coche verte).
3. En bas, section **Artifacts** : télécharge **Roblox-Dev-Panel-Windows** (un `.zip`, conservé 30 jours ; il faut être connecté à GitHub).
4. Dans le zip :
   - `Roblox-Dev-Panel-Setup-<version>.exe` : installateur (choix du dossier, raccourci sur le bureau, désinstallable depuis les Paramètres Windows) ;
   - `Roblox-Dev-Panel-Portable-<version>.exe` : version portable, sans installation, à lancer directement.

Pas d'exécution récente ? Onglet **Actions** › **Application Windows** › **Run workflow**.

La CI ne se contente pas de compiler : elle lance l'application empaquetée en mode autotest (terminal ConPTY, accents, arrêt du terminal, chargement de xterm.js, détection des processus, schéma `carte://` de la carte du code) et affiche le rapport dans l'étape **Autotest de l'application empaquetée**. L'artefact est publié juste avant : si seule cette étape est rouge, l'exe se télécharge quand même, mais il a probablement un défaut (copie le rapport à Claude).

## Premier lancement

1. Windows affiche « Windows a protégé votre ordinateur » (SmartScreen), car l'application n'est pas signée : clique **Informations complémentaires**, puis **Exécuter quand même**.
2. Le panel demande le dossier **Roblox-Dev-Panel** (celui qui contient `CLAUDE.md`, `jeux/` et `kit/`). Emplacement conseillé : `%USERPROFILE%\Documents\Roblox-Dev-Panel`. S'il le trouve tout seul, un bouton **Utiliser …** le propose.
3. Claude Code démarre dans le terminal. Au tout premier lancement dans ce dossier, Claude demande de faire confiance au dossier et d'approuver le serveur MCP `Roblox_Studio` de `.mcp.json` : accepte.
4. Lance **Vérifier le setup**.

Le dossier choisi est mémorisé dans `%APPDATA%\Roblox Dev Panel\config.json`. Pour en changer : bouton **roue dentée** en haut à droite.

## Prérequis

- **Windows 10 1809** ou plus récent, 64 bits.
- **Claude Code** installé et connecté : `claude` doit marcher dans PowerShell (voir [`docs/INSTALLATION.md`](../docs/INSTALLATION.md), section 1.2). Le panel cherche aussi `claude` dans `%USERPROFILE%\.local\bin` (installateur natif), `%APPDATA%\npm` (npm) et `%LOCALAPPDATA%\Microsoft\WinGet\Links` (WinGet).
- **Git for Windows** (Git Bash), requis par Claude Code sous Windows.
- **Roblox Studio**, avec le serveur MCP activé (INSTALLATION.md, section 3).
- **Blender via Steam**, avec l'add-on MCP (INSTALLATION.md, section 5).
- Optionnel : **Rokit**, **StyLua**, **Selene** (carte Outils).

## Raccourcis

| Touche | Action |
|---|---|
| Ctrl+Maj+R | Redémarrer le terminal (relance Claude Code) |
| Ctrl+C | Copier la sélection ; sans sélection, interrompt comme d'habitude |
| Ctrl+V | Coller (AltGr reste libre pour taper `@`, `#`, `{`, `[`…) |
| Clic droit | Copier la sélection, sinon coller |
| Ctrl+Maj+I | Outils de développement (dépannage) |

## État affiché

- **MCP** : lu avec `claude mcp list` dans le dossier du panel, toutes les 60 s, quand Studio ou Blender s'ouvre ou se ferme, et sur **Actualiser**. Vert = connecté, orange = à approuver ou authentification, rouge = échec ou non configuré, gris = inconnu. Cette commande démarre brièvement chaque serveur MCP pour le tester : c'est normal de voir un client apparaître puis disparaître dans Studio.
- **Fenêtre** : processus `RobloxStudioBeta.exe` et `blender.exe` (toutes les 15 s).
- **Outils** : `rokit`, `stylua`, `selene --version`, cherchés d'abord dans `%USERPROFILE%\.rokit\bin` (toutes les 5 min et sur **Actualiser**).

## Dépannage

**« Windows a protégé votre ordinateur »** : application non signée. **Informations complémentaires** › **Exécuter quand même**.

**« Claude Code est introuvable » dans le terminal** : installe Claude Code (`irm https://claude.ai/install.ps1 | iex` dans PowerShell), vérifie `claude --version` dans un **nouveau** PowerShell, puis **Redémarrer** dans le panel. Si `claude` marche dans PowerShell mais pas dans le panel, ferme et rouvre le panel (il relit le PATH au démarrage).

**MCP Studio rouge** : Studio doit être ouvert, avec **Enable Studio as MCP server** activé. Dans le terminal : `/mcp` › `Roblox_Studio` › **Reconnect**. Orange « à approuver » : lance `claude` dans le dossier et accepte le serveur de `.mcp.json`.

**MCP Blender rouge** : Blender ouvert, serveur de l'add-on démarré (INSTALLATION.md, section 5), puis **Vérifier** dans la carte Blender.

**Ouvrir Studio ouvre Studio sans le jeu** : la place `jeux/<Jeu>/<Jeu>.rbxlx` n'existe pas encore. Dans Studio : **File › Save to File** dans ce dossier, avec ce nom.

**Le terminal ne s'affiche pas** : Ctrl+Maj+I, onglet **Console**, et copie l'erreur à Claude (dans un autre terminal).

**Carte du code vide après Générer** : regarde le terminal (Claude a peut-être demandé une permission ou signalé que Python manque). La carte doit finir dans `jeux/<Jeu>/graphify-out/graph.html` ; au-delà de 5000 nœuds, Graphify n'écrit que le rapport.

## Construire soi-même (optionnel)

Il faut **Node.js 22** (22.12 ou plus). node-pty fournit des binaires précompilés pour Windows x64 : pas besoin de compilateur en temps normal (sinon : Visual Studio Build Tools avec « Développement Desktop en C++ » et Python).

```powershell
cd app
npm install
npm start          # lance le panel sans l'empaqueter
npm run dist       # produit dist\Roblox-Dev-Panel-Setup-<version>.exe et dist\Roblox-Dev-Panel-Portable-<version>.exe
```

## Fichiers

| Fichier | Rôle |
|---|---|
| `main.js` | Processus principal : fenêtre, terminal (node-pty), état des outils, actions, schéma `carte://` et surveillance de la carte du code |
| `preload.js` | Pont sécurisé `window.panel` entre l'interface et le processus principal |
| `renderer/` | Interface : `index.html`, `styles.css`, `renderer.js` (xterm.js, onglets Terminal / Carte du code) |
| `build/icon.png` | Icône de l'application |
| `package.json` | Versions exactes et configuration electron-builder (NSIS + portable, x64, sans signature) |
