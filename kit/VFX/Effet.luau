--!strict
-- Moteur des recettes : contexte, mise à l'échelle (Taille, Intensite), parentage, démarrage, arrêt, nettoyage.
-- Appelé par VFX.Jouer (init.luau) avec des réglages validés. S'exécute côté client, ou en Edit pour un aperçu.
--
-- Cycle : instances construites hors DataModel → échelle appliquée → racines parentées (tag VFX_Actif)
-- → rafales (EmitCount), émission continue (Rate > 0), lumières, processus → arrêt (Duree, Arreter, DureeMax)
-- → destruction après la durée de vie des particules. Filet Debris : destruction garantie même si le script
-- appelant est détruit (sauf effets continus sans durée, et Conserver = true).

local Debris = game:GetService("Debris")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local Limites = require(script.Parent.Limites)
local Outils = require(script.Parent.Outils)
local Sequences = require(script.Parent.Sequences)
local Textures = require(script.Parent.Textures)
local Types = require(script.Parent.Types)

type Cible = Types.Cible
type Contexte = Types.Contexte
type Plan = Types.Plan
type Poignee = Types.Poignee
type Recette = Types.Recette

export type Reglages = {
	Couleur: (Color3 | ColorSequence)?,
	Taille: number,
	Intensite: number,
	Duree: number?,
	DureeMax: number?,
	Vers: Cible?,
	Normale: Vector3?,
	Parent: (BasePart | Attachment)?,
	Conserver: boolean,
}

local PAS_ATTENTE = 0.1 -- granularité des minuteries (s) ; le gel est pris en compte à ce pas près
local FONDU_LUMIERE = 0.2 -- extinction des lumières persistantes à l'arrêt (s)
local MARGE_VIE = 0.1

local Effet = {}

local function poigneeInerte(nom: string): Poignee
	return {
		Nom = nom,
		Ancre = nil,
		EstActive = function(_self: Poignee): boolean
			return false
		end,
		Arreter = function(_self: Poignee, _immediat: boolean?) end,
		Figer = function(_self: Poignee, _fige: boolean) end,
		Detruire = function(_self: Poignee) end,
	}
end

