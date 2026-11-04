--!strict
-- Bouton : variantes primaire, secondaire, danger, fantome ; états survol, appui, désactivé, sélectionné.
-- Structure : TextButton transparent (zone de clic, taille stable dans les layouts, ≥ CibleTactile grâce à un
-- UISizeConstraint) > Frame « Fond » (couleur, coins, contour, UIScale animé) > Icone + Libelle.
-- L'échelle animée est sur Fond : les voisins d'un UIListLayout ne bougent pas au survol.
-- Manette : contour de sélection thémé (SelectionImageObject). Mobile et manette : vibration UIClick à l'appui.
-- Activated ne se déclenche pas côté serveur : LocalScript ou Script RunContext Client uniquement.
-- SurActivation exprime une intention (ouvrir un menu, demander un achat) : le serveur valide tout le reste.

local Anim = require(script.Parent.Anim)
local Briques = require(script.Parent.Briques)
local Interaction = require(script.Parent.Interaction)
local Nettoyeur = require(script.Parent.Nettoyeur)
local Theme = require(script.Parent.Theme)
local Types = require(script.Parent.Types)

export type Apparence = {
	Fond: Color3,
	TransparenceFond: number,
	Texte: Color3,
	Contour: Color3,
	TransparenceContour: number,
	Echelle: number,
}

local Bouton = {}

-- Apparence d'une variante dans un état (réutilisée par les cellules de Grille).
function Bouton.Apparence(t: Types.Theme, variante: Types.Variante, etat: Types.Etat, selectionne: boolean): Apparence
	local c = t.Couleurs
	if etat == "desactive" then
		return {
			Fond = c.Desactive,
			TransparenceFond = if variante == "fantome" then 1 else 0,
			Texte = c.TexteDesactive,
			Contour = c.Bordure,
			TransparenceContour = 1,
			Echelle = 1,
		}
	end

	local echelle = 1
	if etat == "survol" then
		echelle = t.Echelles.Survol
	elseif etat == "appui" then
		echelle = t.Echelles.Appui
	end

	if variante == "fantome" then
		local transparence = 1
		if etat == "survol" then
			transparence = t.Transparences.FantomeSurvol
		elseif etat == "appui" then
			transparence = t.Transparences.FantomeAppui
		elseif selectionne then
			transparence = t.Transparences.FantomeSelectionne
		end
		local texte = c.TexteSecondaire
		if selectionne then
			texte = c.Accent
		elseif etat ~= "repos" then
			texte = c.Texte
		end
		return {
			Fond = c.SurfaceSurvol,
			TransparenceFond = transparence,
			Texte = texte,
			Contour = c.Accent,
			TransparenceContour = 1,
			Echelle = echelle,
		}
	elseif variante == "secondaire" then
		local fond = c.SurfaceHaute
		if etat == "survol" then
			fond = c.SurfaceSurvol
		elseif etat == "appui" then
			fond = c.SurfaceAppui
		end
		return {
			Fond = fond,
			TransparenceFond = 0,
			Texte = c.Texte,
			Contour = if selectionne then c.Accent else c.Bordure,
			TransparenceContour = 0,
			Echelle = echelle,
		}
	end

	-- primaire et danger
	local repos, survol, appui = c.Primaire, c.PrimaireSurvol, c.PrimaireAppui
	if variante == "danger" then
		repos, survol, appui = c.Danger, c.DangerSurvol, c.DangerAppui
	end
	local fond = repos
	if etat == "survol" then
		fond = survol
	elseif etat == "appui" then
		fond = appui
	end
	return {
		Fond = fond,
		TransparenceFond = 0,
		Texte = c.TexteSurAccent,
		Contour = c.TexteSurAccent,
		TransparenceContour = if selectionne then 0 else 1,
		Echelle = echelle,
	}
end

