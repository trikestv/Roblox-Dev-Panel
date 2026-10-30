--!strict
-- Onglets : barre de boutons fantômes de largeur égale (1/n chacun) + indicateur animé + une page par onglet.
-- Structure : Frame (UIListLayout vertical) > Barre (Boutons en UIListLayout horizontal, Indicateur hors layout)
-- + Pages (remplit le reste, ClipsDescendants) > une Frame par onglet, seule la sélectionnée est Visible.
-- Mettre le contenu dans onglets.Page(id). Manette : les onglets sont sélectionnables (croix directionnelle).

local Anim = require(script.Parent.Anim)
local Bouton = require(script.Parent.Bouton)
local Briques = require(script.Parent.Briques)
local Nettoyeur = require(script.Parent.Nettoyeur)
local Theme = require(script.Parent.Theme)
local Types = require(script.Parent.Types)

type OngletInterne = {
	Bouton: Types.Bouton,
	Page: Frame,
	Index: number,
}

local Onglets = {}

function Onglets.Creer(options: Types.OptionsOnglets): Types.Onglets
	local definitions = options.Onglets
	local n = #definitions
	if n == 0 then
		error("[UI.Onglets] au moins un onglet attendu", 2)
	end
	local nettoyeur = Nettoyeur.new()
	local t0 = Theme.Actuel()

	local racine = Briques.Cadre("Onglets")
	Briques.Placer(racine, options, UDim2.fromScale(1, 1))
	local listeRacine = Briques.Liste(racine, Enum.FillDirection.Vertical, t0.Espacements.S)

	local barre = Briques.Cadre("Barre")
	barre.Size = UDim2.new(1, 0, 0, t0.Dimensions.HauteurOnglet)
	barre.BackgroundTransparency = 0
	barre.LayoutOrder = 1
	local coinBarre = Briques.Coin(barre, t0.Rayons.Moyen)
	barre.Parent = racine

	local boutons = Briques.Cadre("Boutons")
	Briques.Liste(boutons, Enum.FillDirection.Horizontal, 0)
	boutons.Parent = barre

	local indicateur = Briques.Cadre("Indicateur")
	indicateur.BackgroundTransparency = 0
	indicateur.AnchorPoint = Vector2.new(0, 1)
	indicateur.ZIndex = 2
	local coinIndicateur = Briques.Coin(indicateur, t0.Rayons.Rond)
	indicateur.Parent = barre

	local pages = Briques.Cadre("Pages")
	pages.Size = UDim2.fromScale(1, 0)
	pages.LayoutOrder = 2
	pages.ClipsDescendants = true
	Briques.Remplir(pages)
	pages.Parent = racine

	local onglets: { [string]: OngletInterne } = {}
	local selection = ""
	local pisteIndicateur = Anim.Piste()
	local pistePage = Anim.Piste()
	nettoyeur.Ajouter(function()
		pisteIndicateur.Arreter()
		pistePage.Arreter()
	end)

	local function positionIndicateur(t: Types.Theme, index: number): UDim2
		return UDim2.new((index - 1) / n, t.Espacements.S, 1, 0)
	end

	local selectionner: (id: string, initial: boolean) -> ()

	for index, definition in definitions do
		local id = definition.Id
		if onglets[id] ~= nil then
			error(`[UI.Onglets] id en double : {id}`, 2)
		end
		local page = Briques.Cadre(id)
		page.Visible = false
		page.Parent = pages
		local bouton = Bouton.Creer({
			Nom = id,
			Texte = definition.Titre,
			Icone = definition.Icone,
			Variante = "fantome",
			Taille = UDim2.fromScale(1 / n, 1),
			Ordre = index,
			Parent = boutons,
			SurActivation = function()
				selectionner(id, false)
			end,
		})
		nettoyeur.Ajouter(bouton)
		onglets[id] = { Bouton = bouton, Page = page, Index = index }
	end

	selectionner = function(id: string, initial: boolean)
		local cible = onglets[id]
		if cible == nil then
			error(`[UI.Onglets] onglet inconnu : {id}`, 3)
		end
		if id == selection then
			return
		end
		local precedent = onglets[selection]
		if precedent then
			precedent.Bouton.DefinirSelectionne(false)
			precedent.Page.Visible = false
		end
		selection = id
		cible.Bouton.DefinirSelectionne(true)
		cible.Page.Visible = true

		local t = Theme.Actuel()
		local position = positionIndicateur(t, cible.Index)
		if initial then
			pisteIndicateur.Arreter()
			indicateur.Position = position
			cible.Page.Position = UDim2.new()
			return
		end
		pisteIndicateur.Jouer(indicateur, t.Animations.Page, { Position = position }, true)
		-- Légère entrée latérale de la page (instantanée si mouvement réduit).
		cible.Page.Position = UDim2.fromOffset(t.Espacements.L, 0)
		pistePage.Jouer(cible.Page, t.Animations.Page, { Position = UDim2.new() }, true)
		local rappel = options.SurSelection
		if rappel then
			rappel(id)
		end
	end

	nettoyeur.Ajouter(Theme.Suivre(function(t: Types.Theme)
		listeRacine.Padding = UDim.new(0, t.Espacements.S)
		barre.Size = UDim2.new(1, 0, 0, t.Dimensions.HauteurOnglet)
		barre.BackgroundColor3 = t.Couleurs.SurfaceHaute
		coinBarre.CornerRadius = t.Rayons.Moyen
		indicateur.BackgroundColor3 = t.Couleurs.Accent
		indicateur.Size = UDim2.new(1 / n, -2 * t.Espacements.S, 0, t.Dimensions.IndicateurOnglet)
		coinIndicateur.CornerRadius = t.Rayons.Rond
		local courant = onglets[selection]
		if courant then
			pisteIndicateur.Arreter()
			indicateur.Position = positionIndicateur(t, courant.Index)
		end
	end))

	local initiale = options.Selection or definitions[1].Id
	selectionner(initiale, true)

	local detruire = Briques.Cycle(racine, nettoyeur)
	racine.Parent = options.Parent

	return {
		Instance = racine,
		Page = function(id: string): Frame
			local onglet = onglets[id]
			if onglet == nil then
				error(`[UI.Onglets] onglet inconnu : {id}`, 2)
			end
			return onglet.Page
		end,
		Selectionner = function(id: string)
			selectionner(id, false)
		end,
		Selection = function(): string
			return selection
		end,
		Detruire = detruire,
	}
end

return Onglets
