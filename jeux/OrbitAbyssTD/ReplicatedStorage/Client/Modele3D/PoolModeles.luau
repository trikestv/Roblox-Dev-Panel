--!strict
-- PoolModeles : exemplaires précréés par sous-map, ancrés, sans collision ni requête, parqués loin (ARCHITECTURE §9, CON-17).
-- Un lot BulkMoveTo par image, en FireCFrameChanged. Une réserve à sec clone plutôt que de laisser un ennemi invisible.
-- Parts d'une réserve : tout BasePart du modèle, la PrimaryPart d'abord, Parts à l'étape 3, MeshParts ensuite.

export type Exemplaire = {
	cle: string,
	parts: { BasePart },
	decalages: { CFrame }, -- depuis parts[1], par part
}

type Reserve = { modele: Model, libres: { Exemplaire } }

export type Pool = {
	dossier: Instance,
	reserves: { [string]: Reserve },
	parc: CFrame,
	lotParts: { BasePart },
	lotCadres: { CFrame },
}

local PARC_Y = 10000 -- au-dessus de toute caméra, et loin de FallenPartsDestroyHeight

local PoolModeles = {}

function PoolModeles.creer(dossier: Instance): Pool
	return { dossier = dossier, reserves = {}, parc = CFrame.new(0, PARC_Y, 0), lotParts = {}, lotCadres = {} }
end

local function preparer(modele: Model)
	for _, objet in modele:GetDescendants() do
		if objet:IsA("BasePart") then
			objet.Anchored = true
			objet.CanCollide = false
			objet.CanTouch = false
			objet.CanQuery = false
		end
	end
end

local function nouvelExemplaire(pool: Pool, cle: string, reserve: Reserve): Exemplaire
	local copie = reserve.modele:Clone()
	local racine = copie.PrimaryPart :: BasePart
	local parts: { BasePart } = { racine }
	local decalages: { CFrame } = { CFrame.identity }
	for _, objet in copie:GetDescendants() do
		if objet:IsA("BasePart") and objet ~= racine then
			table.insert(parts, objet)
			table.insert(decalages, racine.CFrame:ToObjectSpace(objet.CFrame))
		end
	end
	copie:PivotTo(pool.parc)
	copie.Parent = pool.dossier
	return { cle = cle, parts = parts, decalages = decalages }
end

-- modele reste hors du monde : il sert de patron, sa PrimaryPart est obligatoire.
function PoolModeles.reserver(pool: Pool, cle: string, modele: Model, nombre: number)
	preparer(modele)
	local reserve: Reserve = { modele = modele, libres = {} }
	pool.reserves[cle] = reserve
	for _ = 1, nombre do
		table.insert(reserve.libres, nouvelExemplaire(pool, cle, reserve))
	end
end

function PoolModeles.prendre(pool: Pool, cle: string): Exemplaire
	local reserve = pool.reserves[cle]
	return table.remove(reserve.libres) or nouvelExemplaire(pool, cle, reserve)
end

-- Cadre pour le prochain envoi. parts[1] prend cadre tel quel : un modèle d'une part ne multiplie aucun CFrame.
function PoolModeles.ecrire(pool: Pool, exemplaire: Exemplaire, cadre: CFrame)
	local lotParts, lotCadres = pool.lotParts, pool.lotCadres
	local n = #lotParts + 1
	lotParts[n] = exemplaire.parts[1]
	lotCadres[n] = cadre
	for i = 2, #exemplaire.parts do
		n += 1
		lotParts[n] = exemplaire.parts[i]
		lotCadres[n] = cadre * exemplaire.decalages[i]
	end
end

function PoolModeles.rendre(pool: Pool, exemplaire: Exemplaire)
	PoolModeles.ecrire(pool, exemplaire, pool.parc)
	table.insert(pool.reserves[exemplaire.cle].libres, exemplaire)
end

-- table.clear garde la capacité : d'une image à l'autre, les lots ne réallouent rien.
function PoolModeles.envoyer(pool: Pool)
	if #pool.lotParts > 0 then
		workspace:BulkMoveTo(pool.lotParts, pool.lotCadres, Enum.BulkMoveMode.FireCFrameChanged)
		table.clear(pool.lotParts)
		table.clear(pool.lotCadres)
	end
end

return PoolModeles
