---
name: vfx-roblox
description: Crée, règle et vérifie des effets visuels Roblox (particules, Beam, Trail, lumières, éclairs) avec le kit kit/VFX (recettes Impact, Explosion, Etincelles, Aura, Ramassage, Soin, Fumee, Trainee, Rayon, Eclair, ou nouvelles recettes) et les teste dans Studio via le MCP (execute_luau, screen_capture, start_stop_play). À utiliser dès qu'un effet visuel est demandé ou à améliorer - impact, explosion, sort, aura, laser, traînée, soin, ramassage, fumée, éclair, flash, VFX synchronisé sur une animation, VFX trop lourds.
---

# Effets visuels Roblox avec kit/VFX

## Principes

- **Le client rend, le serveur valide.** Les effets sont créés par les scripts client (`VFX.Jouer`). Le serveur ne crée aucune instance visuelle (`VFX.Jouer` y lève une erreur) : il valide la demande (cooldown, droits, portée, types, NaN) puis diffuse nom de recette + cible avec `Kit.VFX.Reseau`. Sécurité gameplay : skill `roblox-dev:roblox-security` si installé.
- **Prédiction** : le joueur qui agit joue l'effet tout de suite en local ; le serveur diffuse aux autres avec `Sauf = joueur`.
- **État durable** (buff, objet piégé) : le serveur pose un attribut répliqué ; chaque client l'observe et lance/arrête l'effet (robuste au streaming et aux joueurs qui arrivent). Voir « Brancher dans le jeu ».
- **Code d'abord** : un effet = une recette Luau (fichiers synchronisés par Script Sync). Studio sert à tester, capturer, mesurer.
- Outils MCP : serveur `Roblox_Studio` (dans Claude Code : `mcp__Roblox_Studio__<outil>`). Chaque appel prend `studio_id`, obtenu avec `list_roblox_studios`.

## Mise en place (une fois par jeu)

1. Le kit doit être dans `jeux/<Jeu>/ReplicatedStorage/Kit/VFX/` (copie de `kit/VFX/`, faite par le skill `nouveau-jeu`). Après une modification de `kit/VFX/`, recopier le dossier.
2. Vérifier : `execute_luau` (`datamodel_type` = `Edit`) avec `return require(game:GetService("ReplicatedStorage").Kit.VFX:Clone()).Lister()` → liste des recettes.
3. Démo (facultatif, à retirer avant publication) : copier `kit/exemples/DemoVFX.client.luau` dans `jeux/<Jeu>/ReplicatedStorage/` et `kit/exemples/DemoVFX.server.luau` dans `jeux/<Jeu>/ServerScriptService/`. Touches : Z Impact, X Explosion, C Etincelles, V Ramassage, T Soin, N Eclair, H/J/K/L Aura/Fumee/Trainee/Rayon (bascule), G galerie, F figer, M nettoyer. Le serveur de démo diffuse une Explosion et un Soin devant le spawn toutes les 6 s.

Piège de placement (doc `scripting/locations.md`) : un `name.client.luau` (Script RunContext Client) placé dans StarterPlayerScripts ou StarterCharacterScripts s'exécute **deux fois** (original + copie). Pour un script client : `ReplicatedStorage/…/x.client.luau`, ou `x.local.luau` (LocalScript) dans un conteneur Starter. La démo contient un garde qui arrête l'original.

## API du kit

