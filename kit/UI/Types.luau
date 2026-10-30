--!strict
-- Types publics du kit UI. Module feuille (aucun require) : les autres modules l'importent sans cycle.
-- Poignées : méthodes en fermetures, appel avec un point (bouton.Detruire(), pas bouton:Detruire()).

export type Variante = "primaire" | "secondaire" | "danger" | "fantome"
-- État visuel d'un élément cliquable (Interaction.luau).
export type Etat = "repos" | "survol" | "appui" | "desactive"
export type TypeNotification = "info" | "succes" | "erreur"
export type TypeBarre = "vie" | "xp" | "chargement"
-- Style typographique = police + taille (Theme.Police, Theme.TailleTexte).
export type StyleTexte = "titre" | "sousTitre" | "corps" | "fort" | "bouton" | "legende" | "chiffres"
export type CouleurTexte = "principal" | "secondaire" | "accent" | "surAccent" | "succes" | "erreur" | "info"
export type Espace = "XS" | "S" | "M" | "L" | "XL"
export type Rayon = "Petit" | "Moyen" | "Grand" | "Rond"
-- Couche d'un écran → DisplayOrder : hud 0, menu 10, modale 20 (à 29), notification 30, chargement 100.
export type Couche = "hud" | "menu" | "modale" | "notification" | "chargement"
export type Coin = "hautDroite" | "hautGauche" | "basDroite" | "basGauche" | "haut" | "bas"
export type NomTheme = "sombre" | "clair"

-- ===== Jetons du thème =====

export type Couleurs = {
	Fond: Color3, -- fond plein écran (chargement)
	Surface: Color3, -- panneaux, fenêtres, notifications
	SurfaceHaute: Color3, -- posé sur une surface : cellules, barre d'onglets, bouton secondaire
	SurfaceSurvol: Color3,
	SurfaceAppui: Color3,
	Bordure: Color3,
	Texte: Color3,
	TexteSecondaire: Color3,
	TexteSurAccent: Color3, -- texte sur Primaire et Danger
	Accent: Color3, -- texte d'accent (onglet actif, bouton fantôme sélectionné), contour de sélection manette
	Primaire: Color3,
	PrimaireSurvol: Color3,
	PrimaireAppui: Color3,
	Danger: Color3,
	DangerSurvol: Color3,
	DangerAppui: Color3,
	Desactive: Color3,
	TexteDesactive: Color3,
	Succes: Color3,
	Info: Color3,
	Erreur: Color3,
	Vie: Color3,
	VieRetard: Color3, -- traînée des dégâts
	Xp: Color3,
	Chargement: Color3,
	Piste: Color3, -- fond des barres de progression
	Voile: Color3, -- fond assombri derrière une fenêtre
	Ombre: Color3,
}

export type Polices = {
	Titre: Font,
	Corps: Font,
	Fort: Font, -- boutons, titres de cartes
	Chiffres: Font, -- compteurs, valeurs de barre
}

export type TaillesTexte = {
	Legende: number,
	Corps: number,
	Bouton: number,
	SousTitre: number,
	Titre: number,
	Min: number, -- plancher des textes TextScaled (doc Roblox : jamais sous 9)
}

export type Rayons = { Petit: UDim, Moyen: UDim, Grand: UDim, Rond: UDim }
export type Espacements = { XS: number, S: number, M: number, L: number, XL: number }

export type Dimensions = {
	CibleTactile: number, -- côté minimal d'un élément cliquable (px)
	HauteurBouton: number,
	HauteurOnglet: number,
	HauteurBarre: number,
	Contour: number, -- épaisseur des bordures
	ContourSelection: number, -- épaisseur du contour de sélection (manette, cellule choisie)
	IndicateurOnglet: number,
	BarreDefilement: number,
	CelluleMin: number, -- largeur minimale d'une cellule de grille (px)
	NotificationLargeurMin: number,
	NotificationLargeurMax: number,
	NotificationsMax: number, -- notifications visibles par coin
	FenetreMax: Vector2,
}

export type Transparences = {
	Voile: number, -- multipliée par GuiService.PreferredTransparency
	Ombre: number,
	FantomeSurvol: number,
	FantomeAppui: number,
	FantomeSelectionne: number,
}

export type Echelles = {
	Survol: number,
	Appui: number,
	FenetreDepart: number,
	NotificationDepart: number,
}

export type Animations = {
	Survol: TweenInfo,
	Appui: TweenInfo,
	Relache: TweenInfo,
	Ouverture: TweenInfo,
	Fermeture: TweenInfo,
	Voile: TweenInfo,
	Valeur: TweenInfo,
	Retard: TweenInfo,
	Flash: TweenInfo,
	Entree: TweenInfo,
	Sortie: TweenInfo,
	Repli: TweenInfo,
	Page: TweenInfo,
}

export type Durees = {
	Notification: number, -- secondes avant fermeture automatique
}

export type Theme = {
	Nom: string,
	Couleurs: Couleurs,
	Polices: Polices,
	TaillesTexte: TaillesTexte,
	Rayons: Rayons,
	Espacements: Espacements,
	Dimensions: Dimensions,
	Transparences: Transparences,
	Echelles: Echelles,
	Animations: Animations,
	Durees: Durees,
}

