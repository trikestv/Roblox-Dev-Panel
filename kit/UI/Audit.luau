--!strict
-- Audit d'une UI affichée (Play : execute_luau datamodel_type Client ; aperçu Edit : racine StarterGui).
-- Signale : texte coupé (TextFits), texte < 9 px, TextScaled sans UITextSizeConstraint, contraste insuffisant
-- (texte sans contour de texte, hors bouton désactivé, fond opaque le plus proche), bouton < CibleMin px,
-- bouton sur le JumpButton ou dans le coin bas-gauche du stick (si PreferredInput = Touch), bouton dans un
-- ScreenGui ScreenInsets None, élément de premier niveau qui dépasse de l'écran.
-- Seuls les éléments réellement visibles sont examinés.
-- Lancer après un task.wait() : mise en page et AbsoluteSize doivent être calculées.
-- Seuils : WCAG 4.5:1 (3:1 pour ≥ 24 px, ou ≥ 18,66 px en gras) et 44 px : conventions externes, pas des
-- valeurs de la doc Roblox (qui demande seulement un contraste « suffisant » et des cibles « assez grandes »).

local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local StarterGui = game:GetService("StarterGui")
local UserInputService = game:GetService("UserInputService")

local Types = require(script.Parent.Types)

type InfosTexte = {
	Texte: string,
	Taille: number,
	Echelle: boolean,
	Tient: boolean,
	Couleur: Color3,
	Transparence: number,
	Contour: number,
	Gras: boolean,
}

local Audit = {}

local function lineaire(composante: number): number
	if composante <= 0.03928 then
		return composante / 12.92
	end
	return ((composante + 0.055) / 1.055) ^ 2.4
end

local function luminance(couleur: Color3): number
	return 0.2126 * lineaire(couleur.R) + 0.7152 * lineaire(couleur.G) + 0.0722 * lineaire(couleur.B)
end

-- Ratio de contraste WCAG entre deux couleurs (1 à 21).
function Audit.Contraste(a: Color3, b: Color3): number
	local la, lb = luminance(a), luminance(b)
	return (math.max(la, lb) + 0.05) / (math.min(la, lb) + 0.05)
end

local function estVisible(objet: GuiObject): boolean
	local courant: Instance? = objet
	while courant do
		if courant:IsA("GuiObject") then
			if not courant.Visible then
				return false
			end
		elseif courant:IsA("LayerCollector") then
			return courant.Enabled
		end
		courant = courant.Parent
	end
	return true
end

local function fondOpaque(objet: GuiObject): Color3?
	local courant: Instance? = objet
	while courant do
		if courant:IsA("GuiObject") and courant.BackgroundTransparency < 0.5 then
			return courant.BackgroundColor3
		elseif courant:IsA("LayerCollector") then
			return nil
		end
		courant = courant.Parent
	end
	return nil
end

local function infosTexte(objet: GuiObject): InfosTexte?
	if not (objet:IsA("TextLabel") or objet:IsA("TextButton") or objet:IsA("TextBox")) then
		return nil
	end
	-- Mêmes propriétés sur les trois classes (TextLabel.yaml, TextButton.yaml, TextBox.yaml).
	local texte: any = objet
	local police: Font = texte.FontFace
	return {
		Texte = texte.ContentText,
		Taille = texte.TextSize,
		Echelle = texte.TextScaled,
		Tient = texte.TextFits,
		Couleur = texte.TextColor3,
		Transparence = texte.TextTransparency,
		Contour = texte.TextStrokeTransparency,
		Gras = police.Bold,
	}
end

-- Texte d'un bouton désactivé (lui-même ou un ancêtre) : exempté de contraste (WCAG, composant inactif).
local function dansBoutonInactif(objet: GuiObject): boolean
	local courant: Instance? = objet
	while courant and not courant:IsA("LayerCollector") do
		if courant:IsA("GuiButton") and not courant.Interactable then
			return true
		end
		courant = courant.Parent
	end
	return false
end

local function chevauche(a: GuiObject, b: GuiObject): boolean
	local aMin, bMin = a.AbsolutePosition, b.AbsolutePosition
	local aMax, bMax = aMin + a.AbsoluteSize, bMin + b.AbsoluteSize
	return aMin.X < bMax.X and bMin.X < aMax.X and aMin.Y < bMax.Y and bMin.Y < aMax.Y
end

local function racineParDefaut(): Instance
	local joueur: Player? = Players.LocalPlayer
	if joueur then
		local playerGui = joueur:FindFirstChildOfClass("PlayerGui")
		if playerGui then
			return playerGui
		end
	end
	return StarterGui
end

