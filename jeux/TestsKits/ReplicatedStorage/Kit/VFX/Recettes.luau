--!strict
-- Recettes intégrées du kit VFX. Valeurs écrites pour Taille = 1 (personnage ≈ 5 studs) et Intensite = 1 :
-- le moteur (Effet.luau) met ensuite à l'échelle Size, Speed, Acceleration, lumières, Beam et Smoke ;
-- la géométrie (Support, Sous, distances) utilise ctx.Taille directement.
-- Textures : Etincelle (intégrée) ou emplacements facultatifs de Textures.luau, sinon repli documenté.
-- Lisibilité : anticipation (lueur), impact (flash + lumière brève), dissipation (fondu, Drag, couleurs sombres).
-- Rafale = attribut EmitCount (+ EmitDelay) ; continu = Rate > 0 (activé par le moteur).

local Limites = require(script.Parent.Limites)
local Outils = require(script.Parent.Outils)
local Sequences = require(script.Parent.Sequences)
local Textures = require(script.Parent.Textures)
local Types = require(script.Parent.Types)

type Contexte = Types.Contexte
type Plan = Types.Plan
type Recette = Types.Recette

local N = Sequences.Nombre
local C = Sequences.Couleur
local rgb = Color3.fromRGB

local BLANC = rgb(255, 255, 255)

-- Attachment d'anneau : son axe Z suit la normale (+Y de l'ancre), son +Y (direction d'émission Top) est
-- horizontal. Avec SpreadAngle (180, 0), l'étalement se fait vers ±X local (guide : « (45, 0) étale selon l'axe
-- X ») : anneau dans le plan de la surface. Si une capture montre un anneau vertical : Vector2.new(0, 180).
local ANNEAU = CFrame.Angles(math.rad(-90), 0, 0)

local Recettes: { [string]: Recette } = {}

local function rafale(emetteur: ParticleEmitter, nombre: number, delai: number?)
	emetteur:SetAttribute("EmitCount", nombre)
	if delai then
		emetteur:SetAttribute("EmitDelay", delai)
	end
end

-- Parent des émetteurs « autour de la cible » et indicateur de volume :
-- part ciblée (forme Cylinder sur sa boîte), colonne invisible posée sur une position, ou ancre (émission
-- ponctuelle qui suit l'attachment : Sphere/Cylinder s'affichent mal sur un Attachment).
local function colonne(ctx: Contexte, hauteur: number, diametre: number): (BasePart | Attachment, boolean)
	local part = ctx.Part
	if part then
		return part, true
	elseif ctx.TypeCible == "Position" then
		local h = hauteur * ctx.Taille
		local d = diametre * ctx.Taille
		return ctx:Support("Colonne", Vector3.new(d, h, d), ctx.Repere * CFrame.new(0, h / 2, 0)), true
	end
	return ctx.Ancre, false
end

local function formeColonne(emetteur: ParticleEmitter)
	emetteur.Shape = Enum.ParticleEmitterShape.Cylinder
	emetteur.ShapeStyle = Enum.ParticleEmitterShapeStyle.Surface
	emetteur.ShapeInOut = Enum.ParticleEmitterShapeInOut.Outward
	emetteur.EmissionDirection = Enum.NormalId.Top
end

