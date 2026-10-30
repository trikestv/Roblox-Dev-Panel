---
name: animation-roblox
description: Crée, teste, publie et branche des animations Roblox avec le kit kit/Animation - animations de personnages R15 écrites en données Luau (Sequence.Creer → KeyframeSequence), posées et retouchées dans Blender via le MCP Blender (kit/blender/animation), animations procédurales d'objets (rotation, flottement, pulsation, porte, recul) - puis les vérifie dans Studio via le MCP (execute_luau, screen_capture, start_stop_play, get_console_output). À utiliser dès qu'une animation est demandée ou à corriger - geste, emote, attaque, idle, saut, salut, marche/course/saut par défaut à remplacer, PNJ animé, événement d'animation (marqueur), objet qui tourne/flotte/s'ouvre, recul d'arme ou de caméra, animation qui ne se joue pas ou ne se réplique pas.
---

# Animations Roblox avec kit/Animation

## Principes

- **Code d'abord.** Une animation de personnage = une `DefinitionAnimation` (table Luau versionnée dans `jeux/<Jeu>/ReplicatedStorage/Animations/<Nom>.luau`). `Sequence.Creer` en fait une KeyframeSequence. Les KeyframeSequence ne se synchronisent pas sur disque : la définition est la source de vérité.
- **Claude voit des images fixes, l'utilisateur juge le mouvement.** Captures à plusieurs instants pour les poses ; fluidité, timing et « feeling » : demander à l'utilisateur de regarder le playtest.
- **Publication = un clic manuel inévitable** (aucune API ne publie une animation : `AssetService:CreateAssetAsync` ne prend pas les animations). Avant publication, tout se teste avec un ID temporaire, valable dans Studio seulement.
- **Qui joue quoi** (doc `Animator:LoadAnimation`) : personnage du joueur local → **client** (répliqué à tous) ; PNJ et modèles → **serveur** (répliqué). L'Animator doit venir du serveur.
- **Sécurité** : un marqueur (`SurMarqueur`) sert au son et aux VFX. Les dégâts et effets de jeu sont calculés par le serveur à partir de l'action qu'il a validée, jamais déclenchés par un marqueur reçu d'un client.
- Outils MCP Studio : serveur `Roblox_Studio` (`mcp__Roblox_Studio__<outil>`), chaque appel prend `studio_id` (`list_roblox_studios`). Blender : serveur `blender`, outils `execute_blender_code`, `get_screenshot_of_window_as_image` / `get_screenshot_of_area_as_image`, `get_objects_summary` (noms tirés de résumés : confirmer avec `/mcp`).

## Mise en place (une fois par jeu)

1. Le kit doit être dans `jeux/<Jeu>/ReplicatedStorage/Kit/Animation/` (copie de `kit/Animation/`, faite par `nouveau-jeu`). Lors d'une recopie du kit, **garder `Ids.luau` du jeu** (IDs publiés).
2. Vérifier : `execute_luau` (`datamodel_type` `Edit`) :
```lua
local Animation = require(game:GetService("ReplicatedStorage").Kit.Animation:Clone())
return #Animation.R15.PARTIES, Animation.Sequence.Creer(Animation.Poses.Salut):GetKeyframes()[1].Name
```
3. **Cache de `require`** : un module s'exécute une fois par environnement Luau (documenté) ; que deux appels `execute_luau` partagent un environnement n'est pas documenté. Après une modification d'un module, faire `require(module:Clone())` : le clone est une instance neuve, donc réexécutée (déduction raisonnable). Le kit ne référence ses enfants que par `script.X` / `script.Parent.X`, donc un clone non parenté de `Kit.Animation` fonctionne. Un clone non parenté n'est pas écrit sur disque par Script Sync. En playtest, relancer le playtest après une modification.
4. Démo (facultatif, à retirer avant publication) : `kit/exemples/DemoAnimation.server.luau` → `jeux/<Jeu>/ServerScriptService/` (PNJ devant le spawn : Idle + Salut toutes les 5 s, côté serveur) ; `kit/exemples/DemoAnimation.client.luau` → `jeux/<Jeu>/ReplicatedStorage/` (touches 1 Salut, 2 Attaque, 3 SautDeJoie, 4 Salut miroir, 5 Idle, 6 figer, 7 recul caméra, 8 porte, 9 salut local sur le PNJ ; pièce qui tourne, gemme qui flotte, orbe qui pulse).