function Effet.Lancer(nom: string, recette: Recette, cible: Cible, reglages: Reglages): Poignee
	local resolution = Outils.resoudre(cible, reglages.Normale)
	if resolution == nil then
		warn(`[VFX] {nom} : cible inutilisable (hors Workspace, détruite, ou Attachment sans part parente), ignoré`)
		return poigneeInerte(nom)
	end
	local repereInitial: CFrame = resolution.Repere
	local parentAncre: BasePart | Attachment = reglages.Parent or resolution.Parent
	local reduit = Outils.mouvementReduit()

	local etat = { demarre = false, arrete = false, termine = false, fige = false }
	local racines: { Instance } = {}
	local parents: { [Instance]: Instance } = {}
	local emetteurs: { ParticleEmitter } = {}
	local lumieres: { PointLight } = {}
	local flashs: { [PointLight]: number } = {}
	local fumees: { Smoke } = {}
	local impulsions: { [Smoke]: number } = {}
	local faisceaux: { Beam } = {}
	local sillages: { Trail } = {}
	local enAttente: { () -> () } = {}
	local threads: { thread } = {}
	local tweens: { Tween } = {}
	local connexions: { RBXScriptConnection } = {}
	local plan: Plan = {}
	local filetPose = false

	local ancre = Instance.new("Attachment")
	ancre.Name = `VFX_{nom}`
	ancre.CFrame = Outils.cframeMonde(parentAncre):ToObjectSpace(repereInitial)
	table.insert(racines, ancre)
	parents[ancre] = parentAncre

	local function appartient(instance: Instance): boolean
		for _, racine in racines do
			if instance == racine or instance:IsDescendantOf(racine) then
				return true
			end
		end
		return false
	end

	-- Dans l'arbre de l'effet : parenté tout de suite. Ailleurs (part ciblée, Terrain, Workspace) : nouvelle racine,
	-- parentée au démarrage et détruite au nettoyage.
	local function placer(instance: Instance, parent: Instance)
		if appartient(parent) then
			instance.Parent = parent
		else
			table.insert(racines, instance)
			parents[instance] = parent
		end
	end

	local function interrompu(sensibleArret: boolean): boolean
		return etat.termine or (sensibleArret and etat.arrete)
	end

	-- Attente qui ne décompte pas pendant le gel.
	local function attendre(secondes: number, sensibleArret: boolean): boolean
		local restant = secondes
		while restant > 0 do
			local ecoule = task.wait(math.min(restant, PAS_ATTENTE))
			if interrompu(sensibleArret) then
				return false
			end
			if not etat.fige then
				restant -= ecoule
			end
		end
		return not interrompu(sensibleArret)
	end

	local function lancer(fonction: () -> ())
		table.insert(threads, task.spawn(fonction))
	end

	local function finaliser()
		if etat.termine then
			return
		end
		etat.termine = true
		for _, connexion in connexions do
			connexion:Disconnect()
		end
		table.clear(connexions)
		for _, thread in threads do
			Outils.annuler(thread)
		end
		for _, tween in tweens do
			tween:Cancel()
		end
		for _, racine in racines do
			racine:Destroy()
		end
	end

	local function dureeVie(): number
		local fixe = plan.DureeVie
		if fixe then
			return math.max(fixe, 0)
		end
		local vie = 0
		for _, emetteur in emetteurs do
			vie = math.max(vie, Outils.dureeVieEmetteur(emetteur))
		end
		for _, sillage in sillages do
			vie = math.max(vie, sillage.Lifetime)
		end
		if #fumees > 0 then
			vie = math.max(vie, Limites.FUMEE_DUREE_VIE)
		end
		for _, lumiere in lumieres do
			vie = math.max(vie, flashs[lumiere] or FONDU_LUMIERE)
		end
		return vie + MARGE_VIE
	end

	local function poserFilet(delai: number)
		if filetPose or reglages.Conserver then
			return
		end
		filetPose = true
		for _, racine in racines do
			Debris:AddItem(racine, delai + Limites.MARGE_DEBRIS)
		end
	end

	local function arreter(immediat: boolean)
		if etat.termine then
			return
		end
		if immediat then
			finaliser()
			return
		end
		if etat.arrete then
			return
		end
		etat.arrete = true
		for _, thread in threads do
			Outils.annuler(thread)
		end
		for _, emetteur in emetteurs do
			emetteur.Enabled = false
		end
		for _, fumee in fumees do
			fumee.Enabled = false
		end
		for _, sillage in sillages do
			sillage.Enabled = false
		end
		for _, faisceau in faisceaux do
			faisceau.Enabled = false
		end
		for _, lumiere in lumieres do
			if flashs[lumiere] == nil and lumiere.Enabled then
				local tween = TweenService:Create(lumiere, TweenInfo.new(FONDU_LUMIERE), { Brightness = 0 })
				table.insert(tweens, tween)
				tween:Play()
			end
		end
		if reglages.Conserver then
			return
		end
		local vie = dureeVie()
		poserFilet(vie)
		lancer(function()
			if attendre(vie, false) then
				finaliser()
			end
		end)
	end

	local function figer(fige: boolean)
		if etat.termine or etat.fige == fige then
			return
		end
		etat.fige = fige
		for _, racine in racines do
			Outils.figer(racine, fige)
		end
		for _, tween in tweens do
			if fige and tween.PlaybackState == Enum.PlaybackState.Playing then
				tween:Pause()
			elseif not fige and tween.PlaybackState == Enum.PlaybackState.Paused then
				tween:Play()
			end
		end
	end

	-- Fabriques du contexte.

	local couleurOption = reglages.Couleur
	local teinteOption: ColorSequence? = if couleurOption ~= nil then Sequences.DepuisCouleur(couleurOption) else nil

	local function teinte(_self: Contexte, defaut: ColorSequence): ColorSequence
		return teinteOption or defaut
	end

	local function couleur(_self: Contexte, defaut: Color3): Color3
		local option = couleurOption
		local degrade = teinteOption
		if typeof(option) == "Color3" then
			return Sequences.Bornee(option)
		elseif degrade then
			return Sequences.Evaluer(degrade, 0.5)
		end
		return defaut
	end

	local function emetteur(_self: Contexte, nomEmetteur: string, parent: (BasePart | Attachment)?): ParticleEmitter
		local e = Instance.new("ParticleEmitter")
		e.Name = nomEmetteur
		-- Valeurs explicites : Instance.new et l'insertion Studio n'ont pas les mêmes défauts (LightInfluence 0 / 1).
		e.Enabled = false
		e.Rate = 0
		e.Texture = Textures.Etincelle
		e.Lifetime = NumberRange.new(1)
		e.Speed = NumberRange.new(0)
		e.Size = NumberSequence.new(1)
		e.Transparency = NumberSequence.new(0)
		e.Color = ColorSequence.new(Color3.new(1, 1, 1))
		e.LightEmission = 0
		e.LightInfluence = 0
		e.Brightness = 1
		placer(e, parent or ancre)
		table.insert(emetteurs, e)
		return e
	end

	local function lumiere(
		_self: Contexte,
		nomLumiere: string,
		flash: number?,
		parent: (BasePart | Attachment)?
	): PointLight
		local l = Instance.new("PointLight")
		l.Name = nomLumiere
		l.Shadows = false
		l.Brightness = 1
		l.Range = 8
		l.Color = Color3.new(1, 1, 1)
		l.Enabled = false
		placer(l, parent or ancre)
		table.insert(lumieres, l)
		if flash and flash > 0 then
			flashs[l] = flash
		end
		return l
	end

	local function fumee(_self: Contexte, nomFumee: string, impulsion: number?, parent: (BasePart | Attachment)?): Smoke
		local f = Instance.new("Smoke")
		f.Name = nomFumee
		f.Enabled = false
		f.Color = Color3.fromRGB(90, 86, 82)
		f.Opacity = 0.35
		f.RiseVelocity = 4
		f.Size = 3
		placer(f, parent or ancre)
		table.insert(fumees, f)
		if impulsion and impulsion > 0 then
			impulsions[f] = impulsion
		end
		return f
	end

	local function faisceau(_self: Contexte, nomFaisceau: string, a0: Attachment, a1: Attachment): Beam
		local b = Instance.new("Beam")
		b.Name = nomFaisceau
		b.Enabled = false
		b.Attachment0 = a0
		b.Attachment1 = a1
		b.FaceCamera = true
		b.Color = ColorSequence.new(Color3.new(1, 1, 1))
		b.Transparency = NumberSequence.new(0)
		b.LightEmission = 1
		b.LightInfluence = 0
		b.Brightness = 1
		b.Width0 = 1
		b.Width1 = 1
		b.CurveSize0 = 0
		b.CurveSize1 = 0
		b.Segments = 10
		b.Texture = ""
		b.TextureSpeed = 1
		placer(b, ancre)
		table.insert(faisceaux, b)
		return b
	end

	local function sillage(_self: Contexte, nomSillage: string, a0: Attachment, a1: Attachment): Trail
		local t = Instance.new("Trail")
		t.Name = nomSillage
		t.Enabled = false
		t.Attachment0 = a0
		t.Attachment1 = a1
		t.Lifetime = 0.5
		t.MinLength = 0.05
		t.MaxLength = 0
		t.FaceCamera = false
		t.Color = ColorSequence.new(Color3.new(1, 1, 1))
		t.Transparency = NumberSequence.new(0, 1)
		t.WidthScale = NumberSequence.new(1)
		t.LightEmission = 0
		t.LightInfluence = 0
		t.Brightness = 1
		t.Texture = ""
		placer(t, ancre)
		table.insert(sillages, t)
		return t
	end

	local function attache(_self: Contexte, nomAttache: string, decalage: CFrame): Attachment
		local a = Instance.new("Attachment")
		a.Name = nomAttache
		a.CFrame = ancre.CFrame * decalage
		placer(a, parentAncre)
		return a
	end

	local function sous(_self: Contexte, nomSous: string, decalage: CFrame): Attachment
		local a = Instance.new("Attachment")
		a.Name = nomSous
		a.CFrame = decalage
		placer(a, ancre)
		return a
	end

	local function ancrer(_self: Contexte, nomAncre: string, autre: Cible): Attachment
		local res = Outils.resoudre(autre, nil)
		if res then
			local a = Instance.new("Attachment")
			a.Name = nomAncre
			a.CFrame = Outils.cframeMonde(res.Parent):ToObjectSpace(res.Repere)
			placer(a, res.Parent)
			return a
		end
		error(`{nom} : cible secondaire inutilisable (hors Workspace, détruite, ou Attachment sans part parente)`, 2)
	end

	local function support(_self: Contexte, nomSupport: string, taille: Vector3, repere: CFrame?): Part
		local p = Instance.new("Part")
		p.Name = `VFX_{nom}_{nomSupport}`
		p.Anchored = true
		p.CanCollide = false
		p.CanTouch = false
		p.CanQuery = false
		p.CastShadow = false
		p.Locked = true
		p.Transparency = 1
		p.Size = taille:Max(Vector3.one * 0.05)
		p.CFrame = repere or repereInitial
		placer(p, Workspace)
		return p
	end

	local function positionDe(_self: Contexte, autre: Cible): Vector3
		local res = Outils.resoudre(autre, nil)
		if res then
			return res.Repere.Position
		end
		error(`{nom} : cible inutilisable (hors Workspace, détruite, ou Attachment sans part parente)`, 2)
	end

	local function processus(_self: Contexte, fonction: () -> ())
		if etat.termine then
			return
		end
		if etat.demarre then
			lancer(fonction)
		else
			table.insert(enAttente, fonction)
		end
	end

	local function attendreCtx(_self: Contexte, secondes: number): boolean
		return attendre(secondes, true)
	end

	local ctx: Contexte = {
		Nom = nom,
		Ancre = ancre,
		Part = resolution.Part,
		TypeCible = resolution.Type,
		Repere = repereInitial,
		Vers = reglages.Vers,
		Taille = reglages.Taille,
		Intensite = reglages.Intensite,
		Duree = reglages.Duree,
		MouvementReduit = reduit,
		Aleatoire = Random.new(),
		Teinte = teinte,
		Couleur = couleur,
		Emetteur = emetteur,
		Lumiere = lumiere,
		Fumee = fumee,
		Faisceau = faisceau,
		Sillage = sillage,
		Attache = attache,
		Sous = sous,
		Ancrer = ancrer,
		Support = support,
		PositionDe = positionDe,
		Processus = processus,
		Attendre = attendreCtx,
	}

	-- Construction (hors DataModel). Une recette qui échoue ne laisse aucune instance.
	local ok, resultat = pcall(recette, ctx)
	if not ok then
		for _, racine in racines do
			racine:Destroy()
		end
		error(`VFX.Jouer("{nom}") : {tostring(resultat)}`, 0)
	end
	if type(resultat) == "table" then
		plan = resultat
	end

	-- Mise à l'échelle générique : les recettes sont écrites pour Taille = 1 et Intensite = 1.
	local taille, intensite = reglages.Taille, reglages.Intensite
	if taille ~= 1 then
		for _, e in emetteurs do
			e.Size = Sequences.Echelle(e.Size, taille)
			e.Speed = NumberRange.new(e.Speed.Min * taille, e.Speed.Max * taille)
			e.Acceleration *= taille
		end
		for _, b in faisceaux do
			b.Width0 *= taille
			b.Width1 *= taille
		end
		for _, l in lumieres do
			l.Range *= taille
		end
		for _, f in fumees do
			f.Size = math.clamp(f.Size * taille, Limites.FUMEE_TAILLE_MIN, Limites.FUMEE_TAILLE_MAX)
			f.RiseVelocity =
				math.clamp(f.RiseVelocity * taille, -Limites.FUMEE_VITESSE_MAX, Limites.FUMEE_VITESSE_MAX)
		end
	end
	for _, e in emetteurs do
		e.Rate = math.min(e.Rate * intensite, Limites.RATE_MAX)
	end
	for _, f in fumees do
		f.Opacity = math.clamp(f.Opacity * intensite, 0, 1)
	end
	local facteurLumiere = math.min(math.sqrt(intensite), 2) * (if reduit then 0.5 else 1)
	for _, l in lumieres do
		l.Brightness *= facteurLumiere
		l.Range = math.min(l.Range, Limites.PORTEE_LUMIERE_MAX)
	end
	for _, b in faisceaux do
		b.Segments = math.max(b.Segments, Sequences.SegmentsRequis(b.Color, b.Transparency))
		b.Brightness = math.clamp(b.Brightness, 0, Limites.BRIGHTNESS_MAX)
	end
	for _, s in sillages do
		s.Lifetime = math.clamp(s.Lifetime, Limites.TRAIL_LIFETIME_MIN, Limites.TRAIL_LIFETIME_MAX)
		s.Brightness = math.clamp(s.Brightness, 0, Limites.BRIGHTNESS_MAX)
	end

	-- Parentage (en dernier : aucune émission ni rendu avant que tout soit réglé).
	for _, racine in racines do
		racine.Archivable = false -- jamais sauvegardé avec la place ni copié par Clone
		racine:AddTag(Outils.TAG)
		racine.Parent = parents[racine]
	end
	-- Racine détruite de l'extérieur (part ciblée détruite, NettoyerTout, Debris) : tout l'effet est nettoyé.
	for _, racine in racines do
		table.insert(connexions, racine.Destroying:Connect(finaliser))
	end

	-- Démarrage.
	etat.demarre = true
	Outils.emettre(emetteurs, intensite)
	for _, e in emetteurs do
		if e.Rate > 0 then
			e.Enabled = true
		end
	end
	for _, f in fumees do
		f.Enabled = true
		local impulsion = impulsions[f]
		if impulsion then
			lancer(function()
				if attendre(impulsion, true) then
					f.Enabled = false
				end
			end)
		end
	end
	for _, b in faisceaux do
		b.Enabled = true
	end
	for _, s in sillages do
		s.Enabled = true
	end
	for _, l in lumieres do
		l.Enabled = Outils.reserverLumiere(l)
		local flash = flashs[l]
		if flash and l.Enabled then
			local info = TweenInfo.new(flash, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
			local tween = TweenService:Create(l, info, { Brightness = 0 })
			table.insert(tweens, tween)
			tween:Play()
		end
	end
	for _, fonction in enAttente do
		lancer(fonction)
	end
	table.clear(enAttente)

	-- Planification de l'arrêt. Rafale pure (rien de continu, pas de durée) : arrêt dès la fin des impulsions
	-- Smoke ; les processus sont alors annulés aussitôt (une recette à processus doit donner DureeEmission).
	local continu = #faisceaux > 0 or #sillages > 0
	local impulsionMax = 0
	for _, e in emetteurs do
		if e.Enabled then
			continu = true
		end
	end
	for _, f in fumees do
		local impulsion = impulsions[f]
		if impulsion then
			impulsionMax = math.max(impulsionMax, impulsion)
		else
			continu = true
		end
	end
	for _, l in lumieres do
		if flashs[l] == nil then
			continu = true
		end
	end

	local duree: number? = reglages.Duree or plan.DureeEmission
	if duree == nil and not continu then
		duree = impulsionMax
	end
	local dureeMax = reglages.DureeMax
	if dureeMax then
		duree = if duree then math.min(duree, dureeMax) else dureeMax
	end
	if duree then
		local emission = math.max(duree, 0)
		poserFilet(emission + dureeVie())
		if emission <= 0 then
			arreter(false)
		else
			lancer(function()
				if attendre(emission, true) then
					arreter(false)
				end
			end)
		end
	end

	local poignee: Poignee = {
		Nom = nom,
		Ancre = ancre,
		EstActive = function(_self: Poignee): boolean
			return not etat.termine
		end,
		Arreter = function(_self: Poignee, immediat: boolean?)
			arreter(immediat == true)
		end,
		Figer = function(_self: Poignee, fige: boolean)
			figer(fige == true)
		end,
		Detruire = function(_self: Poignee)
			finaliser()
		end,
	}
	return poignee
end

return Effet
