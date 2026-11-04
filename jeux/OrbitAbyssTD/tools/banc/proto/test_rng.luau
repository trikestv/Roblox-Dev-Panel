--!strict
local Rng = require("./rng")
local r = Rng.brut(1, 2, 3, 4)
local t = {}
for i = 1, 6 do
	t[i] = Rng.suivant(r)
end
print(table.concat(t, ","))
local r2 = Rng.brut(0x9E3779B9, 0x243F6A88, 0xB7E15162, 0xDEADBEEF)
print(Rng.suivant(r2), Rng.suivant(r2), Rng.suivant(r2))
print("fnv espace_1", Rng.hacher("espace_1"))
-- uniformite grossiere et vitesse
local r3 = Rng.creer(12345, Rng.hacher("espace_1"), 7)
local c = os.clock()
local somme = 0
local N = 5000000
for _ = 1, N do
	somme += Rng.flottant(r3)
end
print("moyenne", somme / N, "ns/appel", (os.clock() - c) / N * 1e9)
