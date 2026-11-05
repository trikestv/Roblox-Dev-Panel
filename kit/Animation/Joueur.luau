--!strict
-- Lecture d'animations en jeu : un lecteur par Animator, pistes chargées une fois et retrouvées par nom.
--
--   local lecteur = Joueur.Pour(humanoid)                 -- Humanoid, AnimationController, Animator ou Model
--   lecteur:Charger("Attaque")                            -- ID lu dans Ids.luau
--   lecteur:SurMarqueur("Attaque", "Impact", function(valeur) jouerSon(valeur) end)
--   lecteur:Jouer("Attaque", { Fondu = 0.05, Vitesse = 1.2 })
--   lecteur:Arreter("Attaque", 0.2)
--
-- Où l'appeler (doc Animator.yaml, LoadAnimation) :
--   · personnage du joueur local : côté CLIENT (LocalScript / Script RunContext Client) → répliqué à tous ;
--   · PNJ et tout modèle hors personnage joueur : côté SERVEUR → répliqué ; côté client = visible localement seul.
-- L'Animator doit venir du serveur (créé ici côté serveur s'il manque ; attendu 5 s côté client).
-- Sources acceptées par Charger : ID publié ("rbxassetid://…", "123", 123), Animation, AnimationClip, ou
-- DefinitionAnimation (ces deux dernières via ID temporaire : Studio seulement, pour tester avant publication).
-- Nettoyage automatique : Animator détruit ou sorti du jeu, mort du Humanoid. Après un respawn, rappeler Pour.

local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Ids = require(script.Parent.Ids)
local Sequence = require(script.Parent.Sequence)
local Types = require(script.Parent.Types)

type Lecteur = Types.Lecteur
type OptionsLecture = Types.OptionsLecture
type Source = Types.Source
type DefinitionAnimation = Types.DefinitionAnimation

type Entree = {
	Id: string,
	Animation: Animation,
	AnimationCreee: boolean,
	Clip: AnimationClip?,
	Piste: AnimationTrack,
	PisteCreee: boolean,
	Connexions: { RBXScriptConnection },
}

local Joueur = {}

Joueur.FONDU_DEFAUT = 0.1 -- > 0 : Stop(0) peut figer les joints si Motor.MaxVelocity = 0 (doc AnimationTrack.Stop)

-- Un lecteur par Animator et par environnement Luau.
local lecteurs: { [Animator]: Lecteur } = {}

local function nombre(valeur: any, defaut: number, nom: string): number
	if valeur == nil then
		return defaut
	end
	if typeof(valeur) ~= "number" or valeur ~= valeur or math.abs(valeur) == math.huge then
		error(`Option {nom} : nombre fini attendu, reçu {typeof(valeur)}`, 3)
	end
	return valeur
end

local function trouverAnimateur(cible: Instance): Animator
	if cible:IsA("Animator") then
		return cible :: Animator
	end
	local controleur: Instance? = nil
	if cible:IsA("Humanoid") or cible:IsA("AnimationController") then
		controleur = cible
	elseif cible:IsA("Model") then
		controleur = cible:FindFirstChildOfClass("Humanoid") or cible:FindFirstChildOfClass("AnimationController")
	end
	if controleur == nil then
		error(`Joueur.Pour : ni Humanoid ni AnimationController dans {cible:GetFullName()}`, 3)
	end
	local animateur: Animator? = controleur:FindFirstChildOfClass("Animator")
	if animateur == nil then
		if RunService:IsServer() then
			local nouveau = Instance.new("Animator")
			nouveau.Parent = controleur
			animateur = nouveau
		else
			local attendu = controleur:WaitForChild("Animator", 5)
			if attendu and attendu:IsA("Animator") then
				animateur = attendu :: Animator
			end
		end
	end
	if animateur == nil then
		error(`Joueur.Pour : aucun Animator sous {controleur:GetFullName()} (à créer côté serveur)`, 3)
	end
	return animateur
end

