--!strict
-- BancReseau : un client sans Roblox branché sur le vrai serveur de FauxMonde. Les paquets réellement envoyés par Diffusion
-- traversent un réseau simulé (latence, pertes, heure serveur décalée), puis entrent dans le vrai Miroir, à 60 images par seconde.
local Config = require("@game/ReplicatedStorage/Config")
local Miroir = require("@game/ReplicatedStorage/Client/Systeme/Miroir")
local Protocole = require("@game/ReplicatedStorage/Protocole")
local Stats = require("@game/ReplicatedStorage/Noyau/Stats")
local Types = require("@game/ReplicatedStorage/Noyau/Types")

local BancReseau = {}

BancReseau.IMAGE = 1 / 60

export type Options = {
	latence: number?, -- secondes, à l'aller
	gigue: ((i: number) -> number)?, -- secondes de plus, par paquet non fiable : il peut doubler le précédent
	perdre: ((i: number) -> boolean)?, -- paquets non fiables seulement
	decalage: number?, -- erreur de GetServerTimeNow du client, en secondes
}

type Reception = { t: number, fiable: boolean, charge: buffer }

export type ClientBanc = {
	miroir: Miroir.Miroir?,
	entrees: number,
	sorties: number,
	relever: () -> (),
	livrer: () -> (),
	image: (dt: number) -> (),
	maintenant: () -> number,
}

function BancReseau.client(m: any, joueur: any, options: Options?): ClientBanc
	local reglage: Options = options or {}
	local latence, decalage = reglage.latence or 0, reglage.decalage or 0
	local file: { Reception } = {}
	local lus: { [string]: number } = { Partie = 0, PartieRapide = 0 }
	local rangRapide = 0
	local c: ClientBanc

	local function maintenant(): number
		return 1000 + m.temps + decalage
	end

	local function arrivee(r: Reception)
		local i = #file
		while i >= 1 and file[i].t > r.t do
			i -= 1
		end
		table.insert(file, i + 1, r)
	end

	local function relever()
		for _, nom in { "Partie", "PartieRapide" } do
			local envois = m.instance(nom).envois
			for i = lus[nom] + 1, #envois do
				local envoi = envois[i]
				if envoi.joueur == joueur then
					local fiable = nom == "Partie"
					local retard = latence
					local garde = true
					if not fiable then
						rangRapide += 1
						local gigue = reglage.gigue
						if gigue then
							retard += gigue(rangRapide)
						end
						local perdre = reglage.perdre
						garde = not (perdre and perdre(rangRapide))
					end
					if garde then
						arrivee({ t = m.temps + retard, fiable = fiable, charge = envoi.valeur })
					end
				end
			end
			lus[nom] = #envois
		end
	end

	local function recevoir(r: Reception)
		local miroir = c.miroir
		if r.fiable then
			local lot = Protocole.decoderLot(r.charge)
			local i: Types.Instantane? = lot.instantane
			if i then
				local decks: { { string } } = {}
				for _, joueurPartie in i.joueurs do
					table.insert(decks, joueurPartie.deck)
				end
				c.miroir = Miroir.creer(Stats.resoudre(Config, i.sousMap, decks), Config.Reseau, i, maintenant())
			elseif miroir then
				Miroir.appliquerLot(miroir, lot, maintenant())
			end
		elseif miroir then
			Miroir.appliquerRapide(miroir, Protocole.decoderRapide(r.charge), maintenant())
		end
	end

	local function livrer()
		while file[1] and file[1].t <= m.temps do
			recevoir(table.remove(file, 1) :: Reception)
		end
	end

	-- Comme BoucleEnnemis : entrées et sorties d'abord, puis une image.
	local function image(dt: number)
		relever()
		livrer()
		local miroir = c.miroir
		if miroir then
			c.entrees += #miroir.entrees
			c.sorties += #miroir.sorties
			table.clear(miroir.entrees)
			table.clear(miroir.sorties)
			Miroir.avancer(miroir, dt, maintenant())
		end
	end

	c = {
		miroir = nil,
		entrees = 0,
		sorties = 0,
		relever = relever,
		livrer = livrer,
		image = image,
		maintenant = maintenant,
	}
	return c
end

return BancReseau
