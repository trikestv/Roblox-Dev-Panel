--!strict
-- Animations 100 % code pour des objets (aucun asset, aucune publication) :
--   Tourner (rotation continue), Flotter (va-et-vient vertical), Pulser (échelle), Porte (charnière, TweenService),
--   Recul (coup bref sur caméra, joint d'arme ou objet ancré).
-- Chaque fonction renvoie une poignée : Arreter() rend l'objet à son état d'origine ; destruction de l'objet =
-- arrêt automatique. Les continues tournent sur RunService.Heartbeat (Recul : rendu caméra / PreSimulation).
--
-- Où les lancer :
--   · décor (pièce qui tourne, bonus qui flotte) : CLIENT, chaque client anime sa copie, fluide et gratuit en
--     réseau. Côté serveur ça marche aussi, mais chaque frame réplique un CFrame à tous les joueurs.
--   · Porte : le SERVEUR décide d'ouvrir (droits, clé…). Simple : Porte côté serveur (collision à jour pour
--     tous). Plus fluide : le serveur pose un attribut "Ouverte", chaque client appelle Ouvrir/Fermer en local.
--   · Recul : CLIENT (caméra du joueur, arme en vue locale). Purement visuel.
-- Objets animés par PivotTo : ancrés (Anchored = true), sinon la physique les combat.

local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local Types = require(script.Parent.Types)

type Poignee = Types.Poignee
type PoigneePorte = Types.PoigneePorte

export type OptionsTourner = {
	Axe: Vector3?, -- axe local de l'objet, défaut Y (vertical)
	Vitesse: number?, -- degrés par seconde, défaut 90 (négatif = sens inverse)
}

export type OptionsFlotter = {
	Amplitude: number?, -- studs, défaut 0.5
	Periode: number?, -- secondes par aller-retour, défaut 2
	Rotation: number?, -- degrés par seconde autour de Y local, défaut 0
	Phase: number?, -- décalage en fraction de période (0–1), pour désynchroniser plusieurs objets
}

export type OptionsPulser = {
	Echelle: number?, -- échelle maximale, défaut 1.1 (oscille entre 1 et Echelle)
	Periode: number?, -- secondes, défaut 1
}

export type OptionsPorte = {
	Angle: number?, -- degrés d'ouverture, défaut 90 (négatif = autre sens)
	Duree: number?, -- secondes pour une ouverture complète, défaut 0.5
	Charniere: CFrame?, -- repère monde de la charnière. Défaut : pivot si Model ou PivotOffset réglé,
	-- sinon bord -X de la part (porte faite d'une part, charnière à gauche vue de l'avant)
	Axe: Vector3?, -- axe dans le repère de la charnière, défaut Y
	Style: Enum.EasingStyle?, -- défaut Quad
	Direction: Enum.EasingDirection?, -- défaut Out
}

export type OptionsRecul = {
	Angle: number?, -- degrés vers le haut (+X local), défaut 3
	Recul: number?, -- studs vers l'arrière (+Z local), défaut 0.15
	Lateral: number?, -- amplitude aléatoire du lacet, degrés, défaut 0
	Duree: number?, -- secondes, défaut 0.18 (montée 20 %, retour 80 %)
}

export type CibleRecul = Camera | Motor6D | AnimationConstraint | PVInstance

local Procedural = {}

local DEUX_PI = 2 * math.pi
local MONTEE = 0.2
local compteurRecul = 0

local function nombre(valeur: any, defaut: number, nom: string, minimum: number?): number
	if valeur == nil then
		return defaut
	end
	if typeof(valeur) ~= "number" or valeur ~= valeur or math.abs(valeur) == math.huge then
		error(`Option {nom} : nombre fini attendu, reçu {typeof(valeur)}`, 3)
	end
	if minimum ~= nil and valeur < minimum then
		error(`Option {nom} : {valeur} < {minimum}`, 3)
	end
	return valeur
end

local function axeUnitaire(axe: Vector3?, nom: string): Vector3
	local a = axe or Vector3.yAxis
	if typeof(a) ~= "Vector3" or a.Magnitude ~= a.Magnitude or a.Magnitude < 1e-6 then
		error(`Option {nom} : Vector3 non nul attendu`, 3)
	end
	return a.Unit
end

local function exigerInstance(cible: any, classe: string, fonction: string)
	if typeof(cible) ~= "Instance" or not (cible :: Instance):IsA(classe) then
		error(`Procedural.{fonction} : {classe} attendu, reçu {typeof(cible)}`, 3)
	end
end

