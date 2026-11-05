--!strict
-- Rig R15 : hiérarchie exacte des Poses, noms des joints, symétrie gauche/droite, et lecture des articulations
-- de n'importe quel modèle (Motor6D, ou AnimationConstraint avec Avatar Joint Upgrade, activé par défaut).
-- Partout : Edit (execute_luau), serveur, client. Lecture seule : ne modifie aucune instance.
-- Bones (rigs à mesh skinné) non gérés : seuls Motor6D et AnimationConstraint sont lus.

local Types = require(script.Parent.Types)

type Hierarchie = Types.Hierarchie
type Articulation = Types.Articulation

local R15 = {}

R15.RACINE = "HumanoidRootPart"

-- Chaque Pose est enfant de la Pose de la partie à laquelle sa partie est attachée (doc Pose.yaml, Keyframe.yaml).
local HIERARCHIE: Hierarchie = {
	HumanoidRootPart = {
		LowerTorso = {
			UpperTorso = {
				Head = {},
				LeftUpperArm = { LeftLowerArm = { LeftHand = {} } },
				RightUpperArm = { RightLowerArm = { RightHand = {} } },
			},
			LeftUpperLeg = { LeftLowerLeg = { LeftFoot = {} } },
			RightUpperLeg = { RightLowerLeg = { RightFoot = {} } },
		},
	},
}

local function gelerHierarchie(h: Hierarchie): Hierarchie
	for _, enfants in h do
		gelerHierarchie(enfants)
	end
	return table.freeze(h)
end

R15.HIERARCHIE = gelerHierarchie(HIERARCHIE)

-- Les 15 parties animables (la racine n'a pas d'articulation), ordre parent avant enfant.
R15.PARTIES = table.freeze({
	"LowerTorso",
	"UpperTorso",
	"Head",
	"LeftUpperArm",
	"LeftLowerArm",
	"LeftHand",
	"RightUpperArm",
	"RightLowerArm",
	"RightHand",
	"LeftUpperLeg",
	"LeftLowerLeg",
	"LeftFoot",
	"RightUpperLeg",
	"RightLowerLeg",
	"RightFoot",
})

-- Partie enfant → nom standard du joint (Motor6D/AnimationConstraint rangé, par convention, dans la partie enfant).
R15.JOINTS = table.freeze({
	LowerTorso = "Root",
	UpperTorso = "Waist",
	Head = "Neck",
	LeftUpperArm = "LeftShoulder",
	LeftLowerArm = "LeftElbow",
	LeftHand = "LeftWrist",
	RightUpperArm = "RightShoulder",
	RightLowerArm = "RightElbow",
	RightHand = "RightWrist",
	LeftUpperLeg = "LeftHip",
	LeftLowerLeg = "LeftKnee",
	LeftFoot = "LeftAnkle",
	RightUpperLeg = "RightHip",
	RightLowerLeg = "RightKnee",
	RightFoot = "RightAnkle",
} :: { [string]: string })

-- Nom de la racine (unique clé de premier niveau).
function R15.Racine(hierarchie: Hierarchie?): string
	local h = hierarchie or R15.HIERARCHIE
	local racine: string? = nil
	for nom in h do
		if racine ~= nil then
			error("Hiérarchie invalide : plusieurs racines (une seule clé de premier niveau attendue)", 2)
		end
		racine = nom
	end
	if racine == nil then
		error("Hiérarchie invalide : vide", 2)
	end
	return racine
end

local function clesTriees(h: Hierarchie): { string }
	local noms: { string } = {}
	for nom in h do
		table.insert(noms, nom)
	end
	table.sort(noms)
	return noms
end

-- Parties animables (racine exclue), parent avant enfant. R15 par défaut : ordre de R15.PARTIES.
function R15.Parties(hierarchie: Hierarchie?): { string }
	if hierarchie == nil or hierarchie == R15.HIERARCHIE then
		return table.clone(R15.PARTIES)
	end
	local liste: { string } = {}
	local function parcourir(h: Hierarchie)
		for _, nom in clesTriees(h) do
			table.insert(liste, nom)
			parcourir(h[nom])
		end
	end
	local racine = R15.Racine(hierarchie)
	parcourir(hierarchie[racine])
	return liste
