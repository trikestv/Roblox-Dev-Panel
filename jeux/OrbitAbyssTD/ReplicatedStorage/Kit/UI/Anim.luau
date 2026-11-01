--!strict
-- Tweens du kit. Règles :
-- - mouvement = true (échelle, position, taille) : instantané si le joueur a activé « Réduire les animations »
--   (GuiService.ReducedMotionEnabled, doc accessibility.md). Couleurs et transparences restent animées.
-- - mode aperçu (UI.ModeApercu, Edit via execute_luau) : valeurs finales posées directement, aucun tween.
-- - Piste : un seul tween à la fois ; en lancer un nouveau annule le précédent (pas de tweens empilés).

local GuiService = game:GetService("GuiService")
local TweenService = game:GetService("TweenService")

export type Proprietes = { [string]: any }

export type Piste = {
	Jouer: (instance: Instance, info: TweenInfo, cibles: Proprietes, mouvement: boolean?) -> Tween?,
	Arreter: () -> (),
}

local Anim = {}

local apercu = false

function Anim.DefinirApercu(actif: boolean)
	apercu = actif
end

function Anim.EnApercu(): boolean
	return apercu
end

-- true si les mouvements doivent être instantanés.
function Anim.MouvementReduit(): boolean
	return apercu or GuiService.ReducedMotionEnabled
end

local function appliquer(instance: Instance, cibles: Proprietes)
	local cible: any = instance
	for propriete, valeur in cibles do
		cible[propriete] = valeur
	end
end

-- Lance un tween, ou pose directement les valeurs (aperçu, durée nulle, mouvement réduit) et renvoie nil.
function Anim.Jouer(instance: Instance, info: TweenInfo, cibles: Proprietes, mouvement: boolean?): Tween?
	if apercu or info.Time + info.DelayTime <= 0 or (mouvement == true and GuiService.ReducedMotionEnabled) then
		appliquer(instance, cibles)
		return nil
	end
	local tween = TweenService:Create(instance, info, cibles)
	tween:Play()
	return tween
end

-- Appelle `rappel` quand le tween se termine normalement (pas s'il est annulé) ; tout de suite si tween = nil.
function Anim.Apres(tween: Tween?, rappel: () -> ()): RBXScriptConnection?
	if tween == nil then
		rappel()
		return nil
	end
	return tween.Completed:Once(function(etat: Enum.PlaybackState)
		if etat == Enum.PlaybackState.Completed then
			rappel()
		end
	end)
end

function Anim.Piste(): Piste
	local courant: Tween? = nil

	local function arreter()
		local tween = courant
		courant = nil
		if tween then
			tween:Cancel()
		end
	end

	local function jouer(instance: Instance, info: TweenInfo, cibles: Proprietes, mouvement: boolean?): Tween?
		arreter()
		local tween = Anim.Jouer(instance, info, cibles, mouvement)
		courant = tween
		return tween
	end

	return {
		Jouer = jouer,
		Arreter = arreter,
	}
end

return Anim
