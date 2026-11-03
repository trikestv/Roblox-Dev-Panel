--!strict
-- Silhouettes : ennemis et chemin en Parts par code, jusqu'à l'étape 6 (ARCHITECTURE §9) ; rien d'importé, rien de Blender.
-- Couleurs et rendu viennent de la config (cahier l.58, SCHEMA_CONFIGS §4.3) : plein, translucide, contour ; deux traits : rendu
-- du premier, contour du second. decrire est pur, testé sous Lune ; les tailles sont celles d'un bloc provisoire, pas des stats.
local Types = require("@game/ReplicatedStorage/Noyau/Types")

export type Silhouette = {
	nom: string,
	forme: "boule" | "bloc",
	taille: number, -- diamètre ou côté, en studs
	couleur: Types.Couleur,
	transparence: number,
	contour: Types.Couleur?,
	hauteur: number, -- du chemin au centre du corps
	anim: Types.ProfilAnim,
}

local TAILLE_MOB, TAILLE_BOSS = 3, 6 -- sur un chemin de 8 studs de large, 4,8 studs entre deux mobs au plus dense
local TRANSPARENCE_TRANSLUCIDE = 0.55
local MARGE_SOL = 0.5
local ALTITUDE_VOL = 6 -- les volants suivent le même s, leur altitude est au client (§4.8)
local CONTOUR_ECHELLE, CONTOUR_TRANSPARENCE = 1.3, 0.6
local EPAISSEUR_CHEMIN = 0.2 -- de quoi passer au-dessus du sol sans le traverser
local BORNE_CHEMIN = 2 -- studs de haut : balises d'entrée et de sortie

local Silhouettes = {}

-- mob : id de mob, ou de boss pour le genre "boss". Pur.
function Silhouettes.decrire(cfg: Types.Resolue, mob: string, genre: Types.GenreEnnemi): Silhouette
	local regles = cfg.regles
	local fiche: Types.Boss | Types.Mob = if genre == "boss" then cfg.boss else cfg.mobs[mob]
	local couleurPropre: Types.Couleur? = if genre == "miniBoss" then regles.miniBoss.teinte else fiche.couleur

	local couleur = couleurPropre or regles.couleurMobDefaut
	local transparence, contour = 0, nil :: Types.Couleur?
	local traits: { Types.TraitId } = fiche.traits
	if traits[1] then
		local trait = cfg.traits[traits[1]]
		if trait.rendu == "contour" then
			contour = trait.couleur
		else
			couleur = couleurPropre or trait.couleur
			transparence = if trait.rendu == "translucide" then TRANSPARENCE_TRANSLUCIDE else 0
		end
	end
	if traits[2] then
		contour = cfg.traits[traits[2]].couleur
	end

	local altitude = 0
	for _, id in traits do
		if cfg.traits[id].mecanique.type == "volant" then
			altitude = ALTITUDE_VOL
		end
	end

	local taille = if genre == "boss"
		then TAILLE_BOSS
		elseif genre == "miniBoss" then TAILLE_MOB * regles.miniBoss.echelle
		else TAILLE_MOB
	return {
		nom = mob,
		forme = if genre == "boss" then "bloc" else "boule",
		taille = taille,
		couleur = couleur,
		transparence = transparence,
		contour = contour,
		hauteur = EPAISSEUR_CHEMIN + MARGE_SOL + taille / 2 + altitude,
		anim = fiche.anim,
	}
end

local function bloc(nom: string, couleur: Color3, parent: Instance): Part
	local part = Instance.new("Part")
	part.Name = nom
	part.Color = couleur
	part.Material = Enum.Material.SmoothPlastic
	part.CastShadow = false
	part.Anchored = true
	part.CanCollide = false
	part.CanTouch = false
	part.CanQuery = false
	part.Parent = parent
	return part
end

-- Un Model à Parts : le corps en PrimaryPart, la coque _Contour autour (ARCHITECTURE §9).
function Silhouettes.construire(s: Silhouette): Model
	local modele = Instance.new("Model")
	modele.Name = s.nom

	local corps = bloc("Corps", Color3.fromHex(s.couleur), modele)
	corps.Shape = if s.forme == "boule" then Enum.PartType.Ball else Enum.PartType.Block
	corps.Size = Vector3.one * s.taille
	corps.Transparency = s.transparence
	modele.PrimaryPart = corps

	local contour = s.contour
	if contour then
		local coque = bloc("_Contour", Color3.fromHex(contour), modele)
		coque.Shape = corps.Shape
		coque.Size = corps.Size * CONTOUR_ECHELLE
		coque.Transparency = CONTOUR_TRANSPARENCE
		coque.Material = Enum.Material.Neon
	end
	return modele
end

-- Un Folder de Parts plates pour voir le chemin en playtest, posé sur le sol du décor. Le décor le remplacera à l'étape 7.
function Silhouettes.tracerChemin(
	carte: Types.SousMap,
	palette: { fond: string, signature: string, accent: string }
): Folder
	local dossier = Instance.new("Folder")
	dossier.Name = "Chemin"
	local couleur = Color3.fromHex(palette.fond)
	local largeur = carte.chemin.largeur
	local points = carte.chemin.points
	local leve = Vector3.yAxis * EPAISSEUR_CHEMIN / 2

	local function position(point: Types.Point): Vector3
		return Vector3.new(point.x, point.y or 0, point.z) + leve
	end

	for i = 2, #points do
		local debut, fin = position(points[i - 1]), position(points[i])
		local segment = bloc(`Segment{i - 1}`, couleur, dossier)
		-- Une largeur de plus, à cheval sur les deux extrémités : les coudes restent pleins.
		segment.Size = Vector3.new(largeur, EPAISSEUR_CHEMIN, (fin - debut).Magnitude + largeur)
		segment.CFrame = CFrame.lookAt((debut + fin) / 2, fin)
	end

	local function balise(nom: string, point: Types.Point, teinte: string)
		local part = bloc(nom, Color3.fromHex(teinte), dossier)
		part.Size = Vector3.new(largeur, BORNE_CHEMIN, largeur)
		part.CFrame = CFrame.new(position(point) + Vector3.yAxis * BORNE_CHEMIN / 2)
		part.Transparency = CONTOUR_TRANSPARENCE
		part.Material = Enum.Material.Neon
	end
	balise("Entree", points[1], palette.accent)
	balise("Sortie", points[#points], palette.signature)
	return dossier
end

return Silhouettes
