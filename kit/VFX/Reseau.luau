--!strict
-- Diffusion serveur → clients des effets du kit VFX : le serveur valide, chaque client rend.
--
-- Serveur (Script dans ServerScriptService) :
--   local Reseau = require(ReplicatedStorage.Kit.VFX.Reseau)
--   Reseau.Initialiser() -- au démarrage
--   -- seulement après la validation gameplay (cooldown, droits, portée : ne jamais croire le client) :
--   Reseau.Diffuser("Explosion", position, { Taille = 2 }, { Rayon = 300, Sauf = tireur })
-- Client (un seul script client) :
--   require(ReplicatedStorage.Kit.VFX.Reseau).Ecouter()
--
-- Remotes créés par le serveur à l'exécution dans ReplicatedStorage (refusé en Edit : rien n'est sauvegardé
-- avec la place ni synchronisé) : "VFX_Diffusion" (UnreliableRemoteEvent, défaut : éphémère, ≤ 1000 octets,
-- perdu si aucun client n'écoute) et "VFX_DiffusionFiable" (RemoteEvent : Diffusion.Fiable = true).
-- Charge utile : nom de recette (doit exister dans le registre du serveur ET du client), cible, CFrame de repli
-- (cible instance non streamée chez le client), options sérialisables. Jamais d'ID d'asset, de chemin, de
-- quantité arbitraire ni Conserver : le client rejoue une recette connue, bornée par Limites.DUREE_RESEAU_MAX.
-- Prédiction locale : le joueur à l'origine joue l'effet tout de suite chez lui ; le serveur l'exclut (Sauf).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local VFX = require(script.Parent)
local Limites = require(script.Parent.Limites)
local Outils = require(script.Parent.Outils)
local Types = require(script.Parent.Types)

type Cible = Types.Cible
type OptionsVFX = Types.OptionsVFX

export type Diffusion = {
	Rayon: number?, -- seulement les joueurs dont le personnage est à moins de Rayon studs de la cible
	Sauf: Player?, -- joueur exclu (il a déjà joué l'effet en local)
	Fiable: boolean?, -- RemoteEvent fiable au lieu de l'UnreliableRemoteEvent (effet qui ne doit pas se perdre)
}

local Reseau = {}

Reseau.NOM_RAPIDE = "VFX_Diffusion"
Reseau.NOM_FIABLE = "VFX_DiffusionFiable"

local CLES_NOMBRES = { "Taille", "Intensite", "Duree", "DureeMax" }

local rapide: UnreliableRemoteEvent? = nil
local fiable: RemoteEvent? = nil
local fenetreDebut = 0
local fenetreCompte = 0
local debitSignale = false
local ecoute: { RBXScriptConnection }? = nil

local function couleurValide(couleur: Color3): boolean
	return Outils.fini(couleur.R) and Outils.fini(couleur.G) and Outils.fini(couleur.B)
end

local function nombreValide(valeur: any): boolean
	return typeof(valeur) == "number" and Outils.fini(valeur) and valeur >= 0
end

local function parentValide(valeur: any): boolean
	return typeof(valeur) == "Instance"
		and (valeur:IsA("BasePart") or valeur:IsA("Attachment"))
		and valeur:IsDescendantOf(Workspace)
end

-- Position monde d'une cible valide (types et valeurs vérifiés), sinon nil.
local function positionDe(cible: any): Vector3?
	local genre = typeof(cible)
	if genre == "Vector3" then
		return if Outils.vecteurFini(cible) then cible else nil
	elseif genre == "CFrame" then
		return if Outils.cframeFini(cible) then cible.Position else nil
	elseif genre == "Instance" and cible:IsDescendantOf(Workspace) then
		if cible:IsA("BasePart") then
			return cible.CFrame.Position
		elseif cible:IsA("Attachment") then
			return cible.WorldCFrame.Position
		end
	end
	return nil
end

-- Serveur : options → table sérialisable (clés connues uniquement). nil + message si une valeur est invalide.
local function serialiser(options: OptionsVFX?): ({ [string]: any }?, string?)
	if options == nil then
		return nil, nil
	end
	if type(options) ~= "table" then
		return nil, "options doit être une table"
	end
	local brut: { [string]: any } = options :: any
	local sortie: { [string]: any } = {}

	local couleur = brut.Couleur
	if couleur ~= nil then
		if typeof(couleur) == "ColorSequence" or (typeof(couleur) == "Color3" and couleurValide(couleur)) then
			sortie.Couleur = couleur
		else
			return nil, "Couleur invalide (Color3 fini ou ColorSequence)"
		end
	end
	for _, cle in CLES_NOMBRES do
		local valeur = brut[cle]
		if valeur ~= nil then
			if not nombreValide(valeur) then
				return nil, `{cle} invalide (nombre fini ≥ 0)`
			end
			sortie[cle] = valeur
		end
	end
	local vers = brut.Vers
	if vers ~= nil then
		local position = positionDe(vers)
		if position == nil then
			return nil, "Vers invalide (BasePart/Attachment dans Workspace, Vector3 ou CFrame finis)"
		end
		sortie.Vers = vers
		if typeof(vers) == "Instance" then
			sortie.VersRepli = CFrame.new(position)
		end
	end
	local normale = brut.Normale
	if normale ~= nil then
		if typeof(normale) ~= "Vector3" or not Outils.vecteurFini(normale) or normale.Magnitude < 1e-6 then
			return nil, "Normale invalide (Vector3 fini non nul)"
		end
		sortie.Normale = normale
	end
	local parent = brut.Parent
	if parent ~= nil then
		if not parentValide(parent) then
			return nil, "Parent invalide (BasePart ou Attachment dans Workspace)"
		end
		sortie.Parent = parent
	end
	if next(sortie) == nil then
		return nil, nil
	end
	return sortie, nil
end

-- Client : revalidation à la réception (streaming, versions de kit différentes). Clés inconnues ignorées.
local function optionsRecues(brut: any): OptionsVFX
	local options: OptionsVFX = {}
	if type(brut) == "table" then
		local couleur = brut.Couleur
		-- selene: allow(if_same_then_else)
		if typeof(couleur) == "ColorSequence" then -- branches séparées : raffinement de type par typeof
			options.Couleur = couleur
		elseif typeof(couleur) == "Color3" and couleurValide(couleur) then
			options.Couleur = couleur
		end
		if nombreValide(brut.Taille) then
			options.Taille = brut.Taille
		end
		if nombreValide(brut.Intensite) then
			options.Intensite = brut.Intensite
		end
		if nombreValide(brut.Duree) then
			options.Duree = brut.Duree
		end
		if nombreValide(brut.DureeMax) then
			options.DureeMax = brut.DureeMax
		end
		if positionDe(brut.Vers) ~= nil then
			options.Vers = brut.Vers
		elseif typeof(brut.VersRepli) == "CFrame" and Outils.cframeFini(brut.VersRepli) then
			options.Vers = brut.VersRepli
		end
		local normale = brut.Normale
		if typeof(normale) == "Vector3" and Outils.vecteurFini(normale) and normale.Magnitude > 1e-6 then
			options.Normale = normale
		end
		if parentValide(brut.Parent) then
			options.Parent = brut.Parent
		end
	end
	-- Aucune poignée côté client : tout effet reçu s'arrête au plus tard après DUREE_RESEAU_MAX s.
	options.DureeMax = math.min(options.DureeMax or Limites.DUREE_RESEAU_MAX, Limites.DUREE_RESEAU_MAX)
	return options
end

local function recevoir(nom: any, cible: any, repli: any, options: any)
	if typeof(nom) ~= "string" or #nom > Limites.NOM_MAX or not VFX.Existe(nom) then
		return
	end
	local cibleFinale: Cible? = nil
	if positionDe(cible) ~= nil then
		cibleFinale = cible
	elseif typeof(repli) == "CFrame" and Outils.cframeFini(repli) then
		cibleFinale = repli -- instance pas (encore) streamée chez ce client
	end
	if cibleFinale == nil then
		return
	end
	local ok, erreur = pcall(VFX.Jouer, nom, cibleFinale, optionsRecues(options))
	if not ok then
		warn(`[VFX] Reseau : {erreur}`)
	end
end

-- Serveur, en jeu : crée (ou retrouve) les deux remotes dans ReplicatedStorage. Idempotent.
function Reseau.Initialiser(): ()
	-- IsRunning et non IsEdit : IsEdit exige une capacité plugin, un script de jeu y provoque une erreur (Studio 0.745).
	if not RunService:IsServer() or not RunService:IsRunning() then
		error("Reseau.Initialiser : serveur en jeu uniquement (ni client, ni mode Edit)", 2)
	end
	if rapide == nil then
		local existant = ReplicatedStorage:FindFirstChild(Reseau.NOM_RAPIDE)
		if existant == nil then
			local nouveau = Instance.new("UnreliableRemoteEvent")
			nouveau.Name = Reseau.NOM_RAPIDE
			nouveau.Parent = ReplicatedStorage
			rapide = nouveau
		elseif existant:IsA("UnreliableRemoteEvent") then
			rapide = existant
		else
			error(`Reseau.Initialiser : ReplicatedStorage.{Reseau.NOM_RAPIDE} n'est pas un UnreliableRemoteEvent`, 2)
		end
	end
	if fiable == nil then
		local existant = ReplicatedStorage:FindFirstChild(Reseau.NOM_FIABLE)
		if existant == nil then
			local nouveau = Instance.new("RemoteEvent")
			nouveau.Name = Reseau.NOM_FIABLE
			nouveau.Parent = ReplicatedStorage
			fiable = nouveau
		elseif existant:IsA("RemoteEvent") then
			fiable = existant
		else
			error(`Reseau.Initialiser : ReplicatedStorage.{Reseau.NOM_FIABLE} n'est pas un RemoteEvent`, 2)
		end
	end
end

--[[
	Serveur, en jeu : demande aux clients de jouer la recette `nom`. À appeler APRÈS la validation gameplay.
	Entrées invalides : avertissement, rien n'est envoyé. Renvoie le nombre de joueurs visés.
	Débit global plafonné à Limites.DIFFUSIONS_PAR_SECONDE (protège la bande passante en cas de boucle).
]]
function Reseau.Diffuser(
	nom: Types.NomRecette | string,
	cible: Cible,
	options: OptionsVFX?,
	diffusion: Diffusion?
): number
	-- IsRunning et non IsEdit : IsEdit exige une capacité plugin, un script de jeu y provoque une erreur (Studio 0.745).
	if not RunService:IsServer() or not RunService:IsRunning() then
		error("Reseau.Diffuser : serveur en jeu uniquement", 2)
	end
	if typeof(nom) ~= "string" or not VFX.Existe(nom) then
		warn(
			`[VFX] Reseau.Diffuser : recette inconnue du serveur « {tostring(nom)} » (VFX.Definir côté serveur aussi)`
		)
		return 0
	end
	local position = positionDe(cible)
	if position == nil then
		warn("[VFX] Reseau.Diffuser : cible invalide (BasePart/Attachment dans Workspace, Vector3 ou CFrame finis)")
		return 0
	end
	local charge, erreur = serialiser(options)
	if erreur then
		warn(`[VFX] Reseau.Diffuser : {erreur}`)
		return 0
	end
	local reglage: Diffusion = diffusion or {}
	local rayon = reglage.Rayon
	if rayon ~= nil and not (typeof(rayon) == "number" and Outils.fini(rayon) and rayon > 0) then
		warn("[VFX] Reseau.Diffuser : Diffusion.Rayon doit être un nombre > 0")
		return 0
	end
	local sauf = reglage.Sauf
	if sauf ~= nil and not (typeof(sauf) == "Instance" and sauf:IsA("Player")) then
		warn("[VFX] Reseau.Diffuser : Diffusion.Sauf doit être un Player")
		return 0
	end

	local maintenant = os.clock()
	if maintenant - fenetreDebut >= 1 then
		fenetreDebut = maintenant
		fenetreCompte = 0
		debitSignale = false
	end
	if fenetreCompte >= Limites.DIFFUSIONS_PAR_SECONDE then
		if not debitSignale then
			debitSignale = true
			warn(`[VFX] Reseau.Diffuser : plus de {Limites.DIFFUSIONS_PAR_SECONDE} diffusions/s, excédent ignoré`)
		end
		return 0
	end
	fenetreCompte += 1
	Reseau.Initialiser()

	-- Destinataires : nil = tous les joueurs.
	local destinataires: { Player }? = nil
	if rayon ~= nil or sauf ~= nil then
		local liste: { Player } = {}
		for _, joueur in Players:GetPlayers() do
			if joueur ~= sauf then
				local garde = true
				if rayon then
					local personnage = joueur.Character
					garde = personnage ~= nil and (personnage:GetPivot().Position - position).Magnitude <= rayon
				end
				if garde then
					table.insert(liste, joueur)
				end
			end
		end
		destinataires = liste
	end

	local repli: CFrame? = if typeof(cible) == "Instance" then CFrame.new(position) else nil
	local evenementFiable, evenementRapide = fiable, rapide
	if reglage.Fiable == true and evenementFiable then
		if destinataires then
			for _, joueur in destinataires do
				evenementFiable:FireClient(joueur, nom, cible, repli, charge)
			end
		else
			evenementFiable:FireAllClients(nom, cible, repli, charge)
		end
	elseif evenementRapide then
		if destinataires then
			for _, joueur in destinataires do
				evenementRapide:FireClient(joueur, nom, cible, repli, charge)
			end
		else
			evenementRapide:FireAllClients(nom, cible, repli, charge)
		end
	end
	return if destinataires then #destinataires else #Players:GetPlayers()
end

-- Client : coupe l'écoute lancée par Reseau.Ecouter.
function Reseau.Arreter(): ()
	local connexions = ecoute
	ecoute = nil
	if connexions then
		for _, connexion in connexions do
			connexion:Disconnect()
		end
	end
end

--[[
	Client : rejoue localement les effets diffusés par le serveur. Idempotent : un second appel dans le même
	environnement Luau (ex. Main.local.luau du jeu + DemoVFX.client.luau) ne fait rien et renvoie le même arrêt.
	Attend les remotes sans délai max : « Infinite yield possible » dans la console si le serveur n'a pas
	appelé Reseau.Initialiser. Renvoie la fonction d'arrêt.
]]
function Reseau.Ecouter(): () -> ()
	if not RunService:IsClient() then
		error("Reseau.Ecouter : client uniquement", 2)
	end
	if ecoute ~= nil then
		return Reseau.Arreter
	end
	local connexions: { RBXScriptConnection } = {}
	ecoute = connexions
	task.spawn(function()
		local evenement = ReplicatedStorage:WaitForChild(Reseau.NOM_RAPIDE)
		if ecoute == connexions and evenement:IsA("UnreliableRemoteEvent") then
			table.insert(connexions, evenement.OnClientEvent:Connect(recevoir))
		end
	end)
	task.spawn(function()
		local evenement = ReplicatedStorage:WaitForChild(Reseau.NOM_FIABLE)
		if ecoute == connexions and evenement:IsA("RemoteEvent") then
			table.insert(connexions, evenement.OnClientEvent:Connect(recevoir))
		end
	end)
	return Reseau.Arreter
end

return Reseau
