---
name: ui-studio
description: Crée, modifie et vérifie des interfaces Roblox (HUD, menus, boutiques, inventaires, fenêtres modales, onglets, notifications, barres de vie, d'XP ou de chargement) en Luau avec le kit kit/UI, puis les teste dans Studio via le MCP (execute_luau, start_stop_play, screen_capture, user_mouse_input, get_console_output, simulation d'appareils). À utiliser dès qu'une UI, un écran, un bouton, un menu ou un HUD est demandé, à thémer (sombre, clair, perso), à adapter au mobile ou à la console, ou à corriger (texte coupé, bouton trop petit, mauvais contraste, UI qui disparaît au respawn, UI qui chevauche les contrôles tactiles).
---

# Interfaces Roblox avec kit/UI

## Principes

- **Code d'abord.** L'UI est construite à l'exécution par un script client du jeu qui utilise `ReplicatedStorage.Kit.UI`. Les fichiers sont synchronisés par Script Sync : versionnés, relus, modifiables par Claude. StarterGui n'est pas joignable par Script Sync (doc `ai/coding-harness.md`) : une UI posée là ne vit que dans le `.rbxlx` (voir « UI statique » plus bas).
- **Le client affiche, le serveur décide.** L'UI affiche un état répliqué (Humanoid, attributs, valeurs envoyées par le serveur) et n'envoie que des intentions. Détail dans « Sécurité ».
- **Tout vient du thème.** Couleurs, polices, tailles de texte, rayons, espacements, durées d'animation : `UI.Theme`. Jamais de `Color3` ni de taille de police codés en dur dans un écran ; un besoin nouveau = un jeton via `UI.Theme.Creer`.
- **Vérifier en image.** Rien n'est « fini » sans `screen_capture` + `get_console_output` propres + `UI.Audit` vide (ou écarts justifiés). Claude ne voit que des images fixes : demander à l'utilisateur son avis sur la fluidité des animations.
- Outils MCP : serveur `Roblox_Studio` (dans Claude Code : `mcp__Roblox_Studio__<outil>`). Chaque appel prend `studio_id`, obtenu avec `list_roblox_studios`. Modifier les scripts synchronisés **sur disque** (Script Sync propage) plutôt qu'avec `multi_edit`.

### Choix du kit : pas de StyleSheet
UI Styling (StyleSheet, StyleRule, StyleLink) est publié (Full Release, janvier 2026), mais le kit pose les propriétés directement et repeint via `Theme.Suivre` : une propriété écrite par script écrase le style (le kit et le code du jeu se battraient), `inspect_instance` et la lecture des propriétés renvoient la valeur brute et non la valeur stylée (il faut `GetStyled`), un nom de propriété invalide dans une règle échoue en silence, et le moment d'application des styles comme la priorité entre feuilles dérivées ne sont pas documentés. Résultat équivalent pour le changement de thème à chaud, avec des valeurs lisibles et vérifiables. Ne pas cliquer « Create Design » dans le Style Editor sans demande explicite : il crée `ReplicatedStorage.Design`, dans l'arbre synchronisé.

## Mise en place (une fois par jeu)

1. Kit dans `jeux/<Jeu>/ReplicatedStorage/Kit/UI/` (copie de `kit/UI/`, faite par le skill `nouveau-jeu`). Après une modification de `kit/UI/`, recopier le dossier entier.
2. Vérifier : `execute_luau` (`datamodel_type` = `Edit`) :
   ```lua
   local module = game:GetService("ReplicatedStorage").Kit.UI:Clone()
   local UI = require(module)
   module:Destroy()
   return UI.Theme.Actuel().Nom -- "sombre"
   ```
