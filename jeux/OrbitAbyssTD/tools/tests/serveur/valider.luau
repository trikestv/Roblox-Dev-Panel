--!strict
-- valider : le pipeline des intentions face à un client hostile (ARCHITECTURE §6, MON-11). NaN, infinis, mauvais types,
-- UTF-8 invalide, tailles : chaque position de chacune des 22 intentions, en plus des cas écrits un par un.
local roblox = require("@lune/roblox")

local Config = require("@game/ReplicatedStorage/Config")
local Types = require("@game/ReplicatedStorage/Noyau/Types")
local Valider = require("@game/ServerScriptService/Systemes/Intentions/Valider")

local Aide = require("../Aide")

local t = Aide.test("valider")

local NAN = 0 / 0
local INFINI = math.huge

-- Une config à produits et passes : DemanderInvite n'a rien à désigner tant que Monetisation est en bouchon (8c).
local copie: any = Config.copier(Config)
copie.Monetisation = {
	achatTour = "bons",
	produits = { prod_test = { id = "prod_test" } },
	passes = { pass_test = { id = "pass_test" } },
}
local cfg: Types.Config = copie

local PARTIE: Valider.Contexte = { intentions = cfg.Intentions, sections = Valider.sections(cfg), mode = "partie" }
local HUB: Valider.Contexte = { intentions = cfg.Intentions, sections = Valider.sections(cfg), mode = "hub" }

local function schema(nom: string): Types.SchemaIntention
	return cfg.Intentions.schemas[nom]
end

local function accepte(contexte: Valider.Contexte, nom: string, ...: any): { any }?
	local valeurs = Valider.corps(contexte, schema(nom), ...)
	return valeurs
end

-- ── Primitives ───────────────────────────────────────────────────────────────────────────────────────

local NON_ENTIERS: { any } = {
	NAN,
	INFINI,
	-INFINI,
	1.5,
	-0.5,
	"1",
	true,
	false,
	{},
	{ 1 },
	buffer.create(1),
	roblox.Vector3.new(1, 2, 3),
}
for _, x in NON_ENTIERS do
	t.verifier(not Valider.entier(x, -10, 10), `entier accepté : {x}`)
end
t.verifier(not Valider.entier(nil, 0, 10), "entier nil accepté")
t.verifier(not Valider.entier(11, 0, 10) and not Valider.entier(-1, 0, 10), "entier hors bornes accepté")
t.verifier(Valider.entier(0, 0, 10) and Valider.entier(10, 0, 10), "bornes incluses refusées")

t.verifier(Valider.chaine("été", 32), "UTF-8 valide refusé")
t.verifier(Valider.chaine("", 32), "chaîne vide refusée")
t.verifier(Valider.chaine(string.rep("a", 32), 32), "32 caractères refusés")
t.verifier(not Valider.chaine(string.rep("a", 33), 32), "33 caractères acceptés")
t.verifier(not Valider.chaine("\xFF", 32), "octet invalide accepté")
t.verifier(not Valider.chaine("abc\xC3", 32), "séquence tronquée acceptée")
t.verifier(not Valider.chaine("\xED\xA0\x80", 32), "surrogate accepté")
t.verifier(not Valider.chaine("\xC0\x80", 32), "encodage trop long accepté")
t.verifier(not Valider.chaine(1, 32) and not Valider.chaine(nil, 32), "non-chaîne acceptée")
t.verifier(not Valider.chaine(roblox.Instance.new("Part"), 32), "Instance acceptée")

-- ── En-tête : idRequete et nom, avant tout seau d'intention ──────────────────────────────────────────

t.verifier(Valider.entete(PARTIE, "Pret", 0) == schema("Pret"), "idRequete 0 refusé")
t.verifier(Valider.entete(PARTIE, "Pret", 65535) == schema("Pret"), "idRequete 65535 refusé")
for _, id in { NAN, INFINI, -INFINI, -1, 65536, 1.5, "1", true, {} } :: { any } do
	local s, raison = Valider.entete(PARTIE, "Pret", id)
	t.verifier(s == nil and raison == "idRequete", `idRequete accepté : {id}`)
end
do
	local s, raison = Valider.entete(PARTIE, "Pret", nil)
	t.verifier(s == nil and raison == "idRequete", "idRequete nil accepté")
