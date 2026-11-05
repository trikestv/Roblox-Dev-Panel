--!strict
-- Barre de progression (vie, xp, chargement) animée, texte « 75/100 » facultatif.
-- Structure : Frame > Piste (fond arrondi) > Retard (traînée claire) + Remplissage (couleur du type, reflet
-- UIGradient) ; Valeur (TextLabel blanc contouré, lisible sur toute couleur) au-dessus.
-- Baisse : le remplissage descend vite, la traînée rattrape après un délai (lecture des dégâts).
-- Hausse (vie, xp) : bref éclair du remplissage. La barre AFFICHE une valeur reçue (Humanoid.Health, attribut
-- répliqué) : ne jamais la calculer côté client pour décider du gameplay.

local Anim = require(script.Parent.Anim)
local Briques = require(script.Parent.Briques)
local Nettoyeur = require(script.Parent.Nettoyeur)
local Theme = require(script.Parent.Theme)
local Types = require(script.Parent.Types)

local BarreProgression = {}

local function formatParDefaut(valeur: number, max: number): string
	return `{math.round(valeur)}/{math.round(max)}`
end

local function couleurType(t: Types.Theme, typeBarre: Types.TypeBarre): Color3
	if typeBarre == "vie" then
		return t.Couleurs.Vie
	elseif typeBarre == "xp" then
		return t.Couleurs.Xp
	end
	return t.Couleurs.Chargement
end

local function ratio(valeur: number, max: number): number
	if max <= 0 then
		return 0
	end
	return math.clamp(valeur / max, 0, 1)
end

-- NaN (x ~= x) et infinis ramenés à 0 : une valeur répliquée invalide ne doit pas casser l'affichage.
local function fini(x: number): number
	if x ~= x or x == math.huge or x == -math.huge then
		return 0
	end
	return x
end

function BarreProgression.Creer(options: Types.OptionsBarre): Types.BarreProgression
	local nettoyeur = Nettoyeur.new()
	local t0 = Theme.Actuel()
	local typeBarre: Types.TypeBarre = options.Type or "chargement"
	local max = math.max(fini(options.Max or 100), 0)
	local valeur = math.clamp(fini(options.Valeur or 0), 0, max)
	local format = options.Format or formatParDefaut
	local optionRetard = options.Retard
	local avecRetard = if optionRetard == nil then typeBarre == "vie" else optionRetard
	local avecFlash = typeBarre ~= "chargement"
	local depart = ratio(valeur, max)

	local racine = Briques.Cadre("Barre")
	Briques.Placer(racine, options, UDim2.new(1, 0, 0, t0.Dimensions.HauteurBarre))

	local piste = Briques.Cadre("Piste")
	piste.BackgroundTransparency = 0
	piste.Parent = racine
	local coinPiste = Briques.Coin(piste, t0.Rayons.Rond)
	local contourPiste = Briques.Contour(piste, t0.Dimensions.Contour)

	local retard: Frame? = nil
	local coinRetard: UICorner? = nil
	if avecRetard then
		local cadre = Briques.Cadre("Retard")
		cadre.BackgroundTransparency = 0
		cadre.Size = UDim2.fromScale(depart, 1)
		cadre.ZIndex = 1
		coinRetard = Briques.Coin(cadre, t0.Rayons.Rond)
		cadre.Parent = piste
		retard = cadre
	end

	local remplissage = Briques.Cadre("Remplissage")
	remplissage.BackgroundTransparency = 0
	remplissage.Size = UDim2.fromScale(depart, 1)
	remplissage.ZIndex = 2
	local coinRemplissage = Briques.Coin(remplissage, t0.Rayons.Rond)
	local reflet = Instance.new("UIGradient")
	reflet.Rotation = 90
	reflet.Color = ColorSequence.new(Color3.fromRGB(255, 255, 255), Color3.fromRGB(205, 205, 205))
	reflet.Parent = remplissage
	remplissage.Parent = piste

	local texte: TextLabel? = nil
	if options.AfficherTexte == true then
		local libelle = Briques.Libelle("Valeur", format(valeur, max))
		libelle.TextXAlignment = Enum.TextXAlignment.Center
		libelle.TextWrapped = false
		libelle.ZIndex = 2
		libelle.TextStrokeTransparency = 0.35
		libelle.Parent = racine
		texte = libelle
	end

	local pisteRemplissage = Anim.Piste()
	local pisteRetard = Anim.Piste()
	local pisteFlash = Anim.Piste()
	nettoyeur.Ajouter(function()
		pisteRemplissage.Arreter()
		pisteRetard.Arreter()
		pisteFlash.Arreter()
	end)

	nettoyeur.Ajouter(Theme.Suivre(function(t: Types.Theme)
		local c = t.Couleurs
		piste.BackgroundColor3 = c.Piste
		coinPiste.CornerRadius = t.Rayons.Rond
		contourPiste.Color = c.Bordure
		contourPiste.Thickness = t.Dimensions.Contour
		pisteFlash.Arreter()
		remplissage.BackgroundColor3 = couleurType(t, typeBarre)
		coinRemplissage.CornerRadius = t.Rayons.Rond
		if retard then
			retard.BackgroundColor3 = c.VieRetard
		end
		if coinRetard then
			coinRetard.CornerRadius = t.Rayons.Rond
		end
		if texte then
			texte.FontFace = t.Polices.Chiffres
			texte.TextSize = t.TaillesTexte.Legende
			texte.TextColor3 = c.TexteSurAccent
			texte.TextStrokeColor3 = c.Ombre
		end
	end))

	local function definirValeur(nouvelle: number, nouveauMax: number?)
		if nouveauMax ~= nil then
			max = math.max(fini(nouveauMax), 0)
		end
		valeur = math.clamp(fini(nouvelle), 0, max)
		local t = Theme.Actuel()
		local cible = ratio(valeur, max)
		local affiche = remplissage.Size.X.Scale -- valeur visible (tween éventuellement en cours)
		local taille = UDim2.fromScale(cible, 1)

		pisteRemplissage.Jouer(remplissage, t.Animations.Valeur, { Size = taille }, true)
		if retard then
			if cible < affiche then
				pisteRetard.Jouer(retard, t.Animations.Retard, { Size = taille }, true)
			else
				pisteRetard.Jouer(retard, t.Animations.Valeur, { Size = taille }, true)
			end
		end
		if avecFlash and cible > affiche + 0.001 then
			local base = couleurType(t, typeBarre)
			remplissage.BackgroundColor3 = base:Lerp(Color3.new(1, 1, 1), 0.45)
			pisteFlash.Jouer(remplissage, t.Animations.Flash, { BackgroundColor3 = base })
		end
		if texte then
			texte.Text = format(valeur, max)
		end
	end

	local detruire = Briques.Cycle(racine, nettoyeur)
	racine.Parent = options.Parent

	return {
		Instance = racine,
		DefinirValeur = definirValeur,
		Valeur = function(): number
			return valeur
		end,
		Max = function(): number
			return max
		end,
		Detruire = detruire,
	}
end

return BarreProgression
