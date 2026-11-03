--!strict
-- Mutations : chaque altération d'une config complète doit être refusée avec son code. Portées de tools/banc/lancer.luau.
-- La config jouée reste en prototype jusqu'à l'étape 6a : ces fautes s'appliquent au banc, 57 tours et 12 sous-maps.
export type Mutation = { code: string, nom: string, faire: (any) -> () }
local mutations: { Mutation } = {
	{
		code = "A1",
		nom = "id tour avec accent",
		faire = function(c)
			local t = c.Tours.tour_space_railgun
			c.Tours.tour_space_railgun = nil
			t.id = "tour_space_réacteur"
			c.Tours[t.id] = t
		end,
	},
	{
		code = "A2",
		nom = "clé différente de l'id",
		faire = function(c)
			c.Mobs.mob_space_comete.id = "mob_space_autre"
		end,
	},
	{
		code = "A3",
		nom = "faute sur un champ facultatif : ecart",
		faire = function(c)
			c.Tours.tour_space_railgun.ecart = { degats = 0.1 }
		end,
	},
	{
		code = "A5",
		nom = "NaN",
		faire = function(c)
			c.Mobs.mob_space_comete.pvBase = 0 / 0
		end,
	},
	{
		code = "A6",
		nom = "tour publiée supprimée",
		faire = function(c)
			c.IdsPublies = { "tour_space_railgun" }
			c.Tours.tour_space_railgun = nil
		end,
	},
	{
		code = "B4",
		nom = "18 tours en Espace",
		faire = function(c)
			c.Tours.tour_space_radar = nil
		end,
	},
	{
		code = "B4",
		nom = "gabarit sans tour",
		faire = function(c)
			c.Tours.tour_space_radar.gabarit = "sniper"
			c.Tours.tour_space_radar.variante = nil
		end,
	},
	{
		code = "B5",
		nom = "rareté changée sur un gabarit",
		faire = function(c)
			c.Gabarits.sniper.rarete = "epique"
		end,
	},
	{
		code = "C1",
		nom = "table de 5 valeurs",
		faire = function(c)
			c.Gabarits.ferme.fiches.base.effets[1].valeurs.montant = { 150, 300, 500, 750, 1100 }
		end,
	},
	{
		code = "C2",
		nom = "courbe modifiée",
		faire = function(c)
			c.Ameliorations.niveaux[3].multCout = 2
		end,
	},
	{
		code = "C3",
		nom = "écart 20 %",
		faire = function(c)
			c.Tours.tour_space_drone_laser.ecarts = { degats = 0.2, portee = -0.2 }
		end,
	},
	{
		code = "C3",
		nom = "somme non nulle",
		faire = function(c)
			c.Tours.tour_space_drone_laser.ecarts = { degats = 0.1, portee = -0.05 }
		end,
	},
	{
		code = "C3",
		nom = "écart sur une stat absente",
		faire = function(c)
			c.Tours.tour_space_drone_laser.ecarts = { degats = 0.1, rayon = -0.1 }
		end,
	},
	{
		code = "A3",
		nom = "faute de clé dans ecarts",
		faire = function(c)
			c.Tours.tour_space_drone_laser.ecarts = { degat = 0.1, portee = -0.1 }
		end,
	},
	{
		code = "C4",
		nom = "Rapide à +15 % de DPS",
		faire = function(c)
			c.Tours.tour_space_gatling.ecarts = { degats = 0.15, portee = -0.15 }
		end,
	},
	{
		code = "C4",
		nom = "Légendaire à +5 % de DPS",
		faire = function(c)
			c.Tours.tour_space_supernova.ecarts = { cadence = 0.05, portee = -0.05 }
		end,
	},
	{
		code = "C5",
		nom = "plancher 35 cassé : Zone cumule dégâts et cadence",
		faire = function(c)
			c.Tours.tour_space_lance_nova.ecarts = { degats = 0.15, cadence = 0.15, portee = -0.15, rayon = -0.15 }
			c.Gabarits.zone.plafondEcartDps = 0.5
		end,
	},
	{
		code = "C6",
		nom = "perk qui fait tomber sous 35",
		faire = function(c)
			c.Gabarits.rapide.fiches.base.ultime = {
				{ verbe = "modifie", quand = "permanent", cible = "soi", valeurs = { stat = "cooldownS", mult = 0.5 } },
			}
		end,
	},
	{
		code = "C8",
		nom = "Banques sans plafond",
		faire = function(c)
			c.Gabarits.banque.maxParJoueur = nil
		end,
	},
	{
		code = "C9",
		nom = "récompense modifiée",
		faire = function(c)
			c.Recompenses.parVague = 7
		end,
	},
	{
		code = "C11",
		nom = "prix de rareté modifié",
		faire = function(c)
			c.Raretes.rare.prixPieces = 2600
		end,
	},
	{
		code = "D1",
		nom = "gabarit inconnu",
		faire = function(c)
			c.Tours.tour_space_railgun.gabarit = "snipper"
		end,
	},
	{
		code = "D2",
		nom = "fiche inconnue",
		faire = function(c)
			c.Tours.tour_space_brouilleur.variante = "brouleur"
		end,
	},
	{
		code = "D2",
		nom = "variante oubliée sur une tour Contre",
		faire = function(c)
			c.Tours.tour_space_brouilleur.variante = nil
		end,
	},
	{
		code = "D3",
		nom = "son inconnu",
		faire = function(c)
			c.Tours.tour_space_railgun.son.base = "son_absent"
		end,
	},
	{
		code = "D4",
		nom = "boss qui invoque un mob d'un autre monde",
		faire = function(c)
			c.Boss.boss_space_foreuse.capacites[2].effets[1].valeurs.mob = "mob_earth_pillard"
		end,
	},
	{
		code = "D6",
		nom = "texte manquant",
		faire = function(c)
			c.Textes.cles["tour_space_railgun.nom"] = nil
		end,
	},
	{
		code = "E1",
		nom = "verbe de boss sur une tour",
		faire = function(c)
			c.Gabarits.starter.fiches.base.ultime =
				{ { verbe = "accelere", quand = "impact", cible = "soi", valeurs = { pct = 0.3, duree = 2 } } }
		end,
	},
	{
		code = "E2",
		nom = "champ d'effet non classé",
		faire = function(c)
			c.Gabarits.rapide.fiches.base.ultime[1].valeurs.pvMax = 3
		end,
	},
	{
		code = "E3",
		nom = "perk sur une stat absente",
		faire = function(c)
			c.Gabarits.starter.fiches.base.perk = {
				{
					verbe = "modifie",
					quand = "permanent",
					cible = "soi",
					valeurs = { stat = "perceCibles", ajout = 2 },
				},
			}
		end,
	},
	{
		code = "E5",
		nom = "contre sans effet",
		faire = function(c)
			c.Gabarits.rapide.fiches.base.contres = { cache = 0 }
		end,
	},
	{
		code = "E6",
		nom = "boss à 3 capacités",
		faire = function(c)
			local b = c.Boss.boss_space_foreuse
			local e = table.clone(b.capacites[1])
			e.id = "cap_foreuse_c"
			table.insert(b.capacites, e)
		end,
	},
	{
		code = "E7",
		nom = "Cauchemar sans mécanique",
		faire = function(c)
			c.SousMaps.map_space_horizon.mecaniques = {}
		end,
	},
	{
		code = "F1",
		nom = "point hors grille",
		faire = function(c)
			c.SousMaps.map_space_station.chemin.points[2].x = 900
		end,
	},
	{
		code = "F2",
		nom = "transit trop court",
		faire = function(c)
			c.SousMaps.map_space_station.chemin.points =
				{ c.SousMaps.map_space_station.chemin.points[1], c.SousMaps.map_space_station.chemin.points[2] }
		end,
	},
	{
		code = "F3",
		nom = "trop peu de cellules",
		faire = function(c)
			c.SousMaps.map_space_station.zones =
				{ { id = "mur", type = "interdite", rect = { col = 0, lig = 0, nbCol = 24, nbLig = 12 } } }
		end,
	},
	{
		code = "F5",
		nom = "coulée sur une zone inconnue",
		faire = function(c)
			c.SousMaps.map_earth_volcan.mecaniques[1].valeurs.zones = { "coulee_9" }
		end,
	},
	{
		code = "F6",
		nom = "segment de vitesse invalide",
		faire = function(c)
			c.SousMaps.map_water_fosse.mecaniques[1].valeurs.a = 99
		end,
	},
	{
		code = "G1",
		nom = "trou dans les tranches",
		faire = function(c)
			c.SousMaps.map_space_station.vagues.tranches[2].de = 5
		end,
	},
	{
		code = "G2",
		nom = "mob d'un autre monde",
		faire = function(c)
			c.SousMaps.map_space_station.vagues.tranches[2].poids[1].mob = "mob_earth_pillard"
		end,
	},
	{
		code = "G3",
		nom = "trop de traits",
		faire = function(c)
			table.insert(c.SousMaps.map_space_horizon.traits, "rapide")
		end,
	},
	{
		code = "G4",
		nom = "trait dominant sans mob",
		faire = function(c)
			c.SousMaps.map_space_ceinture.traits = { "rapide", "volant" }
		end,
	},
	{
		code = "G6",
		nom = "part d'essaim excessive",
		faire = function(c)
			c.SousMaps.map_space_ceinture.vagues.partEssaimMax = 0.1
		end,
	},
	{
		code = "G7",
		nom = "espacement croissant",
		faire = function(c)
			c.SousMaps.map_space_ceinture.vagues.loi.finS = 9
		end,
	},
	{
		code = "H1",
		nom = "bon manquant",
		faire = function(c)
			c.Monetisation.produits.prod_bon_rare.retire = true
		end,
	},
	{
		code = "H1",
		nom = "passage en mode produits sans fiches",
		faire = function(c)
			c.Monetisation.achatTour = "produits"
		end,
	},
	{
		code = "H2",
		nom = "deux produits sur le même asset",
		faire = function(c)
			c.Monetisation.produits.prod_bon_rare.ids.test = 123
			c.Monetisation.produits.prod_bon_epique.ids.test = 123
		end,
	},
	{
		code = "H3",
		nom = "production déclarée sans ids",
		faire = function(c)
			c.Environnements.universes.production = 42
		end,
	},
	{
		code = "H4",
		nom = "pass ×2 absent",
		faire = function(c)
			c.Monetisation.passes.pass_revenus2x = nil
		end,
	},
	{
		code = "I1",
		nom = "deck sans ouverture",
		faire = function(c)
			c.DecksTest.decks[1].gabarits = { "sniper", "zone", "lourde", "dot", "chaine" }
		end,
	},
	{
		code = "I2",
		nom = "générique avec Sniper",
		faire = function(c)
			c.DecksTest.decks[1].gabarits = { "starter", "rapide", "sniper", "zone", "lourde" }
		end,
	},
	{
		code = "I3",
		nom = "deck contre sans réponse",
		faire = function(c)
			c.SousMaps.map_space_horizon.deckContre = { "starter", "rapide", "zone", "chaine", "dot" }
		end,
	},
}

