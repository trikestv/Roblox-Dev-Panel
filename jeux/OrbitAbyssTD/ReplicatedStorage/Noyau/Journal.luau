--!strict
-- Journal : émission des événements, vidés par l'hôte (ARCHITECTURE §4.4). Ne requiert que les types : aucun cycle.
local Types = require("./Types")

local Journal = {}

function Journal.emettre(etat: Types.Etat, evenement: Types.Evenement)
	table.insert(etat.journal, evenement)
end

function Journal.vider(etat: Types.Etat): { Types.Evenement }
	local evenements = etat.journal
	etat.journal = {}
	return evenements
end

return Journal
