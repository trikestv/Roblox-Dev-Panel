--!strict
-- coquille : Main.local et toute la chaîne client sous Lune, branchés sur le vrai serveur de FauxMonde (ARCHITECTURE §8.1).
-- Parts, Models et Folders sont ceux de @lune/roblox : un nom de classe, de propriété ou d'enum faux y lève une erreur.
-- Remotes, BulkMoveTo, attributs répliqués et kit UI restent simulés : seul un playtest prouve ces API et ce qui s'affiche.
local fs = require("@lune/fs")
local luau = require("@lune/luau")
local roblox: any = require("@lune/roblox")

local Chemin = require("@game/ReplicatedStorage/Noyau/Chemin")
local Config = require("@game/ReplicatedStorage/Config")
local Protocole = require("@game/ReplicatedStorage/Protocole")
local Stats = require("@game/ReplicatedStorage/Noyau/Stats")
local Types = require("@game/ReplicatedStorage/Noyau/Types")

local Aide = require("../Aide")
local Outils = require("../noyau/Outils")
local creerMonde = require("../serveur/FauxMonde")

local t = Aide.test("coquille client")

local RACINE = Aide.racine()
local IMAGE = 1 / 60
local PARC_MIN_Y = 5000
local MARGE_COUDE = 3 -- studs : le regard se lit sur le segment d'avant, et le client diffère du serveur d'un stud au plus
local ECHANTILLON = 6 -- images entre deux contrôles de modèles : chaque propriété lue sous @lune/roblox coûte cher
local PARTIE = "@game/ServerScriptService/Systemes/Partie"
local ATTENTE_S = 30

-- require et fs.readFile cèdent à l'ordonnanceur de Lune : dans un fil repris à la main, ils ne reviendraient jamais.
-- Ce que le client lit de pur et ses sources sont donc chargés ici, sur le fil principal.
local decksRecus: { { { string } } } = {} -- ce que le client passe à Stats.resoudre : ses index de réseau en dépendent
local StatsClient: any = table.clone(Stats)
function StatsClient.resoudre(cfg: any, sousMap: string, decks: { { string } }): any
	table.insert(decksRecus, decks)
	return Stats.resoudre(cfg, sousMap, decks)
end

local PURS: { [string]: any } = {
	["@game/ReplicatedStorage/Noyau/Chemin"] = Chemin,
	["@game/ReplicatedStorage/Noyau/Mouvement"] = require("@game/ReplicatedStorage/Noyau/Mouvement"),
	["@game/ReplicatedStorage/Noyau/Stats"] = StatsClient,
	["@game/ReplicatedStorage/Noyau/Types"] = Types,
	["@game/ReplicatedStorage/Protocole"] = Protocole,
}

local SOURCES: { [string]: string } = {}

local function lireSources(dossier: string)
	for _, nom in fs.readDir(dossier) do
		local chemin = `{dossier}/{nom}`
		if fs.isDir(chemin) then
			lireSources(chemin)
		else
			SOURCES[chemin] = fs.readFile(chemin)
		end
	end
end

lireSources(`{RACINE}/ReplicatedStorage/Client`)
lireSources(`{RACINE}/StarterPlayerScripts`)

-- ── Options du kit UI : luau-lsp ne les contrôle pas, le kit restant en require(script...) ────────────────────────────────────

local TYPES_KIT = fs.readFile(`{RACINE}/ReplicatedStorage/Kit/UI/Types.luau`)

local function champsKit(nomType: string): { [string]: boolean }
	local debut = string.find(TYPES_KIT, "export type " .. nomType .. " = {\n", 1, true)
	assert(debut, `type {nomType} absent du kit`)
	local fin = string.find(TYPES_KIT, "\n}\n", debut, true)
	local champs: { [string]: boolean } = {}
	for nom in string.gmatch(string.sub(TYPES_KIT, debut, fin), "\n\t(%w+):") do
		champs[nom] = true
	end
	return champs
end

local function controlerOptions(nomType: string, options: { [string]: any })
	local champs = champsKit(nomType)
	for cle in options do
		t.verifier(champs[cle] == true, `option {cle} inconnue de {nomType}`)
	end
end

-- ── Faux moteur client ───────────────────────────────────────────────────────────────────────────────────────────────────────

local function signal(): any
	local connexions: { any } = {}
	local s: any = { connexions = connexions }
	function s.Connect(_, f: any)
		table.insert(connexions, f)
	end
	function s.feu(...)
		for _, f in table.clone(connexions) do
			f(...)
		end
	end
	return s
end

-- Les Instance sont des userdata : le client se retrouve par un attribut, pas par une clé de table.
local clients: { [number]: any } = {}

roblox.implementMethod("Workspace", "BulkMoveTo", function(self: any, parts: { any }, cadres: { any }, mode: any)
	clients[self:GetAttribute("Client")].bulk(parts, cadres, mode)
end)
roblox.implementMethod("Workspace", "GetServerTimeNow", function(self: any): number
	return clients[self:GetAttribute("Client")].tempsServeur()
end)
roblox.implementMethod("Workspace", "GetAttributeChangedSignal", function(self: any, nom: string): any
	return clients[self:GetAttribute("Client")].signalAttribut(self, nom)
end)
roblox.implementMethod("Model", "PivotTo", function(self: any, cadre: any)
	local racine = self.PrimaryPart
	local depart = racine.CFrame
	for _, objet in self:GetDescendants() do
		if objet:IsA("BasePart") then
			objet.CFrame = cadre * depart:ToObjectSpace(objet.CFrame)
		end
	end
end)