-- Coup au contact (balle, épée, poing). Orientation : options.Normale (normale du raycast).
Recettes.Impact = function(ctx: Contexte): Plan
	local teinte = ctx:Teinte(C({ { 0, BLANC }, { 0.4, rgb(255, 214, 120) }, { 1, rgb(255, 120, 40) } }))

	local eclat = ctx:Emetteur("Eclat")
	eclat.Lifetime = NumberRange.new(0.08, 0.12)
	eclat.Size = N({ { 0, 1.2 }, { 0.3, 2.4 }, { 1, 0.6 } })
	eclat.Transparency = N({ { 0, 0.1 }, { 1, 1 } })
	eclat.Color = teinte
	eclat.LightEmission = 1
	eclat.Rotation = NumberRange.new(0, 360)
	eclat.ZOffset = 0.5
	rafale(eclat, 2)

	local etincelles = ctx:Emetteur("Etincelles")
	etincelles.Lifetime = NumberRange.new(0.15, 0.35)
	etincelles.Speed = NumberRange.new(18, 32)
	etincelles.SpreadAngle = Vector2.new(60, 60)
	etincelles.Drag = 5
	etincelles.Acceleration = Vector3.new(0, -50, 0)
	-- VelocityParallel + Squash négatif : traits alignés sur la vitesse (guide, section Simulate rain).
	etincelles.Orientation = Enum.ParticleOrientation.VelocityParallel
	etincelles.Squash = N({ { 0, -1.6 }, { 1, -0.6 } })
	etincelles.Size = N({ { 0, 0.22, 0.06 }, { 1, 0 } })
	etincelles.Transparency = N({ { 0, 0 }, { 0.7, 0.2 }, { 1, 1 } })
	etincelles.Color = teinte
	etincelles.LightEmission = 1
	rafale(etincelles, 16)

	local texture = Textures.Fumee
	if texture then
		local poussiere = ctx:Emetteur("Poussiere")
		poussiere.Texture = texture
		poussiere.Lifetime = NumberRange.new(0.35, 0.6)
		poussiere.Speed = NumberRange.new(3, 6)
		poussiere.SpreadAngle = Vector2.new(70, 70)
		poussiere.Drag = 4
		poussiere.Size = N({ { 0, 0.6, 0.2 }, { 1, 1.8, 0.4 } })
		poussiere.Transparency = N({ { 0, 0.55 }, { 1, 1 } })
		poussiere.Color = ColorSequence.new(rgb(150, 140, 125))
		poussiere.LightInfluence = 1 -- matière : éclairée par la scène
		poussiere.Rotation = NumberRange.new(0, 360)
		poussiere.RotSpeed = NumberRange.new(-60, 60)
		rafale(poussiere, 5)
	end

	local flash = ctx:Lumiere("Flash", 0.15)
	flash.Brightness = 4
	flash.Range = 10
	flash.Color = ctx:Couleur(rgb(255, 190, 110))
	return {}
end

