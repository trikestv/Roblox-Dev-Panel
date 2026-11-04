--!strict
-- Visuels : d'un ennemi à son modèle (ARCHITECTURE §9). Seul endroit à changer quand les assets remplaceront les silhouettes,
-- à l'étape 7 ; visuel(tourId, niveau, skinId) viendra ici à l'étape 4. besoins est pur, testé sous Lune.
local PoolModeles = require("@game/ReplicatedStorage/Client/Modele3D/PoolModeles")
local Silhouettes = require("@game/ReplicatedStorage/Client/Modele3D/Silhouettes")
local Types = require("@game/ReplicatedStorage/Noyau/Types")

export type Besoin = { mob: string, genre: Types.GenreEnnemi, nombre: number }

export type Visuels = {
	cfg: Types.Resolue,
	pool: PoolModeles.Pool,
	silhouettes: { [string]: Silhouettes.Silhouette },
}

local Visuels = {}

-- Un mini-boss n'a pas le modèle de son mob : même silhouette, échelle et teinte à part.
local function cleDe(mob: string, genre: Types.GenreEnnemi): string
	return if genre == "miniBoss" then `{mob}#miniBoss` else mob
end

-- Ce que cette sous-map peut montrer : les mobs de ses vagues, ceux que son boss invoque, son mini-boss, son boss.
-- Sans chevauchement, une vague tient en corpsBase + corpsParVague × vagues ; au-delà, une réserve à sec clone.
function Visuels.besoins(cfg: Types.Resolue): { Besoin }
	local profil = cfg.sousMap.vagues
	local nombre = cfg.regles.corpsBase + cfg.regles.corpsParVague * cfg.difficulte.vagues
	local liste: { Besoin } = {}
	local vus: { [string]: boolean } = {}

	local function ajouter(mob: string)
		if not vus[mob] then
			vus[mob] = true
			table.insert(liste, { mob = mob, genre = "normal", nombre = nombre })
		end
	end

	for _, tranche in profil.tranches do
		for _, entree in tranche.poids do
			ajouter(entree.mob)
		end
	end
	for _, speciale in profil.speciales do
		for _, groupe in speciale.corps do
			ajouter(groupe.mob)
		end
	end
	for _, capacite in cfg.boss.capacites do
		for _, effet in capacite.effets do
			if effet.verbe == "invoque" then
				ajouter(effet.valeurs.mob)
			end
		end
	end
	table.insert(liste, { mob = profil.miniBoss, genre = "miniBoss", nombre = 1 })
	table.insert(liste, { mob = cfg.boss.id, genre = "boss", nombre = 1 })
	return liste
end

local function reserver(v: Visuels, mob: string, genre: Types.GenreEnnemi, nombre: number)
	local cle = cleDe(mob, genre)
	local silhouette = Silhouettes.decrire(v.cfg, mob, genre)
	v.silhouettes[cle] = silhouette
	PoolModeles.reserver(v.pool, cle, Silhouettes.construire(silhouette), nombre)
end

function Visuels.creer(cfg: Types.Resolue, dossier: Instance): Visuels
	local v: Visuels = { cfg = cfg, pool = PoolModeles.creer(dossier), silhouettes = {} }
	for _, besoin in Visuels.besoins(cfg) do
		reserver(v, besoin.mob, besoin.genre, besoin.nombre)
	end
	return v
end

function Visuels.prendre(
	v: Visuels,
	mob: string,
	genre: Types.GenreEnnemi
): (PoolModeles.Exemplaire, Silhouettes.Silhouette)
	local cle = cleDe(mob, genre)
	if v.silhouettes[cle] == nil then
		reserver(v, mob, genre, 0)
	end
	return PoolModeles.prendre(v.pool, cle), v.silhouettes[cle]
end

return Visuels
