# Roblox Dev Panel — application Windows

Application de bureau (`.exe`) qui réunit tout le panel dans une seule fenêtre :

- **au centre**, trois onglets : le terminal **Claude Code**, lancé automatiquement dans ton dossier `Roblox-Dev-Panel`, la **Carte du code** (graphe Graphify du jeu choisi) et la **Roadmap** du jeu choisi ;
- **à gauche**, tes jeux (`jeux/`), la création d'un nouveau jeu (`/nouveau-jeu`), l'**import d'un jeu existant** (`/importer-jeu`) et l'ouverture des dossiers ;
- **à droite**, l'état de **Roblox Studio** et de **Blender** (MCP connecté ? fenêtre ouverte ?), les boutons **Ouvrir Studio**, **Playtest**, **Capture**, **Console**, **Ouvrir Blender**, les raccourcis **Créer** (UI, VFX, Animation, Modèle 3D, Système), **Vérifier le setup** et les versions de Rokit, StyLua et Selene.

Studio et Blender restent des fenêtres à part (aucune application ne peut les intégrer) : le panel les lance, affiche leur état, et Claude les pilote par MCP. Le bouton « deux colonnes » de la barre du haut place le panel à gauche et Studio à droite de l'écran.

Le champ **Nouveau jeu** accepte les noms du skill `/nouveau-jeu` : une lettre d'abord, puis lettres sans accent, chiffres ou `_`, sans espace, 50 caractères au plus (ex. `ChasseAuTresor`).

Les boutons **Playtest**, **Capture**, **Console**, **Vérifier** et **Vérifier le setup** envoient une demande toute prête à Claude. Les boutons **Créer** la préremplissent seulement : tu la termines dans le terminal, puis Entrée.

## Importer un jeu existant

Bouton **Importer un jeu…** (carte Nouveau jeu, à gauche). Deux sources :

