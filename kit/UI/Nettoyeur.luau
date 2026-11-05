--!strict
-- Ramasse ce qu'un composant crée (connexions, instances, tweens, threads, fonctions, poignées du kit) ;
-- Nettoyer() libère tout dans l'ordre inverse d'ajout. Une erreur de libération est signalée, pas propagée.

export type Nettoyeur = {
	Ajouter: <T>(objet: T) -> T,
	Connecter: (signal: RBXScriptSignal, rappel: (...any) -> ()) -> RBXScriptConnection,
	Nettoyer: () -> (),
}

local Nettoyeur = {}

local function liberer(objet: any)
	local genre = typeof(objet)
	if genre == "RBXScriptConnection" then
		objet:Disconnect()
	elseif genre == "Instance" then
		if objet:IsA("TweenBase") then
			objet:Cancel()
		end
		objet:Destroy()
	elseif genre == "function" then
		objet()
	elseif genre == "thread" then
		-- task.cancel lève une erreur sur le thread en cours d'exécution : seul un thread en attente est annulé.
		if coroutine.status(objet) == "suspended" then
			task.cancel(objet)
		end
	elseif genre == "table" and type(objet.Detruire) == "function" then
		objet.Detruire()
	end
end

function Nettoyeur.new(): Nettoyeur
	local taches: { any } = {}

	local function ajouter<T>(objet: T): T
		table.insert(taches, objet)
		return objet
	end

	local function connecter(signal: RBXScriptSignal, rappel: (...any) -> ()): RBXScriptConnection
		local connexion = signal:Connect(rappel)
		table.insert(taches, connexion)
		return connexion
	end

	local function nettoyer()
		while #taches > 0 do
			local objet = table.remove(taches)
			-- Fonction anonyme : pcall(liberer, objet) n'aurait qu'une valeur pour le vérificateur (aucun retour).
			local ok, erreur = pcall(function()
				liberer(objet)
			end)
			if not ok then
				warn(`[UI] nettoyage : {erreur}`)
			end
		end
	end

	return {
		Ajouter = ajouter,
		Connecter = connecter,
		Nettoyer = nettoyer,
	}
end

return Nettoyeur