-- Poignée commune. liberer(restaurer) : déconnecte, et rétablit l'état d'origine si restaurer.
-- Renvoie aussi `finir` pour les animations qui s'arrêtent seules.
local function creerPoignee(cible: Instance, liberer: (restaurer: boolean) -> ()): (Poignee, (restaurer: boolean) -> ())
	local active = true
	local destruction: RBXScriptConnection? = nil
	local function finir(restaurer: boolean)
		if not active then
			return
		end
		active = false
		if destruction then
			destruction:Disconnect()
		end
		liberer(restaurer)
	end
	destruction = cible.Destroying:Connect(function()
		finir(false)
	end)
	local poignee: Poignee = {
		Arreter = function(_: Poignee)
			finir(true)
		end,
		EstActive = function(_: Poignee): boolean
			return active
		end,
	}
	return poignee, finir
end

-- Rotation continue autour d'un axe local passant par le pivot.
function Procedural.Tourner(cible: PVInstance, options: OptionsTourner?): Poignee
	exigerInstance(cible, "PVInstance", "Tourner")
	local axe = axeUnitaire(options and options.Axe, "Axe")
	local vitesse = math.rad(nombre(options and options.Vitesse, 90, "Vitesse"))
	local base = cible:GetPivot()
	local angle = 0
	local connexion = RunService.Heartbeat:Connect(function(dt: number)
		angle = (angle + vitesse * dt) % DEUX_PI
		cible:PivotTo(base * CFrame.fromAxisAngle(axe, angle))
	end)
	local poignee = creerPoignee(cible, function(restaurer: boolean)
		connexion:Disconnect()
		if restaurer and cible.Parent then
			cible:PivotTo(base)
		end
	end)
	return poignee
end

-- Va-et-vient vertical (axe Y du monde) en sinus, rotation optionnelle autour de Y local.
function Procedural.Flotter(cible: PVInstance, options: OptionsFlotter?): Poignee
	exigerInstance(cible, "PVInstance", "Flotter")
	local amplitude = nombre(options and options.Amplitude, 0.5, "Amplitude")
	local periode = nombre(options and options.Periode, 2, "Periode", 0.05)
	local rotation = math.rad(nombre(options and options.Rotation, 0, "Rotation"))
	local phase = nombre(options and options.Phase, 0, "Phase")
	local base = cible:GetPivot()
	local temps = 0
	local connexion = RunService.Heartbeat:Connect(function(dt: number)
		temps += dt
		local hauteur = amplitude * math.sin(DEUX_PI * (temps / periode + phase))
		local lacet = (rotation * temps) % DEUX_PI
		cible:PivotTo(CFrame.new(0, hauteur, 0) * base * CFrame.Angles(0, lacet, 0))
	end)
	local poignee = creerPoignee(cible, function(restaurer: boolean)
		connexion:Disconnect()
		if restaurer and cible.Parent then
			cible:PivotTo(base)
		end
	end)
	return poignee
end

