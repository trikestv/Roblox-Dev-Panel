--!strict
-- silhouettes : code couleur de l.58 lu dans la config, modèles nécessaires à une sous-map, pose d'un ennemi.
local BoucleEnnemis = require("@game/ReplicatedStorage/Client/Animation/BoucleEnnemis")
local Chemin = require("@game/ReplicatedStorage/Noyau/Chemin")
local Config = require("@game/ReplicatedStorage/Config")
local Silhouettes = require("@game/ReplicatedStorage/Client/Modele3D/Silhouettes")
local Types = require("@game/ReplicatedStorage/Noyau/Types")
local Visuels = require("@game/ReplicatedStorage/Client/Modele3D/Visuels")

local Aide = require("../Aide")
local Outils = require("../noyau/Outils")

local t = Aide.test("silhouettes")

local resolue = Outils.resolue()
local traits = Config.Traits
local BLANC = Config.Regles.couleurMobDefaut

local function decrire(mob: string, genre: Types.GenreEnnemi?): Silhouettes.Silhouette
	return Silhouettes.decrire(resolue, mob, genre or "normal")
end

-- ── Code couleur (l.58) ──────────────────────────────────────────────────────────────────────────────

do
	local normal = decrire("mob_space_meteorite")
	t.verifier(normal.couleur == BLANC and normal.transparence == 0 and normal.contour == nil, "normal blanc")

	local rapide = decrire("mob_space_comete")
	t.verifier(rapide.couleur == traits.rapide.couleur and rapide.contour == nil, "rapide jaune")

	local cache = decrire("mob_space_drone_furtif")
	t.verifier(cache.couleur == traits.cache.couleur and cache.transparence > 0, "caché violet translucide")

	local volant = decrire("mob_space_chasseur")
	t.verifier(
		volant.couleur == BLANC and volant.contour == traits.volant.couleur,
		"volant : corps blanc, contour cyan"
	)

	-- Deux traits : rendu du premier, contour du second.
	local sentinelle = decrire("mob_space_sentinelle")
	t.verifier(sentinelle.couleur == traits.bouclier.couleur, "deux traits : rendu du premier")
	t.verifier(sentinelle.contour == traits.blinde.couleur, "deux traits : contour du second")

	local boss = decrire(resolue.boss.id, "boss")
	t.verifier(boss.couleur == resolue.boss.couleur and boss.forme == "bloc", "boss rouge, silhouette à part")
	t.verifier(boss.taille > normal.taille, "boss plus grand qu'un mob")
	t.verifier(boss.anim == resolue.boss.anim, "le boss garde son profil d'animation")

	local mini = decrire("mob_space_meteorite", "miniBoss")
	local regle = Config.Regles.miniBoss
	t.verifier(mini.couleur == regle.teinte, "mini-boss teinté")
	t.verifier(math.abs(mini.taille - normal.taille * regle.echelle) < 1e-9, "mini-boss ×1,4 de la config")

	-- Mob.couleur prime, le rendu des traits reste.
	local fiche = resolue.mobs.mob_space_drone_furtif
	local autre: any = table.clone(resolue)
	autre.mobs = table.clone(resolue.mobs)
	local propre: any = table.clone(fiche)
	propre.couleur = "#123456"
	autre.mobs.mob_space_drone_furtif = propre
	local d = Silhouettes.decrire(autre, "mob_space_drone_furtif", "normal")
	t.verifier(d.couleur == "#123456" and d.transparence > 0, "Mob.couleur prime sur la teinte du trait")

	-- Un mob à deux traits dont le premier est un contour garde le corps blanc.
	local contourDouble: any = table.clone(fiche)
	contourDouble.traits = { "volant", "blinde" }
	autre.mobs.mob_space_drone_furtif = contourDouble
	local e = Silhouettes.decrire(autre, "mob_space_drone_furtif", "normal")
	t.verifier(e.couleur == BLANC and e.contour == traits.blinde.couleur, "premier trait en contour")
end

-- Les volants prennent de l'altitude, les autres non.
do
	local volant, normal = decrire("mob_space_chasseur"), decrire("mob_space_meteorite")
	t.verifier(volant.hauteur > normal.hauteur, "altitude d'un volant")
	t.verifier(normal.hauteur > normal.taille / 2, "un mob ne s'enfonce pas dans le chemin")
end

-- Toute la config se décrit : une couleur #RRGGBB, une taille, une animation.
local GENRES: { Types.GenreEnnemi } = { "normal", "miniBoss" }
for id, mob in Config.Mobs do
	for _, genre: Types.GenreEnnemi in GENRES do
		local d = decrire(id, genre)
		t.verifier(string.match(d.couleur, "^#%x%x%x%x%x%x$") ~= nil, `{id} : couleur {d.couleur}`)
		t.verifier(d.contour == nil or string.match(d.contour, "^#%x%x%x%x%x%x$") ~= nil, `{id} : contour`)
		t.verifier(d.taille > 0 and d.hauteur > 0 and d.anim == mob.anim, `{id} : taille, hauteur, animation`)
	end
end

-- ── Ce qu'une sous-map montre ────────────────────────────────────────────────────────────────────────