end
for _, nom in { 5, true, {}, NAN, "", "Inconnu", "pret", string.rep("A", 33), "\xFF", "__index" } :: { any } do
	local s, raison = Valider.entete(PARTIE, nom, 1)
	t.verifier(s == nil and raison == "nom", `nom accepté : {nom}`)
end
do
	local s, raison = Valider.entete(PARTIE, nil, 1)
	t.verifier(s == nil and raison == "nom", "nom nil accepté")
end

-- ── Mode, arité ──────────────────────────────────────────────────────────────────────────────────────

do
	local placer = schema("Placer")
	local valeurs, raison = Valider.corps(HUB, placer, 1, 0, 0)
	t.verifier(valeurs == nil and raison == "mode", "Placer accepté au hub")
	valeurs, raison = Valider.corps(PARTIE, schema("JouerSolo"), "map_space_station")
	t.verifier(valeurs == nil and raison == "mode", "JouerSolo accepté en partie")
	t.verifier(accepte(HUB, "Reglages", 10, 20, "auto", "avatar") ~= nil, "Reglages refusé au hub")
	t.verifier(accepte(PARTIE, "Reglages", 10, 20, "auto", "avatar") ~= nil, "Reglages refusé en partie")

	valeurs, raison = Valider.corps(PARTIE, placer, 1, 0, 0, 0)
	t.verifier(valeurs == nil and raison == "arite", "argument en trop accepté")
	valeurs, raison = Valider.corps(PARTIE, schema("Pret"), nil)
	t.verifier(valeurs == nil and raison == "arite", "Pret : nil en trop accepté")
	t.verifier(accepte(PARTIE, "Placer", 1, 0) == nil, "argument manquant accepté")
	t.verifier(accepte(PARTIE, "Placer") == nil, "aucun argument accepté")
	t.verifier(accepte(PARTIE, "Placer", 1, nil, 0) == nil, "nil au milieu accepté")
end

-- Optionnels : Capacite(tid, cx?, cz?). Absent ou valide, jamais invalide.
do
	t.verifier(Aide.egaux(accepte(PARTIE, "Capacite", 7), { 7 }), "Capacite sans point")
	t.verifier(Aide.egaux(accepte(PARTIE, "Capacite", 7, 3, 4), { 7, 3, 4 }), "Capacite avec point")
	t.verifier(accepte(PARTIE, "Capacite", 7, 3) ~= nil, "un seul axe : c'est au noyau de refuser (point)")
	t.verifier(accepte(PARTIE, "Capacite", 7, NAN, 4) == nil, "cx NaN accepté")
	t.verifier(accepte(PARTIE, "Capacite", 7, 3, 256) == nil, "cz hors bornes accepté")
	t.verifier(accepte(PARTIE, "Capacite", 7, 3, 4, 5) == nil, "4 arguments acceptés")
end

-- ── Résultats : rien du client n'en sort ─────────────────────────────────────────────────────────────

do
	t.verifier(Aide.egaux(accepte(PARTIE, "Placer", 5, 255, 0), { 5, 255, 0 }), "Placer")
	local cibler = accepte(PARTIE, "Cibler", 3, "plusFort")
	t.verifier(cibler ~= nil and cibler[2] == "plusFort", "enum")
	t.verifier(accepte(PARTIE, "Cibler", 3, "PlusFort") == nil, "enum : casse fausse acceptée")
	t.verifier(accepte(PARTIE, "Cibler", 3, "aucun") == nil, "enum inconnu accepté")

	local tour = next(cfg.Tours) :: string
	local liste = { tour, tour }
	local sauver = accepte(HUB, "SauverDeck", "space", 1, liste)
	local attendu: { any } = { "space", 1, { tour, tour } }
	t.verifier(sauver ~= nil and Aide.egaux(sauver, attendu), "SauverDeck")
	t.verifier(sauver ~= nil and sauver[3] ~= liste, "la table du client ressort du validateur")

	t.verifier(accepte(HUB, "EntrerFile", "map_space_station") ~= nil, "id connu refusé")
	t.verifier(accepte(HUB, "EntrerFile", tour) == nil, "id d'une autre section accepté")
	t.verifier(accepte(HUB, "EntrerFile", "__index") == nil, "__index accepté")
	t.verifier(accepte(PARTIE, "DemanderInvite", "prod_test") ~= nil, "produit refusé")
	t.verifier(accepte(PARTIE, "DemanderInvite", "pass_test") ~= nil, "passe refusé")
	t.verifier(accepte(PARTIE, "DemanderInvite", "produits") == nil, "clé de Monetisation prise pour un id")
	t.verifier(accepte(PARTIE, "DemanderInvite", "achatTour") == nil, "clé de Monetisation prise pour un id")

	-- En bouchon, Monetisation ne désigne rien, sans lever.
	local vraie: Valider.Contexte =
		{ intentions = Config.Intentions, sections = Valider.sections(Config), mode = "partie" }
	t.verifier(Valider.corps(vraie, schema("DemanderInvite"), "prod_test") == nil, "bouchon : id accepté")
