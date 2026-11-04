--!strict
-- Jetons de design (couleurs, polices, tailles, rayons, espacements, animations) et thème actif.
-- Chaque composant s'abonne avec Theme.Suivre : UI.DefinirTheme repeint toute l'UI vivante.
-- Contraste vérifié (WCAG, ≥ 4.5:1) : Texte et TexteSecondaire sur Surface / SurfaceHaute, Accent, Succes,
-- Info, Erreur sur Surface, TexteSurAccent sur Primaire / Danger et leurs survols, dans les deux thèmes.
-- Thème perso : UI.Theme.Creer(UI.Theme.Sombre, { Couleurs = { Primaire = Color3.fromRGB(…) } }, "MonTheme").

local Types = require(script.Parent.Types)

local Theme = {}

local function figer(t: { [any]: any })
	for _, valeur in t do
		if type(valeur) == "table" and not table.isfrozen(valeur) then
			figer(valeur)
		end
	end
	if not table.isfrozen(t) then
		table.freeze(t)
	end
end

-- Jetons communs aux deux thèmes (seules les couleurs diffèrent).
local function construire(nom: string, couleurs: Types.Couleurs): Types.Theme
	local theme: Types.Theme = {
		Nom = nom,
		Couleurs = couleurs,
		Polices = {
			Titre = Font.fromName("BuilderExtended", Enum.FontWeight.Bold),
			Corps = Font.fromName("BuilderSans", Enum.FontWeight.Regular),
			Fort = Font.fromName("BuilderSans", Enum.FontWeight.Bold),
			Chiffres = Font.fromName("BuilderMono", Enum.FontWeight.Bold),
		},
		TaillesTexte = {
			Legende = 14,
			Corps = 16,
			Bouton = 18,
			SousTitre = 20,
			Titre = 26,
			Min = 12,
		},
		Rayons = {
			Petit = UDim.new(0, 6),
			Moyen = UDim.new(0, 10),
			Grand = UDim.new(0, 16),
			Rond = UDim.new(0.5, 0), -- pilule : moitié du plus petit côté
		},
		Espacements = { XS = 4, S = 8, M = 12, L = 16, XL = 24 },
		Dimensions = {
			CibleTactile = 44, -- doc Roblox : aucune valeur ; 44 pt (Apple) à 48 dp (Material)
			HauteurBouton = 48,
			HauteurOnglet = 44,
			HauteurBarre = 22,
			Contour = 1,
			ContourSelection = 3,
			IndicateurOnglet = 3,
			BarreDefilement = 6,
			CelluleMin = 96,
			NotificationLargeurMin = 240,
			NotificationLargeurMax = 360,
			NotificationsMax = 4,
			FenetreMax = Vector2.new(920, 640),
		},
		Transparences = {
			Voile = 0.4,
			Ombre = 0.55,
			FantomeSurvol = 0.5,
			FantomeAppui = 0.25,
			FantomeSelectionne = 0.65,
		},
		Echelles = {
			Survol = 1.04,
			Appui = 0.95,
			FenetreDepart = 0.9,
			NotificationDepart = 0.85,
		},
		-- EasingStyle Bezier et Spring absents : TweenInfo.new lève une erreur avec eux.
		Animations = {
			Survol = TweenInfo.new(0.12, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
			Appui = TweenInfo.new(0.07, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
			Relache = TweenInfo.new(0.25, Enum.EasingStyle.Back, Enum.EasingDirection.Out),
			Ouverture = TweenInfo.new(0.3, Enum.EasingStyle.Back, Enum.EasingDirection.Out),
			Fermeture = TweenInfo.new(0.16, Enum.EasingStyle.Quad, Enum.EasingDirection.In),
			Voile = TweenInfo.new(0.2, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
			Valeur = TweenInfo.new(0.25, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
			Retard = TweenInfo.new(0.45, Enum.EasingStyle.Quad, Enum.EasingDirection.InOut, 0, false, 0.35),
			Flash = TweenInfo.new(0.4, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
			Entree = TweenInfo.new(0.32, Enum.EasingStyle.Back, Enum.EasingDirection.Out),
			Sortie = TweenInfo.new(0.18, Enum.EasingStyle.Quad, Enum.EasingDirection.In),
			Repli = TweenInfo.new(0.16, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
			Page = TweenInfo.new(0.22, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
		},
		Durees = {
			Notification = 4,
		},
	}
	figer(theme :: any)
	return theme
end

Theme.Sombre = construire("sombre", {
	Fond = Color3.fromRGB(14, 17, 23),
	Surface = Color3.fromRGB(24, 28, 37),
	SurfaceHaute = Color3.fromRGB(34, 40, 52),
	SurfaceSurvol = Color3.fromRGB(44, 51, 66),
	SurfaceAppui = Color3.fromRGB(28, 33, 43),
	Bordure = Color3.fromRGB(56, 64, 80),
	Texte = Color3.fromRGB(240, 243, 248),
	TexteSecondaire = Color3.fromRGB(160, 170, 188),
	TexteSurAccent = Color3.fromRGB(255, 255, 255),
	Accent = Color3.fromRGB(124, 162, 255),
	Primaire = Color3.fromRGB(40, 94, 224),
	PrimaireSurvol = Color3.fromRGB(52, 106, 236),
	PrimaireAppui = Color3.fromRGB(32, 78, 190),
	Danger = Color3.fromRGB(200, 46, 56),
	DangerSurvol = Color3.fromRGB(214, 58, 68),
	DangerAppui = Color3.fromRGB(170, 36, 46),
	Desactive = Color3.fromRGB(44, 49, 60),
	TexteDesactive = Color3.fromRGB(110, 118, 134),
	Succes = Color3.fromRGB(52, 170, 104),
	Info = Color3.fromRGB(78, 140, 246),
	Erreur = Color3.fromRGB(242, 96, 100),
	Vie = Color3.fromRGB(229, 72, 77),
	VieRetard = Color3.fromRGB(255, 228, 160),
	Xp = Color3.fromRGB(140, 92, 255),
	Chargement = Color3.fromRGB(78, 140, 246),
	Piste = Color3.fromRGB(12, 14, 19),
	Voile = Color3.fromRGB(0, 0, 0),
	Ombre = Color3.fromRGB(0, 0, 0),
})

Theme.Clair = construire("clair", {
	Fond = Color3.fromRGB(240, 243, 248),
	Surface = Color3.fromRGB(255, 255, 255),
	SurfaceHaute = Color3.fromRGB(237, 240, 245),
	SurfaceSurvol = Color3.fromRGB(226, 231, 239),
	SurfaceAppui = Color3.fromRGB(214, 220, 230),
	Bordure = Color3.fromRGB(205, 212, 223),
	Texte = Color3.fromRGB(20, 24, 33),
	TexteSecondaire = Color3.fromRGB(84, 94, 112),
	TexteSurAccent = Color3.fromRGB(255, 255, 255),
	Accent = Color3.fromRGB(37, 92, 222),
	Primaire = Color3.fromRGB(37, 92, 222),
	PrimaireSurvol = Color3.fromRGB(55, 108, 235),
	PrimaireAppui = Color3.fromRGB(29, 75, 186),
	Danger = Color3.fromRGB(196, 40, 52),
	DangerSurvol = Color3.fromRGB(214, 55, 66),
	DangerAppui = Color3.fromRGB(166, 30, 42),
	Desactive = Color3.fromRGB(226, 230, 236),
	TexteDesactive = Color3.fromRGB(150, 157, 170),
	Succes = Color3.fromRGB(30, 132, 78),
	Info = Color3.fromRGB(37, 99, 222),
	Erreur = Color3.fromRGB(196, 40, 52),
	Vie = Color3.fromRGB(214, 48, 60),
	VieRetard = Color3.fromRGB(245, 166, 35),
	Xp = Color3.fromRGB(118, 72, 230),
	Chargement = Color3.fromRGB(37, 99, 222),
	Piste = Color3.fromRGB(218, 224, 233),
	Voile = Color3.fromRGB(10, 12, 16),
	Ombre = Color3.fromRGB(20, 24, 33),
})

local PRESETS: { [string]: Types.Theme } = {
	sombre = Theme.Sombre,
	clair = Theme.Clair,
}

local actuel: Types.Theme = Theme.Sombre
local abonnes: { [{}]: (Types.Theme) -> () } = {}

-- Vérifie qu'un thème fourni à la main contient tous les jetons, avec le bon type.
local function verifier(reference: { [any]: any }, candidat: any, chemin: string)
	if type(candidat) ~= "table" then
		local nom = if chemin == "" then "thème" else chemin
		error(`[UI.Theme] {nom} : table attendue`, 0)
	end
	for cle, valeur in reference do
		local ici = if chemin == "" then tostring(cle) else `{chemin}.{tostring(cle)}`
		local autre = candidat[cle]
		if type(valeur) == "table" then
			verifier(valeur, autre, ici)
		elseif typeof(autre) ~= typeof(valeur) then
			error(`[UI.Theme] jeton {ici} : {typeof(valeur)} attendu, {typeof(autre)} reçu`, 0)
		end
	end
end

local function fusionner(base: { [any]: any }, surcharges: { [any]: any }, chemin: string): { [any]: any }
	local resultat = table.clone(base)
	for cle, valeur in surcharges do
		local ici = if chemin == "" then tostring(cle) else `{chemin}.{tostring(cle)}`
		local origine = base[cle]
		if origine == nil then
			error(`[UI.Theme] jeton inconnu : {ici}`, 0)
		elseif type(origine) == "table" then
			if type(valeur) ~= "table" then
				error(`[UI.Theme] {ici} : table attendue`, 0)
			end
			resultat[cle] = fusionner(origine, valeur, ici)
		elseif typeof(valeur) ~= typeof(origine) then
			error(`[UI.Theme] jeton {ici} : {typeof(origine)} attendu, {typeof(valeur)} reçu`, 0)
		else
			resultat[cle] = valeur
		end
	end
	return resultat
end

-- Thème dérivé : copie de `base` où `surcharges` remplace les jetons nommés (clé inconnue = erreur).
function Theme.Creer(base: Types.Theme, surcharges: { [string]: any }, nom: string?): Types.Theme
	local resultat = fusionner(base :: any, surcharges, "")
	if nom ~= nil then
		resultat.Nom = nom
	end
	figer(resultat)
	return resultat :: any
end

function Theme.Actuel(): Types.Theme
	return actuel
end

-- Change le thème et repeint tous les composants abonnés.
function Theme.Definir(theme: Types.Theme | Types.NomTheme)
	local nouveau: Types.Theme
	if type(theme) == "string" then
		local preset = PRESETS[theme]
		if preset == nil then
			error(`[UI.Theme] thème inconnu : {theme} (sombre, clair ou table de UI.Theme.Creer)`, 2)
		end
		nouveau = preset
	else
		verifier(Theme.Sombre :: any, theme, "")
		nouveau = theme
	end
	if nouveau == actuel then
		return
	end
	actuel = nouveau
	local rappels: { (Types.Theme) -> () } = {}
	for _, rappel in abonnes do
		table.insert(rappels, rappel)
	end
	-- task.spawn : l'erreur d'un abonné s'affiche sans bloquer les autres.
	for _, rappel in rappels do
		task.spawn(rappel, nouveau)
	end
end

-- Appelle `rappel(theme)` tout de suite puis à chaque changement de thème. Renvoie la désinscription.
function Theme.Suivre(rappel: (Types.Theme) -> ()): () -> ()
	local cle = {}
	abonnes[cle] = rappel
	rappel(actuel)
	return function()
		abonnes[cle] = nil
	end
end

-- ===== Résolution des jetons nommés (options des composants) =====

function Theme.Espace(t: Types.Theme, cle: Types.Espace): number
	local e = t.Espacements
	if cle == "XS" then
		return e.XS
	elseif cle == "S" then
		return e.S
	elseif cle == "M" then
		return e.M
	elseif cle == "L" then
		return e.L
	end
	return e.XL
end

function Theme.Rayon(t: Types.Theme, cle: Types.Rayon): UDim
	local r = t.Rayons
	if cle == "Petit" then
		return r.Petit
	elseif cle == "Grand" then
		return r.Grand
	elseif cle == "Rond" then
		return r.Rond
	end
	return r.Moyen
end

function Theme.Police(t: Types.Theme, style: Types.StyleTexte): Font
	local p = t.Polices
	if style == "titre" then
		return p.Titre
	elseif style == "chiffres" then
		return p.Chiffres
	elseif style == "sousTitre" or style == "fort" or style == "bouton" then
		return p.Fort
	end
	return p.Corps
end

function Theme.TailleTexte(t: Types.Theme, style: Types.StyleTexte): number
	local s = t.TaillesTexte
	if style == "titre" then
		return s.Titre
	elseif style == "sousTitre" then
		return s.SousTitre
	elseif style == "bouton" then
		return s.Bouton
	elseif style == "legende" then
		return s.Legende
	end
	return s.Corps
end

function Theme.CouleurTexte(t: Types.Theme, cle: Types.CouleurTexte): Color3
	local c = t.Couleurs
	if cle == "secondaire" then
		return c.TexteSecondaire
	elseif cle == "accent" then
		return c.Accent
	elseif cle == "surAccent" then
		return c.TexteSurAccent
	elseif cle == "succes" then
		return c.Succes
	elseif cle == "erreur" then
		return c.Erreur
	elseif cle == "info" then
		return c.Info
	end
	return c.Texte
end

return Theme