## Choisir la méthode

| Besoin | Méthode | Publication |
|---|---|---|
| Objet (pièce, bonus, porte, plateforme, hélice, recul d'arme/caméra) | **Procédural** : `Animation.Procedural.*` | Aucune |
| Geste de personnage simple à moyen (salut, coup, idle, emote, saut sur place, réaction) | **Séquence Luau** : définition → `Sequence.Creer` | 1 clic |
| Mouvement riche (marche/course, combo, contraintes, IK, beaucoup de clés), retouche visuelle | **Blender** : rig R15 recréé, poses en Python, retour en définition Luau (sans clic) ou FBX (clics) | 1 clic |
| Animation existante (Creator Store, inventaire, anim Roblox) | `search_asset` / `insert_asset`, ou ID connu → `Ids.luau` ; `Sequence.Lire` pour la convertir en définition | Déjà publiée |
| Regard / main qui vise une cible en jeu | `IKControl` (doc `animation/inverse-kinematics.md`), créé là où l'anim est jouée | Aucune |

## API du kit (`ReplicatedStorage.Kit.Animation`)

| Appel | Rôle / contexte |
|---|---|
| `Animation.Creer(def, options?) → KeyframeSequence` | = `Sequence.Creer`. Partout. Options : `Modele` (hiérarchie lue sur les joints du modèle), `Hierarchie`, `ImageEnd` (dernière Keyframe nommée `End`, requis pour remplacer une anim par défaut). |
| `Animation.Miroir(def, nom?)` | Gauche ↔ droite (exact pour un rig symétrique comme le R15 standard). |
| `Sequence.IdTemporaire(clip)` | `AnimationClipProvider:RegisterAnimationClip`. **Studio seulement**, valable dans le DataModel qui l'a créé. Jamais dans `Ids.luau`. |
| `Sequence.EnTable(def)` / `Sequence.DepuisTable(t)` | Aller-retour JSON (Blender). CFrame = 12 nombres. |
| `Sequence.Lire(clip)` | KeyframeSequence existante (Animation Editor, import FBX, `AnimationClipProvider:GetAnimationClipAsync`) → définition. |
| `Sequence.AjouterMarqueurs(clip, marqueurs)` | Ajoute des KeyframeMarker à un clip (ex. importé d'un FBX). |
| `Animation.Pour(cible) → Lecteur` | Humanoid, AnimationController, Animator ou Model. Un lecteur par Animator, nettoyé à la mort / destruction. |
| `lecteur:Charger(nom, source?)` | Source : rien (→ `Ids[nom]`), ID, `Animation`, clip ou définition (ID temporaire, Studio). Réutilise une piste de même ID. |
| `lecteur:Jouer(nom, { Fondu, Poids, Vitesse, Priorite, Boucle })` · `:Arreter(nom, fondu?)` · `:ArreterTout` · `:Piste` · `:EstEnCours` | Fondu par défaut 0,1 s (`Stop(0)` peut figer des joints). |
| `lecteur:SurMarqueur(nom, marqueur, rappel)` | `GetMarkerReachedSignal`, déconnecté au nettoyage. |
| `Apercu.Rig(options?)` · `Preparer(modele)` | Rig R15 de test (`CreateHumanoidModelFromDescriptionAsync`, peut céder ou échouer en Edit) ; Animator créé, racine ancrée. |
| `Apercu.Poser(modele, source, temps)` · `Reinitialiser(modele)` | **Edit seulement** (`StepAnimations`, niveau plugin) : fige le rig à `temps` ; remet au repos et rétablit l'ancrage. |
| `Apercu.Figer(piste, temps)` · `Reprendre(piste)` | Playtest : `AdjustSpeed(0)` + `TimePosition`. |
| `Apercu.Cameras(modele)` · `DecrireCameras(modele)` | Positions/cibles Face, TroisQuarts, ProfilDroit, ProfilGauche, Dos, Dessus pour `screen_capture`. |
| `R15.HIERARCHIE` · `PARTIES` · `JOINTS` · `Articulations(modele)` · `HierarchieDe(modele)` · `Manquantes(modele)` · `Decrire(modele)` | Rig : hiérarchie, joints (Motor6D **ou** AnimationConstraint, Avatar Joint Upgrade), description JSON pour Blender. |
| `Poses.Rotation(x, y, z)` (degrés) · `Translation` · `Pose` · `Fusion` · `Melanger` · `Copier` | Aides d'écriture. Exemples gelés : `Poses.Salut`, `Attaque`, `IdleRespiration`, `SautDeJoie`. |
| `Procedural.Tourner` · `Flotter` · `Pulser` · `Porte` · `Recul` | Poignée `Arreter()` (rend l'état d'origine) ; Porte : `Ouvrir/Fermer/Basculer/EstOuverte`. |

## Workflow A — procédural (objets)

1. Décor : script **client** (chaque client anime sa copie). Porte : le **serveur** décide ; simple = `Porte` côté serveur ; fluide = attribut `Ouverte` posé par le serveur et `Ouvrir/Fermer` côté client.
2. Objets ancrés (`Anchored = true`). `Porte` : charnière = option `Charniere`, sinon pivot du Model (placer le `WorldPivot` sur la charnière) ou bord -X d'une part.
3. Tester : playtest (`start_stop_play`), `screen_capture` à deux instants, `get_console_output` sans erreur. Fluidité : demander à l'utilisateur.
```lua
local Animation = require(game:GetService("ReplicatedStorage").Kit.Animation)
local tour = Animation.Procedural.Tourner(workspace.Piece, { Vitesse = 120 })            -- deg/s
Animation.Procedural.Flotter(workspace.Bonus, { Amplitude = 0.5, Periode = 2, Rotation = 45 })
local porte = Animation.Procedural.Porte(workspace.Maison.Porte, { Angle = 100, Duree = 0.6 })
porte:Ouvrir()
Animation.Procedural.Recul(workspace.CurrentCamera, { Angle = 3, Recul = 0.15 })           -- client
```

## Workflow B — séquence générée en Luau

### 1. Fiche (avant tout code)
Geste et intention · durée · boucle ? · priorité (`Idle` attente, `Movement` locomotion, `Action`…`Action4` actions, `Core` = anims par défaut) · parties qui bougent (n'animer que celles-ci : les autres restent à la marche/idle) · marqueurs (nom, instant, usage) · rig (R15 standard ?) · qui le joue (client/serveur).

### 2. Écrire la définition
`jeux/<Jeu>/ReplicatedStorage/Animations/<Nom>.luau` (partir d'un exemple de `Poses`) :
```lua
--!strict
local Poses = require(game:GetService("ReplicatedStorage").Kit.Animation.Poses)
local R = Poses.Rotation -- Poses.Pose(rx, ry, rz, tx, ty, tz) si translation
return {
	Nom = "Coucou", Boucle = false, Priorite = Enum.AnimationPriority.Action,
	Images = {
		{ Temps = 0, Poses = { RightUpperArm = CFrame.identity, RightLowerArm = CFrame.identity }, Style = "Cubique", Direction = "EntreeSortie" },
		{ Temps = 0.3, Poses = { RightUpperArm = R(0, 0, 100), RightLowerArm = R(0, 0, 80) }, Style = "Cubique" },
		{ Temps = 0.8, Poses = { RightUpperArm = CFrame.identity, RightLowerArm = CFrame.identity } },
	},
	Marqueurs = { { Temps = 0.3, Nom = "Coucou", Valeur = "BrasLeve" } },
}
```
Règles :
- **Pose = Transform du joint relatif au repos** (identité = repos), nommée par la partie **enfant** : `LowerTorso` = joint Root (bassin, translation Y = s'accroupir/monter sur place), `UpperTorso` = taille, `Head` = cou, `RightUpperArm` = épaule…
- Sens (R15 standard, repères alignés sur le personnage, X droite, Y haut, Z arrière) : bras/jambe +X = vers l'avant ; bras droit +Z / bras gauche -Z = écarté ; coude +X = plier ; genou -X = plier ; pied +X = pointe en haut ; tête/torse +X = en arrière, +Y = tourner à gauche, +Z = incliner à gauche. Un joint enfant tourne avec son parent.
- **Donner une clé à chaque partie animée dans chaque image** : les ancêtres non clés sont écrits en Pose de structure `Weight = 0` (convention de l'exemple officiel, sémantique non documentée).
- Style vers l'image suivante : `Lineaire` (défaut), `Constant`, `Cubique`, `Rebond`, `Elastique` ; Direction au sens TweenService : `Entree` (départ lent), `Sortie` (arrivée lente), `EntreeSortie` (défaut). Le kit corrige l'inversion héritée d'`Enum.PoseEasingDirection` et remplace `Cubic` (déprécié) par `CubicV2`.
- Boucle : `Duree` > dernière image + `Boucle = true` → le kit ajoute la première pose à `Duree` (pas de saut). Sinon, dernière image = première.
- Sur place : pas de translation horizontale de `LowerTorso` (le personnage ne se déplace pas avec l'anim).

### 3. Aperçu en Edit (poses figées)
1. Rig : `search_game_tree` (Model avec Humanoid R15) ; sinon `execute_luau` (`Edit`) `require(game.ReplicatedStorage.Kit.Animation:Clone()).Apercu.Rig()` → `Workspace.RigApercu` (si échec : `insert_asset` d'un rig R15 du Creator Store, ou clic manuel Avatar > Character > R15). Contrôler `Animation.R15.Manquantes(rig)` = `{}`.
2. Pour chaque instant `t` ∈ {0, L/4, L/2, 3L/4, L} + instants des marqueurs, un appel `execute_luau` (`Edit`) :
```lua
local RS = game:GetService("ReplicatedStorage")
local Animation = require(RS.Kit.Animation:Clone())
local def = require(RS.Animations.Coucou:Clone())
local rig = workspace.RigApercu
Animation.Apercu.Poser(rig, def, 0.3)        -- hiérarchie lue sur le rig, ID temporaire
return Animation.Apercu.DecrireCameras(rig)
```
   puis `screen_capture` avec la position et la cible renvoyées (Face et ProfilDroit au minimum ; TroisQuarts pour un geste en profondeur).
3. **Toujours finir** par `execute_luau` (`Edit`) `require(game.ReplicatedStorage.Kit.Animation:Clone()).Apercu.Reinitialiser(workspace.RigApercu)` : sinon les parts déplacées sont sauvegardées dans le .rbxlx.
Si `Poser` signale `StepAnimations refusé` : passer directement au playtest (§5).

### 4. Itérer sur les poses
| Capture | Correction |
|---|---|
| Bras trop haut / trop bas | Angle Z de `…UpperArm` (droit : +Z monte) ou X (vers l'avant). |
| Avant-bras dans le mauvais plan | L'axe du coude tourne avec le bras : changer l'axe (X plie vers l'avant au repos, Z dans le plan frontal si le bras est écarté). |
| Membre qui part du mauvais côté | Signe inversé ; côté gauche = miroir du droit (`Animation.Miroir`). |
| Genou qui plie vers l'avant | Genou en -X. |
| Pieds qui flottent / s'enfoncent (accroupi, saut) | Ajuster la translation Y de `LowerTorso` avec les angles hanche/genou/pied (pied à plat : hanche + genou + pied ≈ 0). |
| Corps entier figé pendant la marche | Parties non concernées en trop dans la définition : les retirer. |
| Saut en fin de boucle | Dernière image ≠ première : utiliser `Duree` + `Boucle`. |
Changer peu de valeurs à la fois, recapturer aux mêmes instants et angles, comparer. Montrer les captures clés à l'utilisateur.

### 5. Playtest (mouvement réel, marqueurs, mélange)
1. `start_stop_play` (démarrer), `get_studio_state` jusqu'au DataModel `Client`.
2. `execute_luau` (`Client`) — environnement neuf, pas besoin de clone :
```lua
local RS = game:GetService("ReplicatedStorage")
local Animation = require(RS.Kit.Animation)
local humanoid = game.Players.LocalPlayer.Character:WaitForChild("Humanoid")
local lecteur = Animation.Pour(humanoid)
lecteur:Charger("Test", require(RS.Animations.Coucou))   -- ID temporaire enregistré dans CE DataModel
lecteur:SurMarqueur("Test", "Coucou", function(v) print("[Test] marqueur", v) end)
local piste = lecteur:Jouer("Test")
task.wait(0.5)
Animation.Apercu.Figer(piste, 0.3)
local cam = workspace.CurrentCamera
local racine = humanoid.RootPart
cam.CameraType = Enum.CameraType.Scriptable
cam.CFrame = CFrame.lookAt(racine.Position + racine.CFrame.LookVector * 8 + Vector3.new(0, 2, 0), racine.Position)
return piste.Length
```
3. `screen_capture` (vue Client), autres instants avec `Animation.Apercu.Figer(lecteur:Piste("Test"), t)`. `get_console_output` : marqueurs imprimés, aucune erreur.
4. Mélange : faire marcher (`character_navigation`) pendant l'action (bras = action, jambes = marche si seules les parties utiles sont animées). Demander à l'utilisateur de juger la fluidité en jouant (`Apercu.Reprendre`).
5. `cam.CameraType = Enum.CameraType.Custom`, `start_stop_play` (arrêter).
PNJ : même chose en `execute_luau` (`Server`) avec `Animation.Pour(workspace.PNJ.Humanoid)`. Qu'un client voie une piste serveur à ID temporaire n'est pas documenté : si le PNJ reste immobile côté client, tester la pose en `Client` sur ce PNJ (visible localement) ; après publication, l'ID publié se réplique normalement.

### 6. Publier (clic manuel) et enregistrer l'ID
1. `execute_luau` (`Edit`) : créer le clip et le sélectionner.
```lua
local RS, SS = game:GetService("ReplicatedStorage"), game:GetService("ServerStorage")
local Animation = require(RS.Kit.Animation:Clone())
local clip = Animation.Creer(require(RS.Animations.Coucou:Clone()), { ImageEnd = false }) -- true si remplace une anim par défaut
local dossier = SS:FindFirstChild("AnimationsAPublier") or Instance.new("Folder")
dossier.Name = "AnimationsAPublier"
dossier.Parent = SS
local ancien = dossier:FindFirstChild(clip.Name)
if ancien then ancien:Destroy() end
clip.Parent = dossier
pcall(function() game:GetService("Selection"):Set({ clip }) end)   -- PluginSecurity : peut échouer, sans gravité
return clip:GetFullName()
```
2. **Dire à l'utilisateur, mot pour mot** : « Dans l'Explorer : ServerStorage > AnimationsAPublier > Coucou, clic droit > **Save to Roblox** ; Title : Coucou ; Creator : **le groupe** si le jeu appartient à un groupe, sinon votre compte ; Save. Copiez l'ID affiché (ou Creator Dashboard > Development Items > Animations) et collez-le ici. »
   Si « Save to Roblox » n'apparaît pas sur le clip : Avatar > Clip Editor, sélectionner le rig, ⋯ > Load (le clip), puis ⋯ > **Publish to Roblox** (mêmes champs).
3. Écrire `"rbxassetid://<ID>"` dans `jeux/<Jeu>/ReplicatedStorage/Kit/Animation/Ids.luau` (clé = nom passé à `Charger`/`Jouer`).
4. Vérifier : `execute_luau` (`Edit`) `local ok, c = pcall(function() return game:GetService("AnimationClipProvider"):GetAnimationClipAsync("rbxassetid://<ID>") end) return ok, ok and #c:GetKeyframes()`. Puis supprimer `ServerStorage.AnimationsAPublier` (la définition reste la source).
Une anim publiée sur un compte ne se charge pas dans un jeu de groupe sans permission (Creator Dashboard > Animations > asset > Permissions) : Output affiche alors une erreur de chargement.

### 7. Brancher dans le jeu
```lua
-- Client (personnage local) : jeux/<Jeu>/StarterPlayerScripts/Combat.local.luau (LocalScript ; un .client.luau
-- dans StarterPlayerScripts s'exécuterait deux fois, original + copie)
local Animation = require(game:GetService("ReplicatedStorage").Kit.Animation)
local function surPersonnage(personnage: Model)
	local lecteur = Animation.Pour(personnage:WaitForChild("Humanoid") :: Humanoid) -- nouveau à chaque respawn
	lecteur:Charger("Attaque")                                                     -- Ids.Attaque
	lecteur:SurMarqueur("Attaque", "Impact", function() --[[ son, VFX locaux ]] end)
	-- sur l'entrée : demander au serveur (RemoteEvent) puis lecteur:Jouer("Attaque", { Fondu = 0.05 })
end
```
- Serveur pour les PNJ : `Animation.Pour(pnj.Humanoid):Jouer("IdleRespiration")` (clé de `Ids.luau`). Le serveur calcule l'impact (minuterie à partir de l'attaque validée), pas d'après un marqueur client.
- Priorités : l'action d'une priorité supérieure gagne joint par joint ; même priorité → mélange par poids. Une boucle `Idle` personnalisée bat les anims par défaut (`Core`).
- Fondus 0,1–0,3 s ; `Vitesse` < 0 joue à l'envers ; `Poids` < 1 superpose.
- `Workspace.AuthorityMode = Server` : ne pas garder de pistes entre frames (doc `server-authority`) ; `lecteur:Piste(nom)` à chaque usage.

### Remplacer marche / course / saut / idle par défaut
Publier les clips avec `ImageEnd = true` (dernière Keyframe `End`), boucle sauf saut/chute, priorité `Core`, IDs rangés dans `Ids.luau` sous les clés du tableau ci-dessous (`Course`, `Marche`, `Saut`, `Idle`, `Chute`, `Nage`, `NageAttente`, `Escalade`). Puis créer `jeux/<Jeu>/ServerScriptService/AnimationsParDefaut.server.luau` (méthode de `animation/using.md`) :
```lua
--!strict
local Players = game:GetService("Players")
local Ids = require(game:GetService("ReplicatedStorage").Kit.Animation.Ids)
-- dossier du script Animate → { Animation enfant → clé de Ids }
local REMPLACEMENTS: { [string]: { [string]: string } } = {
	run = { RunAnim = "Course" }, walk = { WalkAnim = "Marche" }, jump = { JumpAnim = "Saut" },
	idle = { Animation1 = "Idle", Animation2 = "Idle" }, fall = { FallAnim = "Chute" },
	swim = { Swim = "Nage" }, swimidle = { SwimIdle = "NageAttente" }, climb = { ClimbAnim = "Escalade" },
}
local function appliquer(personnage: Model)
	local humanoid = personnage:WaitForChild("Humanoid") :: Humanoid
	local animator = humanoid:WaitForChild("Animator") :: Animator
	for _, piste in animator:GetPlayingAnimationTracks() do
		piste:Stop(0)
	end
	local animate = personnage:WaitForChild("Animate")
	for nomDossier, animations in REMPLACEMENTS do
		local dossier = animate:FindFirstChild(nomDossier)
		for nomAnim, cle in animations do
			local anim = dossier and dossier:FindFirstChild(nomAnim)
			local id = Ids[cle]
			if anim and anim:IsA("Animation") and id and id ~= "" then
				anim.AnimationId = id
			end
		end
	end
end
local function surJoueur(joueur: Player)
	joueur.CharacterAppearanceLoaded:Connect(appliquer)
	if joueur:HasAppearanceLoaded() and joueur.Character then
		appliquer(joueur.Character)
	end
end
Players.PlayerAdded:Connect(surJoueur)
for _, joueur in Players:GetPlayers() do
	surJoueur(joueur)
end
```
Variantes d'idle : `idle.AnimationN.Weight.Value` (probabilité = poids / total). Ne pas passer par Avatar Settings > Custom Clips (réglage d'interface non scriptable). Tester : playtest, `character_navigation` (marche), `user_keyboard_input` (Space : saut), captures.

## Workflow C — Blender (MCP Blender)

Pour charger un script du kit : `execute_blender_code` avec `import runpy, json` puis `m = runpy.run_path(r"<RACINE_PANEL>/kit/blender/animation/<script>.py")` (chemin absolu du panel ; repli : coller le fichier entier).

1. **Rig identique à Studio, sans export** : `execute_luau` (`Edit`) `return game:GetService("HttpService"):JSONEncode(require(game.ReplicatedStorage.Kit.Animation:Clone()).R15.Decrire(workspace.RigApercu))` (rig au repos) → `execute_blender_code` : `m["construire_rig"](json.loads(r'''<JSON>'''), "RigR15")` (`rig_depuis_studio.py` : armature aux os nommés comme les parts, propriété `roblox_repere`, blocs témoins, Unit System None, 30 i/s). Rig FBX déjà dans Blender : `rig_r15_info.py`, `m["inspecter_rig"]("<Armature>")` (correspondance, orientation, avertissements).
2. **Poser** : `execute_luau` (`Edit`) `return HttpService:JSONEncode(Animation.Sequence.EnTable(def))` → `poser_cles.py`, `m["poser_definition"]("RigR15", json.loads(r'''<JSON>'''))` : action (quaternions + position, interpolation et easing par image, marqueurs `Nom=Valeur`). Retoucher en Python (clés, contraintes, IK Blender), regarder avec `scene.frame_set(f)` puis `get_screenshot_of_window_as_image` ; vue de face : `bpy.ops.view3d.view_axis(type="FRONT")` sous `bpy.context.temp_override(area=<VIEW_3D>, region=<WINDOW>)` (perso tourné vers -Y).
3. **Retour sans clic (défaut)** : `m["extraire_definition"]("RigR15", nom="Coucou")` (images clés ; `pas=1` si contraintes/IK) → JSON. Écrire `jeux/<Jeu>/ReplicatedStorage/Animations/Coucou.luau` :
```lua
--!strict
local RS = game:GetService("ReplicatedStorage")
local Sequence = require(RS.Kit.Animation.Sequence)
return Sequence.DepuisTable(game:GetService("HttpService"):JSONDecode([==[<JSON>]==]))
```
   puis Workflow B §3 à §7.
4. **Validation d'un nouveau rig (une fois)** : `poser_definition` puis `extraire_definition` sur `Poses.Salut` doit redonner les mêmes CFrame (aux arrondis près), et `Apercu.Poser` dans Studio doit ressembler à la capture Blender (même instant, vue de face). Sinon : orientation (`axes="-Y"`/`"+Y"`), échelle (`echelle=`), noms d'os (`correspondance={...}`).
5. **Chemin FBX (secours, clics manuels)** : `exporter_animation_fbx.py`, `m["exporter_animation"](r"<RACINE_PANEL>/jeux/<Jeu>/assets/Coucou.fbx", "RigR15", "Coucou")` (réglages Roblox : FBX Units Scale, sans os de feuille, bake sans NLA ni All Actions, Simplify 0). L'utilisateur : Avatar > Clip Editor, sélectionner le rig R15, ⋯ > Import > From File > le .fbx, root pose source = Imported Rig, Import, puis ⋯ > Save. Ensuite Claude : `Sequence.AjouterMarqueurs(clip, def.Marqueurs)` (les marqueurs ne passent pas par le FBX) et `Sequence.Lire(clip)` pour versionner la définition, puis publier (§6).

## Limites et incertitudes

- Claude juge des poses figées ; le rythme, l'élan et la lisibilité en mouvement sont validés par l'utilisateur en playtest.
- Non documenté, à vérifier sur le jeu (noter le résultat dans `jeux/<Jeu>/NOTES.md`) : niveau de sécurité d'`execute_luau` (si `StepAnimations` est refusé : aperçu en playtest) ; validité d'un ID temporaire pour les clients quand le serveur joue la piste ; effet exact de `Weight = 0` (test : `Salut` joué pendant la marche, les jambes doivent continuer à marcher) ; rigs créés en Edit par `CreateHumanoidModelFromDescriptionAsync` ; libellé du menu d'import FBX (« From File » ou « From FBX Animation ») ; hiérarchie d'os attendue par l'import FBX (Root / HumanoidRootNode).
- Avatar Joint Upgrade (défaut 2026) : joints `AnimationConstraint` au lieu de `Motor6D` ; le kit gère les deux, ne jamais chercher seulement `Motor6D`.
- Clips générés par script : pas d'`AnimationRigData` ; le reciblage Adaptive Animation vers d'autres morphologies peut ne pas s'appliquer.
- Émotes / packs Marketplace : CurveAnimation obligatoire, hors du périmètre de ce kit.
- Animation faciale (NumberPose sous `Head/FaceControls`) : non gérée par le kit.