end

-- Listes : taille, trous, clés en plus, éléments. La table reçue n'est lue que dans ses bornes.
do
	local tour = next(cfg.Tours) :: string
	local autre = next(cfg.Tours, tour) :: string
	local function sauver(liste: any): boolean
		return accepte(HUB, "SauverDeck", "space", 1, liste) ~= nil
	end
	t.verifier(sauver({}), "liste vide : la taille minimale est au propriétaire")
	t.verifier(sauver({ tour, tour, tour, tour, tour }), "5 tours refusées")
	t.verifier(not sauver({ tour, tour, tour, tour, tour, tour }), "6 tours acceptées")
	local grande = table.create(100000, tour)
	t.verifier(not sauver(grande), "très grande liste acceptée")
	t.verifier(not sauver({ [1] = tour, [3] = autre }), "trou accepté")
	t.verifier(not sauver({ [1] = tour, [7] = tour }), "indice hors séquence accepté")
	t.verifier(not sauver({ [2] = tour }), "liste sans premier élément acceptée")
	t.verifier(not sauver({ x = tour }), "dictionnaire accepté")
	local mixte: any = { tour }
	mixte.x = 1
	t.verifier(not sauver(mixte), "clé en plus acceptée")
	local melange: { any } = { tour, 1 }
	t.verifier(not sauver(melange), "élément non chaîne accepté")
	t.verifier(not sauver({ "tour_inconnue" }), "tour inconnue acceptée")
	t.verifier(not sauver({ "\xFF" }), "élément invalide accepté")
	t.verifier(not sauver({ { tour } }), "liste imbriquée acceptée")
	t.verifier(not sauver("tour"), "chaîne à la place d'une liste acceptée")
end

-- ── Les 22 intentions, position par position ─────────────────────────────────────────────────────────

local function exemple(arg: Types.ArgIntention): any
	if arg.type == "entier" then
		return arg.min
	elseif arg.type == "enum" then
		return arg.valeurs[1]
	elseif arg.type == "id" then
		return next(PARTIE.sections[arg.section])
	elseif arg.type == "liste" then
		return { (next(PARTIE.sections[arg.id])) }
	end
	return exemple(arg.arg)
end

local function hostiles(arg: Types.ArgIntention): { any }
	local liste: { any } = {
		NAN,
		INFINI,
		-INFINI,
		true,
		false,
		1.5,
		-1,
		function() end,
		buffer.create(4),
		roblox.Vector3.new(0 / 0, 0, 0),
		roblox.CFrame.new(),
		roblox.Instance.new("Part"),
		"\xFF",
		"tour_inconnue",
		string.rep("x", 33),
		{ { {} } },
	}
	local cible = if arg.type == "optionnel" then arg.arg else arg
	if cible.type == "entier" then
		table.insert(liste, cible.min - 1)
		table.insert(liste, cible.max + 1)
		table.insert(liste, cible.min + 0.5)
		table.insert(liste, tostring(cible.min))
	end
	return liste
end

local nombre = 0
for nom, s in cfg.Intentions.schemas do
	nombre += 1
	local contexte = if s.mode == "hub" then HUB else PARTIE
	local args: { any } = {}
	for i, arg in s.args do
		args[i] = exemple(arg)
	end
	local total = #s.args
	t.verifier(Valider.corps(contexte, s, table.unpack(args, 1, total)) ~= nil, `{nom} : exemple valide refusé`)
	for i, arg in s.args do
		local valide = args[i]
		for _, hostile in hostiles(arg) do
			args[i] = hostile
			local valeurs = Valider.corps(contexte, s, table.unpack(args, 1, total))
			t.verifier(valeurs == nil, `{nom}, argument {i} : accepté {hostile}`)
		end
		args[i] = valide
	end
end
t.verifier(nombre == 22, `{nombre} intentions, 22 attendues (J1)`)

t.fin()
