--!strict
-- FauxMonde : Main et les systèmes serveur exécutés sous Lune, sur de faux services (ARCHITECTURE §8.1). Une majuscule : lancer.luau
-- ne le joue pas, il sert à serveur/coquille et à client/. Studio reste seul juge des API Roblox.
local fs = require("@lune/fs")
local luau = require("@lune/luau")

local Config = require("@game/ReplicatedStorage/Config")
local Protocole = require("@game/ReplicatedStorage/Protocole")

local Aide = require("../Aide")

local RACINE = Aide.racine()
local IMAGE = 1 / 60

local function signal(): any
	local connexions: { any } = {}
	local s: any = {}
	function s.Connect(_, f: any)
		table.insert(connexions, f)
	end
	function s.Once(_, f: any)
		local unique: any
		unique = function(...)
			table.remove(connexions, table.find(connexions, unique))
			f(...)
		end
		table.insert(connexions, unique)
	end
	function s.feu(...)
		for _, f in table.clone(connexions) do
			f(...)
		end
	end
	return s
end

export type Options = { config: any?, studio: boolean?, gameId: number?, reserve: boolean?, configQuiLeve: boolean? }

local function creerMonde(options: Options): any
	local m: any = { instances = {}, liste = {}, alertes = {}, sorties = {}, differes = {}, temps = 0, lus = {} }
	m.config = options.config or Config

	local function instance(classe: string): any
		local objet: any = { ClassName = classe, Name = classe, attributs = {}, envois = {}, OnServerEvent = signal() }
		function objet.SetAttribute(_, nom: string, valeur: any)
			objet.attributs[nom] = valeur
		end
		function objet.FireClient(_, joueur: any, valeur: any)
			table.insert(objet.envois, { joueur = joueur, valeur = valeur })
		end
		table.insert(m.instances, objet)
		return objet
	end

	local Players = instance("Players")
	Players.CharacterAutoLoads = true
	Players.RespawnTime = 5
	Players.PlayerAdded, Players.PlayerRemoving = signal(), signal()
	function Players.GetPlayers(): { any }
		return table.clone(m.liste)
	end
	function Players.GetPlayerByUserId(_, id: number): any
		for _, joueur in m.liste do
			if joueur.UserId == id then
				return joueur
			end
		end
		return nil
	end
	m.Players = Players

	local RunService = instance("RunService")
	RunService.Heartbeat = signal()
	function RunService.IsStudio(): boolean
		return options.studio ~= false
	end
	local espace = instance("Workspace")
	function espace.GetServerTimeNow(): number
		return 1000 + m.temps
	end
	m.espace = espace

	local services: { [string]: any } = {
		Players = Players,
		RunService = RunService,
		ReplicatedStorage = instance("ReplicatedStorage"),
		ServerStorage = instance("ServerStorage"),
	}
	m.services = services
	local jeu: any = {
		GameId = options.gameId or 0,
		PrivateServerId = if options.reserve then "guid" else "",
		PrivateServerOwnerId = 0,
	}
	function jeu.GetService(_, nom: string): any
		return services[nom]
	end

	local env: { [string]: any } = {
		game = jeu,
		workspace = espace,
		Instance = {
			new = instance,
		},
		CFrame = {
			new = function(x: number, y: number, z: number)
				return { x = x, y = y, z = z }
			end,
		},
		Random = {
			new = function()
				return {
					NextInteger = function()
						return 1234
					end,
				}
			end,
		},
		task = {
			spawn = function(f: any, ...: any)
				f(...)
			end,
			delay = function(duree: number, f: any, ...: any)
				table.insert(m.differes, { duree = duree, f = f, args = { ... } })
			end,
		},
		warn = function(message: any)
			table.insert(m.alertes, tostring(message))
		end,
		print = function(message: any)
			table.insert(m.sorties, tostring(message))
		end,
		os = {
			clock = function(): number
				return m.temps
			end,
		},
	}

	-- Le noyau et la config sont les vrais modules ; ce qui lit game passe par le faux environnement.
	local cache: { [string]: any } = {}
	local charger: (chemin: string) -> any

	local function executer(fichier: string, base: string): any
		local environnement = table.clone(env)
		environnement.require = function(chemin: string): any
			local complet = if string.sub(chemin, 1, 6) == "@self/" then `{base}/{string.sub(chemin, 7)}` else chemin
			return charger(complet)
		end
		return luau.load(fs.readFile(fichier), { debugName = fichier, environment = environnement })()
	end

	charger = function(chemin: string): any
		if cache[chemin] == nil then
			if chemin == "@game/ReplicatedStorage/Config" then
				if options.configQuiLeve then
					error("faute de config")
				end
				cache[chemin] = options.config or Config
			elseif string.sub(chemin, 1, 25) == "@game/ServerScriptService" then
				local relatif = RACINE .. string.sub(chemin, 6)
				local fichier = if fs.isFile(`{relatif}.luau`) then `{relatif}.luau` else `{relatif}/init.luau`
				cache[chemin] = executer(fichier, chemin)
			else
				cache[chemin] = (require :: any)(chemin)
			end
		end
		return cache[chemin]
	end

	function m.demarrer()
		executer(`{RACINE}/ServerScriptService/Main.server.luau`, "@game/ServerScriptService")
	end

	-- Un module tel que le serveur le voit : son état aussi, celui de la partie en cours.
	function m.module(chemin: string): any
		return charger(chemin)
	end

	function m.instance(nom: string): any
		for _, objet in m.instances do
			if objet.Name == nom then
				return objet
			end
		end
		return nil
	end

	function m.joueur(id: number): any
		local joueur: any = { UserId = id, Name = `Joueur{id}`, Parent = Players, chargements = 0 }
		function joueur.LoadCharacterAsync()
			joueur.chargements += 1
			local humanoid = { Died = signal() }
			joueur.Character = {
				humanoid = humanoid,
				PivotTo = function(self: any, cadre: any)
					self.pivot = cadre
				end,
				FindFirstChildOfClass = function()
					return humanoid
				end,
			}
		end
		return joueur
	end

	function m.entrer(joueur: any)
		table.insert(m.liste, joueur)
		Players.PlayerAdded.feu(joueur)
	end

	function m.sortir(joueur: any)
		Players.PlayerRemoving.feu(joueur)
		table.remove(m.liste, table.find(m.liste, joueur))
		joueur.Parent = nil
	end

	function m.images(nombre: number)
		for _ = 1, nombre do
			m.temps += IMAGE
			RunService.Heartbeat.feu(IMAGE)
		end
	end

	function m.intention(joueur: any, ...: any)
		m.instance("Intention").OnServerEvent.feu(joueur, ...)
	end

	-- Les envois d'un remote à ce joueur depuis le dernier appel, décodés.
	local function recus(nomRemote: string, joueur: any, decoder: (buffer) -> any): { any }
		local envois = m.instance(nomRemote).envois
		local cle = `{nomRemote}{joueur.UserId}`
		local liste: { any } = {}
		for i = (m.lus[cle] or 0) + 1, #envois do
			if envois[i].joueur == joueur then
				table.insert(liste, decoder(envois[i].valeur))
			end
		end
		m.lus[cle] = #envois
		return liste
	end

	function m.lots(joueur: any): { Protocole.Lot }
		return recus("Partie", joueur, Protocole.decoderLot)
	end

	function m.rapides(joueur: any): { Protocole.Rapide }
		return recus("PartieRapide", joueur, Protocole.decoderRapide)
	end

	function m.debug(commande: string, valeur: any): any
		return m.instance("DebugPartie").OnInvoke(commande, valeur)
	end

	return m
end

return creerMonde
