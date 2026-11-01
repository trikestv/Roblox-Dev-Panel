--!strict
-- Fenêtre modale : fond assombri (Voile) + panneau centré avec titre, bouton de fermeture et Contenu.
-- Deux ScreenGui : « <Nom>_Voile » (ScreenInsets None : le voile couvre tout l'écran, top bar comprise ; c'est
-- un fond, seul usage admis de None) et « <Nom> » (CoreUISafeInsets : le panneau reste dans la zone sûre).
-- Ouverture : voile en fondu + panneau 90 % → 100 % (Back). Fermeture : inverse, puis Enabled = false.
-- Pendant l'ouverture : la souris est libérée (GuiButton.Modal), le voile bloque tous les clics (InputSink All),
-- B (manette) ferme, la manette sélectionne le premier élément, les contrôles tactiles sont masqués.
-- Pas de CanvasGroup (fondu du contenu) : texture plafonnée par appareil, contenu vide au-delà sur mobile modeste.

local ContextActionService = game:GetService("ContextActionService")
local GuiService = game:GetService("GuiService")
local UserInputService = game:GetService("UserInputService")

local Anim = require(script.Parent.Anim)
local Bouton = require(script.Parent.Bouton)
local Briques = require(script.Parent.Briques)
local Ecran = require(script.Parent.Ecran)
local Nettoyeur = require(script.Parent.Nettoyeur)
local Theme = require(script.Parent.Theme)
local Types = require(script.Parent.Types)

local Fenetre = {}

local compteur = 0
-- DisplayOrder du voile de chaque fenêtre ouverte : la dernière ouverte passe devant (couche modale 20 à 29).
local ordresOuverts: { [number]: number } = {}
local masquages = 0
local controlesAvant = true

local function reserverOrdre(id: number): number
	local plusHaut = Ecran.OrdreCouche("modale") - 2
	for _, ordre in ordresOuverts do
		plusHaut = math.max(plusHaut, ordre)
	end
	local ordre = math.min(plusHaut + 2, Ecran.OrdreCouche("modale") + 8)
	ordresOuverts[id] = ordre
	return ordre
end

local function masquerControles()
	if masquages == 0 then
		controlesAvant = GuiService.TouchControlsEnabled
		GuiService.TouchControlsEnabled = false
	end
	masquages += 1
end

local function restaurerControles()
	if masquages == 0 then
		return
	end
	masquages -= 1
	if masquages == 0 then
		GuiService.TouchControlsEnabled = controlesAvant
	end
end

local function transparenceVoile(t: Types.Theme): number
	-- Réglage joueur « transparence des fonds » (doc accessibility.md) : 0 = fonds opaques.
	return t.Transparences.Voile * GuiService.PreferredTransparency
end