-- ===== Composants =====
-- Champs communs : Nom (Name), Parent, Taille (Size), Position, PointAncrage (AnchorPoint), Ordre (LayoutOrder),
-- Visible. Le composant est parenté en dernier, une fois construit.

export type OptionsEcran = {
	Nom: string,
	Parent: Instance?, -- défaut : UI.DefinirParent(), sinon PlayerGui du joueur local
	Couche: Couche?, -- défaut "hud"
	OrdreAffichage: number?, -- DisplayOrder explicite (prioritaire sur Couche)
	ZoneSure: Enum.ScreenInsets?, -- défaut CoreUISafeInsets ; None : fonds non interactifs uniquement
	Actif: boolean?, -- Enabled ; défaut true
}

export type Ecran = {
	Instance: ScreenGui,
	Afficher: (visible: boolean) -> (),
	EstAffiche: () -> boolean,
	Detruire: () -> (),
}

export type OptionsPanneau = {
	Nom: string?,
	Parent: Instance?,
	Taille: UDim2?, -- défaut UDim2.fromScale(1, 1) ; avec TailleAuto, fromScale(1, 0) (hauteur = minimum)
	Position: UDim2?,
	PointAncrage: Vector2?,
	Ordre: number?,
	Visible: boolean?,
	Titre: string?,
	Fond: ("surface" | "haute" | "aucun")?, -- défaut "surface"
	Bordure: boolean?, -- défaut true
	Ombre: boolean?, -- UIShadow ; défaut false
	Marge: Espace?, -- UIPadding ; défaut "L"
	Rayon: Rayon?, -- défaut "Moyen"
	Disposition: ("verticale" | "horizontale")?, -- UIListLayout dans Contenu
	Espacement: Espace?, -- entre les enfants de Contenu ; défaut "M"
	TailleAuto: boolean?, -- hauteur ajustée au contenu (AutomaticSize Y) au lieu de remplir Taille
	Ratio: number?, -- UIAspectRatioConstraint (largeur / hauteur)
	TailleMin: Vector2?, -- UISizeConstraint (px)
	TailleMax: Vector2?,
}

export type Panneau = {
	Instance: Frame,
	Contenu: Frame, -- parent des enfants (sous le titre)
	Titre: TextLabel, -- masqué tant que le texte est vide
	DefinirTitre: (texte: string) -> (),
	Detruire: () -> (),
}

export type OptionsTexte = {
	Texte: string,
	Nom: string?,
	Parent: Instance?,
	Taille: UDim2?, -- défaut : pleine largeur, hauteur automatique (ou 100 % × 100 % si Echelle)
	Position: UDim2?,
	PointAncrage: Vector2?,
	Ordre: number?,
	Visible: boolean?,
	Style: StyleTexte?, -- défaut "corps"
	Couleur: CouleurTexte?, -- défaut "principal" ("secondaire" pour le style legende)
	Alignement: Enum.TextXAlignment?, -- défaut Left
	AlignementVertical: Enum.TextYAlignment?, -- défaut Center
	Echelle: boolean?, -- TextScaled + UITextSizeConstraint (Min..taille du style) ; défaut : taille fixe du style
	RichText: boolean?,
	Retour: boolean?, -- TextWrapped ; défaut true
}

export type Texte = {
	Instance: TextLabel,
	DefinirTexte: (texte: string) -> (),
	DefinirCouleur: (couleur: CouleurTexte) -> (),
	Detruire: () -> (),
}

export type OptionsBouton = {
	Texte: string?,
	Nom: string?,
	Parent: Instance?,
	Taille: UDim2?, -- défaut : pleine largeur × HauteurBouton (carré si icône seule)
	Position: UDim2?,
	PointAncrage: Vector2?,
	Ordre: number?,
	Visible: boolean?,
	Variante: Variante?, -- défaut "primaire"
	StyleTexte: StyleTexte?, -- défaut "bouton"
	Icone: string?, -- "rbxassetid://…"
	TeinteIcone: boolean?, -- défaut true : icône monochrome teintée comme le texte
	Desactive: boolean?,
	Selectionne: boolean?,
	Delai: number?, -- anti-rebond (s) entre deux activations ; défaut 0
	Haptique: boolean?, -- vibration à l'appui (HapticEffect UIClick) ; défaut true
	SurActivation: (() -> ())?,
}

export type Bouton = {
	Instance: TextButton,
	Libelle: TextLabel,
	DefinirTexte: (texte: string) -> (),
	DefinirVariante: (variante: Variante) -> (),
	DefinirDesactive: (desactive: boolean) -> (),
	DefinirSelectionne: (selectionne: boolean) -> (),
	DefinirAction: (action: (() -> ())?) -> (),
	EstDesactive: () -> boolean,
	Detruire: () -> (),
}

