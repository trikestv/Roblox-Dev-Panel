--!strict
-- Textures des recettes. Seule texture de particule intégrée confirmée : sparkles_main.dds
-- (valeur par défaut de ParticleEmitter.Texture, Full-API-Dump). Les emplacements facultatifs restent nil :
-- la recette se replie alors sur Etincelle, sur Smoke intégré ou sur une couleur unie (Beam/Trail sans texture).
--
-- Remplir un emplacement : coller "rbxassetid://<id>" (asset image importé ou du Creator Store), puis valider
-- avec VFX.Precharger() (statut Enum.AssetFetchStatus.Success) et une capture. Modifiable aussi à l'exécution,
-- côté client, avant le premier VFX.Jouer : require(Kit.VFX.Textures).Fumee = "rbxassetid://...".
-- Candidats tirés des tutoriels officiels (à vérifier : assets modérables) : skill vfx-roblox, section Textures.

export type TableTextures = {
	Etincelle: string,
	Fumee: string?, -- bouffée grise aux bords flous (Impact, Explosion, Fumee) ; sinon Smoke intégré ou omis
	Halo: string?, -- cercle flou (lueurs d'Aura) ; sinon Etincelle
	Croix: string?, -- symbole de soin (Soin) ; sinon Etincelle
	Trainee: string?, -- dégradé pour Trail (Trainee) ; sinon couleur unie
	Faisceau: string?, -- motif défilant pour Beam (Rayon) ; sinon couleur unie
}

local Textures: TableTextures = {
	Etincelle = "rbxasset://textures/particles/sparkles_main.dds",
}

return Textures
