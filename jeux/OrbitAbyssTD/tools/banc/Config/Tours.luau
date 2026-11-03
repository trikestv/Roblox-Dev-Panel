--!strict
-- Banc d'essai du schéma : 57 tours. Générées ici pour aller vite ; le jeu aura une entrée écrite par tour.
local Types = require("@game/ReplicatedStorage/Noyau/Types")
type Tour = Types.Tour

local function tour(monde: Types.MondeId, nom: string, gabarit: Types.GabaritId, variante: string?): Tour
	return {
		id = `tour_{monde}_{nom}`,
		monde = monde,
		gabarit = gabarit,
		variante = variante,
		vfx = { famille = "vfx_trait", couleur = "#29E3FF", taille = 1 },
		vfxUltime = { famille = "vfx_trait", couleur = "#FFFFFF", taille = 1.5, impact = "vfx_onde" },
		son = { base = "son_tir", vitesse = 1, volume = 1 },
	}
end

local function monde(id: Types.MondeId, noms: { { string } }): { Tour }
	local liste: { Tour } = {}
	for _, n in noms do
		table.insert(liste, tour(id, n[1], n[2] :: Types.GabaritId, n[3]))
	end
	return liste
end

local espace = monde("space", {
	{ "drone_laser", "starter" },
	{ "gatling", "rapide" },
	{ "railgun", "sniper" },
	{ "lance_nova", "zone" },
	{ "canon_plasma", "lourde" },
	{ "intercepteur", "antiair" },
	{ "rayon_ionique", "dot" },
	{ "puits_gravitationnel", "controle" },
	{ "pulsar_emp", "etourdissement" },
	{ "relais_quantique", "support" },
	{ "hangar_drones", "invocateur" },
	{ "ferme_hydroponique", "ferme" },
	{ "banque_galactique", "banque" },
	{ "mine_spatiale", "piege" },
	{ "arc_tachyon", "chaine" },
	{ "marqueur_laser", "debuff" },
	{ "brouilleur", "contre1", "brouilleur" },
	{ "radar", "contre2", "radar" },
	{ "supernova", "legendaire", "supernova" },
})
local terre = monde("earth", {
	{ "soldat", "starter" },
	{ "mitrailleuse", "rapide" },
	{ "sniper_elite", "sniper" },
	{ "mortier", "zone" },
	{ "obusier", "lourde" },
	{ "dca", "antiair" },
	{ "lance_flammes", "dot" },
	{ "cryo_canon", "controle" },
	{ "tesla", "etourdissement" },
	{ "commandant", "support" },
	{ "caserne", "invocateur" },
	{ "ferme", "ferme" },
	{ "banque_village", "banque" },
	{ "mine_terrestre", "piege" },
	{ "bobine_electrique", "chaine" },
	{ "tambour_guerre", "debuff" },
	{ "perce_blindage", "contre1", "perce_blindage" },
	{ "foreuse", "contre2", "foreuse" },
	{ "titan_mecha", "legendaire", "titan" },
})
local eau = monde("water", {
	{ "harponneur", "starter" },
	{ "tourelle_bulles", "rapide" },
	{ "torpilleur", "sniper", "sonar" },
	{ "charge_profondeur", "zone", "sonar" },
	{ "canon_pression", "lourde" },
	{ "lance_geyser", "antiair" },
	{ "anemone_toxique", "dot" },
	{ "tourbillon", "controle" },
	{ "meduse", "etourdissement" },
	{ "chant_baleine", "support" },
	{ "banc_dauphins", "invocateur" },
	{ "ferme_algues", "ferme" },
	{ "coffre_tresor", "banque" },
	{ "mine_marine", "piege" },
	{ "corail_electrique", "chaine" },
	{ "encre_corrosive", "debuff" },
	{ "sonar", "contre1", "sonar" },
	{ "turbine", "contre2", "turbine" },
	{ "kraken_allie", "legendaire", "kraken" },
})

local toutes: { Tour } = {}
for _, liste in { espace, terre, eau } do
	for _, t in liste do
		table.insert(toutes, t)
	end
end
return toutes