-- Échelle qui oscille entre 1 et Echelle. Model : Model:ScaleTo (tout le contenu, coûteux sur un gros modèle).
-- BasePart : Size seulement (enfants, Attachments et Decals non mis à l'échelle), CFrame conservé.
function Procedural.Pulser(cible: BasePart | Model, options: OptionsPulser?): Poignee
	if typeof(cible) ~= "Instance" then
		error("Procedural.Pulser : BasePart ou Model attendu", 2)
	end
	local instance = cible :: Instance
	local echelle = nombre(options and options.Echelle, 1.1, "Echelle", 0.01)
	local periode = nombre(options and options.Periode, 1, "Periode", 0.05)
	local appliquer: (facteur: number) -> ()
	if instance:IsA("Model") then
		local modele = instance :: Model
		local base = modele:GetScale()
		appliquer = function(facteur: number)
			modele:ScaleTo(base * facteur)
		end
	elseif instance:IsA("BasePart") then
		local partie = instance :: BasePart
		local taille = partie.Size
		local repere = partie.CFrame
		appliquer = function(facteur: number)
			partie.Size = taille * facteur
			partie.CFrame = repere
		end
	else
		error(`Procedural.Pulser : BasePart ou Model attendu, reçu {instance.ClassName}`, 2)
	end
	local temps = 0
	local connexion = RunService.Heartbeat:Connect(function(dt: number)
		temps += dt
		local alpha = 0.5 - 0.5 * math.cos(DEUX_PI * temps / periode)
		appliquer(1 + (echelle - 1) * alpha)
	end)
	local poignee = creerPoignee(instance, function(restaurer: boolean)
		connexion:Disconnect()
		if restaurer and instance.Parent then
			appliquer(1)
		end
	end)
	return poignee
end

-- Porte sur charnière animée par TweenService (NumberValue interne → PivotTo). Démarre fermée (état actuel).
-- Une ouverture interrompue repart de l'angle courant, durée proportionnelle au chemin restant.
function Procedural.Porte(porte: BasePart | Model, options: OptionsPorte?): PoigneePorte
	exigerInstance(porte, "PVInstance", "Porte")
	local pv = porte :: PVInstance
	local angle = nombre(options and options.Angle, 90, "Angle")
	local duree = nombre(options and options.Duree, 0.5, "Duree", 0)
	local axe = axeUnitaire(options and options.Axe, "Axe")
	local style: Enum.EasingStyle = (options and options.Style) or Enum.EasingStyle.Quad
	local direction: Enum.EasingDirection = (options and options.Direction) or Enum.EasingDirection.Out

	local pivotFerme = pv:GetPivot()
	local charniere: CFrame
	if options and options.Charniere then
		charniere = options.Charniere
	elseif pv:IsA("BasePart") and (pv :: BasePart).PivotOffset == CFrame.identity then
		local partie = pv :: BasePart
		charniere = partie.CFrame * CFrame.new(-partie.Size.X / 2, 0, 0)
	else
		charniere = pivotFerme
	end
	local decalage = charniere:Inverse() * pivotFerme

	local valeur = Instance.new("NumberValue")
	valeur.Value = 0
	local ouverte = false
	local active = true
	local tween: Tween? = nil

	local changement = valeur:GetPropertyChangedSignal("Value"):Connect(function()
		pv:PivotTo(charniere * CFrame.fromAxisAngle(axe, math.rad(valeur.Value)) * decalage)
	end)

	local function aller(angleCible: number)
		if tween then
			tween:Cancel()
			tween = nil
		end
		local restant = math.abs(angleCible - valeur.Value)
		local temps = if angle ~= 0 then duree * restant / math.abs(angle) else 0
		if temps <= 0 then
			valeur.Value = angleCible
			return
		end
		local nouveau = TweenService:Create(valeur, TweenInfo.new(temps, style, direction), { Value = angleCible })
		tween = nouveau
		nouveau:Play()
	end

	local destruction: RBXScriptConnection? = nil
	local function finir(restaurer: boolean)
		if not active then
			return
		end
		active = false
		if destruction then
			destruction:Disconnect()
		end
		if tween then
			tween:Cancel()
		end
		changement:Disconnect()
		valeur:Destroy()
		if restaurer and pv.Parent then
			pv:PivotTo(pivotFerme)
		end
	end
	destruction = pv.Destroying:Connect(function()
		finir(false)
	end)

	local poignee: PoigneePorte = {
		Ouvrir = function(_: PoigneePorte)
			if active then
				ouverte = true
				aller(angle)
			end
		end,
		Fermer = function(_: PoigneePorte)
			if active then
				ouverte = false
				aller(0)
			end
		end,
		Basculer = function(self: PoigneePorte)
			if ouverte then
				self:Fermer()
			else
				self:Ouvrir()
			end
		end,
		EstOuverte = function(_: PoigneePorte): boolean
			return ouverte
		end,
		Arreter = function(_: PoigneePorte)
			finir(true)
		end,
		EstActive = function(_: PoigneePorte): boolean
			return active
		end,
	}
	return poignee
end

-- Coup bref (montée rapide puis retour doux), s'arrête seul après Duree. Plusieurs Recul se cumulent.
--   Camera : client seulement. Décalage appliqué juste après le script caméra (RenderPriority.Camera + 1) et
--            retiré juste avant lui (Camera - 1) : la visée du joueur n'est pas modifiée durablement.
--   Motor6D / AnimationConstraint : multiplié dans Transform en PreSimulation, après l'Animator (doc
--            RunService.PreSimulation) : se superpose aux animations. Axes = repère du joint.
--   PVInstance : objet ancré immobile (tourelle, canon) : PivotTo(base * décalage).
function Procedural.Recul(cible: CibleRecul, options: OptionsRecul?): Poignee
	if typeof(cible) ~= "Instance" then
		error("Procedural.Recul : Camera, Motor6D, AnimationConstraint ou PVInstance attendu", 2)
	end
	local instance = cible :: Instance
	local angle = math.rad(nombre(options and options.Angle, 3, "Angle"))
	local recul = nombre(options and options.Recul, 0.15, "Recul")
	local lateral = math.rad(nombre(options and options.Lateral, 0, "Lateral"))
	local duree = nombre(options and options.Duree, 0.18, "Duree", 0.02)
	local lacet = (math.random() * 2 - 1) * lateral

	local function decalage(t: number): CFrame
		local u = math.clamp(t / duree, 0, 1)
		local f = if u < MONTEE
			then math.sin(u / MONTEE * math.pi / 2)
			else 1 - TweenService:GetValue(
				(u - MONTEE) / (1 - MONTEE),
				Enum.EasingStyle.Sine,
				Enum.EasingDirection.InOut
			)
		return CFrame.new(0, 0, recul * f) * CFrame.Angles(angle * f, lacet * f, 0)
	end

	local temps = 0

	if instance:IsA("Camera") then
		if not RunService:IsClient() then
			error("Procedural.Recul : caméra côté client seulement", 2)
		end
		local camera = instance :: Camera
		compteurRecul += 1
		local nomAvant = `KitAnimation_ReculAvant{compteurRecul}`
		local nomApres = `KitAnimation_ReculApres{compteurRecul}`
		local applique = CFrame.identity
		local finir: (restaurer: boolean) -> ()
		local poignee: Poignee
		poignee, finir = creerPoignee(camera, function(restaurer: boolean)
			RunService:UnbindFromRenderStep(nomAvant)
			RunService:UnbindFromRenderStep(nomApres)
			if restaurer then
				camera.CFrame = camera.CFrame * applique:Inverse()
			end
			applique = CFrame.identity
		end)
		RunService:BindToRenderStep(nomAvant, Enum.RenderPriority.Camera.Value - 1, function()
			camera.CFrame = camera.CFrame * applique:Inverse()
			applique = CFrame.identity
		end)
		RunService:BindToRenderStep(nomApres, Enum.RenderPriority.Camera.Value + 1, function(dt: number)
			temps += dt
			applique = decalage(temps)
			camera.CFrame = camera.CFrame * applique
			if temps >= duree then
				finir(true)
			end
		end)
		return poignee
	end

	if instance:IsA("Motor6D") or instance:IsA("AnimationConstraint") then
		local motor: Motor6D? = if instance:IsA("Motor6D") then instance :: Motor6D else nil
		local contrainte: AnimationConstraint? = if motor == nil then instance :: AnimationConstraint else nil
		local function lire(): CFrame
			if motor then
				return motor.Transform
			end
			return (contrainte :: AnimationConstraint).Transform
		end
		local function ecrire(valeur: CFrame)
			if motor then
				motor.Transform = valeur
			else
				local c = contrainte :: AnimationConstraint
				c.Transform = valeur
			end
		end
		-- Si personne n'a réécrit Transform depuis notre dernière frame (joint non animé), retirer notre
		-- décalage précédent avant d'appliquer le nouveau : pas de dérive.
		local dernierEcrit: CFrame? = nil
		local dernierDecalage = CFrame.identity
		-- Comparaison tolérante : AnimationConstraint arrondit la rotation de Transform à l'écriture (relu ≠ écrit,
		-- vu en Studio le 2026-11-05) ; une égalité stricte croirait le joint réécrit et cumulerait le décalage.
		local function inchange(actuel: CFrame): boolean
			return dernierEcrit ~= nil and actuel:FuzzyEq(dernierEcrit :: CFrame, 1e-4)
		end
		local function retirer()
			local actuel = lire()
			if inchange(actuel) then
				ecrire(actuel * dernierDecalage:Inverse())
			end
			dernierEcrit = nil
			dernierDecalage = CFrame.identity
		end
		local finir: (restaurer: boolean) -> ()
		local poignee: Poignee
		local connexion: RBXScriptConnection
		connexion = RunService.PreSimulation:Connect(function(dt: number)
			temps += dt
			local actuel = lire()
			local base = if inchange(actuel) then actuel * dernierDecalage:Inverse() else actuel
			dernierDecalage = decalage(temps)
			local nouveau = base * dernierDecalage
			ecrire(nouveau)
			dernierEcrit = nouveau
			if temps >= duree then
				finir(true)
			end
		end)
		poignee, finir = creerPoignee(instance, function(restaurer: boolean)
			connexion:Disconnect()
			if restaurer then
				retirer()
			end
		end)
		return poignee
	end

	if instance:IsA("PVInstance") then
		local objet = instance :: PVInstance
		local base = objet:GetPivot()
		local finir: (restaurer: boolean) -> ()
		local poignee: Poignee
		local connexion: RBXScriptConnection
		connexion = RunService.Heartbeat:Connect(function(dt: number)
			temps += dt
			objet:PivotTo(base * decalage(temps))
			if temps >= duree then
				finir(true)
			end
		end)
		poignee, finir = creerPoignee(objet, function(restaurer: boolean)
			connexion:Disconnect()
			if restaurer and objet.Parent then
				objet:PivotTo(base)
			end
		end)
		return poignee
	end

	error(`Procedural.Recul : classe non gérée ({instance.ClassName})`, 2)
end

return Procedural
