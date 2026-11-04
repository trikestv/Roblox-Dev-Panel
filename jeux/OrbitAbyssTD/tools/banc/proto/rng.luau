--!strict
local DEUX32 = 4294967296
local function mul32(a: number, b: number): number
	local al = a % 65536
	local ah = (a - al) / 65536
	return (al * b + ((ah * b) % 65536) * 65536) % DEUX32
end
local function mix(h: number): number
	h = bit32.bxor(h, bit32.rshift(h, 16))
	h = mul32(h, 0x85EBCA6B)
	h = bit32.bxor(h, bit32.rshift(h, 13))
	h = mul32(h, 0xC2B2AE35)
	return bit32.bxor(h, bit32.rshift(h, 16))
end
local Rng = {}
export type Rng = { number }
function Rng.brut(a: number, b: number, c: number, d: number): Rng
	return { a, b, c, d }
end
function Rng.creer(graine: number, a: number, b: number): Rng
	local h1 = mix(graine % DEUX32)
	local h2 = mix((h1 + a) % DEUX32)
	local h3 = mix((h2 + b) % DEUX32)
	local h4 = mix((h3 + 0x9E3779B9) % DEUX32)
	return { h1, h2, h3, bit32.bor(h4, 1) }
end
function Rng.suivant(r: Rng): number
	local s0, s1, s2, s3 = r[1], r[2], r[3], r[4]
	local res = (bit32.lrotate((s1 * 5) % DEUX32, 7) * 9) % DEUX32
	local t = bit32.lshift(s1, 9)
	s2 = bit32.bxor(s2, s0)
	s3 = bit32.bxor(s3, s1)
	s1 = bit32.bxor(s1, s2)
	s0 = bit32.bxor(s0, s3)
	s2 = bit32.bxor(s2, t)
	s3 = bit32.lrotate(s3, 11)
	r[1], r[2], r[3], r[4] = s0, s1, s2, s3
	return res
end
function Rng.flottant(r: Rng): number
	return Rng.suivant(r) / DEUX32
end
function Rng.entier(r: Rng, n: number): number
	return Rng.suivant(r) % n + 1
end
function Rng.hacher(s: string): number
	local h = 2166136261
	for i = 1, #s do
		h = mul32(bit32.bxor(h, string.byte(s, i)), 16777619)
	end
	return h
end
return Rng
