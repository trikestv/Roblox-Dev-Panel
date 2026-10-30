---
name: modele-3d-blender
description: Crée, importe, prépare et vérifie des modèles 3D pour Roblox - génération Studio (generate_procedural_model, generate_mesh, generate_material), modélisation scriptée dans Blender via le MCP Blender (kit/blender/modele - générateurs low-poly caisse, baril, rocher, arbre, clôture, pilier, mur avec porte ou fenêtre, nettoyage, inspection, export FBX), mesh exporté en données Luau (EditableMesh), assets du Creator Store (search_asset, insert_asset), puis préparation dans Studio avec kit/Modele3D (collisions, ancrage, pivot, rangement, rapport). À utiliser dès qu'un objet 3D, un prop, un décor, un bâtiment, un arbre, un rocher, un meuble ou un asset importé est demandé, ou pour corriger un modèle trop grand, mal orienté, trop lourd, qui tombe au lancement ou dont les collisions coûtent cher.
---

# Modèles 3D : Blender, génération Studio, kit Modele3D

## Règles

- **1 unité Blender = 1 stud** (Unit System = None), 1 stud = 0,28 m [physics/units.md], avatar ≈ 5 studs (5 à 6,5 en proportions humanoïdes). Porte ≈ 4 × 7 studs, marche ≈ 1 stud (repères du kit).
- **Un objet Blender = un MeshPart**, un seul matériau par mesh, une seule couche UV en 0..1, pas de n-gon, mesh étanche, **≤ 20 000 triangles par mesh** [art/modeling/specifications.md] ; viser 500 à 5 000 pour un prop, 10 000 max pour un objet « héros ».
- **Origine en bas au centre**, objet à l'origine du monde, avant tourné vers **-Y** dans Blender (vue Front) : il arrive avec le pivot à la base, tourné vers -Z (LookVector) dans Studio.
- **Noms ASCII stables** (`Caisse_Bois`, pas d'accent ni d'espace) : le Reimport apparie les meshes par nom [art/modeling/reimport.md]. Suffixes réservés : `_Att` devient un Attachment, `_OuterCage`/`_InnerCage` des cages [parts/meshes.md].
- **Un mesh unique importé une fois**, puis dupliqué (`Modele3D.Dupliquer`) : les copies partagent un draw call [performance-optimization/improve.md].
- **Rien n'est fini sans vérification** : rapport + captures sous plusieurs angles + comparaison avec un avatar (section Vérification).
- Avant une modification lourde dans Studio (remplacement, suppression, `RetirerScripts`), dire ce qui change et attendre l'accord.
- Outils : Studio = serveur `Roblox_Studio` (`mcp__Roblox_Studio__<outil>`, chaque appel prend `studio_id` de `list_roblox_studios`). Blender = serveur `blender` (`mcp__blender__execute_blender_code`, `get_objects_summary`, `get_screenshot_of_window_as_image` ; noms à confirmer avec `/mcp`). Si Blender ne répond pas : l'add-on MCP doit être démarré (skill `verifier-setup`).

## Choisir la méthode