do
	local besoins = Visuels.besoins(resolue)
	local parCle: { [string]: Visuels.Besoin } = {}
	for _, b in besoins do
		local cle = `{b.mob}|{b.genre}`
		t.verifier(parCle[cle] == nil, `besoin en double : {cle}`)
		parCle[cle] = b
	end
	local corpsMax = Config.Regles.corpsBase + Config.Regles.corpsParVague * resolue.difficulte.vagues
	t.verifier(corpsMax == 26, "26 corps à la vague 20")
	t.verifier(#besoins == 4, `{#besoins} modèles pour Station`)
	t.verifier(parCle["mob_space_meteorite|normal"].nombre == corpsMax, "Météorites")
	t.verifier(parCle["mob_space_comete|normal"].nombre == corpsMax, "Comètes")
	t.verifier(parCle["mob_space_meteorite|miniBoss"].nombre == 1, "mini-boss")
	t.verifier(parCle[`{resolue.boss.id}|boss`].nombre == 1, "boss")
end

-- Un mob que seul le boss invoque, un mob que seule une vague spéciale porte : prévus aussi.
do
	local cfg = Outils.config(function(c)
		local carte = c.SousMaps[Outils.STATION]
		carte.vagues.speciales = { { vague = 5, corps = { { mob = "mob_space_croiseur", n = 11 } } } }
		c.Boss[carte.boss].capacites[2].effets[1].valeurs.mob = "mob_space_chasseur"
	end)
	local vus: { [string]: boolean } = {}
	for _, b in Visuels.besoins(Outils.resolue(cfg)) do
		vus[b.mob] = true
	end
	t.verifier(vus.mob_space_croiseur == true, "mob de vague spéciale absent des besoins")
	t.verifier(vus.mob_space_chasseur == true, "mob invoqué absent des besoins")
end

-- ── Pose ─────────────────────────────────────────────────────────────────────────────────────────────

do
	local chemin = resolue.chemin
	local fixe: BoucleEnnemis.Vu = { exemplaire = {} :: any, hauteur = 2, amplitude = 0, pulsation = 0, phase = 0 }

	-- Le long du chemin, position et direction restent justes, jusqu'à la sortie comprise.
	local s = 0
	while s <= chemin.longueur do
		local x, y, z, dx, dz = BoucleEnnemis.pose(chemin, s, fixe, 0)
		local cx, _, cz = Chemin.pose(chemin, s)
		t.verifier(x == cx and z == cz and y == 2, `pose à s = {s}`)
		t.verifier(math.abs(dx * dx + dz * dz - 1) < 1e-9, `direction non unitaire à s = {s} : {dx}, {dz}`)
		s += 0.37
	end
	local _, _, _, dx, dz = BoucleEnnemis.pose(chemin, chemin.longueur, fixe, 0)
	t.verifier(dx == -1 and dz == 0, `direction à la sortie : {dx}, {dz}`)
	_, _, _, dx, dz = BoucleEnnemis.pose(chemin, 0, fixe, 0)
	t.verifier(dx == 1 and dz == 0, `direction à l'entrée : {dx}, {dz}`)
	_, _, _, dx, dz = BoucleEnnemis.pose(chemin, 75, fixe, 0)
	t.verifier(dx == 0 and dz == 1, `direction sur le deuxième segment : {dx}, {dz}`)

	-- Chemin de longueur non entière : le dernier intervalle est court, jamais nul.
	local court = Chemin.echantillonner({ { x = 0, z = 0 }, { x = 3.5, z = 0 } })
	_, _, _, dx, dz = BoucleEnnemis.pose(court, 3.5, fixe, 0)
	t.verifier(dx == 1 and dz == 0, "direction sur un chemin de 3,5 studs")
end

-- Flottement : autour de la hauteur, dans l'amplitude de la fiche, décalé d'un ennemi à l'autre.
do
	local chemin = resolue.chemin
	local anim = resolue.mobs.mob_space_meteorite.anim
	local d = decrire("mob_space_meteorite")
	local a = BoucleEnnemis.vu(1, {} :: any, d)
	local b = BoucleEnnemis.vu(2, {} :: any, d)
	local mini, maxi = math.huge, -math.huge
	local separes = false
	for temps = 0, anim.periodeS, 0.01 do
		local _, ya = BoucleEnnemis.pose(chemin, 10, a, temps)
		local _, yb = BoucleEnnemis.pose(chemin, 10, b, temps)
		mini, maxi = math.min(mini, ya), math.max(maxi, ya)
		separes = separes or math.abs(ya - yb) > 0.1
	end
	t.verifier(math.abs(maxi - (d.hauteur + anim.amplitude)) < 0.01, `flottement haut : {maxi}`)
	t.verifier(math.abs(mini - (d.hauteur - anim.amplitude)) < 0.01, `flottement bas : {mini}`)
	t.verifier(separes, "deux ennemis flottent en phase")

	local _, y1 = BoucleEnnemis.pose(chemin, 10, a, 0.5)
	local _, y2 = BoucleEnnemis.pose(chemin, 10, a, 0.5 + anim.periodeS)
	t.verifier(math.abs(y1 - y2) < 1e-9, "période de la fiche")

	-- Un profil sans flottement reste au sol : les autres repos viennent avec leurs modèles.
	local fixe: Silhouettes.Silhouette = table.clone(d)
	fixe.anim = { repos = "fixe", amplitude = 3, periodeS = 1, recul = 0 }
	local _, y = BoucleEnnemis.pose(chemin, 10, BoucleEnnemis.vu(1, {} :: any, fixe), 0.3)
	t.verifier(y == d.hauteur, "repos fixe : pas de flottement")
end

t.fin()
