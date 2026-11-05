--!strict
-- Vagues : profil de sous-map vers file d'apparition (CONX-5, LAC-08, LAC-09), loi temporelle ECO-17.
-- La composition ne dépend que de la graine, de la sous-map et de v : deux decks affrontent les mêmes vagues.
local Rng = require("./Rng")
local Types = require("./Types")
type Apparition = Types.Apparition
type Etat = Types.Etat
type Resolue = Types.Resolue

local Vagues = {}

-- Unités d'un corps : multNombre pour un mob d'essaim, 1 sinon.
local function unites(cfg: Resolue, mob: string): number
	for _, trait in ipairs(cfg.mobs[mob].traits) do
		local mecanique = cfg.traits[trait].mecanique
		if mecanique.type == "essaim" then
			return mecanique.multNombre
		end
	end
	return 1
end

local function tirer(cfg: Resolue, rng: Types.RngEtat, poids: { Types.PoidsMob }, sansEssaim: boolean): string
	local function permis(mob: string): boolean
		return not sansEssaim or unites(cfg, mob) == 1
	end
	local total = 0
	for _, p in ipairs(poids) do
		if permis(p.mob) then
			total += p.poids
		end
	end
	local reste = Rng.flottant(rng) * total
	local choisi = poids[1].mob
	for _, p in ipairs(poids) do
		if permis(p.mob) then
			choisi = p.mob
			reste -= p.poids
			if reste < 0 then
				break
			end
		end
	end
	return choisi
end

local function trancheDe(profil: Types.ProfilVagues, v: number): Types.Tranche
	for _, tranche in ipairs(profil.tranches) do
		if v >= tranche.de and v <= tranche.a then
			return tranche
		end
	end
	error(`aucune tranche pour la vague {v}`)
end

-- Un mob par corps : vague spéciale telle qu'écrite, sinon tirage pondéré, part d'essaim plafonnée (CONX-5).
local function composer(cfg: Resolue, rng: Types.RngEtat, v: number, corps: number): { string }
	local profil = cfg.sousMap.vagues
	local noms: { string } = {}
	for _, speciale in ipairs(profil.speciales) do
		if speciale.vague == v then
			for _, groupe in ipairs(speciale.corps) do
				for _ = 1, groupe.n do
					table.insert(noms, groupe.mob)
				end
			end
			return noms
		end
	end
	local poids = trancheDe(profil, v).poids
	local essaimsMax = math.floor(profil.partEssaimMax * corps)
	local essaims = 0
	for _ = 1, corps do
		local mob = tirer(cfg, rng, poids, essaims >= essaimsMax)
		if unites(cfg, mob) > 1 then
			essaims += 1
		end
		table.insert(noms, mob)
	end
	return noms
end

-- Espacement entre deux corps : interpolé par vague, ou réparti sur une durée fixe (ECO-17).
local function espacementS(cfg: Resolue, v: number, corps: number): number
	local loi = cfg.sousMap.vagues.loi
	if loi.mode == "espacement" then
		return loi.debutS + (loi.finS - loi.debutS) * (v - 1) / (cfg.difficulte.vagues - 1)
	end
	return loi.dureeS / corps
end

-- Insertion stable, en partant de la fin : une file presque triée reste en coût constant.
local function inserer(file: { Apparition }, a: Apparition)
	local i = #file
	while i >= 1 and file[i].pas > a.pas do
		i -= 1
	end
	table.insert(file, i + 1, a)
end

-- File de la vague v, à partir du pas n, triée par pas. Renvoie aussi le nombre de corps, 6 + v.
-- Mini-boss : remplace le dernier corps, multiples de 10 hors dernière vague (LAC-08). Boss : en queue, hors des 6 + v (E19).
function Vagues.generer(cfg: Resolue, graine: number, v: number, n: number): ({ Apparition }, number)
	local regles = cfg.regles
	local derniere = cfg.difficulte.vagues
	local corps = regles.corpsBase + regles.corpsParVague * v
	local noms = composer(cfg, Rng.creer(graine, Rng.hacher(cfg.sousMap.id), v), v, corps)
	local pasParCorps = espacementS(cfg, v, corps) / cfg.temps.dt
	local miniBoss = v % regles.miniBoss.periodeVagues == 0 and v < derniere

	local file: { Apparition } = {}
	for i, mob in ipairs(noms) do
		local pas = n + math.round((i - 1) * pasParCorps)
		if miniBoss and i == #noms then
			inserer(file, { pas = pas, mob = cfg.sousMap.vagues.miniBoss, genre = "miniBoss", vague = v })
		else
			for u = 0, unites(cfg, mob) - 1 do
				inserer(file, { pas = pas + u * cfg.temps.essaimPas, mob = mob, genre = "normal", vague = v })
			end
		end
	end
	if v == derniere then
		local pas = math.max(n + math.round(#noms * pasParCorps), file[#file].pas)
		table.insert(file, { pas = pas, mob = cfg.boss.id, genre = "boss", vague = v })
	end
	return file, corps
end

-- Verse une vague dans ce qu'il reste de la file. Au minuteur, deux vagues se chevauchent : la file reste triée par pas.
function Vagues.fusionner(etat: Etat, nouvelles: { Apparition })
	local reste: { Apparition } = {}
	for i = etat.iFile, #etat.file do
		table.insert(reste, etat.file[i])
	end
	for _, a in ipairs(nouvelles) do
		inserer(reste, a)
	end
	etat.file = reste
	etat.iFile = 1
end

return Vagues
