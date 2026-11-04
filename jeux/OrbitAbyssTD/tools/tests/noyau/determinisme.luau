--!strict
-- determinisme : même config, graine et commandes par n, même empreinte, à ×1, ×2 et ×3 (ARCHITECTURE §1, §4.3, §4.5).
-- L'hôte de ce test imite le serveur : une tranche réelle de 50 ms exécute etat.vitesse pas, le gel dure 3 s réelles.
local Partie = require("@game/ReplicatedStorage/Noyau/Partie")
local Types = require("@game/ReplicatedStorage/Noyau/Types")
local Vagues = require("@game/ReplicatedStorage/Noyau/Vagues")

local Aide = require("../Aide")
local Outils = require("./Outils")

local t = Aide.test("déterminisme")

local TRANCHES_GEL = 60 -- 3 s réelles, quelle que soit la vitesse
local PRET: Types.Intention = { type = "pret" }

-- Sans tours, ce qui fait vivre la partie, de façon reproductible : DoT, coups, seuils de boss, invocations, morts.
local function combat(etat: Types.Etat)
	local e = etat.ennemis[1]
	if e == nil or etat.n % 7 ~= 0 then
		return
	end
	if etat.n % 3 == 0 then
		table.insert(e.dots, { source = 1, taux = 3 + etat.n % 5, fin = etat.n + 80 })
	end
	if e.genre == "boss" then
		e.pv -= e.pvMax * 0.03
	elseif etat.n % 2 == 0 then
		e.pv = 0
	end
end

type Scenario = {
	graine: number?,
	vitesse: (n: number) -> number, -- demande du joueur à ce pas
	commandes: { [number]: Types.Intention }?, -- par n
}

-- Joue une partie entière, renvoie l'empreinte finale et celle de chaque multiple de 500.
local function jouer(scenario: Scenario): (number, { [number]: number }, Types.Etat, number)
	local etat = Outils.partie(nil, scenario.graine or 13, 1, true)
	local capacites = 0
	local jalons: { [number]: number } = {}
	local tranchesGel = 0
	local vitesse = 1
	while etat.phase ~= "finie" do
		-- Tranche réelle de 50 ms : l'hôte lit la vitesse, le pas ne la lit jamais.
		local demande = scenario.vitesse(etat.n)
		if demande ~= vitesse then
			Partie.pousser(etat, Outils.JOUEUR, 1, { type = "vitesse", mult = demande })
			vitesse = demande
		end
		if etat.gel then
			tranchesGel += 1
			if tranchesGel == TRANCHES_GEL then
				Partie.commander(etat, { type = "finGel" })
			end
		end
		for _ = 1, math.max(etat.vitesse, 1) do
			local commande = scenario.commandes and scenario.commandes[etat.n]
			if commande then
				Partie.pousser(etat, Outils.JOUEUR, 2, commande)
			end
			local avant = etat.n
			Partie.pas(etat)
			if etat.n ~= avant then
				combat(etat)
				if etat.n % 500 == 0 then
					jalons[etat.n] = Partie.empreinte(etat)
				end
			end
			for _, e in ipairs(Partie.vider(etat)) do
				capacites += if e.type == "capacite" then 1 else 0
			end
		end
	end
	return Partie.empreinte(etat), jalons, etat, capacites
end

local function constante(v: number): (number) -> number
	return function()
		return v
	end
end

local reference, jalons, finale, capacites = jouer({ vitesse = constante(1) })
t.verifier(capacites == 3, `{capacites} capacités de boss : le scénario doit traverser ses 3 seuils`)
t.verifier(
	finale.resultat ~= nil and finale.resultat.victoire,
	"partie de référence non gagnée : le boss doit entrer en jeu"
)
t.verifier(finale.n > 10000, `partie courte : {finale.n} pas`)

for _, mult in ipairs({ 1, 2, 3 }) do
	local empreinte, autres, etat = jouer({ vitesse = constante(mult) })
	t.verifier(empreinte == reference, `×{mult} : empreinte finale {empreinte}, {reference} attendue`)
	t.verifier(etat.n == finale.n, `×{mult} : {etat.n} pas, {finale.n} attendus`)
	for n, valeur in jalons do
		t.verifier(autres[n] == valeur, `×{mult} : écart d'empreinte en n = {n}`)
	end
