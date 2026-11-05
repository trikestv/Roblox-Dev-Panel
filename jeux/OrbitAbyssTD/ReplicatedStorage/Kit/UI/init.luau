--!strict
-- Kit UI : interfaces Roblox construites en Luau côté client (LocalScript ou Script RunContext Client).
--
--   local UI = require(ReplicatedStorage.Kit.UI)
--   local hud = UI.Ecran({ Nom = "HUD" })
--   local vie = UI.BarreProgression({ Parent = hud.Instance, Type = "vie", Max = 100, AfficherTexte = true })
--   vie.DefinirValeur(humanoid.Health, humanoid.MaxHealth)
--   local jouer = UI.Bouton({ Parent = hud.Instance, Texte = "Jouer", SurActivation = function() … end })
--   UI.DefinirTheme("clair") -- repeint toute l'UI vivante
--
-- Couleurs, polices, tailles, rayons, espacements et animations viennent du thème (UI.Theme). Chaque composant
-- renvoie une poignée { Instance, …, Detruire } dont les méthodes s'appellent avec un point (bouton.Detruire()).
-- Aperçu en Edit (execute_luau) : UI.ModeApercu(true) avant de construire, UI.NettoyerApercu() pour finir.
-- require sans effet de bord : aucune instance ni connexion avant le premier appel ; le serveur peut requérir le
-- module (types partagés) mais ne doit pas construire d'UI.
-- Pas de StyleSheet (UI Styling) : propriétés directes + Theme.Suivre ; raisons dans .claude/skills/ui-studio.

local Anim = require(script.Anim)
local Audit = require(script.Audit)
local BarreProgression = require(script.BarreProgression)
local Bouton = require(script.Bouton)
local Creer = require(script.Creer)
local Ecran = require(script.Ecran)
local Fenetre = require(script.Fenetre)
local Grille = require(script.Grille)
local Nettoyeur = require(script.Nettoyeur)
local Notification = require(script.Notification)
local Onglets = require(script.Onglets)
local Panneau = require(script.Panneau)
local Texte = require(script.Texte)
local Theme = require(script.Theme)
local Types = require(script.Types)

export type Theme = Types.Theme
export type NomTheme = Types.NomTheme
export type Variante = Types.Variante
export type Etat = Types.Etat
export type StyleTexte = Types.StyleTexte
export type CouleurTexte = Types.CouleurTexte
export type Espace = Types.Espace
export type Rayon = Types.Rayon
export type Couche = Types.Couche
export type Coin = Types.Coin
export type TypeBarre = Types.TypeBarre
export type TypeNotification = Types.TypeNotification

export type OptionsEcran = Types.OptionsEcran
export type Ecran = Types.Ecran
export type OptionsPanneau = Types.OptionsPanneau
export type Panneau = Types.Panneau
export type OptionsTexte = Types.OptionsTexte
export type Texte = Types.Texte
export type OptionsBouton = Types.OptionsBouton
export type Bouton = Types.Bouton
export type OptionsBarre = Types.OptionsBarre
export type BarreProgression = Types.BarreProgression
export type DefinitionOnglet = Types.DefinitionOnglet
export type OptionsOnglets = Types.OptionsOnglets
export type Onglets = Types.Onglets
export type OptionsFenetre = Types.OptionsFenetre
export type Fenetre = Types.Fenetre
export type OptionsNotification = Types.OptionsNotification
export type Notification = Types.Notification
export type OptionsCellule = Types.OptionsCellule
export type Cellule = Types.Cellule
export type OptionsGrille = Types.OptionsGrille
export type Grille = Types.Grille
export type OptionsAudit = Types.OptionsAudit
export type Nettoyeur = Nettoyeur.Nettoyeur

local UI = {
	-- Thème : UI.Theme.Actuel(), .Sombre, .Clair, .Creer(base, surcharges, nom?), .Suivre(rappel) → désinscrire,
	-- résolveurs .Espace / .Rayon / .Police / .TailleTexte / .CouleurTexte.
	Theme = Theme,
	DefinirTheme = Theme.Definir,

	-- Création générique.
	Creer = Creer.Nouveau,
	Appliquer = Creer.Appliquer,
	Nettoyeur = Nettoyeur.new,

	-- Composants.
	Ecran = Ecran.Creer,
	Panneau = Panneau.Creer,
	Texte = Texte.Creer,
	Bouton = Bouton.Creer,
	BarreProgression = BarreProgression.Creer,
	Onglets = Onglets.Creer,
	Fenetre = Fenetre.Creer,
	Notification = Notification.Creer,
	Grille = Grille.Creer,

	-- Tweens respectant « Réduire les animations » : UI.Anim.Jouer(instance, info, cibles, mouvement?), .Piste().
	Anim = Anim,

	-- Vérification.
	Audit = Audit.Auditer,
	Contraste = Audit.Contraste,

	-- Parent par défaut des écrans et aperçu en Edit.
	DefinirParent = Ecran.DefinirParent,
	ModeApercu = Ecran.ModeApercu,
	NettoyerApercu = Ecran.NettoyerApercu,
}

return UI