export type OptionsBarre = {
	Nom: string?,
	Parent: Instance?,
	Taille: UDim2?, -- défaut : pleine largeur × HauteurBarre
	Position: UDim2?,
	PointAncrage: Vector2?,
	Ordre: number?,
	Visible: boolean?,
	Type: TypeBarre?, -- couleur du remplissage ; défaut "chargement"
	Valeur: number?, -- défaut 0
	Max: number?, -- défaut 100
	AfficherTexte: boolean?, -- « 75/100 » sur la barre ; défaut false
	Format: ((valeur: number, max: number) -> string)?,
	Retard: boolean?, -- traînée qui rattrape la valeur après une baisse ; défaut true pour "vie"
}

export type BarreProgression = {
	Instance: Frame,
	DefinirValeur: (valeur: number, max: number?) -> (),
	Valeur: () -> number,
	Max: () -> number,
	Detruire: () -> (),
}

export type DefinitionOnglet = {
	Id: string,
	Titre: string,
	Icone: string?,
}

export type OptionsOnglets = {
	Onglets: { DefinitionOnglet },
	Nom: string?,
	Parent: Instance?,
	Taille: UDim2?, -- défaut UDim2.fromScale(1, 1)
	Position: UDim2?,
	PointAncrage: Vector2?,
	Ordre: number?,
	Visible: boolean?,
	Selection: string?, -- onglet initial ; défaut : le premier
	SurSelection: ((id: string) -> ())?, -- à chaque changement (pas pour l'onglet initial)
}

export type Onglets = {
	Instance: Frame,
	Page: (id: string) -> Frame, -- conteneur du contenu de l'onglet
	Selectionner: (id: string) -> (),
	Selection: () -> string,
	Detruire: () -> (),
}

export type OptionsFenetre = {
	Titre: string,
	Nom: string?, -- nom des ScreenGui ; défaut "Fenetre"
	Parent: Instance?, -- parent des ScreenGui (défaut : comme UI.Ecran)
	Taille: UDim2?, -- défaut : 92 % × 88 % sur petit écran, 60 % × 72 % sinon (suit ViewportDisplaySize)
	TailleMax: Vector2?, -- défaut Dimensions.FenetreMax
	Ratio: number?,
	Ouverte: boolean?, -- défaut false
	FermerSurVoile: boolean?, -- clic sur le fond assombri = fermer ; défaut true
	MasquerControlesTactiles: boolean?, -- GuiService.TouchControlsEnabled = false pendant l'ouverture ; défaut true
	SurOuverture: (() -> ())?,
	SurFermeture: (() -> ())?,
}

export type Fenetre = {
	Instance: Frame, -- le panneau de la fenêtre
	Contenu: Frame,
	Ecran: ScreenGui,
	Ouvrir: () -> (),
	Fermer: () -> (),
	Basculer: () -> (),
	EstOuverte: () -> boolean,
	DefinirTitre: (texte: string) -> (),
	Detruire: () -> (),
}

export type OptionsNotification = {
	Texte: string,
	Titre: string?,
	Type: TypeNotification?, -- défaut "info"
	Duree: number?, -- secondes ; 0 = jusqu'à Fermer() ou un clic ; défaut Durees.Notification (0 en aperçu)
	Coin: Coin?, -- défaut "hautDroite"
}

export type Notification = {
	Instance: Frame,
	Fermer: () -> (), -- animation de sortie puis destruction
	Detruire: () -> (), -- immédiat
}

export type OptionsCellule = {
	Id: string?, -- défaut "Cellule<n>" ; unique dans la grille
	Texte: string?,
	Image: string?, -- "rbxassetid://…"
	Quantite: number?, -- badge « x3 » si > 1
	Ordre: number?, -- LayoutOrder ; défaut : ordre d'ajout
	SurActivation: (() -> ())?,
}

export type Cellule = {
	Instance: TextButton,
	Id: string,
	DefinirQuantite: (quantite: number?) -> (),
	Detruire: () -> (),
}

export type OptionsGrille = {
	Nom: string?,
	Parent: Instance?,
	Taille: UDim2?, -- défaut UDim2.fromScale(1, 1)
	Position: UDim2?,
	PointAncrage: Vector2?,
	Ordre: number?,
	Visible: boolean?,
	Colonnes: number?, -- nombre fixe ; défaut : autant que LargeurCelluleMin le permet
	LargeurCelluleMin: number?, -- px ; défaut Dimensions.CelluleMin
	Ratio: number?, -- largeur / hauteur des cellules ; défaut 1
	TexteVide: string?, -- affiché quand la grille est vide
	SurSelection: ((id: string) -> ())?,
}

export type Grille = {
	Instance: Frame,
	Defilement: ScrollingFrame,
	Ajouter: (options: OptionsCellule) -> Cellule,
	Retirer: (id: string) -> (),
	Obtenir: (id: string) -> Cellule?,
	Vider: () -> (),
	Nombre: () -> number,
	Selectionner: (id: string?) -> (),
	Selection: () -> string?,
	Detruire: () -> (),
}

export type OptionsAudit = {
	CibleMin: number?, -- côté minimal d'un bouton (px) ; défaut 44
	ContrasteMin: number?, -- ratio minimal du texte courant ; défaut 4.5 (3 pour le grand texte)
}

return {}