-- Explosion : flash, boule de feu volumique (Sphere sur une part support), éclats, onde au sol, fumée, lumière.
Recettes.Explosion = function(ctx: Contexte): Plan
	local feu = ctx:Teinte(C({
		{ 0, rgb(255, 250, 225) },
		{ 0.2, rgb(255, 205, 90) },
		{ 0.5, rgb(240, 110, 30) },
		{ 1, rgb(70, 25, 10) },
	}))
	local boule = ctx:Support("Boule", Vector3.one * 3 * ctx.Taille)

	local coeur = ctx:Emetteur("Coeur")
	coeur.Lifetime = NumberRange.new(0.12, 0.18)
	coeur.Size = N({ { 0, 4 }, { 0.3, 9 }, { 1, 6 } })
	coeur.Transparency = N({ { 0, 0 }, { 1, 1 } })
	coeur.Color = feu
	coeur.LightEmission = 1
	coeur.Rotation = NumberRange.new(0, 360)
	coeur.ZOffset = 2
	rafale(coeur, 2)

	local flammes = ctx:Emetteur("Flammes", boule)
	flammes.Shape = Enum.ParticleEmitterShape.Sphere
	flammes.ShapeStyle = Enum.ParticleEmitterShapeStyle.Volume
	flammes.ShapeInOut = Enum.ParticleEmitterShapeInOut.Outward
	flammes.Lifetime = NumberRange.new(0.35, 0.7)
	flammes.Speed = NumberRange.new(6, 14)
	flammes.Drag = 3
	flammes.Acceleration = Vector3.new(0, 6, 0)
	flammes.Size = N({ { 0, 1.5, 0.5 }, { 0.4, 3.5, 0.8 }, { 1, 4.5, 1 } })
	flammes.Transparency = N({ { 0, 0.05 }, { 0.6, 0.35 }, { 1, 1 } })
	flammes.Color = feu
	flammes.LightEmission = 0.7
	flammes.Rotation = NumberRange.new(0, 360)
	flammes.RotSpeed = NumberRange.new(-120, 120)
	flammes.ZOffset = 0.5
	rafale(flammes, 28)

	local eclats = ctx:Emetteur("Eclats")
	eclats.Lifetime = NumberRange.new(0.4, 0.9)
	eclats.Speed = NumberRange.new(35, 65)
	eclats.SpreadAngle = Vector2.new(80, 80)
	eclats.Drag = 3
	eclats.Acceleration = Vector3.new(0, -60, 0)
	eclats.Orientation = Enum.ParticleOrientation.VelocityParallel
	eclats.Squash = N({ { 0, -1.6 }, { 1, -0.5 } })
	eclats.Size = N({ { 0, 0.35, 0.1 }, { 1, 0 } })
	eclats.Transparency = N({ { 0, 0 }, { 0.8, 0.2 }, { 1, 1 } })
	eclats.Color = feu
	eclats.LightEmission = 1
	rafale(eclats, 30)

	local onde = ctx:Emetteur("Onde", ctx:Attache("Onde", ANNEAU))
	onde.SpreadAngle = Vector2.new(180, 0)
	onde.Lifetime = NumberRange.new(0.3, 0.4)
	onde.Speed = NumberRange.new(30, 34)
	onde.Drag = 8
	onde.Size = N({ { 0, 0.9 }, { 1, 0.2 } })
	onde.Transparency = N({ { 0, 0.2 }, { 1, 1 } })
	onde.Color = feu
	onde.LightEmission = 1
	rafale(onde, 24)

	local texture = Textures.Fumee
	if texture then
		local fumee = ctx:Emetteur("Fumee", boule)
		fumee.Texture = texture
		fumee.Shape = Enum.ParticleEmitterShape.Sphere
		fumee.Lifetime = NumberRange.new(1.2, 2)
		fumee.Speed = NumberRange.new(3, 6)
		fumee.Drag = 2
		fumee.Acceleration = Vector3.new(0, 4, 0)
		fumee.Size = N({ { 0, 2.5, 0.8 }, { 1, 6, 1.5 } })
		fumee.Transparency = N({ { 0, 0.4 }, { 1, 1 } })
		fumee.Color = C({ { 0, rgb(60, 55, 50) }, { 1, rgb(110, 105, 100) } })
		fumee.LightInfluence = 1
		fumee.Rotation = NumberRange.new(0, 360)
		fumee.RotSpeed = NumberRange.new(-40, 40)
		rafale(fumee, 10, 0.08)
	else
		-- Repli sans texture de fumée : Smoke intégré, émis pendant 0,35 s.
		local fumee = ctx:Fumee("Fumee", 0.35)
		fumee.Color = rgb(60, 55, 50)
		fumee.Opacity = 0.5
		fumee.RiseVelocity = 6
		fumee.Size = 4
	end

	local flash = ctx:Lumiere("Flash", 0.45)
	flash.Brightness = 8
	flash.Range = 22
	flash.Color = ctx:Couleur(rgb(255, 170, 80))
	return {}
end

