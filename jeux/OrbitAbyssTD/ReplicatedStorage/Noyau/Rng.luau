--!strict
-- Rng : xoshiro128** en bit32, identique bit à bit à tools/banc/proto/rng_ref.py (ARCHITECTURE §4.5).
-- Un flux par vague : Rng.creer(graine, hacher(sousMap), v). Le hasard fixe la composition, aucun dé en combat.
local Types = require("./Types")
type RngEtat = Types.RngEtat

local DEUX32 = 4294967296
local NOMBRE_OR = 0x9E3779B9

-- Produit modulo 2^32, sans perdre de bit : les opérandes restent sous 2^53.
local function mul32(a: number, b: number): number
	local bas = a % 65536
	local haut = (a - bas) / 65536
	return (bas * b + ((haut * b) % 65536) * 65536) % DEUX32
end

local function mix(h: number): number
	h = bit32.bxor(h, bit32.rshift(h, 16))
	h = mul32(h, 0x85EBCA6B)
	h = bit32.bxor(h, bit32.rshift(h, 13))
	h = mul32(h, 0xC2B2AE35)
	return bit32.bxor(h, bit32.rshift(h, 16))
end

local Rng = {}

function Rng.creer(graine: number, a: number, b: number): RngEtat
	local h1 = mix(graine % DEUX32)
	local h2 = mix((h1 + a) % DEUX32)
	local h3 = mix((h2 + b) % DEUX32)
	local h4 = mix((h3 + NOMBRE_OR) % DEUX32)
	return { a = h1, b = h2, c = h3, d = bit32.bor(h4, 1) } -- bor : l'état n'est jamais nul
end

function Rng.suivant(r: RngEtat): number
	local s0, s1, s2, s3 = r.a, r.b, r.c, r.d
	local sortie = (bit32.lrotate((s1 * 5) % DEUX32, 7) * 9) % DEUX32
	local t = bit32.lshift(s1, 9)
	s2 = bit32.bxor(s2, s0)
	s3 = bit32.bxor(s3, s1)
	s1 = bit32.bxor(s1, s2)
	s0 = bit32.bxor(s0, s3)
	s2 = bit32.bxor(s2, t)
	s3 = bit32.lrotate(s3, 11)
	r.a, r.b, r.c, r.d = s0, s1, s2, s3
	return sortie
end

-- Dans [0, 1[.
function Rng.flottant(r: RngEtat): number
	return Rng.suivant(r) / DEUX32
end

-- FNV-1a 32 bits : un id de sous-map vers un entier de flux.
function Rng.hacher(texte: string): number
	local h = 2166136261
	for i = 1, #texte do
		h = mul32(bit32.bxor(h, string.byte(texte, i)), 16777619)
	end
	return h
end

-- Mêle un nombre à un hachage, bit à bit : un écart d'un ulp sur un flottant change le résultat. Hors du pas.
function Rng.melanger(h: number, x: number): number
	local bas, haut = string.unpack("<I4I4", string.pack("<d", x))
	return mix(bit32.bxor(mix(bit32.bxor((h + NOMBRE_OR) % DEUX32, bas)), haut))
end

return Rng
