--!strict
-- Constructeurs de séquences validés pour ParticleEmitter, Beam et Trail (erreurs en français).
-- Point de nombre : { temps, valeur } ou { temps, valeur, enveloppe } ; point de couleur : { temps, Color3 }.
-- Règles moteur : 2 à 20 points, premier au temps 0, dernier au temps 1, temps non décroissants, enveloppe ≥ 0.
-- Exemple : Sequences.Nombre({ { 0, 0.5 }, { 0.3, 2, 0.4 }, { 1, 0 } })

local Limites = require(script.Parent.Limites)

export type PointNombre = { number }
export type PointCouleur = { number | Color3 }

local Sequences = {}

local BLANC = Color3.new(1, 1, 1)
local NOIR = Color3.new(0, 0, 0)

local function fini(x: number): boolean
	return x == x and x ~= math.huge and x ~= -math.huge
end

local function composante(x: number): number
	if x ~= x then
		return 0
	end
	return math.clamp(x, 0, 1)
end

-- Niveau 3 : l'erreur désigne l'appelant de la fonction publique.
local function verifierTemps(temps: { number }, quoi: string)
	local n = #temps
	if n < Limites.KEYPOINTS_MIN or n > Limites.KEYPOINTS_MAX then
		error(`{quoi} : il faut entre {Limites.KEYPOINTS_MIN} et {Limites.KEYPOINTS_MAX} points (reçu {n})`, 3)
	end
	if temps[1] ~= 0 or temps[n] ~= 1 then
		error(`{quoi} : le premier point doit être au temps 0 et le dernier au temps 1`, 3)
	end
	for i = 2, n do
		if temps[i] < temps[i - 1] then
			error(`{quoi} : temps décroissant au point {i}`, 3)
		end
	end
end

-- Couleur ramenée dans [0, 1] (ColorSequenceKeypoint n'accepte pas de HDR).
function Sequences.Bornee(couleur: Color3): Color3
	return Color3.new(composante(couleur.R), composante(couleur.G), composante(couleur.B))
end

function Sequences.Nombre(points: { PointNombre }): NumberSequence
	local temps: { number } = {}
	local cles: { NumberSequenceKeypoint } = {}
	for i, point in points do
		local t, valeur, enveloppe = point[1], point[2], point[3] or 0
		if
			typeof(t) == "number"
			and typeof(valeur) == "number"
			and typeof(enveloppe) == "number"
			and fini(t)
			and fini(valeur)
			and fini(enveloppe)
			and enveloppe >= 0
		then
			temps[i] = t
			cles[i] = NumberSequenceKeypoint.new(t, valeur, enveloppe)
		else
			error(`Sequences.Nombre : point {i} invalide (attendu : temps, valeur, enveloppe ≥ 0 facultative)`, 2)
		end
	end
	verifierTemps(temps, "Sequences.Nombre")
	return NumberSequence.new(cles)
end

function Sequences.Couleur(points: { PointCouleur }): ColorSequence
	local temps: { number } = {}
	local cles: { ColorSequenceKeypoint } = {}
	for i, point in points do
		local t, couleur = point[1], point[2]
		if typeof(t) == "number" and typeof(couleur) == "Color3" and fini(t) then
			temps[i] = t
			cles[i] = ColorSequenceKeypoint.new(t, Sequences.Bornee(couleur))
		else
			error(`Sequences.Couleur : point {i} invalide (attendu : temps, Color3)`, 2)
		end
	end
	verifierTemps(temps, "Sequences.Couleur")
	return ColorSequence.new(cles)
end

function Sequences.Constante(valeur: number): NumberSequence
	if typeof(valeur) ~= "number" or not fini(valeur) then
		error("Sequences.Constante : nombre fini attendu", 2)
	end
	return NumberSequence.new(valeur)
end

-- Transparence : 1 → `transparence` (défaut 0) pendant `entree`, palier, puis → 1 sur `sortie` (fractions de la vie).
function Sequences.Fondu(entree: number, sortie: number, transparence: number?): NumberSequence
	local base = transparence or 0
	if
		typeof(entree) ~= "number"
		or typeof(sortie) ~= "number"
		or typeof(base) ~= "number"
		or not (entree >= 0 and sortie >= 0 and entree + sortie <= 1)
		or not (base >= 0 and base <= 1)
	then
		error("Sequences.Fondu : entree, sortie ≥ 0 avec entree + sortie ≤ 1, transparence entre 0 et 1", 2)
	end
	local cles: { NumberSequenceKeypoint } = {}
	if entree > 0 then
		table.insert(cles, NumberSequenceKeypoint.new(0, 1))
		table.insert(cles, NumberSequenceKeypoint.new(entree, base))
	else
		table.insert(cles, NumberSequenceKeypoint.new(0, base))
	end
	if sortie > 0 then
		local debutSortie = 1 - sortie
		if debutSortie > entree then
			table.insert(cles, NumberSequenceKeypoint.new(debutSortie, base))
		end
		table.insert(cles, NumberSequenceKeypoint.new(1, 1))
	else
		table.insert(cles, NumberSequenceKeypoint.new(1, base))
	end
	return NumberSequence.new(cles)
end

-- Multiplie valeurs et enveloppes (mise à l'échelle des tailles par options.Taille).
function Sequences.Echelle(sequence: NumberSequence, facteur: number): NumberSequence
	local cles: { NumberSequenceKeypoint } = {}
	for _, cle in sequence.Keypoints do
		table.insert(cles, NumberSequenceKeypoint.new(cle.Time, cle.Value * facteur, cle.Envelope * math.abs(facteur)))
	end
	return NumberSequence.new(cles)
end

-- Couleur d'une ColorSequence au temps t (interpolation linéaire RGB, comme le moteur).
function Sequences.Evaluer(sequence: ColorSequence, temps: number): Color3
	local cles = sequence.Keypoints
	local t = math.clamp(temps, 0, 1)
	for i = 1, #cles - 1 do
		local a, b = cles[i], cles[i + 1]
		if t >= a.Time and t <= b.Time then
			local ecart = b.Time - a.Time
			if ecart <= 0 then
				return b.Value
			end
			return a.Value:Lerp(b.Value, (t - a.Time) / ecart)
		end
	end
	return cles[#cles].Value
end

-- Color3 → dégradé « cœur chaud » (clair → couleur → sombre) ; ColorSequence renvoyée telle quelle.
function Sequences.DepuisCouleur(couleur: Color3 | ColorSequence): ColorSequence
	if typeof(couleur) == "ColorSequence" then
		return couleur
	elseif typeof(couleur) == "Color3" then
		local c = Sequences.Bornee(couleur)
		return ColorSequence.new({
			ColorSequenceKeypoint.new(0, c:Lerp(BLANC, 0.55)),
			ColorSequenceKeypoint.new(0.35, c),
			ColorSequenceKeypoint.new(1, c:Lerp(NOIR, 0.3)),
		})
	end
	error("Sequences.DepuisCouleur : Color3 ou ColorSequence attendu", 2)
end

-- [Beam.yaml Segments] n keypoints exigent au moins n − 1 segments pour s'afficher correctement.
function Sequences.SegmentsRequis(couleur: ColorSequence, transparence: NumberSequence): number
	return math.max(#couleur.Keypoints, #transparence.Keypoints, 2) - 1
end

return Sequences