-- Gerbe d'étincelles avec gravité (meulage, court-circuit, coup de métal).
Recettes.Etincelles = function(ctx: Contexte): Plan
	local teinte = ctx:Teinte(C({ { 0, BLANC }, { 0.3, rgb(255, 210, 100) }, { 1, rgb(255, 100, 30) } }))

	local etincelles = ctx:Emetteur("Etincelles")
	etincelles.Lifetime = NumberRange.new(0.4, 0.8)
	etincelles.Speed = NumberRange.new(14, 28)
	etincelles.SpreadAngle = Vector2.new(40, 40)
	etincelles.Drag = 1.5
	etincelles.Acceleration = Vector3.new(0, -45, 0)
	etincelles.Orientation = Enum.ParticleOrientation.VelocityParallel
	etincelles.Squash = N({ { 0, -1.8 }, { 1, -0.6 } })
	etincelles.Size = N({ { 0, 0.22, 0.06 }, { 1, 0.05 } })
	etincelles.Transparency = N({ { 0, 0 }, { 0.8, 0.1 }, { 1, 1 } })
	etincelles.Color = teinte
	etincelles.LightEmission = 1
	rafale(etincelles, 26)

	local braises = ctx:Emetteur("Braises")
	braises.Lifetime = NumberRange.new(0.6, 1.1)
	braises.Speed = NumberRange.new(4, 9)
	braises.SpreadAngle = Vector2.new(60, 60)
	braises.Drag = 2
	braises.Acceleration = Vector3.new(0, -8, 0)
	braises.Size = N({ { 0, 0.15 }, { 1, 0 } })
	braises.Transparency = N({ { 0, 0 }, { 1, 1 } })
	braises.Color = teinte
	braises.LightEmission = 1
	rafale(braises, 6)

	local flash = ctx:Lumiere("Flash", 0.25)
	flash.Brightness = 2
	flash.Range = 8
	flash.Color = ctx:Couleur(rgb(255, 170, 70))
	return {}
end

-- Aura continue (buff, charge, état). Cible BasePart : particules sur la surface d'un cylindre ajusté à la part.
Recettes.Aura = function(ctx: Contexte): Plan
	local teinte = ctx:Teinte(C({ { 0, rgb(230, 205, 255) }, { 0.5, rgb(170, 110, 255) }, { 1, rgb(110, 60, 255) } }))
	local parent, volume = colonne(ctx, 5, 3)

	local grains = ctx:Emetteur("Grains", parent)
	if volume then
		formeColonne(grains)
		grains.Speed = NumberRange.new(0.2, 0.6)
		grains.Acceleration = Vector3.new(0, 5, 0)
	else
		grains.SpreadAngle = Vector2.new(30, 30)
		grains.Speed = NumberRange.new(2, 3.5)
		grains.Acceleration = Vector3.new(0, 1.5, 0)
	end
	grains.Rate = 22
	grains.Lifetime = NumberRange.new(0.9, 1.5)
	grains.Size = N({ { 0, 0 }, { 0.2, 0.35, 0.1 }, { 1, 0 } })
	grains.Transparency = N({ { 0, 0.2 }, { 1, 1 } })
	grains.Color = teinte
	grains.LightEmission = 1
	grains.Rotation = NumberRange.new(0, 360)
	grains.RotSpeed = NumberRange.new(-90, 90)

	local lueur = ctx:Emetteur("Lueur", parent)
	lueur.Texture = Textures.Halo or Textures.Etincelle
	lueur.Rate = 3
	lueur.Lifetime = NumberRange.new(1.2, 1.6)
	lueur.Size = N({ { 0, 2.5 }, { 0.5, 3.5 }, { 1, 2.5 } })
	lueur.Transparency = N({ { 0, 1 }, { 0.5, 0.85 }, { 1, 1 } })
	lueur.Color = teinte
	lueur.LightEmission = 1
	lueur.LockedToPart = true
	lueur.Rotation = NumberRange.new(0, 360)
	lueur.ZOffset = -0.5

	local lumiere = ctx:Lumiere("Lumiere")
	lumiere.Brightness = 1.2
	lumiere.Range = 10
	lumiere.Color = ctx:Couleur(rgb(170, 110, 255))
	return {}
end

