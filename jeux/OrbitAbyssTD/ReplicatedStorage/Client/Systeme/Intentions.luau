--!strict
-- Intentions : le client ne fait que demander (ARCHITECTURE §3.1, §6) ; jamais un prix, un dégât, un Vector3 ni un résultat.
-- idRequete suit la commande jusqu'à REFUS : entier de 0 à 65535, le serveur ignore tout le reste.
local Types = require("@game/ReplicatedStorage/Noyau/Types")

local ID_REQUETE_MAX = 65535

local Intentions = {}

local remote: RemoteEvent? = nil
local prochainId = 0

function Intentions.Brancher(evenement: RemoteEvent)
	remote = evenement
end

-- Renvoie l'idRequete, de quoi relier un REFUS à sa demande ; nil tant que le remote n'est pas branché.
function Intentions.Envoyer(nom: Types.NomIntention, ...: any): number?
	local evenement = remote
	if evenement == nil then
		return nil
	end
	local id = prochainId
	prochainId = (id + 1) % (ID_REQUETE_MAX + 1)
	evenement:FireServer(nom, id, ...)
	return id
end

return Intentions
