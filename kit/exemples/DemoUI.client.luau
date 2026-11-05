--!strict
-- Démo client du kit UI : HUD (barre de vie liée au Humanoid), bouton « Inventaire » qui ouvre une Fenetre
-- (Onglets : Grille d'objets, quête avec barre d'XP, options dont le changement de thème), notifications.
-- Copier dans jeux/<Jeu>/ReplicatedStorage/DemoUI.client.luau (Script RunContext Client : doc scripting/locations.md).
-- Marche aussi dans StarterPlayerScripts grâce au garde ci-dessous. Prérequis : jeux/<Jeu>/ReplicatedStorage/Kit/UI.
-- Inventaire : bouton à droite, touche B ou bouton Y (manette). Retirer avant publication.
-- Démo 100 % locale : objets et XP factices. En jeu, le serveur possède inventaire et XP (attributs répliqués ou
-- remotes) ; l'UI affiche ce qu'il réplique et n'envoie que des intentions validées côté serveur.

local ContextActionService = game:GetService("ContextActionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

-- Un Script RunContext Client placé dans un conteneur Starter s'exécute deux fois (original + copie) :
-- l'original s'arrête ici ; la copie, sous le joueur ou son personnage, continue.
if
	script:FindFirstAncestorOfClass("StarterPlayer")
	or script:FindFirstAncestorOfClass("StarterGui")
	or script:FindFirstAncestorOfClass("StarterPack")
then
	return
end

-- Chemin sans « :: ModuleScript » : luau-lsp ne résout pas un require dont l'argument est casté (type du module
-- perdu, « Unknown require » en strict), et ce cast est inutile (require est typé require(target: any)).
local UI = require(ReplicatedStorage:WaitForChild("Kit"):WaitForChild("UI"))

local joueur = Players.LocalPlayer
local theme = UI.Theme.Actuel()
local marge: number = theme.Espacements.L

-- Images des objets : ids à renseigner (search_asset / insert_asset du MCP Studio), sinon cellules texte seul.
-- Exemple : IMAGES.potion = "rbxassetid://<id>"
local IMAGES: { [string]: string } = {}

local OBJETS = {
	{ Id = "epee", Texte = "Épée", Quantite = 1 },
	{ Id = "bouclier", Texte = "Bouclier", Quantite = 1 },
	{ Id = "potion", Texte = "Potion", Quantite = 5 },
	{ Id = "pomme", Texte = "Pomme", Quantite = 12 },
	{ Id = "cle", Texte = "Clé", Quantite = 2 },
	{ Id = "carte", Texte = "Carte", Quantite = 1 },
	{ Id = "torche", Texte = "Torche", Quantite = 3 },
	{ Id = "corde", Texte = "Corde", Quantite = 1 },
	{ Id = "gemme", Texte = "Gemme", Quantite = 7 },
	{ Id = "parchemin", Texte = "Parchemin", Quantite = 4 },
	{ Id = "arc", Texte = "Arc", Quantite = 1 },
	{ Id = "fleche", Texte = "Flèche", Quantite = 40 },
}

-- ===== HUD =====

local hud = UI.Ecran({ Nom = "DemoHUD", Couche = "hud" })

-- Bas-centre : les coins bas sont pris par le stick et le saut sur mobile.
local carteVie = UI.Panneau({
	Nom = "CarteVie",
	Parent = hud.Instance,
	Taille = UDim2.fromScale(0.34, 0),
	PointAncrage = Vector2.new(0.5, 1),
	Position = UDim2.new(0.5, 0, 1, -marge),
	TailleAuto = true,
	TailleMax = Vector2.new(420, math.huge),
	Marge = "M",
	Disposition = "verticale",
	Espacement = "XS",
	Ombre = true,
})
UI.Texte({ Parent = carteVie.Contenu, Texte = "Vie", Style = "legende", Ordre = 1 })
local barreVie = UI.BarreProgression({
	Parent = carteVie.Contenu,
	Type = "vie",
	Valeur = 100,
	Max = 100,
	AfficherTexte = true,
	Ordre = 2,
})

-- Bord droit, mi-hauteur : atteignable au pouce, loin du saut.
local boutonInventaire = UI.Bouton({
	Nom = "Inventaire",
	Parent = hud.Instance,
	Texte = "Inventaire",
	Taille = UDim2.fromOffset(176, theme.Dimensions.HauteurBouton),
	PointAncrage = Vector2.new(1, 0.5),
	Position = UDim2.new(1, -marge, 0.5, 0),
})

-- ===== Fenêtre d'inventaire =====

local fenetre = UI.Fenetre({ Nom = "DemoInventaire", Titre = "Inventaire" })
boutonInventaire.DefinirAction(fenetre.Basculer)

local onglets = UI.Onglets({
	Parent = fenetre.Contenu,
	Onglets = {
		{ Id = "objets", Titre = "Objets" },
		{ Id = "quetes", Titre = "Quêtes" },
		{ Id = "options", Titre = "Options" },
	},
})

