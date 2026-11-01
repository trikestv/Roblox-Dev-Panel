--!strict
-- Fonctions internes du kit VFX : résolution des cibles, émission par attributs, gel, budget de lumières.
-- Utilisable côté client et en Edit (aperçu). Aucun effet de bord au require.

local GuiService = game:GetService("GuiService")
local Workspace = game:GetService("Workspace")

local Limites = require(script.Parent.Limites)
local Types = require(script.Parent.Types)

type Cible = Types.Cible

export type Resolution = {
	Repere: CFrame, -- CFrame monde de l'effet
	Parent: BasePart | Attachment, -- parent par défaut de l'ancre
	Part: BasePart?,
	Type: "Position" | "Part" | "Attachment",
}

local Outils = {}

-- Tag CollectionService posé sur chaque racine d'effet (retrouvable depuis execute_luau, quel que soit le script).
Outils.TAG = "VFX_Actif"

-- Valeurs d'origine mémorisées pendant un gel (attributs : fonctionne d'un environnement Luau à l'autre).
local ATTRIBUT_TIMESCALE = "VFX_TimeScale"
local ATTRIBUT_VITESSE_TEXTURE = "VFX_TextureSpeed"
local ATTRIBUT_DUREE_TRAINEE = "VFX_Lifetime"

local lumieresActives: { PointLight } = {}

function Outils.fini(x: number): boolean
	return x == x and x ~= math.huge and x ~= -math.huge
end

function Outils.vecteurFini(v: Vector3): boolean
	return Outils.fini(v.X) and Outils.fini(v.Y) and Outils.fini(v.Z)
end

function Outils.cframeFini(c: CFrame): boolean
	return Outils.vecteurFini(c.Position)
		and Outils.vecteurFini(c.XVector)
		and Outils.vecteurFini(c.YVector)
		and Outils.vecteurFini(c.ZVector)
end

-- CFrame placé en `position` dont l'axe +Y suit `normale`.
function Outils.repereNormale(position: Vector3, normale: Vector3): CFrame
	return CFrame.new(position) * CFrame.fromRotationBetweenVectors(Vector3.yAxis, normale)
end

function Outils.cframeMonde(instance: BasePart | Attachment): CFrame
	if instance:IsA("BasePart") then
		return instance.CFrame
	end
	return (instance :: Attachment).WorldCFrame
end

-- nil si la cible n'est pas utilisable : instance hors Workspace (détruite, non streamée) ou attachment orphelin.
function Outils.resoudre(cible: Cible, normale: Vector3?): Resolution?
	if typeof(cible) == "Vector3" then
		return {
			Repere = if normale then Outils.repereNormale(cible, normale) else CFrame.new(cible),
			Parent = Workspace.Terrain,
			Part = nil,
			Type = "Position",
		}
	elseif typeof(cible) == "CFrame" then
		return {
			Repere = if normale then Outils.repereNormale(cible.Position, normale) else cible,
			Parent = Workspace.Terrain,
			Part = nil,
			Type = "Position",
		}
	elseif typeof(cible) == "Instance" then
		if not cible:IsDescendantOf(Workspace) then
			return nil
		end
		if cible:IsA("BasePart") then
			local cf = cible.CFrame
			return {
				Repere = if normale then Outils.repereNormale(cf.Position, normale) else cf,
				Parent = cible,
				Part = cible,
				Type = "Part",
			}
		elseif cible:IsA("Attachment") then
			local parent = cible.Parent
			local support: (BasePart | Attachment)? = nil
			-- selene: allow(if_same_then_else)
			if parent and parent:IsA("BasePart") then -- branches séparées : raffinement de type par IsA
				support = parent
			elseif parent and parent:IsA("Attachment") then
				support = parent
			end
			if support then
				local cf = cible.WorldCFrame
				return {
					Repere = if normale then Outils.repereNormale(cf.Position, normale) else cf,
					Parent = support,
					Part = nil,
					Type = "Attachment",
				}
			end
		end
	end
	return nil
end

-- Deux vecteurs unitaires perpendiculaires à `direction` (non nulle) et entre eux.
function Outils.baseOrthonormee(direction: Vector3): (Vector3, Vector3)
	local d = direction.Unit
	local reference = if math.abs(d.Y) < 0.95 then Vector3.yAxis else Vector3.xAxis
	local u = d:Cross(reference).Unit
	local v = d:Cross(u).Unit
	return u, v
end

-- Option « Réduire les animations » du joueur (GuiService.ReducedMotionEnabled, Hidden, lecture seule).
function Outils.mouvementReduit(): boolean
	local ok, valeur = pcall(function(): any
		return (GuiService :: any).ReducedMotionEnabled
	end)
	return ok and valeur == true
end

-- Budget de PointLight d'effets allumées (Limites.LUMIERES_MAX). Purge à chaque appel des lumières sorties de
-- Workspace : détruites, ou part ciblée retirée sans Destroy (Parent = nil, streaming) où leur Parent reste non nil.
function Outils.reserverLumiere(lumiere: PointLight): boolean
	for i = #lumieresActives, 1, -1 do
		if not lumieresActives[i]:IsDescendantOf(Workspace) then
			table.remove(lumieresActives, i)
		end
	end
	if #lumieresActives >= Limites.LUMIERES_MAX then
		return false
	end
	table.insert(lumieresActives, lumiere)
	return true
