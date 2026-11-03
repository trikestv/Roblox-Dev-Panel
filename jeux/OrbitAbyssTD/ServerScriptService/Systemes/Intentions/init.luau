--!strict
-- Intentions : crée le remote Intention et seul connecte OnServerEvent (ARCHITECTURE §6, MON-11, LAC-42).
-- Seau global, en-tête, seau par intention, corps, puis le propriétaire, qui valide l'état. Un dépassement est ignoré et
-- compté, jamais de kick. Le coût d'un message refusé reste constant : rien n'est copié avant les seaux.
local Players = game:GetService("Players")

local Config = require("@game/ReplicatedStorage/Config")
local Types = require("@game/ReplicatedStorage/Noyau/Types")
local Seau = require("@self/Seau")
local Valider = require("@self/Valider")

export type Traitant = (joueur: Player, idRequete: number, valeurs: { any }) -> ()

type SeauxJoueur = { global: Seau.EtatSeau, parNom: { [string]: Seau.EtatSeau } }

local Intentions = {}

local contexte: Valider.Contexte
local seauGlobal: Types.Seau
local seaux: { [Player]: SeauxJoueur } = {}
local traitants: { [string]: Traitant } = {}
local ignores: { [string]: number } = {} -- clés fermées, jamais une chaîne du client

local function ignorer(raison: string)
	ignores[raison] = (ignores[raison] or 0) + 1
end

local function surIntention(joueur: Player, nom: unknown, idRequete: unknown, ...: unknown)
	local siens = seaux[joueur]
	if siens == nil then
		return -- message arrivé après le départ
	end
	local maintenant = os.clock()
	if not Seau.prendre(siens.global, seauGlobal, maintenant) then
		ignorer("seauGlobal")
		return
	end

	local schema, raisonEntete = Valider.entete(contexte, nom, idRequete)
	if schema == nil then
		ignorer(raisonEntete or "nom")
		return
	end
	local cle = nom :: string -- clé d'un schéma : l'ensemble des seaux reste borné
	local seau = siens.parNom[cle]
	if seau == nil then
		seau = Seau.creer(schema.seau, maintenant)
		siens.parNom[cle] = seau
	end
	if not Seau.prendre(seau, schema.seau, maintenant) then
		ignorer("seauIntention")
		return
	end

	local valeurs, raisonCorps = Valider.corps(contexte, schema, ...)
	if valeurs == nil then
		ignorer(raisonCorps or "argument")
		return
	end
	local traitant = traitants[cle]
	if traitant == nil then
		ignorer("sansTraitant")
		return
	end
	traitant(joueur, idRequete :: number, valeurs)
end

local function surJoueur(joueur: Player)
	seaux[joueur] = { global = Seau.creer(seauGlobal, os.clock()), parNom = {} }
end

function Intentions.Initialiser(dossier: Folder, mode: Types.ModePlace)
	local cfg = Config.Intentions
	contexte = { intentions = cfg, sections = Valider.sections(Config), mode = mode }
	seauGlobal = if mode == "partie" then cfg.seauPartie else cfg.seauHub

	Players.PlayerAdded:Connect(surJoueur)
	Players.PlayerRemoving:Connect(function(joueur: Player)
		seaux[joueur] = nil
	end)
	for _, joueur in Players:GetPlayers() do
		surJoueur(joueur)
	end

	local remote = Instance.new("RemoteEvent")
	remote.Name = "Intention"
	remote.OnServerEvent:Connect(surIntention)
	remote.Parent = dossier
end

-- Le propriétaire d'une intention se déclare. Une intention sans propriétaire est ignorée et comptée.
function Intentions.Brancher(nom: Types.NomIntention, traitant: Traitant)
	traitants[nom] = traitant
end

function Intentions.Ignores(): { [string]: number }
	return table.clone(ignores)
end

return Intentions
