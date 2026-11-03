--!strict
-- banc : Validation du jeu, sections toutes actives, sur la config complète du banc : 57 tours, 12 sous-maps, 22 intentions.
-- La config jouée est en prototype : c'est ici que H, I, D3, D6, C9 et C10 prouvent qu'ils refusent, et que les 108 fautes
-- du banc restent refusées. Passe sur la vraie config quand elle atteindra lancement, à l'étape 6a.
local Banc = require("../../banc/Config")
local Validation = require("@game/ReplicatedStorage/Config/Validation")

local Aide = require("../Aide")
local Mutations = require("./Mutations")

local t = Aide.test("banc")
local cfg = Banc.construire("lancement")

local function verifier(c: any): any
	return Validation.verifier(Banc.geler(c))
end

-- Accepté : aucune erreur, et aucune alerte hors du bouchon Atlas (le banc n'a pas d'icônes).
do
	local r = Validation.verifier(cfg)
	t.verifier(#r.erreurs == 0, `banc refusé : {r.erreurs[1]}`)
	for _, a in r.avertissements do
		t.verifier(string.sub(a, 1, 9) == "S0 Atlas ", `alerte inattendue : {a}`)
	end
end

-- Refusé : chaque faute avec son code.
for _, m in Mutations do
	local copie = Banc.copier(cfg)
	m.faire(copie)
	local r = verifier(copie)
	t.verifier(Aide.aErreur(r, m.code), `mutation non détectée [{m.code}] {m.nom} : {r.erreurs[1]}`)
end

-- A4 : une config non gelée est refusée.
do
	local r = Validation.verifier(Banc.copier(cfg))
	t.verifier(Aide.aErreur(r, "A4"), "A4 : copie non gelée acceptée")
end

-- Prototype : une cardinalité manquante devient une alerte, pas une erreur.
do
	local copie = Banc.copier(cfg)
	copie.contenu = "prototype"
	copie.Tours.tour_space_radar = nil
	local r = verifier(copie)
	t.verifier(#r.erreurs == 0, `prototype sans une tour : {r.erreurs[1]}`)
	t.verifier(#r.avertissements > 0, "prototype sans une tour : aucune alerte")
end

-- Ajouts de contenu : refusés en lancement, permis en extension (SCHEMA_CONFIGS §8).
local function textes(c: any, id: string)
	for _, suffixe in { "nom", "desc", "perk", "ultime" } do
		c.Textes.cles[`{id}.{suffixe}`] = "x"
	end
end
do
	local c = Banc.copier(cfg)
	local neuve = Banc.copier(c.Tours.tour_space_railgun)
	neuve.id = "tour_space_lance_comete"
	neuve.supplementaire = true
	c.Tours[neuve.id] = neuve
	textes(c, neuve.id)
	t.verifier(Aide.aErreur(verifier(Banc.copier(c)), "B4"), "20e tour acceptée en lancement")
	c.contenu = "extension"
	local r = verifier(c)
	t.verifier(#r.erreurs == 0, `20e tour en extension : {r.erreurs[1]}`)
end
do
	local c = Banc.copier(cfg)
	c.contenu = "extension"
	local g = Banc.copier(c.Gabarits.controle)
	g.id = "aimant"
	c.Gabarits.aimant = g
	local neuve = Banc.copier(c.Tours.tour_space_railgun)
	neuve.id = "tour_space_aimant"
	neuve.gabarit = "aimant"
	neuve.supplementaire = true
	c.Tours[neuve.id] = neuve
	textes(c, neuve.id)
	local r = verifier(c)
	t.verifier(#r.erreurs == 0, `20e gabarit en extension : {r.erreurs[1]}`)
end
do
	local c = Banc.copier(cfg)
	c.contenu = "extension"
	local neuve = Banc.copier(c.SousMaps.map_space_horizon)
	neuve.id = "map_space_anneau"
	neuve.rang = 5
	neuve.boss = "boss_space_anneau"
	c.SousMaps[neuve.id] = neuve
	local boss = Banc.copier(c.Boss.boss_space_mangeur)
	boss.id = neuve.boss
	boss.capacites[1].id = "cap_anneau_a"
	boss.capacites[2].id = "cap_anneau_b"
	c.Boss[boss.id] = boss
	for _, id in { neuve.id, boss.id, "cap_anneau_a", "cap_anneau_b" } do
		c.Textes.cles[`{id}.nom`] = "x"
	end
	local r = verifier(c)
	t.verifier(#r.erreurs == 0, `13e map en extension : {r.erreurs[1]}`)
end

-- Monétisation : le mode d'achat ne touche que les fiches (MON-3, CON-14).
do
	local c = Banc.copier(cfg)
	c.Monetisation.achatTour = "produits"
	for _, p in c.Monetisation.produits do
		p.retire = true
	end
	for id, tour in c.Tours do
		if c.Gabarits[tour.gabarit].acquisition == "achat" then
			local pid = "prod_" .. string.sub(id, 6)
			c.Monetisation.produits[pid] = {
				id = pid,
				ids = {},
				prixDefautR = 49,
				accorde = { type = "tour", tour = id },
				listing = "unlisted",
				retire = false,
			}
		end
	end
	local r = verifier(c)
	t.verifier(#r.erreurs == 0, `mode produits : {r.erreurs[1]}`)
end
do
	local c = Banc.copier(cfg)
	c.Monetisation.achatTour = "passes"
	for id, tour in c.Tours do
		if c.Gabarits[tour.gabarit].acquisition == "achat" then
			local pid = "pass_" .. string.sub(id, 6)
			c.Monetisation.passes[pid] = {
				id = pid,
				ids = {},
				prixDefautR = 49,
				accorde = { type = "tour", tour = id },
				retire = false,
			}
		end
	end
	local r = verifier(c)
	t.verifier(#r.erreurs == 0, `mode passes : {r.erreurs[1]}`)
end
do
	local c = Banc.copier(cfg)
	for id, p: any in table.clone(c.Monetisation.produits) do
		p.retire = true
		for monde in c.Mondes do
			local pid = `{id}_{monde}`
			c.Monetisation.produits[pid] = {
				id = pid,
				ids = {},
				prixDefautR = p.prixDefautR,
				accorde = { type = "credit", rarete = p.accorde.rarete, n = 1, monde = monde },
				listing = "unlisted",
				retire = false,
			}
		end
	end
	local r = verifier(c)
	t.verifier(#r.erreurs == 0, `12 bons par monde : {r.erreurs[1]}`)
end

t.fin()