| Appel | Rôle |
|---|---|
| `VFX.Jouer(nom, cible, options?) → Poignee` | Joue une recette. `cible` : BasePart ou Attachment (l'effet suit) · Vector3 ou CFrame (point fixe, ancre dans Terrain). Cible hors Workspace : avertissement, poignée inerte. |
| `options` | `Couleur` (Color3 → dégradé clair/couleur/sombre, ou ColorSequence) · `Taille` (échelle, défaut 1) · `Intensite` (quantité, défaut 1) · `Duree` (émission des continus/temporisés) · `DureeMax` · `Vers` (2ᵉ extrémité : Rayon, Eclair) · `Normale` (axe +Y, normale du raycast) · `Parent` (l'ancre suit ce parent) · `Conserver` (aucun nettoyage auto : aperçus). |
| `poignee:Arreter(immediat?)` · `:Figer(bool)` · `:Detruire()` · `:EstActive()` | Arrêt doux (les particules finissent leur vie) ou sec ; gel d'inspection (TimeScale 0, minuteries en pause). |
| `VFX.Emettre(conteneur, multiplicateur?)` | Rafale de tous les ParticleEmitter d'un sous-arbre selon les attributs `EmitCount` / `EmitDelay` (convention communautaire, pas une API Roblox). Pour des gabarits montés dans Studio. |
| `VFX.Definir(nom, recette)` · `VFX.Existe` · `VFX.Lister` | Registre (par environnement Luau). |
| `VFX.Precharger()` | Précharge `VFX.Textures`, renvoie `{ [uri] = Enum.AssetFetchStatus }` (cède). |
| `VFX.FigerTout(bool)` · `VFX.NettoyerTout()` | Agissent sur tout ce qui porte le tag `VFX_Actif` (`VFX.TAG`), quel que soit le script. |
| `VFX.Sequences` | `Nombre({{t, v, enveloppe?}, …})`, `Couleur({{t, Color3}, …})`, `Constante`, `Fondu(entree, sortie, transparence?)`, `Echelle`, `Evaluer`, `DepuisCouleur` — validés (2–20 points, t = 0 puis 1). |
| `Reseau.Initialiser()` · `Reseau.Diffuser(nom, cible, options?, { Rayon?, Sauf?, Fiable? }) → nb joueurs` | Serveur, en jeu. Crée `ReplicatedStorage.VFX_Diffusion` (UnreliableRemoteEvent) et `VFX_DiffusionFiable` (RemoteEvent) à l'exécution. Valide tout, plafonne le débit (60/s). |
| `Reseau.Ecouter() → arrêter` | Client ; idempotent (Main.local.luau et la démo peuvent l'appeler tous deux). Revalide chaque message ; effets reçus bornés à 10 s (`Limites.DUREE_RESEAU_MAX`). |

Recettes : rafales auto-nettoyées (Impact, Explosion, Etincelles, Ramassage, Eclair 0,3 s), temporisée (Soin 1,2 s), continues jusqu'à `Arreter()` ou `Duree` (Aura, Fumee, Trainee sur BasePart/Attachment, Rayon avec `Vers` obligatoire). Une cible BasePart donne aux effets « autour » (Aura, Soin) un cylindre ajusté à la part ; une position donne une colonne invisible ; un Attachment donne une émission ponctuelle.

## Procédure

### 1. Fiche de l'effet (avant tout code)
Écrire en 6 lignes et faire valider si un point est flou : **déclencheur** (qui, quand, client/serveur, prédit ?) · **cible** (point + normale, part qui bouge, entre deux points) · **timing** anticipation / impact / dissipation en ms · **couleurs** (dominante, accent, décor derrière) · **échelle** (studs ; personnage ≈ 5 studs) · **fréquence** (simultanés, mobile) · **sensation** (sec, lourd, magique, électrique).

### 2. Choisir
1. Recette existante + options (le plus souvent suffisant).
2. Composition : plusieurs `VFX.Jouer` décalés, ex. `VFX.Jouer("Aura", main, { Duree = 0.35, Taille = 0.4 })` puis `task.delay(0.35, VFX.Jouer, "Impact", point, { Normale = n })`.
3. Nouvelle recette : `VFX.Definir` dans un module partagé du jeu (requis par le client **et** le serveur, car `Reseau.Diffuser` refuse un nom inconnu du registre serveur), ou ajout dans `kit/VFX/Recettes.luau` + nom dans `Types.NomRecette` si elle sert à tous les jeux. Voir « Écrire une recette ».

### 3. Brancher dans le jeu
Tir prédit (client) puis diffusion validée (serveur) :
```lua
-- Client (ReplicatedStorage/Combat.client.luau)
VFX.Jouer("Impact", resultat.Position, { Normale = resultat.Normal }) -- retour immédiat pour le tireur
demandeTir:FireServer(resultat.Position)

-- Serveur (ServerScriptService/Combat.server.luau)
Reseau.Initialiser()
demandeTir.OnServerEvent:Connect(function(joueur: Player, position: unknown)
	if typeof(position) ~= "Vector3" or position.Magnitude ~= position.Magnitude then return end -- type, NaN
	-- + cooldown par joueur, droit de tirer, distance au HumanoidRootPart, raycast serveur…
	-- (Diffuser revérifie types et valeurs finies, mais pas les règles du jeu)
	Reseau.Diffuser("Impact", position, nil, { Rayon = 250, Sauf = joueur })
end)
```
État durable piloté par attribut (client) :
```lua
local function suivreAura(personnage: Model)
	local poignee: VFX.Poignee? = nil
	local function maj()
		local racine = personnage:FindFirstChild("HumanoidRootPart")
		local actif = personnage:GetAttribute("VFX_Aura") == true
		if actif and poignee == nil and racine and racine:IsA("BasePart") then
			poignee = VFX.Jouer("Aura", racine)
		elseif not actif and poignee then
			poignee:Arreter()
			poignee = nil
		end
	end
	personnage:GetAttributeChangedSignal("VFX_Aura"):Connect(maj)
	maj()
end
```
Effet d'apparition et streaming : `ChildAdded`/CollectionService se déclenchent aussi au stream-in ; marquer l'entité (attribut) pour ne pas rejouer l'effet d'apparition.

### 4. Aperçu en Edit (sans playtest)
1. Choisir un point dégagé et visible (`search_game_tree` / `inspect_instance` : spawn, sol).
2. `execute_luau`, `datamodel_type` = `Edit` :
```lua
local RS = game:GetService("ReplicatedStorage")
-- Clone NON parenté : require() met en cache par instance et par environnement Luau, un clone est une
-- instance neuve donc relue (déduction raisonnable) ; non parenté, Script Sync ne l'écrit pas sur disque.
local VFX = require(RS.Kit.VFX:Clone())
local cible = CFrame.new(0, 1, -30)
local p = VFX.Jouer("Explosion", cible, { Conserver = true })
task.wait(0.12) -- instant inspecté
p:Figer(true)
local cam = workspace.CurrentCamera
local avant = { cam.CFrame:GetComponents() }
cam.CFrame = CFrame.lookAt(cible.Position + Vector3.new(14, 8, 14), cible.Position)
return avant
```
3. `screen_capture`. Lire son schéma : s'il accepte une position de caméra et une cible, les passer (prioritaire) ; sinon la caméra placée ci-dessus sert. Deux angles : face (hauteur d'œil, 12–20 studs) et plongée 45°.
4. Instants : pour une rafale, rejouer et figer à ~0,03 s (anticipation/flash), ~0,12 s (impact), ~0,5 s (dissipation) ; pour un continu, ~1 s après le lancement.
5. Nettoyer et restaurer : `execute_luau` (Edit) `local VFX = require(game.ReplicatedStorage.Kit.VFX:Clone()); workspace.CurrentCamera.CFrame = CFrame.new(table.unpack({ … })); return VFX.NettoyerTout()`, où `{ … }` reprend les 12 nombres renvoyés à l'étape 2.

Les particules émettent en Edit (documenté). Tweens de lumière et minuteries en Edit : non vérifiés ; si un flash manque à la capture, juger en jeu.

### 5. Test en jeu
1. `start_stop_play` (démarrer), puis `get_studio_state` jusqu'à ce que les datamodels `Client` et `Server` soient disponibles.
2. Déclencher par le vrai chemin (`user_keyboard_input` sur les touches du jeu ou de la démo, `character_navigation`, `user_mouse_input`), ou côté serveur `execute_luau` (`Server`) : `require(game.ReplicatedStorage.Kit.VFX.Reseau).Diffuser("Explosion", Vector3.new(0, 1, -30))` (un client doit écouter), ou côté client `execute_luau` (`Client`) avec le bloc du §4 (positions près de `game.Players.LocalPlayer.Character`).
3. Figer et cadrer depuis `execute_luau` (`Client`) : `p:Figer(true)` dans l'appel qui a lancé l'effet, sinon `VFX.FigerTout(true)` (ou touche F de la démo via `user_keyboard_input`) ; puis `local cam = workspace.CurrentCamera ; cam.CameraType = Enum.CameraType.Scriptable ; cam.CFrame = CFrame.lookAt(oeil, cible) ; cam.Focus = CFrame.new(cible)`.
4. `screen_capture` (vue Client : les effets client n'existent pas dans la vue Serveur ; si la capture montre la vue serveur, bascule Client/Server de l'onglet Test, clic manuel).
5. `get_console_output` : aucune erreur, aucun avertissement `[VFX]` (cible hors Workspace, option inconnue, débit).
6. Restaurer `cam.CameraType = Enum.CameraType.Custom`, `VFX.NettoyerTout()`, `start_stop_play` (arrêter). Après une modification du kit, relancer le playtest (on suppose que Script Sync n'atteint pas la session en cours).
Variante : `subagent` type `playtest` pour un scénario long (déplacements, enchaînements).

### 6. Itérer

| Symptôme sur la capture | Réglage |
|---|---|
| Invisible | Racine taguée `VFX_Actif` présente (`inspect_instance`) ? Parent dans Workspace ? Lifetime > 0, Transparency < 1, EmitCount/Rate > 0 ? Beam : 2 Attachments dans Workspace ? Lumière : budget de 8 atteint ? |
| Uniforme, « numérique » | Enveloppes sur Size, plages Lifetime/Speed, Rotation (0, 360), RotSpeed. |
| Apparition/disparition brutale | Fondu de Transparency au début et à la fin (`Sequences.Fondu`). |
| Délavé, blanc, sature | Additif cumulé : baisser LightEmission, le nombre de couches, Brightness ; couleurs plus saturées. |
| Perdu sur fond clair ou ciel | Couche de base non additive (LightEmission 0, couleur plus sombre) derrière (ZOffset négatif). |
| Mou | Impact plus court (Lifetime 0,08–0,15), Speed plus haute + Drag plus fort, flash de lumière plus bref. |
| Chargé, illisible | Moins de composants, moins d'EmitCount, particules plus grosses mais moins nombreuses. |
| Anneau vertical | Dans `Recettes.luau`, `SpreadAngle` de l'anneau : `Vector2.new(0, 180)` au lieu de `(180, 0)`. |

Changer une valeur à la fois, recapturer au même instant et au même angle, comparer.

### 7. Mesurer (en relatif : Studio fait tourner client et serveur, chiffres faussés)
`execute_luau` (`Client`), avant / pendant / après l'effet :
```lua
local Stats = game:GetService("Stats")
local compo = game:GetService("SceneAnalysisService"):GetTriangleCompositionAsync()
local passes = {}
for _, passe in compo.Children do passes[passe.Name] = passe.Sizes end -- Particles, Transparent…
return {
	drawcalls = Stats.SceneDrawcallCount, triangles = Stats.SceneTriangleCount,
	gpu = Stats.RenderGPUFrameTime, cpu = Stats.RenderCPUFrameTime, passes = passes,
	particulesMo = if Stats.MemoryTrackingEnabled then Stats:GetMemoryUsageMbForTag(Enum.DeveloperMemoryTag.GraphicsParticles) else -1,
	effetsActifs = #game:GetService("CollectionService"):GetTagged("VFX_Actif"),
}
```
Après la fin de l'effet : `effetsActifs` revient à 0 ; `GetInstanceCompositionAsync()` sans ParticleEmitter résiduel ; `GetUnparentedInstancesAsync()` sans fuite. Repères indicatifs (doc) : 60 FPS = 16,67 ms par frame ; exemple de budget < 1 000 draw calls.

### 8. Synchroniser avec une animation
Marqueurs d'animation (création et nommage : skill `animation-roblox`), côté client :
```lua
local piste = animateur:LoadAnimation(animationAttaque) -- Animator (Humanoid:LoadAnimation est déprécié)
local liaisons = {
	piste:GetMarkerReachedSignal("Charge"):Connect(function()
		VFX.Jouer("Aura", attachementMain, { Duree = 0.3, Taille = 0.4 }) -- anticipation
	end),
	piste:GetMarkerReachedSignal("Impact"):Connect(function()
		VFX.Jouer("Impact", attachementMain, { Taille = 0.8 })
	end),
}
piste.Stopped:Once(function()
	for _, liaison in liaisons do liaison:Disconnect() end
end)
piste:Play()
```
Le marqueur donne l'instant ; l'effet doit atteindre son pic (flash) dans les 1–2 frames. Tester image par image : Figer juste après le marqueur.

## Écrire une recette
```lua
local N, C = VFX.Sequences.Nombre, VFX.Sequences.Couleur
VFX.Definir("BouleDeFeu", function(ctx: VFX.Contexte): VFX.Plan
	local feu = ctx:Teinte(C({ { 0, Color3.new(1, 1, 1) }, { 0.3, Color3.fromRGB(255, 160, 40) }, { 1, Color3.fromRGB(90, 20, 10) } }))
	local coeur = ctx:Emetteur("Coeur")
	coeur.Lifetime = NumberRange.new(0.25, 0.4)
	coeur.Speed = NumberRange.new(4, 8)
	coeur.SpreadAngle = Vector2.new(180, 180)
	coeur.Drag = 4
	coeur.Size = N({ { 0, 1.5, 0.4 }, { 1, 0 } })
	coeur.Transparency = VFX.Sequences.Fondu(0, 0.4)
	coeur.Color = feu
	coeur.LightEmission = 1
	coeur:SetAttribute("EmitCount", 24) -- rafale ; Rate > 0 = continu
	local flash = ctx:Lumiere("Flash", 0.3)
	flash.Brightness = 5
	flash.Range = 14
	flash.Color = ctx:Couleur(Color3.fromRGB(255, 160, 40))
	return {} -- ou { DureeEmission = s, DureeVie = s }
end)
```
Contrat :
- Créer chaque instance par les fabriques du contexte (`Emetteur`, `Lumiere`, `Fumee`, `Faisceau`, `Sillage`, `Attache` (attachment frère orienté), `Sous` (attachment enfant), `Ancrer` (autre cible), `Support` (part invisible pour Sphere/Cylinder)) : suivi, tag, nettoyage, filet Debris.
- Écrire pour Taille = 1 et Intensite = 1 : le moteur multiplie ensuite Size, Speed, Acceleration, Range des lumières, Width des Beam, Size/RiseVelocity des Smoke (Taille) ; EmitCount, Rate, Opacity des Smoke, Brightness (Intensite). Les positions et tailles de Support utilisent `ctx.Taille`.
- Ne jamais céder dans le corps de la recette. Logique temporelle : `ctx:Processus(function() … ctx:Attendre(s) … end)` (respecte Figer, s'arrête avec l'effet).
- Couleur principale par `ctx:Teinte(defaut)` / `ctx:Couleur(defaut)` pour que `options.Couleur` fonctionne.
- Fixer explicitement texture, LightEmission, LightInfluence (Instance.new = 0, insertion Studio = 1).
- Sphere/Cylinder seulement sur une part (`ctx:Support` ou `ctx.Part`), jamais sur un Attachment (rendu incorrect, doc).

## Aide-mémoire des propriétés

**ParticleEmitter** (parent : BasePart ou Attachment dans une part)

| Propriété | Effet | Repères |
|---|---|---|
| Rate | particules/s tant que Enabled | ≤ 400/s par émetteur, 100/s sur mobile ; viser 5–30 |
| Emit(n) | rafale immédiate, marche émetteur désactivé | 10–60 par composant |
| Lifetime | durée de vie (plage, tirée par particule) | ≤ 20 s ; impact 0,1–0,4 ; fumée 2–5 ; 0 = aucune émission |
| Speed / EmissionDirection | vitesse initiale selon la face (part) ou le +Y de l'attachment | négatif = sens inverse |
| SpreadAngle | aléa angulaire (X/Z pour Top) | (180, 180) sphère ; (180, 0) cercle |
| Acceleration | studs/s², axes monde, toutes les particules | gravité (0, −50, 0) |
| Drag | freinage exponentiel : plus haut = arrêt plus rapide ; négatif = accélère | rafales 3–10 |
| Size, Transparency, Color, Squash | séquences sur la vie ; enveloppe = aléa par particule | fondu entrée/sortie |
| LightEmission | 0 mélange normal, 1 additif (lueur) ; n'éclaire rien (PointLight pour ça) | 1 feu/magie/électricité, 0 fumée/poussière |
| LightInfluence | 0 pleine luminosité, 1 éclairé par la scène (noir dans l'ombre) | 1 pour la matière |
| Brightness | intensité émise quand LightInfluence = 0 | |
| Orientation | FacingCamera, FacingCameraWorldUp, VelocityParallel (traits, Squash négatif), VelocityPerpendicular | |
| Rotation / RotSpeed | angle initial / vitesse (degrés) | (0, 360) aléatoire |
| ZOffset | décalage de rendu vers la caméra (studs) | empiler des couches |
| Shape, ShapeStyle, ShapeInOut, ShapePartial | volume ou surface d'émission, vers l'extérieur/intérieur | Inward = aspiration (anticipation) |
| LockedToPart / VelocityInheritance | coller à la part / hériter de sa vitesse | traînée de particules |
| TimeScale | vitesse de simulation 0–1 | 0 = figé |
| Texture | image niveaux de gris, fond transparent, bords doux | défaut : étincelle |
| Flipbook* | animation de texture (Grid2x2/4x4/8x8) | ≤ 30 fps ; texture 1024×1024 (contradiction doc : tester) ; coûte de la mémoire |

- **Beam** : Attachment0/1 (tous deux dans Workspace), Width0/Width1, CurveSize0/1 (Bézier le long des axes X des attachments), Segments (≥ nb keypoints − 1, le kit l'impose), FaceCamera, Texture + TextureMode (Stretch/Wrap/Static) + TextureLength + TextureSpeed (cycles/s), Color et Transparency le long du faisceau, LightEmission, LightInfluence, Brightness (0–10000), ZOffset (anti z-fighting). Sans texture : trait uni.
- **Trail** : 2 Attachments (largeur = leur écart × WidthScale 0–1), Lifetime 0,01–20 s, MinLength/MaxLength, Color/Transparency selon l'âge, FaceCamera, TextureMode Static = empreintes ; Enabled = false laisse finir, Clear() efface. Pas de TimeScale.
- **PointLight** : enfant direct d'une BasePart ou d'un Attachment ; Range (portée), Brightness (bornée à Range), Color, Shadows (coûteux : false).
- **Smoke** : Size 0,1–100 (rendu ≈ 2× en studs), RiseVelocity −25 à 25, Opacity 0–1, Color ; pas d'Emit ; Parent = nil efface tout.
- **Highlight** (hors recettes) : 255 affichés max par client, désactivés compris ; modifier plutôt que recréer.

## Règles de design
- **Trois temps** : anticipation 0,1–0,3 s (petite lueur, aspiration Inward) → impact ≤ 0,1 s (pic de taille et de luminosité : flash + lumière) → dissipation 0,3–1,5 s (Drag, couleurs qui refroidissent et s'assombrissent, Transparency → 1).
- **Lisibilité** : taille visuelle = zone d'effet réelle ; silhouette reconnaissable ; un effet = une information ; ne pas masquer le personnage ni la cible.
- **Contraste** : l'additif ressort sur fond sombre et disparaît sur fond clair ; vérifier sur le décor réel, sinon couche non additive derrière.
- **Couleur** : une dominante + un accent ; cœur presque blanc → teinte saturée → sombre en fin de vie ; chaud = feu/danger, froid = magie/tech/glace, vert = soin, or = récompense ; garder une palette constante par élément de gameplay.
- **Variation** : jamais deux particules identiques (enveloppes, plages, rotation).
- **Accessibilité** : le kit respecte « Réduire les animations » (éclair : 1 flash au lieu de 3, lumières ×0,5) ; au plus 3 flashs par seconde.

## Règles de performance
- Rendu client uniquement ; réseau : nom + cible (≤ 1000 octets en UnreliableRemoteEvent).
- Rate bas, rafales courtes, Lifetime court. Taille à l'écran = fill-rate ; superpositions transparentes = overdraw : peu de grosses particules plutôt que beaucoup de petites empilées.
- Ne jamais modifier les propriétés d'un ParticleEmitter à chaque frame (impact « dramatique » selon la doc) : passer par les séquences. TweenService : lumières, Beam, parts, côté client seulement.
- Lumières : Shadows = false, Range courte, budget de 8 lumières d'effet (`Limites.LUMIERES_MAX`, au-delà elles restent éteintes).
- Nettoyage : rafales détruites automatiquement (+ filet Debris si le script meurt) ; continus : `Arreter()` ou `Duree` obligatoire (pas de filet sans durée). Vérifier `GetTagged("VFX_Actif")` → 0.
- Réutiliser les mêmes textures ; flipbooks coûteux en mémoire (désactivés sur les clients à court).
- Qualité graphique : capturer en qualité basse et haute (`settings().Rendering.EditQualityLevel` par `execute_luau` Edit si autorisé, sinon clic manuel).
- Grandes zones (pluie, neige) : grille d'émetteurs, plafonds bas sur mobile.

## Textures
- Intégrée confirmée : `rbxasset://textures/particles/sparkles_main.dds` (`VFX.Textures.Etincelle`, défaut des recettes).
- Emplacements facultatifs de `kit/VFX/Textures.luau` : `Fumee`, `Halo`, `Croix`, `Trainee`, `Faisceau` (nil = repli : Smoke intégré, Etincelle ou couleur unie). À remplir dans la copie du jeu, ou à l'exécution côté client avant le premier effet.
- Autres textures locales : lister le dossier content de Studio (Bash) — Windows `ls "$LOCALAPPDATA"/Roblox/Versions/*/content/textures/particles/`, macOS `ls /Applications/RobloxStudio.app/Contents/Resources/content/textures/particles/` → URI `rbxasset://textures/particles/<fichier>`. Présence identique chez les joueurs (mobile) non garantie : prototypes seulement.
- Candidats des tutoriels officiels (assets Roblox modérables : valider avant usage) : cercle flou pour fumée `3845808160`, fumée `5833235272`, cercle `6711256324`, cercle 2 `5857892330`, étincelle `5833323391`, étincelle électrique `6101261905`, étoiles `5860841663` / `6772783963` / `5860841737`, spirale `5857851812`, cœur `5857851618`, griffure `5857892405`, trace `5857931724`, flare `8983307836`, poussière `14302399641`, braises `17581858560`, brume `16830667309`, fumée épaisse `16830673704`, gouttelettes `17082061238` ; Beam : laser `6060542021`, eau `16808804567`, écume `4787437624`, croûte de lave `17023930265`. Format : `rbxassetid://<id>`.
- Valider : `execute_luau` (Client ou Edit) `local VFX = require(game.ReplicatedStorage.Kit.VFX:Clone()); VFX.Textures.Fumee = "rbxassetid://3845808160"; return VFX.Precharger()` → `Success`, puis capture d'une recette qui l'utilise.
- Texture sur mesure : rendu dans Blender par le MCP Blender (PNG niveaux de gris, fond transparent, bords flous ; flipbook 1024×1024 avec marges entre images), puis import **manuel**, puis ID retrouvé par `search_asset` (Creator Inventory). Vérifier qu'il s'agit de l'ID de l'image et non d'un Decal (non documenté pour `search_asset`).

## Limites et clics manuels
- Claude ne voit que des images fixes : figer à plusieurs instants, et demander à l'utilisateur de juger le mouvement (rythme, poids, fluidité) avant de conclure.
- `screen_capture` : noms des paramètres caméra non documentés (lire le schéma) ; comportement en jeu incertain → repli caméra Scriptable.
- `execute_luau` : persistance de l'environnement entre appels non documentée → require d'un clone, retrouver les effets par le tag `VFX_Actif`. `Figer`/`FigerTout` d'un autre environnement ne mettent pas en pause les minuteries de l'effet ; `Conserver = true` pour les aperçus.
- Mesures Studio non représentatives ; le simulateur d'appareil ne reproduit ni la limite de 100 particules/s ni la mémoire mobile.
- Anneaux (`SpreadAngle (180, 0)` sur attachment tourné) : orientation déduite de la doc, à confirmer par capture.
- Clics manuels à annoncer : import d'une texture (Asset Manager > Import, ou Toolbox > Inventory > clic droit > Copy Asset ID) ; Editor Quality Level (File > Studio Settings, rechercher « Editor Quality Level ») si le script est refusé ; bascule Client/Server pendant le test ; liaison Script Sync des services (clic droit > Script Sync > Sync to…, skill `nouveau-jeu`) ; File > Save to File pour `jeux/<Jeu>/<Jeu>.rbxlx`.
