--!strict
-- intentions : idRequete reste dans le champ que le serveur accepte, y compris après 65 536 envois (ARCHITECTURE §6).
local Config = require("@game/ReplicatedStorage/Config")
local Intentions = require("@game/ReplicatedStorage/Client/Systeme/Intentions")
local Valider = require("@game/ServerScriptService/Systemes/Intentions/Valider")

local Aide = require("../Aide")

local t = Aide.test("intentions du client")

local recus: { { any } } = {}
local faux: any = {}
function faux.FireServer(_, ...: any)
	table.insert(recus, { ... })
end

t.verifier(Intentions.Envoyer("Pret") == nil, "envoi avant Brancher : doit rendre nil")
t.verifier(#recus == 0, "envoi avant Brancher")

Intentions.Brancher(faux)
t.verifier(Intentions.Envoyer("Arrivee") == 0, "premier idRequete")
t.verifier(Intentions.Envoyer("Placer", 1, 3, 4) == 1, "second idRequete")
local arrivee: { any } = { "Arrivee", 0 }
local placer: { any } = { "Placer", 1, 1, 3, 4 }
t.verifier(Aide.egaux(recus[1], arrivee), "forme de Arrivee")
t.verifier(Aide.egaux(recus[2], placer), "forme de Placer : nom, idRequete, arguments")

-- Le filtre du serveur accepte tout ce que le client envoie.
local contexte: any = { intentions = Config.Intentions, sections = Valider.sections(Config), mode = "partie" }
local dernier = 1
for _ = 1, 65534 do
	dernier = Intentions.Envoyer("Pret") :: number
end
t.verifier(dernier == 65535, `dernier id du champ : {dernier}`)
t.verifier(Intentions.Envoyer("Pret") == 0, "après 65535 : retour à 0")
for _, envoi in { recus[#recus - 1], recus[#recus] } do
	local schema, raison = Valider.entete(contexte, envoi[1], envoi[2])
	t.verifier(schema ~= nil, `refusé par le serveur : {raison}`)
end

t.fin()
