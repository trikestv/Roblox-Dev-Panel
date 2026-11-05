--!strict
-- Construit une KeyframeSequence à partir d'une DefinitionAnimation (données Luau versionnées), la miroite,
-- et l'enregistre en ID temporaire pour la tester dans Studio.
--
--   local clip = Sequence.Creer(Poses.Salut)                      -- KeyframeSequence (rig R15)
--   local clip2 = Sequence.Creer(def, { Modele = pnj })           -- hiérarchie lue sur les joints du modèle
--   local gauche = Sequence.Miroir(Poses.Salut, "SalutGauche")    -- même geste, côté opposé
--
-- Creer et Miroir : partout (Edit, serveur, client), sans effet de bord. IdTemporaire : Studio seulement.
--
-- Structure produite (doc Keyframe.yaml / Pose.yaml) : chaque Keyframe contient la chaîne complète des Poses
-- depuis la racine jusqu'à chaque partie clé. Pose clé : Weight = 1, CFrame = Transform voulu, easing de l'image.
-- Pose de structure (ancêtre non clé) : Weight = 0, CFrame identité, comme l'exemple officiel
-- KeyframeSequence-Instantiation (HumanoidRootPart Weight 0). Les parties jamais clés sont absentes du clip :
-- une animation de priorité plus basse (marche…) continue de les piloter.

local AnimationClipProvider = game:GetService("AnimationClipProvider")
local RunService = game:GetService("RunService")

local R15 = require(script.Parent.R15)
local Types = require(script.Parent.Types)

type DefinitionAnimation = Types.DefinitionAnimation
type Image = Types.Image
type Marqueur = Types.Marqueur
type Hierarchie = Types.Hierarchie
type OptionsSequence = Types.OptionsSequence
type Style = Types.Style
type Direction = Types.Direction
type StylePartie = Types.StylePartie

local Sequence = {}

local STYLES: { [string]: Enum.PoseEasingStyle } = {
	Lineaire = Enum.PoseEasingStyle.Linear,
	Constant = Enum.PoseEasingStyle.Constant,
	Cubique = Enum.PoseEasingStyle.CubicV2,
	Rebond = Enum.PoseEasingStyle.Bounce,
	Elastique = Enum.PoseEasingStyle.Elastic,
}

-- Enum.PoseEasingDirection a In/Out inversés par rapport à TweenService (doc PoseEasingDirection.yaml) :
-- Out = courbe appliquée dans le sens direct = départ lent (« In » de TweenService).
local DIRECTIONS: { [string]: Enum.PoseEasingDirection } = {
	Entree = Enum.PoseEasingDirection.Out,
	Sortie = Enum.PoseEasingDirection.In,
	EntreeSortie = Enum.PoseEasingDirection.InOut,
}

local function estFini(n: number): boolean
	return n == n and n ~= math.huge and n ~= -math.huge
end

local function cframeFini(cf: CFrame): boolean
	for _, composante in { cf:GetComponents() } do
		if not estFini(composante) then
			return false
		end
	end
	return true
end

local function convertirStyle(style: Style?, ou: string): Enum.PoseEasingStyle
	if style == nil then
		return Enum.PoseEasingStyle.Linear
	end
	if typeof(style) == "string" then
		local trouve = STYLES[style :: any]
		if trouve == nil then
			error(`{ou} : Style « {style} » inconnu (Lineaire, Constant, Cubique, Rebond, Elastique)`, 0)
		end
		return trouve
	end
	if typeof(style) == "EnumItem" then
		local item = (style :: any) :: EnumItem
		if item.EnumType == Enum.PoseEasingStyle then
			-- Cubic (valeur 3) est déprécié : direction inversée entre l'éditeur et le jeu.
			if item.Name == "Cubic" then
				return Enum.PoseEasingStyle.CubicV2
			end
			return (style :: any) :: Enum.PoseEasingStyle
		end
	end
	error(`{ou} : Style invalide ({typeof(style)})`, 0)
end