end

-- Vitesse changée en cours de partie, gel compris : aucun écart.
do
	local empreinte = jouer({
		vitesse = function(n: number): number
			return 1 + n // 3000 % 3
		end,
	})
	t.verifier(empreinte == reference, "vitesse variable : écart d'empreinte")
end

-- Reproductible d'une exécution à l'autre, sensible à la graine et aux commandes.
do
	t.verifier(jouer({ vitesse = constante(1) }) == reference, "même partie, autre empreinte")
	t.verifier(jouer({ graine = 14, vitesse = constante(1) }) ~= reference, "la graine ne change pas la partie")
	local pret = jouer({ vitesse = constante(1), commandes = { [100] = PRET } })
	t.verifier(pret ~= reference, "une commande ne change pas la partie")
	local memePret = jouer({ vitesse = constante(2), commandes = { [100] = PRET } })
	t.verifier(pret == memePret, "commande au même n, vitesse différente : écart d'empreinte")
end

-- La composition ne dépend d'aucune action : mêmes vagues avec ou sans « Prêt » (LAC-09).
do
	local function composition(commandes: { [number]: Types.Intention }?): { [number]: string }
		local etat = Outils.partie(nil, 21)
		local parVague: { [number]: { string } } = {}
		local n = 0
		while etat.phase ~= "finie" do
			local commande = commandes and commandes[n]
			if commande then
				Partie.pousser(etat, Outils.JOUEUR, 1, commande)
			end
			Partie.pas(etat)
			n += 1
			for _, e in ipairs(Partie.vider(etat)) do
				if e.type == "spawn" then
					local v = etat.vague
					parVague[v] = parVague[v] or {}
					table.insert(parVague[v], e.mob)
				end
			end
		end
		local textes: { [number]: string } = {}
		for v, noms in parVague do
			textes[v] = table.concat(noms, ",")
		end
		return textes
	end
	local a = composition(nil)
	local b = composition({ [10] = PRET, [2000] = PRET })
	t.verifier(a[1] ~= nil and a[5] ~= nil, "partie trop courte pour comparer")
	for v = 1, 5 do
		t.verifier(a[v] == b[v], `composition de la vague {v} changée par une action`)
	end
	-- Et elle ne dépend que du triplet, jamais de l'état.
	local cfg = Outils.resolue()
	local x = Vagues.generer(cfg, 21, 4, 0)
	local etat = Outils.partie(cfg, 21)
	Outils.jouer(etat, 3000)
	local y = Vagues.generer(cfg, 21, 4, 0)
	t.verifier(#x == #y, "le générateur lit l'état de la partie")
	for i = 1, #x do
		t.verifier(x[i].mob == y[i].mob and x[i].pas == y[i].pas, "le générateur lit l'état de la partie")
	end
end

-- L'empreinte voit un ulp, et ignore ce que seul l'hôte lit.
do
	local etat = Outils.partie()
	for _ = 1, 500 do
		Partie.pas(etat)
	end
	Partie.vider(etat)
	local avant = Partie.empreinte(etat)
	t.verifier(avant == Partie.empreinte(etat), "empreinte instable")
	t.verifier(math.floor(avant) == avant and avant >= 0 and avant < 2 ^ 32, "empreinte hors de 32 bits")

	local e = etat.ennemis[1]
	local s = e.s
	e.s = s + 2 ^ -46
	t.verifier(e.s ~= s and Partie.empreinte(etat) ~= avant, "empreinte aveugle à un ulp sur s")
	e.s = s
	e.pv += 1
	t.verifier(Partie.empreinte(etat) ~= avant, "empreinte aveugle aux PV")
	e.pv -= 1
	etat.vies -= 1
	t.verifier(Partie.empreinte(etat) ~= avant, "empreinte aveugle aux vies")
	etat.vies += 1

	etat.vitesse = 3
	etat.joueurs[1].demandeVitesse = 3
	Partie.pousser(etat, 1, 1, { type = "pret" })
	t.verifier(Partie.empreinte(etat) == avant, "la vitesse ou une commande en attente entre dans l'empreinte")
end

t.fin()
