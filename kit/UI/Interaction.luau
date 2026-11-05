--!strict
-- État visuel d'un GuiButton : repos, survol (souris, ou sélection à la manette), appui, desactive.
-- Source : GuiObject.GuiState (Idle, Hover, Press, NonInteractable) + Interactable + SelectionGained/Lost.
-- GuiState est relu (task.defer) après chaque événement souris/toucher : filet si un changement est manqué.
-- Le rappel n'est appelé qu'aux changements, jamais pour l'état initial (le composant pose son apparence lui-même).
-- Côté client uniquement.

local Types = require(script.Parent.Types)

export type Suivi = {
	Etat: () -> Types.Etat, -- état actuel, recalculé
	Rafraichir: () -> (), -- recalcule et rappelle si l'état a changé
	Arreter: () -> (),
}

local Interaction = {}

function Interaction.Suivre(bouton: GuiButton, rappel: (etat: Types.Etat) -> ()): Suivi
	local selectionne = false
	local actif = true

	local function calculer(): Types.Etat
		if not bouton.Interactable then
			return "desactive"
		end
		local etat = bouton.GuiState
		if etat == Enum.GuiState.NonInteractable then
			return "desactive"
		elseif etat == Enum.GuiState.Press then
			return "appui"
		elseif etat == Enum.GuiState.Hover or selectionne then
			return "survol"
		end
		return "repos"
	end

	local dernier: Types.Etat = calculer()

	local function rafraichir()
		if not actif then
			return
		end
		local etat: Types.Etat = calculer() -- annoté : sans quoi Luau élargit le type en string
		if etat ~= dernier then
			dernier = etat
			rappel(etat)
		end
	end

	local function differer()
		task.defer(rafraichir)
	end

	local connexions: { RBXScriptConnection } = {
		bouton:GetPropertyChangedSignal("GuiState"):Connect(rafraichir),
		bouton:GetPropertyChangedSignal("Interactable"):Connect(rafraichir),
		bouton.MouseEnter:Connect(differer),
		bouton.MouseLeave:Connect(differer),
		bouton.InputBegan:Connect(differer),
		bouton.InputEnded:Connect(differer),
		bouton.SelectionGained:Connect(function()
			selectionne = true
			rafraichir()
		end),
		bouton.SelectionLost:Connect(function()
			selectionne = false
			rafraichir()
		end),
	}

	local function arreter()
		actif = false
		for _, connexion in connexions do
			connexion:Disconnect()
		end
		table.clear(connexions)
	end

	return {
		Etat = calculer,
		Rafraichir = rafraichir,
		Arreter = arreter,
	}
end

return Interaction
