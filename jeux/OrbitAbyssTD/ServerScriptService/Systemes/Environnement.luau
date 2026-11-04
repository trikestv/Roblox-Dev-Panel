--!strict
-- Environnement : GameId vers préfixe de store et clé d'ids (ARCHITECTURE §8.2, CON-1, OUB-4). Décidé une fois, au démarrage.
-- Studio lit les ids de l'univers ouvert, sous son propre préfixe. Un univers non déclaré ne reçoit aucun préfixe : le
-- démarrage lève, plutôt que d'écrire dans le store de production. Les adaptateurs arrivent avec leur système (8a, 8c, 9b).
local Types = require("@game/ReplicatedStorage/Noyau/Types")

export type CleIds = "test" | "production"
export type Environnement = {
	id: Types.EnvId,
	prefixeStore: string,
	cleIds: CleIds?, -- nil : Studio sur une place non publiée, aucun id de produit
}

local Environnement = {}

function Environnement.resoudre(config: Types.Environnements, gameId: number, studio: boolean): Environnement
	local universes = config.universes
	local cle: CleIds? = nil
	if gameId == universes.production then
		cle = "production"
	elseif gameId == universes.test then
		cle = "test"
	end
	local prefixes = config.prefixeStore
	if studio then
		return { id = "studio", prefixeStore = prefixes.studio, cleIds = cle }
	elseif cle == "production" then
		return { id = "production", prefixeStore = prefixes.production, cleIds = cle }
	elseif cle == "test" then
		return { id = "test", prefixeStore = prefixes.test, cleIds = cle }
	end
	error(`univers {gameId} absent de Config/Environnements`)
end

-- L'id d'un produit ou d'un passe dans cet environnement, nil s'il n'y est pas déclaré.
function Environnement.idPour(environnement: Environnement, ids: Types.IdsParEnv): number?
	local cle = environnement.cleIds
	if cle == "production" then
		return ids.production
	elseif cle == "test" then
		return ids.test
	end
	return nil
end

function Environnement.Determiner(config: Types.Environnements): Environnement
	return Environnement.resoudre(config, game.GameId, game:GetService("RunService"):IsStudio())
end

return Environnement
