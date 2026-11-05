--!strict
-- Briques internes : instances de base pré-réglées (bordure 0, fond transparent, tri par LayoutOrder) et
-- cycle de vie commun des composants. Les couleurs, polices et tailles sont posées par les composants
-- dans leur rappel Theme.Suivre.

local Nettoyeur = require(script.Parent.Nettoyeur)
local Types = require(script.Parent.Types)

-- Champs communs des options de composant (sous-ensemble de chaque Options*).
export type Placement = {
	Nom: string?,
	Taille: UDim2?,
	Position: UDim2?,
	PointAncrage: Vector2?,
	Ordre: number?,
	Visible: boolean?,
}

local Briques = {}

function Briques.Cadre(nom: string): Frame
	local cadre = Instance.new("Frame")
	cadre.Name = nom
	cadre.BackgroundTransparency = 1
	cadre.BorderSizePixel = 0
	cadre.Size = UDim2.fromScale(1, 1)
	return cadre
end

function Briques.Libelle(nom: string, texte: string): TextLabel
	local libelle = Instance.new("TextLabel")
	libelle.Name = nom
	libelle.BackgroundTransparency = 1
	libelle.BorderSizePixel = 0
	libelle.Size = UDim2.fromScale(1, 1)
	libelle.Text = texte
	libelle.TextWrapped = true
	libelle.TextXAlignment = Enum.TextXAlignment.Left
	libelle.TextYAlignment = Enum.TextYAlignment.Center
	return libelle
end

-- TextButton sans texte ni couleur automatique : zone de clic des composants.
function Briques.BoutonNu(nom: string): TextButton
	local bouton = Instance.new("TextButton")
	bouton.Name = nom
	bouton.Text = ""
	bouton.AutoButtonColor = false
	bouton.BackgroundTransparency = 1
	bouton.BorderSizePixel = 0
	bouton.Size = UDim2.fromScale(1, 1)
	return bouton
end

function Briques.Image(nom: string, image: string): ImageLabel
	local icone = Instance.new("ImageLabel")
	icone.Name = nom
	icone.BackgroundTransparency = 1
	icone.BorderSizePixel = 0
	icone.Image = image
	icone.ScaleType = Enum.ScaleType.Fit
	return icone
end

function Briques.Coin(parent: GuiObject, rayon: UDim): UICorner
	local coin = Instance.new("UICorner")
	coin.CornerRadius = rayon
	coin.Parent = parent
	return coin
end

-- Contour de bordure. ApplyStrokeMode = Border est obligatoire : sur un TextButton/TextLabel, le mode par défaut
-- (Contextual) entoure le texte au lieu du cadre.
function Briques.Contour(parent: GuiObject, epaisseur: number): UIStroke
	local contour = Instance.new("UIStroke")
	contour.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	contour.Thickness = epaisseur
	contour.Parent = parent
	return contour
end

function Briques.DefinirMarges(marges: UIPadding, horizontal: number, vertical: number?)
	local h = UDim.new(0, horizontal)
	local v = UDim.new(0, vertical or horizontal)
	marges.PaddingLeft = h
	marges.PaddingRight = h
	marges.PaddingTop = v
	marges.PaddingBottom = v
end

function Briques.Marges(parent: GuiObject, horizontal: number, vertical: number?): UIPadding
	local marges = Instance.new("UIPadding")
	Briques.DefinirMarges(marges, horizontal, vertical)
	marges.Parent = parent
	return marges
end

function Briques.Liste(parent: GuiObject, direction: Enum.FillDirection, espacement: number): UIListLayout
	local liste = Instance.new("UIListLayout")
	liste.FillDirection = direction
	liste.SortOrder = Enum.SortOrder.LayoutOrder
	liste.Padding = UDim.new(0, espacement)
	liste.Parent = parent
	return liste
end

-- L'élément occupe l'espace restant de son UIListLayout (UIFlexItem Fill).
function Briques.Remplir(parent: GuiObject): UIFlexItem
	local flex = Instance.new("UIFlexItem")
	flex.FlexMode = Enum.UIFlexMode.Fill
	flex.Parent = parent
	return flex
end

function Briques.Echelle(parent: GuiObject): UIScale
	local echelle = Instance.new("UIScale")
	echelle.Parent = parent
	return echelle
end

function Briques.ReglerOmbre(ombre: UIShadow, t: Types.Theme)
	ombre.Color = t.Couleurs.Ombre
	ombre.Transparency = t.Transparences.Ombre
	ombre.BlurRadius = UDim.new(0, t.Espacements.L)
	ombre.Offset = UDim2.fromOffset(0, t.Espacements.XS)
end

-- Ombre portée (UIShadow, propriétés du cœur publié uniquement : pas de Mode Text, Inset ni ShowBehindParent).
-- nil si la classe n'est pas disponible sur ce client.
function Briques.Ombre(parent: GuiObject, t: Types.Theme): UIShadow?
	local ok, resultat = pcall(function(): Instance
		return Instance.new("UIShadow")
	end)
	if not ok then
		return nil
	end
	local ombre = resultat :: UIShadow
	Briques.ReglerOmbre(ombre, t)
	ombre.Parent = parent
	return ombre
end

-- Taille, position, ancrage, ordre, visibilité et nom communs.
function Briques.Placer(objet: GuiObject, options: Placement, tailleParDefaut: UDim2)
	objet.Size = options.Taille or tailleParDefaut
	local position = options.Position
	if position then
		objet.Position = position
	end
	local ancrage = options.PointAncrage
	if ancrage then
		objet.AnchorPoint = ancrage
	end
	local ordre = options.Ordre
	if ordre then
		objet.LayoutOrder = ordre
	end
	local visible = options.Visible
	if visible ~= nil then
		objet.Visible = visible
	end
	local nom = options.Nom
	if nom then
		objet.Name = nom
	end
end

-- Cycle de vie : renvoie Detruire (idempotent), aussi déclenché si `racine` est détruite par ailleurs
-- (Instance.Destroying). Libère le nettoyeur puis détruit la racine.
function Briques.Cycle(racine: Instance, nettoyeur: Nettoyeur.Nettoyeur): () -> ()
	local detruit = false
	local function detruire()
		if detruit then
			return
		end
		detruit = true
		nettoyeur.Nettoyer()
		racine:Destroy()
	end
	nettoyeur.Connecter(racine.Destroying, detruire)
	return detruire
end

return Briques
