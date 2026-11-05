--!strict
-- MeshDepuisDonnees : reconstruit un mesh exporté par kit/blender/modele/exporter_luau.py (module de données
-- DonneesMaillage, synchronisé par Script Sync sans aucun clic) en EditableMesh puis en MeshPart.
--
-- Où l'utiliser :
--   - Edit (execute_luau) : aperçu immédiat d'un mesh Blender, marqué Apercu ; non sauvegardé avec le place
--     (EditableMesh hérite d'Object, pas d'Instance) : NettoyerApercus avant File > Save to File.
--   - Client (LocalScript) : décor visuel via SuivreAncres ; le serveur ne pose que des ancres (PoserAncre),
--     qui servent aussi de collision Box.
--   - Jamais pour un MeshPart serveur visible des clients : « do not use EditableImage or EditableMesh as Content
--     on the server on an Instance that can replicate to clients » [Content.yaml] -> erreur levée.
-- Limites [EditableMesh.yaml] : 60 000 sommets, 20 000 triangles ; budget mémoire client non chiffré
-- (CreateEditableMesh renvoie nil s'il est épuisé) ; en jeu publié, activer une fois Experience Settings >
-- Security > Allow Mesh / Image APIs (clic manuel). Pour un asset persistant : export FBX + File > Import.

local AssetService = game:GetService("AssetService")
local CollectionService = game:GetService("CollectionService")
local EncodingService = game:GetService("EncodingService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Types = require(script.Parent.Types)

type DonneesMaillage = Types.DonneesMaillage
type OptionsConstruction = Types.OptionsConstruction
type OptionsAncre = Types.OptionsAncre
type OptionsSuivi = Types.OptionsSuivi

export type Infos = {
	nom: string,
	nbSommets: number,
	nbTriangles: number,
	taille: Vector3,
	champs: { string },
}

local MeshDepuisDonnees = {}

MeshDepuisDonnees.VERSION = 1
MeshDepuisDonnees.SOMMETS_MAX = 60000 -- [EditableMesh.yaml Limitations]
MeshDepuisDonnees.TRIANGLES_MAX = 20000 -- [EditableMesh.yaml Limitations]
MeshDepuisDonnees.TAG = "Modele3D" -- tag CollectionService des ancres
MeshDepuisDonnees.ATTRIBUT = "Maillage" -- nom du module de données (ancres et MeshParts construits)
MeshDepuisDonnees.ATTRIBUT_ECHELLE = "Echelle"
MeshDepuisDonnees.ATTRIBUT_APERCU = "Modele3D_Apercu"

type Entree = { Mesh: EditableMesh, Refs: number }

-- Un EditableMesh par table de données (module requis = même table), partagé par plusieurs MeshPart
-- (multi-référencement documenté : CreateMeshPartAsync accepte plusieurs fois le même Content).
local cache: { [DonneesMaillage]: Entree } = {}

local function entier(v: any, mini: number, maxi: number): boolean
	return type(v) == "number" and v == math.floor(v) and v >= mini and v <= maxi
end

-- Vérifie la structure (pas le contenu base64, décodé à la construction). Renvoie (données, nil) ou (nil, raison).
function MeshDepuisDonnees.Valider(valeur: unknown): (DonneesMaillage?, string?)
	if type(valeur) ~= "table" then
		return nil, "table attendue"
	end
	local d = valeur :: any
	if d.version ~= MeshDepuisDonnees.VERSION then
		return nil, `version {tostring(d.version)} non gérée (attendue : {MeshDepuisDonnees.VERSION})`
	end
	if type(d.nom) ~= "string" or d.nom == "" then
		return nil, "nom manquant"
	end
	if not entier(d.nbSommets, 3, MeshDepuisDonnees.SOMMETS_MAX) then
		return nil, `nbSommets hors de 3..{MeshDepuisDonnees.SOMMETS_MAX}`
	end
	if not entier(d.nbTriangles, 1, MeshDepuisDonnees.TRIANGLES_MAX) then
		return nil, `nbTriangles hors de 1..{MeshDepuisDonnees.TRIANGLES_MAX}`
	end
	if typeof(d.taille) ~= "Vector3" or typeof(d.pivot) ~= "Vector3" then
		return nil, "taille et pivot doivent être des Vector3"
	end
	if type(d.positions) ~= "string" or type(d.indices) ~= "string" then
		return nil, "positions et indices (base64) obligatoires"
	end
	for _, cle in { "couleurs", "normales", "uvs", "ombrage", "modeCouleurs" } do
		if d[cle] ~= nil and type(d[cle]) ~= "string" then
			return nil, `{cle} doit être une chaîne`
		end
	end
	if d.couleurs ~= nil and d.modeCouleurs ~= "face" and d.modeCouleurs ~= "coin" then
		return nil, 'modeCouleurs doit valoir "face" ou "coin"'
	end
	if d.ombrage ~= nil and d.ombrage ~= "plat" and d.ombrage ~= "lisse" then
		return nil, 'ombrage doit valoir "plat" ou "lisse"'
	end
	return d :: DonneesMaillage, nil
end

local function resoudre(source: any, niveau: number): DonneesMaillage
	local valeur: any = source
	if typeof(source) == "Instance" then
		if not source:IsA("ModuleScript") then
			error(`Modele3D : ModuleScript ou table DonneesMaillage attendu, reçu {source.ClassName}`, niveau + 1)
		end
		-- « :: any » voulu : ModuleScript de données choisi à l'exécution, introuvable statiquement (Luau ignore la
		-- résolution d'un require(...) :: any) ; son contenu est vérifié juste après par Valider.
		valeur = require(source) :: any
	end
	local d, raison = MeshDepuisDonnees.Valider(valeur)
	if not d then
		error(`Modele3D : données invalides ({raison})`, niveau + 1)
	end
	return d
end

-- Résumé d'un module de données (sans rien construire).
function MeshDepuisDonnees.Infos(source: DonneesMaillage | ModuleScript): Infos
	local d = resoudre(source, 2)
	local champs: { string } = { "positions", "indices" }
	for _, cle in { "couleurs", "normales", "uvs" } do
		if (d :: any)[cle] then
			table.insert(champs, cle)
		end
	end
	return { nom = d.nom, nbSommets = d.nbSommets, nbTriangles = d.nbTriangles, taille = d.taille, champs = champs }
end

local function decoder(texte: string, quoi: string, octetsAttendus: number): buffer
	local ok, resultat = pcall(function(): buffer
		return EncodingService:Base64Decode(buffer.fromstring(texte))
	end)
	if not ok or typeof(resultat) ~= "buffer" then
		error(`{quoi} : base64 invalide ({tostring(resultat)})`, 0)
	end
	local b = resultat :: buffer
	if buffer.len(b) ~= octetsAttendus then
		error(`{quoi} : {buffer.len(b)} octets au lieu de {octetsAttendus}`, 0)
	end
	return b
end

local function triplesParFace(ids: { number }): { { number } }
	local res: { { number } } = table.create(#ids)
	for i, id in ids do
		res[i] = { id, id, id }
	end
	return res
end

local function triplesParCoin(ids: { number }, nbTriangles: number): { { number } }
	local res: { { number } } = table.create(nbTriangles)
	for t = 0, nbTriangles - 1 do
		res[t + 1] = { ids[t * 3 + 1], ids[t * 3 + 2], ids[t * 3 + 3] }
	end
	return res
end

local function fini(x: number): boolean
	return x == x and math.abs(x) < 1e6
end

-- Remplit un EditableMesh vide avec les données (appels batch, EditableMesh.yaml Batching). Lève une erreur
-- (niveau 0) si les données sont incohérentes.
local function remplir(em: EditableMesh, d: DonneesMaillage)
	local nS, nT = d.nbSommets, d.nbTriangles

	local bPos = decoder(d.positions, "positions", nS * 12)
	local sommets: { Vector3 } = table.create(nS)
	for i = 0, nS - 1 do
		local o = i * 12
		local x, y, z = buffer.readf32(bPos, o), buffer.readf32(bPos, o + 4), buffer.readf32(bPos, o + 8)
		if not (fini(x) and fini(y) and fini(z)) then
			error(`positions : sommet {i + 1} non fini`, 0)
		end
		sommets[i + 1] = Vector3.new(x, y, z)
	end
	local idsSommets = em:BatchAdd(Enum.MeshAttribute.Vertex, sommets) :: { number }

	local bInd = decoder(d.indices, "indices", nT * 6)
	local faces: { { number } } = table.create(nT)
	local coins: { number } = table.create(nT * 3) -- index 1-based du sommet de chaque coin
	for t = 0, nT - 1 do
		local o = t * 6
		local a, b, c = buffer.readu16(bInd, o), buffer.readu16(bInd, o + 2), buffer.readu16(bInd, o + 4)
		if a >= nS or b >= nS or c >= nS or a == b or b == c or a == c then
			error(`indices : triangle {t + 1} invalide`, 0)
		end
		faces[t + 1] = { idsSommets[a + 1], idsSommets[b + 1], idsSommets[c + 1] }
		coins[t * 3 + 1], coins[t * 3 + 2], coins[t * 3 + 3] = a + 1, b + 1, c + 1
	end
	-- Ordre anti-horaire = face avant [EditableMesh.yaml Winding], conservé par l'export.
	local idsFaces = em:BatchAdd(Enum.MeshAttribute.Face, faces) :: { number }

	local normalesB64 = d.normales
	if normalesB64 then
		local bN = decoder(normalesB64, "normales", nT * 9)
		local normales: { Vector3 } = table.create(nT * 3)
		for k = 0, nT * 3 - 1 do
			local o = k * 3
			local v = Vector3.new(buffer.readi8(bN, o), buffer.readi8(bN, o + 1), buffer.readi8(bN, o + 2))
			normales[k + 1] = if v.Magnitude > 0 then v.Unit else Vector3.yAxis
		end
		local ids = em:BatchAdd(Enum.MeshAttribute.Normal, normales) :: { number }
		em:BatchSetFaceAttributes(idsFaces, triplesParCoin(ids, nT))
	elseif d.ombrage ~= "lisse" then
		-- Ombrage plat : une normale par face (sinon les faces voisines partagent la normale du sommet).
		local normales: { Vector3 } = table.create(nT)
		for t = 1, nT do
			local p1, p2, p3 = sommets[coins[t * 3 - 2]], sommets[coins[t * 3 - 1]], sommets[coins[t * 3]]
			local n = (p2 - p1):Cross(p3 - p1)
			normales[t] = if n.Magnitude > 1e-12 then n.Unit else Vector3.yAxis
		end
		local ids = em:BatchAdd(Enum.MeshAttribute.Normal, normales) :: { number }
		em:BatchSetFaceAttributes(idsFaces, triplesParFace(ids))
	end

	local couleursB64 = d.couleurs
	if couleursB64 then
		local parCoin = d.modeCouleurs == "coin"
		local n = if parCoin then nT * 3 else nT
		local bC = decoder(couleursB64, "couleurs", n * 3)
		-- Couleurs dédoublonnées : un style low-poly n'en a que quelques-unes.
		local uniques: { Color3 } = {}
		local alphas: { number } = {}
		local indexDe: { [number]: number } = {}
		local rang: { number } = table.create(n)
		for k = 0, n - 1 do
			local r, g, b = buffer.readu8(bC, k * 3), buffer.readu8(bC, k * 3 + 1), buffer.readu8(bC, k * 3 + 2)
			local cle = r * 65536 + g * 256 + b
			local idx = indexDe[cle]
			if idx == nil then
				table.insert(uniques, Color3.fromRGB(r, g, b))
				table.insert(alphas, 1)
				idx = #uniques
				indexDe[cle] = idx
			end
			rang[k + 1] = idx
		end
		-- Cast voulu : la définition de luau-lsp (dump d'API) ne déclare que (attr, data), alors qu'EditableMesh.yaml
		-- (BatchAdd, paramètre data) exige pour Color le tableau des Color3 suivi de celui des alphas (même longueur).
		local ids = (em :: any):BatchAdd(Enum.MeshAttribute.Color, uniques, alphas) :: { number }
		local attributs: { { number } } = table.create(nT)
		for t = 0, nT - 1 do
			if parCoin then
				attributs[t + 1] = { ids[rang[t * 3 + 1]], ids[rang[t * 3 + 2]], ids[rang[t * 3 + 3]] }
			else
				local id = ids[rang[t + 1]]
				attributs[t + 1] = { id, id, id }
			end
		end
		em:BatchSetFaceAttributes(idsFaces, attributs)
	end

	local uvsB64 = d.uvs
	if uvsB64 then
		local bU = decoder(uvsB64, "uvs", nT * 24)
		local uvs: { Vector2 } = table.create(nT * 3)
		for k = 0, nT * 3 - 1 do
			uvs[k + 1] = Vector2.new(buffer.readf32(bU, k * 8), buffer.readf32(bU, k * 8 + 4))
		end
		local ids = em:BatchAdd(Enum.MeshAttribute.UV, uvs) :: { number }
		em:BatchSetFaceAttributes(idsFaces, triplesParCoin(ids, nT))
	end

	-- Les attributs créés automatiquement par BatchAdd(Face) puis remplacés sont retirés.
	em:RemoveUnused()
end

-- Crée un EditableMesh rempli. Renvoie (mesh, nil) ou (nil, raison) : API désactivée en jeu publié,
-- budget mémoire épuisé, données incohérentes. L'appelant détruit le mesh (Destroy) quand il n'en a plus besoin.
function MeshDepuisDonnees.CreerEditableMesh(source: DonneesMaillage | ModuleScript): (EditableMesh?, string?)
	local d = resoudre(source, 2)
	local ok, resultat = pcall(function(): EditableMesh?
		return AssetService:CreateEditableMesh()
	end)
	if not ok then
		return nil,
			`CreateEditableMesh refusé ({tostring(resultat)}) : en jeu publié, activer Allow Mesh / Image APIs`
	end
	if resultat == nil then
		return nil, "budget mémoire EditableMesh épuisé" -- [AssetService.yaml CreateEditableMesh] nil si épuisé
	end
	local mesh = resultat :: EditableMesh
	-- Fonction anonyme : pcall(remplir, …) n'aurait qu'une valeur pour le vérificateur (remplir ne renvoie rien).
	local okRemplir, erreurRemplir = pcall(function()
		remplir(mesh, d)
	end)
	if not okRemplir then
		mesh:Destroy()
		local texte = tostring(erreurRemplir)
		-- Serveur d'une place où l'API est désactivée : la création réussit, l'écriture est refusée (vu en Studio
		-- le 2026-11-05 : « EditableMesh is not accessible. Go to the Security Tab… »).
		if string.find(texte, "not accessible", 1, true) then
			return nil,
				`{d.nom} : EditableMesh refusé ({texte}) : activer Allow Mesh / Image APIs (Paramètres d'expérience > Sécurité)`
		end
		return nil, `{d.nom} : {texte}`
	end
	return mesh, nil
end

local function acquerir(d: DonneesMaillage, partager: boolean): (EditableMesh?, string?)
	if partager then
		local entree = cache[d]
		if entree then
			entree.Refs += 1
			return entree.Mesh, nil
		end
	end
	local em, raison = MeshDepuisDonnees.CreerEditableMesh(d)
	if em and partager then
		cache[d] = { Mesh = em, Refs = 1 }
	end
	return em, raison
end

local function relacher(d: DonneesMaillage, em: EditableMesh, partager: boolean)
	local entree = cache[d]
	if partager and entree and entree.Mesh == em then
		entree.Refs -= 1
		if entree.Refs <= 0 then
			cache[d] = nil
			em:Destroy() -- libère la mémoire tout de suite [EditableMesh.yaml Destroy]
		end
		return
	end
	em:Destroy()
end

-- Construit un MeshPart ancré depuis des données (table ou ModuleScript). Cède (CreateMeshPartAsync).
-- Le pivot du MeshPart est l'origine Blender (PivotOffset) : options.CFrame y place la base de l'objet.
-- Détruire le MeshPart (Destroy) libère l'EditableMesh quand plus aucun MeshPart ne l'utilise.
function MeshDepuisDonnees.Construire(
	source: DonneesMaillage | ModuleScript,
	options: OptionsConstruction?
): (MeshPart?, string?)
	if RunService:IsRunning() and RunService:IsServer() then
		error(
			"Modele3D.Construire : interdit côté serveur en jeu (EditableMesh non répliqué) ; PoserAncre + SuivreAncres",
			2
		)
	end
	local opts: OptionsConstruction = options or {}
	local d = resoudre(source, 2)
	local echelle = opts.Echelle or 1
	if not (echelle > 0 and fini(echelle)) then
		error("Modele3D.Construire : Echelle doit être > 0", 2)
	end
	local partager = opts.Partager ~= false
	local em, raison = acquerir(d, partager)
	if em == nil then
		return nil, raison
	end
	local mesh = em
	local ok, resultat = pcall(function(): MeshPart
		return AssetService:CreateMeshPartAsync(Content.fromObject(mesh), {
			CollisionFidelity = opts.Collision or Enum.CollisionFidelity.Box,
			RenderFidelity = opts.Rendu or Enum.RenderFidelity.Automatic,
		})
	end)
	if not ok or typeof(resultat) ~= "Instance" or not resultat:IsA("MeshPart") then
		relacher(d, mesh, partager)
		return nil, `CreateMeshPartAsync a échoué : {tostring(resultat)}`
	end
	local mp = resultat :: MeshPart
	mp.Name = opts.Nom or d.nom
	mp.Anchored = true
	local collision = opts.CanCollide == true
	mp.CanCollide = collision
	mp.CanQuery = collision
	mp.CanTouch = false
	-- Couleurs de sommets multipliées par Color (documenté pour le solid modeling, parts/solid-modeling.md) : blanc.
	mp.Color = Color3.new(1, 1, 1)
	mp.Material = opts.Materiau or Enum.Material.SmoothPlastic
	mp.DoubleSided = opts.DoubleFace == true
	if echelle ~= 1 then
		mp.Size *= echelle
	end
	-- Positions centrées sur la boîte à l'export : le pivot (origine Blender) est à d.pivot du centre.
	mp.PivotOffset = CFrame.new(d.pivot * echelle)
	local cframe = opts.CFrame
	if cframe then
		mp:PivotTo(cframe)
	end
	mp:SetAttribute(MeshDepuisDonnees.ATTRIBUT, d.nom)
	if opts.Apercu then
		mp:SetAttribute(MeshDepuisDonnees.ATTRIBUT_APERCU, true)
	end
	mp.Destroying:Once(function()
		relacher(d, mesh, partager)
	end)
	mp.Parent = opts.Parent
	return mp, nil
end

-- Serveur (ou Edit) : pose une ancre invisible, ancrée, taguée, à la taille de la boîte du mesh. Elle sert de
-- collision Box (Collision ~= false) ; chaque client y accroche le visuel (SuivreAncres).
function MeshDepuisDonnees.PoserAncre(
	source: DonneesMaillage | ModuleScript,
	cframeBase: CFrame,
	options: OptionsAncre?
): Part
	local d = resoudre(source, 2)
	local opts: OptionsAncre = options or {}
	local echelle = opts.Echelle or 1
	if not (echelle > 0 and fini(echelle)) then
		error("Modele3D.PoserAncre : Echelle doit être > 0", 2)
	end
	local ancre = Instance.new("Part")
	ancre.Name = opts.Nom or d.nom
	ancre.Size = (d.taille * echelle):Max(Vector3.one * 0.05) -- taille physique minimale [BasePart.yaml Size]
	ancre.Transparency = 1
	ancre.Anchored = true
	local collision = opts.Collision ~= false
	ancre.CanCollide = collision
	ancre.CanQuery = collision
	ancre.CanTouch = false
	ancre.CastShadow = false
	ancre.PivotOffset = CFrame.new(d.pivot * echelle)
	ancre:PivotTo(cframeBase)
	ancre:SetAttribute(MeshDepuisDonnees.ATTRIBUT, d.nom)
	ancre:SetAttribute(MeshDepuisDonnees.ATTRIBUT_ECHELLE, echelle)
	ancre:AddTag(opts.Tag or MeshDepuisDonnees.TAG)
	ancre.Parent = opts.Parent or Workspace
	return ancre
end

local function blocRepli(ancre: BasePart): Part
	local bloc = Instance.new("Part")
	bloc.Name = ancre.Name .. "_Repli"
	bloc.Size = ancre.Size
	bloc.Color = Color3.fromRGB(150, 150, 150)
	bloc.Material = Enum.Material.SmoothPlastic
	bloc.Anchored = true
	bloc.CanCollide = false
	bloc.CanQuery = false
	bloc.CanTouch = false
	return bloc
end

-- Client (ou Edit pour un aperçu) : construit le visuel de chaque ancre taguée présente dans Workspace,
-- le retire quand l'ancre disparaît (streaming compris). Renvoie une fonction d'arrêt. Peut céder une fois
-- (WaitForChild du dossier Modeles3D si options.Dossier est absent).
function MeshDepuisDonnees.SuivreAncres(options: OptionsSuivi?): () -> ()
	if RunService:IsRunning() and RunService:IsServer() then
		error("Modele3D.SuivreAncres : côté client uniquement en jeu", 2)
	end
	local opts: OptionsSuivi = options or {}
	local tag = opts.Tag or MeshDepuisDonnees.TAG
	local dossier: Instance = opts.Dossier or ReplicatedStorage:WaitForChild("Modeles3D")
	local repli = opts.Repli ~= false
	local visuels: { [Instance]: BasePart } = {}
	local suivis: { [Instance]: RBXScriptConnection } = {}
	local enCours: { [Instance]: boolean } = {}
	local avertis: { [string]: boolean } = {}
	local actif = true

	local function avertir(cle: string, message: string)
		if not avertis[cle] then
			avertis[cle] = true
			warn(`[Modele3D] {message}`)
		end
	end

	local function retirer(inst: Instance)
		enCours[inst] = nil
		local connexion = suivis[inst]
		if connexion then
			connexion:Disconnect()
			suivis[inst] = nil
		end
		local visuel = visuels[inst]
		if visuel then
			visuels[inst] = nil
			visuel:Destroy()
		end
	end

	local function poser(ancre: BasePart, visuel: BasePart)
		visuel.CFrame = ancre.CFrame
		visuel.Parent = ancre
		visuels[ancre] = visuel
		suivis[ancre] = ancre:GetPropertyChangedSignal("CFrame"):Connect(function()
			visuel.CFrame = ancre.CFrame
		end)
	end

	local function ajouter(inst: Instance)
		if not actif or visuels[inst] or enCours[inst] or not inst:IsA("BasePart") then
			return
		end
		if not inst:IsDescendantOf(Workspace) then
			return
		end
		local ancre = inst :: BasePart
		local nom = ancre:GetAttribute(MeshDepuisDonnees.ATTRIBUT)
		if type(nom) ~= "string" then
			avertir("attribut", `{ancre:GetFullName()} : attribut {MeshDepuisDonnees.ATTRIBUT} manquant`)
			return
		end
		local trouve = dossier:FindFirstChild(nom)
		if trouve == nil or not trouve:IsA("ModuleScript") then
			avertir("module:" .. nom, `module de données {nom} introuvable dans {dossier:GetFullName()}`)
			return
		end
		local module = trouve :: ModuleScript
		local valeurEchelle = ancre:GetAttribute(MeshDepuisDonnees.ATTRIBUT_ECHELLE)
		local echelle = if type(valeurEchelle) == "number" and valeurEchelle > 0 then valeurEchelle else 1
		enCours[ancre] = true
		task.spawn(function()
			local visuel: BasePart? = nil
			local okRequire, donnees = pcall(function(): any
				-- « :: any » voulu : module nommé par un attribut, introuvable statiquement ; Construire le valide.
				return require(module) :: any
			end)
			if okRequire then
				-- pcall : des données invalides lèvent une erreur (resoudre) ; sans lui, l'ancre resterait « en cours ».
				local okConstruire, part, raison =
					pcall(MeshDepuisDonnees.Construire, donnees, { Nom = nom .. "_Visuel", Echelle = echelle })
				if okConstruire and part then
					visuel = part
				else
					local cause = if okConstruire then raison else tostring(part)
					avertir("construire:" .. nom, `{nom} : {cause} (repli : {repli})`)
				end
			else
				avertir("require:" .. nom, `{nom} : require a échoué ({tostring(donnees)})`)
			end
			if visuel == nil and repli then
				visuel = blocRepli(ancre)
			end
			if not actif or not enCours[ancre] then
				-- Ancre retirée (ou suivi arrêté) pendant la construction.
				if visuel then
					visuel:Destroy()
				end
				return
			end
			enCours[ancre] = nil
			if visuel then
				poser(ancre, visuel)
			end
		end)
	end

	local connexionAjout = CollectionService:GetInstanceAddedSignal(tag):Connect(ajouter)
	local connexionRetrait = CollectionService:GetInstanceRemovedSignal(tag):Connect(retirer)
	for _, inst in CollectionService:GetTagged(tag) do
		ajouter(inst)
	end

	return function()
		if not actif then
			return
		end
		actif = false
		connexionAjout:Disconnect()
		connexionRetrait:Disconnect()
		local liste: { Instance } = {}
		for inst in visuels do
			table.insert(liste, inst)
		end
		for _, inst in liste do
			retirer(inst)
		end
		table.clear(enCours)
	end
end

-- Edit : détruit les aperçus (Construire avec Apercu = true) sous `racine` (défaut Workspace). Renvoie le nombre.
function MeshDepuisDonnees.NettoyerApercus(racine: Instance?): number
	local n = 0
	for _, d in (racine or Workspace):GetDescendants() do
		if d:GetAttribute(MeshDepuisDonnees.ATTRIBUT_APERCU) == true and d.Parent then
			d:Destroy()
			n += 1
		end
	end
	return n
end

return MeshDepuisDonnees
