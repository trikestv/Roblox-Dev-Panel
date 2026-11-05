--!strict
-- TestUI : test réel du kit UI (ReplicatedStorage.Kit.UI). Chunk à passer tel quel à execute_luau (MCP Studio).
--
-- datamodel_type : "Client" pendant un playtest (start_stop_play) — conseillé : animations réelles, PlayerGui,
-- mise en page réelle. "Edit" accepté : le test active UI.ModeApercu (animations instantanées, écrans dans
-- StarterGui) ; les cas qui lisent AbsoluteSize sont « ignorés » si l'aperçu n'est pas mis en page.
-- Jamais "Server" : aucun joueur local.
-- Prérequis : ReplicatedStorage.Kit.UI dans la place (copie du kit synchronisée par Script Sync).
-- Isolation : kit chargé depuis un clone (thème et état des modules du jeu intacts) ; tout est créé sous un Folder
-- « _TestsKits » (PlayerGui, ou StarterGui en Edit ; Archivable = false) détruit à la fin, même en cas d'échec.
-- Les composants testés sont placés hors champ : la souris ne peut pas les survoler. Durée : ~15 s en Client.
-- Résultat : « TestUI : <ok>/<total> OK » puis une ligne « - <nom> : <message> » par échec.
--
-- Non vérifiable par code (GuiState en lecture seule, Activated non déclenchable par un script) : survol, appui,
-- clic (SurActivation), anti-rebond (Delai), fermeture par clic sur le voile ou par B (manette). À tester avec
-- GARDER_HUD = true puis user_mouse_input sur « Jouer » : survol = léger grossissement, appui = rétrécissement.
--
-- Capture (screen_capture) : mettre GARDER_HUD = true, lancer, capturer la vue du jeu, puis relancer avec false
-- (chaque passe commence par supprimer le _TestsKits précédent). Aucune caméra à placer (UI en surimpression).
-- HUD attendu : panneau en haut à gauche (titre « Joueur », légende « Niveau 7 », barre de vie rouge 75/100 avec
-- texte, barre d'xp violette à 40 %), trois boutons en bas au centre (Jouer bleu, Options gris, Quitter rouge),
-- notification verte « Quête terminée » en haut à droite. À juger : textes nets et non coupés, coins arrondis,
-- contours fins, ombre douce, rien sous la top bar Roblox ni hors de l'écran.

local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local StarterGui = game:GetService("StarterGui")

-- true : garde le HUD composé à l'écran pour screen_capture (relancer avec false pour nettoyer).
local GARDER_HUD = false

local NOM_DOSSIER = "_TestsKits"
local ICONE = "rbxasset://textures/particles/sparkles_main.dds" -- texture intégrée à Studio

type ModuleUI = typeof(require(ReplicatedStorage.Kit.UI))
type Cas = { nom: string, fn: () -> () }
type Fabrique = { nom: string, creer: (cadre: Frame, dossier: Folder) -> (Instance, () -> ()) }

-- IsRunning et non IsEdit : IsEdit exige une capacité plugin (Studio 0.745).
local enEdit = not RunService:IsRunning()

local racineGui: Instance
local joueur: Player? = Players.LocalPlayer
if enEdit then
	racineGui = StarterGui
elseif joueur then
	local playerGui = joueur:WaitForChild("PlayerGui", 10) -- délai borné : jamais d'attente infinie
	if playerGui == nil then
		return "TestUI : 0/1 OK\n- contexte : PlayerGui absent après 10 s (playtest pas encore prêt ?)"
	end
	racineGui = playerGui
else
	return "TestUI : 0/1 OK\n- contexte : lancer en datamodel_type Client (playtest) ou Edit, pas Server"
end

local dossierKit = ReplicatedStorage:FindFirstChild("Kit")
local sourceUI = if dossierKit then dossierKit:FindFirstChild("UI") else nil
local moduleSource: ModuleScript
if sourceUI and sourceUI:IsA("ModuleScript") then
	moduleSource = sourceUI
else
	return "TestUI : 0/1 OK\n- prérequis : ReplicatedStorage.Kit.UI introuvable (copier kit/UI, Script Sync)"
end

-- Clone : contourne le cache de require d'execute_luau et isole l'état du kit (thème, parent par défaut).
local clone = moduleSource:Clone()
local charge, chargement = pcall(require, clone)
if not charge then
	clone:Destroy()
	return `TestUI : 0/1 OK\n- require : {tostring(chargement)}`
end
local UI: ModuleUI = chargement

local ancien = racineGui:FindFirstChild(NOM_DOSSIER)
if ancien then
	ancien:Destroy() -- reste d'une passe GARDER_HUD
end
local dossier = Instance.new("Folder")
dossier.Name = NOM_DOSSIER
dossier.Archivable = false -- jamais sauvegardé avec la place
dossier.Parent = racineGui

local controlesAvant = GuiService.TouchControlsEnabled
if enEdit then
	UI.ModeApercu(true)
end
UI.DefinirParent(dossier) -- après ModeApercu, qui remet le parent par défaut à StarterGui

local Sombre = UI.Theme.Sombre
local Clair = UI.Theme.Clair

-- ===== Assertions =====

local function rgb(c: Color3): string
	return string.format("RGB(%d, %d, %d)", math.round(c.R * 255), math.round(c.G * 255), math.round(c.B * 255))
end

local function egal(obtenu: any, attendu: any, quoi: string)
	if obtenu ~= attendu then
		error(`{quoi} : attendu {tostring(attendu)}, obtenu {tostring(obtenu)}`, 0)
	end
end

local function vrai(condition: any, quoi: string)
	if not condition then
		error(`{quoi} : condition fausse`, 0)
	end
end

local function proche(obtenu: number, attendu: number, tolerance: number, quoi: string)
	if math.abs(obtenu - attendu) > tolerance then
		error(`{quoi} : attendu {attendu} (± {tolerance}), obtenu {obtenu}`, 0)
	end
end

local function memeCouleur(obtenue: Color3, attendue: Color3, quoi: string)
	local ecart =
		math.max(math.abs(obtenue.R - attendue.R), math.abs(obtenue.G - attendue.G), math.abs(obtenue.B - attendue.B))
	if ecart > 0.004 then
		error(`{quoi} : attendu {rgb(attendue)}, obtenu {rgb(obtenue)}`, 0)
	end
end

local function echoue(fonction: () -> (), quoi: string)
	if pcall(fonction) then
		error(`{quoi} : une erreur était attendue`, 0)
	end
end

-- Au moins une ligne de `lignes` contient tous les `motifs` (texte brut).
local function contient(lignes: { string }, motifs: { string }, quoi: string)
	for _, ligne in lignes do
		local tous = true
		for _, motif in motifs do
			if string.find(ligne, motif, 1, true) == nil then
				tous = false
				break
			end
		end
		if tous then
			return
		end
	end
	error(`{quoi} : aucune ligne avec « {table.concat(motifs, " + ")} » dans [{table.concat(lignes, " | ")}]`, 0)
end

-- Test non applicable dans ce contexte : ni réussi ni échoué, signalé dans le résumé.
local function ignorer(raison: string)
	error({ ignore = raison }, 0)
end

-- ===== Accès aux instances =====

-- Descendant par chemin de noms (enfants directs), de la classe donnée. Renvoie any : typer la variable reçue.
local function chemin(racine: Instance, noms: { string }, classe: string): any
	local courant: Instance = racine
	for _, nom in noms do
		local suivant = courant:FindFirstChild(nom)
		if suivant then
			courant = suivant
		else
			error(`{courant:GetFullName()} : enfant « {nom} » introuvable`, 0)
		end
	end
	if not courant:IsA(classe) then
		error(`{courant:GetFullName()} : {classe} attendu, {courant.ClassName} obtenu`, 0)
	end
	return courant
end

local function deClasse(parent: Instance, classe: string): any
	local trouve = parent:FindFirstChildOfClass(classe)
	if trouve == nil then
		error(`{parent:GetFullName()} : aucun enfant {classe}`, 0)
	end
	return trouve
end

-- Animations : instantanées en aperçu (Edit), réelles en Client.
local function attendreAnim(secondes: number?)
	if enEdit then
		task.wait()
	else
		task.wait(secondes or 0.45)
	end
end

-- Mise en page (AbsoluteSize) recalculée.
local function attendreMiseEnPage()
	task.wait()
	task.wait()
end

-- false si la mise en page n'est pas calculée (Edit : ScreenGui non affiché, AbsoluteSize nulle).
local function miseEnPageCalculee(objet: GuiObject): boolean
	local ecran = objet:FindFirstAncestorWhichIsA("LayerCollector")
	return ecran ~= nil and ecran:IsA("ScreenGui") and ecran.AbsoluteSize.X > 0
end

-- Cas dont les assertions lisent AbsoluteSize : « ignoré » plutôt qu'échoué si rien n'est mis en page (Edit).
local function exigerMiseEnPage(objet: GuiObject)
	if not miseEnPageCalculee(objet) then
		ignorer("mise en page non calculée (AbsoluteSize nulle en Edit) : relancer en Client")
	end
end

-- Écran de test + zone hors champ (à droite de l'écran) pour les composants.
local function preparer(nom: string): (ScreenGui, Frame)
	local ecran = UI.Ecran({ Nom = nom })
	local zone = Instance.new("Frame")
	zone.Name = "Zone"
	zone.BackgroundTransparency = 1
	zone.Position = UDim2.new(1, 64, 0, 0)
	zone.Size = UDim2.fromOffset(480, 640)
	zone.Parent = ecran.Instance
	return ecran.Instance, zone
end

local function apparenceBouton(
	bouton: TextButton,
	libelle: TextLabel,
	fond: Color3,
	transparence: number,
	texte: Color3,
	quoi: string
)
	local cadreFond: Frame = chemin(bouton, { "Fond" }, "Frame")
	memeCouleur(cadreFond.BackgroundColor3, fond, `{quoi} : couleur du fond`)
	proche(cadreFond.BackgroundTransparency, transparence, 0.01, `{quoi} : transparence du fond`)
	memeCouleur(libelle.TextColor3, texte, `{quoi} : couleur du texte`)
end

local function compterNotifications(pile: Instance): number
	local nombre = 0
	for _, enfant in pile:GetChildren() do
		if enfant:IsA("Frame") and string.match(enfant.Name, "^Notification%d+$") then
			nombre += 1
		end
	end
	return nombre
end

-- ===== Cas de test =====

local cas: { Cas } = {}
local function test(nom: string, fn: () -> ())
	table.insert(cas, { nom = nom, fn = fn })
end

test("Ecran : réglages, couches, Afficher, Detruire", function()
	local e = UI.Ecran({ Nom = "Ecran_Menu", Couche = "menu" })
	local gui = e.Instance
	vrai(gui.Parent == dossier, "parent par défaut = celui de UI.DefinirParent")
	egal(gui.ResetOnSpawn, false, "ResetOnSpawn")
	egal(gui.ZIndexBehavior, Enum.ZIndexBehavior.Sibling, "ZIndexBehavior")
	egal(gui.ScreenInsets, Enum.ScreenInsets.CoreUISafeInsets, "ScreenInsets")
	egal(gui.SafeAreaCompatibility, Enum.SafeAreaCompatibility.None, "SafeAreaCompatibility")
	egal(gui.ClipToDeviceSafeArea, true, "ClipToDeviceSafeArea")
	egal(gui.DisplayOrder, 10, "DisplayOrder de la couche menu")
	egal(e.EstAffiche(), true, "EstAffiche au départ")
	e.Afficher(false)
	egal(gui.Enabled, false, "Enabled après Afficher(false)")
	egal(e.EstAffiche(), false, "EstAffiche après Afficher(false)")
	if enEdit then
		egal(gui:GetAttribute("ApercuKitUI"), true, "attribut ApercuKitUI en aperçu")
	end
	e.Detruire()
	vrai(gui.Parent == nil, "Detruire retire le ScreenGui")
	e.Detruire() -- idempotent

	local e2 = UI.Ecran({
		Nom = "Ecran_Ordre",
		Couche = "chargement",
		OrdreAffichage = 7,
		Actif = false,
		ZoneSure = Enum.ScreenInsets.None,
	})
	egal(e2.Instance.DisplayOrder, 7, "OrdreAffichage prioritaire sur Couche")
	egal(e2.Instance.Enabled, false, "Actif = false")
	egal(e2.Instance.ScreenInsets, Enum.ScreenInsets.None, "ZoneSure")
	e2.Instance:Destroy()
	e2.Detruire() -- après une destruction externe : sans erreur
end)

test("Panneau : structure, titre, options", function()
	local gui, zone = preparer("Panneau_Test")
	local p = UI.Panneau({
		Parent = zone,
		Taille = UDim2.fromOffset(300, 200),
		Ombre = true,
		Disposition = "horizontale",
		Ratio = 1.5,
		TailleMin = Vector2.new(100, 50),
	})
	vrai(p.Instance.Parent == zone, "Parent")
	vrai(p.Contenu.Parent == p.Instance, "Contenu dans le panneau")
	memeCouleur(p.Instance.BackgroundColor3, Sombre.Couleurs.Surface, "fond surface")
	egal(p.Instance.BackgroundTransparency, 0, "fond opaque")
	egal(p.Titre.Visible, false, "titre vide masqué")
	p.DefinirTitre("Inventaire")
	egal(p.Titre.Visible, true, "titre affiché après DefinirTitre")
	egal(p.Titre.Text, "Inventaire", "texte du titre")
	p.DefinirTitre("")
	egal(p.Titre.Visible, false, "titre masqué à nouveau")
	local liste: UIListLayout = deClasse(p.Contenu, "UIListLayout")
	egal(liste.FillDirection, Enum.FillDirection.Horizontal, "Disposition horizontale")
	deClasse(p.Instance, "UIAspectRatioConstraint")
	deClasse(p.Instance, "UISizeConstraint")
	deClasse(p.Instance, "UICorner")
	deClasse(p.Instance, "UIStroke")

	local p2 = UI.Panneau({ Parent = zone, Fond = "aucun", Bordure = false, Titre = "Sans fond" })
	egal(p2.Instance.BackgroundTransparency, 1, "Fond aucun")
	vrai(p2.Instance:FindFirstChildOfClass("UIStroke") == nil, "Bordure = false : pas de UIStroke")
	egal(p2.Titre.Visible, true, "titre initial affiché")
	local p3 = UI.Panneau({ Parent = zone, Fond = "haute" })
	memeCouleur(p3.Instance.BackgroundColor3, Sombre.Couleurs.SurfaceHaute, "Fond haute")
	p.Detruire()
	vrai(p.Instance.Parent == nil, "Detruire")
	gui:Destroy()
end)

test("Texte : styles, couleurs, échelle", function()
	local gui, zone = preparer("Texte_Test")
	local titre = UI.Texte({ Parent = zone, Texte = "Bonjour", Style = "titre" })
	egal(titre.Instance.Text, "Bonjour", "Text")
	egal(titre.Instance.TextSize, Sombre.TaillesTexte.Titre, "TextSize du style titre")
	egal(titre.Instance.FontFace.Family, Sombre.Polices.Titre.Family, "police du titre")
	egal(titre.Instance.FontFace.Weight, Sombre.Polices.Titre.Weight, "graisse du titre")
	memeCouleur(titre.Instance.TextColor3, Sombre.Couleurs.Texte, "couleur principale")
	egal(titre.Instance.AutomaticSize, Enum.AutomaticSize.Y, "hauteur automatique")
	egal(titre.Instance.TextWrapped, true, "retour à la ligne par défaut")
	titre.DefinirTexte("Salut")
	egal(titre.Instance.Text, "Salut", "DefinirTexte")
	titre.DefinirCouleur("erreur")
	memeCouleur(titre.Instance.TextColor3, Sombre.Couleurs.Erreur, "DefinirCouleur erreur")

	local legende = UI.Texte({ Parent = zone, Texte = "Note", Style = "legende" })
	egal(legende.Instance.TextSize, Sombre.TaillesTexte.Legende, "TextSize légende")
	memeCouleur(legende.Instance.TextColor3, Sombre.Couleurs.TexteSecondaire, "légende en couleur secondaire")

	local compteur = UI.Texte({ Parent = zone, Texte = "99", Echelle = true, Taille = UDim2.fromOffset(60, 30) })
	egal(compteur.Instance.TextScaled, true, "Echelle : TextScaled")
	local contrainte: UITextSizeConstraint = deClasse(compteur.Instance, "UITextSizeConstraint")
	egal(contrainte.MinTextSize, math.max(Sombre.TaillesTexte.Min, 9), "MinTextSize")
	egal(contrainte.MaxTextSize, Sombre.TaillesTexte.Corps, "MaxTextSize = taille du style")
	gui:Destroy()
end)

test("Bouton : variantes primaire, secondaire, danger, fantome", function()
	local gui, zone = preparer("Bouton_Variantes")
	local c = Sombre.Couleurs
	local primaire = UI.Bouton({ Parent = zone, Texte = "Jouer" })
	apparenceBouton(primaire.Instance, primaire.Libelle, c.Primaire, 0, c.TexteSurAccent, "primaire")
	local secondaire = UI.Bouton({ Parent = zone, Texte = "Options", Variante = "secondaire" })
	apparenceBouton(secondaire.Instance, secondaire.Libelle, c.SurfaceHaute, 0, c.Texte, "secondaire")
	local danger = UI.Bouton({ Parent = zone, Texte = "Quitter", Variante = "danger" })
	apparenceBouton(danger.Instance, danger.Libelle, c.Danger, 0, c.TexteSurAccent, "danger")
	local fantome = UI.Bouton({ Parent = zone, Texte = "Retour", Variante = "fantome" })
	apparenceBouton(fantome.Instance, fantome.Libelle, c.SurfaceSurvol, 1, c.TexteSecondaire, "fantome")
	egal(primaire.Libelle.Text, "Jouer", "texte du libellé")
	egal(primaire.Instance.Text, "", "zone de clic sans texte")
	egal(primaire.Instance.AutoButtonColor, false, "AutoButtonColor")
	egal(primaire.Instance.Size, UDim2.new(1, 0, 0, Sombre.Dimensions.HauteurBouton), "taille par défaut")
	-- GuiObject? : propriété-référence, nil tant qu'aucun contour n'est posé (l'API la type GuiObject, sans « ? »).
	local contour: GuiObject? = primaire.Instance.SelectionImageObject
	vrai(contour ~= nil, "contour de sélection manette")
	local haptique: HapticEffect = chemin(primaire.Instance, { "Haptique" }, "HapticEffect")
	vrai(primaire.Instance.PressHapticEffect == haptique, "PressHapticEffect")
	local sansVibration = UI.Bouton({ Parent = zone, Texte = "Calme", Haptique = false })
	vrai(sansVibration.Instance:FindFirstChild("Haptique") == nil, "Haptique = false")
	gui:Destroy()
end)

test("Bouton : désactivé, sélectionné, variante, texte, action", function()
	local gui, zone = preparer("Bouton_Etats")
	local c = Sombre.Couleurs
	local b = UI.Bouton({
		Parent = zone,
		Texte = "Acheter",
		Variante = "secondaire",
		Taille = UDim2.fromOffset(200, 48),
	})
	local fond: Frame = chemin(b.Instance, { "Fond" }, "Frame")
	local contour: UIStroke = deClasse(fond, "UIStroke")
	egal(b.EstDesactive(), false, "actif au départ")
	b.DefinirDesactive(true)
	egal(b.EstDesactive(), true, "EstDesactive")
	egal(b.Instance.Interactable, false, "Interactable")
	egal(b.Instance.Selectable, false, "Selectable")
	attendreAnim()
	apparenceBouton(b.Instance, b.Libelle, c.Desactive, 0, c.TexteDesactive, "désactivé")
	b.DefinirDesactive(false)
	attendreAnim()
	apparenceBouton(b.Instance, b.Libelle, c.SurfaceHaute, 0, c.Texte, "réactivé")
	b.DefinirSelectionne(true)
	attendreAnim()
	memeCouleur(contour.Color, c.Accent, "contour sélectionné")
	b.DefinirSelectionne(false)
	attendreAnim()
	memeCouleur(contour.Color, c.Bordure, "contour désélectionné")
	b.DefinirVariante("danger")
	attendreAnim()
	apparenceBouton(b.Instance, b.Libelle, c.Danger, 0, c.TexteSurAccent, "DefinirVariante danger")
	b.DefinirTexte("")
	egal(b.Libelle.Visible, false, "libellé vide masqué")
	b.DefinirTexte("Vendre")
	egal(b.Libelle.Visible, true, "libellé affiché")
	egal(b.Libelle.Text, "Vendre", "DefinirTexte")
	b.DefinirAction(function() end)
	b.DefinirAction(nil)

	local inactif = UI.Bouton({ Parent = zone, Texte = "Bientôt", Desactive = true })
	egal(inactif.EstDesactive(), true, "option Desactive")
	apparenceBouton(inactif.Instance, inactif.Libelle, c.Desactive, 0, c.TexteDesactive, "option Desactive")
	local choisi = UI.Bouton({ Parent = zone, Texte = "Choisi", Variante = "fantome", Selectionne = true })
	memeCouleur(choisi.Libelle.TextColor3, c.Accent, "fantome sélectionné : texte accent")
	gui:Destroy()
end)

test("Bouton : cible tactile minimale et icône seule", function()
	local gui, zone = preparer("Bouton_Taille")
	local petit = UI.Bouton({ Parent = zone, Texte = "x", Taille = UDim2.fromOffset(20, 20) })
	local icone = UI.Bouton({ Parent = zone, Icone = ICONE })
	local hauteur = Sombre.Dimensions.HauteurBouton
	egal(icone.Instance.Size, UDim2.fromOffset(hauteur, hauteur), "icône seule : bouton carré")
	chemin(icone.Instance, { "Fond", "Icone" }, "ImageLabel")
	egal(icone.Libelle.Visible, false, "icône seule : libellé masqué")
	attendreMiseEnPage()
	exigerMiseEnPage(petit.Instance)
	local cible = Sombre.Dimensions.CibleTactile
	local taille = petit.Instance.AbsoluteSize
	vrai(
		taille.X >= cible - 0.5 and taille.Y >= cible - 0.5,
		`AbsoluteSize {taille} ≥ {cible} px malgré Taille 20×20`
	)
	gui:Destroy()
end)

test("BarreProgression : valeur, animation, traînée, texte", function()
	local gui, zone = preparer("Barre_Vie")
	local barre = UI.BarreProgression({ Parent = zone, Type = "vie", Max = 100, Valeur = 100, AfficherTexte = true })
	local remplissage: Frame = chemin(barre.Instance, { "Piste", "Remplissage" }, "Frame")
	local retard: Frame = chemin(barre.Instance, { "Piste", "Retard" }, "Frame")
	local texte: TextLabel = chemin(barre.Instance, { "Valeur" }, "TextLabel")
	egal(barre.Valeur(), 100, "Valeur initiale")
	egal(barre.Max(), 100, "Max initial")
	proche(remplissage.Size.X.Scale, 1, 0.001, "remplissage initial")
	egal(texte.Text, "100/100", "texte initial")
	memeCouleur(remplissage.BackgroundColor3, Sombre.Couleurs.Vie, "couleur vie")
	memeCouleur(retard.BackgroundColor3, Sombre.Couleurs.VieRetard, "couleur de la traînée")

	barre.DefinirValeur(40)
	egal(barre.Valeur(), 40, "Valeur après baisse")
	egal(texte.Text, "40/100", "texte après baisse")
	if not enEdit then
		task.wait(0.15)
		vrai(retard.Size.X.Scale > 0.9, `traînée encore pleine juste après la baisse (obtenu {retard.Size.X.Scale})`)
	end
	attendreAnim(1.1) -- Retard : 0,35 s de délai + 0,45 s
	proche(remplissage.Size.X.Scale, 0.4, 0.01, "remplissage après baisse")
	proche(retard.Size.X.Scale, 0.4, 0.01, "traînée rattrapée")

	barre.DefinirValeur(90)
	if not enEdit then
		local base = Sombre.Couleurs.Vie
		local c = remplissage.BackgroundColor3
		local ecart = math.abs(c.R - base.R) + math.abs(c.G - base.G) + math.abs(c.B - base.B)
		vrai(ecart > 0.05, "éclair de couleur à la hausse")
	end
	attendreAnim(0.6)
	proche(remplissage.Size.X.Scale, 0.9, 0.01, "remplissage après hausse")
	memeCouleur(remplissage.BackgroundColor3, Sombre.Couleurs.Vie, "couleur revenue après l'éclair")
	gui:Destroy()
end)

test("BarreProgression : valeurs limites (bornes, NaN, infini, Max nul)", function()
	local gui, zone = preparer("Barre_Limites")
	local barre = UI.BarreProgression({ Parent = zone, Valeur = 150, Max = 100 })
	local remplissage: Frame = chemin(barre.Instance, { "Piste", "Remplissage" }, "Frame")
	egal(barre.Valeur(), 100, "Valeur initiale > Max bornée")
	proche(remplissage.Size.X.Scale, 1, 0.001, "remplissage initial borné")
	local valeurs: { { number } } = {
		{ -10, 0 },
		{ math.huge * 0, 0 }, -- NaN
		{ math.huge, 0 },
		{ -math.huge, 0 },
		{ 250, 100 },
	}
	for _, paire in valeurs do
		barre.DefinirValeur(paire[1])
		egal(barre.Valeur(), paire[2], `DefinirValeur({paire[1]})`)
	end
	attendreAnim()
	proche(remplissage.Size.X.Scale, 1, 0.01, "remplissage à 250/100")
	barre.DefinirValeur(30, 60)
	egal(barre.Max(), 60, "nouveau Max")
	egal(barre.Valeur(), 30, "Valeur avec nouveau Max")
	attendreAnim()
	proche(remplissage.Size.X.Scale, 0.5, 0.01, "remplissage 30/60")
	barre.DefinirValeur(5, 0)
	egal(barre.Max(), 0, "Max nul")
	egal(barre.Valeur(), 0, "Valeur bornée par Max nul")
	attendreAnim()
	proche(remplissage.Size.X.Scale, 0, 0.01, "remplissage avec Max nul")
	barre.DefinirValeur(5, -3)
	egal(barre.Max(), 0, "Max négatif ramené à 0")
	barre.DefinirValeur(10, math.huge)
	egal(barre.Max(), 0, "Max infini ramené à 0")
	gui:Destroy()
end)

test("BarreProgression : types, Retard, Format", function()
	local gui, zone = preparer("Barre_Types")
	local xp = UI.BarreProgression({ Parent = zone, Type = "xp", Valeur = 40 })
	memeCouleur(chemin(xp.Instance, { "Piste", "Remplissage" }, "Frame").BackgroundColor3, Sombre.Couleurs.Xp, "xp")
	vrai(xp.Instance:FindFirstChild("Retard", true) == nil, "xp : pas de traînée par défaut")
	vrai(xp.Instance:FindFirstChild("Valeur") == nil, "pas de texte sans AfficherTexte")
	local barreChargement = UI.BarreProgression({
		Parent = zone,
		Valeur = 25,
		AfficherTexte = true,
		Retard = true,
		Format = function(valeur: number, max: number): string
			return `{math.round(valeur / max * 100)} %`
		end,
	})
	local remplissage: Frame = chemin(barreChargement.Instance, { "Piste", "Remplissage" }, "Frame")
	memeCouleur(remplissage.BackgroundColor3, Sombre.Couleurs.Chargement, "chargement (type par défaut)")
	chemin(barreChargement.Instance, { "Piste", "Retard" }, "Frame")
	local texte: TextLabel = chemin(barreChargement.Instance, { "Valeur" }, "TextLabel")
	egal(texte.Text, "25 %", "Format personnalisé")
	barreChargement.DefinirValeur(80)
	egal(texte.Text, "80 %", "Format après DefinirValeur")
	local vie = UI.BarreProgression({ Parent = zone, Type = "vie", Retard = false })
	vrai(vie.Instance:FindFirstChild("Retard", true) == nil, "vie avec Retard = false")
	gui:Destroy()
end)

test("Onglets : sélection, pages, rappel, erreurs", function()
	local gui, zone = preparer("Onglets_Test")
	local appels: { string } = {}
	local o = UI.Onglets({
		Parent = zone,
		Onglets = {
			{ Id = "objets", Titre = "Objets" },
			{ Id = "armes", Titre = "Armes" },
			{ Id = "skins", Titre = "Skins" },
		},
		SurSelection = function(id: string)
			table.insert(appels, id)
		end,
	})
	local c = Sombre.Couleurs
	local boutons: Frame = chemin(o.Instance, { "Barre", "Boutons" }, "Frame")
	local libelleObjets: TextLabel = chemin(boutons, { "objets", "Fond", "Libelle" }, "TextLabel")
	local libelleArmes: TextLabel = chemin(boutons, { "armes", "Fond", "Libelle" }, "TextLabel")
	local indicateur: Frame = chemin(o.Instance, { "Barre", "Indicateur" }, "Frame")
	egal(o.Selection(), "objets", "sélection initiale = premier onglet")
	egal(#appels, 0, "SurSelection non appelé pour l'onglet initial")
	egal(o.Page("objets").Visible, true, "page initiale visible")
	egal(o.Page("armes").Visible, false, "autre page masquée")
	attendreAnim() -- l'onglet initial passe à l'accent par une transition
	memeCouleur(libelleObjets.TextColor3, c.Accent, "onglet actif : texte accent")

	o.Selectionner("armes")
	egal(o.Selection(), "armes", "Selection après Selectionner")
	egal(#appels, 1, "SurSelection appelé une fois")
	egal(appels[1], "armes", "id transmis à SurSelection")
	egal(o.Page("armes").Visible, true, "nouvelle page visible")
	egal(o.Page("objets").Visible, false, "ancienne page masquée")
	o.Selectionner("armes")
	egal(#appels, 1, "re-sélection du même onglet sans rappel")
	attendreAnim()
	memeCouleur(libelleArmes.TextColor3, c.Accent, "nouvel onglet actif : texte accent")
	memeCouleur(libelleObjets.TextColor3, c.TexteSecondaire, "ancien onglet : texte secondaire")
	proche(indicateur.Position.X.Scale, 1 / 3, 0.01, "indicateur sous le 2e onglet")
	proche(o.Page("armes").Position.X.Offset, 0, 0.5, "page revenue en place")

	echoue(function()
		o.Selectionner("inconnu")
	end, "Selectionner un id inconnu")
	echoue(function()
		o.Page("inconnu")
	end, "Page d'un id inconnu")
	echoue(function()
		UI.Onglets({ Onglets = {} })
	end, "aucun onglet")
	echoue(function()
		UI.Onglets({ Onglets = { { Id = "a", Titre = "A" }, { Id = "a", Titre = "B" } } })
	end, "id en double")
	local initial = UI.Onglets({
		Parent = zone,
		Onglets = { { Id = "a", Titre = "A" }, { Id = "b", Titre = "B" } },
		Selection = "b",
	})
	egal(initial.Selection(), "b", "option Selection")
	o.Detruire()
	vrai(o.Instance.Parent == nil, "Detruire")
	gui:Destroy()
end)

test("Fenetre : ouverture, fermeture, rappels, titre", function()
	local ouvertures, fermetures = 0, 0
	local f = UI.Fenetre({
		Titre = "Boutique",
		Nom = "Fenetre_Test",
		MasquerControlesTactiles = false,
		SurOuverture = function()
			ouvertures += 1
		end,
		SurFermeture = function()
			fermetures += 1
		end,
	})
	local voileGui: ScreenGui = chemin(dossier, { "Fenetre_Test_Voile" }, "ScreenGui")
	local voile: TextButton = chemin(voileGui, { "Voile" }, "TextButton")
	vrai(f.Ecran.Parent == dossier, "ScreenGui de la fenêtre dans le parent par défaut")
	egal(voileGui.ScreenInsets, Enum.ScreenInsets.None, "voile plein écran")
	egal(f.Ecran.ScreenInsets, Enum.ScreenInsets.CoreUISafeInsets, "panneau dans la zone sûre")
	vrai(f.Contenu.Parent == f.Instance, "Contenu dans le panneau")
	egal(f.EstOuverte(), false, "fermée au départ")
	egal(f.Ecran.Enabled, false, "écran masqué au départ")

	f.Ouvrir()
	egal(f.EstOuverte(), true, "EstOuverte après Ouvrir")
	egal(ouvertures, 1, "SurOuverture")
	egal(f.Ecran.Enabled, true, "écran affiché")
	egal(voileGui.Enabled, true, "voile affiché")
	egal(voile.Visible, true, "voile visible (Modal)")
	f.Ouvrir()
	egal(ouvertures, 1, "Ouvrir deux fois : un seul rappel")
	attendreAnim()
	local echelle: UIScale = deClasse(f.Instance, "UIScale")
	proche(echelle.Scale, 1, 0.01, "panneau à 100 % après l'ouverture")
	proche(voile.BackgroundTransparency, Sombre.Transparences.Voile * GuiService.PreferredTransparency, 0.02, "voile")

	f.DefinirTitre("Magasin")
	egal(chemin(f.Instance, { "Entete", "Titre" }, "TextLabel").Text, "Magasin", "DefinirTitre")
	f.Fermer()
	egal(f.EstOuverte(), false, "EstOuverte après Fermer")
	egal(fermetures, 1, "SurFermeture")
	attendreAnim()
	egal(f.Ecran.Enabled, false, "écran masqué après la fermeture")
	egal(voileGui.Enabled, false, "voile masqué après la fermeture")
	f.Basculer()
	egal(f.EstOuverte(), true, "Basculer ouvre")
	f.Basculer()
	egal(f.EstOuverte(), false, "Basculer ferme")
	egal(fermetures, 2, "SurFermeture via Basculer")
	f.Detruire()
	vrai(f.Ecran.Parent == nil, "Detruire : écran retiré")
	vrai(voileGui.Parent == nil, "Detruire : voile retiré")

	local deja = UI.Fenetre({
		Titre = "Ouverte",
		Nom = "Fenetre_Ouverte",
		Ouverte = true,
		MasquerControlesTactiles = false,
	})
	egal(deja.EstOuverte(), true, "option Ouverte")
	egal(deja.Ecran.Enabled, true, "option Ouverte : écran affiché")
	deja.Detruire()
end)

test("Fenetre : empilement (DisplayOrder)", function()
	local f1 = UI.Fenetre({ Titre = "Un", Nom = "Fenetre_Un", MasquerControlesTactiles = false })
	local f2 = UI.Fenetre({ Titre = "Deux", Nom = "Fenetre_Deux", MasquerControlesTactiles = false })
	f1.Ouvrir()
	f2.Ouvrir()
	local v1: ScreenGui = chemin(dossier, { "Fenetre_Un_Voile" }, "ScreenGui")
	local v2: ScreenGui = chemin(dossier, { "Fenetre_Deux_Voile" }, "ScreenGui")
	vrai(v2.DisplayOrder > v1.DisplayOrder, `dernière ouverte devant ({v2.DisplayOrder} > {v1.DisplayOrder})`)
	egal(f2.Ecran.DisplayOrder, v2.DisplayOrder + 1, "panneau juste devant son voile")
	vrai(v1.DisplayOrder >= 20 and v2.DisplayOrder + 1 <= 29, "couche modale (20 à 29)")
	f1.Detruire()
	f2.Detruire()
end)

test("Fenetre : contrôles tactiles masqués puis restaurés", function()
	if enEdit then
		ignorer("contrôles tactiles : non masqués en aperçu Edit (lancer en Client)")
	end
	local avant = GuiService.TouchControlsEnabled
	local f = UI.Fenetre({ Titre = "Tactile", Nom = "Fenetre_Tactile" })
	f.Ouvrir()
	egal(GuiService.TouchControlsEnabled, false, "contrôles tactiles masqués pendant l'ouverture")
	f.Fermer()
	egal(GuiService.TouchControlsEnabled, avant, "contrôles tactiles restaurés à la fermeture")
	f.Ouvrir()
	f.Detruire()
	egal(GuiService.TouchControlsEnabled, avant, "contrôles tactiles restaurés par Detruire")
end)

test("Notification : pile, maximum par coin, Fermer, Detruire", function()
	local notifications = {}
	for i = 1, 5 do
		table.insert(notifications, UI.Notification({ Texte = `Message {i}`, Duree = 0 }))
	end
	local ecran: ScreenGui = chemin(dossier, { "KitUI_Notifications" }, "ScreenGui")
	egal(ecran.DisplayOrder, 30, "couche notification")
	local pile: Frame = chemin(ecran, { "Pile_hautDroite" }, "Frame")
	attendreAnim(0.8) -- sortie 0,18 s + repli 0,16 s de la plus ancienne
	local maximum = Sombre.Dimensions.NotificationsMax
	egal(compterNotifications(pile), maximum, "notifications visibles par coin")
	vrai(notifications[1].Instance.Parent == nil, "la plus ancienne est partie")
	vrai(notifications[5].Instance.Parent == pile, "la plus récente est dans la pile")
	notifications[5].Fermer()
	attendreAnim(0.8)
	vrai(notifications[5].Instance.Parent == nil, "Fermer : détruite après l'animation de sortie")
	notifications[4].Detruire()
	vrai(notifications[4].Instance.Parent == nil, "Detruire : immédiat")
	for _, n in notifications do
		n.Detruire()
	end
	egal(compterNotifications(pile), 0, "pile vide après Detruire")

	local bas = UI.Notification({ Texte = "En bas", Coin = "bas", Duree = 0 })
	chemin(ecran, { "Pile_bas" }, "Frame")
	vrai(bas.Instance.Parent == ecran:FindFirstChild("Pile_bas"), "coin bas")
	bas.Detruire()
end)

test("Notification : fermeture automatique, types, titre", function()
	local c = Sombre.Couleurs
	local n = UI.Notification({ Titre = "Bravo", Texte = "Objet obtenu", Type = "succes", Duree = 0.3 })
	local carte: TextButton = chemin(n.Instance, { "Carte" }, "TextButton")
	memeCouleur(deClasse(carte, "UIStroke").Color, c.Succes, "contour succès")
	memeCouleur(chemin(carte, { "Titre" }, "TextLabel").TextColor3, c.Succes, "titre succès")
	memeCouleur(chemin(carte, { "Texte" }, "TextLabel").TextColor3, c.Texte, "texte principal")
	memeCouleur(carte.BackgroundColor3, c.Surface, "fond surface")
	local erreur = UI.Notification({ Texte = "Échec", Type = "erreur", Duree = 0 })
	memeCouleur(deClasse(chemin(erreur.Instance, { "Carte" }, "TextButton"), "UIStroke").Color, c.Erreur, "erreur")
	vrai(chemin(erreur.Instance, { "Carte" }, "TextButton"):FindFirstChild("Titre") == nil, "pas de titre sans option")
	erreur.Detruire()
	task.wait(1.2) -- Duree 0,3 s + sortie + repli
	vrai(n.Instance.Parent == nil, "fermée automatiquement après Duree")
end)

test("Grille : ajout, quantité, sélection, retrait, vidage", function()
	local gui, zone = preparer("Grille_Test")
	local c = Sombre.Couleurs
	local selections: { string } = {}
	local g = UI.Grille({
		Parent = zone,
		Taille = UDim2.fromOffset(400, 300),
		Colonnes = 3,
		TexteVide = "Inventaire vide",
		SurSelection = function(id: string)
			table.insert(selections, id)
		end,
	})
	local vide: TextLabel = chemin(g.Instance, { "Vide" }, "TextLabel")
	egal(g.Nombre(), 0, "grille vide au départ")
	egal(vide.Visible, true, "TexteVide affiché")
	local epee = g.Ajouter({ Id = "epee", Texte = "Épée", Quantite = 3 })
	local bouclier = g.Ajouter({ Id = "bouclier", Texte = "Bouclier" })
	local potion = g.Ajouter({ Texte = "Potion" })
	egal(g.Nombre(), 3, "Nombre après 3 ajouts")
	egal(vide.Visible, false, "TexteVide masqué")
	egal(potion.Id, "Cellule3", "id par défaut")
	vrai(epee.Instance.Parent == g.Defilement, "cellule dans le ScrollingFrame")
	local badge: TextLabel = chemin(epee.Instance, { "Fond", "Quantite" }, "TextLabel")
	egal(badge.Visible, true, "badge pour Quantite 3")
	egal(badge.Text, "x3", "texte du badge")
	epee.DefinirQuantite(1)
	egal(badge.Visible, false, "badge masqué pour 1")
	epee.DefinirQuantite(12.7)
	egal(badge.Text, "x12", "quantité arrondie vers le bas")
	echoue(function()
		g.Ajouter({ Id = "epee" })
	end, "id déjà présent")
	egal(g.Nombre(), 3, "Nombre inchangé après un ajout refusé")
	vrai(g.Obtenir("bouclier") == bouclier, "Obtenir")
	vrai(g.Obtenir("absent") == nil, "Obtenir un id absent")

	g.Selectionner("bouclier")
	egal(g.Selection(), "bouclier", "Selection")
	attendreAnim()
	local contour: UIStroke = deClasse(chemin(bouclier.Instance, { "Fond" }, "Frame"), "UIStroke")
	memeCouleur(contour.Color, c.Accent, "contour de la cellule sélectionnée")
	proche(contour.Thickness, Sombre.Dimensions.ContourSelection, 0.01, "épaisseur du contour sélectionné")
	echoue(function()
		g.Selectionner("absent")
	end, "Selectionner une cellule inconnue")
	g.Selectionner(nil)
	egal(g.Selection(), nil, "Selectionner(nil)")
	g.Selectionner("bouclier")
	g.Retirer("bouclier")
	egal(g.Nombre(), 2, "Nombre après Retirer")
	egal(g.Selection(), nil, "sélection effacée avec la cellule")
	vrai(bouclier.Instance.Parent == nil, "cellule retirée détruite")
	g.Retirer("absent") -- sans erreur

	attendreMiseEnPage()
	local grille: UIGridLayout = deClasse(g.Defilement, "UIGridLayout")
	if miseEnPageCalculee(g.Defilement) then
		-- 3 colonnes : (400 - barre 6 - marges 2 × 4 - 2 espaces × 8) / 3 = 123 px.
		proche(grille.CellSize.X.Offset, 123, 1.5, "largeur des cellules (3 colonnes)")
	end
	g.Vider()
	egal(g.Nombre(), 0, "Vider")
	egal(vide.Visible, true, "TexteVide après Vider")
	vrai(epee.Instance.Parent == nil, "cellules détruites par Vider")
	egal(#selections, 0, "SurSelection seulement au clic")
	gui:Destroy()
end)

test("Creer, Appliquer, Nettoyeur, Anim", function()
	local gui, zone = preparer("Outils_Test")
	local cadre = UI.Creer("Frame", { Name = "Carte", BackgroundTransparency = 1, Parent = zone }, {
		UI.Creer("UICorner", { CornerRadius = UDim.new(0, 4) }),
	})
	vrai(cadre.Parent == zone, "Creer : Parent posé")
	egal(cadre.Name, "Carte", "Creer : propriétés")
	deClasse(cadre, "UICorner")
	echoue(function()
		UI.Creer("Frame", { ProprieteInexistante = 1 })
	end, "Creer : propriété inconnue")
	local libelle = UI.Appliquer(Instance.new("TextLabel"), { Text = "A", Parent = zone })
	egal(libelle.Text, "A", "Appliquer")
	vrai(libelle.Parent == zone, "Appliquer : Parent")
	echoue(function()
		UI.Appliquer(5 :: any, {})
	end, "Appliquer sur une non-instance")

	local nettoyeur = UI.Nettoyeur()
	local appelee = false
	local temporaire = nettoyeur.Ajouter(Instance.new("Frame"))
	temporaire.Parent = zone
	nettoyeur.Ajouter(function()
		appelee = true
	end)
	local connexion = nettoyeur.Connecter(zone.ChildAdded, function() end)
	nettoyeur.Nettoyer()
	vrai(temporaire.Parent == nil, "Nettoyeur : instance détruite")
	egal(appelee, true, "Nettoyeur : fonction appelée")
	egal(connexion.Connected, false, "Nettoyeur : connexion coupée")

	local cible = Instance.new("Frame")
	cible.Parent = zone
	vrai(UI.Anim.Jouer(cible, TweenInfo.new(0), { BackgroundTransparency = 0.5 }) == nil, "durée nulle : pas de tween")
	proche(cible.BackgroundTransparency, 0.5, 0.001, "durée nulle : valeur posée")
	local piste = UI.Anim.Piste()
	local premier = piste.Jouer(cible, TweenInfo.new(0.3), { BackgroundTransparency = 1 })
	piste.Jouer(cible, TweenInfo.new(0.3), { BackgroundTransparency = 0 })
	if premier then
		egal(premier.PlaybackState, Enum.PlaybackState.Cancelled, "Piste : tween précédent annulé")
	elseif not enEdit then
		error("Piste.Jouer : tween attendu en Client", 0)
	end
	piste.Arreter()
	gui:Destroy()
end)

test("Thème : DefinirTheme repeint l'UI vivante, thème perso, erreurs", function()
	local gui, zone = preparer("Theme_Test")
	local p = UI.Panneau({ Parent = zone, Taille = UDim2.fromOffset(200, 100) })
	local t = UI.Texte({ Parent = zone, Texte = "Texte" })
	local b = UI.Bouton({ Parent = zone, Texte = "OK" })
	local barre = UI.BarreProgression({ Parent = zone, Type = "xp", Valeur = 50 })
	local fond: Frame = chemin(b.Instance, { "Fond" }, "Frame")
	local piste: Frame = chemin(barre.Instance, { "Piste" }, "Frame")
	local remplissage: Frame = chemin(piste, { "Remplissage" }, "Frame")
	egal(UI.Theme.Actuel().Nom, "sombre", "thème initial")

	UI.DefinirTheme("clair")
	local c = Clair.Couleurs
	egal(UI.Theme.Actuel().Nom, "clair", "Actuel après DefinirTheme")
	memeCouleur(p.Instance.BackgroundColor3, c.Surface, "clair : panneau")
	memeCouleur(t.Instance.TextColor3, c.Texte, "clair : texte")
	memeCouleur(fond.BackgroundColor3, c.Primaire, "clair : bouton")
	memeCouleur(b.Libelle.TextColor3, c.TexteSurAccent, "clair : libellé du bouton")
	memeCouleur(piste.BackgroundColor3, c.Piste, "clair : piste de barre")
	memeCouleur(remplissage.BackgroundColor3, c.Xp, "clair : remplissage xp")

	local violet = Color3.fromRGB(200, 30, 160)
	local perso = UI.Theme.Creer(UI.Theme.Sombre, { Couleurs = { Primaire = violet } }, "TestPerso")
	egal(perso.Nom, "TestPerso", "nom du thème perso")
	memeCouleur(perso.Couleurs.Surface, Sombre.Couleurs.Surface, "jetons non surchargés copiés")
	egal(table.isfrozen(perso), true, "thème perso figé")
	UI.DefinirTheme(perso)
	memeCouleur(fond.BackgroundColor3, violet, "perso : bouton")
	memeCouleur(p.Instance.BackgroundColor3, Sombre.Couleurs.Surface, "perso : panneau")

	echoue(function()
		UI.DefinirTheme("inconnu" :: any)
	end, "thème inconnu")
	echoue(function()
		UI.DefinirTheme({ Nom = "incomplet" } :: any)
	end, "thème incomplet")
	echoue(function()
		UI.Theme.Creer(UI.Theme.Sombre, { Couleurs = { Inexistante = violet } })
	end, "jeton inconnu")
	echoue(function()
		UI.Theme.Creer(UI.Theme.Sombre, { Couleurs = { Primaire = 5 } })
	end, "jeton de mauvais type")

	UI.DefinirTheme("sombre")
	memeCouleur(fond.BackgroundColor3, Sombre.Couleurs.Primaire, "retour au sombre")
	local appels = 0
	local desinscrire = UI.Theme.Suivre(function()
		appels += 1
	end)
	egal(appels, 1, "Suivre appelle tout de suite")
	UI.DefinirTheme("clair")
	egal(appels, 2, "Suivre appelé au changement")
	desinscrire()
	UI.DefinirTheme("sombre")
	egal(appels, 2, "plus d'appel après la désinscription")
	b.Detruire()
	UI.DefinirTheme("clair") -- composant détruit : aucun rappel ne doit lever d'erreur
	UI.DefinirTheme("sombre")
	gui:Destroy()
end)

test("Contraste : paires connues", function()
	local blanc, noir = Color3.new(1, 1, 1), Color3.new(0, 0, 0)
	proche(UI.Contraste(blanc, noir), 21, 0.01, "blanc / noir")
	proche(UI.Contraste(noir, blanc), 21, 0.01, "symétrie")
	proche(UI.Contraste(blanc, blanc), 1, 1e-6, "couleur identique")
	-- #767676 : gris le plus clair à 4,5:1 sur blanc (référence WCAG courante : 4,54).
	proche(UI.Contraste(Color3.fromRGB(118, 118, 118), blanc), 4.54, 0.02, "#767676 / blanc")
	proche(UI.Contraste(Color3.fromRGB(150, 150, 150), blanc), 2.96, 0.03, "#969696 / blanc")
end)

test("Audit : défauts connus détectés", function()
	local ecran = UI.Ecran({ Nom = "Audit_Defauts" })
	local fond = Instance.new("Frame")
	fond.Name = "FondBlanc"
	fond.BackgroundColor3 = Color3.new(1, 1, 1)
	fond.BackgroundTransparency = 0
	fond.Position = UDim2.fromOffset(40, 80)
	fond.Size = UDim2.fromOffset(400, 200)
	fond.Parent = ecran.Instance
	local function libelle(nom: string, texte: string, couleur: Color3, taille: number, y: number)
		local l = Instance.new("TextLabel")
		l.Name = nom
		l.Text = texte
		l.TextColor3 = couleur
		l.TextSize = taille
		l.BackgroundTransparency = 1
		l.Position = UDim2.fromOffset(10, y)
		l.Size = UDim2.fromOffset(360, 40)
		l.Parent = fond
	end
	libelle("LibelleGris", "Gris pâle", Color3.fromRGB(150, 150, 150), 16, 0)
	libelle("LibelleMinuscule", "minuscule", Color3.new(0, 0, 0), 6, 50)
	local petit = Instance.new("TextButton")
	petit.Name = "PetitBouton"
	petit.Text = "OK"
	petit.TextColor3 = Color3.new(0, 0, 0)
	petit.BackgroundColor3 = Color3.new(1, 1, 1)
	petit.Position = UDim2.fromOffset(10, 120)
	petit.Size = UDim2.fromOffset(20, 20)
	petit.Parent = fond
	attendreMiseEnPage()
	exigerMiseEnPage(fond)
	local problemes = UI.Audit(ecran.Instance)
	contient(problemes, { "LibelleGris", "contraste" }, "contraste insuffisant")
	contient(problemes, { "LibelleMinuscule", "(< 9)" }, "texte trop petit")
	contient(problemes, { "PetitBouton", "< 44 px" }, "bouton trop petit")
	local stricts = UI.Audit(ecran.Instance, { CibleMin = 10, ContrasteMin = 2 })
	for _, ligne in stricts do
		local cible = string.find(ligne, "PetitBouton", 1, true) and string.find(ligne, "cible", 1, true)
		vrai(not cible, `CibleMin = 10 : {ligne}`)
		vrai(string.find(ligne, "contraste", 1, true) == nil, `ContrasteMin = 2 : {ligne}`)
	end
	ecran.Detruire()
end)

test("Detruire : aucune instance laissée (appel direct et destruction externe)", function()
	local gui, zone = preparer("Nettoyage_Test")
	local cadre = Instance.new("Frame")
	cadre.Name = "Conteneur"
	cadre.Size = UDim2.fromOffset(400, 400)
	cadre.BackgroundTransparency = 1
	cadre.Parent = zone
	local sousDossier = Instance.new("Folder")
	sousDossier.Name = "Ecrans"
	sousDossier.Parent = dossier
	local fabriques: { Fabrique } = {
		{
			nom = "Ecran",
			creer = function(_: Frame, d: Folder): (Instance, () -> ())
				local h = UI.Ecran({ Nom = "E", Parent = d })
				return h.Instance, h.Detruire
			end,
		},
		{
			nom = "Panneau",
			creer = function(f: Frame, _: Folder): (Instance, () -> ())
				local h = UI.Panneau({ Parent = f, Titre = "T", Ombre = true, Disposition = "verticale" })
				return h.Instance, h.Detruire
			end,
		},
		{
			nom = "Texte",
			creer = function(f: Frame, _: Folder): (Instance, () -> ())
				local h = UI.Texte({ Parent = f, Texte = "T", Echelle = true })
				return h.Instance, h.Detruire
			end,
		},
		{
			nom = "Bouton",
			creer = function(f: Frame, _: Folder): (Instance, () -> ())
				local h = UI.Bouton({ Parent = f, Texte = "T", Icone = ICONE })
				return h.Instance, h.Detruire
			end,
		},
		{
			nom = "BarreProgression",
			creer = function(f: Frame, _: Folder): (Instance, () -> ())
				local h = UI.BarreProgression({ Parent = f, Type = "vie", Valeur = 50, AfficherTexte = true })
				h.DefinirValeur(20) -- tweens en cours au moment de la destruction
				return h.Instance, h.Detruire
			end,
		},
		{
			nom = "Onglets",
			creer = function(f: Frame, _: Folder): (Instance, () -> ())
				local h = UI.Onglets({ Parent = f, Onglets = { { Id = "a", Titre = "A" }, { Id = "b", Titre = "B" } } })
				h.Selectionner("b")
				return h.Instance, h.Detruire
			end,
		},
		{
			nom = "Grille",
			creer = function(f: Frame, _: Folder): (Instance, () -> ())
				local h = UI.Grille({ Parent = f, TexteVide = "Vide" })
				h.Ajouter({ Id = "a", Texte = "A", Quantite = 2 })
				h.Ajouter({ Id = "b", Texte = "B" })
				h.Selectionner("a")
				return h.Instance, h.Detruire
			end,
		},
		{
			nom = "Fenetre",
			creer = function(_: Frame, d: Folder): (Instance, () -> ())
				local h = UI.Fenetre({ Titre = "T", Nom = "F", Parent = d, MasquerControlesTactiles = false })
				h.Ouvrir()
				return h.Ecran, h.Detruire
			end,
		},
	}
	local function vide(quoi: string)
		local restants = #cadre:GetDescendants() + #sousDossier:GetDescendants()
		egal(restants, 0, `{quoi} : instances restantes`)
	end
	for _, fabrique in fabriques do
		local instance, detruire = fabrique.creer(cadre, sousDossier)
		vrai(instance.Parent ~= nil, `{fabrique.nom} : créé et parenté`)
		detruire()
		vrai(instance.Parent == nil, `{fabrique.nom} : Detruire retire l'instance`)
		vide(`{fabrique.nom} après Detruire`)
		detruire() -- idempotent
		local autre, detruireAutre = fabrique.creer(cadre, sousDossier)
		autre:Destroy()
		task.wait() -- Destroying peut être différé (SignalBehavior Deferred)
		vide(`{fabrique.nom} après destruction externe`)
		detruireAutre()
	end
	sousDossier:Destroy()
	gui:Destroy()
end)

test("HUD composé : construction et audit (contraste, cibles, débordement)", function()
	local hud = UI.Ecran({ Nom = "HUD_Test" })
	local carte = UI.Panneau({
		Parent = hud.Instance,
		Nom = "CarteJoueur",
		Titre = "Joueur",
		Position = UDim2.fromOffset(16, 16),
		Taille = UDim2.fromOffset(300, 0),
		TailleAuto = true,
		Ombre = true,
		Disposition = "verticale",
		Espacement = "S",
	})
	UI.Texte({ Parent = carte.Contenu, Texte = "Niveau 7", Style = "legende", Ordre = 1 })
	local vie = UI.BarreProgression({
		Parent = carte.Contenu,
		Type = "vie",
		Max = 100,
		Valeur = 100,
		AfficherTexte = true,
		Ordre = 2,
	})
	vie.DefinirValeur(75)
	UI.BarreProgression({ Parent = carte.Contenu, Type = "xp", Valeur = 40, Ordre = 3 })
	local rangee = UI.Creer("Frame", {
		Name = "Actions",
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -24),
		Size = UDim2.fromOffset(480, 48),
		Parent = hud.Instance,
	}, {
		UI.Creer("UIListLayout", {
			FillDirection = Enum.FillDirection.Horizontal,
			HorizontalAlignment = Enum.HorizontalAlignment.Center,
			Padding = UDim.new(0, 12),
			SortOrder = Enum.SortOrder.LayoutOrder,
		}),
	})
	local taille = UDim2.fromOffset(148, 48)
	UI.Bouton({ Parent = rangee, Texte = "Jouer", Taille = taille, Ordre = 1 })
	UI.Bouton({ Parent = rangee, Texte = "Options", Variante = "secondaire", Taille = taille, Ordre = 2 })
	UI.Bouton({ Parent = rangee, Texte = "Quitter", Variante = "danger", Taille = taille, Ordre = 3 })
	local notification =
		UI.Notification({ Titre = "Quête terminée", Texte = "+50 pièces", Type = "succes", Duree = 0 })
	attendreAnim(0.8)
	attendreMiseEnPage()
	if not GARDER_HUD then
		exigerMiseEnPage(carte.Instance)
	end

	local problemes: { string } = {}
	local racines: { Instance } = { hud.Instance, chemin(dossier, { "KitUI_Notifications" }, "ScreenGui") }
	for _, racine in racines do
		for _, ligne in UI.Audit(racine) do
			local grave = string.find(ligne, "contraste", 1, true)
				or string.find(ligne, "cible", 1, true)
				or string.find(ligne, "dépasse", 1, true)
			if grave then
				table.insert(problemes, ligne)
			end
		end
	end
	if not GARDER_HUD then
		notification.Detruire()
		hud.Detruire()
	end
	if #problemes > 0 then
		error(`audit : {table.concat(problemes, " | ")}`, 0)
	end
end)

-- ===== Exécution =====

local reussis, total = 0, 0
local echecs: { string } = {}
local ignores: { string } = {}
for _, c in cas do
	-- Fonction anonyme : pcall(c.fn) n'aurait qu'une valeur pour le vérificateur (fn : () -> ()).
	local ok, erreur = pcall(function()
		c.fn()
	end)
	if ok then
		reussis += 1
		total += 1
	elseif type(erreur) == "table" and type(erreur.ignore) == "string" then
		table.insert(ignores, `{c.nom} ({erreur.ignore})`)
	else
		total += 1
		table.insert(echecs, `- {c.nom} : {tostring(erreur)}`)
	end
	-- Chaque cas repart du thème sombre, même après un échec au milieu du test de thème.
	pcall(function()
		UI.DefinirTheme("sombre")
	end)
end

-- Nettoyage, même après des échecs : état global restauré, dossier détruit (sauf HUD gardé pour la capture).
pcall(function()
	if not enEdit and GuiService.TouchControlsEnabled ~= controlesAvant then
		GuiService.TouchControlsEnabled = controlesAvant
	end
	if enEdit then
		UI.ModeApercu(false)
	end
	UI.DefinirParent(nil)
end)
if not GARDER_HUD then
	dossier:Destroy()
end
clone:Destroy()

local entete = `TestUI : {reussis}/{total} OK`
if #ignores > 0 then
	entete ..= ` (ignorés : {table.concat(ignores, " ; ")})`
end
if GARDER_HUD then
	entete ..= " — HUD gardé pour screen_capture : relancer avec GARDER_HUD = false pour nettoyer"
end
table.insert(echecs, 1, entete)
return table.concat(echecs, "\n")