-- Ramassage d'objet : éclat, étoiles qui jaillissent, anneau au sol, lumière dorée brève.
Recettes.Ramassage = function(ctx: Contexte): Plan
	local teinte = ctx:Teinte(C({ { 0, BLANC }, { 0.4, rgb(255, 225, 110) }, { 1, rgb(255, 170, 40) } }))

	local eclat = ctx:Emetteur("Eclat")
	eclat.Lifetime = NumberRange.new(0.18)
	eclat.Size = N({ { 0, 1 }, { 0.3, 2.6 }, { 1, 0 } })
	eclat.Transparency = N({ { 0, 0.15 }, { 1, 1 } })
	eclat.Color = teinte
	eclat.LightEmission = 1
	eclat.ZOffset = 0.5
	rafale(eclat, 1)

	local etoiles = ctx:Emetteur("Etoiles")
	etoiles.Lifetime = NumberRange.new(0.5, 0.9)
	etoiles.Speed = NumberRange.new(5, 10)
	etoiles.SpreadAngle = Vector2.new(40, 40)
	etoiles.Drag = 3
	etoiles.Acceleration = Vector3.new(0, -4, 0)
	etoiles.Size = N({ { 0, 0.6, 0.2 }, { 1, 0 } })
	etoiles.Transparency = N({ { 0, 0 }, { 0.7, 0.1 }, { 1, 1 } })
	etoiles.Color = teinte
	etoiles.LightEmission = 1
	etoiles.Rotation = NumberRange.new(0, 360)
	etoiles.RotSpeed = NumberRange.new(-180, 180)
	rafale(etoiles, 14)

	local anneau = ctx:Emetteur("Anneau", ctx:Attache("Anneau", ANNEAU))
	anneau.SpreadAngle = Vector2.new(180, 0)
	anneau.Lifetime = NumberRange.new(0.25, 0.35)
	anneau.Speed = NumberRange.new(12, 14)
	anneau.Drag = 6
	anneau.Size = N({ { 0, 0.4 }, { 1, 0.1 } })
	anneau.Transparency = N({ { 0, 0.1 }, { 1, 1 } })
	anneau.Color = teinte
	anneau.LightEmission = 1
	rafale(anneau, 20)

	local flash = ctx:Lumiere("Flash", 0.35)
	flash.Brightness = 3
	flash.Range = 8
	flash.Color = ctx:Couleur(rgb(255, 210, 90))
	return {}
end

-- Soin : bulles vertes qui montent pendant 1,2 s (options.Duree pour changer), éclat initial, lumière douce.
Recettes.Soin = function(ctx: Contexte): Plan
	local teinte = ctx:Teinte(C({ { 0, rgb(225, 255, 230) }, { 0.4, rgb(110, 255, 150) }, { 1, rgb(40, 200, 95) } }))
	local parent, volume = colonne(ctx, 5, 3)

	local bulles = ctx:Emetteur("Bulles", parent)
	if volume then
		formeColonne(bulles)
		bulles.Speed = NumberRange.new(0.2, 0.5)
	else
		bulles.SpreadAngle = Vector2.new(30, 30)
		bulles.Speed = NumberRange.new(2, 3.5)
	end
	bulles.Rate = 16
	bulles.Acceleration = Vector3.new(0, 6, 0)
	bulles.Lifetime = NumberRange.new(0.9, 1.3)
	bulles.Size = N({ { 0, 0 }, { 0.25, 0.45, 0.1 }, { 1, 0.1 } })
	bulles.Transparency = N({ { 0, 0.1 }, { 0.7, 0.3 }, { 1, 1 } })
	bulles.Color = teinte
	bulles.LightEmission = 0.8
	local croix = Textures.Croix
	if croix then
		bulles.Texture = croix -- symbole lisible : pas de rotation
	else
		bulles.Rotation = NumberRange.new(0, 360)
		bulles.RotSpeed = NumberRange.new(-60, 60)
	end

	local eclat = ctx:Emetteur("Eclat", parent)
	if volume then
		formeColonne(eclat)
	else
		eclat.SpreadAngle = Vector2.new(60, 60)
	end
	eclat.Lifetime = NumberRange.new(0.5, 0.8)
	eclat.Speed = NumberRange.new(3, 6)
	eclat.Acceleration = Vector3.new(0, 4, 0)
	eclat.Drag = 2
	eclat.Size = N({ { 0, 0.6 }, { 1, 0 } })
	eclat.Transparency = N({ { 0, 0 }, { 1, 1 } })
	eclat.Color = teinte
	eclat.LightEmission = 1
	rafale(eclat, 10)

	local lumiere = ctx:Lumiere("Lumiere")
	lumiere.Brightness = 1.5
	lumiere.Range = 9
	lumiere.Color = ctx:Couleur(rgb(110, 255, 150))
	return { DureeEmission = 1.2 }
