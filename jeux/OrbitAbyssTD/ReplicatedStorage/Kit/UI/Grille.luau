--!strict
-- Grille d'inventaire : ScrollingFrame vertical + UIGridLayout. La taille des cellules est recalculée depuis la
-- largeur visible (AbsoluteSize corrigée des UIScale ancêtres, donc stable pendant l'animation d'une Fenetre) :
-- autant de colonnes que LargeurCelluleMin le permet, ou Colonnes fixe. AutomaticCanvasSize Y : la zone
-- défilante suit le contenu. Cellule = TextButton transparent > Fond (couleur, coins, contour, UIScale animé)
-- > Image, Nom, Quantite. Manette : cellules sélectionnables, le ScrollingFrame suit la sélection.
-- Sélection visuelle et locale : acheter, équiper, jeter = intention envoyée au serveur, qui valide.

local Anim = require(script.Parent.Anim)
local Bouton = require(script.Parent.Bouton)
local Briques = require(script.Parent.Briques)
local Interaction = require(script.Parent.Interaction)
local Nettoyeur = require(script.Parent.Nettoyeur)
local Theme = require(script.Parent.Theme)
local Types = require(script.Parent.Types)

type CelluleInterne = {
	Poignee: Types.Cellule,
	Selectionner: (selectionnee: boolean) -> (),
}

local Grille = {}

-- Produit des UIScale de l'instance et de ses ancêtres jusqu'au ScreenGui.
local function echelleCumulee(instance: Instance): number
	local facteur = 1
	local courant: Instance? = instance
	while courant and not courant:IsA("LayerCollector") do
		local echelle = courant:FindFirstChildOfClass("UIScale")
		if echelle and echelle:IsA("UIScale") then
			facteur *= echelle.Scale
		end
		courant = courant.Parent
	end
	return facteur
end