table.insert(mutations, {
	code = "A7",
	nom = "couleur mal écrite",
	faire = function(c)
		c.Mondes.space.palette.fond = "bleu"
	end,
})
table.insert(mutations, {
	code = "C12",
	nom = "coop incomplète",
	faire = function(c)
		c.Coop.multPV = { 1, 2 }
	end,
})
table.insert(mutations, {
	code = "C13",
	nom = "tour exclusive Robux",
	faire = function(c)
		c.Raretes.legendaire.prixPieces = 0
	end,
})
table.insert(mutations, {
	code = "E8",
	nom = "seuilPV sans seuils",
	faire = function(c)
		c.Boss.boss_space_foreuse.capacites[1].effets[1].seuils = nil
	end,
})
table.insert(mutations, {
	code = "E3",
	nom = "stat inconnue dans modifie",
	faire = function(c)
		c.Gabarits.zone.fiches.base.perk[1].valeurs.stat = "rayonn"
	end,
})
table.insert(mutations, {
	code = "D1",
	nom = "filtre inconnu",
	faire = function(c)
		c.Gabarits.antiair.fiches.base.ultime[1].filtre = { "volants" }
	end,
})
table.insert(mutations, {
	code = "G5",
	nom = "trait dans le tutoriel",
	faire = function(c)
		c.SousMaps.map_space_station.vagues.tranches[1].poids[1].mob = "mob_space_comete"
	end,
})
table.insert(mutations, {
	code = "G3",
	nom = "sous-map 2 plus dure que la 3",
	faire = function(c)
		c.SousMaps.map_space_ceinture.difficulte = "cauchemar"
	end,
})
table.insert(mutations, {
	code = "E6",
	nom = "désactivation sur un boss de sous-map 1",
	faire = function(c)
		c.Boss.boss_space_foreuse.capacites[1].effets[1] = {
			verbe = "desactive",
			quand = "seuilPV",
			seuils = { 0.5 },
			cible = "tours",
			valeurs = { n = 1, duree = 5, rayon = 30 },
		}
	end,
})

