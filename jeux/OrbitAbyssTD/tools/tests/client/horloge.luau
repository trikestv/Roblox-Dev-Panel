--!strict
-- horloge : le tick estimé du client, ancre + temps écoulé, gel, vitesse, recalage sur les paquets (ARCHITECTURE §5).
local Horloge = require("@game/ReplicatedStorage/Client/Systeme/Horloge")

local Aide = require("../Aide")

local t = Aide.test("horloge")

local DT = 0.05

local function proche(a: number, b: number): boolean
	return math.abs(a - b) < 1e-6
end

-- Ancre, vitesse : ×2 fait deux fois plus de pas, jamais des pas plus courts.
do
	local h = Horloge.creer(DT, 100, 1000, 1, false)
	t.verifier(Horloge.lire(h, 1000) == 100, "à l'ancre")
	t.verifier(proche(Horloge.lire(h, 1001), 120), "1 s à ×1 : 20 pas")
	t.verifier(proche(Horloge.lire(h, 1000.025), 100.5), "un réel entre deux pas")
	Horloge.ancrer(h, 120, 1001, 2, false)
	t.verifier(proche(Horloge.lire(h, 1002), 160), "1 s à ×2 : 40 pas")
	Horloge.ancrer(h, 160, 1002, 3, false)
	t.verifier(proche(Horloge.lire(h, 1003), 220), "1 s à ×3 : 60 pas")
	t.verifier(proche(Horloge.simule(h, 0.5), 1.5), "0,5 s réelle à ×3 : 1,5 s de partie")
end

-- Une ancre un peu dans le futur, heure serveur du client en léger retard : le tick ne recule pas.
do
	local h = Horloge.creer(DT, 100, 1000, 1, false)
	t.verifier(Horloge.lire(h, 999.9) == 100, "ancre dans le futur")
end

-- Gel : le temps réel court, le tick reste, la partie ne simule plus rien.
do
	local h = Horloge.creer(DT, 100, 1000, 1, false)
	Horloge.ancrer(h, 100, 1000, 1, true)
	t.verifier(Horloge.lire(h, 1500) == 100, "gel : tick figé")
	t.verifier(Horloge.simule(h, 1) == 0, "gel : rien de simulé")
	Horloge.recaler(h, 100, 1500)
	t.verifier(Horloge.lire(h, 1500) == 100 and h.gel, "gel : un paquet du même tick ne change rien")
	-- Dégel : le paquet suivant peut précéder la HORLOGE de fin de gel.
	Horloge.recaler(h, 103, 1500)
	t.verifier(Horloge.lire(h, 1600) == 103 and h.gel, "gel : tick repris, gel gardé jusqu'à HORLOGE")
	Horloge.ancrer(h, 103, 1600, 1, false)
	t.verifier(proche(Horloge.lire(h, 1601), 123), "dégel")
end

-- Recalage : la latence n'y touche pas, le retard et l'avance au-delà de 0,3 s, si.
do
	local h = Horloge.creer(DT, 0, 1000, 1, false)
	-- Paquet du tick 18 reçu à 1001, soit 2 pas de latence (0,1 s) : rien à corriger.
	Horloge.recaler(h, 18, 1001)
	t.verifier(proche(Horloge.lire(h, 1001), 20), "latence : l'ancre reste")
	-- Paquet en avance sur l'estimation : le serveur a au moins ce tick.
	Horloge.recaler(h, 25, 1001)
	t.verifier(proche(Horloge.lire(h, 1001), 25), "retard : recalé sur le paquet")
	-- 0,3 s = 6 pas à ×1 : juste en dessous, rien ; au-delà, le serveur a perdu des pas.
	Horloge.ancrer(h, 100, 1000, 1, false)
	Horloge.recaler(h, 95, 1000.05)
	t.verifier(proche(Horloge.lire(h, 1000.05), 101), "6 pas d'avance : latence possible")
	Horloge.recaler(h, 90, 1000.05)
	t.verifier(proche(Horloge.lire(h, 1000.05), 90), "11 pas d'avance : recalé en arrière")
	-- La marge se compte en temps réel : à ×3, trois fois plus de pas.
	Horloge.ancrer(h, 100, 1000, 3, false)
	Horloge.recaler(h, 90, 1000.1)
	t.verifier(proche(Horloge.lire(h, 1000.1), 106), "×3 : 16 pas d'avance, soit 0,27 s")
	Horloge.recaler(h, 85, 1000.1)
	t.verifier(proche(Horloge.lire(h, 1000.1), 85), "×3 : 21 pas d'avance, soit 0,35 s")
end

t.fin()
