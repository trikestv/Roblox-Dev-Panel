--!strict
-- Démo client du kit VFX : une touche par recette, galerie fixe pour les captures, gel global, écoute réseau.
-- Copier dans jeux/<Jeu>/ReplicatedStorage/DemoVFX.client.luau (doc scripting/locations.md : Script client
-- dans ReplicatedStorage). Marche aussi dans StarterPlayerScripts grâce au garde ci-dessous.
-- Prérequis : jeux/<Jeu>/ReplicatedStorage/Kit/VFX. Serveur : DemoVFX.server.luau. Retirer avant publication.
--
--   Z Impact   X Explosion   C Etincelles   V Ramassage   T Soin   N Eclair   (rafales)
--   H Aura     J Fumee       K Trainee      L Rayon                           (même touche : marche / arrêt)
--   G galerie (rafales alignées devant le spawn)   F figer / reprendre   M tout nettoyer
-- Changer TOUCHES si le jeu utilise déjà ces touches (B est pris par DemoUI : inventaire ; 1 à 9 par DemoAnimation).

local ContextActionService = game:GetService("ContextActionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

-- Un Script RunContext Client placé dans un conteneur Starter s'exécute deux fois (original + copie) :
-- l'original s'arrête ici ; la copie, sous le joueur ou son personnage, continue.
if
	script:FindFirstAncestorOfClass("StarterPlayer")
	or script:FindFirstAncestorOfClass("StarterGui")
	or script:FindFirstAncestorOfClass("StarterPack")
then
	return
end

-- Copie conforme de VFX.Poignee (Types.luau) : require dynamique (WaitForChild), type non importable ici.
type Poignee = {
	Nom: string,
	Ancre: Attachment?,
	EstActive: (self: Poignee) -> boolean,
	Arreter: (self: Poignee, immediat: boolean?) -> (),
	Figer: (self: Poignee, fige: boolean) -> (),
	Detruire: (self: Poignee) -> (),
}

-- Chemin sans « :: ModuleScript » : luau-lsp ne résout pas un require dont l'argument est casté (type du module
-- perdu, « Unknown require » en strict), et ce cast est inutile (require est typé require(target: any)).
local moduleVFX = ReplicatedStorage:WaitForChild("Kit"):WaitForChild("VFX")
local VFX = require(moduleVFX)
local Reseau = require(moduleVFX:WaitForChild("Reseau"))

local RAFALES = { "Impact", "Explosion", "Etincelles", "Ramassage", "Soin", "Eclair" }
local ESPACEMENT_GALERIE = 12

local recentes: { Poignee } = {}
local continus: { [string]: Poignee } = {}
local fige = false
local parametres = RaycastParams.new()

-- Garde la poignée pour le gel (touche F) ; purge les effets terminés pour ne pas accumuler de poignées.
local function retenir(poignee: Poignee): Poignee
	for i = #recentes, 1, -1 do
		if not recentes[i]:EstActive() then
			table.remove(recentes, i)
		end
	end
	table.insert(recentes, poignee)
	return poignee
end

local function racinePersonnage(): BasePart?
	local personnage = Players.LocalPlayer.Character
	local racine = if personnage then personnage:FindFirstChild("HumanoidRootPart") else nil
	if racine and racine:IsA("BasePart") then
		return racine
	end
	return nil
end

-- Point du sol à `distance` studs devant le personnage, et normale de la surface touchée.
local function solDevant(distance: number): (Vector3, Vector3)
	local racine = racinePersonnage()
	local base = if racine then racine.CFrame else CFrame.new(0, 5, 0)
	local origine = (base * CFrame.new(0, 2, -distance)).Position
	local exclus: { Instance } = {}
	local personnage = Players.LocalPlayer.Character
	if personnage then
		table.insert(exclus, personnage)
	end
	parametres.ExcludeInstances = exclus
	local resultat = Workspace:Raycast(origine, Vector3.new(0, -60, 0), parametres)
	if resultat then
		return resultat.Position, resultat.Normal
	end
	return origine - Vector3.new(0, 4, 0), Vector3.yAxis
end

-- Repère fixe devant le spawn : positions reproductibles pour screen_capture.
local function origineGalerie(): CFrame
	local apparition = Workspace:FindFirstChildWhichIsA("SpawnLocation", true)
	if apparition and apparition:IsA("SpawnLocation") then
		return apparition.CFrame * CFrame.new(0, apparition.Size.Y / 2, -20)
	end
	return CFrame.new(0, 0.5, -20)
end

local function basculer(nom: string, lancer: () -> Poignee?)
	local existant = continus[nom]
	if existant and existant:EstActive() then
		existant:Arreter()
		continus[nom] = nil
		print(`[DemoVFX] {nom} arrêté`)
		return
	end
	local poignee = lancer()
	if poignee then
		continus[nom] = retenir(poignee)
		print(`[DemoVFX] {nom} lancé (même touche pour arrêter)`)
	end
end