-- Contrôles de la passe finale : catalogue d'effets, bornes, cohérence, références.
local function ajouter(code: string, nom: string, faire: (any) -> ())
	table.insert(mutations, { code = code, nom = nom, faire = faire })
end
ajouter("A5", "ralenti à 150 %", function(c)
	c.Gabarits.controle.fiches.base.effets[1].valeurs.pct = 1.5
end)
ajouter("A5", "phase plus longue que le cycle", function(c)
	c.Traits.immerge.mecanique.dureeS = 9
end)
ajouter("A5", "boss multPV 0", function(c)
	c.Boss.boss_space_foreuse.multPV = 0
end)
ajouter("A5", "periodeS 0", function(c)
	c.Gabarits.invocateur.fiches.base.effets[1].periodeS = 0
end)
ajouter("A5", "tous 0", function(c)
	c.Gabarits.starter.fiches.base.ultime[1].tous = 0
end)
ajouter("A5", "courant mult 0", function(c)
	c.SousMaps.map_water_fosse.mecaniques[1].valeurs.mult = 0
end)
ajouter("A5", "activation à cooldown 0", function(c)
	c.Gabarits.legendaire.fiches.supernova.capacite.activation.cooldownS = 0
end)
ajouter("A8", "blindé sans armure", function(c)
	c.Mobs.mob_earth_rhino.armure = 0
end)
ajouter("A8", "rapide plus lent qu'un normal", function(c)
	c.Mobs.mob_space_comete.vitesse = 5
end)
ajouter("B2", "rangs non consécutifs", function(c)
	c.SousMaps.map_space_horizon.rang = 6
end)
ajouter("B4", "deuxième tour offerte", function(c)
	c.Tours.tour_space_gatling.gabarit = "starter"
end)
ajouter("C14", "emprise 3", function(c)
	c.Gabarits.lourde.emprise = 3
end)
ajouter("C14", "placement chemin sur une forme mono", function(c)
	c.Gabarits.starter.placement = "chemin"
end)
ajouter("C14", "Piège posé au sol", function(c)
	c.Gabarits.piege.placement = "sol"
end)
ajouter("C14", "Sniper offert", function(c)
	c.Gabarits.sniper.acquisition = "offerte"
end)
ajouter("C14", "groupeLimite sur le Sniper", function(c)
	c.Gabarits.sniper.groupeLimite = "economie"
end)
ajouter("C14", "coût nul", function(c)
	c.Gabarits.ferme.cout = 0
end)
ajouter("C14", "montée dps sur une aura", function(c)
	c.Gabarits.support.fiches.base.montee = { mode = "dps", partDegats = 0.5 }
end)
ajouter("C14", "Invocateur sans profil d'unité", function(c)
	c.Gabarits.invocateur.fiches.base.animUnite = nil
end)
ajouter("C14", "ignoreArmure 5", function(c)
	c.Gabarits.lourde.fiches.base.combat.ignoreArmure = 5
end)
ajouter("D1", "tour de débogage inconnue", function(c)
	c.Debug.deck = { "tour_space_absente" }
end)
ajouter("D3", "impact vfx inconnu", function(c)
	c.Tours.tour_space_railgun.vfxUltime.impact = "vfx_absent"
end)
ajouter("E1", "seuilPV sur une tour", function(c)
	local e = c.Gabarits.starter.fiches.base.perk[1]
	e.quand = "seuilPV"
	e.seuils = { 0.5 }
end)
ajouter("E1", "revenu sur une mort", function(c)
	c.Gabarits.ferme.fiches.base.ultime[1].quand = "mort"
end)
ajouter("E1", "deploie sur une tour mono", function(c)
	local base = c.Gabarits.starter.fiches.base
	base.ultime = { c.Gabarits.invocateur.fiches.base.effets[1] }
end)
ajouter("E1", "si sansFuite sur un impact", function(c)
	c.Gabarits.controle.fiches.base.ultime[1].si = "sansFuite"
end)
ajouter("E1", "tous sur une aura", function(c)
	c.Gabarits.debuff.fiches.base.effets[1].tous = 3
end)
ajouter("E1", "revenu filtré", function(c)
	c.Gabarits.ferme.fiches.base.effets[1].filtre = { "boss" }
end)
ajouter("E1", "revele bouclier", function(c)
	c.Gabarits.sniper.fiches.base.effets = {
		{ verbe = "revele", quand = "permanent", cible = "soi", valeurs = { trait = "bouclier" } },
	}
end)
ajouter("E1", "retireTrait blinde", function(c)
	c.Gabarits.contre1.fiches.brouilleur.effets[1].valeurs.trait = "blinde"
end)
ajouter("E1", "gagneTrait rapide", function(c)
	c.Boss.boss_space_ver.capacites[1].effets[1].valeurs.trait = "rapide"
end)
ajouter("E1", "cible rayon sans rayon hors aura", function(c)
	c.Gabarits.antiair.fiches.base.ultime[1].valeurs.rayon = nil
end)
ajouter("E2", "champ monétaire à facteur", function(c)
	table.insert(c.Regles.champsAFacteur, "montant")
end)
ajouter("E8", "deux effets périodiques sur une fiche", function(c)
	local base = c.Gabarits.invocateur.fiches.base
	base.ultime = { base.effets[1] }
end)
ajouter("F2", "courant qui casse le transit", function(c)
	c.SousMaps.map_water_fosse.mecaniques[1].valeurs.mult = 3
end)
ajouter("F4", "zone de largeur 0", function(c)
	c.SousMaps.map_earth_volcan.zones[1].rect.nbCol = 0
end)
ajouter("F4", "zone sur le chemin", function(c)
	c.SousMaps.map_earth_volcan.zones[1].rect = { col = 3, lig = 2, nbCol = 2, nbLig = 1 }
end)
ajouter("F5", "coulée sur une zone interdite", function(c)
	c.SousMaps.map_earth_volcan.zones[1].type = "interdite"
end)
ajouter("F5", "vaguesActives au niveau de periodeVagues", function(c)
	c.SousMaps.map_earth_volcan.mecaniques[1].valeurs.vaguesActives = 5
end)
ajouter("G1", "tranche sans mob", function(c)
	c.SousMaps.map_space_horizon.vagues.tranches[1].poids = {}
end)
ajouter("G1", "poids négatif", function(c)
	c.SousMaps.map_space_horizon.vagues.tranches[2].poids[1].poids = -1
end)
ajouter("G2", "vague spéciale d'un autre monde", function(c)
	c.SousMaps.map_space_station.vagues.speciales = {
		{ vague = 5, corps = { { mob = "mob_earth_pillard", n = 11 } } },
	}
end)
ajouter("G10", "vague spéciale de somme fausse", function(c)
	c.SousMaps.map_space_station.vagues.speciales = {
		{ vague = 5, corps = { { mob = "mob_space_meteorite", n = 3 } } },
	}
end)
ajouter("G10", "vague spéciale sur un multiple de 10", function(c)
	c.SousMaps.map_space_station.vagues.speciales = {
		{ vague = 10, corps = { { mob = "mob_space_meteorite", n = 16 } } },
	}
end)
ajouter("G11", "mob sans emploi", function(c)
	c.SousMaps.map_space_horizon.vagues.tranches[2].poids[5] = nil
end)
ajouter("F1", "chemin sans largeur", function(c)
	c.SousMaps.map_space_station.chemin.largeur = 0
end)
ajouter("J1", "intention sans schéma", function(c)
	c.Intentions.schemas.EtapeTutoriel = nil
end)

return mutations