function Fenetre.Creer(options: Types.OptionsFenetre): Types.Fenetre
	compteur += 1
	local id = compteur
	local nettoyeur = Nettoyeur.new()
	local t0 = Theme.Actuel()
	local nom = options.Nom or "Fenetre"
	local actionManette = `KitUI_FermerFenetre{id}`
	local fermerSurVoile = options.FermerSurVoile ~= false
	local masquer = options.MasquerControlesTactiles ~= false
	local tailleFixe = options.Taille
	local tailleMax = options.TailleMax
	local ouverte = false
	local controlesMasques = false
	local generation = 0

	local ecranVoile = Ecran.Creer({
		Nom = `{nom}_Voile`,
		Parent = options.Parent,
		Couche = "modale",
		ZoneSure = Enum.ScreenInsets.None,
		Actif = false,
	})
	local ecran = Ecran.Creer({
		Nom = nom,
		Parent = options.Parent,
		OrdreAffichage = Ecran.OrdreCouche("modale") + 1,
		Actif = false,
	})

	-- Modal libère la souris « tant que l'élément est visible » : Visible suit aussi l'ouverture, par prudence.
	local voile = Briques.BoutonNu("Voile")
	voile.Modal = true
	voile.Visible = false
	voile.Selectable = false
	voile.InputSink = Enum.InputSink.All
	voile:SetAttribute("KitUIVoile", true) -- UI.Audit : fond plein écran voulu, pas un bouton mal placé
	voile.Parent = ecranVoile.Instance

	local function tailleAdaptee(): UDim2
		if tailleFixe then
			return tailleFixe
		end
		if GuiService.ViewportDisplaySize == Enum.DisplaySize.Small then
			return UDim2.fromScale(0.92, 0.88)
		end
		return UDim2.fromScale(0.6, 0.72)
	end

	local panneau = Briques.Cadre("Fenetre")
	panneau.AnchorPoint = Vector2.new(0.5, 0.5)
	panneau.Position = UDim2.fromScale(0.5, 0.5)
	panneau.Size = tailleAdaptee()
	panneau.BackgroundTransparency = 0
	panneau.InputSink = Enum.InputSink.All -- un clic dans le panneau n'atteint pas le voile (qui fermerait)
	local coin = Briques.Coin(panneau, t0.Rayons.Grand)
	local contour = Briques.Contour(panneau, t0.Dimensions.Contour)
	local ombre = Briques.Ombre(panneau, t0)
	local echelle = Briques.Echelle(panneau)
	local marges = Briques.Marges(panneau, t0.Espacements.L)
	local liste = Briques.Liste(panneau, Enum.FillDirection.Vertical, t0.Espacements.M)
	local contrainte = Instance.new("UISizeConstraint")
	contrainte.MaxSize = tailleMax or t0.Dimensions.FenetreMax
	contrainte.Parent = panneau
	local ratio = options.Ratio
	if ratio then
		local contrainteRatio = Instance.new("UIAspectRatioConstraint")
		contrainteRatio.AspectRatio = ratio
		contrainteRatio.Parent = panneau
	end

	local entete = Briques.Cadre("Entete")
	entete.Size = UDim2.new(1, 0, 0, t0.Dimensions.HauteurBouton)
	entete.LayoutOrder = 1
	local listeEntete = Briques.Liste(entete, Enum.FillDirection.Horizontal, t0.Espacements.S)
	listeEntete.VerticalAlignment = Enum.VerticalAlignment.Center
	entete.Parent = panneau

	local titre = Briques.Libelle("Titre", options.Titre)
	titre.Size = UDim2.fromScale(0, 1)
	titre.TextWrapped = false
	titre.TextTruncate = Enum.TextTruncate.AtEnd
	titre.LayoutOrder = 1
	Briques.Remplir(titre)
	titre.Parent = entete

	local contenu = Briques.Cadre("Contenu")
	contenu.Size = UDim2.fromScale(1, 0)
	contenu.LayoutOrder = 2
	Briques.Remplir(contenu)
	contenu.Parent = panneau

	panneau.Parent = ecran.Instance

	local pisteVoile = Anim.Piste()
	local pisteEchelle = Anim.Piste()

	local fermer: () -> ()

	local boutonFermer = Bouton.Creer({
		Nom = "Fermer",
		Texte = "×",
		Variante = "fantome",
		StyleTexte = "titre",
		Taille = UDim2.fromOffset(t0.Dimensions.HauteurBouton, t0.Dimensions.HauteurBouton),
		Ordre = 2,
		Parent = entete,
		SurActivation = function()
			fermer()
		end,
	})

	local function ouvrir()
		if ouverte then
			return
		end
		ouverte = true
		generation += 1
		local t = Theme.Actuel()
		local ordre = reserverOrdre(id)
		ecranVoile.Instance.DisplayOrder = ordre
		ecran.Instance.DisplayOrder = ordre + 1
		if not ecran.EstAffiche() then
			-- Ouverture complète (pas une réouverture pendant la fermeture) : départ depuis l'état fermé.
			voile.BackgroundTransparency = 1
			echelle.Scale = t.Echelles.FenetreDepart
		end
		voile.Visible = true
		ecranVoile.Afficher(true)
		ecran.Afficher(true)
		pisteVoile.Jouer(voile, t.Animations.Voile, { BackgroundTransparency = transparenceVoile(t) })
		pisteEchelle.Jouer(echelle, t.Animations.Ouverture, { Scale = 1 }, true)

		if not Anim.EnApercu() then
			if masquer and not controlesMasques then
				controlesMasques = true
				masquerControles()
			end
			ContextActionService:BindActionAtPriority(
				actionManette,
				function(_action: string, etat: Enum.UserInputState, _entree: InputObject): Enum.ContextActionResult
					if etat == Enum.UserInputState.Begin then
						fermer()
					end
					return Enum.ContextActionResult.Sink
				end,
				false,
				Enum.ContextActionPriority.High.Value,
				Enum.KeyCode.ButtonB
			)
			if UserInputService.PreferredInput == Enum.PreferredInput.Gamepad then
				-- Frame suivante : le panneau doit être affiché et mis en page pour être sélectionnable.
				task.delay(0, function()
					if ouverte then
						GuiService:Select(panneau)
					end
				end)
			end
		end
		local rappel = options.SurOuverture
		if rappel then
			rappel()
		end
	end

	local function liberer()
		ordresOuverts[id] = nil
		if not Anim.EnApercu() then
			ContextActionService:UnbindAction(actionManette)
			local selectionne = GuiService.SelectedObject
			if selectionne and selectionne:IsDescendantOf(panneau) then
				GuiService.SelectedObject = nil
			end
		end
		if controlesMasques then
			controlesMasques = false
			restaurerControles()
		end
	end

	fermer = function()
		if not ouverte then
			return
		end
		ouverte = false
		generation += 1
		local generationFermeture = generation
		local t = Theme.Actuel()
		liberer()
		pisteEchelle.Jouer(echelle, t.Animations.Fermeture, { Scale = t.Echelles.FenetreDepart }, true)
		local tween = pisteVoile.Jouer(voile, t.Animations.Fermeture, { BackgroundTransparency = 1 })
		Anim.Apres(tween, function()
			if generation == generationFermeture then
				voile.Visible = false
				ecranVoile.Afficher(false)
				ecran.Afficher(false)
			end
		end)
		local rappel = options.SurFermeture
		if rappel then
			rappel()
		end
	end

	nettoyeur.Connecter(voile.Activated, function()
		if fermerSurVoile then
			fermer()
		end
	end)

	if tailleFixe == nil then
		nettoyeur.Connecter(GuiService:GetPropertyChangedSignal("ViewportDisplaySize"), function()
			panneau.Size = tailleAdaptee()
		end)
	end
	nettoyeur.Connecter(GuiService:GetPropertyChangedSignal("PreferredTransparency"), function()
		if ouverte then
			pisteVoile.Arreter()
			voile.BackgroundTransparency = transparenceVoile(Theme.Actuel())
		end
	end)

	nettoyeur.Ajouter(Theme.Suivre(function(t: Types.Theme)
		local c = t.Couleurs
		voile.BackgroundColor3 = c.Voile
		if ouverte then
			pisteVoile.Arreter()
			voile.BackgroundTransparency = transparenceVoile(t)
		end
		panneau.BackgroundColor3 = c.Surface
		coin.CornerRadius = t.Rayons.Grand
		contour.Color = c.Bordure
		contour.Thickness = t.Dimensions.Contour
		if ombre then
			Briques.ReglerOmbre(ombre, t)
		end
		Briques.DefinirMarges(marges, t.Espacements.L)
		liste.Padding = UDim.new(0, t.Espacements.M)
		contrainte.MaxSize = tailleMax or t.Dimensions.FenetreMax
		entete.Size = UDim2.new(1, 0, 0, t.Dimensions.HauteurBouton)
		listeEntete.Padding = UDim.new(0, t.Espacements.S)
		titre.FontFace = t.Polices.Titre
		titre.TextSize = t.TaillesTexte.Titre
		titre.TextColor3 = c.Texte
	end))

	-- Ordre inverse au nettoyage : état global libéré, tweens arrêtés, bouton puis écrans détruits.
	nettoyeur.Ajouter(ecranVoile)
	nettoyeur.Ajouter(ecran)
	nettoyeur.Ajouter(boutonFermer)
	nettoyeur.Ajouter(function()
		pisteVoile.Arreter()
		pisteEchelle.Arreter()
		if ouverte then
			ouverte = false
			liberer()
		end
	end)

	local detruit = false
	local function detruire()
		if detruit then
			return
		end
		detruit = true
		nettoyeur.Nettoyer()
	end
	nettoyeur.Connecter(ecran.Instance.Destroying, detruire)
	nettoyeur.Connecter(ecranVoile.Instance.Destroying, detruire)

	if options.Ouverte == true then
		ouvrir()
	end

	return {
		Instance = panneau,
		Contenu = contenu,
		Ecran = ecran.Instance,
		Ouvrir = ouvrir,
		Fermer = function()
			fermer()
		end,
		Basculer = function()
			if ouverte then
				fermer()
			else
				ouvrir()
			end
		end,
		EstOuverte = function(): boolean
			return ouverte
		end,
		DefinirTitre = function(texte: string)
			titre.Text = texte
		end,
		Detruire = detruire,
	}
end

return Fenetre