local function creerLecteur(animateur: Animator): Lecteur
	local entrees: { [string]: Entree } = {}
	local cycleDeVie: { RBXScriptConnection } = {}
	local detruit = false
	local lecteur: Lecteur

	local function verifier(methode: string)
		if detruit then
			error(`Lecteur:{methode} : lecteur détruit (rappeler Joueur.Pour après un respawn)`, 3)
		end
	end

	local function liberer(entree: Entree)
		for _, connexion in entree.Connexions do
			connexion:Disconnect()
		end
		table.clear(entree.Connexions)
		if entree.PisteCreee then
			pcall(function()
				entree.Piste:Stop(0)
				entree.Piste:Destroy()
			end)
		end
		if entree.AnimationCreee then
			entree.Animation:Destroy()
		end
		if entree.Clip then
			entree.Clip:Destroy()
		end
	end

	-- Source → Animation (+ créée par nous ?, + clip à détruire avec l'entrée).
	local function resoudre(nom: string, source: Source?): (Animation, boolean, AnimationClip?)
		local valeur: any = source
		if valeur == nil then
			local id = Ids[nom]
			if id == nil or id == "" then
				error(
					`Lecteur:Charger : pas de source pour « {nom} » et Ids.{nom} vide. Publier l'animation puis coller `
						.. `son ID dans Kit/Animation/Ids.luau, ou passer une source (définition, clip) pour tester dans Studio`,
					3
				)
			end
			valeur = id
		end
		local genre = typeof(valeur)
		if genre == "number" then
			if valeur <= 0 or valeur % 1 ~= 0 then
				error(`Lecteur:Charger : ID numérique invalide pour « {nom} » ({valeur})`, 3)
			end
			valeur = string.format("%d", valeur)
			genre = "string"
		end
		if genre == "string" then
			local texte = valeur :: string
			if string.match(texte, "^%d+$") then
				texte = "rbxassetid://" .. texte
			end
			if texte == "" then
				error(`Lecteur:Charger : ID vide pour « {nom} »`, 3)
			end
			local animation = Instance.new("Animation")
			animation.Name = nom
			animation.AnimationId = texte
			return animation, true, nil
		end
		if genre == "Instance" then
			local instance = valeur :: Instance
			if instance:IsA("Animation") then
				return instance :: Animation, false, nil
			end
			if instance:IsA("AnimationClip") then
				local animation = Instance.new("Animation")
				animation.Name = nom
				animation.AnimationId = Sequence.IdTemporaire(instance :: AnimationClip)
				return animation, true, nil
			end
		end
		if genre == "table" then
			local def = valeur :: DefinitionAnimation
			local modele = animateur:FindFirstAncestorOfClass("Model")
			local clip = Sequence.Creer(def, if modele then { Modele = modele } else nil)
			local animation = Instance.new("Animation")
			animation.Name = nom
			animation.AnimationId = Sequence.IdTemporaire(clip)
			return animation, true, clip
		end
		error(`Lecteur:Charger : source invalide pour « {nom} » ({genre})`, 3)
	end

	lecteur = {
		Animateur = animateur,

		Charger = function(_: Lecteur, nom: string, source: Source?): AnimationTrack
			verifier("Charger")
			if typeof(nom) ~= "string" or nom == "" then
				error("Lecteur:Charger : nom (texte non vide) attendu", 2)
			end
			if not animateur:IsDescendantOf(Workspace) then
				error(`Lecteur:Charger : {animateur:GetFullName()} hors de Workspace (LoadAnimation impossible)`, 2)
			end
			local animation, animationCreee, clip = resoudre(nom, source)
			local id = animation.AnimationId
			local ancienne = entrees[nom]
			if ancienne then
				if ancienne.Id == id then
					if animationCreee then
						animation:Destroy()
					end
					if clip then
						clip:Destroy()
					end
					return ancienne.Piste
				end
				liberer(ancienne)
				entrees[nom] = nil
			end
			-- LoadAnimation crée toujours une nouvelle piste : réutiliser celle de même ID si elle existe déjà.
			-- AnimationTrack? : nil si aucune piste chargée [Animator.yaml GetTrackByAnimationId] ; la définition de
			-- luau-lsp omet le « ? ».
			local existante: AnimationTrack? = animateur:GetTrackByAnimationId(id)
			local piste: AnimationTrack = if existante then existante else animateur:LoadAnimation(animation)
			entrees[nom] = {
				Id = id,
				Animation = animation,
				AnimationCreee = animationCreee,
				Clip = clip,
				Piste = piste,
				PisteCreee = existante == nil,
				Connexions = {},
			}
			return piste
		end,

		Jouer = function(self: Lecteur, nom: string, options: OptionsLecture?): AnimationTrack
			verifier("Jouer")
			local entree = entrees[nom]
			local piste = if entree then entree.Piste else self:Charger(nom)
			local fondu = math.max(nombre(options and options.Fondu, Joueur.FONDU_DEFAUT, "Fondu"), 0)
			local poids = math.max(nombre(options and options.Poids, 1, "Poids"), 0)
			local vitesse = nombre(options and options.Vitesse, 1, "Vitesse")
			if options and options.Priorite then
				piste.Priority = options.Priorite
			end
			if options and options.Boucle ~= nil then
				piste.Looped = options.Boucle
			end
			piste:Play(fondu, poids, vitesse)
			return piste
		end,

		Arreter = function(_: Lecteur, nom: string, fondu: number?)
			verifier("Arreter")
			local entree = entrees[nom]
			if entree then
				entree.Piste:Stop(math.max(nombre(fondu, Joueur.FONDU_DEFAUT, "fondu"), 0))
			end
		end,

		ArreterTout = function(_: Lecteur, fondu: number?)
			verifier("ArreterTout")
			local duree = math.max(nombre(fondu, Joueur.FONDU_DEFAUT, "fondu"), 0)
			for _, entree in entrees do
				if entree.Piste.IsPlaying then
					entree.Piste:Stop(duree)
				end
			end
		end,

		Piste = function(_: Lecteur, nom: string): AnimationTrack?
			local entree = entrees[nom]
			return if entree then entree.Piste else nil
		end,

		EstEnCours = function(_: Lecteur, nom: string): boolean
			local entree = entrees[nom]
			return entree ~= nil and entree.Piste.IsPlaying
		end,

		-- Rappel à chaque KeyframeMarker « marqueur » de la piste (valeur = KeyframeMarker.Value, "" si vide).
		-- Effets client seulement : aucune conséquence gameplay ne doit dépendre d'un marqueur reçu d'un client.
		SurMarqueur = function(
			self: Lecteur,
			nom: string,
			marqueur: string,
			rappel: (valeur: string) -> ()
		): RBXScriptConnection
			verifier("SurMarqueur")
			if entrees[nom] == nil then
				self:Charger(nom)
			end
			local entree = entrees[nom]
			local connexion = entree.Piste:GetMarkerReachedSignal(marqueur):Connect(function(valeur: any)
				rappel(if typeof(valeur) == "string" then valeur else "")
			end)
			table.insert(entree.Connexions, connexion)
			return connexion
		end,

		Detruire = function(_: Lecteur)
			if detruit then
				return
			end
			detruit = true
			for _, connexion in cycleDeVie do
				connexion:Disconnect()
			end
			table.clear(cycleDeVie)
			for _, entree in entrees do
				liberer(entree)
			end
			table.clear(entrees)
			if lecteurs[animateur] == lecteur then
				lecteurs[animateur] = nil
			end
		end,

		EstDetruit = function(_: Lecteur): boolean
			return detruit
		end,
	}

	table.insert(
		cycleDeVie,
		animateur.Destroying:Connect(function()
			lecteur:Detruire()
		end)
	)
	table.insert(
		cycleDeVie,
		animateur.AncestryChanged:Connect(function()
			if not animateur:IsDescendantOf(game) then
				lecteur:Detruire()
			end
		end)
	)
	local parent = animateur.Parent
	if parent and parent:IsA("Humanoid") then
		table.insert(
			cycleDeVie,
			(parent :: Humanoid).Died:Connect(function()
				lecteur:Detruire()
			end)
		)
		-- Died n'est pas émis si Health tombe à 0 dans la frame où le Humanoid apparaît (le Humanoid passe en
		-- FallingDown, vu en Studio le 2026-11-05) : Health ≤ 0 détruit aussi le lecteur.
		table.insert(
			cycleDeVie,
			(parent :: Humanoid).HealthChanged:Connect(function(sante: number)
				if sante <= 0 and not lecteur:EstDetruit() then
					lecteur:Detruire()
				end
			end)
		)
	end

	lecteurs[animateur] = lecteur
	return lecteur
end

-- Lecteur de la cible (le même à chaque appel tant qu'il n'est pas détruit). Peut céder 5 s côté client si
-- l'Animator n'est pas encore répliqué.
function Joueur.Pour(cible: Humanoid | AnimationController | Animator | Model): Lecteur
	if typeof(cible) ~= "Instance" then
		error("Joueur.Pour : Humanoid, AnimationController, Animator ou Model attendu", 2)
	end
	local animateur = trouverAnimateur(cible :: Instance)
	local existant = lecteurs[animateur]
	if existant and not existant:EstDetruit() then
		return existant
	end
	return creerLecteur(animateur)
end

return Joueur