-- JumpButton des contrôles tactiles par défaut (nom utilisé par la doc position-and-size.md), s'il est affiché.
local function boutonSaut(): GuiObject?
	local joueur: Player? = Players.LocalPlayer
	local playerGui = if joueur then joueur:FindFirstChildOfClass("PlayerGui") else nil
	local saut = if playerGui then playerGui:FindFirstChild("JumpButton", true) else nil
	if saut and saut:IsA("GuiObject") and estVisible(saut) then
		return saut
	end
	return nil
end

-- Renvoie la liste des problèmes « chemin : message » (vide si rien à signaler).
function Audit.Auditer(racine: Instance?, options: Types.OptionsAudit?): { string }
	local cibleMin = (options and options.CibleMin) or 44
	local contrasteMin = (options and options.ContrasteMin) or 4.5
	local cible = racine or racineParDefaut()
	-- Contrôles tactiles masqués (Fenetre ouverte, menu plein écran) : pas de zone du stick à éviter.
	local tactile = UserInputService.PreferredInput == Enum.PreferredInput.Touch and GuiService.TouchControlsEnabled
	local saut = boutonSaut()
	local problemes: { string } = {}

	local function signaler(objet: Instance, message: string)
		table.insert(problemes, `{objet:GetFullName()} : {message}`)
	end

	local function auditer(objet: GuiObject)
		local ancetre = objet:FindFirstAncestorOfClass("ScreenGui")
		local ecran: ScreenGui? = if ancetre and ancetre:IsA("ScreenGui") then ancetre else nil

		local infos = infosTexte(objet)
		if infos and infos.Texte ~= "" and infos.Transparence < 0.9 then
			if not infos.Tient then
				signaler(objet, "texte coupé ou tronqué (TextFits = false)")
			end
			if infos.Echelle then
				local contrainte = objet:FindFirstChildOfClass("UITextSizeConstraint")
				if contrainte and contrainte:IsA("UITextSizeConstraint") then
					if contrainte.MinTextSize < 9 then
						signaler(objet, `UITextSizeConstraint.MinTextSize = {contrainte.MinTextSize} (< 9)`)
					end
				else
					signaler(objet, "TextScaled sans UITextSizeConstraint (texte illisible ou énorme selon l'écran)")
				end
			elseif infos.Taille < 9 then
				signaler(objet, `TextSize = {infos.Taille} (< 9)`)
			end
			-- Texte contouré (TextStrokeTransparency faible) : lisible sur tout fond, contraste non calculé.
			if infos.Contour > 0.6 and not dansBoutonInactif(objet) then
				local fond = fondOpaque(objet)
				if fond then
					local ratio = Audit.Contraste(infos.Couleur, fond)
					local grand = infos.Taille >= 24 or (infos.Taille >= 18.66 and infos.Gras)
					local seuil = if grand then math.min(contrasteMin, 3) else contrasteMin
					if ratio < seuil then
						signaler(objet, string.format("contraste %.2f:1 < %.1f:1", ratio, seuil))
					end
				end
			end
		end

		if objet:IsA("GuiButton") and objet.Interactable and objet:GetAttribute("KitUIVoile") ~= true then
			local taille = objet.AbsoluteSize
			if taille.X < cibleMin - 0.5 or taille.Y < cibleMin - 0.5 then
				signaler(objet, `cible {math.round(taille.X)}x{math.round(taille.Y)} px < {cibleMin} px`)
			end
			if saut and chevauche(objet, saut) then
				signaler(objet, "chevauche le bouton de saut tactile")
			end
			if tactile and ecran then
				local zone = ecran.AbsoluteSize
				local relatif = objet.AbsolutePosition - ecran.AbsolutePosition
				if relatif.X < zone.X * 0.3 and relatif.Y + objet.AbsoluteSize.Y > zone.Y * 0.6 then
					signaler(objet, "dans le coin bas-gauche (zone probable du stick tactile)")
				end
			end
			if ecran and ecran.ScreenInsets == Enum.ScreenInsets.None then
				signaler(objet, "bouton dans un ScreenGui ScreenInsets = None (encoche, top bar)")
			end
		end

		local parent = objet.Parent
		if parent and parent:IsA("ScreenGui") then
			local debut = objet.AbsolutePosition - parent.AbsolutePosition
			local fin = debut + objet.AbsoluteSize
			local zone = parent.AbsoluteSize
			if debut.X < -1 or debut.Y < -1 or fin.X > zone.X + 1 or fin.Y > zone.Y + 1 then
				signaler(objet, "dépasse de l'écran (zone sûre du ScreenGui)")
			end
		end
	end

	for _, descendant in cible:GetDescendants() do
		if descendant:IsA("GuiObject") and estVisible(descendant) then
			auditer(descendant)
		end
	end
	return problemes
end

return Audit
