--!strict
-- Panneau (carte) : fond thémé, coins, contour, marges, ombre et titre facultatifs.
-- Structure : Frame (UIListLayout vertical) > Titre (TextLabel, hauteur auto) + Contenu (Frame qui remplit le
-- reste via UIFlexItem Fill, ou hauteur auto si TailleAuto). Mettre les enfants dans poignee.Contenu.

local Briques = require(script.Parent.Briques)
local Nettoyeur = require(script.Parent.Nettoyeur)
local Theme = require(script.Parent.Theme)
local Types = require(script.Parent.Types)

local Panneau = {}

function Panneau.Creer(options: Types.OptionsPanneau): Types.Panneau
	local nettoyeur = Nettoyeur.new()
	local t0 = Theme.Actuel()
	local fond = options.Fond or "surface"
	local marge: Types.Espace = options.Marge or "L"
	local rayon: Types.Rayon = options.Rayon or "Moyen"
	local espacement: Types.Espace = options.Espacement or "M"
	local tailleAuto = options.TailleAuto == true

	-- TailleAuto : la hauteur de Taille sert de minimum, AutomaticSize ajoute ce qu'il faut au contenu.
	local cadre = Briques.Cadre("Panneau")
	Briques.Placer(cadre, options, if tailleAuto then UDim2.fromScale(1, 0) else UDim2.fromScale(1, 1))
	cadre.BackgroundTransparency = if fond == "aucun" then 1 else 0
	if tailleAuto then
		cadre.AutomaticSize = Enum.AutomaticSize.Y
	end

	local coin = Briques.Coin(cadre, Theme.Rayon(t0, rayon))
	local contour: UIStroke? = if options.Bordure ~= false then Briques.Contour(cadre, t0.Dimensions.Contour) else nil
	local ombre: UIShadow? = if options.Ombre == true then Briques.Ombre(cadre, t0) else nil
	local marges = Briques.Marges(cadre, Theme.Espace(t0, marge))
	local liste = Briques.Liste(cadre, Enum.FillDirection.Vertical, t0.Espacements.S)

	local ratio = options.Ratio
	if ratio then
		local contrainteRatio = Instance.new("UIAspectRatioConstraint")
		contrainteRatio.AspectRatio = ratio
		contrainteRatio.Parent = cadre
	end
	local tailleMin, tailleMax = options.TailleMin, options.TailleMax
	if tailleMin or tailleMax then
		local contrainte = Instance.new("UISizeConstraint")
		contrainte.MinSize = tailleMin or Vector2.zero
		contrainte.MaxSize = tailleMax or Vector2.new(math.huge, math.huge)
		contrainte.Parent = cadre
	end

	local titre = Briques.Libelle("Titre", options.Titre or "")
	titre.Size = UDim2.fromScale(1, 0)
	titre.AutomaticSize = Enum.AutomaticSize.Y
	titre.LayoutOrder = 1
	titre.Visible = titre.Text ~= ""
	titre.Parent = cadre

	local contenu = Briques.Cadre("Contenu")
	contenu.LayoutOrder = 2
	contenu.Size = UDim2.fromScale(1, 0)
	if tailleAuto then
		contenu.AutomaticSize = Enum.AutomaticSize.Y
	else
		Briques.Remplir(contenu)
	end
	contenu.Parent = cadre

	local listeContenu: UIListLayout? = nil
	if options.Disposition then
		local direction = if options.Disposition == "horizontale"
			then Enum.FillDirection.Horizontal
			else Enum.FillDirection.Vertical
		listeContenu = Briques.Liste(contenu, direction, Theme.Espace(t0, espacement))
	end

	nettoyeur.Ajouter(Theme.Suivre(function(t: Types.Theme)
		local c = t.Couleurs
		cadre.BackgroundColor3 = if fond == "haute" then c.SurfaceHaute else c.Surface
		coin.CornerRadius = Theme.Rayon(t, rayon)
		if contour then
			contour.Color = c.Bordure
			contour.Thickness = t.Dimensions.Contour
		end
		if ombre then
			Briques.ReglerOmbre(ombre, t)
		end
		Briques.DefinirMarges(marges, Theme.Espace(t, marge))
		liste.Padding = UDim.new(0, t.Espacements.S)
		if listeContenu then
			listeContenu.Padding = UDim.new(0, Theme.Espace(t, espacement))
		end
		titre.FontFace = t.Polices.Fort
		titre.TextSize = t.TaillesTexte.SousTitre
		titre.TextColor3 = c.Texte
	end))

	local detruire = Briques.Cycle(cadre, nettoyeur)
	cadre.Parent = options.Parent

	return {
		Instance = cadre,
		Contenu = contenu,
		Titre = titre,
		DefinirTitre = function(texte: string)
			titre.Text = texte
			titre.Visible = texte ~= ""
		end,
		Detruire = detruire,
	}
end

return Panneau
