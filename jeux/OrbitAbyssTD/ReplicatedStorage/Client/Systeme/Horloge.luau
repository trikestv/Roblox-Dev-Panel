--!strict
-- Horloge : tick estimé du client, ancre + (GetServerTimeNow - t0) × vitesse / dt (ARCHITECTURE §5). Pure : l'heure serveur
-- arrive en paramètre, testée sous Lune. HORLOGE pose l'ancre à chaque changement de vitesse ou de gel. Entre deux, le tick de
-- chaque paquet la recale : un serveur à la peine perd des pas sans rien envoyer (accumulateur plafonné, Systemes/Partie).

export type Horloge = {
	dt: number, -- secondes de partie par pas
	ancreTick: number,
	ancreTemps: number, -- heure serveur de l'ancre
	vitesse: number,
	gel: boolean,
}

-- Un paquet arrive après son tick, de la latence. Au-delà de cette avance, le client devance le serveur.
local AVANCE_MAX_S = 0.3

local Horloge = {}

function Horloge.creer(dt: number, tickServeur: number, tempsServeur: number, vitesse: number, gel: boolean): Horloge
	return { dt = dt, ancreTick = tickServeur, ancreTemps = tempsServeur, vitesse = vitesse, gel = gel }
end

function Horloge.ancrer(h: Horloge, tickServeur: number, tempsServeur: number, vitesse: number, gel: boolean)
	h.ancreTick, h.ancreTemps, h.vitesse, h.gel = tickServeur, tempsServeur, vitesse, gel
end

-- Un réel : le serveur n'avance que par pas, le client aussi entre deux.
function Horloge.lire(h: Horloge, maintenant: number): number
	if h.gel then
		return h.ancreTick
	end
	return h.ancreTick + math.max(0, maintenant - h.ancreTemps) * h.vitesse / h.dt
end

-- En retard sur un paquet, le client se trompe forcément ; en avance de plus que la latence, aussi.
function Horloge.recaler(h: Horloge, tickServeur: number, maintenant: number)
	local avance = Horloge.lire(h, maintenant) - tickServeur
	if avance < 0 or avance > AVANCE_MAX_S * h.vitesse / h.dt then
		h.ancreTick, h.ancreTemps = tickServeur, maintenant
	end
end

-- Secondes de partie écoulées en dtReel secondes réelles.
function Horloge.simule(h: Horloge, dtReel: number): number
	return if h.gel then 0 else dtReel * h.vitesse
end

return Horloge