local function convertirDirection(direction: Direction?, ou: string): Enum.PoseEasingDirection
	if direction == nil then
		return Enum.PoseEasingDirection.InOut
	end
	if typeof(direction) == "string" then
		local trouve = DIRECTIONS[direction :: any]
		if trouve == nil then
			error(`{ou} : Direction « {direction} » inconnue (Entree, Sortie, EntreeSortie)`, 0)
		end
		return trouve
	end
	if typeof(direction) == "EnumItem" and ((direction :: any) :: EnumItem).EnumType == Enum.PoseEasingDirection then
		return (direction :: any) :: Enum.PoseEasingDirection
	end
	error(`{ou} : Direction invalide ({typeof(direction)})`, 0)
end

-- Hiérarchie retenue : options.Hierarchie > joints de options.Modele > R15.
local function hierarchieDe(options: OptionsSequence?): Hierarchie
	if options and options.Hierarchie then
		return options.Hierarchie
	end
	if options and options.Modele then
		return R15.HierarchieDe(options.Modele)
	end
	return R15.HIERARCHIE
end

type ImageNormalisee = {
	Temps: number,
	Poses: { [string]: CFrame },
	Style: Style?,
	Direction: Direction?,
	StylesParties: { [string]: StylePartie }?,
	Nom: string?,
}

