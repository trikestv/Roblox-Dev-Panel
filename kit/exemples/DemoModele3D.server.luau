--!strict
-- Démo serveur du kit Modele3D. Copier dans jeux/<Jeu>/ServerScriptService/DemoModele3D.server.luau
-- (kit dans ReplicatedStorage.Kit.Modele3D). Ne tourne que dans Studio. Retirer avant publication.
--   1. Monte une maquette en Parts (caisse cerclée + lanterne), la prépare (Preparer.Configurer, catégorie
--      Obstacle, rangée dans ReplicatedStorage.Assets), affiche son rapport et en pose 3 copies (Dupliquer)
--      devant le spawn.
--   2. Si ReplicatedStorage.Modeles3D contient des modules exportés par exporter_luau.py, pose une ancre par
--      module (PoserAncre : collision Box invisible). Le visuel n'apparaît que si un script client appelle
--      Modele3D.SuivreAncres() (voir la skill modele-3d-blender) : le serveur ne crée jamais d'EditableMesh.
-- Résultat attendu dans la console : « [DemoModele3D] … » + le rapport ; à vérifier par screen_capture.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

if not RunService:IsStudio() then
	return
end

-- Chemin sans « :: ModuleScript » : luau-lsp ne résout pas un require dont l'argument est casté (type du module
-- perdu, « Unknown require » en strict), et ce cast est inutile (require est typé require(target: any)).
local moduleKit = ReplicatedStorage:WaitForChild("Kit"):WaitForChild("Modele3D")
local Modele3D = require(moduleKit)

local NOM_MAQUETTE = "DemoCaisse"
local ESPACEMENT = 8 -- studs entre les copies

-- Repère au sol devant le spawn (avant = -Z du spawn).
local function origine(): CFrame
	local apparition = Workspace:FindFirstChildWhichIsA("SpawnLocation", true)
	if apparition and apparition:IsA("SpawnLocation") then
		return apparition.CFrame * CFrame.new(0, apparition.Size.Y / 2, -20)
	end
	return CFrame.new(0, 0, -20)
end

local function bloc(
	parent: Instance,
	nom: string,
	taille: Vector3,
	cframe: CFrame,
	couleur: Color3,
	matiere: Enum.Material
)
	local p = Instance.new("Part")
	p.Name = nom
	p.Size = taille
	p.CFrame = cframe
	p.Color = couleur
	p.Material = matiere
	p.Anchored = false -- volontairement non ancré : Preparer doit corriger
	p.Parent = parent
end

-- Maquette posée au-dessus de l'origine du monde, dans un Folder (Preparer le convertit en Model).
local function monterMaquette(): Folder
	local dossier = Instance.new("Folder")
	dossier.Name = NOM_MAQUETTE
	local bois = Color3.fromRGB(150, 104, 62)
	local fer = Color3.fromRGB(90, 92, 98)
	bloc(dossier, "Corps", Vector3.new(4, 4, 4), CFrame.new(0, 2, 0), bois, Enum.Material.WoodPlanks)
	bloc(dossier, "CerclageBas", Vector3.new(4.2, 0.4, 4.2), CFrame.new(0, 0.8, 0), fer, Enum.Material.Metal)
	bloc(dossier, "CerclageHaut", Vector3.new(4.2, 0.4, 4.2), CFrame.new(0, 3.2, 0), fer, Enum.Material.Metal)
	bloc(
		dossier,
		"Lanterne",
		Vector3.new(0.8, 1.2, 0.8),
		CFrame.new(1.2, 4.6, 1.2),
		Color3.fromRGB(255, 200, 90),
		Enum.Material.Neon
	)
	dossier.Parent = Workspace
	return dossier
end

local function demoPreparation()
	local ancien = ReplicatedStorage:FindFirstChild("Assets")
	local dejaRange = ancien and ancien:FindFirstChild(NOM_MAQUETTE)
	if not dejaRange then
		local resultat = Modele3D.Configurer(monterMaquette(), {
			Categorie = "Obstacle",
			Nom = NOM_MAQUETTE,
			Pivot = "Base",
			Destination = "ReplicatedStorage",
			Remplacer = true,
		})
		print(`[DemoModele3D] préparé : {resultat.Chemin}`)
		for _, m in resultat.Modifications do
			print(`  - {m}`)
		end
		print(Modele3D.Rapport.Texte(resultat.Rapport))
	end
	local base = origine()
	for i = -1, 1 do
		local copie = Modele3D.Dupliquer(NOM_MAQUETTE, base * CFrame.new(i * ESPACEMENT, 0, 0))
		copie.Name = `{NOM_MAQUETTE}_{i + 2}`
	end
	print(`[DemoModele3D] 3 copies posées devant le spawn (pivot à la base, posées au sol)`)
end

local function demoAncres()
	local dossier = ReplicatedStorage:FindFirstChild("Modeles3D")
	if not dossier then
		print("[DemoModele3D] pas de ReplicatedStorage.Modeles3D : étape ancres ignorée")
		return
	end
	local base = origine() * CFrame.new(0, 0, -12)
	local x = 0
	for _, module in dossier:GetChildren() do
		if module:IsA("ModuleScript") then
			local ok, erreur = pcall(function()
				local infos = Modele3D.MeshDepuisDonnees.Infos(module)
				Modele3D.PoserAncre(module, base * CFrame.new(x, 0, 0), { Nom = `Ancre_{infos.nom}` })
				print(`[DemoModele3D] ancre {infos.nom} : {infos.nbTriangles} triangles, taille {infos.taille}`)
				x += math.max(infos.taille.X, 2) + 4
			end)
			if not ok then
				warn(`[DemoModele3D] {module.Name} ignoré : {erreur}`)
			end
		end
	end
end

demoPreparation()
demoAncres()
