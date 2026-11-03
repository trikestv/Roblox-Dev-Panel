--!strict
-- Seau : seau à jetons, pur, horloge injectée (MON-11, LAC-42). Un jeton par message, rendu au débit parS jusqu'à rafale.
local Types = require("@game/ReplicatedStorage/Noyau/Types")

export type EtatSeau = { jetons: number, dernier: number }

local Seau = {}

function Seau.creer(seau: Types.Seau, maintenant: number): EtatSeau
	return { jetons = seau.rafale, dernier = maintenant }
end

-- Une horloge qui recule ne rend rien : seul le temps écoulé remplit le seau.
function Seau.prendre(etat: EtatSeau, seau: Types.Seau, maintenant: number): boolean
	local ecoule = maintenant - etat.dernier
	if ecoule > 0 then
		etat.jetons = math.min(seau.rafale, etat.jetons + ecoule * seau.parS)
		etat.dernier = maintenant
	end
	if etat.jetons < 1 then
		return false
	end
	etat.jetons -= 1
	return true
end

return Seau
