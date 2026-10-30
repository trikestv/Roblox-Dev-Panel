--!strict
-- Création générique d'instances : propriétés + enfants, Parent posé en dernier (bonne pratique de perf).
--
--   local cadre = UI.Creer("Frame", { Name = "Carte", BackgroundTransparency = 1 }, {
--   	UI.Creer("UICorner", { CornerRadius = UI.Theme.Actuel().Rayons.Moyen }),
--   }) :: Frame
--   local barre = UI.Appliquer(Instance.new("Frame"), { Size = UDim2.fromScale(1, 0.1), Parent = cadre }) -- Frame
--
-- Luau ne relie pas une chaîne de classe à son type : UI.Creer renvoie Instance (caster avec ::), UI.Appliquer
-- garde le type de l'instance reçue. Une propriété inconnue lève l'erreur Roblox habituelle (« not a valid member »).

export type Proprietes = { [string]: any }

local Creer = {}

local function appliquer(instance: Instance, proprietes: Proprietes?, enfants: { Instance }?)
	local parent: Instance? = nil
	if proprietes then
		local cible: any = instance
		for cle, valeur in proprietes do
			if cle == "Parent" then
				parent = valeur
			else
				cible[cle] = valeur
			end
		end
	end
	if enfants then
		for _, enfant in enfants do
			enfant.Parent = instance
		end
	end
	if parent ~= nil then
		instance.Parent = parent
	end
end

-- Nouvelle instance de `classe`, propriétés appliquées, enfants parentés, Parent en dernier.
function Creer.Nouveau(classe: string, proprietes: Proprietes?, enfants: { Instance }?): Instance
	-- Instance.new est typé par surcharges sur des noms de classe littéraux : un string quelconque n'en satisfait
	-- aucune en --!strict, d'où le cast (la classe est vérifiée à l'exécution par Instance.new).
	local instance: Instance = Instance.new(classe :: any)
	appliquer(instance, proprietes, enfants)
	return instance
end

-- Même chose sur une instance existante ; renvoie l'instance avec son type d'origine.
function Creer.Appliquer<T>(instance: T, proprietes: Proprietes?, enfants: { Instance }?): T
	if typeof(instance) ~= "Instance" then
		error("[UI.Appliquer] Instance attendue", 2)
	end
	appliquer(instance :: any, proprietes, enfants)
	return instance
end

return Creer