-- Valide la définition et renvoie les images triées, complétées jusqu'à Duree, et la durée finale.
local function normaliser(
	def: DefinitionAnimation,
	parents: { [string]: string },
	racine: string
): ({ ImageNormalisee }, number)
	if typeof(def) ~= "table" then
		error("Définition attendue (table)", 0)
	end
	if typeof(def.Nom) ~= "string" or def.Nom == "" then
		error("Définition : Nom (texte non vide) obligatoire", 0)
	end
	local nom = def.Nom
	if typeof(def.Boucle) ~= "boolean" then
		error(`{nom} : Boucle (true/false) obligatoire`, 0)
	end
	if typeof(def.Priorite) ~= "EnumItem" or (def.Priorite :: EnumItem).EnumType ~= Enum.AnimationPriority then
		error(`{nom} : Priorite doit être un Enum.AnimationPriority`, 0)
	end
	if typeof(def.Images) ~= "table" or #def.Images == 0 then
		error(`{nom} : Images doit contenir au moins une image`, 0)
	end

	local images: { ImageNormalisee } = {}
	for i, image in def.Images do
		local ou = `{nom}, image {i}`
		if typeof(image) ~= "table" then
			error(`{ou} : table attendue`, 0)
		end
		if typeof(image.Temps) ~= "number" or not estFini(image.Temps) or image.Temps < 0 then
			error(`{ou} : Temps (nombre ≥ 0, en secondes) obligatoire`, 0)
		end
		if typeof(image.Poses) ~= "table" then
			error(`{ou} : Poses (table NomPartie → CFrame) obligatoire`, 0)
		end
		for partie, cf in image.Poses do
			if partie == racine then
				error(`{ou} : « {racine} » est la racine, sans articulation ; animer sa première enfant`, 0)
			end
			if parents[partie] == nil then
				error(`{ou} : partie « {partie} » absente de la hiérarchie du rig`, 0)
			end
			if typeof(cf) ~= "CFrame" or not cframeFini(cf) then
				error(`{ou} : pose de « {partie} » doit être un CFrame fini`, 0)
			end
		end
		convertirStyle(image.Style, ou)
		convertirDirection(image.Direction, ou)
		if image.StylesParties ~= nil then
			for partie, stylePartie in image.StylesParties do
				local poseImage: CFrame? = image.Poses[partie] -- annoté : la lecture d'un dictionnaire peut rendre nil
				if poseImage == nil then
					error(`{ou} : StylesParties.{partie} sans pose de « {partie} » dans cette image`, 0)
				end
				convertirStyle(stylePartie.Style, `{ou}, {partie}`)
				convertirDirection(stylePartie.Direction, `{ou}, {partie}`)
			end
		end
		if image.Nom ~= nil and typeof(image.Nom) ~= "string" then
			error(`{ou} : Nom doit être un texte`, 0)
		end
		table.insert(images, {
			Temps = image.Temps,
			Poses = image.Poses,
			Style = image.Style,
			Direction = image.Direction,
			StylesParties = image.StylesParties,
			Nom = image.Nom,
		})
	end
	table.sort(images, function(a: ImageNormalisee, b: ImageNormalisee): boolean
		return a.Temps < b.Temps
	end)
	for i = 2, #images do
		if images[i].Temps == images[i - 1].Temps then
			error(`{nom} : deux images au temps {images[i].Temps} (fusionner leurs Poses)`, 0)
		end
	end

	local dernier = images[#images].Temps
	local duree = dernier
	if def.Duree ~= nil then
		if typeof(def.Duree) ~= "number" or not estFini(def.Duree) or def.Duree <= 0 then
			error(`{nom} : Duree doit être un nombre > 0`, 0)
		end
		if def.Duree < dernier then
			error(`{nom} : Duree ({def.Duree}) avant la dernière image ({dernier})`, 0)
		end
		duree = def.Duree
	end
	if duree <= 0 then
		error(`{nom} : durée nulle (une seule image à 0 s sans Duree)`, 0)
	end

	-- Image finale ajoutée à Duree : boucle sans saut (première clé de chaque partie) ou maintien (dernière clé).
	if duree > dernier then
		local finale: { [string]: CFrame } = {}
		for _, image in images do
			for partie, cf in image.Poses do
				if def.Boucle then
					local dejaPosee: CFrame? = finale[partie] -- annoté : la lecture d'un dictionnaire peut rendre nil
					if dejaPosee == nil then
						finale[partie] = cf
					end
				else
					finale[partie] = cf
				end
			end
		end
		table.insert(images, { Temps = duree, Poses = finale })
	end
	return images, duree
end

local function validerMarqueurs(def: DefinitionAnimation, duree: number): { Marqueur }
	local marqueurs: { Marqueur } = {}
	if def.Marqueurs == nil then
		return marqueurs
	end
	if typeof(def.Marqueurs) ~= "table" then
		error(`{def.Nom} : Marqueurs doit être une liste`, 0)
	end
	for i, marqueur in def.Marqueurs do
		local ou = `{def.Nom}, marqueur {i}`
		if typeof(marqueur.Temps) ~= "number" or not estFini(marqueur.Temps) then
			error(`{ou} : Temps (nombre) obligatoire`, 0)
		end
		if marqueur.Temps < 0 or marqueur.Temps > duree then
			error(`{ou} : Temps {marqueur.Temps} hors de [0, {duree}]`, 0)
		end
		if typeof(marqueur.Nom) ~= "string" or marqueur.Nom == "" then
			error(`{ou} : Nom (texte non vide) obligatoire`, 0)
		end
		if marqueur.Valeur ~= nil and typeof(marqueur.Valeur) ~= "string" then
			error(`{ou} : Valeur doit être un texte`, 0)
		end
		table.insert(marqueurs, marqueur)
	end
	return marqueurs
end

-- Crée la KeyframeSequence (non parentée). Erreur explicite si la définition est invalide.
function Sequence.Creer(def: DefinitionAnimation, options: OptionsSequence?): KeyframeSequence
	local hierarchie = hierarchieDe(options)
	local racine = R15.Racine(hierarchie)
	local parents = R15.Parents(hierarchie)
	local ok, images, duree = pcall(normaliser, def, parents, racine)
	if not ok then
		error(`Sequence.Creer : {images}`, 2)
	end
	local okM, marqueurs = pcall(validerMarqueurs, def, duree)
	if not okM then
		error(`Sequence.Creer : {marqueurs}`, 2)
	end

	local clip = Instance.new("KeyframeSequence")
	clip.Name = def.Nom
	clip.Loop = def.Boucle
	clip.Priority = def.Priorite

	local imageEnd = options ~= nil and options.ImageEnd == true
	local keyframesParTemps: { [number]: Keyframe } = {}

	for indice, image in images do
		local keyframe = Instance.new("Keyframe")
		keyframe.Time = image.Temps
		keyframe.Name = if imageEnd and indice == #images then "End" else (image.Nom or "Keyframe")

		-- Parties à poser : clés de l'image et tous leurs ancêtres (chaîne complète depuis la racine).
		local requises: { [string]: boolean } = {}
		for partie in image.Poses do
			local courant: string? = partie
			while courant ~= nil and not requises[courant] do
				requises[courant] = true
				courant = parents[courant]
			end
		end

		local function construire(nom: string, enfants: Hierarchie): Pose?
			if not requises[nom] then
				return nil
			end
			local pose = Instance.new("Pose")
			pose.Name = nom
			local cf: CFrame? = image.Poses[nom] -- annoté : partie requise comme ancêtre, sans pose propre = nil
			if cf ~= nil then
				local stylePartie = if image.StylesParties then image.StylesParties[nom] else nil
				local ou = `{def.Nom}, {nom} à {image.Temps}s`
				pose.CFrame = cf
				pose.Weight = 1
				pose.EasingStyle =
					convertirStyle(if stylePartie and stylePartie.Style then stylePartie.Style else image.Style, ou)
				pose.EasingDirection = convertirDirection(
					if stylePartie and stylePartie.Direction then stylePartie.Direction else image.Direction,
					ou
				)
			else
				pose.CFrame = CFrame.identity
				pose.Weight = 0
			end
			for enfant, sousEnfants in enfants do
				local sousPose = construire(enfant, sousEnfants)
				if sousPose then
					pose:AddSubPose(sousPose)
				end
			end
			return pose
		end

		local poseRacine = construire(racine, hierarchie[racine])
		if poseRacine then
			keyframe:AddPose(poseRacine)
		end
		clip:AddKeyframe(keyframe)
		keyframesParTemps[image.Temps] = keyframe
	end

	-- Un KeyframeMarker se déclenche au Time de sa Keyframe : Keyframe vide créée au besoin (sans Pose, donc
	-- sans effet sur l'interpolation).
	for _, marqueur in marqueurs do
		local keyframe: Keyframe
		local existante: Keyframe? = keyframesParTemps[marqueur.Temps] -- annoté : nil si aucune image à ce temps
		if existante then
			keyframe = existante
		else
			local vide = Instance.new("Keyframe")
			vide.Name = "Marqueur"
			vide.Time = marqueur.Temps
			clip:AddKeyframe(vide)
			keyframesParTemps[marqueur.Temps] = vide
			keyframe = vide
		end
		local instance = Instance.new("KeyframeMarker")
		instance.Name = marqueur.Nom
		instance.Value = marqueur.Valeur or ""
		keyframe:AddMarker(instance)
	end

	return clip
end

-- Durée effective (Duree, sinon temps de la dernière image).
function Sequence.Duree(def: DefinitionAnimation): number
	local dernier = 0
	for _, image in def.Images do
		dernier = math.max(dernier, image.Temps)
	end
	return if def.Duree ~= nil then math.max(def.Duree, dernier) else dernier
end

-- Symétrie par le plan X = 0 du personnage (M = diag(-1, 1, 1)) : Transform T → M·T·M, noms Left ↔ Right.
-- Exact si le rig est symétrique (repère du joint gauche = miroir du repère du joint droit), ce qui est le cas
-- du R15 standard (repères alignés sur le personnage). Preuve : mouvement monde W = J·T·J⁻¹, miroir M·W·M,
-- J' = M·J·M ⇒ T' = J'⁻¹·M·W·M·J' = M·T·M. Rotation : composantes R01, R02, R10, R20 changent de signe ;
-- translation : X change de signe. Marqueurs copiés tels quels.
local function miroirCFrame(cf: CFrame): CFrame
	local x, y, z, r00, r01, r02, r10, r11, r12, r20, r21, r22 = cf:GetComponents()
	return CFrame.new(-x, y, z, r00, -r01, -r02, -r10, r11, r12, -r20, r21, r22)
end

function Sequence.Miroir(def: DefinitionAnimation, nom: string?): DefinitionAnimation
	local images: { Image } = {}
	for _, image in def.Images do
		local poses: { [string]: CFrame } = {}
		for partie, cf in image.Poses do
			poses[R15.Symetrique(partie)] = miroirCFrame(cf)
		end
		local styles: { [string]: StylePartie }? = nil
		if image.StylesParties then
			local copie: { [string]: StylePartie } = {}
			for partie, style in image.StylesParties do
				copie[R15.Symetrique(partie)] = { Style = style.Style, Direction = style.Direction }
			end
			styles = copie
		end
		table.insert(images, {
			Temps = image.Temps,
			Poses = poses,
			Style = image.Style,
			Direction = image.Direction,
			StylesParties = styles,
			Nom = image.Nom,
		})
	end
	local marqueurs: { Marqueur }? = nil
	if def.Marqueurs then
		local copie: { Marqueur } = {}
		for _, marqueur in def.Marqueurs do
			table.insert(copie, { Temps = marqueur.Temps, Nom = marqueur.Nom, Valeur = marqueur.Valeur })
		end
		marqueurs = copie
	end
	return {
		Nom = nom or (def.Nom .. "Miroir"),
		Duree = def.Duree,
		Boucle = def.Boucle,
		Priorite = def.Priorite,
		Images = images,
		Marqueurs = marqueurs,
	}
end

-- Conversion JSON (aller-retour avec Blender : kit/blender/animation/poser_cles.py) ---------------------------
-- Format : CFrame → 12 nombres { x, y, z, R00, R01, R02, R10, R11, R12, R20, R21, R22 } (CFrame:GetComponents),
-- Priorite → nom d'Enum.AnimationPriority, Style/Direction → noms français. Encoder avec HttpService:JSONEncode.

local NOMS_STYLE: { [string]: string } = {
	Linear = "Lineaire",
	Constant = "Constant",
	Cubic = "Cubique",
	CubicV2 = "Cubique",
	Bounce = "Rebond",
	Elastic = "Elastique",
}
local NOMS_DIRECTION: { [string]: string } = { Out = "Entree", In = "Sortie", InOut = "EntreeSortie" }

local function enTexte(valeur: any, noms: { [string]: string }): string?
	if valeur == nil then
		return nil
	end
	if typeof(valeur) == "string" then
		return valeur
	end
	return noms[(valeur :: EnumItem).Name]
end

local function composantes(cf: CFrame): { number }
	return { cf:GetComponents() }
end

local function cframeDepuis(valeur: any, ou: string): CFrame
	if typeof(valeur) ~= "table" then
		error(`{ou} : pose attendue (liste de 12 nombres, ou table avec Rotation et Position)`, 0)
	end
	if #valeur == 12 then
		local c: { number } = valeur
		for i = 1, 12 do
			if typeof(c[i]) ~= "number" or not estFini(c[i]) then
				error(`{ou} : composante {i} non numérique`, 0)
			end
		end
		return CFrame.new(c[1], c[2], c[3], c[4], c[5], c[6], c[7], c[8], c[9], c[10], c[11], c[12])
	end
	-- Forme écrite à la main : Rotation en degrés (CFrame.Angles), Position en studs.
	local r = valeur.Rotation or { 0, 0, 0 }
	local p = valeur.Position or { 0, 0, 0 }
	if typeof(r) ~= "table" or typeof(p) ~= "table" or #r ~= 3 or #p ~= 3 then
		error(`{ou} : Rotation et Position doivent être des listes de 3 nombres`, 0)
	end
	local cf = CFrame.new(p[1], p[2], p[3]) * CFrame.Angles(math.rad(r[1]), math.rad(r[2]), math.rad(r[3]))
	if not cframeFini(cf) then
		error(`{ou} : valeurs non finies`, 0)
	end
	return cf
end

-- Définition → table encodable en JSON.
function Sequence.EnTable(def: DefinitionAnimation): { [string]: any }
	local images = {}
	for _, image in def.Images do
		local poses: { [string]: { number } } = {}
		for partie, cf in image.Poses do
			poses[partie] = composantes(cf)
		end
		local styles: { [string]: { [string]: string? } }? = nil
		if image.StylesParties then
			local copie: { [string]: { [string]: string? } } = {}
			for partie, style in image.StylesParties do
				copie[partie] = {
					Style = enTexte(style.Style, NOMS_STYLE),
					Direction = enTexte(style.Direction, NOMS_DIRECTION),
				}
			end
			styles = copie
		end
		table.insert(images, {
			Temps = image.Temps,
			Poses = poses,
			Style = enTexte(image.Style, NOMS_STYLE),
			Direction = enTexte(image.Direction, NOMS_DIRECTION),
			StylesParties = styles,
			Nom = image.Nom,
		})
	end
	local marqueurs = {}
	local source: { Marqueur } = def.Marqueurs or {} -- annoté : l'union { Marqueur } | {} n'est pas itérable
	for _, marqueur in source do
		table.insert(marqueurs, { Temps = marqueur.Temps, Nom = marqueur.Nom, Valeur = marqueur.Valeur })
	end
	return {
		Nom = def.Nom,
		Duree = def.Duree,
		Boucle = def.Boucle,
		Priorite = def.Priorite.Name,
		Images = images,
		Marqueurs = marqueurs,
	}
end

-- Table (HttpService:JSONDecode, export Blender) → définition. Erreur explicite si le format est faux.
function Sequence.DepuisTable(t: { [string]: any }): DefinitionAnimation
	if typeof(t) ~= "table" then
		error("Sequence.DepuisTable : table attendue", 2)
	end
	local ok, resultat = pcall(function(): DefinitionAnimation
		local nom = t.Nom
		if typeof(nom) ~= "string" or nom == "" then
			error("Nom manquant", 0)
		end
		local priorite = if typeof(t.Priorite) == "string" then Enum.AnimationPriority:FromName(t.Priorite) else nil
		if priorite == nil then
			error(
				`{nom} : Priorite inconnue ({t.Priorite}) : Idle, Movement, Action, Action2, Action3, Action4, Core`,
				0
			)
		end
		if typeof(t.Images) ~= "table" then
			error(`{nom} : Images manquantes`, 0)
		end
		local images: { Image } = {}
		for i, image in t.Images do
			local poses: { [string]: CFrame } = {}
			for partie, valeur in image.Poses or {} do
				poses[partie] = cframeDepuis(valeur, `{nom}, image {i}, {partie}`)
			end
			table.insert(images, {
				Temps = image.Temps,
				Poses = poses,
				Style = image.Style,
				Direction = image.Direction,
				StylesParties = image.StylesParties,
				Nom = image.Nom,
			})
		end
		local marqueurs: { Marqueur } = {}
		for _, marqueur in t.Marqueurs or {} do
			table.insert(marqueurs, { Temps = marqueur.Temps, Nom = marqueur.Nom, Valeur = marqueur.Valeur })
		end
		return {
			Nom = nom,
			Duree = t.Duree,
			Boucle = t.Boucle == true,
			Priorite = priorite :: Enum.AnimationPriority,
			Images = images,
			Marqueurs = marqueurs,
		}
	end)
	if not ok then
		error(`Sequence.DepuisTable : {resultat}`, 2)
	end
	return resultat
end

-- KeyframeSequence existante (Animation Editor, import FBX, AnimationClipProvider:GetAnimationClipAsync) →
-- définition éditable : poses de Weight > 0 = clés, easing conservé en Enum, marqueurs relus. Partout.
-- Les NumberPose (visage) et les poses de structure (Weight 0) sont ignorées.
function Sequence.Lire(clip: KeyframeSequence): DefinitionAnimation
	if typeof(clip) ~= "Instance" or not clip:IsA("KeyframeSequence") then
		error("Sequence.Lire : KeyframeSequence attendue (CurveAnimation non gérée)", 2)
	end
	local keyframes = clip:GetKeyframes()
	table.sort(keyframes, function(a: Instance, b: Instance): boolean
		return (a :: Keyframe).Time < (b :: Keyframe).Time
	end)
	local images: { Image } = {}
	local marqueurs: { Marqueur } = {}
	local dernier = 0
	for _, instance in keyframes do
		local keyframe = instance :: Keyframe
		dernier = math.max(dernier, keyframe.Time)
		local poses: { [string]: CFrame } = {}
		local styles: { [string]: StylePartie } = {}
		local function parcourir(pose: Instance)
			if not pose:IsA("Pose") then
				return
			end
			local p = pose :: Pose
			if p.Weight > 0 then
				poses[p.Name] = p.CFrame
				styles[p.Name] = { Style = p.EasingStyle, Direction = p.EasingDirection }
			end
			for _, enfant in p:GetSubPoses() do
				parcourir(enfant)
			end
		end
		for _, pose in keyframe:GetPoses() do
			parcourir(pose)
		end
		for _, marqueur in keyframe:GetMarkers() do
			local m = marqueur :: KeyframeMarker
			table.insert(
				marqueurs,
				{ Temps = keyframe.Time, Nom = m.Name, Valeur = if m.Value ~= "" then m.Value else nil }
			)
		end
		if next(poses) ~= nil then
			table.insert(images, {
				Temps = keyframe.Time,
				Poses = poses,
				StylesParties = styles,
				Nom = if keyframe.Name ~= "Keyframe" then keyframe.Name else nil,
			})
		end
	end
	return {
		Nom = clip.Name,
		Duree = if dernier > 0 then dernier else nil,
		Boucle = clip.Loop,
		Priorite = clip.Priority,
		Images = images,
		Marqueurs = marqueurs,
	}
end

-- Ajoute des KeyframeMarker à un clip existant (ex. clip importé d'un FBX, qui n'a pas d'événements) :
-- sur la Keyframe à moins de `tolerance` s (défaut 1/60), sinon sur une Keyframe vide créée. Renvoie le nombre.
function Sequence.AjouterMarqueurs(clip: KeyframeSequence, marqueurs: { Marqueur }, tolerance: number?): number
	local marge = tolerance or 1 / 60
	local keyframes: { Keyframe } = {}
	for _, instance in clip:GetKeyframes() do
		table.insert(keyframes, instance :: Keyframe)
	end
	local ajoutes = 0
	for i, marqueur in marqueurs do
		if typeof(marqueur.Temps) ~= "number" or typeof(marqueur.Nom) ~= "string" or marqueur.Nom == "" then
			error(`Sequence.AjouterMarqueurs : marqueur {i} invalide (Temps, Nom)`, 2)
		end
		local cible: Keyframe? = nil
		local ecart = math.huge
		for _, keyframe in keyframes do
			local d = math.abs(keyframe.Time - marqueur.Temps)
			if d <= marge and d < ecart then
				cible, ecart = keyframe, d
			end
		end
		if cible == nil then
			local vide = Instance.new("Keyframe")
			vide.Name = "Marqueur"
			vide.Time = marqueur.Temps
			clip:AddKeyframe(vide)
			table.insert(keyframes, vide)
			cible = vide
		end
		local instance = Instance.new("KeyframeMarker")
		instance.Name = marqueur.Nom
		instance.Value = marqueur.Valeur or ""
		local keyframeCible = cible :: Keyframe
		keyframeCible:AddMarker(instance)
		ajoutes += 1
	end
	return ajoutes
end

-- ID temporaire (AnimationClipProvider:RegisterAnimationClip) pour Animation.AnimationId : Studio seulement,
-- invalide en jeu publié et hors du DataModel qui l'a enregistré (Edit, Client, Serveur sont distincts).
-- Ne jamais l'écrire dans Ids.luau ni dans une instance sauvegardée. Pour un ID durable : publier (skill).
function Sequence.IdTemporaire(clip: AnimationClip): string
	if not RunService:IsStudio() then
		error("Sequence.IdTemporaire : Studio seulement ; en jeu publié, utiliser l'ID publié (Ids.luau)", 2)
	end
	return AnimationClipProvider:RegisterAnimationClip(clip)
end

return Sequence