local grille = UI.Grille({
	Parent = onglets.Page("objets"),
	TexteVide = "Inventaire vide",
	SurSelection = function(id: string)
		UI.Notification({ Texte = `Sélection : {id}`, Duree = 2 })
	end,
})

local function remplirInventaire()
	grille.Vider()
	for _, objet in OBJETS do
		grille.Ajouter({
			Id = objet.Id,
			Texte = objet.Texte,
			Quantite = objet.Quantite,
			Image = IMAGES[objet.Id],
		})
	end
end
remplirInventaire()

-- Quêtes : texte riche + barre d'XP.
local pageQuetes = UI.Panneau({
	Parent = onglets.Page("quetes"),
	Fond = "aucun",
	Bordure = false,
	Marge = "S",
	Disposition = "verticale",
	TailleAuto = true,
})
UI.Texte({
	Parent = pageQuetes.Contenu,
	Texte = "<b>Chasseur de slimes</b> : 4 sur 10 vaincus",
	RichText = true,
	Ordre = 1,
})
local barreXp = UI.BarreProgression({
	Parent = pageQuetes.Contenu,
	Type = "xp",
	Valeur = 40,
	Max = 100,
	AfficherTexte = true,
	Ordre = 2,
})
UI.Bouton({
	Parent = pageQuetes.Contenu,
	Texte = "Gagner 15 XP (démo)",
	Variante = "secondaire",
	Ordre = 3,
	SurActivation = function()
		local valeur = barreXp.Valeur() + 15
		if valeur >= barreXp.Max() then
			barreXp.DefinirValeur(valeur - barreXp.Max())
			UI.Notification({
				Titre = "Niveau supérieur !",
				Texte = "En jeu, le serveur attribue l'XP.",
				Type = "succes",
			})
		else
			barreXp.DefinirValeur(valeur)
		end
	end,
})

-- Options : thème, vider / remplir.
local pageOptions = UI.Panneau({
	Parent = onglets.Page("options"),
	Fond = "aucun",
	Bordure = false,
	Marge = "S",
	Disposition = "verticale",
	TailleAuto = true,
})
local boutonTheme = UI.Bouton({
	Parent = pageOptions.Contenu,
	Texte = "Passer au thème clair",
	Variante = "secondaire",
	Ordre = 1,
})
boutonTheme.DefinirAction(function()
	local versClair = UI.Theme.Actuel().Nom ~= "clair"
	UI.DefinirTheme(if versClair then "clair" else "sombre")
	boutonTheme.DefinirTexte(if versClair then "Passer au thème sombre" else "Passer au thème clair")
end)
UI.Bouton({
	Parent = pageOptions.Contenu,
	Texte = "Vider l'inventaire",
	Variante = "danger",
	Ordre = 2,
	SurActivation = function()
		grille.Vider()
		UI.Notification({ Texte = "Inventaire vidé (démo locale).", Type = "erreur" })
	end,
})
UI.Bouton({
	Parent = pageOptions.Contenu,
	Texte = "Remplir l'inventaire",
	Variante = "fantome",
	Ordre = 3,
	SurActivation = function()
		remplirInventaire()
		UI.Notification({ Texte = "Inventaire rempli.", Type = "succes" })
	end,
})

-- Raccourcis : B (clavier) ou Y (manette). Pas I ni O : zoom caméra par défaut.
ContextActionService:BindAction(
	"DemoUI_Inventaire",
	function(_action: string, etat: Enum.UserInputState, _entree: InputObject): Enum.ContextActionResult
		if etat == Enum.UserInputState.Begin then
			fenetre.Basculer()
		end
		return Enum.ContextActionResult.Sink
	end,
	false,
	Enum.KeyCode.B,
	Enum.KeyCode.ButtonY
)

-- ===== Vie : la barre affiche la valeur répliquée du Humanoid, le serveur fait autorité =====

local connexionsVie: { RBXScriptConnection } = {}
local alerteVie = false

local function suivrePersonnage(personnage: Model)
	for _, connexion in connexionsVie do
		connexion:Disconnect()
	end
	table.clear(connexionsVie)
	local humanoid = personnage:WaitForChild("Humanoid") :: Humanoid
	local function mettreAJour()
		barreVie.DefinirValeur(humanoid.Health, humanoid.MaxHealth)
		local faible = humanoid.Health > 0 and humanoid.Health <= humanoid.MaxHealth * 0.3
		if faible and not alerteVie then
			UI.Notification({ Titre = "Vie faible", Texte = "Mets-toi à l'abri !", Type = "erreur" })
		end
		alerteVie = faible
	end
	table.insert(connexionsVie, humanoid.HealthChanged:Connect(mettreAJour))
	table.insert(connexionsVie, humanoid:GetPropertyChangedSignal("MaxHealth"):Connect(mettreAJour))
	mettreAJour()
end

joueur.CharacterAdded:Connect(suivrePersonnage)
local personnageActuel = joueur.Character
if personnageActuel then
	task.spawn(suivrePersonnage, personnageActuel)
end

UI.Notification({
	Titre = "Bienvenue",
	Texte = "Bouton Inventaire, touche B ou Y (manette) : ouvrir le sac.",
	Type = "info",
})