end

-- Table partie → partie parente (la racine n'y figure pas).
function R15.Parents(hierarchie: Hierarchie?): { [string]: string }
	local h = hierarchie or R15.HIERARCHIE
	local parents: { [string]: string } = {}
	local function parcourir(parent: string, enfants: Hierarchie)
		for nom, sous in enfants do
			if parents[nom] ~= nil then
				error(`Hiérarchie invalide : partie « {nom} » présente deux fois`, 3)
			end
			parents[nom] = parent
			parcourir(nom, sous)
		end
	end
	local racine = R15.Racine(h)
	parcourir(racine, h[racine])
	return parents
end

function R15.Parent(nom: string, hierarchie: Hierarchie?): string?
	return R15.Parents(hierarchie)[nom]
end

-- Chemin racine → nom inclus (ex. { "HumanoidRootPart", "LowerTorso", "UpperTorso", "Head" }), nil si inconnu.
function R15.Chemin(nom: string, hierarchie: Hierarchie?): { string }?
	local h = hierarchie or R15.HIERARCHIE
	local racine = R15.Racine(h)
	if nom == racine then
		return { racine }
	end
	local parents = R15.Parents(h)
	if parents[nom] == nil then
		return nil
	end
	local chemin: { string } = { nom }
	local courant = nom
	while parents[courant] ~= nil do
		courant = parents[courant]
		table.insert(chemin, 1, courant)
	end
	return chemin
end

-- Nom symétrique : Left… ↔ Right… ; les parties centrales (torse, tête) restent identiques.
function R15.Symetrique(nom: string): string
	if string.sub(nom, 1, 4) == "Left" then
		return "Right" .. string.sub(nom, 5)
	elseif string.sub(nom, 1, 5) == "Right" then
		return "Left" .. string.sub(nom, 6)
	end
	return nom
end

-- Articulations animables du modèle, indexées par le nom de la partie enfant (= nom de la Pose).
-- AnimationConstraint prioritaire sur un Motor6D de même partie enfant (rig en cours de migration).
-- Erreur si deux articulations pilotent deux parties de même nom (l'animation ne saurait pas laquelle animer).
function R15.Articulations(modele: Model): { [string]: Articulation }
	local resultat: { [string]: Articulation } = {}
	for _, descendant in modele:GetDescendants() do
		local partie0: BasePart? = nil
		local partie1: BasePart? = nil
		local repere = CFrame.identity
		local joint: (Motor6D | AnimationConstraint)? = nil
		local estContrainte = false
		if descendant:IsA("Motor6D") then
			local motor = descendant :: Motor6D
			partie0, partie1 = motor.Part0, motor.Part1
			if partie0 then
				repere = partie0.CFrame * motor.C0
			end
			joint = motor
		elseif descendant:IsA("AnimationConstraint") then
			local contrainte = descendant :: AnimationConstraint
			local a0, a1 = contrainte.Attachment0, contrainte.Attachment1
			if a0 and a1 then
				local p0, p1 = a0.Parent, a1.Parent
				if p0 and p1 and p0:IsA("BasePart") and p1:IsA("BasePart") then
					partie0, partie1 = p0 :: BasePart, p1 :: BasePart
					repere = a0.WorldCFrame
				end
			end
			joint = contrainte
			estContrainte = true
		end
		if joint and partie0 and partie1 then
			local nom = partie1.Name
			local existant = resultat[nom]
			local remplacer = existant == nil
			if existant then
				if existant.Partie1 ~= partie1 then
					error(
						`Deux parties nommées « {nom} » sont articulées dans {modele:GetFullName()} : renommer l'une`,
						2
					)
				end
				remplacer = estContrainte and (existant.Instance :: Instance):IsA("Motor6D")
			end
			if remplacer then
				resultat[nom] = {
					Instance = joint,
					Partie0 = partie0,
					Partie1 = partie1,
					Repere = repere,
				}
			end
		end
	end
	return resultat
end

-- Hiérarchie des Poses déduite des articulations du modèle (rig R15, R6, créature, machine…).
-- Racine : la partie jamais enfant d'une articulation ; s'il y en a plusieurs, HumanoidRootPart si présente.
function R15.HierarchieDe(modele: Model): Hierarchie
	local articulations = R15.Articulations(modele)
	local enfantsDe: { [string]: { string } } = {}
	local estEnfant: { [string]: boolean } = {}
	local candidats: { [string]: boolean } = {}
	for nom, articulation in articulations do
		local parent = articulation.Partie0.Name
		enfantsDe[parent] = enfantsDe[parent] or {}
		table.insert(enfantsDe[parent], nom)
		estEnfant[nom] = true
		candidats[parent] = true
	end
	local racines: { string } = {}
	for nom in candidats do
		if not estEnfant[nom] then
			table.insert(racines, nom)
		end
	end
	table.sort(racines)
	local racine: string
	if #racines == 1 then
		racine = racines[1]
	elseif table.find(racines, R15.RACINE) then
		racine = R15.RACINE
	elseif #racines == 0 then
		error(`Aucune articulation animable (Motor6D/AnimationConstraint) dans {modele:GetFullName()}`, 2)
	else
		error(`Plusieurs racines dans {modele:GetFullName()} : {table.concat(racines, ", ")}`, 2)
	end
	local vus: { [string]: boolean } = {}
	local function construire(nom: string): Hierarchie
		if vus[nom] then
			error(`Boucle d'articulations autour de « {nom} » dans {modele:GetFullName()}`, 3)
		end
		vus[nom] = true
		local h: Hierarchie = {}
		local enfants: { string } = enfantsDe[nom] or {} -- annoté : l'union { string } | {} n'est pas itérable
		for _, enfant in enfants do
			h[enfant] = construire(enfant)
		end
		return h
	end
	return { [racine] = construire(racine) }
end

-- Parties R15 sans articulation dans le modèle (liste vide = rig R15 complet). Diagnostic avant animation.
function R15.Manquantes(modele: Model): { string }
	local articulations = R15.Articulations(modele)
	local manquantes: { string } = {}
	for _, nom in R15.PARTIES do
		if articulations[nom] == nil then
			table.insert(manquantes, nom)
		end
	end
	if not modele:FindFirstChild(R15.RACINE) then
		table.insert(manquantes, 1, R15.RACINE)
	end
	return manquantes
end

-- Description du rig au repos, encodable en JSON (HttpService:JSONEncode) pour kit/blender/animation/
-- rig_depuis_studio.py. Tout est relatif à la racine (HumanoidRootPart, sinon pivot du modèle), en studs,
-- axes Roblox. CFrame → 12 nombres (CFrame:GetComponents). À lancer sur un rig au repos (Apercu.Reinitialiser).
--   { Racine, Parties = { [nom] = { Taille = {x,y,z}, CFrame = {12} } },
--     Joints = { [enfant] = { Parent, Classe, Repere = {12} } } }
function R15.Decrire(modele: Model): { [string]: any }
	local articulations = R15.Articulations(modele)
	local hierarchie = R15.HierarchieDe(modele)
	local nomRacine = R15.Racine(hierarchie)
	local racine = modele:FindFirstChild(nomRacine)
	local origine = if racine and racine:IsA("BasePart") then (racine :: BasePart).CFrame else modele:GetPivot()
	local inverse = origine:Inverse()
	local parties: { [string]: any } = {}
	local function ajouterPartie(partie: BasePart)
		if parties[partie.Name] == nil then
			local taille = partie.Size
			parties[partie.Name] = {
				Taille = { taille.X, taille.Y, taille.Z },
				CFrame = { (inverse * partie.CFrame):GetComponents() },
			}
		end
	end
	local joints: { [string]: any } = {}
	for nom, articulation in articulations do
		ajouterPartie(articulation.Partie0)
		ajouterPartie(articulation.Partie1)
		joints[nom] = {
			Parent = articulation.Partie0.Name,
			Classe = (articulation.Instance :: Instance).ClassName,
			Repere = { (inverse * articulation.Repere):GetComponents() },
		}
	end
	return { Racine = nomRacine, Parties = parties, Joints = joints }
end

return R15