- **Fichier de place** : **Choisir…** ouvre un sélecteur de `.rbxl` / `.rbxlx` ; le nom est prérempli depuis le nom du fichier (`Mon Obby (v2).rbxl` → `MonObbyV2`, même règle que Nouveau jeu). Le panel copie le fichier en `jeux/<Nom>/<Nom>.rbxl(x)` (sans jamais écraser ; l'original n'est pas touché) et ouvre **la copie** dans le dernier Studio installé (`RobloxStudioBeta.exe --task EditFile --localPlaceFile <chemin>`, doc `studio/cli.md` ; à défaut, ouverture par l'association de fichiers). Un `.rbxl` est ensuite réenregistré en `.rbxlx` dans Studio (**File › Save to File As…**), guidé par Claude.
- **Jeu publié** : **Place ID** (dans l'adresse `roblox.com/games/<PlaceID>/…`), **Universe ID** (Creator Dashboard › Creations › l'expérience, dans l'adresse `…/experiences/<UniverseID>/…`) et le nom. Le panel ouvre la place dans Studio (`--task EditPlace --placeId <id> --universeId <id>`) ; Claude fait ensuite enregistrer une copie locale `jeux/<Nom>/<Nom>.rbxlx` (**File › Save to File As…**). Studio doit être connecté à un compte qui peut modifier le jeu.

Dans les deux cas, le panel crée `jeux/<Nom>/` (`ServerScriptService/`, `ReplicatedStorage/`, `StarterPlayerScripts/`, `StarterCharacterScripts/`, `assets/` et un `NOTES.md` provisoire, **sans kits**), refuse un nom déjà pris (casse ignorée), lance Studio sans l'attendre, puis envoie `/importer-jeu <Nom>` à Claude avec la source. Le skill audite la place par le MCP **avant** Script Sync (scripts avec attributs ou tags, noms en double ou interdits sous Windows, scripts hors des services synchronisés, dossiers mixtes, paquets, liaisons existantes), propose des corrections sans rien modifier sans ton accord, te guide pour lier chaque service — **Keep Studio** dans le dialogue de conflit, jamais Keep Disk (le disque est vide) — puis vérifie (statuts Script Sync, autant de scripts dans Studio que de fichiers, playtest sans nouvelle erreur) et décrit le jeu dans `NOTES.md`. Ensuite, il propose les kits, la **Carte du code** et un audit par les skills `roblox-dev`.

Si la place était déjà liée par Script Sync à un autre dossier, arrête d'abord ces liaisons (clic droit › **Script Sync** › **Stop Sync**, en gardant les fichiers) : Claude le détecte et l'explique.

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

## Roadmap

L'onglet **Roadmap** affiche la roadmap du jeu choisi, `jeux/<Jeu>/ROADMAP.json` (versionnée avec le jeu, écrite par Claude avec le skill `/roadmap` et la CLI `python scripts/roadmap.py`) :

- **en haut**, le pourcentage de finition du jeu (somme des estimations des étapes terminées sur la somme de toutes les estimations), une barre de progression, puis « X/Y étapes · estimé total · réel mesuré (tours · workflows) · reste ajusté (ratio ×…) » et la ligne des tokens : total (marqué **partiel** s'il manque des mesures), nombre de workflows et de tours, débit en tokens par heure réelle (tous les jeux) et tokens restants estimés ;
- le tableau **Par palier** : une ligne par phase et une ligne **Total**, avec Fini (%), Étapes (terminées/total), Estimé, Réel (tours et workflows au survol), Écart (réel − estimé sur les étapes terminées et mesurées), Tokens (`*` = partiel) et Workflows. Sur une colonne étroite, le tableau défile horizontalement dans son cadre, la colonne Palier restant visible ;
- la carte **Étape en cours** : l'étape active (titre, estimé, réel jusqu'ici en direct et indicateur **Claude travaille** avec un chronomètre), sinon une étape en cours mise en pause (**Reprendre**), sinon la prochaine étape prête (**Commencer**) ;
- **une section par phase**, avec sa propre progression (et ses tokens, ses workflows), et une ligne par étape : statut (À faire, En cours, Terminée, Bloquée), estimé, réel (écart en vert si plus rapide, en orange si plus lent ; « non mesuré » pour une étape finie avant le suivi du temps), tokens (`820 k tok`, `*` = partiel), pastille du nombre de workflows et agents, dépendances en pastilles. Un clic (ou Entrée) déplie la description, les critères d'acceptation, les skills, les dates, les notes, la raison d'un blocage, puis la mesure : **Tours de Claude** (nombre, durée, tokens avec le détail entrée / cache écrit / cache lu / sortie, outils, sous-agents, attentes retirées) et **Workflows et agents**, un par un (nom, date, durée, tokens, agents, outils, identifiant). « non mesuré » signale une donnée absente ; les tokens du tour en cours ne sont comptés qu'à la fin du tour. **Commencer** apparaît sur les étapes à faire dont toutes les dépendances sont terminées.

Les **tokens** = entrée + cache écrit + sortie de chaque appel au modèle (≈ le chiffre que Claude Code affiche pour un agent ou un workflow) ; le cache lu, beaucoup plus gros et peu coûteux, n'est montré qu'à part, dans le détail des tours. Ceux d'un tour sont lus dans le transcript de Claude Code à la fin du tour (sous-agents lancés pendant le tour compris) ; ceux d'un workflow ou d'un agent en arrière-plan sont recopiés par Claude depuis sa notification de fin (`roadmap.py ajouter-temps … --tokens`). Les totaux, le pourcentage, l'écart, le débit et les formats (durées arrondies à la minute, tokens compacts) suivent les règles de `python scripts/roadmap.py etat` : mêmes chiffres sur une roadmap valide. Sur un fichier invalide (signalé par `valider` et par un avertissement dans l'onglet), les deux ignorent les paliers et les étapes en double ou sans id valide, et rangent les étapes de phase inconnue dans une ligne **Sans phase** ; seuls comptent dans la calibration et le débit les jeux dont le nom est valide pour la CLI. Une roadmap de plus de 16 Mo n'est pas affichée (la CLI la lit toujours).

Le **temps réel** est le temps de travail de Claude, pas le tien : deux hooks de Claude Code mesurent chaque tour (de l'envoi de la demande à la fin de la réponse) et l'ajoutent à l'étape active (`.claude/roadmap-actif.json`, une seule pour tout le panel) ; Claude ajoute lui-même la durée de ses workflows en arrière-plan. Le temps où Claude **attend ta réponse** (dialogue de permission, question, plan à valider, dialogue d'un serveur MCP) n'est pas compté : la page affiche alors « Claude attend ta réponse » (point orange) et ses compteurs s'arrêtent. Approximation : aucun hook ne signale ton accord, donc une attente de permission se termine à la fin de l'outil autorisé (sa propre durée n'est pas comptée) et, après un refus, au prochain outil terminé ou à la fin du tour ; en mode auto ou bypass, il n'y a pas de dialogue de permission, donc aucune attente de permission n'est retirée (les questions, les plans à valider et les dialogues MCP le restent). Avec plusieurs sessions, l'état affiché et les compteurs suivent le tour le plus récent ; un tour n'est périmé qu'après 6 h de travail de Claude (attentes retirées) ou 48 h écoulées. Le **ratio** réel / estimé se calcule sur les étapes terminées et mesurées de tous les jeux, et corrige le temps restant (« reste ajusté »).

Boutons : **Générer la roadmap** (quand il n'y en a pas), **Mettre à jour** (statuts, nouvelles étapes, estimations) et **Commencer** envoient une demande `/roadmap <Jeu> : …` à Claude et passent au terminal ; **Ouvrir ROADMAP.json** ouvre le fichier. La page se met à jour seule : le panel surveille `ROADMAP.json`, l'étape active et les marqueurs de tour (`.claude/roadmap-tours/`, ignorés par Git), avec une revérification toutes les 15 s. Un fichier illisible affiche l'erreur de lecture ; les incohérences (dépendance inconnue, boucle, statut invalide…) sont listées au-dessus des phases.

## Télécharger

L'exécutable est construit par GitHub Actions (workflow `.github/workflows/build-panel.yml`) à chaque modification de `app/`.

1. Sur GitHub, page **Releases** du dépôt : **Roblox Dev Panel (dernière version)**, adresse fixe https://github.com/trikestv/Roblox-Dev-Panel/releases/tag/panel-derniere (il faut être connecté à GitHub : le dépôt est privé). Elle est remplacée à chaque build dont l'autotest réussit ; ses notes donnent la branche, le commit et la date.
2. Section **Assets**, télécharge l'un des deux fichiers :
   - `Roblox-Dev-Panel-Setup-<version>.exe` : installateur (choix du dossier, raccourci sur le bureau, désinstallable depuis les Paramètres Windows) ;
   - `Roblox-Dev-Panel-Portable-<version>.exe` : version portable, sans installation, à lancer directement.

Pas d'exécution récente ? Onglet **Actions** › **Application Windows** › **Run workflow**.

La CI ne se contente pas de compiler : elle lance l'application empaquetée en mode autotest (terminal ConPTY, accents, arrêt du terminal, chargement de xterm.js, détection des processus, schéma `carte://` de la carte du code, validation des noms et IDs de l'import, présence de la fenêtre d'import, calcul du résumé de la roadmap sur un exemple : pourcentage, ratio de calibration, reste ajusté, dépendances prêtes, boucles ; agrégats par palier et totaux (temps tours / workflows, tokens, partiel, écart, tokens par heure, reste en tokens) et rendu du tableau « Par palier », sur des nombres calculés à la main ; temps net de Claude, attentes de l'utilisateur exclues, sur des cas calculés à la main, et lecture des marqueurs de tour) et affiche le rapport dans l'étape **Autotest de l'application empaquetée**. La version n'est publiée qu'après un autotest réussi : si l'autotest est rouge, la version précédente reste en ligne ; copie le rapport à Claude. Les exe ne passent plus par les artefacts d'Actions, dont le quota de stockage était plein.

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

**Importer un jeu : Studio ne s'ouvre pas** : le panel cherche `RobloxStudioBeta.exe` dans `%LOCALAPPDATA%\Roblox\Versions` ; sinon, ouvre Studio toi-même, puis **File › Open from File** sur `jeux\<Nom>\<Nom>.rbxl(x)` (fichier) ou le jeu depuis la page d'accueil (jeu publié). Claude continue l'import dans le terminal.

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
| `main.js` | Processus principal : fenêtre, terminal (node-pty), état des outils, actions, schéma `carte://` et surveillance de la carte du code, lecture, calcul et surveillance de la roadmap |
| `preload.js` | Pont sécurisé `window.panel` entre l'interface et le processus principal |
| `renderer/` | Interface : `index.html`, `styles.css`, `renderer.js` (xterm.js, onglets Terminal / Carte du code / Roadmap) |
| `build/icon.png` | Icône de l'application |
| `package.json` | Versions exactes et configuration electron-builder (NSIS + portable, x64, sans signature) |
