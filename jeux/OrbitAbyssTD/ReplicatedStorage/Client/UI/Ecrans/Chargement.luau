--!strict
-- Chargement : couvre l'écran de l'entrée en partie au premier instantané (ARCHITECTURE §8.1, CONX-1).
-- Plein écran sans bouton : ScreenInsets None est permis, rien n'y est interactif. Textes dans Config/Textes à l'étape 5.
local UI = require("@game/ReplicatedStorage/Kit/UI")

export type Chargement = {
	Progres: (valeur: number, max: number) -> (),
	Message: (texte: string) -> (),
	Fermer: () -> (),
}

local LARGEUR_MAX = 480 -- px : la barre ne s'étire pas sur toute une télévision

local Chargement = {}

function Chargement.Ouvrir(): Chargement
	local ecran = UI.Ecran({ Nom = "Chargement", Couche = "chargement", ZoneSure = Enum.ScreenInsets.None })
	ecran.Instance.ClipToDeviceSafeArea = false -- le fond couvre aussi encoches et découpes
	UI.Creer("Frame", {
		Name = "Fond",
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = UI.Theme.Actuel().Couleurs.Fond,
		BorderSizePixel = 0,
		ZIndex = 0, -- sous la colonne, quel que soit l'ordre des enfants
		Parent = ecran.Instance,
	})

	local colonne = UI.Panneau({
		Nom = "Colonne",
		Parent = ecran.Instance,
		Taille = UDim2.fromScale(0.7, 0),
		Position = UDim2.fromScale(0.5, 0.5),
		PointAncrage = Vector2.new(0.5, 0.5),
		Fond = "aucun",
		Bordure = false,
		Marge = "M",
		Disposition = "verticale",
		Espacement = "M",
		TailleAuto = true,
		TailleMax = Vector2.new(LARGEUR_MAX, math.huge),
	})
	UI.Texte({
		Nom = "Titre",
		Parent = colonne.Contenu,
		Ordre = 1,
		Texte = "OrbitAbyssTD",
		Style = "titre",
		Alignement = Enum.TextXAlignment.Center,
	})
	local barre =
		UI.BarreProgression({ Nom = "Barre", Parent = colonne.Contenu, Ordre = 2, Type = "chargement", Max = 1 })
	local message = UI.Texte({
		Nom = "Message",
		Parent = colonne.Contenu,
		Ordre = 3,
		Texte = "Chargement de la partie…",
		Style = "legende",
		Alignement = Enum.TextXAlignment.Center,
	})

	return {
		Progres = function(valeur: number, max: number)
			barre.DefinirValeur(valeur, max)
		end,
		Message = message.DefinirTexte,
		Fermer = ecran.Detruire,
	}
end

return Chargement
