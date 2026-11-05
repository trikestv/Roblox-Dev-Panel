--!strict
-- Kit VFX : effets visuels par recettes (particules, Beam, Trail, lumières), joués côté client.
--
--   local VFX = require(ReplicatedStorage.Kit.VFX)
--   VFX.Jouer("Impact", resultat.Position, { Normale = resultat.Normal })
--   local aura = VFX.Jouer("Aura", racine, { Couleur = Color3.fromRGB(255, 80, 80) }) -- continu
--   aura:Arreter()
--
-- Le serveur ne crée aucun effet : il valide (cooldown, droits, portée) puis diffuse avec le module enfant
-- Reseau (require(ReplicatedStorage.Kit.VFX.Reseau)). Ce module-ci ne requiert pas Reseau (pas de cycle).
-- require sans effet de bord : aucune instance ni connexion avant le premier appel.

local CollectionService = game:GetService("CollectionService")
local ContentProvider = game:GetService("ContentProvider")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Effet = require(script.Effet)
local Limites = require(script.Limites)
local Outils = require(script.Outils)
local Recettes = require(script.Recettes)
local Sequences = require(script.Sequences)
local Textures = require(script.Textures)
local Types = require(script.Types)

export type NomRecette = Types.NomRecette
export type Cible = Types.Cible
export type OptionsVFX = Types.OptionsVFX
export type Poignee = Types.Poignee
export type Contexte = Types.Contexte
export type Plan = Types.Plan
export type Recette = Types.Recette

type Reglages = Effet.Reglages

local VFX = {}

VFX.Sequences = Sequences
VFX.Textures = Textures
VFX.Limites = Limites
VFX.TAG = Outils.TAG

-- Registre de cet environnement Luau : recettes intégrées puis VFX.Definir.
local registre: { [string]: Recette } = Recettes

local CLES_OPTIONS: { [string]: boolean } = {
	Couleur = true,
	Taille = true,
	Intensite = true,
	Duree = true,
	DureeMax = true,
	Vers = true,
	Normale = true,
	Parent = true,
	Conserver = true,
}

local function nomsTries(): { string }
	local noms: { string } = {}
	for nom in registre do
		table.insert(noms, nom)
	end
	table.sort(noms)
	return noms
end

-- Erreurs de validation : `niveau` désigne le code appelant de l'API publique.
local function validerCible(valeur: any, quoi: string, niveau: number): Cible
	local genre = typeof(valeur)
	if genre == "Vector3" then
		if not Outils.vecteurFini(valeur) then
			error(`{quoi} : Vector3 non fini (NaN ou infini)`, niveau)
		end
		return valeur
	elseif genre == "CFrame" then
		if not Outils.cframeFini(valeur) then
			error(`{quoi} : CFrame non fini (NaN ou infini)`, niveau)
		end
		return valeur
	elseif genre == "Instance" and (valeur:IsA("BasePart") or valeur:IsA("Attachment")) then
		return valeur
	end
	error(`{quoi} : BasePart, Attachment, Vector3 ou CFrame attendu (reçu {genre})`, niveau)
end

local function nombreOption(valeur: any, cle: string, mini: number, maxi: number): number?
	if valeur == nil then
		return nil
	end
	if typeof(valeur) ~= "number" or not Outils.fini(valeur) then
		error(`VFX.Jouer : options.{cle} doit être un nombre fini`, 4)
	end
	return math.clamp(valeur, mini, maxi)
end