function Grille.Creer(options: Types.OptionsGrille): Types.Grille
	local nettoyeur = Nettoyeur.new()
	local t0 = Theme.Actuel()
	local ratio = math.max(options.Ratio or 1, 0.1)
	local colonnesFixes = options.Colonnes
	local cellules: { [string]: CelluleInterne } = {}
	local nombre = 0
	local compteur = 0
	local selection: string? = nil

	local racine = Briques.Cadre("Grille")
	Briques.Placer(racine, options, UDim2.fromScale(1, 1))

	local defilement = Instance.new("ScrollingFrame")
	defilement.Name = "Defilement"
	defilement.Size = UDim2.fromScale(1, 1)
	defilement.BackgroundTransparency = 1
	defilement.BorderSizePixel = 0
	defilement.ScrollingDirection = Enum.ScrollingDirection.Y
	defilement.AutomaticCanvasSize = Enum.AutomaticSize.Y
	defilement.CanvasSize = UDim2.new() -- défaut Instance.new : 2 × la hauteur, à remettre à zéro
	defilement.VerticalScrollBarInset = Enum.ScrollBarInset.Always -- largeur utile stable
	defilement.ElasticBehavior = Enum.ElasticBehavior.WhenScrollable
	defilement.Selectable = false
	defilement.Parent = racine

	-- Marge intérieure : place pour l'agrandissement des cellules au survol (le ScrollingFrame découpe toujours).
	local marges = Briques.Marges(defilement, t0.Espacements.XS)
	local grille = Instance.new("UIGridLayout")
	grille.SortOrder = Enum.SortOrder.LayoutOrder
	grille.FillDirection = Enum.FillDirection.Horizontal
	grille.HorizontalAlignment = Enum.HorizontalAlignment.Left
	grille.VerticalAlignment = Enum.VerticalAlignment.Top
	grille.StartCorner = Enum.StartCorner.TopLeft
	grille.Parent = defilement

	local vide: TextLabel? = nil
	local texteVide = options.TexteVide
	if texteVide then
		local libelle = Briques.Libelle("Vide", texteVide)
		libelle.TextXAlignment = Enum.TextXAlignment.Center
		libelle.ZIndex = 2
		libelle.Parent = racine
		vide = libelle
	end

	local function majVide()
		if vide then
			vide.Visible = nombre == 0
		end
	end

	local function recalculer()
		local t = Theme.Actuel()
		local facteur = echelleCumulee(defilement)
		if facteur <= 0 then
			return
		end
		local espace = t.Espacements.S
		local largeur = defilement.AbsoluteSize.X / facteur - defilement.ScrollBarThickness - 2 * t.Espacements.XS
		if largeur <= 0 then
			return
		end
		local minimum = options.LargeurCelluleMin or t.Dimensions.CelluleMin
		local colonnes = colonnesFixes or math.floor((largeur + espace) / (minimum + espace))
		colonnes = math.max(1, math.floor(colonnes))
		local cote = math.max(1, math.floor((largeur - espace * (colonnes - 1)) / colonnes))
		grille.CellPadding = UDim2.fromOffset(espace, espace)
		grille.CellSize = UDim2.fromOffset(cote, math.max(1, math.floor(cote / ratio)))
	end

	local function selectionner(id: string?)
		if id == selection then
			return
		end
		local ancienne = if selection then cellules[selection] else nil
		if ancienne then
			ancienne.Selectionner(false)
		end
		selection = id
		local nouvelle = if id then cellules[id] else nil
		if nouvelle then
			nouvelle.Selectionner(true)
		end
	end

	local function ajouter(definition: Types.OptionsCellule): Types.Cellule
		compteur += 1
		local id = definition.Id or `Cellule{compteur}`
		if cellules[id] ~= nil then
			error(`[UI.Grille] id déjà présent : {id}`, 2)
		end
		local themeCellule = Theme.Actuel()
		local nettoyeurCellule = Nettoyeur.new()
		local estSelectionnee = false

		local bouton = Briques.BoutonNu(id)
		bouton.LayoutOrder = definition.Ordre or compteur

		local fond = Briques.Cadre("Fond")
		fond.AnchorPoint = Vector2.new(0.5, 0.5)
		fond.Position = UDim2.fromScale(0.5, 0.5)
		fond.BackgroundTransparency = 0
		fond.Parent = bouton
		local coin = Briques.Coin(fond, themeCellule.Rayons.Moyen)
		local contour = Briques.Contour(fond, themeCellule.Dimensions.Contour)
		local echelle = Briques.Echelle(fond)

		local image: ImageLabel? = nil
		local imageId = definition.Image
		if imageId then
			local icone = Briques.Image("Image", imageId)
			icone.AnchorPoint = Vector2.new(0.5, 0)
			icone.Position = UDim2.fromScale(0.5, 0.1)
			icone.Size = UDim2.fromScale(0.62, 0.62)
			local carre = Instance.new("UIAspectRatioConstraint")
			carre.Parent = icone
			icone.Parent = fond
			image = icone
		end

		local nom: TextLabel? = nil
		local texteNom = definition.Texte
		if texteNom then
			local libelle = Briques.Libelle("Nom", texteNom)
			libelle.TextXAlignment = Enum.TextXAlignment.Center
			libelle.TextTruncate = Enum.TextTruncate.AtEnd
			if image then
				libelle.TextWrapped = false
				libelle.AnchorPoint = Vector2.new(0.5, 1)
			else
				libelle.AnchorPoint = Vector2.new(0.5, 0.5)
				libelle.Position = UDim2.fromScale(0.5, 0.5)
			end
			libelle.Parent = fond
			nom = libelle
		end

		local badge = Briques.Libelle("Quantite", "")
		badge.AnchorPoint = Vector2.new(1, 0)
		badge.Size = UDim2.new()
		badge.AutomaticSize = Enum.AutomaticSize.XY
		badge.TextWrapped = false
		badge.TextXAlignment = Enum.TextXAlignment.Right
		badge.TextStrokeTransparency = 0.35
		badge.ZIndex = 2
		badge.Visible = false
		badge.Parent = fond

		local function definirQuantite(quantite: number?)
			if quantite and quantite > 1 then
				badge.Text = `x{math.floor(quantite)}`
				badge.Visible = true
			else
				badge.Visible = false
			end
		end
		definirQuantite(definition.Quantite)

		local pisteFond = Anim.Piste()
		local pisteContour = Anim.Piste()
		local pisteEchelle = Anim.Piste()
		local function arreterPistes()
			pisteFond.Arreter()
			pisteContour.Arreter()
			pisteEchelle.Arreter()
		end
		nettoyeurCellule.Ajouter(arreterPistes)

		local function appliquer(t: Types.Theme, etat: Types.Etat, instantane: boolean)
			local a = Bouton.Apparence(t, "secondaire", etat, estSelectionnee)
			local epaisseur = if estSelectionnee then t.Dimensions.ContourSelection else t.Dimensions.Contour
			if instantane then
				arreterPistes()
				fond.BackgroundColor3 = a.Fond
				contour.Color = a.Contour
				contour.Thickness = epaisseur
				echelle.Scale = a.Echelle
				return
			end
			local info = if etat == "appui" then t.Animations.Appui else t.Animations.Survol
			local infoEchelle = if etat == "appui" then t.Animations.Appui else t.Animations.Relache
			pisteFond.Jouer(fond, info, { BackgroundColor3 = a.Fond })
			pisteContour.Jouer(contour, info, { Color = a.Contour, Thickness = epaisseur })
			pisteEchelle.Jouer(echelle, infoEchelle, { Scale = a.Echelle }, true)
		end

		local suivi = Interaction.Suivre(bouton, function(etat: Types.Etat)
			appliquer(Theme.Actuel(), etat, false)
		end)
		nettoyeurCellule.Ajouter(suivi.Arreter)

		nettoyeurCellule.Ajouter(Theme.Suivre(function(t: Types.Theme)
			local marge = t.Espacements.S
			coin.CornerRadius = t.Rayons.Moyen
			if nom then
				nom.FontFace = t.Polices.Corps
				nom.TextSize = t.TaillesTexte.Legende
				nom.TextColor3 = if image then t.Couleurs.TexteSecondaire else t.Couleurs.Texte
				if image then
					nom.Position = UDim2.new(0.5, 0, 1, -t.Espacements.XS)
					nom.Size = UDim2.new(1, -2 * marge, 0, t.TaillesTexte.Legende + t.Espacements.XS)
				else
					nom.Size = UDim2.new(1, -2 * marge, 1, -2 * marge)
				end
			end
			badge.FontFace = t.Polices.Chiffres
			badge.TextSize = t.TaillesTexte.Legende
			badge.TextColor3 = t.Couleurs.TexteSurAccent
			badge.TextStrokeColor3 = t.Couleurs.Ombre
			badge.Position = UDim2.new(1, -t.Espacements.XS, 0, t.Espacements.XS)
			appliquer(t, suivi.Etat(), true)
		end))

		nettoyeurCellule.Connecter(bouton.Activated, function()
			selectionner(id)
			local rappel = definition.SurActivation
			if rappel then
				rappel()
			end
			local rappelGrille = options.SurSelection
			if rappelGrille then
				rappelGrille(id)
			end
		end)

		local poignee: Types.Cellule
		nettoyeurCellule.Ajouter(function()
			local entree = cellules[id]
			if entree and entree.Poignee == poignee then
				cellules[id] = nil
				nombre -= 1
				if selection == id then
					selection = nil
				end
				majVide()
			end
		end)
		local detruireCellule = Briques.Cycle(bouton, nettoyeurCellule)

		poignee = {
			Instance = bouton,
			Id = id,
			DefinirQuantite = definirQuantite,
			Detruire = detruireCellule,
		}
		cellules[id] = {
			Poignee = poignee,
			Selectionner = function(selectionnee: boolean)
				estSelectionnee = selectionnee
				appliquer(Theme.Actuel(), suivi.Etat(), false)
			end,
		}
		nombre += 1
		majVide()
		bouton.Parent = defilement
		return poignee
	end

	local function vider()
		local liste: { Types.Cellule } = {}
		for _, cellule in cellules do
			table.insert(liste, cellule.Poignee)
		end
		for _, poignee in liste do
			poignee.Detruire()
		end
		selection = nil
	end

	nettoyeur.Connecter(defilement:GetPropertyChangedSignal("AbsoluteSize"), recalculer)
	nettoyeur.Ajouter(Theme.Suivre(function(t: Types.Theme)
		defilement.ScrollBarThickness = t.Dimensions.BarreDefilement
		defilement.ScrollBarImageColor3 = t.Couleurs.Bordure
		Briques.DefinirMarges(marges, t.Espacements.XS)
		if vide then
			vide.FontFace = t.Polices.Corps
			vide.TextSize = t.TaillesTexte.Corps
			vide.TextColor3 = t.Couleurs.TexteSecondaire
		end
		recalculer()
	end))
	nettoyeur.Ajouter(vider)
	majVide()

	local detruire = Briques.Cycle(racine, nettoyeur)
	racine.Parent = options.Parent

	return {
		Instance = racine,
		Defilement = defilement,
		Ajouter = ajouter,
		Retirer = function(id: string)
			local cellule = cellules[id]
			if cellule then
				cellule.Poignee.Detruire()
			end
		end,
		Obtenir = function(id: string): Types.Cellule?
			local cellule = cellules[id]
			return if cellule then cellule.Poignee else nil
		end,
		Vider = vider,
		Nombre = function(): number
			return nombre
		end,
		Selectionner = function(id: string?)
			if id ~= nil and cellules[id] == nil then
				error(`[UI.Grille] cellule inconnue : {id}`, 2)
			end
			selectionner(id)
		end,
		Selection = function(): string?
			return selection
		end,
		Detruire = detruire,
	}
end

return Grille
