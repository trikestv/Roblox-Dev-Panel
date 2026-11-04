--!strict
-- Limites du moteur (source entre crochets, docs Roblox) et garde-fous du kit (« choix du kit » : à calibrer en jeu).
-- Le kit borne les valeurs avec math.clamp / math.min avant de les appliquer.

local Limites = {
	-- [effects/particle-emitters.md#rate] 400 particules/s par émetteur, 100/s sur mobile.
	RATE_MAX = 400,
	RATE_MAX_MOBILE = 100,
	-- [effects/particle-emitters.md#lifetime] durée de vie plafonnée à 20 s par le moteur.
	LIFETIME_MAX = 20,
	-- [ParticleEmitter.yaml FlipbookFramerate] 30 images/s max.
	FLIPBOOK_FPS_MAX = 30,
	-- [ColorSequence.yaml, NumberSequence.yaml] 2 à 20 keypoints, temps 0 puis 1.
	KEYPOINTS_MIN = 2,
	KEYPOINTS_MAX = 20,
	-- [Trail.yaml] Lifetime entre 0.01 et 20 s.
	TRAIL_LIFETIME_MIN = 0.01,
	TRAIL_LIFETIME_MAX = 20,
	-- [Beam.yaml, Trail.yaml] Brightness entre 0 et 10000.
	BRIGHTNESS_MAX = 10000,
	-- [Smoke.yaml] Size 0.1 à 100, RiseVelocity -25 à 25, Opacity 0 à 1.
	FUMEE_TAILLE_MIN = 0.1,
	FUMEE_TAILLE_MAX = 100,
	FUMEE_VITESSE_MAX = 25,
	-- [Highlight.yaml] 255 Highlight affichés par client (désactivés compris).
	HIGHLIGHTS_MAX = 255,
	-- [Debris.yaml] 1000 objets max : au-delà, les plus anciens sont détruits aussitôt.
	DEBRIS_MAX = 1000,
	-- [UnreliableRemoteEvent.yaml] charge utile > 1000 octets : message abandonné.
	PAYLOAD_UNRELIABLE_MAX = 1000,

	-- Choix du kit.
	EMIT_MAX = 300, -- particules max par Emit() d'un émetteur
	EMIT_DELAI_MAX = 10, -- EmitDelay max (s)
	TAILLE_MIN = 0.05,
	TAILLE_MAX = 20,
	INTENSITE_MAX = 4,
	DUREE_MAX = 600, -- options.Duree / DureeMax max (s)
	LUMIERES_MAX = 8, -- PointLight d'effets allumées simultanément par environnement Luau (aucun chiffre documenté)
	PORTEE_LUMIERE_MAX = 60, -- Range max appliqué (valeur moteur non documentée localement)
	MARGE_DEBRIS = 10, -- filet Debris : durée prévue + MARGE_DEBRIS s (survit à la mort du script appelant)
	FUMEE_DUREE_VIE = 6, -- durée de vie des particules Smoke (non documentée) : délai avant destruction
	DUREE_RESEAU_MAX = 10, -- DureeMax imposée aux effets reçus par Reseau (aucune poignée côté client)
	DIFFUSIONS_PAR_SECONDE = 60, -- Reseau.Diffuser : débit max par serveur
	NOM_MAX = 64, -- longueur max d'un nom de recette
	ECLAIR_SEGMENTS_MAX = 14,
}

return Limites
