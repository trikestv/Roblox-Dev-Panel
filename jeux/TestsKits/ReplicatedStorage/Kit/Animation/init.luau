--!strict
-- Kit Animation : animations de personnages et d'objets, écrites en Luau (données versionnées), testées dans
-- Studio par Claude via le MCP, publiées par l'utilisateur (un clic), jouées avec un lecteur unique.
--
--   local Animation = require(ReplicatedStorage.Kit.Animation)
--   local clip = Animation.Creer(Animation.Poses.Salut)            -- KeyframeSequence (rig R15)
--   local lecteur = Animation.Pour(humanoid)                        -- client : son perso ; serveur : PNJ
--   lecteur:Jouer("Salut")                                          -- ID publié lu dans Animation.Ids
--   local tour = Animation.Procedural.Tourner(piece, { Vitesse = 120 })
--   tour:Arreter()
--
-- Modules enfants : R15 (hiérarchie, joints, symétrie), Sequence (définition → KeyframeSequence, miroir,
-- ID temporaire), Poses (aides en degrés + exemples Salut, Attaque, IdleRespiration, SautDeJoie),
-- Apercu (poses figées pour captures : Edit / playtest), Joueur (lecture en jeu), Procedural (objets),
-- Ids (IDs publiés), Types. require sans effet de bord : aucune instance ni connexion avant un appel.

local Apercu = require(script.Apercu)
local Ids = require(script.Ids)
local Joueur = require(script.Joueur)
local Poses = require(script.Poses)
local Procedural = require(script.Procedural)
local R15 = require(script.R15)
local Sequence = require(script.Sequence)
local Types = require(script.Types)

export type DefinitionAnimation = Types.DefinitionAnimation
export type Image = Types.Image
export type Marqueur = Types.Marqueur
export type Style = Types.Style
export type Direction = Types.Direction
export type Hierarchie = Types.Hierarchie
export type Articulation = Types.Articulation
export type OptionsSequence = Types.OptionsSequence
export type OptionsLecture = Types.OptionsLecture
export type Source = Types.Source
export type Lecteur = Types.Lecteur
export type Poignee = Types.Poignee
export type PoigneePorte = Types.PoigneePorte
export type OptionsTourner = Procedural.OptionsTourner
export type OptionsFlotter = Procedural.OptionsFlotter
export type OptionsPulser = Procedural.OptionsPulser
export type OptionsPorte = Procedural.OptionsPorte
export type OptionsRecul = Procedural.OptionsRecul
export type OptionsRig = Apercu.OptionsRig
export type VueCamera = Apercu.VueCamera

local Animation = {
	R15 = R15,
	Sequence = Sequence,
	Poses = Poses,
	Apercu = Apercu,
	Joueur = Joueur,
	Procedural = Procedural,
	Ids = Ids,

	-- Raccourcis
	Creer = Sequence.Creer,
	Miroir = Sequence.Miroir,
	Pour = Joueur.Pour,
}

return Animation