end

-- Fumée continue (feu de camp, cheminée, véhicule endommagé). Textures.Fumee : ParticleEmitter éclairé par
-- la scène ; sinon Smoke intégré.
Recettes.Fumee = function(ctx: Contexte): Plan
	local texture = Textures.Fumee
	if texture then
		local fumee = ctx:Emetteur("Fumee")
		fumee.Texture = texture
		fumee.Rate = 6
		fumee.Lifetime = NumberRange.new(3, 5)
		fumee.Speed = NumberRange.new(2.5, 4)
		fumee.SpreadAngle = Vector2.new(12, 12)
		fumee.Acceleration = Vector3.new(0, 1.2, 0)
		fumee.Drag = 0.6
		fumee.WindAffectsDrag = true -- suit Workspace.GlobalWind (exige Drag > 0)
		fumee.Size = N({ { 0, 1.5, 0.4 }, { 1, 6, 1.2 } })
		fumee.Transparency = N({ { 0, 1 }, { 0.15, 0.55 }, { 1, 1 } })
		fumee.Color = ctx:Teinte(C({ { 0, rgb(95, 90, 85) }, { 1, rgb(150, 146, 140) } }))
		fumee.LightInfluence = 1
		fumee.Rotation = NumberRange.new(0, 360)
		fumee.RotSpeed = NumberRange.new(-25, 25)
	else
		local fumee = ctx:Fumee("Fumee")
		fumee.Color = ctx:Couleur(rgb(95, 90, 85))
		fumee.Opacity = 0.35
		fumee.RiseVelocity = 4
		fumee.Size = 3
	end
	return {}
end

-- Extrémités du Trail : plus grand axe de la part (lame, bâton, projectile) ou attachment + 1 stud en +Y.
-- Attachments frères de l'ancre (enfants directs de la part) : ils suivent la part.
local function extremitesTrainee(ctx: Contexte): (Attachment, Attachment)
	local part = ctx.Part
	if part then
		local dimensions = part.Size
		local axe = Vector3.yAxis
		local demi = dimensions.Y / 2
		if dimensions.X > dimensions.Y and dimensions.X >= dimensions.Z then
			axe, demi = Vector3.xAxis, dimensions.X / 2
		elseif dimensions.Z > dimensions.Y and dimensions.Z > dimensions.X then
			axe, demi = Vector3.zAxis, dimensions.Z / 2
		end
		local ecart = demi * 0.9 * ctx.Taille
		return ctx:Attache("Debut", CFrame.new(axe * ecart)), ctx:Attache("Fin", CFrame.new(-axe * ecart))
	elseif ctx.TypeCible == "Attachment" then
		return ctx.Ancre, ctx:Attache("Fin", CFrame.new(0, ctx.Taille, 0))
	end
	error("Trainee : cible BasePart ou Attachment requise (la traînée suit son déplacement)", 0)
end

