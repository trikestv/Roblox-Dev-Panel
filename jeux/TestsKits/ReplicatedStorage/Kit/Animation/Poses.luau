--!strict
-- Aides pour écrire des poses (angles en degrés) et 4 animations d'exemple en données, points de départ à copier
-- dans jeux/<Jeu>/ReplicatedStorage/Animations/<Nom>.luau puis ajuster d'après les captures.
--
-- Repère des joints R15 standard (aligné sur le personnage) : X = droite, Y = haut, Z = arrière (avant = -Z).
-- Sens des rotations (règle de la main droite), vérifiés sur le rig au repos :
--   Bras / jambe (pend vers le bas) : +X = vers l'avant · bras droit +Z = écarté vers la droite,
--                                     bras gauche -Z = écarté vers la gauche
--   Coude : +X = plier (avant-bras vers l'avant) · Genou : -X = plier (tibia vers l'arrière)
--   Pied : +X = pointe vers le haut · Tête / torse : +X = vers l'arrière (lever la tête), -X = pencher en avant
--   Tête / torse : +Y = tourner vers la gauche du personnage · +Z = incliner vers la gauche
--   LowerTorso (joint Root) : translation Y = monter / s'accroupir tout le corps, sans déplacer le personnage.
-- Les joints enfants héritent de la rotation du parent : l'axe d'un coude tourne avec le bras.
--
-- Les définitions d'exemple sont gelées (table.freeze) : Poses.Copier(def) avant de les modifier.

local Types = require(script.Parent.Types)

type DefinitionAnimation = Types.DefinitionAnimation
type Image = Types.Image
type Marqueur = Types.Marqueur

local Poses = {}

Poses.Repos = CFrame.identity

-- Rotation en degrés : CFrame.Angles(rad x, rad y, rad z), soit Z appliqué d'abord, puis Y, puis X
-- (axes fixes du joint). Pour un seul axe, l'ordre est indifférent.
function Poses.Rotation(x: number, y: number?, z: number?): CFrame
	return CFrame.Angles(math.rad(x), math.rad(y or 0), math.rad(z or 0))
end

-- Translation en studs (surtout LowerTorso : accroupi, saut sur place).
function Poses.Translation(x: number, y: number?, z: number?): CFrame
	return CFrame.new(x, y or 0, z or 0)
end

-- Rotation (degrés) puis translation (studs) : CFrame.new(t) * Rotation(r).
function Poses.Pose(rx: number, ry: number, rz: number, tx: number?, ty: number?, tz: number?): CFrame
	return CFrame.new(tx or 0, ty or 0, tz or 0) * Poses.Rotation(rx, ry, rz)
end

-- Fusionne des tables de poses ; la dernière l'emporte pour une même partie.
function Poses.Fusion(...: { [string]: CFrame }): { [string]: CFrame }
	local resultat: { [string]: CFrame } = {}
	for _, poses in { ... } do
		for partie, cf in poses do
			resultat[partie] = cf
		end
	end
	return resultat
end

