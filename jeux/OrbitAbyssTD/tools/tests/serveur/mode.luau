--!strict
-- mode : ce qu'un serveur décide de ce qu'il est, sans Roblox (ARCHITECTURE §1, §8.1, §8.2). Un serveur réservé et un
-- univers de production ne se jouent pas en Studio : ces décisions se vérifient ici, le passage réel à l'étape 1b.
local Config = require("@game/ReplicatedStorage/Config")
local Environnement = require("@game/ServerScriptService/Systemes/Environnement")
local Mode = require("@game/ServerScriptService/Systemes/Mode")
local Types = require("@game/ReplicatedStorage/Noyau/Types")

local Aide = require("../Aide")

local t = Aide.test("mode et environnement")

local function decider(studio: boolean, force: "aucun" | Types.ModePlace, id: string, proprietaire: number): string
	return Mode.decider({
		studio = studio,
		force = force,
		privateServerId = id,
		privateServerOwnerId = proprietaire,
	})
end

-- Hors de Studio : serveur réservé = partie ; serveur public ou serveur privé d'un joueur = hub.
t.verifier(decider(false, "aucun", "guid", 0) == "partie", "serveur réservé")
t.verifier(decider(false, "aucun", "", 0) == "hub", "serveur public")
t.verifier(decider(false, "aucun", "guid", 123) == "hub", "serveur privé d'un joueur")

-- Config/Debug n'est lu qu'en Studio : un mode forcé resté dans la config ne change rien en production.
t.verifier(decider(false, "partie", "", 0) == "hub", "Debug.mode lu hors de Studio")
t.verifier(decider(false, "hub", "guid", 0) == "partie", "Debug.mode lu hors de Studio")

t.verifier(decider(true, "partie", "", 0) == "partie", "partie forcée en Studio")
t.verifier(decider(true, "hub", "guid", 0) == "hub", "hub forcé en Studio")
t.verifier(decider(true, "aucun", "", 0) == "hub", "Studio sans forçage")

-- Environnements : l'univers de l'étape 1b est la production (SCHEMA_CONFIGS §4.17).
local vrai = Config.Environnements
t.verifier(vrai.universes.production == 10774251279, "univers de production non déclaré")

local CONFIG: Types.Environnements = {
	universes = { test = 111, production = 222 },
	prefixeStore = { studio = "studio_", test = "test_", production = "prod_" },
}

do
	local e = Environnement.resoudre(CONFIG, 222, false)
	t.verifier(e.id == "production" and e.prefixeStore == "prod_" and e.cleIds == "production", "production")
	e = Environnement.resoudre(CONFIG, 111, false)
	t.verifier(e.id == "test" and e.prefixeStore == "test_" and e.cleIds == "test", "test")
end

do
	-- Studio garde son préfixe quel que soit l'univers ouvert, et lit les ids de cet univers (arbitrage 18).
	local e = Environnement.resoudre(CONFIG, 222, true)
	t.verifier(e.id == "studio" and e.prefixeStore == "studio_" and e.cleIds == "production", "Studio sur production")
	e = Environnement.resoudre(CONFIG, 0, true)
	t.verifier(e.id == "studio" and e.cleIds == nil, "Studio sur une place non publiée")
end

do
	-- Un univers inconnu ne touche à aucun store : le démarrage s'arrête, parties fermées.
	local ok = pcall(Environnement.resoudre, CONFIG, 333, false)
	t.verifier(not ok, "univers inconnu accepté")
	ok = pcall(Environnement.resoudre, { universes = {}, prefixeStore = CONFIG.prefixeStore }, 0, false)
	t.verifier(not ok, "aucun univers déclaré : GameId nil pris pour un univers")
end

do
	local ids: Types.IdsParEnv = { test = 5, production = 6 }
	t.verifier(Environnement.idPour(Environnement.resoudre(CONFIG, 222, false), ids) == 6, "id de production")
	t.verifier(Environnement.idPour(Environnement.resoudre(CONFIG, 111, false), ids) == 5, "id de test")
	t.verifier(Environnement.idPour(Environnement.resoudre(CONFIG, 222, true), ids) == 6, "Studio : univers ouvert")
	t.verifier(Environnement.idPour(Environnement.resoudre(CONFIG, 0, true), ids) == nil, "place non publiée")
	t.verifier(Environnement.idPour(Environnement.resoudre(CONFIG, 111, false), {}) == nil, "id absent")
end

t.fin()