function Bouton.Creer(options: Types.OptionsBouton): Types.Bouton
	local nettoyeur = Nettoyeur.new()
	local t0 = Theme.Actuel()
	local variante: Types.Variante = options.Variante or "primaire"
	local styleTexte: Types.StyleTexte = options.StyleTexte or "bouton"
	local selectionne = options.Selectionne == true
	local action = options.SurActivation
	local delai = math.max(options.Delai or 0, 0)
	local derniereActivation = -math.huge
	local teinte = options.TeinteIcone ~= false
	local texteInitial = options.Texte or ""
	local imageIcone = options.Icone
	local hauteur = t0.Dimensions.HauteurBouton

	local bouton = Briques.BoutonNu("Bouton")
	local tailleParDefaut = if texteInitial == "" and imageIcone ~= nil
		then UDim2.fromOffset(hauteur, hauteur)
		else UDim2.new(1, 0, 0, hauteur)
	Briques.Placer(bouton, options, tailleParDefaut)
	local actifInitial = options.Desactive ~= true
	bouton.Interactable = actifInitial
	bouton.Selectable = actifInitial

	-- Cible tactile minimale, même si Taille est plus petite.
	local contrainte = Instance.new("UISizeConstraint")
	contrainte.Parent = bouton

	local fond = Briques.Cadre("Fond")
	fond.AnchorPoint = Vector2.new(0.5, 0.5)
	fond.Position = UDim2.fromScale(0.5, 0.5)
	fond.BackgroundTransparency = 0
	fond.Parent = bouton
	local coin = Briques.Coin(fond, t0.Rayons.Moyen)
	local contour = Briques.Contour(fond, t0.Dimensions.Contour)
	local echelle = Briques.Echelle(fond)
	local marges = Briques.Marges(fond, t0.Espacements.M, 0)
	local liste = Briques.Liste(fond, Enum.FillDirection.Horizontal, t0.Espacements.S)
	liste.HorizontalAlignment = Enum.HorizontalAlignment.Center
	liste.VerticalAlignment = Enum.VerticalAlignment.Center

	local icone: ImageLabel? = nil
	if imageIcone then
		local image = Briques.Image("Icone", imageIcone)
		image.LayoutOrder = 1
		image.Parent = fond
		icone = image
	end

	-- Sans icône : le libellé remplit le bouton (texte trop long tronqué « … »). Avec icône : largeur du texte,
	-- groupe icône + texte centré (garder un texte court).
	local libelle = Briques.Libelle("Libelle", texteInitial)
	libelle.LayoutOrder = 2
	libelle.TextXAlignment = Enum.TextXAlignment.Center
	libelle.TextWrapped = false
	libelle.TextTruncate = Enum.TextTruncate.AtEnd
	libelle.Visible = texteInitial ~= ""
	if icone then
		libelle.Size = UDim2.fromScale(0, 1)
		libelle.AutomaticSize = Enum.AutomaticSize.X
	end
	libelle.Parent = fond

	-- Contour de sélection manette (remplace l'adornement par défaut ; taille en Scale comme le demande la doc).
	local selection = Briques.Cadre("SelectionManette")
	local coinSelection = Briques.Coin(selection, t0.Rayons.Moyen)
	local contourSelection = Briques.Contour(selection, t0.Dimensions.ContourSelection)
	bouton.SelectionImageObject = selection
	nettoyeur.Ajouter(selection)

	if options.Haptique ~= false then
		local haptique = Instance.new("HapticEffect")
		haptique.Name = "Haptique"
		haptique.Type = Enum.HapticEffectType.UIClick
		haptique.Parent = bouton
		bouton.PressHapticEffect = haptique
	end

	local pisteFond = Anim.Piste()
	local pisteTexte = Anim.Piste()
	local pisteContour = Anim.Piste()
	local pisteEchelle = Anim.Piste()
	local pisteIcone = Anim.Piste()

	local function arreterPistes()
		pisteFond.Arreter()
		pisteTexte.Arreter()
		pisteContour.Arreter()
		pisteEchelle.Arreter()
		pisteIcone.Arreter()
	end
	nettoyeur.Ajouter(arreterPistes)

	local function appliquer(t: Types.Theme, etat: Types.Etat, instantane: boolean)
		local a = Bouton.Apparence(t, variante, etat, selectionne)
		if instantane then
			arreterPistes()
			fond.BackgroundColor3 = a.Fond
			fond.BackgroundTransparency = a.TransparenceFond
			libelle.TextColor3 = a.Texte
			contour.Color = a.Contour
			contour.Transparency = a.TransparenceContour
			echelle.Scale = a.Echelle
			if icone and teinte then
				icone.ImageColor3 = a.Texte
			end
			return
		end
		local info = if etat == "appui" then t.Animations.Appui else t.Animations.Survol
		local infoEchelle = if etat == "appui" then t.Animations.Appui else t.Animations.Relache
		pisteFond.Jouer(fond, info, { BackgroundColor3 = a.Fond, BackgroundTransparency = a.TransparenceFond })
		pisteTexte.Jouer(libelle, info, { TextColor3 = a.Texte })
		pisteContour.Jouer(contour, info, { Color = a.Contour, Transparency = a.TransparenceContour })
		pisteEchelle.Jouer(echelle, infoEchelle, { Scale = a.Echelle }, true)
		if icone and teinte then
			pisteIcone.Jouer(icone, info, { ImageColor3 = a.Texte })
		end
	end

	local suivi = Interaction.Suivre(bouton, function(etat: Types.Etat)
		appliquer(Theme.Actuel(), etat, false)
	end)
	nettoyeur.Ajouter(suivi.Arreter)

	nettoyeur.Ajouter(Theme.Suivre(function(t: Types.Theme)
		local cible = t.Dimensions.CibleTactile
		contrainte.MinSize = Vector2.new(cible, cible)
		coin.CornerRadius = t.Rayons.Moyen
		contour.Thickness = t.Dimensions.Contour
		coinSelection.CornerRadius = t.Rayons.Moyen
		contourSelection.Thickness = t.Dimensions.ContourSelection
		contourSelection.Color = t.Couleurs.Accent
		Briques.DefinirMarges(marges, t.Espacements.M, 0)
		liste.Padding = UDim.new(0, t.Espacements.S)
		local taille = Theme.TailleTexte(t, styleTexte)
		libelle.FontFace = Theme.Police(t, styleTexte)
		libelle.TextSize = taille
		if icone then
			local cote = taille + 2 * t.Espacements.XS
			icone.Size = UDim2.fromOffset(cote, cote)
		end
		appliquer(t, suivi.Etat(), true)
	end))

	nettoyeur.Connecter(bouton.Activated, function()
		if not bouton.Interactable then
			return
		end
		local maintenant = os.clock()
		if maintenant - derniereActivation < delai then
			return
		end
		derniereActivation = maintenant
		local rappel = action
		if rappel then
			rappel()
		end
	end)

	local detruire = Briques.Cycle(bouton, nettoyeur)
	bouton.Parent = options.Parent

	return {
		Instance = bouton,
		Libelle = libelle,
		DefinirTexte = function(texte: string)
			libelle.Text = texte
			libelle.Visible = texte ~= ""
		end,
		DefinirVariante = function(nouvelle: Types.Variante)
			variante = nouvelle
			appliquer(Theme.Actuel(), suivi.Etat(), false)
		end,
		DefinirDesactive = function(desactive: boolean)
			bouton.Interactable = not desactive
			bouton.Selectable = not desactive
			suivi.Rafraichir()
		end,
		DefinirSelectionne = function(valeur: boolean)
			if valeur == selectionne then
				return
			end
			selectionne = valeur
			appliquer(Theme.Actuel(), suivi.Etat(), false)
		end,
		DefinirAction = function(nouvelle: (() -> ())?)
			action = nouvelle
		end,
		EstDesactive = function(): boolean
			return not bouton.Interactable
		end,
		Detruire = detruire,
	}
end

return Bouton
