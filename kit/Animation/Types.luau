--!strict
-- Types partagés du kit Animation. Module feuille (aucun require) : les autres modules l'importent sans cycle.
--
-- Convention des poses : une pose est le CFrame `Transform` d'une articulation par rapport au repos
-- (CFrame.identity = pose de repos), exprimé dans le repère de l'articulation (Part0.CFrame * C0).
-- Rig R15 standard : repères alignés sur le personnage, X = droite, Y = haut, Z = arrière (avant = -Z).
-- La pose porte le nom de la partie ENFANT de l'articulation : "LowerTorso" pilote le joint Root,
-- "RightUpperArm" l'épaule droite, "Head" le cou.

-- Easing d'une image vers la suivante. Noms français au sens de TweenService : Entree = départ lent,
-- Sortie = arrivée lente, EntreeSortie = les deux. Traduits en Enum.PoseEasing* par Sequence.Creer.
export type NomStyle = "Lineaire" | "Constant" | "Cubique" | "Rebond" | "Elastique"
export type NomDirection = "Entree" | "Sortie" | "EntreeSortie"

-- Les enums Roblox sont aussi acceptés. Attention : Enum.PoseEasingDirection a le sens hérité inversé
-- (In = arrivée lente), il est transmis tel quel. Enum.PoseEasingStyle.Cubic (déprécié) devient CubicV2.
export type Style = NomStyle | Enum.PoseEasingStyle
export type Direction = NomDirection | Enum.PoseEasingDirection

export type StylePartie = {
	Style: Style?,
	Direction: Direction?,
}

-- Une image clé. Une partie absente d'une image n'y est pas clé : le moteur interpole entre ses images voisines.
-- (Ses ancêtres y figurent en Pose de structure Weight = 0, convention de l'exemple officiel, sémantique non
-- documentée : par prudence, donner une clé à chaque partie animée dans chaque image, comme Poses.luau.)
export type Image = {
	Temps: number, -- secondes depuis le début (≥ 0)
	Poses: { [string]: CFrame }, -- nom de partie → Transform relatif au repos
	Style: Style?, -- défaut "Lineaire"
	Direction: Direction?, -- défaut "EntreeSortie" (sans effet en Lineaire et Constant)
	StylesParties: { [string]: StylePartie }?, -- surcharge du style pour certaines parties de cette image
	Nom: string?, -- nom de la Keyframe (défaut "Keyframe")
}

-- Événement d'animation (KeyframeMarker) : AnimationTrack:GetMarkerReachedSignal(Nom) reçoit Valeur.
export type Marqueur = {
	Temps: number,
	Nom: string,
	Valeur: string?,
}

-- Source de vérité versionnée d'une animation (module Luau de données synchronisé par Script Sync).
export type DefinitionAnimation = {
	Nom: string,
	-- Longueur du clip. Absente : temps de la dernière image. Plus grande : image finale ajoutée à Duree
	-- (Boucle : copie de la première clé de chaque partie, boucle sans saut ; sinon maintien de la dernière).
	Duree: number?,
	Boucle: boolean,
	Priorite: Enum.AnimationPriority,
	Images: { Image },
	Marqueurs: { Marqueur }?,
}

-- Hiérarchie des poses : table imbriquée de noms de parties, une seule racine (ex. R15.HIERARCHIE).
export type Hierarchie = { [string]: Hierarchie }

-- Articulation animable trouvée dans un modèle (Motor6D, ou AnimationConstraint avec Avatar Joint Upgrade).
export type Articulation = {
	Instance: Motor6D | AnimationConstraint,
	Partie0: BasePart, -- parent
	Partie1: BasePart, -- enfant : son nom est celui de la Pose
	Repere: CFrame, -- repère monde de l'articulation au moment de la lecture (Part0.CFrame * C0)
}

export type OptionsSequence = {
	Hierarchie: Hierarchie?, -- défaut : R15.HIERARCHIE (ou celle de Modele)
	Modele: Model?, -- hiérarchie lue sur les articulations de ce modèle
	ImageEnd: boolean?, -- nomme la dernière image "End" (obligatoire pour remplacer une animation par défaut)
}

export type OptionsLecture = {
	Fondu: number?, -- s, défaut 0.1
	Poids: number?, -- défaut 1
	Vitesse: number?, -- défaut 1 (0 = figé, négatif = à l'envers)
	Priorite: Enum.AnimationPriority?, -- remplace la priorité du clip
	Boucle: boolean?, -- remplace AnimationTrack.Looped
}

-- Ce que Joueur et Apercu savent charger : ID publié ("rbxassetid://…" ou nombre), Animation,
-- clip (KeyframeSequence/CurveAnimation) ou définition (Studio seulement : ID temporaire).
export type Source = string | number | Animation | AnimationClip | DefinitionAnimation

export type Lecteur = {
	Animateur: Animator,
	Charger: (self: Lecteur, nom: string, source: Source?) -> AnimationTrack,
	Jouer: (self: Lecteur, nom: string, options: OptionsLecture?) -> AnimationTrack,
	Arreter: (self: Lecteur, nom: string, fondu: number?) -> (),
	ArreterTout: (self: Lecteur, fondu: number?) -> (),
	Piste: (self: Lecteur, nom: string) -> AnimationTrack?,
	EstEnCours: (self: Lecteur, nom: string) -> boolean,
	SurMarqueur: (
		self: Lecteur,
		nom: string,
		marqueur: string,
		rappel: (valeur: string) -> ()
	) -> RBXScriptConnection,
	Detruire: (self: Lecteur) -> (),
	EstDetruit: (self: Lecteur) -> boolean,
}

-- Animation procédurale en cours (Procedural.*). Arreter rend l'objet à son état d'origine.
export type Poignee = {
	Arreter: (self: Poignee) -> (),
	EstActive: (self: Poignee) -> boolean,
}

export type PoigneePorte = {
	Ouvrir: (self: PoigneePorte) -> (),
	Fermer: (self: PoigneePorte) -> (),
	Basculer: (self: PoigneePorte) -> (),
	EstOuverte: (self: PoigneePorte) -> boolean,
	Arreter: (self: PoigneePorte) -> (),
	EstActive: (self: PoigneePorte) -> boolean,
}

return {}