3. Démo (facultatif, à retirer avant publication) : copier `kit/exemples/DemoUI.client.luau` dans `jeux/<Jeu>/ReplicatedStorage/`. En Play : carte de vie en bas au centre, bouton « Inventaire » à droite (touche B, bouton Y manette) → fenêtre avec onglets Objets (grille), Quêtes (barre d'XP), Options (thème clair/sombre, vider/remplir), notifications.
4. Orientation mobile : la doc se contredit sur la valeur par défaut (`StarterGui.yaml` : Sensor ; `input/mobile.md` : LandscapeSensor). La fixer : `execute_luau` (Edit) `game:GetService("StarterGui").ScreenOrientation = Enum.ScreenOrientation.LandscapeSensor` (sauvegardée avec la place).

## API du kit

Champs communs des options : `Nom` (Name), `Parent`, `Taille` (Size), `Position`, `PointAncrage` (AnchorPoint), `Ordre` (LayoutOrder), `Visible`. Le composant est parenté en dernier. Méthodes des poignées : appel avec un point (`bouton.Detruire()`). Chaque poignée a `Instance` et `Detruire()` (idempotent, appelé aussi si l'instance est détruite autrement).

| Appel | Options propres (défaut) | Poignée |
|---|---|---|
| `UI.Ecran(o)` | `Nom` · `Couche` hud 0 / menu 10 / modale 20 / notification 30 / chargement 100 (`"hud"`) · `OrdreAffichage` · `ZoneSure` (CoreUISafeInsets ; None = fond non interactif seulement) · `Actif` (true). ResetOnSpawn false, ZIndexBehavior Sibling, SafeAreaCompatibility None. | `Instance` (ScreenGui), `Afficher(bool)`, `EstAffiche()` |
| `UI.Panneau(o)` | `Titre` · `Fond` surface/haute/aucun · `Bordure` (true) · `Ombre` (false, UIShadow) · `Marge` XS..XL ("L") · `Rayon` Petit/Moyen/Grand/Rond · `Disposition` verticale/horizontale (UIListLayout dans Contenu) · `Espacement` ("M") · `TailleAuto` (hauteur = contenu) · `Ratio` · `TailleMin`/`TailleMax` (px) | `Contenu` (y mettre les enfants), `Titre`, `DefinirTitre(t)` |
| `UI.Texte(o)` | `Texte` · `Style` titre/sousTitre/corps/fort/bouton/legende/chiffres ("corps") · `Couleur` principal/secondaire/accent/surAccent/succes/erreur/info · `Alignement`, `AlignementVertical` · `Echelle` (TextScaled + UITextSizeConstraint ; défaut : taille fixe + hauteur auto) · `RichText` · `Retour` (true) | `DefinirTexte(t)`, `DefinirCouleur(c)` |
| `UI.Bouton(o)` | `Texte` · `Variante` primaire/secondaire/danger/fantome ("primaire") · `StyleTexte` ("bouton") · `Icone` (rbxassetid) · `TeinteIcone` (true) · `Desactive` · `Selectionne` · `Delai` (anti-rebond s) · `Haptique` (true) · `SurActivation` | `Libelle`, `DefinirTexte`, `DefinirVariante`, `DefinirDesactive(bool)`, `DefinirSelectionne(bool)`, `DefinirAction(fn?)`, `EstDesactive()` |
| `UI.BarreProgression(o)` | `Type` vie/xp/chargement · `Valeur` (0) · `Max` (100) · `AfficherTexte` (« 75/100 ») · `Format(v, max)` · `Retard` (traînée, true pour vie) | `DefinirValeur(v, max?)` animé, `Valeur()`, `Max()` |
| `UI.Onglets(o)` | `Onglets = {{ Id, Titre, Icone? }}` · `Selection` (premier) · `SurSelection(id)` | `Page(id)` → Frame, `Selectionner(id)`, `Selection()` |
| `UI.Fenetre(o)` | `Titre` · `Nom` · `Taille` (92 %×88 % petit écran, 60 %×72 % sinon) · `TailleMax` (920×640) · `Ratio` · `Ouverte` · `FermerSurVoile` (true) · `MasquerControlesTactiles` (true) · `SurOuverture`, `SurFermeture` · `Parent` | `Contenu`, `Ecran`, `Ouvrir()`, `Fermer()`, `Basculer()`, `EstOuverte()`, `DefinirTitre(t)` |
| `UI.Notification(o)` | `Texte` · `Titre` · `Type` info/succes/erreur · `Duree` (4 s ; 0 = jusqu'au clic ; 0 en aperçu) · `Coin` hautDroite/hautGauche/basDroite/basGauche/haut/bas | `Fermer()` (animé) |
| `UI.Grille(o)` | `Colonnes` (sinon auto) · `LargeurCelluleMin` (96 px) · `Ratio` (1) · `TexteVide` · `SurSelection(id)` | `Defilement`, `Ajouter({ Id?, Texte?, Image?, Quantite?, Ordre?, SurActivation? })` → `{ Instance, Id, DefinirQuantite(n?), Detruire }`, `Retirer(id)`, `Obtenir(id)`, `Vider()`, `Nombre()`, `Selectionner(id?)`, `Selection()` |
| Thème | `UI.DefinirTheme("sombre" \| "clair" \| theme)` repeint l'UI vivante · `UI.Theme.Actuel()` · `.Sombre`, `.Clair` · `.Creer(base, surcharges, nom?)` (clé inconnue ou mauvais type = erreur) · `.Suivre(rappel)` → désinscrire · résolveurs `.Espace`, `.Rayon`, `.Police`, `.TailleTexte`, `.CouleurTexte` | |
| Outils | `UI.Creer(classe, props?, enfants?)` → Instance (caster avec `::`) · `UI.Appliquer(inst, props?, enfants?)` (garde le type) · `UI.Nettoyeur()` → `{ Ajouter, Connecter, Nettoyer }` · `UI.Anim.Jouer(inst, TweenInfo, cibles, mouvement?)`, `UI.Anim.Piste()` · `UI.Audit(racine?, { CibleMin?, ContrasteMin? })` → `{ string }` · `UI.Contraste(a, b)` · `UI.DefinirParent(p)` · `UI.ModeApercu(bool)` · `UI.NettoyerApercu()` | |

Jetons (`UI.Theme.Actuel()`) : `Couleurs` (Fond, Surface, SurfaceHaute, SurfaceSurvol, SurfaceAppui, Bordure, Texte, TexteSecondaire, TexteSurAccent, Accent, Primaire/Survol/Appui, Danger/Survol/Appui, Desactive, TexteDesactive, Succes, Info, Erreur, Vie, VieRetard, Xp, Chargement, Piste, Voile, Ombre) · `Polices` (Titre BuilderExtended Bold, Corps BuilderSans, Fort BuilderSans Bold, Chiffres BuilderMono Bold) · `TaillesTexte` (Legende 14, Corps 16, Bouton 18, SousTitre 20, Titre 26, Min 12) · `Rayons` (Petit 6, Moyen 10, Grand 16, Rond pilule) · `Espacements` (XS 4, S 8, M 12, L 16, XL 24) · `Dimensions` (CibleTactile 44, HauteurBouton 48, HauteurOnglet 44, HauteurBarre 22…) · `Transparences` · `Echelles` (Survol 1.04, Appui 0.95…) · `Animations` (TweenInfo : Survol, Appui, Relache, Ouverture, Fermeture, Voile, Valeur, Retard, Flash, Entree, Sortie, Repli, Page) · `Durees`.

Thème perso : `local monTheme = UI.Theme.Creer(UI.Theme.Sombre, { Couleurs = { Primaire = Color3.fromRGB(190, 80, 10), PrimaireSurvol = …, PrimaireAppui = … } }, "Lave")` puis `UI.DefinirTheme(monTheme)`. Vérifier chaque nouvelle paire texte/fond avec `UI.Contraste` (≥ 4.5 ; ici blanc sur orange foncé ≈ 4.8, un orange vif 230, 120, 30 tomberait à ≈ 3).

## Procédure

### 1. Brief (5 lignes, avant tout code)
Écrire et faire valider si un point est flou :
- **Écran** : nom, quand il apparaît et disparaît, couche (hud, menu, modale).
- **Contenu** : informations et actions, par ordre d'importance ; l'action principale.
- **Données** : d'où vient chaque valeur (Humanoid, attribut répliqué, RemoteEvent) et qui fait autorité (le serveur).
- **Plateformes** : mobile, PC, console ; orientation ; tailles d'écran visées.
- **Ambiance** : thème (sombre, clair, perso), ton des textes, références visuelles du jeu.

### 2. Arbre de l'écran
Le poser en texte avant d'écrire le script, avec les composants du kit :
```
Boutique (UI.Fenetre, Titre « Boutique »)
└ Contenu
  └ UI.Onglets { armes « Armes », potions « Potions » }
    ├ Page armes   → UI.Grille (cellule = article, SurSelection → détail)
    └ Page potions → UI.Grille
  └ UI.Panneau Détail (TailleAuto, Disposition verticale) : Texte nom (sousTitre), Texte prix, Bouton « Acheter » (primaire)
```
Positionner par layouts (`Disposition`, `Grille`, `Onglets`) ; `Position` + `PointAncrage` en Scale seulement pour les blocs de premier niveau d'un écran.

### 3. Écrire le script
Fichier : `jeux/<Jeu>/StarterPlayerScripts/UI/<Ecran>.local.luau` (LocalScript, exécuté une fois par session depuis PlayerScripts). **Pas** `.client.luau` dans StarterPlayerScripts : un Script RunContext Client placé dans un conteneur Starter s'exécute deux fois, l'original et la copie (doc `scripting/locations.md`) ; un `.client.luau` va dans `jeux/<Jeu>/ReplicatedStorage/…` (ou garde le test de la démo). Un module par écran si le jeu grossit (`ReplicatedStorage/Client/Ecrans/Boutique.luau` requis par un seul script client).

```lua
--!strict
-- Boutique : affiche le catalogue répliqué ; « Acheter » envoie une intention (le serveur vérifie prix et solde).
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local UI = require(ReplicatedStorage:WaitForChild("Kit"):WaitForChild("UI") :: ModuleScript)
local Catalogue = require(ReplicatedStorage:WaitForChild("Catalogue") :: ModuleScript) -- { { Id, Nom, Image? } }, partagé
local demandeAchat = ReplicatedStorage:WaitForChild("DemandeAchat") :: RemoteEvent

local fenetre = UI.Fenetre({ Nom = "Boutique", Titre = "Boutique" })
-- Colonne : onglets (remplissent la hauteur) puis bouton d'achat.
local corps = UI.Panneau({
	Parent = fenetre.Contenu,
	Fond = "aucun",
	Bordure = false,
	Marge = "XS",
	Disposition = "verticale",
	Espacement = "S",
})
local onglets = UI.Onglets({
	Parent = corps.Contenu,
	Taille = UDim2.fromScale(1, 0),
	Ordre = 1,
	Onglets = { { Id = "armes", Titre = "Armes" }, { Id = "potions", Titre = "Potions" } },
})
UI.Creer("UIFlexItem", { FlexMode = Enum.UIFlexMode.Fill, Parent = onglets.Instance })

local selection: string? = nil
local acheter = UI.Bouton({
	Parent = corps.Contenu,
	Ordre = 2,
	Texte = "Acheter",
	Desactive = true,
	Delai = 0.5, -- confort ; le serveur limite le débit
	SurActivation = function()
		if selection then
			demandeAchat:FireServer(selection) -- un identifiant, jamais un prix
		end
	end,
})
local grille = UI.Grille({
	Parent = onglets.Page("armes"),
	TexteVide = "Rien à vendre",
	SurSelection = function(id: string)
		selection = id
		acheter.DefinirDesactive(false)
	end,
})
for _, article in Catalogue do
	grille.Ajouter({ Id = article.Id, Texte = article.Nom, Image = article.Image })
end
```
Typage complet : `require(ReplicatedStorage.Kit.UI)` (après le `WaitForChild`) donne les types exportés (`UI.Bouton`, `UI.Fenetre`…) quand l'analyseur connaît l'arbre (Studio, ou luau-lsp + plugin compagnon) ; le cast `:: ModuleScript` est plus sûr mais non typé.

### 4. Aperçu en Edit (rapide, sans Play)
1. `execute_luau` (Edit) : construire l'écran dans StarterGui, affiché dans le viewport d'édition (`StarterGui.ShowDevelopmentGui` = true) :
   ```lua
   local ReplicatedStorage = game:GetService("ReplicatedStorage")
   local module = ReplicatedStorage.Kit.UI:Clone()
   local UI = require(module)
   module:Destroy()
   UI.NettoyerApercu()
   UI.ModeApercu(true) -- écrans dans StarterGui, attribut ApercuKitUI, animations instantanées
   local fenetre = UI.Fenetre({ Nom = "Boutique", Titre = "Boutique", Ouverte = true })
   -- … même construction que le script, sans remotes ni Players.LocalPlayer (nil en Edit) …
   task.wait(0.5) -- mise en page et polices
   return table.concat(UI.Audit(game:GetService("StarterGui")), "\n")
   ```
2. `screen_capture`. Polices encore en chargement → recapturer. Vérifier les accents (é, è, à, ç, œ) : la couverture des polices n'est pas documentée.
3. **Toujours** finir par `execute_luau` (Edit) `require(game:GetService("ReplicatedStorage").Kit.UI:Clone()).NettoyerApercu()` : sinon l'aperçu est sauvegardé dans la place.

Cache de `require` : la doc (`LuaGlobals.yaml`) dit qu'un ModuleScript déjà requis renvoie le même résultat sans réexécuter son code (par instance, et par côté client/serveur). Elle ne dit ni si Studio vide ce cache quand Script Sync réécrit `Source`, ni si deux appels `execute_luau` partagent la même VM : requérir un **clone** garantit le code frais. Le clone n'a pas de parent : ça marche parce que le kit ne remonte jamais au-dessus de sa racine (`script.Parent.<Module>` seulement) ; un module du jeu qui fait `require(script.Parent.Parent.X)` casse s'il est cloné seul.

### 5. Playtest
1. `start_stop_play` (démarrer), `get_studio_state` pour confirmer le mode Play.
2. `get_console_output` : aucune erreur, aucun avertissement `[UI]`.
3. `screen_capture` de chaque état (fermé, ouvert, onglet par onglet, vide, plein).
4. Audit côté client : `execute_luau` (`datamodel_type` = `Client`) :
   ```lua
   local UI = require(game:GetService("ReplicatedStorage").Kit.UI:Clone())
   task.wait(0.5)
   return table.concat(UI.Audit(), "\n") -- racine par défaut : PlayerGui du joueur
   ```
5. Détail d'une instance : `search_game_tree` puis `inspect_instance` (ex. `game.Players.<Joueur>.PlayerGui.Boutique.Fenetre`). Le kit n'utilise pas de styles : les valeurs lues sont celles affichées.

### 6. Test des clics et du clavier
- `user_mouse_input` : clic ciblant l'instance du bouton, la zone de clic est le TextButton nommé par `Nom` (ex. `game.Players.<Joueur>.PlayerGui.DemoHUD.Inventaire`). Ajouter une action d'attente (~0.4 s, durée des animations) avant `screen_capture`.
- `user_keyboard_input` : raccourcis (ex. touche B de la démo), saisie dans une TextBox.
- Vérifier l'effet par `execute_luau` (Client), ex. `return game.Players.LocalPlayer.PlayerGui.DemoInventaire.Enabled`, et par `get_console_output` (intentions reçues par le serveur).
- Scénario long (acheter, vérifier le solde, rouvrir) : `subagent` de type `playtest`.

### 7. Multi-appareils
1. `skill` (outil MCP) : charger la skill de simulation d'appareil (côté Assistant : `rbx-device-simulator-lua`) et suivre sa procédure si elle diffère de ce qui suit.
2. Lister les appareils : `execute_luau` (Edit) :
   ```lua
   local DS = game:GetService("StudioDeviceSimulatorService")
   local lignes = {}
   for _, id in DS:GetDeviceListAsync() do
   	local info = DS:GetDeviceInfoAsync(id)
   	table.insert(lignes, `{id} | {info.Name} | {info.DeviceForm} | {info.Width}x{info.Height}`)
   end
   return table.concat(lignes, "\n")
   ```
3. Pour chaque cible (téléphone d'entrée de gamme, tablette, PC, console) : `DS:SetDeviceAsync(id)`, pour un téléphone ou une tablette `DS:SetOrientationAsync(Enum.ScreenOrientation.LandscapeLeft)` (Portrait, LandscapeLeft, LandscapeRight seulement ; la rotation n'existe que pour ces appareils), `DS:SetScalingModeAsync(Enum.DeviceSimulatorScalingMode.FitToWindow)` ; puis aperçu (étape 4) ou Play, `screen_capture`, Audit. Méthodes PluginSecurity qui cèdent, utilisables en Edit et en Play Client, refusées côté Server (doc du service). Les droits du contexte Client d'`execute_luau` ne sont pas documentés : en cas d'erreur, choisir l'appareil en Edit puis lancer Play.
4. Finir par `DS:StopSimulationAsync()`.
5. Si le service lève une erreur, étape manuelle inévitable : l'utilisateur active **File > Beta Features > New Device Simulator** puis redémarre Studio. Le dire clairement.
À regarder : textes coupés, boutons sous 44 px, rien dans les coins bas (stick, saut), fenêtre qui tient en paysage sur petit téléphone, grille qui change de nombre de colonnes, UI pas minuscule sur TV (TailleMax).

### 8. Itérer, conclure
- Corriger sur disque ; en Play, arrêter puis relancer (`start_stop_play`) : les scripts ne se rechargent pas en cours de partie. Recapturer.
- Fin : `NettoyerApercu`, `StopSimulationAsync`, Play arrêté. Lister les écrans et leurs remotes dans `jeux/<Jeu>/NOTES.md`. Si la place a changé (StarterGui, orientation), l'utilisateur la sauvegarde : **File > Save to File** vers `jeux/<Jeu>/<Jeu>.rbxlx`.

## UI statique dans StarterGui (alternative)
Quand : UI qui doit être visible en Edit (cadrage de miniatures, level design), décor sans logique que l'utilisateur ajuste lui-même dans l'éditeur UI de Studio, images 9-slice réglées à l'œil.
Comment : `execute_luau` (Edit) : `UI.ModeApercu(true)` (StarterGui, valeurs finales sans tween, ni liaison manette ni masquage des contrôles tactiles en Edit), construire, puis retirer l'attribut d'aperçu des ScreenGui à garder (`gui:SetAttribute("ApercuKitUI", nil)`, sinon `NettoyerApercu` les supprime) et `UI.ModeApercu(false)`. L'utilisateur sauvegarde ensuite la place. Ou `UI.Creer` / `Instance.new` directement.
Prix à payer : rien dans git (seulement dans le `.rbxlx`), modifications uniquement via `execute_luau` / `inspect_instance` ; les comportements (survol, animations, thème, actions) vivaient dans la VM d'Edit et disparaissent : il faut quand même un LocalScript qui retrouve les instances (`WaitForChild`) et branche `Activated` ; un ScreenGui créé à la main a `ResetOnSpawn` = true (recloné à chaque respawn, `UI.Ecran` met false). Règle : dès qu'il y a de la logique, code d'abord.

## Règles de design
- **Hiérarchie** : une seule action principale par écran (`primaire`) ; le reste en `secondaire` ou `fantome` ; `danger` pour le destructif, avec confirmation (petite `UI.Fenetre`). Titres en style `titre` / `sousTitre`, lecture de haut-gauche vers bas-droite. Informations critiques (vie, munitions) toujours visibles, le reste à la demande.
- **Contraste** : les deux thèmes sont vérifiés à 4.5:1. Texte posé sur le monde 3D : panneau derrière, ou contour de texte (`TextStrokeTransparency` ≤ 0.5). Jamais une information portée par la seule couleur (ajouter texte ou icône). `UI.Audit` signale les écarts.
- **Espacement** : uniquement l'échelle XS 4 / S 8 / M 12 / L 16 / XL 24 ; même espace entre frères ; marge L pour les panneaux, M pour les cartes ; aérer plutôt que réduire le texte.
- **Cohérence** : rayons Moyen partout, Grand pour les fenêtres ; hauteurs 48 (bouton) et 44 (onglet) ; une police de titre, une police de corps ; composants du kit plutôt que des Frames ad hoc ; pas de couleur hors thème.
- **Juice** : survol 1.04 + couleur, appui 0.95 quasi instantané, relâche en Back ; ouverture de fenêtre en Back 0.3 s ; barres avec traînée et éclair ; notifications glissées ; vibration UIClick ; durées 0.1 à 0.35 s, jamais bloquantes. « Réduire les animations » respecté par le kit (mouvements instantanés, fondus conservés) ; utiliser `UI.Anim.Jouer(…, true)` pour les animations maison.
- **Mobile** : cibles ≥ 44 px (le kit l'impose aux boutons) ; rien d'important dans les coins bas (stick à gauche, saut à droite) ; actions fréquentes au bord droit vers mi-hauteur ; action contextuelle (porte, coffre) = ProximityPrompt plutôt qu'un bouton permanent ; texte ≥ 12 px, `Echelle` seulement dans un cadre fixe.
- **Responsive** : Scale + `PointAncrage` pour placer les blocs, offsets pour les contrôles ; `TailleMax` sur les panneaux (sinon énorme sur TV) ; `UI.Fenetre` suit `GuiService.ViewportDisplaySize` ; `UI.Grille` calcule ses colonnes.
- **Performance** : élément qui change souvent (minuteur, barre animée) dans son propre `UI.Ecran` (tout changement invalide le cache de rendu du ScreenGui entier, doc ScreenGui) ; masquer un écran entier par `Afficher(false)` (coupe rendu, entrées, mises à jour) ; `Detruire()` ce qu'on ne réutilise pas ; pas de CanvasGroup grand ou animé (texture plafonnée par appareil, vide au-delà).

## Sécurité
- L'UI n'envoie que des intentions : `demandeAchat:FireServer(idArticle)`, jamais un prix, une quantité, des dégâts ou un résultat calculé côté client.
- Le serveur valide tout (type, existence, possession, solde, cooldown, distance, débit) puis réplique l'état (attributs, valeurs) que l'UI affiche. Désactiver un bouton (`DefinirDesactive`) ou `Delai` = confort, pas une protection.
- `Activated` ne se déclenche que côté client ; aucun composant du kit ne doit être construit sur le serveur.
- Texte saisi par un joueur et montré aux autres : filtrage `TextService` côté serveur, obligatoire.
- Skill `roblox-dev:roblox-security` si installé (validation des remotes, rate limiting).

## Pièges
- **Respawn** : un ScreenGui placé dans StarterGui est recloné à chaque respawn (`ResetOnSpawn` = true par défaut). `UI.Ecran` met false : un écran créé depuis un LocalScript de StarterPlayerScripts survit au respawn (et ce script ne se relance pas). Pour un HUD lié au personnage, se réabonner dans `CharacterAdded` (comme la démo pour la vie).
- **Script client mal placé** : `.client.luau` dans StarterPlayerScripts ou StarterCharacterScripts = double exécution, UI en double.
- **Valeurs lues trop tôt** : `AbsoluteSize`, `TextFits` sont calculés à la mise en page : `task.wait()` avant un audit ou une mesure.
- **Bêtas à éviter dans un jeu publié** : UIShadow `Mode = Text`, `Inset`, `ShowBehindParent = false`, UIGradient enfant d'une ombre (Upgraded UIShadows) ; UIGradient `Type`, `Scale`, `TileMode` ; coins individuels UICorner (le YAML les dit encore en bêta) ; UIStroke `BorderStrokePosition`, `BorderOffset`, `StrokeSizingMode` (Improved UIStrokes). Le kit n'utilise que `CornerRadius`, `UIStroke` Color/Thickness/Transparency/ApplyStrokeMode et le cœur publié d'UIShadow. Classes non documentées (UIBlur) et `EasingStyle.Bezier` / `Spring` (erreur de `TweenInfo.new`) : non.
- **API dépréciées, interdites** : `TweenPosition`, `TweenSize`, `TweenSizeAndPosition` (→ TweenService / `UI.Anim`) ; `Draggable`, `DragBegin`, `DragStopped` (→ UIDragDetector) ; `BackgroundColor`, `BorderColor`, `Transparency` de GuiObject (→ versions `…3` et `BackgroundTransparency`) ; `FontSize`, `TextWrap`, `TextColor` (→ `TextSize`, `TextWrapped`, `TextColor3`) ; `Enum.Font.Gotham*` et `Arial*` retirés (→ `FontFace` + `Font.fromName`) ; `UIGridStyleLayout:ApplyLayout`, `SetCustomSortFunction`, `Enum.SortOrder.Custom` ; `LayerCollector:GetLayoutNodeTree` ; `StarterGui.ResetPlayerGuiOnSpawn` ; `GuiService.AddSelectionParent`, `AddSelectionTuple`, `RemoveSelectionGroup`, `IsModalDialog`, `IsWindows` ; `UserInputService.ModalEnabled` (→ `GuiButton.Modal`) ; `GuiBase2d.Localize` (→ `AutoLocalize`) ; `PlayerGui:GetTopbarTransparency` / `SetTopbarTransparency` ; `wait`, `spawn`, `delay` (→ `task.*`). `IgnoreGuiInset` est legacy : utiliser `ScreenInsets`. Selene (std roblox) en signale une partie.
- **Images** : pas de service tiers. Icônes par `search_asset` puis `insert_asset` (Creator Store, inventaire) ; relire l'id d'image réel sur l'instance insérée (`inspect_instance`) puis la supprimer. `upload_image` n'accepte que des URL HTTP ; `store_image` sert de référence aux outils de génération, son usage dans un ImageLabel n'est pas documenté. 9-slice : `ScaleType = Slice` + `SliceCenter` sur un asset existant. EditableImage : clic manuel « Allow Mesh / Image APIs » (Experience Settings > Security), à éviter.
- **Polices** : toujours `FontFace` (`Font.fromName("BuilderSans", Enum.FontWeight.Bold)`), jamais `Font`. Variantes ludiques : FredokaOne, LuckiestGuy, Montserrat, via `UI.Theme.Creer`.
- **Champ de saisie** : pas de TextBox dans le kit ; en créer avec `UI.Creer("TextBox", …)` + jetons du thème, `ClearTextOnFocus` selon le besoin, filtrage serveur.

## Compléments
Si le plugin `roblox-dev` est installé, ses skills complètent celle-ci sans la remplacer : `roblox-dev:roblox-ui` (responsive, TweenService, CanvasGroup, ViewportFrame, game feel), `roblox-dev:roblox-security` (remotes), `roblox-dev:roblox-performance` (connexions, allocations par frame). Les utiliser, ne pas les recopier.
