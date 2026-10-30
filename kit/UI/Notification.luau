--!strict
-- Notifications « toast » empilées dans un coin (ScreenGui partagé « KitUI_Notifications », couche 30, créé au
-- premier appel). Types info / succes / erreur : couleur du contour et du titre (contraste vérifié sur Surface).
-- Entrée glissée depuis le bord (pop au centre), fermeture auto après Duree, clic = fermer, au plus
-- Dimensions.NotificationsMax par coin (la plus ancienne part). La pile se replie en douceur.
-- Coin par défaut haut-droite (sous la top bar) : les coins bas sont réservés aux contrôles tactiles ; la liste
-- des joueurs Roblox occupe aussi le haut-droite si elle est affichée.
-- Pour une alerte système hors jeu, GuiService:SendNotification existe aussi (UI native).

local Anim = require(script.Parent.Anim)
local Briques = require(script.Parent.Briques)
local Ecran = require(script.Parent.Ecran)
local Nettoyeur = require(script.Parent.Nettoyeur)
local Theme = require(script.Parent.Theme)
local Types = require(script.Parent.Types)

type Disposition = {
	Ancrage: Vector2,
	Position: UDim2,
	Vertical: Enum.VerticalAlignment,
	Horizontal: Enum.HorizontalAlignment,
	SensX: number, -- -1 gauche, 1 droite, 0 centre (pop d'échelle)
	Bas: boolean,
}

local Notification = {}

local ecran: Types.Ecran? = nil
local piles: { [string]: Frame } = {}
local actives: { [string]: { Types.Notification } } = {}
local compteur = 0

local function disposition(coin: Types.Coin, marge: number): Disposition
	if coin == "hautGauche" then
		return {
			Ancrage = Vector2.new(0, 0),
			Position = UDim2.fromOffset(marge, marge),
			Vertical = Enum.VerticalAlignment.Top,
			Horizontal = Enum.HorizontalAlignment.Left,
			SensX = -1,
			Bas = false,
		}
	elseif coin == "basDroite" then
		return {
			Ancrage = Vector2.new(1, 1),
			Position = UDim2.new(1, -marge, 1, -marge),
			Vertical = Enum.VerticalAlignment.Bottom,
			Horizontal = Enum.HorizontalAlignment.Right,
			SensX = 1,
			Bas = true,
		}
	elseif coin == "basGauche" then
		return {
			Ancrage = Vector2.new(0, 1),
			Position = UDim2.new(0, marge, 1, -marge),
			Vertical = Enum.VerticalAlignment.Bottom,
			Horizontal = Enum.HorizontalAlignment.Left,
			SensX = -1,
			Bas = true,
		}
	elseif coin == "haut" then
		return {
			Ancrage = Vector2.new(0.5, 0),
			Position = UDim2.new(0.5, 0, 0, marge),
			Vertical = Enum.VerticalAlignment.Top,
			Horizontal = Enum.HorizontalAlignment.Center,
			SensX = 0,
			Bas = false,
		}
	elseif coin == "bas" then
		return {
			Ancrage = Vector2.new(0.5, 1),
			Position = UDim2.new(0.5, 0, 1, -marge),
			Vertical = Enum.VerticalAlignment.Bottom,
			Horizontal = Enum.HorizontalAlignment.Center,
			SensX = 0,
			Bas = true,
		}
	end
	return {
		Ancrage = Vector2.new(1, 0),
		Position = UDim2.new(1, -marge, 0, marge),
		Vertical = Enum.VerticalAlignment.Top,
		Horizontal = Enum.HorizontalAlignment.Right,
		SensX = 1,
		Bas = false,
	}
end

local function obtenirEcran(): Types.Ecran
	local actuel = ecran
	if actuel and actuel.Instance.Parent ~= nil then
		return actuel
	end
	-- Premier appel, ou écran détruit (UI.NettoyerApercu, PlayerGui vidé) : on repart de zéro.
	table.clear(piles)
	table.clear(actives)
	local nouveau = Ecran.Creer({ Nom = "KitUI_Notifications", Couche = "notification" })
	ecran = nouveau
	return nouveau
end

local function obtenirPile(coin: Types.Coin, t: Types.Theme): Frame
	local gui = obtenirEcran()
	local existante = piles[coin]
	if existante and existante.Parent ~= nil then
		return existante
	end
	local marge = t.Espacements.L
	local d = disposition(coin, marge)
	local pile = Briques.Cadre(`Pile_{coin}`)
	pile.AnchorPoint = d.Ancrage
	pile.Position = d.Position
	pile.Size = UDim2.new(0.3, 0, 1, -2 * marge)
	local contrainte = Instance.new("UISizeConstraint")
	contrainte.MinSize = Vector2.new(t.Dimensions.NotificationLargeurMin, 0)
	contrainte.MaxSize = Vector2.new(t.Dimensions.NotificationLargeurMax, math.huge)
	contrainte.Parent = pile
	local liste = Briques.Liste(pile, Enum.FillDirection.Vertical, t.Espacements.S)
	liste.VerticalAlignment = d.Vertical
	liste.HorizontalAlignment = d.Horizontal
	pile.Parent = gui.Instance
	piles[coin] = pile
	actives[coin] = {}
	return pile
end

local function couleurType(t: Types.Theme, typeNotification: Types.TypeNotification): Color3
	if typeNotification == "succes" then
		return t.Couleurs.Succes
	elseif typeNotification == "erreur" then
		return t.Couleurs.Erreur
	end
	return t.Couleurs.Info
end

function Notification.Creer(options: Types.OptionsNotification): Types.Notification
	local nettoyeur = Nettoyeur.new()
	local t0 = Theme.Actuel()
	local coin: Types.Coin = options.Coin or "hautDroite"
	local typeNotification: Types.TypeNotification = options.Type or "info"
	-- En aperçu (Edit), la notification reste affichée pour la capture.
	local duree = options.Duree or (if Ecran.EnApercu() then 0 else t0.Durees.Notification)
	local d = disposition(coin, 0)
	local pile = obtenirPile(coin, t0)
	local liste = actives[coin]
	if liste == nil then
		liste = {}
		actives[coin] = liste
	end
	compteur += 1

	-- Emplacement : occupe la place dans la pile (UIListLayout) ; la Carte glisse à l'intérieur.
	local emplacement = Briques.Cadre(`Notification{compteur}`)
	emplacement.Size = UDim2.fromScale(1, 0)
	emplacement.AutomaticSize = Enum.AutomaticSize.Y
	emplacement.LayoutOrder = if d.Bas then compteur else -compteur

	local carte = Briques.BoutonNu("Carte")
	carte.Size = UDim2.fromScale(1, 0)
	carte.AutomaticSize = Enum.AutomaticSize.Y
	carte.BackgroundTransparency = 0
	carte.Selectable = false
	carte.Parent = emplacement
	local coinCarte = Briques.Coin(carte, t0.Rayons.Moyen)
	local contour = Briques.Contour(carte, t0.Dimensions.Contour)
	local ombre = Briques.Ombre(carte, t0)
	local marges = Briques.Marges(carte, t0.Espacements.M)
	local listeCarte = Briques.Liste(carte, Enum.FillDirection.Vertical, t0.Espacements.XS)
	local echelle = Briques.Echelle(carte)
	-- La carte se ferme au clic : hauteur ≥ cible tactile, même pour une ligne de texte.
	local hauteurMin = Instance.new("UISizeConstraint")
	hauteurMin.Parent = carte

	local titre: TextLabel? = nil
	local texteTitre = options.Titre
	if texteTitre then
		local libelle = Briques.Libelle("Titre", texteTitre)
		libelle.Size = UDim2.fromScale(1, 0)
		libelle.AutomaticSize = Enum.AutomaticSize.Y
		libelle.LayoutOrder = 1
		libelle.Parent = carte
		titre = libelle
	end
	local texte = Briques.Libelle("Texte", options.Texte)
	texte.Size = UDim2.fromScale(1, 0)
	texte.AutomaticSize = Enum.AutomaticSize.Y
	texte.LayoutOrder = 2
	texte.Parent = carte

	nettoyeur.Ajouter(Theme.Suivre(function(t: Types.Theme)
		local accent = couleurType(t, typeNotification)
		carte.BackgroundColor3 = t.Couleurs.Surface
		coinCarte.CornerRadius = t.Rayons.Moyen
		contour.Color = accent
		contour.Thickness = t.Dimensions.Contour
		if ombre then
			Briques.ReglerOmbre(ombre, t)
		end
		Briques.DefinirMarges(marges, t.Espacements.M)
		listeCarte.Padding = UDim.new(0, t.Espacements.XS)
		hauteurMin.MinSize = Vector2.new(0, t.Dimensions.CibleTactile)
		if titre then
			titre.FontFace = t.Polices.Fort
			titre.TextSize = t.TaillesTexte.Corps
			titre.TextColor3 = accent
		end
		texte.FontFace = t.Polices.Corps
		texte.TextSize = t.TaillesTexte.Corps
		texte.TextColor3 = t.Couleurs.Texte
	end))

	local pisteCarte = Anim.Piste()
	local pisteRepli = Anim.Piste()
	nettoyeur.Ajouter(function()
		pisteCarte.Arreter()
		pisteRepli.Arreter()
	end)

	local poignee: Types.Notification
	local retiree = false
	local function retirerDeLaPile()
		if retiree then
			return
		end
		retiree = true
		local index = table.find(liste, poignee)
		if index then
			table.remove(liste, index)
		end
	end
	nettoyeur.Ajouter(retirerDeLaPile)

	local detruire = Briques.Cycle(emplacement, nettoyeur)

	local fermee = false
	local function fermer()
		if fermee then
			return
		end
		fermee = true
		retirerDeLaPile()
		if Anim.MouvementReduit() then
			detruire()
			return
		end
		local t = Theme.Actuel()
		local sortie = if d.SensX ~= 0
			then pisteCarte.Jouer(carte, t.Animations.Sortie, { Position = UDim2.fromScale(1.2 * d.SensX, 0) }, true)
			else pisteCarte.Jouer(echelle, t.Animations.Sortie, { Scale = 0 }, true)
		Anim.Apres(sortie, function()
			-- Repli : hauteur figée puis ramenée à 0, les autres notifications glissent à leur place.
			local hauteur = emplacement.AbsoluteSize.Y
			emplacement.AutomaticSize = Enum.AutomaticSize.None
			emplacement.ClipsDescendants = true
			emplacement.Size = UDim2.new(1, 0, 0, hauteur)
			local repli = pisteRepli.Jouer(emplacement, t.Animations.Repli, { Size = UDim2.fromScale(1, 0) }, true)
			Anim.Apres(repli, detruire)
		end)
	end

	nettoyeur.Connecter(carte.Activated, fermer)
	if duree > 0 then
		nettoyeur.Ajouter(task.delay(duree, fermer))
	end

	emplacement.Parent = pile
	-- Entrée : glissée depuis le bord, ou pop d'échelle au centre (instantanée si mouvement réduit).
	if d.SensX ~= 0 then
		carte.Position = UDim2.fromScale(1.2 * d.SensX, 0)
		pisteCarte.Jouer(carte, t0.Animations.Entree, { Position = UDim2.new() }, true)
	else
		echelle.Scale = t0.Echelles.NotificationDepart
		pisteCarte.Jouer(echelle, t0.Animations.Entree, { Scale = 1 }, true)
	end

	poignee = {
		Instance = emplacement,
		Fermer = fermer,
		Detruire = detruire,
	}
	table.insert(liste, poignee)
	while #liste > t0.Dimensions.NotificationsMax do
		liste[1].Fermer()
	end
	return poignee
end

return Notification
