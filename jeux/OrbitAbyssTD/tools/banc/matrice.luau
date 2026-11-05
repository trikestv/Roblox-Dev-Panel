--!strict
-- Couverture des traits dominants par deck de test, carte par carte, avec les contres de la fiche.
local Config = require("./Config")
local Validation = require("./Config/Validation")
local cfg = Config.construire("lancement")
local r = Validation.verifier(cfg)
print(`erreurs {#r.erreurs}, alertes {#r.avertissements}`)
for _, e in r.erreurs do
	print("  E", e)
end
for _, e in r.avertissements do
	print("  A", e)
end

local function tourDe(monde: string, gabarit: string): any
	for _, t in cfg.Tours do
		if t.monde == monde and t.gabarit == gabarit then
			return t
		end
	end
	return nil
end

local ids: { string } = {}
for id in cfg.SousMaps do
	table.insert(ids, id)
end
table.sort(ids, function(a, b)
	local A, B = cfg.SousMaps[a], cfg.SousMaps[b]
	if cfg.Mondes[A.monde].ordre ~= cfg.Mondes[B.monde].ordre then
		return cfg.Mondes[A.monde].ordre < cfg.Mondes[B.monde].ordre
	end
	return A.rang < B.rang
end)

local function trous(s: any, gabarits: { any }): { string }
	local liste: { string } = {}
	for _, trait in s.traits do
		local ok = false
		for _, g in gabarits do
			local t = tourDe(s.monde, g)
			if t then
				local fiche = cfg.Gabarits[g].fiches[t.variante or "base"]
				if fiche.contres[trait] ~= nil then
					ok = true
				end
			end
		end
		if not ok then
			table.insert(liste, trait)
		end
	end
	return liste
end

print("sous-map | traits | trous par deck (vide = tout contré)")
for _, id in ids do
	local s = cfg.SousMaps[id]
	local ligne = `{id} [{table.concat(s.traits, ",")}]`
	for _, d in cfg.DecksTest.decks do
		ligne ..= `\n    {d.id}: {table.concat(trous(s, d.gabarits), ",")}`
	end
	ligne ..= `\n    contre: {table.concat(trous(s, s.deckContre), ",")}`
	print(ligne)
end
