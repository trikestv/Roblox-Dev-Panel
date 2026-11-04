--!strict
-- rejeu : le côté Lune du critère de l'étape 3, « même graine, même empreinte sous Lune et en Studio » (ARCHITECTURE §12).
-- Imprime la référence : en playtest, ServerStorage.DebugPartie:Invoke("rejouer", graine) doit rendre les mêmes valeurs.
local Config = require("@game/ReplicatedStorage/Config")
local DebugStudio = require("@game/ServerScriptService/Systemes/DebugStudio")

local Aide = require("../Aide")

local t = Aide.test("rejeu")

local vues: { [number]: boolean } = {}
for _, graine in { 1, 7, 42 } do
	local r = DebugStudio.rejouer(Config, graine)
	print(`graine {graine} : empreinte {r.empreinte}, n = {r.n}, vague {r.vague}, {r.vies} vies, {r.cause}`)
	t.verifier(r.cause == "vies" and r.vies == 0, `graine {graine} : Station sans tour doit perdre, cause {r.cause}`)
	t.verifier(Aide.egaux(r, DebugStudio.rejouer(Config, graine)), `graine {graine} : deux rejeux différents`)
	t.verifier(not vues[r.empreinte], `graine {graine} : même empreinte qu'une autre graine`)
	vues[r.empreinte] = true
end

t.fin()
