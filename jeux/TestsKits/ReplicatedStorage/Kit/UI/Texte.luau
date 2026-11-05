--!strict
-- Texte thémé (TextLabel). Deux modes :
-- - défaut : taille fixe du style + hauteur automatique (AutomaticSize Y + TextWrapped). Recommandé par la doc :
--   la taille de texte préférée du joueur (GuiService.PreferredTextSize) agrandit le texte et son cadre.
-- - Echelle = true : TextScaled borné par un UITextSizeConstraint (TaillesTexte.Min .. taille du style). Pour un
--   cadre de taille fixe (badge, compteur). TextScaled ignore PreferredTextSize ; ne pas le combiner à AutomaticSize.

local Briques = require(script.Parent.Briques)
local Nettoyeur = require(script.Parent.Nettoyeur)
local Theme = require(script.Parent.Theme)
local Types = require(script.Parent.Types)

local Texte = {}

function Texte.Creer(options: Types.OptionsTexte): Types.Texte
	local nettoyeur = Nettoyeur.new()
	local style: Types.StyleTexte = options.Style or "corps"
	local couleur: Types.CouleurTexte = "principal"
	local couleurOption: Types.CouleurTexte? = options.Couleur -- annoté : sans quoi Luau l'élargit en string
	if couleurOption then
		couleur = couleurOption
	elseif style == "legende" then
		couleur = "secondaire"
	end

	local libelle = Briques.Libelle("Texte", options.Texte)
	libelle.RichText = options.RichText == true
	libelle.TextXAlignment = options.Alignement or Enum.TextXAlignment.Left
	libelle.TextYAlignment = options.AlignementVertical or Enum.TextYAlignment.Center

	local contrainte: UITextSizeConstraint? = nil
	if options.Echelle == true then
		Briques.Placer(libelle, options, UDim2.fromScale(1, 1))
		libelle.TextScaled = true
		local c = Instance.new("UITextSizeConstraint")
		c.Parent = libelle
		contrainte = c
	else
		Briques.Placer(libelle, options, UDim2.fromScale(1, 0))
		libelle.TextWrapped = options.Retour ~= false
		if options.Taille == nil then
			libelle.AutomaticSize = Enum.AutomaticSize.Y
		end
	end

	nettoyeur.Ajouter(Theme.Suivre(function(t: Types.Theme)
		local taille = Theme.TailleTexte(t, style)
		libelle.FontFace = Theme.Police(t, style)
		libelle.TextSize = taille
		libelle.TextColor3 = Theme.CouleurTexte(t, couleur)
		if contrainte then
			local minimum = math.max(t.TaillesTexte.Min, 9)
			contrainte.MinTextSize = minimum
			contrainte.MaxTextSize = math.max(math.floor(taille), minimum)
		end
	end))

	local detruire = Briques.Cycle(libelle, nettoyeur)
	libelle.Parent = options.Parent

	return {
		Instance = libelle,
		DefinirTexte = function(texte: string)
			libelle.Text = texte
		end,
		DefinirCouleur = function(nouvelle: Types.CouleurTexte)
			couleur = nouvelle
			libelle.TextColor3 = Theme.CouleurTexte(Theme.Actuel(), nouvelle)
		end,
		Detruire = detruire,
	}
end

return Texte
