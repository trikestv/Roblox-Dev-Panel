--!strict
-- Tours de l'Espace : à l'étape 3, la Starter de Debug.deck et le deck contre de Station Orbitale. Les 14 autres : étape 6a.
-- vfx et son sont des profils de départ, déclinés par tour avec les familles de l'étape 7.
local Types = require("../../Noyau/Types")

local function tour(id: string, gabarit: Types.GabaritId, teinte: string): Types.Tour
	return {
		id = id,
		monde = "space",
		gabarit = gabarit,
		vfx = { famille = "vfx_trait", couleur = teinte, taille = 1 },
		vfxUltime = { famille = "vfx_trait", couleur = "#FFFFFF", taille = 1.5, impact = "vfx_onde" },
		son = { base = "son_tir", vitesse = 1, volume = 1 },
	}
end

local Espace: { Types.Tour } = {
	tour("tour_space_drone_laser", "starter", "#29E3FF"),
	tour("tour_space_lance_nova", "zone", "#7B5CFF"),
	tour("tour_space_canon_plasma", "lourde", "#7B5CFF"),
	tour("tour_space_puits_gravitationnel", "controle", "#29E3FF"),
	tour("tour_space_pulsar_emp", "etourdissement", "#29E3FF"),
}

return Espace
