--!strict
-- Mode : hub ou partie, une place pour les deux (ARCHITECTURE §1, §8.1, LAC-24). Publié par workspace:SetAttribute("Mode"),
-- car PrivateServerId n'est pas répliqué. decider est pur : un serveur réservé ne se joue pas en Studio, il se teste sous Lune.
local Types = require("@game/ReplicatedStorage/Noyau/Types")

export type Lecture = {
	studio: boolean,
	force: "aucun" | Types.ModePlace, -- Config/Debug.mode, lu seulement en Studio
	privateServerId: string,
	privateServerOwnerId: number,
}

local Mode = {}

function Mode.decider(lecture: Lecture): Types.ModePlace
	if lecture.studio and lecture.force ~= "aucun" then
		return lecture.force :: Types.ModePlace
	end
	-- Serveur réservé : un identifiant, sans propriétaire. Un serveur privé d'ami a un propriétaire, il reste un hub.
	if lecture.privateServerId ~= "" and lecture.privateServerOwnerId == 0 then
		return "partie"
	end
	return "hub"
end

function Mode.Determiner(reglage: Types.Debug): Types.ModePlace
	local mode: Types.ModePlace = Mode.decider({
		studio = game:GetService("RunService"):IsStudio(),
		force = reglage.mode,
		privateServerId = game.PrivateServerId,
		privateServerOwnerId = game.PrivateServerOwnerId,
	})
	workspace:SetAttribute("Mode", mode)
	return mode
end

return Mode