-- Pose intermédiaire : interpolation partie par partie (partie absente d'un côté = repos), alpha ∈ [0, 1].
function Poses.Melanger(a: { [string]: CFrame }, b: { [string]: CFrame }, alpha: number): { [string]: CFrame }
	local resultat: { [string]: CFrame } = {}
	for partie, cf in a do
		resultat[partie] = cf:Lerp(b[partie] or CFrame.identity, alpha)
	end
	for partie, cf in b do
		local deA: CFrame? = a[partie] -- annoté : a[partie] est typé CFrame, nil compris à l'exécution
		if deA == nil then
			resultat[partie] = CFrame.new():Lerp(cf, alpha)
		end
	end
	return resultat
end

-- Copie profonde modifiable d'une définition (les exemples sont gelés).
function Poses.Copier(def: DefinitionAnimation): DefinitionAnimation
	local images: { Image } = {}
	for _, image in def.Images do
		local copie: Image = {
			Temps = image.Temps,
			Poses = table.clone(image.Poses),
			Style = image.Style,
			Direction = image.Direction,
			Nom = image.Nom,
		}
		if image.StylesParties then
			local styles: { [string]: Types.StylePartie } = {}
			for partie, style in image.StylesParties do
				styles[partie] = { Style = style.Style, Direction = style.Direction }
			end
			copie.StylesParties = styles
		end
		table.insert(images, copie)
	end
	local marqueurs: { Marqueur }? = nil
	if def.Marqueurs then
		local liste: { Marqueur } = {}
		for _, marqueur in def.Marqueurs do
			table.insert(liste, { Temps = marqueur.Temps, Nom = marqueur.Nom, Valeur = marqueur.Valeur })
		end
		marqueurs = liste
	end
	return {
		Nom = def.Nom,
		Duree = def.Duree,
		Boucle = def.Boucle,
		Priorite = def.Priorite,
		Images = images,
		Marqueurs = marqueurs,
	}
end

local function geler(def: DefinitionAnimation): DefinitionAnimation
	for _, image in def.Images do
		table.freeze(image.Poses)
		if image.StylesParties then
			for _, style in image.StylesParties do
				table.freeze(style)
			end
			table.freeze(image.StylesParties)
		end
		table.freeze(image)
	end
	table.freeze(def.Images)
	if def.Marqueurs then
		for _, marqueur in def.Marqueurs do
			table.freeze(marqueur)
		end
		table.freeze(def.Marqueurs)
	end
	return table.freeze(def)
end

local R = Poses.Rotation
local P = Poses.Pose
local REPOS = CFrame.identity

-- Salut : bras droit levé sur le côté, avant-bras vertical qui oscille au coude. Bras droit et tête seulement :
-- les jambes restent à la marche/idle. Marqueur « Salut » quand le bras est levé.
Poses.Salut = geler({
	Nom = "Salut",
	Boucle = false,
	Priorite = Enum.AnimationPriority.Action,
	Images = {
		{
			Temps = 0,
			Poses = { RightUpperArm = REPOS, RightLowerArm = REPOS, RightHand = REPOS, Head = REPOS },
			Style = "Cubique",
			Direction = "EntreeSortie",
		},
		{
			Temps = 0.35,
			Poses = { RightUpperArm = R(0, 0, 100), RightLowerArm = R(0, 0, 80), RightHand = REPOS, Head = R(0, 0, -6) },
			Style = "Cubique",
			Direction = "EntreeSortie",
		},
		{
			Temps = 0.6,
			Poses = {
				RightUpperArm = R(0, 0, 100),
				RightLowerArm = R(0, 0, 55),
				RightHand = R(0, 0, -10),
				Head = R(0, 0, -6),
			},
			Style = "Cubique",
			Direction = "EntreeSortie",
		},
		{
			Temps = 0.85,
			Poses = {
				RightUpperArm = R(0, 0, 100),
				RightLowerArm = R(0, 0, 105),
				RightHand = R(0, 0, 10),
				Head = R(0, 0, -6),
			},
			Style = "Cubique",
			Direction = "EntreeSortie",
		},
		{
			Temps = 1.1,
			Poses = {
				RightUpperArm = R(0, 0, 100),
				RightLowerArm = R(0, 0, 55),
				RightHand = R(0, 0, -10),
				Head = R(0, 0, -6),
			},
			Style = "Cubique",
			Direction = "EntreeSortie",
		},
		{
			Temps = 1.35,
			Poses = { RightUpperArm = R(0, 0, 100), RightLowerArm = R(0, 0, 80), RightHand = REPOS, Head = R(0, 0, -6) },
			Style = "Cubique",
			Direction = "EntreeSortie",
		},
		{
			Temps = 1.75,
			Poses = { RightUpperArm = REPOS, RightLowerArm = REPOS, RightHand = REPOS, Head = REPOS },
		},
	},
	Marqueurs = {
		{ Temps = 0.35, Nom = "Salut", Valeur = "BrasLeve" },
	},
})

-- Attaque : coup de poing droit (armé, frappe, maintien, retour). Marqueur « Impact » à la frappe : sert au
-- son/VFX côté client ; les dégâts restent calculés par le serveur.
local ATTAQUE_ARME: { [string]: CFrame } = {
	UpperTorso = R(0, -30, 0),
	RightUpperArm = R(-15, 0, 20),
	RightLowerArm = R(110, 0, 0),
	LeftUpperArm = R(60, 0, -10),
	LeftLowerArm = R(100, 0, 0),
}
local ATTAQUE_FRAPPE: { [string]: CFrame } = {
	UpperTorso = R(0, 25, 0),
	RightUpperArm = R(90, 0, 0),
	RightLowerArm = R(5, 0, 0),
	LeftUpperArm = R(40, 0, -10),
	LeftLowerArm = R(110, 0, 0),
}
local ATTAQUE_REPOS: { [string]: CFrame } = {
	UpperTorso = REPOS,
	RightUpperArm = REPOS,
	RightLowerArm = REPOS,
	LeftUpperArm = REPOS,
	LeftLowerArm = REPOS,
}

Poses.Attaque = geler({
	Nom = "Attaque",
	Boucle = false,
	Priorite = Enum.AnimationPriority.Action,
	Images = {
		{ Temps = 0, Poses = table.clone(ATTAQUE_REPOS), Style = "Cubique", Direction = "Sortie" },
		{ Temps = 0.15, Poses = table.clone(ATTAQUE_ARME), Style = "Lineaire" },
		{ Temps = 0.28, Poses = table.clone(ATTAQUE_FRAPPE), Style = "Constant" },
		{ Temps = 0.38, Poses = table.clone(ATTAQUE_FRAPPE), Style = "Cubique", Direction = "EntreeSortie" },
		{ Temps = 0.65, Poses = table.clone(ATTAQUE_REPOS) },
	},
	Marqueurs = {
		{ Temps = 0.28, Nom = "Impact", Valeur = "PoingDroit" },
	},
})

-- Respiration d'attente en boucle (3 s) : poitrine qui se soulève, bras qui s'écartent à peine. Duree > dernière
-- image + Boucle : Sequence.Creer ajoute à 3 s une copie de la première image (boucle sans saut).
Poses.IdleRespiration = geler({
	Nom = "IdleRespiration",
	Duree = 3,
	Boucle = true,
	Priorite = Enum.AnimationPriority.Idle,
	Images = {
		{
			Temps = 0,
			Poses = { UpperTorso = REPOS, Head = REPOS, RightUpperArm = REPOS, LeftUpperArm = REPOS },
			Style = "Cubique",
			Direction = "EntreeSortie",
		},
		{
			Temps = 1.5,
			Poses = {
				UpperTorso = P(2, 0, 0, 0, 0.04, 0),
				Head = R(-2, 0, 0),
				RightUpperArm = R(0, 0, 4),
				LeftUpperArm = R(0, 0, -4),
			},
			Style = "Cubique",
			Direction = "EntreeSortie",
		},
	},
})

-- Saut de joie sur place : accroupi, détente bras en l'air, réception, retour. Corps entier ; le personnage ne
-- quitte pas sa place (seule la Pose LowerTorso monte). Marqueurs « Decollage » et « Atterrissage ».
local function corps(
	bassinY: number,
	torseX: number,
	teteX: number,
	brasX: number,
	brasZ: number,
	avantBrasZ: number,
	hancheX: number,
	genouX: number,
	piedX: number
): { [string]: CFrame }
	return {
		LowerTorso = Poses.Translation(0, bassinY, 0),
		UpperTorso = R(torseX),
		Head = R(teteX),
		RightUpperArm = R(brasX, 0, brasZ),
		LeftUpperArm = R(brasX, 0, -brasZ),
		RightLowerArm = R(0, 0, avantBrasZ),
		LeftLowerArm = R(0, 0, -avantBrasZ),
		RightUpperLeg = R(hancheX),
		LeftUpperLeg = R(hancheX),
		RightLowerLeg = R(genouX),
		LeftLowerLeg = R(genouX),
		RightFoot = R(piedX),
		LeftFoot = R(piedX),
	}
end

--                       bassinY torseX teteX brasX brasZ avBras hanche genou pied
local SAUT_REPOS = corps(0, 0, 0, 0, 0, 0, 0, 0, 0)
local SAUT_ACCROUPI = corps(-0.45, -15, 10, -30, 10, 0, 50, -80, 30)
local SAUT_HAUT = corps(1.2, 5, 8, 0, 160, 15, 30, -60, 0)

Poses.SautDeJoie = geler({
	Nom = "SautDeJoie",
	Boucle = false,
	Priorite = Enum.AnimationPriority.Action,
	Images = {
		{ Temps = 0, Poses = table.clone(SAUT_REPOS), Style = "Cubique", Direction = "Sortie" },
		{ Temps = 0.25, Poses = table.clone(SAUT_ACCROUPI), Style = "Cubique", Direction = "Sortie" },
		{ Temps = 0.55, Poses = table.clone(SAUT_HAUT), Style = "Cubique", Direction = "Entree" },
		{ Temps = 0.8, Poses = table.clone(SAUT_ACCROUPI), Style = "Cubique", Direction = "EntreeSortie" },
		{ Temps = 1.1, Poses = table.clone(SAUT_REPOS) },
	},
	Marqueurs = {
		{ Temps = 0.3, Nom = "Decollage" },
		{ Temps = 0.8, Nom = "Atterrissage" },
	},
})

Poses.EXEMPLES = table.freeze({ "Salut", "Attaque", "IdleRespiration", "SautDeJoie" })

-- Exemple par nom (nil si inconnu).
function Poses.Exemple(nom: string): DefinitionAnimation?
	local exemples: { [string]: DefinitionAnimation } = {
		Salut = Poses.Salut,
		Attaque = Poses.Attaque,
		IdleRespiration = Poses.IdleRespiration,
		SautDeJoie = Poses.SautDeJoie,
	}
	return exemples[nom]
end

return Poses
