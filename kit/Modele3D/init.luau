--!strict
-- Kit Modele3D : préparation et contrôle des modèles 3D dans Studio (après File > Import, generate_mesh,
-- generate_procedural_model ou insert_asset), et meshes reconstruits depuis des données Luau exportées de Blender.
--
-- Dans execute_luau (datamodel_type Edit), requérir un CLONE : require met en cache le résultat par
-- environnement Luau [ModuleScript.yaml], un module modifié sur disque ne serait sinon pas relu.
--   local M = require(game:GetService("ReplicatedStorage").Kit.Modele3D:Clone())
--   local r = M.Configurer(workspace.Caisse, { Categorie = "Decor", Destination = "ReplicatedStorage" })
--   return M.Rapport.Texte(r.Rapport)
--
-- Modules enfants : Preparer (Edit ou serveur), Rapport (partout), MeshDepuisDonnees (Edit ou client), Types.
-- require sans effet de bord : aucune instance ni connexion avant le premier appel.

local MeshDepuisDonnees = require(script.MeshDepuisDonnees)
local Preparer = require(script.Preparer)
local Rapport = require(script.Rapport)
local Types = require(script.Types)

export type Categorie = Types.Categorie
export type ModePivot = Types.ModePivot
export type Destination = Types.Destination
export type OptionsPreparation = Types.OptionsPreparation
export type RapportPreparation = Types.RapportPreparation
export type OptionsRapport = Types.OptionsRapport
export type RapportModele = Types.RapportModele
export type DonneesMaillage = Types.DonneesMaillage
export type OptionsConstruction = Types.OptionsConstruction
export type OptionsAncre = Types.OptionsAncre
export type OptionsSuivi = Types.OptionsSuivi

local Modele3D = {
	Preparer = Preparer,
	Rapport = Rapport,
	MeshDepuisDonnees = MeshDepuisDonnees,

	-- Raccourcis.
	Configurer = Preparer.Configurer,
	Dupliquer = Preparer.Dupliquer,
	Analyser = Rapport.Analyser,
	Construire = MeshDepuisDonnees.Construire,
	PoserAncre = MeshDepuisDonnees.PoserAncre,
	SuivreAncres = MeshDepuisDonnees.SuivreAncres,
}

return Modele3D
