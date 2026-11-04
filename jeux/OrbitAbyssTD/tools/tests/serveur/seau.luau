--!strict
-- seau : le débit des intentions, à l'horloge injectée (MON-11, LAC-42). Une rafale passe, un flot ne passe qu'au débit.
local Config = require("@game/ReplicatedStorage/Config")
local Types = require("@game/ReplicatedStorage/Noyau/Types")
local Seau = require("@game/ServerScriptService/Systemes/Intentions/Seau")

local Aide = require("../Aide")

local t = Aide.test("seau")

local function prendre(etat: Seau.EtatSeau, seau: Types.Seau, maintenant: number, fois: number): number
	local acceptes = 0
	for _ = 1, fois do
		acceptes += if Seau.prendre(etat, seau, maintenant) then 1 else 0
	end
	return acceptes
end

local SEAU: Types.Seau = { rafale = 5, parS = 2 }

do
	local etat = Seau.creer(SEAU, 100)
	t.verifier(prendre(etat, SEAU, 100, 20) == 5, "la rafale passe, et rien de plus")
	t.verifier(not Seau.prendre(etat, SEAU, 100.49), "un jeton avant 0,5 s")
	t.verifier(Seau.prendre(etat, SEAU, 100.5), "pas de jeton à 0,5 s")
	t.verifier(not Seau.prendre(etat, SEAU, 100.5), "deux jetons d'un coup")
	-- Le temps passé à refuser compte quand même : le seau se remplit d'une horloge à l'autre.
	t.verifier(prendre(etat, SEAU, 101.5, 20) == 2, "1 s de plus : 2 jetons")
end

do
	-- Jamais plus que la rafale, même après une heure de silence.
	local etat = Seau.creer(SEAU, 0)
	prendre(etat, SEAU, 0, 5)
	t.verifier(prendre(etat, SEAU, 3600, 100) == 5, "le silence dépasse la rafale")
end

do
	-- Une horloge qui recule ne rend rien, ne retire rien, et ne fait pas lever.
	local etat = Seau.creer(SEAU, 100)
	prendre(etat, SEAU, 100, 5)
	t.verifier(not Seau.prendre(etat, SEAU, 50), "une horloge qui recule rend des jetons")
	t.verifier(etat.jetons == 0 and etat.dernier == 100, "une horloge qui recule fausse l'état")
	t.verifier(Seau.prendre(etat, SEAU, 100.5), "le seau reste bloqué après un recul")
end

do
	-- Débit sous 1 par seconde : DemanderInvite, 0,2/s.
	local lent: Types.Seau = { rafale = 2, parS = 0.2 }
	local etat = Seau.creer(lent, 0)
	t.verifier(prendre(etat, lent, 0, 5) == 2, "rafale lente")
	t.verifier(not Seau.prendre(etat, lent, 4.9), "jeton avant 5 s")
	t.verifier(Seau.prendre(etat, lent, 5.1), "pas de jeton après 5 s")
end

-- Tous les seaux de la config, sous un flot de 200 messages par seconde pendant 30 s : rafale + débit × durée, pas plus.
local function flot(seau: Types.Seau, nom: string)
	local etat = Seau.creer(seau, 0)
	local duree, acceptes = 30, 0
	for i = 1, duree * 200 do
		acceptes += if Seau.prendre(etat, seau, i / 200) then 1 else 0
	end
	local plafond = seau.rafale + seau.parS * duree
	t.verifier(acceptes <= plafond, `{nom} : {acceptes} acceptés, plafond {plafond}`)
	t.verifier(acceptes >= plafond - 1, `{nom} : {acceptes} acceptés sur {plafond} permis, le seau étrangle`)
end

local cfg = Config.Intentions
flot(cfg.seauPartie, "seau global de partie")
flot(cfg.seauHub, "seau global du hub")
for nom, schema in cfg.schemas do
	flot(schema.seau, nom)
end

t.verifier(cfg.seauPartie.parS == 10 and cfg.seauHub.parS == 2, "10/s en partie, 2/s au hub (LAC-42)")

t.fin()