end

function Outils.collecterEmetteurs(conteneur: Instance): { ParticleEmitter }
	local liste: { ParticleEmitter } = {}
	if conteneur:IsA("ParticleEmitter") then
		table.insert(liste, conteneur)
	end
	for _, descendant in conteneur:GetDescendants() do
		if descendant:IsA("ParticleEmitter") then
			table.insert(liste, descendant)
		end
	end
	return liste
end

-- Attribut EmitDelay valide (s), borné ; 0 sinon.
function Outils.delaiEmission(emetteur: ParticleEmitter): number
	local delai = emetteur:GetAttribute("EmitDelay")
	if typeof(delai) == "number" and Outils.fini(delai) and delai > 0 then
		return math.min(delai, Limites.EMIT_DELAI_MAX)
	end
	return 0
end

-- Convention communautaire (pas une API Roblox) : attribut EmitCount = particules d'une rafale,
-- EmitDelay = retard (s). Un émetteur sans EmitCount n'est pas touché (émission continue via Enabled/Rate).
function Outils.emettre(emetteurs: { ParticleEmitter }, multiplicateur: number)
	for _, emetteur in emetteurs do
		local nombre = emetteur:GetAttribute("EmitCount")
		if typeof(nombre) == "number" and Outils.fini(nombre) and nombre > 0 then
			local quantite = math.clamp(math.round(nombre * multiplicateur), 0, Limites.EMIT_MAX)
			if quantite > 0 then
				local delai = Outils.delaiEmission(emetteur)
				if delai > 0 then
					task.delay(delai, function()
						if emetteur.Parent ~= nil then
							emetteur:Emit(quantite)
						end
					end)
				else
					emetteur:Emit(quantite)
				end
			end
		end
	end
end

-- Temps max entre le démarrage d'un émetteur et la disparition de sa dernière particule.
function Outils.dureeVieEmetteur(emetteur: ParticleEmitter): number
	return Outils.delaiEmission(emetteur) + math.min(emetteur.Lifetime.Max, Limites.LIFETIME_MAX)
end

local function memoriser(instance: Instance, attribut: string, valeur: number)
	if instance:GetAttribute(attribut) == nil then
		instance:SetAttribute(attribut, valeur)
	end
end

local function restituer(instance: Instance, attribut: string): number?
	local valeur = instance:GetAttribute(attribut)
	instance:SetAttribute(attribut, nil)
	if typeof(valeur) == "number" then
		return valeur
	end
	return nil
end

local function figerUn(instance: Instance, fige: boolean)
	-- selene: allow(if_same_then_else)
	if instance:IsA("ParticleEmitter") then
		if fige then
			memoriser(instance, ATTRIBUT_TIMESCALE, instance.TimeScale)
			instance.TimeScale = 0
		else
			local ancien = restituer(instance, ATTRIBUT_TIMESCALE)
			if ancien then
				instance.TimeScale = ancien
			end
		end
	elseif instance:IsA("Smoke") then
		if fige then
			memoriser(instance, ATTRIBUT_TIMESCALE, instance.TimeScale)
			instance.TimeScale = 0
		else
			local ancien = restituer(instance, ATTRIBUT_TIMESCALE)
			if ancien then
				instance.TimeScale = ancien
			end
		end
	elseif instance:IsA("Beam") then
		if fige then
			memoriser(instance, ATTRIBUT_VITESSE_TEXTURE, instance.TextureSpeed)
			instance.TextureSpeed = 0
		else
			local ancien = restituer(instance, ATTRIBUT_VITESSE_TEXTURE)
			if ancien then
				instance.TextureSpeed = ancien
			end
		end
	elseif instance:IsA("Trail") then
		-- Trail n'a pas de TimeScale : Lifetime au maximum garde les segments existants pendant l'inspection.
		if fige then
			memoriser(instance, ATTRIBUT_DUREE_TRAINEE, instance.Lifetime)
			instance.Lifetime = Limites.TRAIL_LIFETIME_MAX
		else
			local ancien = restituer(instance, ATTRIBUT_DUREE_TRAINEE)
			if ancien then
				instance.Lifetime = ancien
			end
		end
	end
end

-- Gèle (ou dégèle) une racine d'effet et ses descendants. Ne met pas en pause les minuteries Lua :
-- utiliser Poignee:Figer quand la poignée est disponible.
function Outils.figer(racine: Instance, fige: boolean)
	figerUn(racine, fige)
	for _, descendant in racine:GetDescendants() do
		figerUn(descendant, fige)
	end
end

-- Annule un thread en attente ; sans effet sur le thread courant ou un thread terminé.
function Outils.annuler(thread: thread)
	if coroutine.status(thread) == "suspended" then
		task.cancel(thread)
	end
end

return Outils