-- Traînée continue derrière une part qui bouge (arme, projectile, personnage). Sans texture : couleur unie.
Recettes.Trainee = function(ctx: Contexte): Plan
	local a0, a1 = extremitesTrainee(ctx)
	local sillage = ctx:Sillage("Sillage", a0, a1)
	sillage.Lifetime = 0.3
	sillage.MinLength = 0.05
	sillage.FaceCamera = false
	sillage.Color = ctx:Teinte(C({ { 0, BLANC }, { 1, rgb(110, 210, 255) } }))
	sillage.Transparency = N({ { 0, 0.15 }, { 1, 1 } })
	sillage.WidthScale = N({ { 0, 1 }, { 1, 0.35 } })
	sillage.LightEmission = 0.6
	sillage.Brightness = 1.5
	local texture = Textures.Trainee
	if texture then
		sillage.Texture = texture
		sillage.TextureMode = Enum.TextureMode.Stretch
	end
	return {}
end

-- Rayon continu (laser, drain, lien) de la cible à options.Vers (obligatoire) : halo + cœur, étincelles au bout.
Recettes.Rayon = function(ctx: Contexte): Plan
	local vers = ctx.Vers
	assert(vers ~= nil, "Rayon : options.Vers est obligatoire (point ou instance d'arrivée)")
	local fin = ctx:Ancrer("Fin", vers)
	local teinte = ctx:Teinte(C({ { 0, rgb(150, 225, 255) }, { 1, rgb(60, 140, 255) } }))
	local principale = ctx:Couleur(rgb(90, 190, 255))

	local halo = ctx:Faisceau("Halo", ctx.Ancre, fin)
	halo.Width0 = 0.9
	halo.Width1 = 0.9
	halo.Color = teinte
	halo.Transparency = NumberSequence.new(0.35)
	halo.Brightness = 2
	local texture = Textures.Faisceau
	if texture then
		halo.Texture = texture
		halo.TextureMode = Enum.TextureMode.Wrap
		halo.TextureLength = 3
		halo.TextureSpeed = 1.5
	end

	local coeur = ctx:Faisceau("Coeur", ctx.Ancre, fin)
	coeur.Width0 = 0.22
	coeur.Width1 = 0.22
	coeur.Color = ColorSequence.new(principale:Lerp(BLANC, 0.75))
	coeur.Brightness = 4
	coeur.ZOffset = 0.05 -- devant le halo (évite le z-fighting entre beams)

	local source = ctx:Emetteur("Source")
	source.Rate = 8
	source.Lifetime = NumberRange.new(0.15, 0.25)
	source.Size = N({ { 0, 0.8 }, { 1, 1.4 } })
	source.Transparency = N({ { 0, 0.4 }, { 1, 1 } })
	source.Color = teinte
	source.LightEmission = 1
	source.Rotation = NumberRange.new(0, 360)
	source.ZOffset = 0.2

	local impact = ctx:Emetteur("Impact", fin)
	impact.Rate = 25
	impact.Lifetime = NumberRange.new(0.12, 0.25)
	impact.Speed = NumberRange.new(8, 14)
	impact.SpreadAngle = Vector2.new(180, 180)
	impact.Drag = 4
	impact.Orientation = Enum.ParticleOrientation.VelocityParallel
	impact.Squash = N({ { 0, -1.2 }, { 1, -0.4 } })
	impact.Size = N({ { 0, 0.2 }, { 1, 0 } })
	impact.Color = teinte
	impact.LightEmission = 1

	local lumiere = ctx:Lumiere("Lumiere", nil, fin)
	lumiere.Brightness = 1.5
	lumiere.Range = 8
	lumiere.Color = principale
	return {}
end

