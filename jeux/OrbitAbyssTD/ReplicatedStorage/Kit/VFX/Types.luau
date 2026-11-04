--!strict
-- Types partagés du kit VFX. Module feuille (aucun require) : les autres modules l'importent sans cycle.

-- Recettes intégrées (Recettes.luau). VFX.Definir en ajoute d'autres, d'où `NomRecette | string` dans l'API.
export type NomRecette =
	"Impact"
	| "Explosion"
	| "Etincelles"
	| "Aura"
	| "Ramassage"
	| "Soin"
	| "Fumee"
	| "Trainee"
	| "Rayon"
	| "Eclair"

-- BasePart / Attachment : l'effet suit l'instance. Vector3 / CFrame : point fixe du monde (ancre dans Terrain).
export type Cible = BasePart | Attachment | Vector3 | CFrame

export type OptionsVFX = {
	-- Teinte principale. Color3 : dégradé clair → couleur → sombre généré ; ColorSequence : utilisée telle quelle.
	Couleur: (Color3 | ColorSequence)?,
	-- Échelle (défaut 1) : Size, Speed, Acceleration, portée des lumières, largeur des Beam, Smoke.
	Taille: number?,
	-- Quantité (défaut 1) : EmitCount, Rate, opacité des Smoke, luminosité des lumières (racine carrée).
	Intensite: number?,
	-- Durée d'émission (s) des effets continus ou temporisés. nil : défaut de la recette, sinon jusqu'à Arreter().
	Duree: number?,
	-- Garde-fou : arrêt au plus tard après DureeMax s (Reseau l'impose aux effets reçus du serveur).
	DureeMax: number?,
	-- Seconde extrémité : Rayon (obligatoire), Eclair (départ ; défaut 40 studs au-dessus de la cible).
	Vers: Cible?,
	-- Axe +Y de l'effet (normale de surface d'un impact). Défaut : orientation de la cible (Vector3 : axe Y monde).
	Normale: Vector3?,
	-- Parent de l'ancre (l'effet suit ce parent), placée sur la cible.
	-- Défaut : Terrain (Vector3/CFrame), la part ciblée, ou le parent de l'attachment ciblé.
	Parent: (BasePart | Attachment)?,
	-- true : aucun nettoyage automatique (aperçu, inspection). Détruire avec Poignee:Detruire() ou VFX.NettoyerTout().
	Conserver: boolean?,
}

export type Poignee = {
	Nom: string,
	-- Attachment principal de l'effet ; nil si l'effet n'a pas pu être créé (cible hors Workspace).
	Ancre: Attachment?,
	EstActive: (self: Poignee) -> boolean,
	-- Arrêt doux (plus de nouvelles particules, nettoyage après la durée de vie) ; immediat = true : tout disparaît.
	Arreter: (self: Poignee, immediat: boolean?) -> (),
	-- Gel pour inspection : TimeScale 0, TextureSpeed 0, Trail prolongés, minuteries et tweens en pause.
	Figer: (self: Poignee, fige: boolean) -> (),
	Detruire: (self: Poignee) -> (),
}

-- Valeur renvoyée par une recette.
export type Plan = {
	-- Durée d'émission par défaut quand options.Duree est absent. nil : rafale pure ou continu jusqu'à Arreter().
	DureeEmission: number?,
	-- Délai entre l'arrêt et la destruction. nil : calculé (EmitDelay + Lifetime.Max, Trail.Lifetime, Smoke, lumières).
	DureeVie: number?,
}

-- Environnement fourni à une recette. Toute instance doit passer par ces fabriques (suivi et nettoyage garantis).
export type Contexte = {
	Nom: string,
	-- Attachment placé sur la cible, axe +Y = normale. Parent par défaut des fabriques.
	Ancre: Attachment,
	-- Part ciblée (cible BasePart uniquement).
	Part: BasePart?,
	TypeCible: "Position" | "Part" | "Attachment",
	-- CFrame monde de l'ancre au lancement.
	Repere: CFrame,
	Vers: Cible?,
	Taille: number,
	Intensite: number,
	Duree: number?,
	-- Option « Réduire les animations » du joueur (GuiService.ReducedMotionEnabled).
	MouvementReduit: boolean,
	Aleatoire: Random,

	-- options.Couleur convertie, sinon `defaut`.
	Teinte: (self: Contexte, defaut: ColorSequence) -> ColorSequence,
	-- Couleur unique (lumières, Smoke) : options.Couleur (milieu du dégradé), sinon `defaut`.
	Couleur: (self: Contexte, defaut: Color3) -> Color3,
	-- ParticleEmitter désactivé, propriétés de base explicites (texture Etincelle, LightInfluence 0).
	-- Rafale : attribut EmitCount (+ EmitDelay). Continu : Rate > 0.
	Emetteur: (self: Contexte, nom: string, parent: (BasePart | Attachment)?) -> ParticleEmitter,
	-- PointLight sans ombre. flash (s) : Brightness → 0 dès le départ ; nil : allumée jusqu'à l'arrêt.
	Lumiere: (self: Contexte, nom: string, flash: number?, parent: (BasePart | Attachment)?) -> PointLight,
	-- Smoke intégré. impulsion (s) : émet seulement au début ; nil : continu.
	Fumee: (self: Contexte, nom: string, impulsion: number?, parent: (BasePart | Attachment)?) -> Smoke,
	Faisceau: (self: Contexte, nom: string, a0: Attachment, a1: Attachment) -> Beam,
	Sillage: (self: Contexte, nom: string, a0: Attachment, a1: Attachment) -> Trail,
	-- Attachment frère de l'ancre (même parent), CFrame = Ancre.CFrame * decalage :
	-- porte des émetteurs orientés autrement (anneaux).
	Attache: (self: Contexte, nom: string, decalage: CFrame) -> Attachment,
	-- Attachment enfant de l'ancre (suit l'ancre ; attachment dans attachment, documenté) : points de Beam (Eclair).
	Sous: (self: Contexte, nom: string, decalage: CFrame) -> Attachment,
	-- Nouvelle ancre sur une autre cible (la suit si c'est une instance).
	Ancrer: (self: Contexte, nom: string, cible: Cible) -> Attachment,
	-- Part invisible ancrée sans collision (formes Sphere/Cylinder, interdites sur Attachment). repere défaut : Repere.
	Support: (self: Contexte, nom: string, taille: Vector3, repere: CFrame?) -> Part,
	-- Position monde actuelle d'une cible (erreur si hors Workspace).
	PositionDe: (self: Contexte, cible: Cible) -> Vector3,
	-- Tâche lancée au démarrage, annulée à l'arrêt : une rafale pure s'arrête aussitôt, donner alors
	-- Plan.DureeEmission. Ne jamais céder (task.wait) dans le corps de la recette elle-même.
	Processus: (self: Contexte, fonction: () -> ()) -> (),
	-- Attente qui respecte Figer ; false si l'effet a été arrêté ou détruit entre-temps.
	Attendre: (self: Contexte, secondes: number) -> boolean,
}

export type Recette = (ctx: Contexte) -> Plan

return {}
