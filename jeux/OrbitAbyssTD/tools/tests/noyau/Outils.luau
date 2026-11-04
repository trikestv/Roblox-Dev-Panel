--!strict
-- Outils : le peu que partagent les tests du noyau. Une majuscule : lancer.luau ne le joue pas comme un test.
local Config = require("@game/ReplicatedStorage/Config")
local Ennemis = require("@game/ReplicatedStorage/Noyau/Ennemis")
local Partie = require("@game/ReplicatedStorage/Noyau/Partie")
local Stats = require("@game/ReplicatedStorage/Noyau/Stats")
local Types = require("@game/ReplicatedStorage/Noyau/Types")

local Outils = {}

Outils.STATION = "map_space_station"
Outils.JOUEUR = 1

-- Copie modifiable de la config, puis gelée à nouveau : un test ne touche jamais Config.
function Outils.config(modifier: ((any) -> ())?): Types.Config
	local copie = Config.copier(Config)
	if modifier then
		modifier(copie)
	end
	return Config.geler(copie)
end

function Outils.resolue(cfg: Types.Config?): Types.Resolue
	return Stats.resoudre(cfg or Config, Outils.STATION, { Config.Debug.deck })
end

-- Une partie à n joueurs, ids 1 à n.
function Outils.partie(resolue: Types.Resolue?, graine: number?, joueurs: number?, pass3: boolean?): Types.Etat
	local liste: { Types.JoueurDepart } = {}
	for id = 1, joueurs or 1 do
		table.insert(liste, { id = id, deck = Config.Debug.deck, pass3 = pass3 == true })
	end
	return Partie.creer(resolue or Outils.resolue(), graine or 1, liste)
end

-- Joue jusqu'à la fin, finGel compris, sans dépasser limite pas. Renvoie tous les événements, dans l'ordre.
-- apres : appelé après chaque pas, pour tenir le rôle des tours absentes.
function Outils.jouer(etat: Types.Etat, limite: number, apres: ((Types.Etat) -> ())?): { Types.Evenement }
	local journal: { Types.Evenement } = {}
	while etat.phase ~= "finie" and etat.n < limite do
		Partie.pas(etat)
		for _, evenement in ipairs(Partie.vider(etat)) do
			table.insert(journal, evenement)
			if evenement.type == "gel" then
				Partie.commander(etat, { type = "finGel" })
			end
		end
		if apres then
			apres(etat)
		end
	end
	return journal
end

function Outils.compter(journal: { Types.Evenement }, genre: string): number
	local total = 0
	for _, evenement in ipairs(journal) do
		if evenement.type == genre then
			total += 1
		end
	end
	return total
end

-- Un ennemi vivant de l'état, par son id.
function Outils.ennemi(etat: Types.Etat, id: number): Types.Ennemi?
	for _, e in ipairs(etat.ennemis) do
		if e.id == id then
			return e
		end
	end
	return nil
end

-- Pose un ennemi de la vague v sans passer par la file, comme s'il venait d'apparaître.
function Outils.poser(etat: Types.Etat, mob: string, v: number, genre: Types.GenreEnnemi?): Types.Ennemi
	etat.vague = math.max(etat.vague, v)
	etat.restants[v] = (etat.restants[v] or 0) + 1
	etat.effectifs[v] = (etat.effectifs[v] or 0) + 1
	etat.tues[v] = etat.tues[v] or 0
	return Ennemis.apparaitre(etat, { pas = etat.n, mob = mob, genre = genre or "normal", vague = v })
end

-- Déplace un ennemi à l'abscisse s, échantillon compris.
function Outils.placer(e: Types.Ennemi, s: number)
	e.s, e.sPrec, e.i = s, s, math.floor(s) + 1
end

-- Tient lieu de tours : tue le premier ennemi tous les periode pas, boss compris, de façon reproductible.
function Outils.tueur(periode: number): (Types.Etat) -> ()
	return function(etat: Types.Etat)
		local e = etat.ennemis[1]
		if e and etat.n % periode == 0 then
			e.pv = 0
		end
	end
end

return Outils