-- Éclair bref de options.Vers (défaut : 40 studs au-dessus) jusqu'à la cible : segments brisés qui scintillent
-- (3 flashs max, 1 si Réduire les animations), lueur, étincelles et flash à l'arrivée. options.Duree : 0,3 s.
Recettes.Eclair = function(ctx: Contexte): Plan
	local arrivee = ctx.Repere.Position
	local vers = ctx.Vers
	local depart = if vers ~= nil then ctx:PositionDe(vers) else arrivee + Vector3.new(0, 40 * ctx.Taille, 0)
	local trajet = arrivee - depart
	local longueur = trajet.Magnitude
	if longueur < 0.5 then
		error("Eclair : départ et arrivée confondus", 0)
	end
	local nombre = math.clamp(math.round(longueur / (4 * ctx.Taille)), 3, Limites.ECLAIR_SEGMENTS_MAX)
	local u, v = Outils.baseOrthonormee(trajet)
	local amplitude = math.min(longueur * 0.08, 3 * ctx.Taille)
	local alea = ctx.Aleatoire
	local repere = ctx.Repere

	-- Points enfants de l'ancre, repositionnés à chaque flash (positions calculées en monde au lancement).
	local points: { Attachment } = {}
	for i = 0, nombre do
		points[i + 1] = ctx:Sous(`Point{i}`, CFrame.identity)
	end
	local function tracer()
		for i = 0, nombre do
			local t = i / nombre
			local position = depart + trajet * t
			if i > 0 and i < nombre then
				local ecart = math.sin(math.pi * t) * amplitude
				position += (u * alea:NextNumber(-1, 1) + v * alea:NextNumber(-1, 1)) * ecart
			end
			points[i + 1].CFrame = CFrame.new(repere:PointToObjectSpace(position))
		end
	end
	tracer()

	local blanc = ctx:Couleur(rgb(210, 230, 255))
	local halo = ColorSequence.new(blanc:Lerp(rgb(90, 140, 255), 0.5))
	local traits: { Beam } = {}
	for i = 1, nombre do
		local t0, t1 = (i - 1) / nombre, i / nombre
		local trait = ctx:Faisceau(`Trait{i}`, points[i], points[i + 1])
		trait.Width0 = 0.5 - 0.25 * t0
		trait.Width1 = 0.5 - 0.25 * t1
		trait.Color = ColorSequence.new(blanc)
		trait.Brightness = 3
		trait.Segments = 1
		trait.ZOffset = 0.05
		table.insert(traits, trait)
		local lueur = ctx:Faisceau(`Lueur{i}`, points[i], points[i + 1])
		lueur.Width0 = trait.Width0 * 4
		lueur.Width1 = trait.Width1 * 4
		lueur.Color = halo
		lueur.Transparency = NumberSequence.new(0.75)
		lueur.Segments = 1
		table.insert(traits, lueur)
	end

	local etincelles = ctx:Emetteur("Etincelles")
	etincelles.Lifetime = NumberRange.new(0.15, 0.4)
	etincelles.Speed = NumberRange.new(15, 30)
	etincelles.SpreadAngle = Vector2.new(70, 70)
	etincelles.Drag = 4
	etincelles.Acceleration = Vector3.new(0, -40, 0)
	etincelles.Orientation = Enum.ParticleOrientation.VelocityParallel
	etincelles.Squash = N({ { 0, -1.5 }, { 1, -0.5 } })
	etincelles.Size = N({ { 0, 0.25, 0.08 }, { 1, 0 } })
	etincelles.Color = ColorSequence.new(blanc)
	etincelles.LightEmission = 1
	rafale(etincelles, 14)

	local flash = ctx:Lumiere("Flash", 0.35)
	flash.Brightness = 6
	flash.Range = 18
	flash.Color = blanc

	local duree = ctx.Duree or 0.3
	local nombreFlashs = if ctx.MouvementReduit then 1 else 3 -- au plus 3 flashs (seuil photosensible usuel)
	ctx:Processus(function()
		local periode = duree / nombreFlashs
		for k = 1, nombreFlashs do
			if k > 1 then
				tracer()
				for _, trait in traits do
					trait.Enabled = true
				end
			end
			if not ctx:Attendre(periode * 0.65) then
				return
			end
			if k < nombreFlashs then
				for _, trait in traits do
					trait.Enabled = false
				end
				if not ctx:Attendre(periode * 0.35) then
					return
				end
			end
		end
	end)
	return { DureeEmission = duree, DureeVie = 0.6 }
end

return Recettes
