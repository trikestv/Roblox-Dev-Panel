--!strict
-- Écran = ScreenGui réglé pour un nouveau projet (doc ScreenGui.yaml, on-screen-containers.md) :
-- ResetOnSpawn = false (survit au respawn), ZIndexBehavior = Sibling (fixé explicitement),
-- ScreenInsets = CoreUISafeInsets (hors top bar et encoches), SafeAreaCompatibility = None (recommandé pour
-- un nouveau projet), ClipToDeviceSafeArea = true. IgnoreGuiInset (legacy) n'est jamais touché.
-- Parent : option Parent, sinon UI.DefinirParent(), sinon PlayerGui du joueur local (LocalScript / Script Client).
--
-- Mode aperçu (Edit, via execute_luau) : UI.ModeApercu(true) avant de construire → écrans créés dans StarterGui
-- (affichés dans le viewport d'édition) avec l'attribut ApercuKitUI, animations instantanées.
-- UI.NettoyerApercu() les supprime : à appeler avant de sauvegarder la place.

local Players = game:GetService("Players")
local StarterGui = game:GetService("StarterGui")

local Anim = require(script.Parent.Anim)
local Nettoyeur = require(script.Parent.Nettoyeur)
local Types = require(script.Parent.Types)

local Ecran = {}

Ecran.ATTRIBUT_APERCU = "ApercuKitUI"

local ORDRES: { [Types.Couche]: number } = {
	hud = 0,
	menu = 10,
	modale = 20,
	notification = 30,
	chargement = 100,
}

local parentParDefaut: Instance? = nil
local apercu = false

-- Parent par défaut des écrans créés par le kit (nil = PlayerGui du joueur local).
function Ecran.DefinirParent(parent: Instance?)
	parentParDefaut = parent
end

function Ecran.ModeApercu(actif: boolean)
	apercu = actif
	Anim.DefinirApercu(actif)
	parentParDefaut = if actif then StarterGui else nil
end

function Ecran.EnApercu(): boolean
	return apercu
end

function Ecran.ParentParDefaut(): Instance
	local parent = parentParDefaut
	if parent then
		return parent
	end
	local joueur: Player? = Players.LocalPlayer
	if joueur == nil then
		error("[UI] aucun joueur local : passer Parent, ou appeler UI.ModeApercu(true) en Edit", 3)
	end
	return joueur:WaitForChild("PlayerGui")
end

-- Supprime les écrans d'aperçu de StarterGui ; renvoie leur nombre.
function Ecran.NettoyerApercu(): number
	local nombre = 0
	for _, enfant in StarterGui:GetChildren() do
		if enfant:GetAttribute(Ecran.ATTRIBUT_APERCU) == true then
			enfant:Destroy()
			nombre += 1
		end
	end
	return nombre
end

function Ecran.OrdreCouche(couche: Types.Couche): number
	return ORDRES[couche]
end

function Ecran.Creer(options: Types.OptionsEcran): Types.Ecran
	local nettoyeur = Nettoyeur.new()

	local gui = Instance.new("ScreenGui")
	gui.Name = options.Nom
	gui.ResetOnSpawn = false
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui.ScreenInsets = options.ZoneSure or Enum.ScreenInsets.CoreUISafeInsets
	gui.SafeAreaCompatibility = Enum.SafeAreaCompatibility.None
	gui.ClipToDeviceSafeArea = true
	-- Local annoté : sans type attendu, "hud" serait inféré string, refusé comme clé de ORDRES en --!strict.
	local couche: Types.Couche = options.Couche or "hud"
	gui.DisplayOrder = options.OrdreAffichage or ORDRES[couche]
	gui.Enabled = options.Actif ~= false
	if apercu then
		gui:SetAttribute(Ecran.ATTRIBUT_APERCU, true)
	end

	local detruit = false
	local function detruire()
		if detruit then
			return
		end
		detruit = true
		nettoyeur.Nettoyer()
		gui:Destroy()
	end
	nettoyeur.Connecter(gui.Destroying, detruire)

	gui.Parent = options.Parent or Ecran.ParentParDefaut()

	return {
		Instance = gui,
		Afficher = function(visible: boolean)
			gui.Enabled = visible
		end,
		EstAffiche = function(): boolean
			return gui.Enabled
		end,
		Detruire = detruire,
	}
end

return Ecran
