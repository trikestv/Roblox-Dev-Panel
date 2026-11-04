--!strict
-- cas_difficiles : les Exemples de l'étape 2 passent Validation, et Station Orbitale joue les vagues du contrat.
-- Fosse Abyssale, Support, Invocateur, fiches Contre, Sentinelle, Mangeur d'Étoiles : posés sur une copie du banc complet.
local Banc = require("../../banc/Config")
local Config = require("@game/ReplicatedStorage/Config")
local Validation = require("@game/ReplicatedStorage/Config/Validation")

local Aide = require("../Aide")
local Exemples: any = require("./Exemples") -- valeurs hétérogènes : Exemples.luau porte lui-même ses annotations

local t = Aide.test("cas difficiles")

local c = Banc.copier(Banc.construire("lancement"))
c.contenu = "prototype" -- les sons propres à Fosse Abyssale ne sont pas au banc

for id, trait in Exemples.traits do
	c.Traits[id] = trait
end
for id, g in Exemples.gabarits do
	for variante, fiche in g.fiches do
		c.Gabarits[id].fiches[variante] = fiche
	end
end
for _, tour in Exemples.tours do
	c.Tours[tour.id] = tour
end
for _, mob in Exemples.mobs do
	c.Mobs[mob.id] = mob
end
for _, boss in Exemples.boss do
	c.Boss[boss.id] = boss
	for _, capacite in boss.capacites do
		c.Textes.cles[`{capacite.id}.nom`] = "x"
	end
end
for _, s in Exemples.sousMaps do
	c.SousMaps[s.id] = s
end

local r = Validation.verifier(Banc.geler(c))
t.verifier(#r.erreurs == 0, `Exemples refusés : {r.erreurs[1]}`)

-- Égalité profonde : Station Orbitale joue les vagues écrites au contrat.
local function egaux(a: any, b: any): boolean
	if type(a) ~= "table" or type(b) ~= "table" then
		return a == b
	end
	for cle, valeur in a do
		if not egaux(valeur, b[cle]) then
			return false
		end
	end
	for cle in b do
		if a[cle] == nil then
			return false
		end
	end
	return true
end
t.verifier(egaux(Config.SousMaps.map_space_station.vagues, Exemples.vagues.station), "vagues de Station différentes")
for id, mob in Exemples.mobs do
	if mob.monde == "space" then
		t.verifier(egaux(Config.Mobs[mob.id], mob), `mob {id} différent du contrat`)
	end
end

t.fin()