local function reglagesDepuis(options: OptionsVFX?): Reglages
	if options ~= nil and type(options) ~= "table" then
		error("VFX.Jouer : options doit être une table", 3)
	end
	local brut: { [string]: any } = if options == nil then {} else options :: any
	for cle in brut do
		if not CLES_OPTIONS[cle] then
			warn(`[VFX] option inconnue ignorée : {cle}`)
		end
	end

	local couleur = brut.Couleur
	if couleur ~= nil and typeof(couleur) ~= "Color3" and typeof(couleur) ~= "ColorSequence" then
		error("VFX.Jouer : options.Couleur doit être un Color3 ou une ColorSequence", 3)
	end

	local vers: Cible? = nil
	if brut.Vers ~= nil then
		vers = validerCible(brut.Vers, "VFX.Jouer : options.Vers", 4)
	end

	local normale: Vector3? = nil
	local n = brut.Normale
	if n ~= nil then
		if typeof(n) ~= "Vector3" or not Outils.vecteurFini(n) or n.Magnitude < 1e-6 then
			error("VFX.Jouer : options.Normale doit être un Vector3 fini non nul", 3)
		end
		normale = n.Unit
	end

	local parent: (BasePart | Attachment)? = nil
	local p = brut.Parent
	if p ~= nil then
		-- Un IsA par branche : « IsA(a) or IsA(b) » ne raffine pas p au-delà d'Instance pour le vérificateur.
		-- Chaque branche remplit sa propre variable typée (BasePart, Attachment) : deux blocs « parent = p »
		-- identiques seraient pris par Selene pour un doublon alors que le raffinement de p y diffère.
		if typeof(p) == "Instance" and p:IsDescendantOf(Workspace) then
			local partie: BasePart? = nil
			local attache: Attachment? = nil
			if p:IsA("BasePart") then
				partie = p
			elseif p:IsA("Attachment") then
				attache = p
			end
			parent = partie or attache
		end
		if parent == nil then
			error("VFX.Jouer : options.Parent doit être une BasePart ou un Attachment dans Workspace", 3)
		end
	end

	local conserver = brut.Conserver
	if conserver ~= nil and type(conserver) ~= "boolean" then
		error("VFX.Jouer : options.Conserver doit être un booléen", 3)
	end

	return {
		Couleur = couleur,
		Taille = nombreOption(brut.Taille, "Taille", Limites.TAILLE_MIN, Limites.TAILLE_MAX) or 1,
		Intensite = nombreOption(brut.Intensite, "Intensite", 0, Limites.INTENSITE_MAX) or 1,
		Duree = nombreOption(brut.Duree, "Duree", 0, Limites.DUREE_MAX),
		DureeMax = nombreOption(brut.DureeMax, "DureeMax", 0, Limites.DUREE_MAX),
		Vers = vers,
		Normale = normale,
		Parent = parent,
		Conserver = conserver == true,
	}
end

--[[
	Joue la recette `nom` sur `cible`. Côté client (ou Edit pour un aperçu) ; refusé sur un serveur en jeu.
	Rafales : nettoyage automatique. Effets continus (Aura, Fumee, Trainee, Rayon) : jusqu'à poignee:Arreter()
	ou options.Duree. Cible hors Workspace : avertissement et poignée inerte (aucune erreur).
]]
function VFX.Jouer(nom: NomRecette | string, cible: Cible, options: OptionsVFX?): Poignee
	-- IsRunning et non IsEdit : IsEdit exige une capacité plugin, un script de jeu y provoque une erreur (Studio 0.745).
	if RunService:IsServer() and not RunService:IsClient() and RunService:IsRunning() then
		error(
			"VFX.Jouer : interdit côté serveur (effets répliqués à tous) ; valider puis appeler Reseau.Diffuser",
			2
		)
	end
	if typeof(nom) ~= "string" then
		error("VFX.Jouer : nom de recette (string) attendu", 2)
	end
	local recette = registre[nom]
	if recette == nil then
		error(`VFX.Jouer : recette inconnue « {nom} » (disponibles : {table.concat(nomsTries(), ", ")})`, 2)
	end
	local cibleValide = validerCible(cible, "VFX.Jouer : cible", 3)
	return Effet.Lancer(nom, recette, cibleValide, reglagesDepuis(options))
end

