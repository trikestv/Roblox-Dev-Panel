--!strict
-- Types publics du kit Modele3D (réexportés par init.luau).

-- Profils de Preparer.Configurer [performance-optimization/improve.md, parts/meshes.md] :
-- Decor : ancré, aucune collision ni requête, CollisionFidelity Box.
-- Obstacle : ancré, collisions, Hull (Default si Concave = true).
-- Interactif : ancré, collisions + Touched + requêtes, Default.
-- Dynamique : non ancré, Hull, parts soudées à la PrimaryPart.
export type Categorie = "Decor" | "Obstacle" | "Interactif" | "Dynamique"

-- Pivot du Model : "Base" (bas de la boîte, centré en X/Z), "Centre" (centre de la boîte), "Conserver".
export type ModePivot = "Base" | "Centre" | "Conserver"

export type Destination = "ServerStorage" | "ReplicatedStorage" | "Workspace"

export type OptionsPreparation = {
	Categorie: Categorie,
	Nom: string?, -- renomme le Model
	Ancrer: boolean?, -- force Anchored (sinon selon la catégorie)
	Collision: Enum.CollisionFidelity?, -- force CollisionFidelity (Edit uniquement)
	PrecisionCollision: number?, -- 0..1, avec Collision = Tunable (écriture PluginSecurity : Edit via MCP)
	Concave: boolean?, -- Obstacle : Default au lieu de Hull
	Rendu: Enum.RenderFidelity?, -- défaut Automatic
	Ombre: boolean?, -- CastShadow ; nil = inchangé
	PartiePrincipale: string?, -- nom de la PrimaryPart ; défaut : la plus volumineuse
	Pivot: ModePivot?, -- défaut "Base"
	Destination: Destination?, -- nil = ne pas déplacer
	Dossier: string?, -- dossier dans la destination (défaut "Assets" ; ignoré pour Workspace si nil)
	Remplacer: boolean?, -- détruit un homonyme dans le dossier de destination
	Position: CFrame?, -- PivotTo après préparation
	RetirerScripts: boolean?, -- détruit Script/LocalScript/ModuleScript (modèles du Creator Store)
	Souder: boolean?, -- WeldConstraint vers la PrimaryPart (défaut : true pour Dynamique)
	Tag: string?, -- CollectionService
	CompterTriangles: boolean?, -- passe CompterTriangles au rapport (cède)
}

export type Vecteur = { X: number, Y: number, Z: number }

export type OptionsRapport = {
	CompterTriangles: boolean?, -- charge chaque mesh unique en EditableMesh pour compter ses triangles (cède)
	LimiteListe: number?, -- longueur max des listes de noms (défaut 15)
}

export type RapportModele = {
	Nom: string,
	Classe: string,
	Chemin: string,
	Parts: number, -- BasePart, toutes classes
	MeshParts: number,
	Unions: number, -- PartOperation
	MeshesUniques: number, -- MeshContent distincts (1 draw call par mesh identique, improve.md)
	TrianglesComptes: boolean,
	Triangles: number, -- somme sur les MeshParts comptés (0 si non comptés)
	TrianglesMaxParMesh: number,
	MeshesNonComptes: number,
	Taille: Vecteur, -- studs, boîte englobante
	TailleMetres: Vecteur, -- 1 stud = 0,28 m (physics/units.md)
	HauteurPersonnages: number, -- avatar ≈ 5 studs
	Materiaux: { [string]: number },
	SurfaceAppearances: number,
	MeshesTextures: number, -- MeshPart avec TextureContent
	Decals: number, -- Decal et Texture
	PrimaryPart: string?,
	SansPrimaryPart: boolean,
	NonAncrees: number,
	ExemplesNonAncrees: { string },
	CollisionsCouteuses: { string },
	CollisionsLisibles: boolean, -- false en jeu : CollisionFidelity illisible à l'exécution
	RenduPrecis: number,
	DoubleFace: number,
	Scripts: { string },
	Avertissements: { string },
}

export type RapportPreparation = {
	Modele: Model,
	Chemin: string,
	Modifications: { string },
	Rapport: RapportModele,
}

-- Module de données écrit par kit/blender/modele/exporter_luau.py (version 1).
export type DonneesMaillage = {
	version: number,
	nom: string,
	nbSommets: number,
	nbTriangles: number,
	taille: Vector3, -- studs
	pivot: Vector3, -- origine Blender relative au centre de la boîte
	ombrage: string?, -- "plat" | "lisse" (absent si normales)
	modeCouleurs: string?, -- "face" | "coin"
	positions: string, -- base64 f32 x3 par sommet
	indices: string, -- base64 u16 x3 par triangle, base 0
	couleurs: string?, -- base64 u8 RGB par triangle ou par coin
	normales: string?, -- base64 i8 x3 par coin
	uvs: string?, -- base64 f32 x2 par coin
}

export type OptionsConstruction = {
	Nom: string?,
	CFrame: CFrame?, -- place le pivot (base) à ce CFrame
	Echelle: number?, -- défaut 1
	Parent: Instance?,
	Collision: Enum.CollisionFidelity?, -- défaut Box
	Rendu: Enum.RenderFidelity?, -- défaut Automatic
	CanCollide: boolean?, -- défaut false (décor client)
	Materiau: Enum.Material?, -- défaut SmoothPlastic
	DoubleFace: boolean?,
	Partager: boolean?, -- défaut true : un EditableMesh par module, référencé par plusieurs MeshPart
	Apercu: boolean?, -- marque la part comme aperçu Studio (NettoyerApercus)
}

export type OptionsAncre = {
	Nom: string?,
	Echelle: number?,
	Parent: Instance?, -- défaut Workspace
	Collision: boolean?, -- défaut true : l'ancre sert de collision Box côté serveur
	Tag: string?, -- défaut MeshDepuisDonnees.TAG
}

export type OptionsSuivi = {
	Dossier: Instance?, -- dossier des modules de données (défaut ReplicatedStorage.Modeles3D)
	Tag: string?,
	Repli: boolean?, -- défaut true : bloc gris si l'EditableMesh est impossible
}

return {}