| Méthode | Quand | Points forts | Limites | Clics manuels |
|---|---|---|---|---|
| **(a)** `generate_procedural_model` (+ `wait_job_finished`) | Blockout, props géométriques paramétrables (table, étagère, tour, pont), objets à varier | ProceduralModel en Parts : persistant, éditable (attributs + code du générateur), aucune import | Formes en primitives seulement ; 50 modèles / 24 h glissantes [assistant/guide.md] | Aucun |
| **(b)** `generate_mesh` | Forme organique ou texturée unique (statue, créature, champignon, meuble orné) | MeshPart texturé par IA, Part de bornage pour la taille, max triangles réglable (10 000 par défaut) | Topologie et texture non maîtrisées, paramètres du MCP non documentés (lire le schéma de l'outil) | Aucun |
| **(c)** Blender scripté + FBX + Import | Props low-poly maîtrisés, kits de décor modulaires, tout ce qui doit être exact (dimensions, pivot, vertex colors) | Contrôle total, rejouable, versionné, Reimport sans dialogue | Import initial manuel | **File > Import** (1 par fichier), puis Reimport |
| **(d)** Mesh en données Luau (`exporter_luau.py` + `MeshDepuisDonnees`) | Aperçu instantané en Edit, décor client généré, itérations rapides sans clic | Zéro clic (Script Sync), modifiable par code | Non sauvegardé avec le place, invisible des clients s'il est créé côté serveur, 20 000 tris / 60 000 sommets, budget mémoire client non chiffré | Allow Mesh / Image APIs (jeu publié, une fois) |
| **(e)** Creator Store (`search_asset` → `insert_asset`) | Objet générique déjà existant (lampadaire, voiture, arbre réaliste) | Immédiat | Qualité et budget variables, **scripts potentiellement malveillants** | Aucun |

Ordre par défaut : (a) pour un objet en blocs ; (c) dès que la forme, le pivot ou le budget comptent ; (b) pour l'organique ; (d) pour prévisualiser (c) sans clic ou pour du décor client ; (e) si l'utilisateur veut un asset tout fait.

## Mise en place (une fois par jeu)

1. Le kit doit être dans `jeux/<Jeu>/ReplicatedStorage/Kit/Modele3D/` (copie de `kit/Modele3D/` par la skill `nouveau-jeu` ; recopier après modification du kit).
2. Vérifier : `execute_luau` (`datamodel_type` = `Edit`) :
   ```lua
   local M = require(game:GetService("ReplicatedStorage").Kit.Modele3D:Clone())
   local essai = Instance.new("Part")
   local texte = M.Rapport.Texte(M.Analyser(essai))
   essai:Destroy()
   return texte
   ```
3. Blender : `mcp__blender__execute_blender_code` avec le chargeur ci-dessous et `print(m["configurer_scene"]())` (nettoyer.py) : Unit System None, degrés, échelle 1 [art/blender.md, Configure units].
4. Dossiers : sources 3D dans `jeux/<Jeu>/assets/` (non synchronisé : aucun service ne porte ce nom), modules de données dans `jeux/<Jeu>/ReplicatedStorage/Modeles3D/`.

### Charger un script du kit dans Blender

`<RACINE_PANEL>` (même notation que les scripts Python du kit) = chemin absolu du panel (dossier de travail de Claude Code, ex. `C:/Dev/Roblox-Dev-Panel`). Chaque appel `execute_blender_code` :
```python
import runpy, json
m = runpy.run_path(r"<RACINE_PANEL>/kit/blender/modele/generateurs.py")   # renvoie les fonctions du fichier
print(json.dumps(m["caisse"]("Caisse_Bois", largeur=4, hauteur=3, profondeur=3, remplacer=True), ensure_ascii=False))
```
Toujours `print(json.dumps(...))` : le rapport revient dans la sortie de l'outil. Si `runpy` est refusé, coller le contenu du fichier puis l'appel dans le même code. Fichiers : `inspecter.py` (`inspecter`, `resume`), `nettoyer.py` (`configurer_scene`, `appliquer_transformations`, `definir_origine`, `fusionner_sommets`, `recalculer_normales`, `trianguler`, `appliquer_modificateurs`, `decimer`, `renommer`, `retirer_materiaux_inutilises`, `nettoyer_tout`), `generateurs.py`, `exporter_fbx.py` (`exporter_fbx`, `exporter_glb`), `exporter_luau.py` (`chemin_module`, `exporter_luau`).

### Require dans execute_luau

`require` exécute un module une fois par environnement Luau puis renvoie le même résultat [ModuleScript.yaml]. Après une modification synchronisée par Script Sync, requérir l'instance d'origine dans le même environnement peut donc renvoyer l'ancienne version : requérir un **clone** (`require(module:Clone())`), qui s'exécute à neuf. Un clone n'a pas de parent : ça marche pour `Kit.Modele3D` (ses enfants sont clonés avec lui) et pour un module de données pur ; pas pour un module qui remonte à `script.Parent.Parent`.

## (a) Modèle procédural Studio

1. Fiche : nom, catégorie (Decor / Obstacle / Interactif / Dynamique), dimensions en studs, pièces et paramètres voulus (« hauteur réglable », « nombre d'étagères »).
2. Facultatif : référence visuelle depuis Blender (rendu PNG 3/4, fond uni, bonne lumière, sur disque) → `store_image` → URI passée à `generate_procedural_model` [studio/mcp.md, assistant/prompt-engineering.md : vue isométrique ou 3/4, éviter le style low-poly dans l'image].
3. `generate_procedural_model` (lire son schéma au moment de l'appel ; prompt : l'objet puis ses détails et paramètres explicites) → `wait_job_finished`.
4. `search_game_tree` / `inspect_instance` pour trouver le ProceduralModel ; ses attributs pilotent la régénération (`Size`, attributs, code du `Generator`).
5. Préparer et vérifier (sections Studio et Vérification). Ne pas mettre un ProceduralModel dans un Actor ni en package [parts/procedural-models.md].

## (b) Mesh généré par IA

1. Optionnel : poser une Part de bornage à la taille voulue (execute_luau) et la sélectionner si l'outil le demande.
2. `generate_mesh` : prompt = nom de l'objet puis détails ; pas de fond, d'angle de caméra, d'éclairage ni de « 4K » [assistant/prompt-engineering.md]. Triangles max bas (1 000 à 5 000) pour un prop.
3. `inspect_instance` sur le résultat : `MeshContent` (asset persistant ou contenu objet ?), `Size`, triangles via `Rapport.Analyser(…, { CompterTriangles = true })`.
4. Découpe en parties si besoin : commande Assistant `/segment_mesh` (5 noms par passe) ou `GenerationService:SegmentMeshAsync` en Edit.
5. Surfaces : `generate_material` → appliquer `Material` + `MaterialVariant` (le MaterialVariant doit être sous MaterialService) ; « grayscale » dans le prompt = teintable [studio/material-generator.md].
6. Préparer et vérifier.

## (c) Blender scripté → FBX → Import

### Blender
1. **Fiche** (6 lignes, faire valider si flou) : nom ASCII, catégorie, dimensions studs, budget triangles, palette (3 à 5 couleurs), style.
2. **Modéliser** (`execute_blender_code`) :
   - Générateurs : `caisse`, `baril`, `rocher` (graine reproductible), `arbre` (`style="feuillu"|"sapin"`), `cloture`, `pilier`, `mur` (`ouverture=None|"porte"|"fenetre"`), `galerie()` pour tout voir. Paramètres en studs, couleurs `(r, g, b)` 0..255 ou `"#RRGGBB"`, `position=(x, y, 0)` pour aligner plusieurs objets dans Blender, `remplacer=True` pour itérer.
   - Forme sur mesure : `k = m["Constructeur"]()` puis `k.boite(cx, cy, z0, sx, sy, sz, m["couleur"]("#8a5a3a"))`, `k.revolution([(rayon, z), …], segments, [couleurs par bande])`, `k.face([k.sommet(x, y, z), …], c)`, puis `m["creer_objet"](k, "Nom", remplacer=True)` : mêmes conventions (vertex colors `Col`, matériau `M_Kit_Sommets`, UV, origine).
   - bmesh directement si besoin (API data, pas d'opérateur dépendant du contexte), en respectant les règles.
3. **Regarder** : `get_screenshot_of_window_as_image` (viewport en Solid > Color > Attribute ou Material Preview).
4. **Nettoyer** : `nettoyer_tout(["Nom"])` (modificateurs, rotation+échelle appliquées, fusion 1e-4, normales, origine BASE + objet à 0, matériaux inutilisés, noms ASCII) ; `decimer(["Nom"], triangles_cible=3000)` si trop lourd.
5. **Inspecter** : `inspecter(["Nom"])` → corriger chaque entrée de `avertissements` (étanchéité, normales, n-gons, plusieurs matériaux, UV hors 0..1, origine) jusqu'à zéro, sauf avertissement assumé et expliqué.
6. **Exporter** : `exporter_fbx(["Nom"], r"<RACINE_PANEL>/jeux/<Jeu>/assets/Nom.fbx")`. Réglages appliqués (sources dans le fichier) : collection temporaire (indépendant de la sélection), objets MESH seuls, Apply Scalings = FBX Unit Scale (`FBX_SCALE_UNITS`, sinon le modèle arrive ×100), Forward Z, Up Y, triangulé, vertex colors sRGB, Path Mode Copy + Embed Textures, Add Leaf Bones off, Bake Animation off, recentrage temporaire du groupe (base au centre, au sol). Refus si un mesh dépasse 20 000 triangles. Plusieurs objets = un Model avec plusieurs MeshParts. Facultatif : enregistrer le .blend à côté (`bpy.ops.wm.save_as_mainfile(filepath=r".../assets/Nom.blend")`).

### Studio : import (seule étape manuelle)
7. Demander à l'utilisateur : **File > Import**, choisir `jeux/<Jeu>/assets/Nom.fbx`, puis dans l'aperçu [studio/importer.md, art/blender.md] :
   - File General : Import Only As Model **on**, Upload to Roblox **on** (crée l'asset dans l'inventaire ; off seulement pour un essai jetable), Add to Workspace **on** (donne aussi au jeu la permission sur l'asset), Insert Using Scene Position **on**, Set Pivot to Scene Origin **on**, Anchored **on**.
   - File Transform : World Forward = **Front**, World Up = **Top**. File Geometry : Scale Unit = **Stud**, Merge Meshes **off**. Objet : Make Double Sided **off**, Ignore Vertex Colors **off**.
   - La première fois : menu **⋯** des presets > **Save as new** (« Claude Blender ») puis **Set as default**. Ensuite : File > Import > fichier > **Import**.
   - Mise à jour du même fichier après réexport : clic droit sur le Model > **Reimport** > **Reimport** (ou Model sélectionné + Alt+Shift+R) ; garde CollisionFidelity et RenderFidelity [art/modeling/reimport.md]. Ne pas compter sur `user_keyboard_input` pour ce raccourci.
8. Attendre la confirmation, puis `search_game_tree` (mot-clé = nom) pour trouver le Model dans Workspace.

### Studio : préparation
9. `execute_luau` (Edit) :
   ```lua
   local M = require(game:GetService("ReplicatedStorage").Kit.Modele3D:Clone())
   local r = M.Configurer(workspace.Caisse_Bois, {
   	Categorie = "Obstacle", -- Decor | Obstacle | Interactif | Dynamique
   	Pivot = "Base",
   	Destination = "ReplicatedStorage", -- ou "ServerStorage" (clones serveur seulement), "Workspace", nil
   	CompterTriangles = true,
   })
   return table.concat(r.Modifications, "\n") .. "\n" .. M.Rapport.Texte(r.Rapport)
   ```
   Profils : Decor = ancré, CanCollide/CanTouch/CanQuery false, Box ; Obstacle = ancré, collisions, Hull (`Concave = true` → Default) ; Interactif = + Touched, Default ; Dynamique = non ancré, Hull, WeldConstraint vers la PrimaryPart. Options : `Nom`, `Ancrer`, `Collision`, `PrecisionCollision` (Tunable), `Rendu`, `Ombre`, `PartiePrincipale`, `Dossier` (défaut `Assets`), `Remplacer`, `Position`, `RetirerScripts`, `Souder`, `Tag`. CollisionFidelity ne se règle qu'en Edit [TriangleMeshPart.yaml].
10. Placer des copies : `M.Dupliquer("Caisse_Bois", CFrame.new(10, 0, 5))` (pose la base au CFrame). En jeu, côté serveur : même appel dans un Script.
11. Vérification (ci-dessous), puis rappeler **File > Save to File** (aucun outil MCP ne sauvegarde).

## (d) Mesh en données Luau (EditableMesh)

1. Blender : objet nettoyé, ≤ 5 000 triangles conseillé. `chemin = m["chemin_module"](r"<RACINE_PANEL>", "<Jeu>", "Caisse_Bois")` puis `m["exporter_luau"]("Caisse_Bois", chemin)` (`couleurs="auto"|"face"|"coin"|None`, `ombrage="auto"|"plat"|"lisse"`, `normales=False`, `uvs=False`, refus au-delà de 200 Ko, 20 000 triangles ou 60 000 sommets). Le fichier écrit par Blender échappe au hook StyLua/Selene : normal.
2. Synchro : `execute_luau` (Edit) `return tostring(game:GetService("InstanceFileSyncService"):GetStatus(game.ReplicatedStorage.Modeles3D.Caisse_Bois))` (PluginSecurity, OK en Edit). Si le module n'existe pas : ReplicatedStorage n'est pas lié par Script Sync (skill `nouveau-jeu`).
3. Aperçu en Edit :
   ```lua
   local RS = game:GetService("ReplicatedStorage")
   local M = require(RS.Kit.Modele3D:Clone())
   local part, raison = M.Construire(RS.Modeles3D.Caisse_Bois:Clone(), { CFrame = CFrame.new(0, 0, -10), Parent = workspace, Apercu = true })
   return if part then `{part.Name} {part.Size}` else raison
   ```
   Capturer, comparer à la vue Blender (orientation : l'avant Blender -Y doit regarder -Z). Avant de sauvegarder : `M.MeshDepuisDonnees.NettoyerApercus()` (l'aperçu n'est pas une instance persistante).
4. En jeu : le serveur pose des ancres (collision Box invisible, taguée `Modele3D`) et chaque client construit le visuel :
   ```lua
   -- Script serveur
   Modele3D.PoserAncre(ReplicatedStorage.Modeles3D.Caisse_Bois, CFrame.new(0, 0, -10))
   -- Script client (ex. jeux/<Jeu>/ReplicatedStorage/Decor.client.luau ou StarterPlayerScripts/Decor.local.luau)
   local arreter = Modele3D.SuivreAncres() -- un EditableMesh par module, partagé par toutes les ancres ; un seul script client l'appelle (deux appels = visuels en double)
   ```
   Aucun gameplay ne dépend de la géométrie client (visuel sans collision ; la collision est l'ancre). Repli automatique : bloc gris si l'EditableMesh est impossible.
5. Annoncer le clic manuel pour un jeu publié : **Experience Settings > Security > Allow Mesh / Image APIs** (ou Creator Dashboard > Configure > Settings > Enable Mesh / Image APIs), une fois, après lecture des Terms of Use [EditableMesh.yaml].
6. Persister un tel mesh (asset) passe par `AssetService:CreateAssetAsync`, réservé aux plugins locaux : non utilisé par défaut, à tester seulement avec l'accord explicite de l'utilisateur (crée un asset sur son compte). Sinon : (c).

## (e) Creator Store

1. `search_asset` (type Model, mots-clés en anglais, filtres) ; proposer 2 ou 3 candidats.
2. `insert_asset` (id numérique) → `search_game_tree` pour le retrouver.
3. `Rapport.Analyser` : lire `Scripts` en premier ; ouvrir chacun avec `script_read`. Signaux d'alerte : `require(<nombre>)`, `getfenv`, `loadstring`, chaînes obscurcies, `HttpService`, `MarketplaceService`, création d'instances dans des services. Ne pas lancer de playtest avant.
4. Avec l'accord : `Configurer(…, { Categorie = …, RetirerScripts = true })`, puis budgets (triangles, collisions coûteuses, parts) et vérification.

## Vérification (après chaque import, génération ou insertion)

1. Rapport (`Rapport.Texte`) : taille plausible en studs et en avatars, triangles ≤ budget, `CollisionsCouteuses` vide, aucune part non ancrée (sauf Dynamique), pas de script inattendu.
2. Caméras calculées sur la boîte (Edit) :
   ```lua
   local m = workspace.Caisse_Bois
   local cf, s = m:GetBoundingBox()
   local d = math.max(s.Magnitude * 1.3, 8)
   local c = cf.Position
   local function v(x: Vector3) return string.format("%.1f, %.1f, %.1f", x.X, x.Y, x.Z) end
   return "cible " .. v(c) .. " | face " .. v(c + cf.LookVector * d) .. " | 3/4 " .. v(c + (cf.LookVector + cf.RightVector + cf.UpVector * 0.6).Unit * d) .. " | dessus " .. v(c + Vector3.new(0, d, 0.01))
   ```
   `screen_capture` avec chaque position caméra et la cible. Face (-Z) : l'objet doit montrer son avant ; sinon réexporter avec `exporter_fbx(…, axe_avant="-Z")` plutôt que pivoter dans Studio.
3. Échelle : poser une Part de 2 × 5 × 1 studs nommée `Repere_Avatar` à côté (execute_luau) et capturer ; ou `start_stop_play`, `character_navigation` vers le modèle, `screen_capture`, `get_console_output` (avertissements de chargement), puis arrêter le playtest. Supprimer le repère ensuite.
4. Collisions : en playtest, marcher contre l'objet ; pour un décor, l'avatar doit passer au travers.
5. Montrer les captures et demander l'avis sur l'aspect : Claude ne juge pas seul le rendu.

## Budgets et limites

| Élément | Limite | Source |
|---|---|---|
| Triangles par mesh importé | 20 000 (au-delà : refus) ; viser 500-5 000 par prop | art/modeling/specifications.md |
| EditableMesh | 60 000 sommets, 20 000 triangles ; mémoire client limitée (non chiffrée) | EditableMesh.yaml |
| Textures | 4 096² max ; 256² pour ~5×5 studs, 512² pour 10×10, 1 024² pour 20×20 ; un seul jeu d'UV | art/modeling/texture-specifications.md |
| Taille de part | 0,001 à 2 048 studs par axe ; physique minimale 0,05 | BasePart.yaml |
| Collisions | Box/Hull pour petits et moyens objets, décor sans collision, PreciseConvexDecomposition à éviter | performance-optimization/improve.md |
| RenderFidelity | Automatic : détail max < 250 studs, moyen 250-500, bas au-delà ; Precise coûteux | MeshPart.yaml |
| Draw calls | Meshes identiques + même SurfaceAppearance/texture/matériau = un draw call | improve.md |
| generate_procedural_model | 50 modèles / 24 h glissantes | assistant/guide.md |
| Module de données | 200 Ko max (choix du kit : limite de source non documentée) | exporter_luau.py |

## Nommage

- Blender : objets et meshes `Theme_Objet` en ASCII (`Village_Puits`, `Caisse_Bois`) ; variantes `_A`, `_B` ; attachments `Nom_Att` ; matériau partagé `M_Kit_Sommets`, attribut couleur `Col`, UV `UVMap`.
- Fichiers : `jeux/<Jeu>/assets/<Nom>.fbx` (+ `.blend`, textures `<Nom>_Color.png`, `_Normal`, `_Rough`, `_Metal`, `_Emissive` reconnues par le Reimport) ; données `jeux/<Jeu>/ReplicatedStorage/Modeles3D/<Nom>.luau`.
- Studio : modèles maîtres dans `ReplicatedStorage.Assets` (client et serveur) ou `ServerStorage.Assets` (serveur seul), copies dans Workspace `<Nom>_<n>` ; ancres EditableMesh taguées `Modele3D` avec l'attribut `Maillage` = nom du module.

## Dépannage

| Symptôme | Cause probable | Correction |
|---|---|---|
| Modèle ×100 trop grand | Export FBX par défaut (`FBX_SCALE_NONE`) | `exporter_fbx` (FBX Unit Scale) ; Scale Unit = Stud à l'import |
| Objet de dos ou couché | Axes | Forward Z / Up Y à l'export, World Forward Front / Up Top à l'import ; sinon `axe_avant="-Z"` |
| Tombe au lancement | Import non ancré (défaut) | `Configurer` (catégorie ≠ Dynamique) |
| Faces invisibles ou trous | Normales inversées, mesh non étanche | `recalculer_normales`, `inspecter` (`topologie`) ; DoubleSided seulement pour des cartes (feuilles) |
| Couleurs absentes | Ignore Vertex Colors coché, attribut couleur absent ou multiple, MeshPart.Color non blanc | Décocher, un seul attribut `Col`, Color = blanc |
| Pivot au mauvais endroit | Origine Blender ou objet hors origine | `definir_origine(mode="BASE", placer_a_zero=True)` ; `Configurer(…, { Pivot = "Base" })` |
| Reimport ne met pas à jour | Noms changés entre deux exports | Garder les noms ; sinon nouvel import |
| Résultat d'execute_luau périmé | Cache de `require` | `require(module:Clone())` |
| `Construire` renvoie nil | API désactivée (jeu publié) ou budget mémoire | Toggle Allow Mesh / Image APIs ; réduire triangles et nombre de meshes uniques |
| Damier cyan/magenta chez les clients | EditableMesh créé côté serveur | `PoserAncre` serveur + `SuivreAncres` client |

## Clics manuels à annoncer

1. File > Import + Import, une fois par fichier (puis clic droit > Reimport > Reimport, ou Alt+Shift+R).
2. Preset d'import « Claude Blender » : Save as new + Set as default, la première fois.
3. Allow Mesh / Image APIs, une fois par jeu publié utilisant (d).
4. File > Save to File après les changements dans Studio.