--[[
	Émet en rafale tous les ParticleEmitter de `conteneur` (lui compris) selon leurs attributs :
	EmitCount (nombre, requis), EmitDelay (s, facultatif). Convention répandue dans la communauté, pas une API
	Roblox. Les émetteurs sans EmitCount sont ignorés. multiplicateur (défaut 1) multiplie EmitCount.
	Utile pour des effets montés à la main dans Studio (gabarits clonés depuis ReplicatedStorage).
]]
function VFX.Emettre(conteneur: Instance, multiplicateur: number?): ()
	if typeof(conteneur) ~= "Instance" then
		error("VFX.Emettre : Instance attendue", 2)
	end
	local facteur = multiplicateur or 1
	if typeof(facteur) ~= "number" or not Outils.fini(facteur) or facteur < 0 then
		error("VFX.Emettre : multiplicateur doit être un nombre fini ≥ 0", 2)
	end
	Outils.emettre(Outils.collecterEmetteurs(conteneur), facteur)
end

--[[
	Ajoute ou remplace une recette dans le registre de cet environnement Luau. Pour Reseau.Diffuser, définir la
	même recette côté serveur aussi (module partagé requis par le client et le serveur) : le serveur refuse les
	noms absents de son registre.
]]
function VFX.Definir(nom: string, recette: Recette): ()
	if typeof(nom) ~= "string" or #nom == 0 or #nom > Limites.NOM_MAX or string.match(nom, "^[%w_]+$") == nil then
		error(`VFX.Definir : nom invalide (lettres, chiffres, _ ; {Limites.NOM_MAX} caractères max)`, 2)
	end
	if typeof(recette) ~= "function" then
		error("VFX.Definir : la recette doit être une fonction (ctx) -> Plan", 2)
	end
	registre[nom] = recette
end

function VFX.Existe(nom: string): boolean
	return typeof(nom) == "string" and registre[nom] ~= nil
end

-- Noms des recettes disponibles, triés.
function VFX.Lister(): { string }
	return nomsTries()
end

--[[
	Précharge les textures de VFX.Textures et renvoie leur statut ({ [uri] = Enum.AssetFetchStatus }).
	Cède (PreloadAsync) : appeler depuis un thread qui peut attendre. Sert aussi à valider un rbxassetid ajouté.
]]
function VFX.Precharger(): { [string]: Enum.AssetFetchStatus }
	local entrees: { [string]: any } = Textures :: any
	local temporaires: { Instance } = {}
	for _, valeur in entrees do
		if typeof(valeur) == "string" and valeur ~= "" then
			local emetteur = Instance.new("ParticleEmitter")
			emetteur.Enabled = false
			emetteur.Texture = valeur
			table.insert(temporaires, emetteur)
		end
	end
	local statuts: { [string]: Enum.AssetFetchStatus } = {}
	ContentProvider:PreloadAsync(temporaires, function(contenu: string, statut: Enum.AssetFetchStatus)
		statuts[contenu] = statut
	end)
	for _, emetteur in temporaires do
		emetteur:Destroy()
	end
	return statuts
end

--[[
	Gèle ou dégèle tous les effets de ce DataModel (tag VFX_Actif), quel que soit le script qui les a lancés.
	Les minuteries et tweens de ces effets continuent : préférer Poignee:Figer quand la poignée est disponible.
	Renvoie le nombre de racines touchées.
]]
function VFX.FigerTout(fige: boolean): number
	local racines = CollectionService:GetTagged(Outils.TAG)
	for _, racine in racines do
		Outils.figer(racine, fige == true)
	end
	return #racines
end

-- Détruit tous les effets de ce DataModel (tag VFX_Actif). Renvoie le nombre de racines détruites.
function VFX.NettoyerTout(): number
	local racines = CollectionService:GetTagged(Outils.TAG)
	for _, racine in racines do
		racine:Destroy()
	end
	return #racines
end

return VFX
