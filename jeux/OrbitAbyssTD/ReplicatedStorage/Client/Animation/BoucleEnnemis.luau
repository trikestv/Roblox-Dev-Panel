--!strict
-- BoucleEnnemis : seule boucle d'image des ennemis (ARCHITECTURE §9, CON-6). Ni Humanoid, ni clip : Miroir donne s, Noyau/Chemin
-- la position, BulkMoveTo déplace tout d'un coup. Flottement seul à l'étape 3 : les autres ProfilAnim arrivent avec leurs modèles.
local Chemin = require("@game/ReplicatedStorage/Noyau/Chemin")
local Miroir = require("@game/ReplicatedStorage/Client/Systeme/Miroir")
local PoolModeles = require("@game/ReplicatedStorage/Client/Modele3D/PoolModeles")
local Silhouettes = require("@game/ReplicatedStorage/Client/Modele3D/Silhouettes")
local Types = require("@game/ReplicatedStorage/Noyau/Types")
local Visuels = require("@game/ReplicatedStorage/Client/Modele3D/Visuels")

export type Vu = {
	exemplaire: PoolModeles.Exemplaire,
	hauteur: number,
	amplitude: number,
	pulsation: number, -- radians par seconde
	phase: number, -- par id : deux voisins ne flottent pas ensemble
}

local ANGLE_OR = 2.399963 -- radians : répartit les phases, quel que soit le nombre d'ennemis

local BoucleEnnemis = {}

function BoucleEnnemis.vu(id: number, exemplaire: PoolModeles.Exemplaire, s: Silhouettes.Silhouette): Vu
	local anim = s.anim
	local flotte = anim.repos == "flotte"
	return {
		exemplaire = exemplaire,
		hauteur = s.hauteur,
		amplitude = if flotte then anim.amplitude else 0,
		pulsation = if flotte then 2 * math.pi / anim.periodeS else 0,
		phase = id * ANGLE_OR,
	}
end

-- Position et direction unitaire au sol, pur. La direction lit l'intervalle d'avant : le dernier est nul sur un chemin entier.
function BoucleEnnemis.pose(
	chemin: Types.CheminEchantillons,
	s: number,
	vu: Vu,
	temps: number
): (number, number, number, number, number)
	local x, y, z = Chemin.pose(chemin, s)
	local i = math.max(math.floor(s), 1)
	local dx, dz = chemin.px[i + 1] - chemin.px[i], chemin.pz[i + 1] - chemin.pz[i]
	local norme = math.sqrt(dx * dx + dz * dz)
	y += vu.hauteur + vu.amplitude * math.sin(vu.pulsation * temps + vu.phase)
	return x, y, z, dx / norme, dz / norme
end

-- Une connexion pour toute la partie, jamais coupée : le joueur quitte la place en la quittant. RunService se lit ici pour
-- que pose et vu se chargent sous Lune.
function BoucleEnnemis.Demarrer(miroir: Miroir.Miroir, visuels: Visuels.Visuels)
	local chemin = miroir.cfg.chemin
	local pool = visuels.pool
	local vus: { [number]: Vu } = {}
	local temps = 0

	game:GetService("RunService").Heartbeat:Connect(function(dt: number)
		-- Sans allocation hors des apparitions, CFrame mis à part : BulkMoveTo les exige.
		for _, e in miroir.entrees do
			local exemplaire, silhouette = Visuels.prendre(visuels, e.mob, e.genre)
			vus[e.id] = BoucleEnnemis.vu(e.id, exemplaire, silhouette)
		end
		table.clear(miroir.entrees)
		for _, e in miroir.sorties do
			PoolModeles.rendre(pool, vus[e.id].exemplaire)
			vus[e.id] = nil
		end
		table.clear(miroir.sorties)

		Miroir.avancer(miroir, dt, workspace:GetServerTimeNow())

		temps += dt
		for id, e in miroir.ennemis do
			local vu = vus[id]
			local x, y, z, dx, dz = BoucleEnnemis.pose(chemin, e.s, vu, temps)
			-- Regard selon (dx, dz) : colonnes droite, haut, arrière d'un CFrame.
			PoolModeles.ecrire(pool, vu.exemplaire, CFrame.new(x, y, z, -dz, 0, -dx, 0, 1, 0, dx, 0, -dz))
		end
		PoolModeles.envoyer(pool)
	end)
end

return BoucleEnnemis
