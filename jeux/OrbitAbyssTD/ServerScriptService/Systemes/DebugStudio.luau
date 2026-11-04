--!strict
-- DebugStudio : BindableFunction ServerStorage.DebugPartie, pour lire et pousser une vraie partie en playtest (CON-12,
-- ARCHITECTURE §8.2) : execute_luau n'atteint pas forcément l'état du jeu. Elle n'existe qu'en Studio.
-- Invoke("etat"), ("lancer"), ("avancer", pas), ("sauterVague"), ("cash", montant), ("rejouer", graine).
local NoyauPartie = require("@game/ReplicatedStorage/Noyau/Partie")
local Stats = require("@game/ReplicatedStorage/Noyau/Stats")
local Types = require("@game/ReplicatedStorage/Noyau/Types")

export type Hote = {
	etat: () -> Types.Etat?,
	lancer: () -> (),
	avancer: (pas: number) -> (),
	bilans: () -> { [string]: any }, -- Diffusion, intentions ignorées, mode
}

export type Rejeu = { empreinte: number, n: number, vague: number, vies: number, cause: string }

local REJEU_PAS_MAX = 200000

local DebugStudio = {}

-- Une partie sans tour jouée d'un trait, sans le serveur : même graine, même empreinte sous Lune et en Studio (§12, étape 3).
function DebugStudio.rejouer(cfg: Types.Config, graine: number): Rejeu
	local deck = cfg.Debug.deck
	local resolue = Stats.resoudre(cfg, cfg.Debug.sousMap, { deck })
	local etat = NoyauPartie.creer(resolue, graine, { { id = 1, deck = deck, pass3 = false } })
	while etat.phase ~= "finie" and etat.n < REJEU_PAS_MAX do
		NoyauPartie.pas(etat)
		for _, evenement in NoyauPartie.vider(etat) do
			if evenement.type == "gel" then
				NoyauPartie.commander(etat, { type = "finGel" })
			end
		end
	end
	local r = etat.resultat
	return {
		empreinte = NoyauPartie.empreinte(etat),
		n = etat.n,
		vague = etat.vague,
		vies = etat.vies,
		cause = if r then r.cause else "inachevee",
	}
end

-- Combat : plus rien à venir, tout ce qui vit meurt. Préparation ou pause : l'échéance tombe au pas suivant.
local function sauterVague(etat: Types.Etat)
	if etat.phase == "combat" then
		for i = etat.iFile, #etat.file do
			local a = etat.file[i]
			etat.restants[a.vague] -= 1
		end
		etat.iFile = #etat.file + 1
		for _, e in etat.ennemis do
			e.pv = 0
		end
	elseif etat.phase ~= "finie" then
		etat.finPhase = etat.n + 1
	end
end

local function lire(etat: Types.Etat, hote: Hote): { [string]: any }
	local joueurs: { { [string]: any } } = {}
	for _, j in etat.joueurs do
		table.insert(joueurs, { id = j.id, cash = j.cash, present = j.present, actif = j.actif })
	end
	return {
		graine = etat.graine,
		n = etat.n,
		phase = etat.phase,
		finPhase = etat.finPhase,
		vague = etat.vague,
		vies = etat.vies,
		vitesse = etat.vitesse,
		gel = etat.gel,
		ennemis = #etat.ennemis,
		joueurs = joueurs,
		resultat = etat.resultat,
		empreinte = NoyauPartie.empreinte(etat),
		bilans = hote.bilans(),
	}
end

function DebugStudio.Initialiser(cfg: Types.Config, hote: Hote)
	if not game:GetService("RunService"):IsStudio() then
		return
	end
	local fonction = Instance.new("BindableFunction")
	fonction.Name = "DebugPartie"
	fonction.OnInvoke = function(commande: string, valeur: number?): any
		if commande == "rejouer" then
			return DebugStudio.rejouer(cfg, valeur or 1)
		elseif commande == "lancer" then
			hote.lancer()
		end
		local etat = hote.etat()
		if etat == nil then
			return { bilans = hote.bilans() }
		end
		if commande == "avancer" then
			hote.avancer(valeur or 1)
		elseif commande == "sauterVague" then
			sauterVague(etat)
		elseif commande == "cash" then
			for _, joueur in etat.joueurs do
				joueur.cash += valeur or 0
			end
		end
		return lire(etat, hote)
	end
	fonction.Parent = game:GetService("ServerStorage")
end

return DebugStudio