type OptionsClient = { charge: boolean?, latence: number? }

local function creerClient(m: any, joueur: any, options: OptionsClient?): any
	local reglage: OptionsClient = options or {}
	local latence = reglage.latence or 0.05
	local modele = roblox.Instance.new("DataModel")
	local espace = modele:GetService("Workspace")
	local id = #clients + 1
	espace:SetAttribute("Client", id)

	local c: any = {
		id = id,
		espace = espace,
		erreurs = {},
		alertes = {},
		sorties = {},
		reveil = 0,
		charge = reglage.charge ~= false,
		creations = 0,
		bulks = 0,
		partsMax = 0,
		perdus = 0,
		textes = {},
		barre = nil,
		ecranOuvert = false,
		ecranFerme = false,
		envoyes = {},
	}
	clients[id] = c

	local heartbeat = signal()
	local vues: { [any]: any } = {}
	local file: { { t: number, objet: any, valeur: any } } = {}
	local lus: { [string]: number } = { Partie = 0, PartieRapide = 0 }

	local function attendre(duree: number)
		c.reveil = m.temps + duree
		coroutine.yield()
	end

	local function enfantDe(objet: any, nom: string): any
		for _, instance in m.instances do
			if instance.Parent == objet and instance.Name == nom then
				return instance
			end
		end
		return nil
	end

	local function vue(objet: any): any
		if vues[objet] then
			return vues[objet]
		end
		local v: any = { Name = objet.Name, OnClientEvent = signal() }
		vues[objet] = v
		function v.WaitForChild(_, nom: string, delai: number?): any
			local limite = m.temps + (delai or math.huge)
			while true do
				local enfant = enfantDe(objet, nom)
				if enfant then
					return vue(enfant)
				elseif m.temps >= limite then
					return nil
				end
				attendre(0)
			end
		end
		function v.GetAttribute(_, nom: string): any
			return objet.attributs[nom]
		end
		function v.GetDescendants(_): { any }
			return objet.descendants or {}
		end
		function v.FireServer(_, ...: any)
			table.insert(c.envoyes, (...))
			objet.OnServerEvent.feu(joueur, ...)
		end
		return v
	end

	function c.tempsServeur(): number
		return 1000 + m.temps
	end

	function c.bulk(parts: { any }, cadres: { any }, mode: any)
		c.bulks += 1
		c.partsMax = math.max(c.partsMax, #parts)
		t.verifier(#parts == #cadres and #parts > 0, `BulkMoveTo : {#parts} parts, {#cadres} cadres`)
		t.verifier(mode == roblox.Enum.BulkMoveMode.FireCFrameChanged, "BulkMoveTo : mode")
		for i, part in parts do
			part.CFrame = cadres[i]
		end
	end

	function c.signalAttribut(objet: any, nom: string): any
		return {
			Wait = function()
				local avant = objet:GetAttribute(nom)
				while objet:GetAttribute(nom) == avant do
					attendre(0)
				end
			end,
		}
	end

	-- Kit UI remplacé : chaque option passe par la liste des champs de Kit/UI/Types.luau.
	local function uiFactice(): any
		local ui: any = {}
		function ui.Ecran(o: any): any
			controlerOptions("OptionsEcran", o)
			c.ecranOuvert = true
			return {
				Instance = {},
				Detruire = function()
					c.ecranFerme = true
				end,
			}
		end
		function ui.Creer(classe: string, _proprietes: any): any
			t.verifier(classe == "Frame", `classe du fond : {classe}`)
			return {}
		end
		function ui.Panneau(o: any): any
			controlerOptions("OptionsPanneau", o)
			return { Contenu = {} }
		end
		function ui.Texte(o: any): any
			controlerOptions("OptionsTexte", o)
			c.textes[o.Nom] = o.Texte
			return {
				DefinirTexte = function(texte: string)
					c.textes[o.Nom] = texte
				end,
			}
		end
		function ui.BarreProgression(o: any): any
			controlerOptions("OptionsBarre", o)
			return {
				DefinirValeur = function(valeur: number, max: number)
					c.barre = { valeur, max }
				end,
			}
		end
		ui.Theme = {
			Actuel = function(): any
				return { Couleurs = { Fond = roblox.Color3.new(0, 0, 0) } }
			end,
		}
		return ui
	end

	local jeu: any = { Loaded = {} }
	function jeu.IsLoaded(): boolean
		return c.charge
	end
	function jeu.Loaded.Wait()
		while not c.charge do
			attendre(0)
		end
	end
	function jeu.GetService(_, nom: string): any
		if nom == "ReplicatedStorage" then
			return vue(m.services.ReplicatedStorage)
		elseif nom == "RunService" then
			return { Heartbeat = heartbeat }
		end
		error(`service inattendu côté client : {nom}`)
	end

	local env: { [string]: any } = {
		game = jeu,
		workspace = espace,
		Instance = {
			new = function(classe: string): any
				c.creations += 1
				return roblox.Instance.new(classe)
			end,
		},
		CFrame = roblox.CFrame,
		Vector3 = roblox.Vector3,
		Vector2 = roblox.Vector2,
		UDim2 = roblox.UDim2,
		Color3 = roblox.Color3,
		Enum = roblox.Enum,
		task = { wait = attendre },
		os = {
			clock = function(): number
				return m.temps
			end,
		},
		warn = function(message: any)
			table.insert(c.alertes, tostring(message))
		end,
		print = function(message: any)
			table.insert(c.sorties, tostring(message))
		end,
	}

	local cache: { [string]: any } = {}
	local charger: (chemin: string) -> any

	local function executer(fichier: string): any
		local environnement = table.clone(env)
		environnement.require = charger
		local source = assert(SOURCES[fichier], `source absente : {fichier}`)
		return luau.load(source, { debugName = fichier, environment = environnement })()
	end

	charger = function(chemin: string): any
		if cache[chemin] == nil then
			if chemin == "@game/ReplicatedStorage/Kit/UI" then
				cache[chemin] = uiFactice()
			elseif chemin == "@game/ReplicatedStorage/Config" then
				cache[chemin] = m.config
			elseif string.sub(chemin, 1, 30) == "@game/ReplicatedStorage/Client" then
				cache[chemin] = executer(`{RACINE}/{string.sub(chemin, 7)}.luau`)
			else
				cache[chemin] = assert(PURS[chemin], `module inattendu côté client : {chemin}`)
			end
		end
		return cache[chemin]
	end

	local function reprendre(fil: thread, ...: any)
		local ok, erreur = coroutine.resume(fil, ...)
		if not ok then
			table.insert(c.erreurs, `{erreur}\n{debug.traceback(fil)}`)
		end
	end

	function c.demarrer()
		c.fil = coroutine.create(function()
			executer(`{RACINE}/StarterPlayerScripts/Main.local.luau`)
		end)
		reprendre(c.fil)
	end

	local function relever()
		for nom in lus do
			local objet = m.instance(nom)
			if objet then
				for i = lus[nom] + 1, #objet.envois do
					local envoi = objet.envois[i]
					if envoi.joueur == joueur then
						table.insert(file, { t = m.temps + latence, objet = objet, valeur = envoi.valeur })
					end
				end
				lus[nom] = #objet.envois
			end
		end
	end

	-- Une image du client : réplication, paquets, fil de Main, boucle d'image.
	function c.image(dt: number)
		local mode = m.espace.attributs.Mode
		if espace:GetAttribute("Mode") ~= mode then
			espace:SetAttribute("Mode", mode)
		end
		relever()
		while file[1] and file[1].t <= m.temps do
			local paquet = table.remove(file, 1) :: any
			local evenement = vue(paquet.objet).OnClientEvent
			if #evenement.connexions == 0 then
				c.perdus += 1
			end
			evenement.feu(paquet.valeur)
		end
		if coroutine.status(c.fil) == "suspended" and m.temps >= c.reveil then
			reprendre(c.fil)
		end
		heartbeat.feu(dt)
	end

	function c.rendu(nom: string): any
		local dossier = espace:FindFirstChild("RenduPartie")
		return dossier and dossier:FindFirstChild(nom)
	end

	-- Les modèles sortis du parc, c'est-à-dire montrés à l'écran.
	function c.actifs(): { any }
		local liste: { any } = {}
		local dossier = c.rendu("Ennemis")
		if dossier then
			for _, modeleEnnemi in dossier:GetChildren() do
				if modeleEnnemi.PrimaryPart.CFrame.Y < PARC_MIN_Y then
					table.insert(liste, modeleEnnemi)
				end
			end
		end
		return liste
	end

	return c
end

local function tourner(m: any, liste: { any }, images: number)
	for _ = 1, images do
		m.images(1)
		for _, c in liste do
			c.image(IMAGE)
		end
	end
end

local function configPartie(modifier: ((any) -> ())?): any
	return Outils.config(function(c)
		c.Debug.mode = "partie"
		if modifier then
			modifier(c)
		end
	end)
end

local function sansErreur(c: any, nom: string)
	t.verifier(#c.erreurs == 0, `{nom} : {c.erreurs[1]}`)
	t.verifier(c.perdus == 0, `{nom} : {c.perdus} paquets reçus sans handler`)
end

-- Chaque ennemi du serveur a son modèle, à sa place, droit et dans le sens du chemin. Renvoie les plus grands écarts : position
-- en XZ, en studs, puis regard, loin des coudes seulement : le client peut être de l'autre côté d'un coude que le serveur.
local function ecartModeles(c: any, etat: Types.Etat): (number, number)
	local chemin = etat.cfg.chemin
	local actifs = c.actifs()
	local pire, pireRegard = 0, 0
	for _, e in etat.ennemis do
		local x, _, z = Chemin.pose(chemin, e.s)
		local proche, cadre = math.huge, nil
		for _, modele in actifs do
			local candidat = modele.PrimaryPart.CFrame
			local dx, dz = candidat.X - x, candidat.Z - z
			local distance = math.sqrt(dx * dx + dz * dz)
			if distance < proche then
				proche, cadre = distance, candidat
			end
		end
		pire = math.max(pire, proche)

		local ax, _, az = Chemin.pose(chemin, e.s - MARGE_COUDE)
		local bx, _, bz = Chemin.pose(chemin, e.s + MARGE_COUDE)
		local ux, uz = bx - ax, bz - az
		local longueur = math.sqrt(ux * ux + uz * uz)
		if cadre and math.abs(longueur - 2 * MARGE_COUDE) < 1e-6 then
			local regard = cadre.LookVector
			pireRegard = math.max(pireRegard, math.abs(regard.X - ux / longueur), math.abs(regard.Z - uz / longueur))
			pireRegard = math.max(pireRegard, math.abs(regard.Y), math.abs(cadre.UpVector.Y - 1))
		end
	end
	return pire, pireRegard
end

-- ── Une partie sans tour, de l'écran de chargement aux fuites ────────────────────────────────────────────────────────────────

do
	local m = creerMonde({ config = configPartie() })
	local a = m.joueur(1)
	table.insert(m.liste, a)
	m.demarrer()
	local c = creerClient(m, a)
	c.demarrer()
	tourner(m, { c }, 1) -- l'attribut Mode arrive avec cette image
	t.verifier(c.ecranOuvert and not c.ecranFerme, "écran de chargement : ouvert dès le départ")
	t.verifier(c.textes.Message ~= nil, "écran de chargement : sans message")
	tourner(m, { c }, 60)
	sansErreur(c, "démarrage")
	t.verifier(c.ecranFerme, "écran de chargement resté ouvert après le snapshot")
	t.verifier(c.envoyes[1] == "Arrivee" and #c.envoyes == 1, "Arrivee envoyée une fois, seule")
	t.verifier(table.find(c.sorties, "[OrbitAbyssTD] client prêt : partie") ~= nil, "Main.local n'a pas fini")

	local etat = m.module(PARTIE).Etat()
	t.verifier(etat ~= nil, "aucune partie lancée par Arrivee")
	t.verifier(m.debug("etat").bilans.diffusion.arrives == 1, "joueur non arrivé")
	t.verifier(
		Aide.egaux(decksRecus[#decksRecus], { Config.Debug.deck }),
		"decks du snapshot non passés à Stats.resoudre"
	)

	-- Le chemin, pour le voir en playtest.
	local chemin = c.rendu("Chemin")
	t.verifier(chemin ~= nil and #chemin:GetChildren() == 9, "7 segments, entrée et sortie")
	local segment = chemin:FindFirstChild("Segment1")
	local largeur = Config.SousMaps[Outils.STATION].chemin.largeur
	t.verifier(segment.Size.X == largeur and segment.Size.Z == 64 + largeur, "segment 1 : taille")
	t.verifier(segment.CFrame.X == 44 and segment.CFrame.Z == 8, "segment 1 : milieu du segment")
	t.verifier(math.abs(segment.CFrame.LookVector.X - 1) < 1e-5, "segment 1 : orienté le long du chemin")
	t.verifier(
		segment.CFrame.Y > 0 and segment.CanCollide == false and segment.CanQuery == false,
		"segment 1 : sans gêne"
	)
	for _, part in chemin:GetChildren() do
		t.verifier(part.Anchored, `{part.Name} : non ancré, il tomberait`)
		t.verifier(not part.CanCollide and not part.CanTouch and not part.CanQuery, `{part.Name} : gêne l'avatar`)
	end
	local sortie = chemin:FindFirstChild("Sortie")
	t.verifier(sortie.CFrame.X == 12 and sortie.CFrame.Z == 68, "balise de sortie")

	-- Le pool : précréé, ancré, sans collision ni requête, parqué. Rien à l'écran avant la vague.
	local dossier = c.rendu("Ennemis")
	local precrees = #dossier:GetChildren()
	t.verifier(precrees == 26 + 26 + 1 + 1, `{precrees} modèles précréés`)
	for _, modele in dossier:GetChildren() do
		local corps = modele.PrimaryPart
		t.verifier(
			corps.Anchored and not corps.CanCollide and not corps.CanTouch and not corps.CanQuery,
			"pool : drapeaux"
		)
		t.verifier(corps.CFrame.Y >= PARC_MIN_Y, "pool : hors du parc avant la vague")
	end
	t.verifier(#c.actifs() == 0, "un ennemi à l'écran avant la vague")

	-- La partie : chaque ennemi du serveur à sa place, sans une instance créée.
	local creations = c.creations
	local vusMax, pire, pireRegard, comptes, imagesCalmes = 0, 0, 0, 0, 0
	local vivantsAvant = -1
	m.intention(a, "Pret", 50)
	while etat.phase ~= "finie" do
		tourner(m, { c }, 1)
		local vivants = #etat.ennemis
		imagesCalmes = if vivants == vivantsAvant then imagesCalmes + 1 else 0
		vivantsAvant = vivants
		-- Le temps qu'un SPAWN ou une MORT arrive : un lot, plus la latence.
		if imagesCalmes >= 15 and imagesCalmes % ECHANTILLON == 0 then
			local actifs = #c.actifs()
			t.verifier(actifs == vivants, `{actifs} modèles à l'écran, {vivants} ennemis au serveur`)
			comptes += 1
			local ecart, regard = ecartModeles(c, etat)
			pire, pireRegard = math.max(pire, ecart), math.max(pireRegard, regard)
			vusMax = math.max(vusMax, actifs)
		end
	end
	sansErreur(c, "partie")
	t.verifier(comptes > 200 and vusMax >= 6, `{comptes} comptes, {vusMax} modèles au plus`)
	t.verifier(pire < 1.5, `modèle à {pire} studs de son ennemi`)
	t.verifier(pireRegard < 1e-3, `modèle penché ou à contresens, écart {pireRegard}`)
	t.verifier(c.creations == creations, `{c.creations - creations} instances créées en partie`)
	t.verifier(#dossier:GetChildren() == precrees, "pool grossi : 26 corps suffisent à la vague 6")
	t.verifier(c.bulks > 1000, `{c.bulks} BulkMoveTo`)
	t.verifier(c.partsMax <= 2 * vusMax, `lot de {c.partsMax} parts pour {vusMax} modèles : il doit se vider`)

	-- Les ennemis morts à la fin ne restent pas à l'écran.
	tourner(m, { c }, 30)
	t.verifier(#c.actifs() == #etat.ennemis, "fin : modèles à l'écran")
	sansErreur(c, "fin")
end

-- ── Partie complète : couleurs, mini-boss, boss, invoqués, réserve à sec, arrivant tardif ────────────────────────────────────

do
	local m = creerMonde({
		config = configPartie(function(cfg)
			cfg.Economie.viesDepart = 60000
		end),
	})
	local a, b = m.joueur(1), m.joueur(2)
	table.insert(m.liste, a)
	m.demarrer()
	local c = creerClient(m, a)
	c.demarrer()
	tourner(m, { c }, 30)
	local etat = m.module(PARTIE).Etat()
	m.intention(a, "Pret", 50)

	local cfg = etat.cfg
	local boss, mini, comete, meteorite = false, false, false, false
	local tardif: any = nil
	while etat.phase ~= "finie" do
		tourner(m, if tardif then { c, tardif } else { c }, ECHANTILLON)
		for _, e in etat.ennemis do
			if e.genre == "boss" then
				e.pv -= e.pvMax * 0.002 * ECHANTILLON
			end
		end
		if tardif == nil and etat.vague == 2 then
			-- Spectateur : il voit la même partie, à partir de son snapshot.
			m.entrer(b)
			tardif = creerClient(m, b)
			tardif.demarrer()
		end
		for _, modele in c.actifs() do
			local corps = modele.PrimaryPart
			if corps.Shape == roblox.Enum.PartType.Block then
				boss = true
				t.verifier(corps.Color == roblox.Color3.fromHex(cfg.boss.couleur), "boss rouge")
			elseif corps.Size.X > 3.5 then
				mini = true
				t.verifier(corps.Color == roblox.Color3.fromHex(Config.Regles.miniBoss.teinte), "mini-boss teinté")
			elseif corps.Color == roblox.Color3.fromHex(Config.Regles.couleurMobDefaut) then
				meteorite = true
			else
				comete = true
				t.verifier(corps.Color == roblox.Color3.fromHex(Config.Traits.rapide.couleur), "Comète jaune")
			end
		end
	end
	sansErreur(c, "partie complète")
	sansErreur(tardif, "partie complète, arrivant tardif")
	t.verifier(boss and mini and comete and meteorite, "partie complète : un visuel jamais montré")
	t.verifier(etat.resultat.victoire, "partie complète : victoire attendue")
	tourner(m, { c, tardif }, 30)
	t.verifier(#c.actifs() == #etat.ennemis, "partie complète : modèles à la fin")
	t.verifier(#tardif.actifs() == #etat.ennemis, "partie complète : modèles de l'arrivant tardif")
	t.verifier(#c.rendu("Ennemis"):GetChildren() >= 54, "pool rendu")
end

-- Modèle à deux parts, Sentinelle : la coque suit le corps, à l'écran comme au retour au parc.
do
	local m = creerMonde({
		config = configPartie(function(cfg)
			-- Vague spéciale : G5 refuse un trait dans les tranches du tutoriel.
			cfg.SousMaps[Outils.STATION].vagues.speciales = {
				{ vague = 1, corps = { { mob = "mob_space_sentinelle", n = 7 } } },
			}
		end),
	})
	local a = m.joueur(1)
	table.insert(m.liste, a)
	m.demarrer()
	local c = creerClient(m, a)
	c.demarrer()
	tourner(m, { c }, 30)
	local etat = m.module(PARTIE).Etat()
	t.verifier(etat ~= nil, "contour : aucune partie")
	m.intention(a, "Pret", 50)
	while #etat.ennemis < 3 do
		tourner(m, { c }, ECHANTILLON)
	end
	tourner(m, { c }, 15) -- un lot, plus la latence
	local suivi = c.actifs()[1]
	local altitude = suivi.PrimaryPart.CFrame.Y
	tourner(m, { c }, 15)
	t.verifier(math.abs(suivi.PrimaryPart.CFrame.Y - altitude) > 1e-3, "flottement figé dans le temps")
	local vus = 0
	for _, modele in c.actifs() do
		local corps, coque = modele.PrimaryPart, modele:FindFirstChild("_Contour")
		t.verifier(coque ~= nil, "contour : modèle sans coque")
		if coque then
			vus += 1
			local dedans, dehors = corps.CFrame, coque.CFrame -- .Position fait paniquer @lune/roblox 0.11.1 ici
			local ecart = math.abs(dedans.X - dehors.X) + math.abs(dedans.Y - dehors.Y) + math.abs(dedans.Z - dehors.Z)
			t.verifier(ecart < 1e-3, `contour : coque à {ecart} studs du corps`)
		end
	end
	t.verifier(vus >= 3, `contour : {vus} modèles vus`)

	-- Ils meurent : chaque part de leur modèle retourne au parc, la coque comme le corps.
	for _, e in etat.ennemis do
		e.pv = 0
	end
	tourner(m, { c }, 30)
	sansErreur(c, "contour")
	t.verifier(#c.actifs() == #etat.ennemis, "contour : modèle resté à l'écran")
	for _, modele in c.rendu("Ennemis"):GetChildren() do
		local coque = modele:FindFirstChild("_Contour")
		if coque and modele.PrimaryPart.CFrame.Y >= PARC_MIN_Y then
			t.verifier(coque.CFrame.Y >= PARC_MIN_Y, "contour : coque restée sur la carte")
		end
	end
end

-- Serveur figé : le client a glissé trop loin, RESYNC le ramène jusqu'à l'écran. Sans le remote non fiable, il resterait en avance.
do
	local m = creerMonde({ config = configPartie() })
	local a = m.joueur(1)
	table.insert(m.liste, a)
	m.demarrer()
	local c = creerClient(m, a)
	c.demarrer()
	tourner(m, { c }, 30)
	local etat = m.module(PARTIE).Etat()
	m.intention(a, "Pret", 50)
	tourner(m, { c }, 360)
	t.verifier(#etat.ennemis >= 2, "serveur figé : pas assez d'ennemis")
	t.verifier((ecartModeles(c, etat)) < 1.5, "serveur figé : écart avant le gel")
	for _ = 1, 60 do
		m.temps += IMAGE
		c.image(IMAGE)
	end
	local fige = ecartModeles(c, etat)
	t.verifier(fige > 4, `serveur figé : {fige} studs d'avance seulement`)
	m.services.RunService.Heartbeat.feu(1)
	tourner(m, { c }, 120)
	local apres = ecartModeles(c, etat)
	t.verifier(apres < 1.5, `serveur figé : encore {apres} studs d'écart après RESYNC`)
	sansErreur(c, "serveur figé")

	-- Un mob hors des besoins de la sous-map : son modèle naît à la volée, jamais une erreur dans la boucle d'image.
	local precrees = #c.rendu("Ennemis"):GetChildren()
	local index = table.find(etat.cfg.indexMobs, "mob_space_chasseur") :: number
	local message: Types.MessageFiable =
		{ op = "SPAWN", id = 60000, mobIndex = index, miniBoss = false, decalagePas = 0 }
	table.insert(m.instance("Partie").envois, { joueur = a, valeur = Protocole.encoderLot(etat.n, { message }) })
	tourner(m, { c }, 15)
	sansErreur(c, "mob hors des besoins")
	t.verifier(#c.rendu("Ennemis"):GetChildren() == precrees + 1, "mob hors des besoins : modèle absent")
end

-- Réserve à sec : au minuteur, les vagues se chevauchent au-delà de ce que besoins() prévoit. Un exemplaire de plus, jamais un
-- ennemi invisible.
do
	local m = creerMonde({
		config = configPartie(function(cfg)
			cfg.SousMaps[Outils.STATION].vagues.loi.declenchement = { type = "minuteur", intervalleS = 2 }
			cfg.Regles.corpsParVague = 0
		end),
	})
	local a = m.joueur(1)
	table.insert(m.liste, a)
	m.demarrer()
	local c = creerClient(m, a)
	c.demarrer()
	tourner(m, { c }, 30)
	local etat = m.module(PARTIE).Etat()
	local precrees = #c.rendu("Ennemis"):GetChildren()
	t.verifier(precrees == 6 + 6 + 1 + 1, `réserve : {precrees} modèles précréés`)
	m.intention(a, "Pret", 50)
	tourner(m, { c }, 60 * 30)
	sansErreur(c, "réserve à sec")
	t.verifier(#etat.ennemis > precrees, `réserve : {#etat.ennemis} ennemis, sans dépasser le pool`)
	t.verifier(#c.rendu("Ennemis"):GetChildren() > precrees, "réserve : aucun exemplaire ajouté")
	local actifs = #c.actifs()
	t.verifier(math.abs(actifs - #etat.ennemis) <= 2, `réserve : {actifs} modèles, {#etat.ennemis} ennemis`)
end

-- ── Modes et ordre de démarrage ──────────────────────────────────────────────────────────────────────────────────────────────

-- Hub : Main.local ne lance rien de partie, ModeHub vient à l'étape 8b.
do
	local m = creerMonde({
		config = Outils.config(function(cfg)
			cfg.Debug.mode = "hub"
		end),
	})
	local a = m.joueur(1)
	table.insert(m.liste, a)
	m.demarrer()
	local c = creerClient(m, a)
	c.demarrer()
	tourner(m, { c }, 10)
	sansErreur(c, "hub")
	t.verifier(table.find(c.sorties, "[OrbitAbyssTD] client prêt : hub") ~= nil, "hub : Main.local n'a pas fini")
	t.verifier(not c.ecranOuvert and c.rendu("Ennemis") == nil and #c.envoyes == 0, "hub : la partie s'est lancée")
end

-- Le client attend le chargement, puis l'attribut Mode : il peut démarrer avant que le serveur l'ait publié.
do
	local m = creerMonde({ config = configPartie() })
	local a = m.joueur(1)
	table.insert(m.liste, a)
	local c = creerClient(m, a, { charge = false })
	c.demarrer()
	tourner(m, { c }, 20)
	t.verifier(not c.ecranOuvert, "client parti avant le chargement")
	c.charge = true
	tourner(m, { c }, 20)
	t.verifier(not c.ecranOuvert, "client parti sans l'attribut Mode")
	m.demarrer()
	tourner(m, { c }, 60)
	sansErreur(c, "démarrage tardif du serveur")
	t.verifier(c.ecranFerme and m.module(PARTIE).Etat() ~= nil, "partie après la publication de Mode")
end

-- Chargement plus lent que le serveur : Mode est déjà publié, le client attend quand même game.Loaded.
do
	local m = creerMonde({ config = configPartie() })
	local a = m.joueur(1)
	table.insert(m.liste, a)
	m.demarrer()
	local c = creerClient(m, a, { charge = false })
	c.demarrer()
	tourner(m, { c }, 20)
	t.verifier(not c.ecranOuvert, "client parti avant le chargement, Mode publié")
	c.charge = true
	tourner(m, { c }, 20)
	t.verifier(c.ecranOuvert, "client resté à l'arrêt après le chargement")
end

-- Pret = n : le client attend n descendants reçus, et montre sa progression.
do
	local m = creerMonde({ config = configPartie() })
	local a = m.joueur(1)
	table.insert(m.liste, a)
	m.demarrer()
	local assets = m.instance("AssetsPartie")
	assets.attributs.Pret = 3
	assets.descendants = { 1 }
	local c = creerClient(m, a)
	c.demarrer()
	tourner(m, { c }, 30)
	t.verifier(c.barre and c.barre[1] == 1 and c.barre[2] == 3, "progression des assets")
	t.verifier(#c.envoyes == 0, "Arrivee avant les assets")
	assets.descendants = { 1, 2, 3 }
	tourner(m, { c }, 30)
	sansErreur(c, "assets")
	t.verifier(c.envoyes[1] == "Arrivee" and c.ecranFerme, "Arrivee après les assets")
end

-- ── Parties fermées : un délai, un message, jamais un écran figé sans explication ────────────────────────────────────────────

local IMAGES_ATTENTE = (ATTENTE_S + 2) * 60

-- Serveur réservé sans roster, jusqu'à l'étape 9b : aucun snapshot ne viendra.
do
	local m = creerMonde({ config = configPartie(), studio = false, gameId = 10774251279, reserve = true })
	local a = m.joueur(1)
	table.insert(m.liste, a)
	m.demarrer()
	local c = creerClient(m, a)
	c.demarrer()
	tourner(m, { c }, IMAGES_ATTENTE)
	sansErreur(c, "serveur fermé")
	t.verifier(string.find(c.alertes[1] or "", "snapshot jamais reçu", 1, true) ~= nil, `alerte : {c.alertes[1]}`)
	t.verifier(not c.ecranFerme, "serveur fermé : l'écran doit rester")
	t.verifier(c.textes.Message == "La partie n'a pas pu démarrer.", "serveur fermé : message")
	t.verifier(#c.sorties == 0, "serveur fermé : client annoncé prêt")
	t.verifier(c.envoyes[2] == "RetourHub", "serveur fermé : retour au hub demandé")
	local ignores = m.module("@game/ServerScriptService/Systemes/Intentions").Ignores()
	t.verifier(ignores.sansTraitant == 1, "RetourHub attend Teleport (9b) : ignoré et compté")
end

-- Config invalide : Mode est publié, mais ni assets ni remotes.
do
	local m = creerMonde({
		config = configPartie(function(cfg)
			cfg.Debug.sousMap = "map_inconnue"
		end),
	})
	local a = m.joueur(1)
	table.insert(m.liste, a)
	m.demarrer()
	local c = creerClient(m, a)
	c.demarrer()
	tourner(m, { c }, IMAGES_ATTENTE)
	sansErreur(c, "config invalide")
	t.verifier(string.find(c.alertes[1] or "", "assets de partie", 1, true) ~= nil, `alerte : {c.alertes[1]}`)
	t.verifier(
		c.textes.Message == "La partie n'a pas pu démarrer." and #c.envoyes == 0,
		"config invalide : message seul"
	)
	t.verifier(#c.sorties == 0, "config invalide : client annoncé prêt")
end

-- Assets annoncés, jamais reçus.
do
	local m = creerMonde({ config = configPartie() })
	local a = m.joueur(1)
	table.insert(m.liste, a)
	m.demarrer()
	m.instance("AssetsPartie").attributs.Pret = 3
	local c = creerClient(m, a)
	c.demarrer()
	tourner(m, { c }, IMAGES_ATTENTE)
	sansErreur(c, "assets jamais reçus")
	t.verifier(#c.alertes == 1 and not c.ecranFerme, "assets jamais reçus : une alerte, l'écran reste")
	t.verifier(#c.sorties == 0, "assets jamais reçus : client annoncé prêt")
end

-- Un module client chargé sur le fil principal, avec un vrai Workspace. Rien d'autre que ce qu'il lit.
local function chargerClient(fichier: string, espace: any): any
	local env: any = { Instance = roblox.Instance, Vector3 = roblox.Vector3, CFrame = roblox.CFrame }
	env.Color3, env.Enum, env.workspace = roblox.Color3, roblox.Enum, espace
	env.require = function(chemin: string): any
		return (require :: any)(chemin)
	end
	local source = assert(SOURCES[`{RACINE}/ReplicatedStorage/Client/{fichier}.luau`], fichier)
	return luau.load(source, { debugName = fichier, environment = env })()
end

-- Ce que seront les assets de l'étape 7 : plusieurs parts décalées, aux drapeaux par défaut, jamais vues par une silhouette.
do
	local espace = roblox.Instance.new("DataModel"):GetService("Workspace")
	local id = #clients + 1
	espace:SetAttribute("Client", id)
	local envois: { { parts: { any }, cadres: { any } } } = {}
	clients[id] = {
		bulk = function(parts: { any }, cadres: { any }, _mode: any)
			table.insert(envois, { parts = table.clone(parts), cadres = table.clone(cadres) })
			for i, part in parts do
				part.CFrame = cadres[i]
			end
		end,
	}

	local PoolModeles = chargerClient("Modele3D/PoolModeles", espace)
	local CFrameR = roblox.CFrame

	local patron = roblox.Instance.new("Model")
	local socle = roblox.Instance.new("Part")
	socle.Name = "Socle"
	socle.CFrame = CFrameR.new(10, 20, 30)
	socle.Parent = patron
	local canon = roblox.Instance.new("Part")
	canon.Name = "Canon"
	canon.CFrame = CFrameR.new(10, 23, 30)
	canon.Parent = patron
	patron.PrimaryPart = socle

	local dossier = roblox.Instance.new("Folder")
	local pool = PoolModeles.creer(dossier)
	PoolModeles.reserver(pool, "tour", patron, 2)
	t.verifier(#dossier:GetChildren() == 2, "pool : 2 exemplaires")
	for _, modele in dossier:GetChildren() do
		for _, nom in { "Socle", "Canon" } do
			local part = modele:FindFirstChild(nom)
			t.verifier(part.Anchored and not part.CanCollide, `pool : {nom} ancré, sans collision`)
			t.verifier(not part.CanTouch and not part.CanQuery, `pool : {nom} sans contact ni requête`)
			t.verifier(part.CFrame.Y >= PARC_MIN_Y, `pool : {nom} parqué`)
		end
		local haut = modele:FindFirstChild("Canon").CFrame.Y - modele.PrimaryPart.CFrame.Y
		t.verifier(math.abs(haut - 3) < 1e-3, "pool : décalage gardé au parc")
	end

	local exemplaire = PoolModeles.prendre(pool, "tour")
	t.verifier(exemplaire.parts[1].Name == "Socle" and #exemplaire.parts == 2, "pool : la PrimaryPart d'abord")
	local quart = CFrameR.new(5, 1, 7) * CFrameR.Angles(math.pi / 2, 0, 0)
	PoolModeles.ecrire(pool, exemplaire, quart)
	PoolModeles.envoyer(pool)
	t.verifier(#envois == 1 and #envois[1].parts == 2, "pool : un lot de 2 parts")
	local racine, tete = exemplaire.parts[1].CFrame, exemplaire.parts[2].CFrame
	t.verifier(
		math.abs(racine.X - 5) + math.abs(racine.Y - 1) + math.abs(racine.Z - 7) < 1e-3,
		"pool : racine au cadre"
	)
	-- Quart de tour autour de X : le haut du modèle passe sur +Z.
	t.verifier(math.abs(tete.X - 5) + math.abs(tete.Y - 1) + math.abs(tete.Z - 10) < 1e-3, "pool : décalage tourné")

	PoolModeles.envoyer(pool)
	t.verifier(#envois == 1, "pool : un lot vide n'envoie rien")

	PoolModeles.rendre(pool, exemplaire)
	PoolModeles.envoyer(pool)
	t.verifier(exemplaire.parts[1].CFrame.Y >= PARC_MIN_Y, "pool : racine rendue au parc")
	t.verifier(exemplaire.parts[2].CFrame.Y >= PARC_MIN_Y, "pool : part décalée rendue au parc")
	t.verifier(PoolModeles.prendre(pool, "tour") == exemplaire, "pool : exemplaire rendu réutilisé")

	-- Réserve à sec : un exemplaire de plus, parqué, dans le dossier du pool.
	PoolModeles.prendre(pool, "tour")
	t.verifier(#dossier:GetChildren() == 2, "pool : réserve encore pleine")
	local neuf = PoolModeles.prendre(pool, "tour")
	t.verifier(#dossier:GetChildren() == 3 and neuf.parts[1].CFrame.Y >= PARC_MIN_Y, "pool : réserve à sec")
end

-- Le rendu de Silhouettes se construit pour toute la config, pas seulement pour ce que Station montre.
do
	local resolue = Outils.resolue()
	local module = chargerClient("Modele3D/Silhouettes", nil)
	local genres: { Types.GenreEnnemi } = { "normal", "miniBoss" }
	for id in Config.Mobs do
		for _, genre in genres do
			local d = module.decrire(resolue, id, genre)
			local modele = module.construire(d)
			local corps = modele.PrimaryPart
			t.verifier(corps.Color == roblox.Color3.fromHex(d.couleur), `{id} : couleur du corps`)
			-- Propriétés en flottants 32 bits : à la tolérance près.
			t.verifier(math.abs(corps.Transparency - d.transparence) < 1e-5, `{id} : transparence du corps`)
			t.verifier(math.abs(corps.Size.X - d.taille) < 1e-5, `{id} : taille du corps`)
			local coque = modele:FindFirstChild("_Contour")
			t.verifier((coque ~= nil) == (d.contour ~= nil), `{id} : contour`)
			if coque then
				t.verifier(coque.Color == roblox.Color3.fromHex(d.contour), `{id} : couleur du contour`)
				t.verifier(coque.Size.X > corps.Size.X, `{id} : la coque entoure le corps`)
			end
		end
	end
end

t.fin()