local function galerie()
	local origine = origineGalerie()
	for i, nom in RAFALES do
		local decalage = (i - (#RAFALES + 1) / 2) * ESPACEMENT_GALERIE
		retenir(VFX.Jouer(nom, (origine * CFrame.new(decalage, 0, 0)).Position))
	end
	print(`[DemoVFX] galerie : {#RAFALES} rafales centrées sur {origine.Position}, pas de {ESPACEMENT_GALERIE} studs`)
end

local function basculerGel()
	fige = not fige
	for i = #recentes, 1, -1 do
		local poignee = recentes[i]
		if poignee:EstActive() then
			poignee:Figer(fige)
		else
			table.remove(recentes, i)
		end
	end
	-- Effets reçus du serveur (pas de poignée ici) : gel par tag.
	local total = VFX.FigerTout(fige)
	local etat = if fige then "figé" else "repris"
	print(`[DemoVFX] {etat} ({total} racines d'effet)`)
end

local function nettoyer()
	local total = VFX.NettoyerTout()
	table.clear(recentes)
	table.clear(continus)
	fige = false
	print(`[DemoVFX] {total} racines d'effet détruites`)
end

local ACTIONS: { [string]: () -> () } = {
	Impact = function()
		local position, normale = solDevant(10)
		retenir(VFX.Jouer("Impact", position, { Normale = normale }))
	end,
	Explosion = function()
		local position, normale = solDevant(18)
		retenir(VFX.Jouer("Explosion", position, { Normale = normale }))
	end,
	Etincelles = function()
		local position, normale = solDevant(8)
		retenir(VFX.Jouer("Etincelles", position, { Normale = normale }))
	end,
	Ramassage = function()
		local racine = racinePersonnage()
		retenir(VFX.Jouer("Ramassage", racine or (solDevant(6))))
	end,
	Soin = function()
		local racine = racinePersonnage()
		retenir(VFX.Jouer("Soin", racine or (solDevant(6))))
	end,
	Eclair = function()
		local position = solDevant(16)
		retenir(VFX.Jouer("Eclair", position))
	end,
	Aura = function()
		basculer("Aura", function(): Poignee?
			local racine = racinePersonnage()
			return VFX.Jouer("Aura", racine or (solDevant(6)))
		end)
	end,
	Fumee = function()
		basculer("Fumee", function(): Poignee?
			return VFX.Jouer("Fumee", (solDevant(8)))
		end)
	end,
	Trainee = function()
		basculer("Trainee", function(): Poignee?
			local racine = racinePersonnage()
			if racine == nil then
				warn("[DemoVFX] Trainee : personnage requis")
				return nil
			end
			return VFX.Jouer("Trainee", racine)
		end)
	end,
	Rayon = function()
		basculer("Rayon", function(): Poignee?
			local racine = racinePersonnage()
			if racine == nil then
				warn("[DemoVFX] Rayon : personnage requis")
				return nil
			end
			return VFX.Jouer("Rayon", racine, { Vers = (solDevant(20)) })
		end)
	end,
	Galerie = galerie,
	Figer = basculerGel,
	Nettoyer = nettoyer,
}

local TOUCHES: { { touche: Enum.KeyCode, action: string } } = {
	{ touche = Enum.KeyCode.Z, action = "Impact" },
	{ touche = Enum.KeyCode.X, action = "Explosion" },
	{ touche = Enum.KeyCode.C, action = "Etincelles" },
	{ touche = Enum.KeyCode.V, action = "Ramassage" },
	{ touche = Enum.KeyCode.T, action = "Soin" },
	{ touche = Enum.KeyCode.N, action = "Eclair" },
	{ touche = Enum.KeyCode.H, action = "Aura" },
	{ touche = Enum.KeyCode.J, action = "Fumee" },
	{ touche = Enum.KeyCode.K, action = "Trainee" },
	{ touche = Enum.KeyCode.L, action = "Rayon" },
	{ touche = Enum.KeyCode.G, action = "Galerie" },
	{ touche = Enum.KeyCode.F, action = "Figer" },
	{ touche = Enum.KeyCode.M, action = "Nettoyer" },
}

for _, liaison in TOUCHES do
	local action = ACTIONS[liaison.action]
	local nomAction = liaison.action
	ContextActionService:BindAction(
		`DemoVFX_{nomAction}`,
		function(_nom: string, etat: Enum.UserInputState, _entree: InputObject): Enum.ContextActionResult
			if etat == Enum.UserInputState.Begin then
				-- Fonction anonyme : pcall(action) n'aurait qu'une valeur pour le vérificateur (action : () -> ()).
				local ok, erreur = pcall(function()
					action()
				end)
				if not ok then
					warn(`[DemoVFX] {nomAction} : {erreur}`)
				end
			end
			return Enum.ContextActionResult.Pass
		end,
		false,
		liaison.touche
	)
end

-- Effets diffusés par le serveur (DemoVFX.server.luau ou le jeu).
Reseau.Ecouter()

print(
	"[DemoVFX] prêt. Z Impact, X Explosion, C Etincelles, V Ramassage, T Soin, N Eclair, "
		.. "H Aura, J Fumee, K Trainee, L Rayon, G galerie, F figer, M nettoyer"
)
