# test_roadmap.py : tests de scripts/roadmap.py (CLI de la roadmap et chrono des hooks), bibliothèque standard seule.
#
# Lancement : python tests/roadmap/test_roadmap.py   (Python 3.10+)
# Chaque test travaille dans une racine de panel temporaire (ROADMAP_RACINE) avec une horloge figée
# (ROADMAP_MAINTENANT) : le vrai dossier jeux/ et .claude/ ne sont jamais touchés.

import copy
import importlib.util
import json
import os
import shutil
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

RACINE_PANEL = Path(__file__).resolve().parents[2]
SCRIPT = RACINE_PANEL / "scripts" / "roadmap.py"
HOOK = RACINE_PANEL / ".claude" / "hooks" / "roadmap-chrono.sh"

spec = importlib.util.spec_from_file_location("roadmap", SCRIPT)
roadmap = importlib.util.module_from_spec(spec)
spec.loader.exec_module(roadmap)

T0 = "2026-11-06T10:00:00Z"


def etape(id_, phase="p1", statut="a_faire", est=60, deps=None, **extra):
    e = {
        "id": id_,
        "phase": phase,
        "titre": f"Étape {id_}",
        "description": "",
        "criteres": ["playtest sans erreur dans la console"],
        "dependances": deps or [],
        "statut": statut,
        "estimation_min": est,
        "reel_s": 0,
        "sessions": [],
        "debut_le": None,
        "fin_le": None,
        "notes": "",
    }
    if statut == "terminee":
        e["fin_le"] = "2026-11-05T12:00:00Z"
    if statut == "en_cours":
        e["debut_le"] = "2026-11-05T11:00:00Z"
    e.update(extra)
    return e


def roadmap_type(jeu="JeuTest", etapes=None):
    return {
        "format": 1,
        "jeu": jeu,
        "objectif": "Une partie complète jouable et publiée.",
        "creee_le": "2026-11-06",
        "maj_le": "2026-11-06T09:00:00Z",
        "phases": [
            {"id": "p1", "titre": "Prototype jouable", "description": "Boucle minimale."},
            {"id": "p2", "titre": "Polish", "description": ""},
        ],
        "etapes": etapes
        if etapes is not None
        else [etape("e01", est=30), etape("e02", deps=["e01"], est=60), etape("e03", phase="p2", est=90, deps=["e02"])],
    }


class BaseRoadmap(unittest.TestCase):
    def setUp(self):
        self.dossier = Path(tempfile.mkdtemp(prefix="roadmap-test-"))
        (self.dossier / "jeux").mkdir()
        (self.dossier / ".claude").mkdir()
        self.env = dict(os.environ, ROADMAP_RACINE=str(self.dossier), ROADMAP_MAINTENANT=T0, PYTHONIOENCODING="utf-8")
        for var in ("CLAUDE_SESSION_ID", "CLAUDE_CODE_SESSION_ID"):
            self.env.pop(var, None)

    def tearDown(self):
        shutil.rmtree(self.dossier, ignore_errors=True)

    # Outils

    def ecrire(self, donnees, jeu="JeuTest"):
        d = self.dossier / "jeux" / jeu
        d.mkdir(parents=True, exist_ok=True)
        (d / "ROADMAP.json").write_text(json.dumps(donnees, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")

    def lire(self, jeu="JeuTest"):
        return json.loads((self.dossier / "jeux" / jeu / "ROADMAP.json").read_text(encoding="utf-8"))

    def etape(self, id_, jeu="JeuTest"):
        return next(e for e in self.lire(jeu)["etapes"] if e["id"] == id_)

    def cli(self, *args, entree=None, maintenant=T0, code=0):
        env = dict(self.env, ROADMAP_MAINTENANT=maintenant)
        r = subprocess.run(
            [sys.executable, str(SCRIPT), *args],
            input=(entree or "").encode("utf-8"),
            capture_output=True,
            env=env,
            timeout=60,
        )
        sortie = r.stdout.decode("utf-8") + r.stderr.decode("utf-8")
        if code is not None:
            self.assertEqual(r.returncode, code, f"{args} -> code {r.returncode}\n{sortie}")
        return sortie

    def actif(self):
        p = self.dossier / ".claude" / "roadmap-actif.json"
        return json.loads(p.read_text(encoding="utf-8")) if p.exists() else None

    def marqueur(self, session, debut):
        d = self.dossier / ".claude" / "roadmap-tours"
        d.mkdir(parents=True, exist_ok=True)
        (d / f"{session}.json").write_text(json.dumps({"debut": debut}), encoding="utf-8")

    def hook(self, nom, session, maintenant):
        sortie = self.cli(f"hook-{nom}", entree=json.dumps({"session_id": session, "hook_event_name": "x"}), maintenant=maintenant)
        self.assertEqual(sortie, "", "un hook doit rester silencieux")


class TestValidation(BaseRoadmap):
    def erreurs(self, donnees, jeu="JeuTest"):
        return roadmap.valider_donnees(donnees, jeu)[0]

    def test_roadmap_valide(self):
        self.assertEqual(self.erreurs(roadmap_type()), [])
        self.ecrire(roadmap_type())
        self.assertIn("roadmap valide", self.cli("valider", "JeuTest"))

    def test_id_invalide(self):
        d = roadmap_type()
        d["etapes"][0]["id"] = "etape1"
        err = self.erreurs(d)
        self.assertTrue(any("id invalide" in m for m in err), err)
        self.ecrire(d)
        sortie = self.cli("valider", "JeuTest", code=1)
        self.assertIn("ERREUR", sortie)

    def test_id_en_double(self):
        d = roadmap_type()
        d["etapes"][1]["id"] = "e01"
        self.assertTrue(any("en double" in m for m in self.erreurs(d)))

    def test_phase_inconnue(self):
        d = roadmap_type()
        d["etapes"][2]["phase"] = "p9"
        self.assertTrue(any("phase inconnue" in m for m in self.erreurs(d)))

    def test_cycle_de_dependances(self):
        d = roadmap_type()
        d["etapes"][0]["dependances"] = ["e03"]  # e01 -> e03 -> e02 -> e01
        err = self.erreurs(d)
        self.assertTrue(any("cycle" in m for m in err), err)
        d2 = roadmap_type()
        d2["etapes"][0]["dependances"] = ["e01"]
        self.assertTrue(any("elle-même" in m for m in self.erreurs(d2)))

    def test_dependance_inconnue(self):
        d = roadmap_type()
        d["etapes"][0]["dependances"] = ["e42"]
        self.assertTrue(any("dépendance inconnue" in m for m in self.erreurs(d)))

    def test_terminee_sans_fin(self):
        d = roadmap_type()
        d["etapes"][0]["statut"] = "terminee"
        self.assertTrue(any("terminée sans « fin_le »" in m for m in self.erreurs(d)))

    def test_coherence_statuts(self):
        d = roadmap_type()
        d["etapes"][0]["statut"] = "bloquee"
        self.assertTrue(any("bloquee_raison" in m for m in self.erreurs(d)))
        d = roadmap_type()
        d["etapes"][0]["bloquee_raison"] = "x"
        self.assertTrue(any("pas bloquée" in m for m in self.erreurs(d)))
        d = roadmap_type()
        d["etapes"][0]["statut"] = "en_cours"
        self.assertTrue(any("sans « debut_le »" in m for m in self.erreurs(d)))
        d = roadmap_type()
        d["etapes"][0]["statut"] = "fini"
        self.assertTrue(any("statut invalide" in m for m in self.erreurs(d)))

    def test_champs_et_temps(self):
        d = roadmap_type()
        d["etapes"][0]["estimation_min"] = 0
        self.assertTrue(any("estimation_min" in m for m in self.erreurs(d)))
        d = roadmap_type()
        d["etapes"][0]["reel_s"] = 100  # sans session
        self.assertTrue(any("somme des sessions" in m for m in self.erreurs(d)))
        d = roadmap_type()
        d["etapes"][0]["reel_s"] = None
        d["etapes"][0]["sessions"] = [{"debut": T0, "fin": T0, "duree_s": 5, "source": "tour"}]
        self.assertTrue(any("null alors que" in m for m in self.erreurs(d)))
        d = roadmap_type()
        d["etapes"][0]["sessions"] = [{"debut": T0, "fin": T0, "duree_s": 5, "source": "moi"}]
        d["etapes"][0]["reel_s"] = 5
        self.assertTrue(any("source" in m for m in self.erreurs(d)))
        d = roadmap_type()
        d["jeu"] = "AutreJeu"
        self.assertTrue(any("« jeu »" in m for m in self.erreurs(d)))
        d = roadmap_type()
        d["format"] = 2
        self.assertTrue(any("format" in m for m in self.erreurs(d)))

    def test_valider_tous(self):
        self.ecrire(roadmap_type())
        mauvais = roadmap_type("Mauvais")
        mauvais["etapes"][0]["phase"] = "zz"
        self.ecrire(mauvais, "Mauvais")
        (self.dossier / "jeux" / "SansRoadmap").mkdir()
        sortie = self.cli("valider", "--tous", code=1)
        self.assertIn("JeuTest : roadmap valide", sortie)
        self.assertIn("Mauvais : 1 erreur(s)", sortie)
        self.assertIn("SansRoadmap : pas de roadmap", sortie)

    def test_nom_de_jeu_et_chemin(self):
        for nom in ("../x", "1Jeu", "a/b", "jeu-tiret", "x" * 51):
            with self.subTest(nom=nom):
                self.assertIn("Nom de jeu invalide", self.cli("etat", nom, code=1))
        self.assertIn("Pas de roadmap", self.cli("etat", "Absent", code=1))

    def test_json_casse_refuse_l_ecriture(self):
        d = self.dossier / "jeux" / "JeuTest"
        d.mkdir(parents=True)
        (d / "ROADMAP.json").write_text("{ pas du json", encoding="utf-8")
        self.assertIn("JSON invalide", self.cli("demarrer", "JeuTest", "e01", code=1))
        self.assertEqual((d / "ROADMAP.json").read_text(encoding="utf-8"), "{ pas du json")

    def test_roadmap_invalide_non_modifiee(self):
        d = roadmap_type()
        d["etapes"][0]["phase"] = "zz"
        self.ecrire(d)
        avant = (self.dossier / "jeux" / "JeuTest" / "ROADMAP.json").read_bytes()
        self.assertIn("invalide", self.cli("terminer", "JeuTest", "e01", code=1))
        self.assertEqual((self.dossier / "jeux" / "JeuTest" / "ROADMAP.json").read_bytes(), avant)


class TestCalculs(BaseRoadmap):
    def test_pourcentage(self):
        self.assertEqual(roadmap.pourcentage(roadmap_type(etapes=[])), 0)
        d = roadmap_type()  # 30 + 60 + 90 = 180
        self.assertEqual(roadmap.pourcentage(d), 0)
        d["etapes"][0]["statut"] = "terminee"
        d["etapes"][0]["fin_le"] = T0
        self.assertEqual(roadmap.pourcentage(d), 17)  # 30/180 = 16,67
        d["etapes"][1]["statut"] = "terminee"
        d["etapes"][1]["fin_le"] = T0
        self.assertEqual(roadmap.pourcentage(d), 50)
        d["etapes"][2]["statut"] = "en_cours"  # en cours ne compte pas
        self.assertEqual(roadmap.pourcentage(d), 50)
        # 0,5 arrondi vers le haut comme Math.round : 1/8 = 12,5 -> 13
        d2 = roadmap_type(etapes=[etape("e01", statut="terminee", est=1), etape("e02", est=7)])
        self.assertEqual(roadmap.pourcentage(d2), 13)

    def test_calibration_tous_jeux(self):
        self.assertIsNone(roadmap.ratio_calibration([roadmap_type()]))
        sess = lambda s: [{"debut": T0, "fin": T0, "duree_s": s, "source": "tour"}]  # noqa: E731
        a = roadmap_type(
            "A",
            [
                etape("e01", statut="terminee", est=30, reel_s=3600, sessions=sess(3600)),  # 60 min pour 30
                etape("e02", statut="terminee", est=60, reel_s=None),  # non mesuré : ignoré
                etape("e03", est=100),
            ],
        )
        b = roadmap_type(
            "B",
            [
                etape("e01", statut="terminee", est=90, reel_s=3600, sessions=sess(3600)),  # 60 min pour 90
                etape("e02", statut="terminee", est=10, reel_s=0),  # 0 : ignoré
                etape("e03", est=50, reel_s=600, sessions=sess(600)),  # pas terminée : ignorée
            ],
        )
        ratio = roadmap.ratio_calibration([a, b])
        self.assertAlmostEqual(ratio, 120 / 120)
        self.ecrire(a, "A")
        self.ecrire(b, "B")
        etat = json.loads(self.cli("etat", "A", "--json"))
        self.assertEqual(etat["calibration"], 1.0)
        self.assertEqual(etat["reste_min"], 100)
        self.assertEqual(etat["reste_ajuste_min"], 100)
        self.assertEqual(etat["pourcentage"], 47)  # 90 / 190
        self.assertEqual(etat["statuts"], {"a_faire": 1, "en_cours": 0, "terminee": 2, "bloquee": 0})
        self.assertEqual(etat["reel_mesure_s"], 3600)
        # Ratio différent de 1 : reste ajusté = reste * ratio
        b["etapes"][0]["reel_s"] = 7200
        b["etapes"][0]["sessions"] = sess(7200)
        self.ecrire(b, "B")
        etat = json.loads(self.cli("etat", "A", "--json"))
        self.assertAlmostEqual(etat["calibration"], 180 / 120, places=3)
        self.assertAlmostEqual(etat["reste_ajuste_min"], 150, places=1)
        cal = json.loads(self.cli("calibration", "--json"))
        self.assertEqual(cal["etapes"], 2)
        self.assertIn("réel / estimé = 1,50", self.cli("calibration"))

    def test_etat_sans_calibration(self):
        self.ecrire(roadmap_type())
        etat = json.loads(self.cli("etat", "JeuTest", "--json"))
        self.assertIsNone(etat["calibration"])
        self.assertEqual(etat["reste_ajuste_min"], 180)
        self.assertIsNone(etat["etape_active"])
        self.assertEqual([p["id"] for p in etat["phases"]], ["p1", "p2"])
        texte = self.cli("etat", "JeuTest")
        self.assertIn("0 % terminé", texte)
        self.assertIn("non ajusté", texte)


class TestCommandes(BaseRoadmap):
    def setUp(self):
        super().setUp()
        self.ecrire(roadmap_type())

    def test_demarrer_pause_terminer(self):
        sortie = self.cli("demarrer", "JeuTest", "e01")
        self.assertIn("Étape démarrée", sortie)
        e = self.etape("e01")
        self.assertEqual((e["statut"], e["debut_le"]), ("en_cours", T0))
        self.assertEqual(self.actif(), {"jeu": "JeuTest", "etape": "e01", "depuis": T0})
        self.assertEqual(self.lire()["maj_le"], T0)

        self.assertIn("Pause", self.cli("pause"))
        self.assertIsNone(self.actif())
        self.assertEqual(self.etape("e01")["statut"], "en_cours")
        self.assertIn("Aucune étape active", self.cli("pause"))

        # debut_le n'est pas écrasé par un second démarrage
        self.cli("demarrer", "JeuTest", "e01", maintenant="2026-11-06T11:00:00Z")
        self.assertEqual(self.etape("e01")["debut_le"], T0)

        sortie = self.cli("terminer", "JeuTest", "e01", maintenant="2026-11-06T12:00:00Z")
        self.assertIn("Étape terminée", sortie)
        self.assertIn("17 % terminé", sortie)
        e = self.etape("e01")
        self.assertEqual((e["statut"], e["fin_le"]), ("terminee", "2026-11-06T12:00:00Z"))
        self.assertIsNone(self.actif())
        self.assertIn("déjà terminée", self.cli("terminer", "JeuTest", "e01"))
        self.assertIn("déjà terminée", self.cli("demarrer", "JeuTest", "e01", code=1))

    def test_rouvrir(self):
        self.cli("demarrer", "JeuTest", "e01")
        self.cli("terminer", "JeuTest", "e01")
        self.cli("demarrer", "JeuTest", "e01", "--rouvrir")
        e = self.etape("e01")
        self.assertEqual((e["statut"], e["fin_le"]), ("en_cours", None))

    def test_une_seule_etape_active(self):
        self.ecrire(roadmap_type("Autre"), "Autre")
        self.cli("demarrer", "JeuTest", "e01")
        sortie = self.cli("demarrer", "Autre", "e02", maintenant="2026-11-06T10:05:00Z")
        self.assertIn("reste en cours", sortie)
        self.assertIn("dépendance(s) non terminée(s) : e01", sortie)
        self.assertEqual(self.actif()["jeu"], "Autre")
        self.assertEqual(self.etape("e01")["statut"], "en_cours")  # l'ancienne reste en cours
        etat = json.loads(self.cli("etat", "JeuTest", "--json"))
        self.assertFalse(etat["etape_active"]["dans_ce_jeu"])

    def test_terminer_une_autre_etape_garde_le_pointeur(self):
        self.cli("demarrer", "JeuTest", "e02")
        self.cli("terminer", "JeuTest", "e01")
        self.assertEqual(self.actif()["etape"], "e02")

    def test_terminer_non_mesure(self):
        sortie = self.cli("terminer", "JeuTest", "e01", "--non-mesure")
        self.assertIn("non mesuré", sortie)
        e = self.etape("e01")
        self.assertIsNone(e["reel_s"])
        self.assertIsNone(e["debut_le"])
        self.assertEqual(roadmap.valider_donnees(self.lire(), "JeuTest")[0], [])
        # Étape active pendant un tour : --non-mesure retire le pointeur sans créditer le tour (sinon reel_s null
        # avec des sessions, roadmap invalide), et un refus ne change rien.
        self.cli("demarrer", "JeuTest", "e02", maintenant="2026-11-06T09:00:00Z")
        self.marqueur("sessA", "2026-11-06T09:30:00Z")
        self.cli("terminer", "JeuTest", "e02", "--non-mesure")
        e = self.etape("e02")
        self.assertEqual((e["statut"], e["reel_s"], e["sessions"]), ("terminee", None, []))
        self.assertIsNone(self.actif())
        self.assertEqual(roadmap.valider_donnees(self.lire(), "JeuTest")[0], [])
        self.cli("ajouter-temps", "JeuTest", "e03", "60")
        self.cli("demarrer", "JeuTest", "e03")
        self.cli("terminer", "JeuTest", "e03", "--non-mesure", code=1)
        self.assertEqual((self.etape("e03")["statut"], self.actif()["etape"]), ("en_cours", "e03"))

    def test_bloquer_reprendre(self):
        self.cli("demarrer", "JeuTest", "e02")
        sortie = self.cli("bloquer", "JeuTest", "e02", "Studio ne répond pas")
        self.assertIn("Étape bloquée", sortie)
        e = self.etape("e02")
        self.assertEqual((e["statut"], e["bloquee_raison"]), ("bloquee", "Studio ne répond pas"))
        self.assertIsNone(self.actif())
        self.assertIn("reprendre", self.cli("demarrer", "JeuTest", "e02", code=1))
        self.cli("reprendre", "JeuTest", "e02")
        e = self.etape("e02")
        self.assertEqual(e["statut"], "en_cours")  # déjà commencée
        self.assertNotIn("bloquee_raison", e)
        # Jamais commencée : retour à « a_faire »
        self.cli("bloquer", "JeuTest", "e03", "attend un asset")
        self.cli("reprendre", "JeuTest", "e03")
        self.assertEqual(self.etape("e03")["statut"], "a_faire")
        self.assertIn("n'est pas bloquée", self.cli("reprendre", "JeuTest", "e03", code=1))
        self.cli("bloquer", "JeuTest", "e03", "   ", code=1)
        self.cli("terminer", "JeuTest", "e01")
        self.cli("bloquer", "JeuTest", "e01", "x", code=1)
        self.assertEqual(roadmap.valider_donnees(self.lire(), "JeuTest")[0], [])

    def test_ajouter_temps(self):
        sortie = self.cli("ajouter-temps", "JeuTest", "e02", "754.4", "--source", "workflow")
        self.assertIn("ajouté", sortie)
        e = self.etape("e02")
        self.assertEqual(e["reel_s"], 754)
        self.assertEqual(
            e["sessions"], [{"debut": "2026-11-06T09:47:26Z", "fin": T0, "duree_s": 754, "source": "workflow"}]
        )
        self.cli("ajouter-temps", "JeuTest", "e02", "46", "--source", "workflow")
        self.assertEqual(self.etape("e02")["reel_s"], 800)
        for mauvais in ("0", "-5", "abc", "nan", str(49 * 3600)):
            with self.subTest(secondes=mauvais):
                self.cli("ajouter-temps", "JeuTest", "e02", mauvais, "--source", "workflow", code=1)
        self.cli("ajouter-temps", "JeuTest", "e02", "10", "--source", "moi", code=2)
        self.cli("ajouter-temps", "JeuTest", "e99", "10", code=1)
        # Étape « non mesurée » puis temps ajouté : reel_s repart de la somme des sessions
        self.cli("terminer", "JeuTest", "e01", "--non-mesure")
        self.cli("ajouter-temps", "JeuTest", "e01", "120", "--source", "workflow")
        self.assertEqual(self.etape("e01")["reel_s"], 120)
        self.assertEqual(roadmap.valider_donnees(self.lire(), "JeuTest")[0], [])

    def test_champs_inconnus_conserves(self):
        d = roadmap_type()
        d["perso"] = {"a": [1, 2]}
        d["etapes"][0]["mon_champ"] = "gardé é"
        self.ecrire(d)
        self.cli("demarrer", "JeuTest", "e01")
        self.cli("terminer", "JeuTest", "e01")
        lu = self.lire()
        self.assertEqual(lu["perso"], {"a": [1, 2]})
        self.assertEqual(lu["etapes"][0]["mon_champ"], "gardé é")
        self.assertEqual(list(lu.keys()), list(d.keys()))
        texte = (self.dossier / "jeux" / "JeuTest" / "ROADMAP.json").read_text(encoding="utf-8")
        self.assertIn("gardé é", texte)  # ensure_ascii=False
        self.assertIn('\n  "jeu": "JeuTest"', texte)  # indentation de 2


class TestHooks(BaseRoadmap):
    def setUp(self):
        super().setUp()
        self.ecrire(roadmap_type())

    def tours(self):
        d = self.dossier / ".claude" / "roadmap-tours"
        return sorted(p.name for p in d.glob("*.json")) if d.exists() else []

    def test_tour_credite_l_etape_active(self):
        self.cli("demarrer", "JeuTest", "e01", maintenant="2026-11-06T09:00:00Z")
        self.hook("debut", "sessA", "2026-11-06T10:00:00Z")
        self.assertEqual(self.tours(), ["sessA.json"])
        self.hook("fin", "sessA", "2026-11-06T10:05:12Z")
        e = self.etape("e01")
        self.assertEqual(e["reel_s"], 312)
        self.assertEqual(
            e["sessions"], [{"debut": "2026-11-06T10:00:00Z", "fin": "2026-11-06T10:05:12Z", "duree_s": 312, "source": "tour"}]
        )
        self.assertEqual(self.tours(), [])
        # Second tour : cumul
        self.hook("debut", "sessA", "2026-11-06T11:00:00Z")
        self.hook("fin", "sessA", "2026-11-06T11:01:00Z")
        self.assertEqual(self.etape("e01")["reel_s"], 372)
        self.assertEqual(roadmap.valider_donnees(self.lire(), "JeuTest")[0], [])

    def test_sans_pointeur_rien_ne_change(self):
        avant = (self.dossier / "jeux" / "JeuTest" / "ROADMAP.json").read_bytes()
        self.hook("debut", "sessA", "2026-11-06T10:00:00Z")
        self.hook("fin", "sessA", "2026-11-06T10:30:00Z")
        self.assertEqual((self.dossier / "jeux" / "JeuTest" / "ROADMAP.json").read_bytes(), avant)
        self.assertEqual(self.tours(), [])

    def test_marqueur_perime_ignore(self):
        self.cli("demarrer", "JeuTest", "e01", maintenant="2026-11-06T01:00:00Z")
        self.marqueur("sessA", "2026-11-06T02:00:00Z")
        self.hook("fin", "sessA", "2026-11-06T08:00:01Z")  # 6 h 00 min 01 s
        self.assertEqual(self.etape("e01")["reel_s"], 0)
        self.assertEqual(self.tours(), [])
        # Durée négative (horloge) : ignorée aussi
        self.marqueur("sessA", "2026-11-06T09:00:00Z")
        self.hook("fin", "sessA", "2026-11-06T08:59:00Z")
        self.assertEqual(self.etape("e01")["reel_s"], 0)
        self.assertEqual(self.tours(), [])

    def test_hook_debut_nettoie_les_vieux_marqueurs(self):
        self.marqueur("vieux", "2026-11-05T01:00:00Z")
        self.marqueur("autre", "2026-11-06T09:30:00Z")
        self.hook("debut", "sessA", "2026-11-06T10:00:00Z")
        self.assertEqual(self.tours(), ["autre.json", "sessA.json"])

    def test_demarrage_en_milieu_de_tour(self):
        # Le tour commence à 10:00, l'étape est démarrée à 10:02 : seul 10:02 -> 10:10 compte.
        self.hook("debut", "sessA", "2026-11-06T10:00:00Z")
        self.cli("demarrer", "JeuTest", "e01", maintenant="2026-11-06T10:02:00Z")
        self.hook("fin", "sessA", "2026-11-06T10:10:00Z")
        self.assertEqual(self.etape("e01")["reel_s"], 480)

    def test_terminer_en_milieu_de_tour_credite_le_tour(self):
        self.cli("demarrer", "JeuTest", "e01", maintenant="2026-11-06T09:00:00Z")
        self.hook("debut", "sessA", "2026-11-06T10:00:00Z")
        sortie = self.cli("terminer", "JeuTest", "e01", maintenant="2026-11-06T10:20:00Z")
        self.assertIn("Réel : 20 min", sortie)
        self.hook("fin", "sessA", "2026-11-06T10:25:00Z")  # plus de pointeur : rien de plus
        e = self.etape("e01")
        self.assertEqual((e["reel_s"], e["statut"]), (1200, "terminee"))
        self.assertEqual(roadmap.valider_donnees(self.lire(), "JeuTest")[0], [])

    def test_changer_d_etape_en_milieu_de_tour(self):
        self.hook("debut", "sessA", "2026-11-06T10:00:00Z")
        self.cli("demarrer", "JeuTest", "e01", maintenant="2026-11-06T10:00:00Z")
        self.cli("demarrer", "JeuTest", "e02", maintenant="2026-11-06T10:03:00Z")
        self.cli("pause", maintenant="2026-11-06T10:04:00Z")
        self.hook("fin", "sessA", "2026-11-06T10:09:00Z")
        self.assertEqual(self.etape("e01")["reel_s"], 180)
        self.assertEqual(self.etape("e02")["reel_s"], 60)

    def test_hooks_robustes(self):
        self.cli("demarrer", "JeuTest", "e01")
        for entree in ("", "pas du json", "[]", json.dumps({"session_id": "../../evil"}), json.dumps({"session_id": 5})):
            with self.subTest(entree=entree):
                for nom in ("hook-debut", "hook-fin"):
                    self.assertEqual(self.cli(nom, entree=entree), "")
        self.assertFalse((self.dossier / "evil.json").exists())
        self.assertEqual(self.tours(), [])
        # Hook de fin sans marqueur, pointeur vers une étape disparue, roadmap illisible : code 0, rien d'écrit
        self.hook("fin", "inconnue", T0)
        (self.dossier / ".claude" / "roadmap-actif.json").write_text('{"jeu": "JeuTest", "etape": "e77"}', encoding="utf-8")
        self.marqueur("sessA", "2026-11-06T09:59:00Z")
        self.hook("fin", "sessA", T0)
        (self.dossier / "jeux" / "JeuTest" / "ROADMAP.json").write_text("{", encoding="utf-8")
        self.marqueur("sessA", "2026-11-06T09:59:00Z")
        self.hook("fin", "sessA", T0)
        # Racine inexistante
        r = subprocess.run(
            [sys.executable, str(SCRIPT), "--racine", str(self.dossier / "nulle-part"), "hook-fin"],
            input=b'{"session_id": "x"}',
            capture_output=True,
            timeout=60,
        )
        self.assertEqual((r.returncode, r.stdout, r.stderr), (0, b"", b""))

def h(hhmmss):
    """Heure du 2026-11-06 en UTC : h("10:02") ou h("10:02:30")."""
    return f"2026-11-06T{hhmmss if hhmmss.count(':') == 2 else hhmmss + ':00'}Z"


def bash_du_hook():
    bash = shutil.which("bash")
    git_bash = Path(r"C:\Program Files\Git\bin\bash.exe")
    if os.name == "nt" and git_bash.exists():
        bash = str(git_bash)  # pas le bash de WSL
    return bash


class TestAttentes(BaseRoadmap):
    """Le temps où Claude attend l'utilisateur (permission, question, plan, dialogue MCP) n'est pas crédité."""

    def setUp(self):
        super().setUp()
        self.ecrire(roadmap_type())

    def evt(self, mode, session, maintenant, evenement, **champs):
        entree = dict({"session_id": session, "hook_event_name": evenement}, **champs)
        sortie = self.cli(f"hook-{mode}", entree=json.dumps(entree), maintenant=maintenant)
        self.assertEqual(sortie, "", "un hook doit rester silencieux")

    def permission(self, session, heure):
        self.evt("attente", session, heure, "PermissionRequest", tool_name="Bash")

    def apres_outil(self, session, heure, evenement="PostToolUse"):
        self.evt("reprise", session, heure, evenement, tool_name="Bash")

    def chemin(self, session="sessA"):
        return self.dossier / ".claude" / "roadmap-tours" / f"{session}.json"

    def lire_marqueur(self, session="sessA"):
        return json.loads(self.chemin(session).read_text(encoding="utf-8"))

    def ecrire_marqueur(self, contenu, session="sessA"):
        self.chemin(session).parent.mkdir(parents=True, exist_ok=True)
        self.chemin(session).write_text(json.dumps(contenu), encoding="utf-8")

    def tour_actif(self, debut="10:00"):
        self.cli("demarrer", "JeuTest", "e01", maintenant=h("09:00"))
        self.hook("debut", "sessA", h(debut))

    def test_attente_de_permission_exclue(self):
        self.tour_actif()
        self.permission("sessA", h("10:02"))
        self.assertEqual(self.lire_marqueur(), {"debut": h("10:00"), "attente_depuis": h("10:02")})
        self.apres_outil("sessA", h("10:05"))
        self.assertEqual(self.lire_marqueur(), {"debut": h("10:00"), "attentes": [{"debut": h("10:02"), "fin": h("10:05")}]})
        self.hook("fin", "sessA", h("10:10"))
        e = self.etape("e01")
        self.assertEqual(e["reel_s"], 420)
        self.assertEqual(
            e["sessions"],
            [{"debut": h("10:00"), "fin": h("10:10"), "duree_s": 420, "source": "tour", "attente_s": 180}],
        )
        self.assertFalse(self.chemin().exists())
        self.assertEqual(roadmap.valider_donnees(self.lire(), "JeuTest")[0], [])

    def test_attente_la_plus_ancienne_gardee(self):
        self.tour_actif()
        self.permission("sessA", h("10:02"))
        self.evt("attente", "sessA", h("10:03"), "Notification", notification_type="permission_prompt")
        self.assertEqual(self.lire_marqueur()["attente_depuis"], h("10:02"))

    def test_notifications_qui_ouvrent_une_attente(self):
        self.tour_actif()
        for type_ in ("permission_prompt", "elicitation_dialog", "elicitation_url_dialog", None):
            with self.subTest(type_=type_):
                self.hook("debut", "sessA", h("10:00"))
                champs = {} if type_ is None else {"notification_type": type_}
                self.evt("attente", "sessA", h("10:01"), "Notification", message="Claude a besoin de toi", **champs)
                self.assertEqual(self.lire_marqueur().get("attente_depuis"), h("10:01"))

    def test_autres_evenements_ignores(self):
        self.tour_actif()
        avant = self.chemin().read_bytes()
        cas = [
            ("Notification", {"notification_type": "idle_prompt"}),
            ("Notification", {"notification_type": "auth_success"}),
            ("Notification", {"notification_type": 5}),
            ("PreToolUse", {"tool_name": "Bash"}),
            ("PreToolUse", {"tool_name": "Edit"}),
            ("PreToolUse", {}),
            ("PostToolUse", {"tool_name": "AskUserQuestion"}),
            ("Stop", {}),
            ("x", {}),
        ]
        for evenement, champs in cas:
            with self.subTest(evenement=evenement, champs=champs):
                self.evt("attente", "sessA", h("10:01"), evenement, **champs)
                self.assertEqual(self.chemin().read_bytes(), avant)

    def test_question_et_plan_ouvrent_une_attente(self):
        self.tour_actif()
        for outil in ("AskUserQuestion", "ExitPlanMode"):
            with self.subTest(outil=outil):
                self.hook("debut", "sessA", h("10:00"))
                self.evt("attente", "sessA", h("10:01"), "PreToolUse", tool_name=outil, tool_input={})
                self.assertEqual(self.lire_marqueur().get("attente_depuis"), h("10:01"))
                self.evt("reprise", "sessA", h("10:04"), "PostToolUse", tool_name=outil)
                self.assertEqual(self.lire_marqueur()["attentes"], [{"debut": h("10:01"), "fin": h("10:04")}])

    def test_echec_d_outil_ferme_l_attente(self):
        self.tour_actif()
        self.permission("sessA", h("10:01"))
        self.apres_outil("sessA", h("10:03"), "PostToolUseFailure")
        self.assertNotIn("attente_depuis", self.lire_marqueur())
        self.hook("fin", "sessA", h("10:05"))
        self.assertEqual(self.etape("e01")["reel_s"], 180)

    def test_attente_en_cours_fermee_au_stop(self):
        # Permission refusée : aucun hook ne suit, l'attente se ferme à la fin du tour.
        self.tour_actif()
        self.permission("sessA", h("10:04"))
        self.hook("fin", "sessA", h("10:10"))
        s = self.etape("e01")["sessions"]
        self.assertEqual((s[0]["duree_s"], s[0]["attente_s"]), (240, 360))

    def test_attente_avant_le_demarrage_non_retiree(self):
        self.hook("debut", "sessA", h("10:00"))
        self.permission("sessA", h("10:01"))
        self.apres_outil("sessA", h("10:03"))
        self.cli("demarrer", "JeuTest", "e01", maintenant=h("10:05"))
        self.hook("fin", "sessA", h("10:10"))
        self.assertEqual(
            self.etape("e01")["sessions"], [{"debut": h("10:05"), "fin": h("10:10"), "duree_s": 300, "source": "tour"}]
        )

    def test_chevauchement_partiel_retire(self):
        self.hook("debut", "sessA", h("10:00"))
        self.permission("sessA", h("10:01"))
        self.cli("demarrer", "JeuTest", "e01", maintenant=h("10:02"))
        self.apres_outil("sessA", h("10:04"))
        self.hook("fin", "sessA", h("10:10"))
        s = self.etape("e01")["sessions"]
        self.assertEqual((s[0]["debut"], s[0]["duree_s"], s[0]["attente_s"]), (h("10:02"), 360, 120))

    def test_attentes_chevauchantes_comptees_une_fois(self):
        self.cli("demarrer", "JeuTest", "e01", maintenant=h("09:00"))
        attentes = [
            {"debut": h("10:01"), "fin": h("10:05")},
            {"debut": h("10:03"), "fin": h("10:06")},
            {"debut": h("10:03"), "fin": h("10:04")},
        ]
        self.ecrire_marqueur({"debut": h("10:00"), "attentes": attentes, "attente_depuis": h("10:05:30")})
        self.hook("fin", "sessA", h("10:10"))
        s = self.etape("e01")["sessions"][0]
        # Union : 10:01 -> 10:10 (attente en cours jusqu'au Stop) = 540 s ; travail : 60 s.
        self.assertEqual((s["duree_s"], s["attente_s"]), (60, 540))
        self.assertEqual(roadmap.chevauchement_s(roadmap.lire_iso(h("10:00")), roadmap.lire_iso(h("10:10")), []), 0)

    def test_attente_couvrant_tout_le_segment(self):
        self.tour_actif()
        self.permission("sessA", h("10:00"))
        self.hook("fin", "sessA", h("10:10"))
        self.assertEqual((self.etape("e01")["reel_s"], self.etape("e01")["sessions"]), (0, []))

    def test_terminer_en_milieu_de_tour_retire_les_attentes(self):
        self.tour_actif()
        self.permission("sessA", h("10:05"))
        self.apres_outil("sessA", h("10:08"))
        self.permission("sessA", h("10:15"))  # la commande terminer attend elle-même une permission
        avant = self.chemin().read_bytes()
        sortie = self.cli("terminer", "JeuTest", "e01", maintenant=h("10:20"))
        self.assertIn("Réel : 12 min", sortie)
        self.assertEqual(self.chemin().read_bytes(), avant, "le crédit en milieu de tour ne touche pas au marqueur")
        s = self.etape("e01")["sessions"][0]
        self.assertEqual((s["duree_s"], s["attente_s"]), (720, 480))

    def test_changer_d_etape_en_milieu_de_tour_retire_les_attentes(self):
        self.tour_actif()
        self.permission("sessA", h("10:02"))
        self.apres_outil("sessA", h("10:04"))
        avant = self.chemin().read_bytes()
        self.cli("demarrer", "JeuTest", "e02", maintenant=h("10:06"))
        self.assertEqual(self.chemin().read_bytes(), avant)
        self.permission("sessA", h("10:08"))
        self.apres_outil("sessA", h("10:09"))
        self.cli("pause", maintenant=h("10:12"))
        self.hook("fin", "sessA", h("10:20"))
        self.assertEqual(self.etape("e01")["sessions"][0]["duree_s"], 240)  # 10:00 -> 10:06 moins 2 min
        s = self.etape("e02")["sessions"]
        self.assertEqual((len(s), s[0]["duree_s"], s[0]["attente_s"]), (1, 300, 60))  # 10:06 -> 10:12 moins 1 min
        self.assertEqual(roadmap.valider_donnees(self.lire(), "JeuTest")[0], [])

    def test_reprise_sans_attente_ne_reecrit_pas(self):
        self.tour_actif()
        self.permission("sessA", h("10:01"))
        self.apres_outil("sessA", h("10:02"))
        avant = self.chemin().read_bytes()
        mtime = self.chemin().stat().st_mtime_ns
        self.apres_outil("sessA", h("10:03"))
        self.apres_outil("sessA", h("10:04"), "PostToolUseFailure")
        self.assertEqual((self.chemin().read_bytes(), self.chemin().stat().st_mtime_ns), (avant, mtime))
        self.assertFalse((self.dossier / ".claude" / ".roadmap.lock").exists())

    def test_attente_sans_marqueur_sans_effet(self):
        self.permission("sessA", h("10:01"))
        self.apres_outil("sessA", h("10:02"))
        self.assertFalse((self.dossier / ".claude" / "roadmap-tours").exists())
        # Marqueur d'un tour périmé (plus de 6 h) : pas d'attente ouverte.
        self.ecrire_marqueur({"debut": h("03:00")})
        self.permission("sessA", h("10:01"))
        self.assertEqual(self.lire_marqueur(), {"debut": h("03:00")})

    def test_longue_attente_ne_perime_pas_le_tour(self):
        # Dialogue laissé ouvert 7 h : le tour dure 7 h 35, mais Claude n'a travaillé que 35 min.
        self.tour_actif()
        self.permission("sessA", h("10:30"))
        # Une autre session démarre pendant l'attente : le ménage garde le tour de sessA (30 min de travail).
        self.hook("debut", "sessB", h("17:00"))
        self.assertTrue(self.chemin().exists())
        self.apres_outil("sessA", h("17:30"))
        self.hook("fin", "sessA", h("17:35"))
        e = self.etape("e01")
        self.assertEqual((e["reel_s"], e["sessions"][0]["attente_s"]), (2100, 7 * 3600))
        # Crédit en milieu de tour (terminer) après la même attente.
        self.ecrire(roadmap_type())
        self.cli("demarrer", "JeuTest", "e01", maintenant=h("09:00"))
        self.ecrire_marqueur({"debut": h("10:00"), "attentes": [{"debut": h("10:30"), "fin": h("17:30")}]})
        sortie = self.cli("terminer", "JeuTest", "e01", maintenant=h("17:31"))
        self.assertIn("Réel : 31 min", sortie)
        self.assertEqual(self.etape("e01")["reel_s"], 1860)

    def test_tour_perime_malgre_les_attentes(self):
        self.cli("demarrer", "JeuTest", "e01", maintenant=h("09:00"))
        # 6 h 01 de travail (attente de 30 min dans un tour de 6 h 31) : périmé.
        self.ecrire_marqueur({"debut": h("03:00"), "attentes": [{"debut": h("04:00"), "fin": h("04:30")}]})
        self.hook("fin", "sessA", h("09:31"))
        self.assertEqual(self.etape("e01")["reel_s"], 0)
        # Plus de 48 h écoulées, même presque entièrement en attente : périmé aussi (garde-fou).
        self.ecrire_marqueur({"debut": "2026-11-04T09:00:00Z", "attente_depuis": "2026-11-04T09:01:00Z"})
        self.hook("debut", "sessB", h("09:30"))
        self.assertFalse(self.chemin().exists())

    def test_attente_anterieure_au_tour_ignoree_partout(self):
        # attente_depuis avant le début du tour (marqueur abîmé) : ignorée par fin comme par reprise.
        self.cli("demarrer", "JeuTest", "e01", maintenant=h("09:00"))
        self.ecrire_marqueur({"debut": h("10:00"), "attente_depuis": h("09:50")})
        etat = json.loads(self.cli("etat", "JeuTest", "--json", maintenant=h("10:05")))
        self.assertIsNone(etat["attente_utilisateur_depuis"])
        self.hook("fin", "sessA", h("10:10"))
        self.assertEqual(self.etape("e01")["reel_s"], 600)

    def test_etat_suit_le_tour_le_plus_recent(self):
        # sessA (plus ancienne) attend, sessB (plus récente) travaille : le temps de l'étape court, pas d'attente.
        self.cli("demarrer", "JeuTest", "e01", maintenant=h("09:00"))
        self.ecrire_marqueur({"debut": h("10:00"), "attente_depuis": h("10:01")})
        self.ecrire_marqueur({"debut": h("10:03")}, session="sessB")
        etat = json.loads(self.cli("etat", "JeuTest", "--json", maintenant=h("10:05")))
        self.assertIsNone(etat["attente_utilisateur_depuis"])
        self.ecrire_marqueur({"debut": h("10:03"), "attente_depuis": h("10:04")}, session="sessB")
        etat = json.loads(self.cli("etat", "JeuTest", "--json", maintenant=h("10:05")))
        self.assertEqual(etat["attente_utilisateur_depuis"], h("10:04"))

    def test_reprise_attente_incoherente_abandonnee(self):
        for depuis in (h("10:30"), h("09:59"), "pas une date", 42):
            with self.subTest(depuis=depuis):
                self.ecrire_marqueur({"debut": h("10:00"), "attente_depuis": depuis})
                self.apres_outil("sessA", h("10:05"))
                self.assertEqual(self.lire_marqueur(), {"debut": h("10:00"), "attentes": []})

    def test_fin_session_supprime_seulement_ce_marqueur(self):
        self.tour_actif()
        self.hook("debut", "sessB", h("10:01"))
        self.permission("sessA", h("10:02"))
        self.evt("fin-session", "sessA", h("10:03"), "SessionEnd", reason="prompt_input_exit")
        self.assertFalse(self.chemin("sessA").exists())
        self.assertTrue(self.chemin("sessB").exists())
        self.assertEqual(self.etape("e01")["reel_s"], 0)  # rien de crédité
        self.evt("fin-session", "inconnue", h("10:03"), "SessionEnd", reason="other")
        self.assertTrue(self.chemin("sessB").exists())

    def test_marqueur_abime_sans_plantage(self):
        self.cli("demarrer", "JeuTest", "e01", maintenant=h("09:00"))
        abimes = [
            {"debut": h("10:00"), "attentes": "abc", "attente_depuis": h("10:01")},
            {"debut": h("10:00"), "attentes": [1, None, "x", {"debut": "x"}, {"debut": h("10:05"), "fin": h("10:04")},
                                                {"debut": h("10:01"), "fin": h("10:02")}]},
            {"debut": h("10:00"), "attentes": {"debut": h("10:01")}, "attente_depuis": ["x"]},
            {"debut": "pas une date", "attente_depuis": h("10:01")},
            {"debut": 5, "attentes": None},
            [1, 2],
            "texte",
        ]
        for contenu in abimes:
            with self.subTest(contenu=contenu):
                for mode, evenement in (("attente", "PermissionRequest"), ("reprise", "PostToolUse"), ("fin", "Stop")):
                    self.ecrire_marqueur(contenu)
                    self.evt(mode, "sessA", h("10:06"), evenement)
                self.evt("debut", "sessA", h("10:00"), "UserPromptSubmit")
                self.cli("etat", "JeuTest")
                self.cli("etat", "JeuTest", "--json")
        # Tours de 6 min : attente en cours valide 10:01 -> Stop (cas 1), seule attente close valide 10:01 -> 10:02
        # (cas 2), attente_depuis illisible ignorée (cas 3) ; debut illisible : rien de crédité.
        self.assertEqual([s["duree_s"] for s in self.etape("e01")["sessions"]], [60, 300, 360])
        self.assertEqual(roadmap.valider_donnees(self.lire(), "JeuTest")[0], [])
        # JSON non lisible : silencieux aussi.
        self.chemin().write_text("{ cassé", encoding="utf-8")
        self.permission("sessA", h("10:07"))
        self.apres_outil("sessA", h("10:08"))

    def test_au_plus_500_attentes(self):
        self.cli("demarrer", "JeuTest", "e01", maintenant=h("09:00"))
        attentes = [{"debut": h("10:01"), "fin": h("10:01")}] * 499 + [{"debut": h("10:02"), "fin": h("10:03")}]
        attentes += [{"debut": h("10:03"), "fin": h("10:09")}] * 100  # au-delà de 500 : ignorées
        self.ecrire_marqueur({"debut": h("10:00"), "attentes": attentes, "attente_depuis": h("10:04")})
        self.apres_outil("sessA", h("10:05"))
        m = self.lire_marqueur()
        self.assertEqual(len(m["attentes"]), 500)  # pleine : l'attente 10:04 -> 10:05 n'est pas ajoutée
        self.assertNotIn("attente_depuis", m)
        self.hook("fin", "sessA", h("10:10"))
        self.assertEqual(self.etape("e01")["reel_s"], 540)

    def test_reprises_en_parallele_ferment_une_seule_fois(self):
        self.tour_actif()
        self.permission("sessA", h("10:01"))
        env = dict(self.env, ROADMAP_MAINTENANT=h("10:02"))
        entree = json.dumps({"session_id": "sessA", "hook_event_name": "PostToolUse"}).encode("utf-8")
        procs = [
            subprocess.Popen([sys.executable, str(SCRIPT), "hook-reprise"], stdin=subprocess.PIPE, env=env)
            for _ in range(6)
        ]
        for p in procs:
            p.communicate(entree, timeout=60)
        self.assertEqual(self.lire_marqueur()["attentes"], [{"debut": h("10:01"), "fin": h("10:02")}])

    def test_validation_attente_s(self):
        d = roadmap_type()
        d["etapes"][0]["sessions"] = [{"debut": T0, "fin": T0, "duree_s": 5, "source": "tour", "attente_s": 30}]
        d["etapes"][0]["reel_s"] = 5
        self.assertEqual(roadmap.valider_donnees(d, "JeuTest")[0], [])
        for mauvais in (-1, "30", None, True):
            d["etapes"][0]["sessions"][0]["attente_s"] = mauvais
            with self.subTest(attente_s=mauvais):
                self.assertTrue(any("attente_s" in m for m in roadmap.valider_donnees(d, "JeuTest")[0]))

    def test_etat_signale_l_attente(self):
        self.tour_actif()
        etat = json.loads(self.cli("etat", "JeuTest", "--json", maintenant=h("10:02")))
        self.assertIsNone(etat["attente_utilisateur_depuis"])
        self.assertNotIn("attend l'utilisateur", self.cli("etat", "JeuTest", maintenant=h("10:02")))
        self.permission("sessA", h("10:03"))
        etat = json.loads(self.cli("etat", "JeuTest", "--json", maintenant=h("10:04")))
        self.assertEqual(etat["attente_utilisateur_depuis"], h("10:03"))
        self.assertIn("Claude attend l'utilisateur depuis", self.cli("etat", "JeuTest", maintenant=h("10:04")))


@unittest.skipUnless(bash_du_hook(), "bash absent")
class TestScriptBash(BaseRoadmap):
    """.claude/hooks/roadmap-chrono.sh, lancé sur une copie de scripts/roadmap.py dans la racine temporaire."""

    def setUp(self):
        super().setUp()
        self.ecrire(roadmap_type())
        (self.dossier / "scripts").mkdir()
        shutil.copy2(SCRIPT, self.dossier / "scripts" / "roadmap.py")
        self.bash = bash_du_hook()
        self.env_bash = dict(self.env, CLAUDE_PROJECT_DIR=str(self.dossier))
        self.marqueur_b = self.dossier / ".claude" / "roadmap-tours" / "sessB.json"

    def lancer(self, mode, heure, entree, env=None):
        env = dict(env or self.env_bash, ROADMAP_MAINTENANT=heure)
        if isinstance(entree, dict):
            entree = json.dumps(entree)
        r = subprocess.run([self.bash, str(HOOK), mode], input=entree.encode("utf-8"), capture_output=True, env=env, timeout=60)
        self.assertEqual((r.returncode, r.stdout, r.stderr), (0, b"", b""), mode)

    def test_tous_les_modes(self):
        self.cli("demarrer", "JeuTest", "e01", maintenant=h("09:00"))
        sid = {"session_id": "sessB"}
        self.lancer("debut", h("10:00"), dict(sid, hook_event_name="UserPromptSubmit", prompt="salut"))
        self.lancer("attente", h("10:00:10"), dict(sid, hook_event_name="PermissionRequest", tool_name="Bash"))
        self.assertIn("attente_depuis", self.marqueur_b.read_text(encoding="utf-8"))
        self.lancer("reprise", h("10:00:40"), dict(sid, hook_event_name="PostToolUse", tool_name="Bash"))
        self.assertNotIn("attente_depuis", self.marqueur_b.read_text(encoding="utf-8"))
        self.lancer("fin", h("10:01:40"), dict(sid, hook_event_name="Stop"))
        self.assertEqual(self.etape("e01")["reel_s"], 70)  # 100 s moins 30 s d'attente
        self.lancer("debut", h("10:02"), dict(sid, hook_event_name="UserPromptSubmit"))
        self.lancer("fin-session", h("10:03"), dict(sid, hook_event_name="SessionEnd", reason="clear"))
        self.assertFalse(self.marqueur_b.exists())
        for mode in ("autre", ""):
            self.lancer(mode, h("10:04"), "")

    def test_voie_rapide_de_reprise(self):
        # Sans marqueur, marqueur sans attente, entrée vide ou invalide : code 0, rien d'écrit.
        for entree in ("", "pas du json", '{"session_id": "../x"}', '{"session_id": "sessB"}'):
            with self.subTest(entree=entree):
                self.lancer("reprise", h("10:01"), entree)
        self.assertFalse(self.marqueur_b.parent.exists())
        self.marqueur_b.parent.mkdir(parents=True)
        self.marqueur_b.write_text('{\n  "debut": "2026-11-06T10:00:00Z"\n}\n', encoding="utf-8")
        avant = self.marqueur_b.read_bytes()
        self.lancer("reprise", h("10:01"), {"session_id": "sessB", "hook_event_name": "PostToolUse", "tool_response": "x" * 200000})
        self.assertEqual(self.marqueur_b.read_bytes(), avant)
        # Avec une attente en cours : Python est appelé et la ferme.
        self.marqueur_b.write_text('{"debut": "2026-11-06T10:00:00Z", "attente_depuis": "2026-11-06T10:00:30Z"}', encoding="utf-8")
        self.lancer("reprise", h("10:01"), {"session_id": "sessB", "hook_event_name": "PostToolUseFailure"})
        self.assertEqual(
            json.loads(self.marqueur_b.read_text(encoding="utf-8"))["attentes"], [{"debut": h("10:00:30"), "fin": h("10:01")}]
        )

    def test_reprise_sans_attente_ne_lit_pas_stdin(self):
        # Aucun marqueur n'a d'attente : le hook sort sans lire stdin (le tube reste ouvert, il ne doit pas attendre).
        self.marqueur_b.parent.mkdir(parents=True)
        self.marqueur_b.write_text('{"debut": "2026-11-06T10:00:00Z"}', encoding="utf-8")
        p = subprocess.Popen([self.bash, str(HOOK), "reprise"], stdin=subprocess.PIPE, stdout=subprocess.PIPE, env=self.env_bash)
        try:
            self.assertEqual(p.wait(timeout=30), 0)
        finally:
            p.kill()
            p.stdin.close()
            p.stdout.close()

    def test_session_id_apres_la_tete(self):
        # session_id après 4096 caractères : la tête ne suffit pas, Python lit l'entrée complète et ferme l'attente.
        self.marqueur_b.parent.mkdir(parents=True)
        self.marqueur_b.write_text('{"debut": "2026-11-06T10:00:00Z", "attente_depuis": "2026-11-06T10:00:30Z"}', encoding="utf-8")
        entree = '{"tool_response": "' + "é" * 5000 + '", "session_id": "sessB", "hook_event_name": "PostToolUse"}'
        self.lancer("reprise", h("10:01"), entree)
        self.assertEqual(
            json.loads(self.marqueur_b.read_text(encoding="utf-8"))["attentes"], [{"debut": h("10:00:30"), "fin": h("10:01")}]
        )
        # Grosse entrée de debut : lue en entier (tête + reste), le marqueur est créé.
        self.lancer("debut", h("10:02"), {"session_id": "sessC", "prompt": "x" * 300000})
        self.assertTrue((self.marqueur_b.parent / "sessC.json").exists())

    def test_cdpath_sans_effet(self):
        # Sans CLAUDE_PROJECT_DIR, chemin relatif et CDPATH défini : ni sortie, ni mauvais dossier.
        panel = self.dossier / "panel"
        (panel / ".claude" / "hooks").mkdir(parents=True)
        (panel / "scripts").mkdir()
        shutil.copy2(HOOK, panel / ".claude" / "hooks" / "roadmap-chrono.sh")
        shutil.copy2(SCRIPT, panel / "scripts" / "roadmap.py")
        leurre = self.dossier / "leurre"
        (leurre / ".claude" / "hooks").mkdir(parents=True)
        env = {k: v for k, v in self.env_bash.items() if k not in ("CLAUDE_PROJECT_DIR", "ROADMAP_RACINE")}
        env.update(CDPATH=str(leurre), ROADMAP_MAINTENANT=h("10:00"))
        r = subprocess.run(
            [self.bash, ".claude/hooks/roadmap-chrono.sh", "debut"],
            input=b'{"session_id": "sessC"}', capture_output=True, env=env, cwd=panel, timeout=60,
        )
        self.assertEqual((r.returncode, r.stdout, r.stderr), (0, b"", b""))
        self.assertTrue((panel / ".claude" / "roadmap-tours" / "sessC.json").exists())

    @unittest.skipIf(os.name == "nt", "PATH vide : sous Windows, Git Bash a besoin de son PATH")
    def test_sans_python(self):
        vide = self.dossier / "bin-vide"
        vide.mkdir()
        env = dict(self.env_bash, PATH=str(vide))
        for mode in ("debut", "attente", "reprise", "fin", "fin-session"):
            with self.subTest(mode=mode):
                self.lancer(mode, h("10:01"), '{"session_id": "sessB", "hook_event_name": "PermissionRequest"}', env)
        self.marqueur_b.parent.mkdir(parents=True)
        self.marqueur_b.write_text('{"debut": "2026-11-06T10:00:00Z", "attente_depuis": "2026-11-06T10:00:30Z"}', encoding="utf-8")
        self.lancer("reprise", h("10:01"), '{"session_id": "sessB"}', env)


class TestEcritureAtomique(BaseRoadmap):
    def test_ecriture_atomique(self):
        cible = self.dossier / "jeux" / "JeuTest" / "ROADMAP.json"
        donnees = roadmap_type()
        roadmap.ecrire_json_atomique(cible, donnees)
        self.assertEqual(json.loads(cible.read_text(encoding="utf-8")), donnees)
        self.assertEqual(sorted(p.name for p in cible.parent.iterdir()), ["ROADMAP.json"])  # pas de temporaire laissé

        # Échec pendant la sérialisation : l'ancien fichier reste intact et valide, aucun temporaire.
        avant = cible.read_bytes()
        casse = copy.deepcopy(donnees)
        casse["pas_json"] = object()
        with self.assertRaises(TypeError):
            roadmap.ecrire_json_atomique(cible, casse)
        self.assertEqual(cible.read_bytes(), avant)

        # Échec au remplacement : idem.
        original = os.replace

        def replace_en_panne(src, dst):
            raise OSError("disque plein simulé")

        os.replace = replace_en_panne
        try:
            with self.assertRaises(OSError):
                roadmap.ecrire_json_atomique(cible, roadmap_type(etapes=[]))
        finally:
            os.replace = original
        self.assertEqual(cible.read_bytes(), avant)
        self.assertEqual(sorted(p.name for p in cible.parent.iterdir()), ["ROADMAP.json"])

    def test_verrou(self):
        self.ecrire(roadmap_type())
        verrou = self.dossier / ".claude" / ".roadmap.lock"
        self.cli("demarrer", "JeuTest", "e01")
        self.assertFalse(verrou.exists(), "verrou relâché après la commande")
        # Verrou périmé (processus tué en pleine écriture) : retiré, la commande passe.
        verrou.write_text("123", encoding="utf-8")
        vieux = verrou.stat().st_mtime - 2 * roadmap.VERROU_PERIME_S
        os.utime(verrou, (vieux, vieux))
        self.cli("terminer", "JeuTest", "e01")
        self.assertFalse(verrou.exists())
        self.assertEqual(self.etape("e01")["statut"], "terminee")
        # Pris puis relâché autour d'un bloc.
        with roadmap.Verrou(roadmap.Panel(self.dossier)) as v:
            self.assertTrue(v.pris and verrou.exists())
        self.assertFalse(verrou.exists())

    def test_fichier_ecrit_par_la_cli_reste_valide(self):
        self.ecrire(roadmap_type())
        self.cli("demarrer", "JeuTest", "e01")
        self.cli("ajouter-temps", "JeuTest", "e01", "60")
        self.cli("terminer", "JeuTest", "e01")
        texte = (self.dossier / "jeux" / "JeuTest" / "ROADMAP.json").read_text(encoding="utf-8")
        self.assertTrue(texte.endswith("}\n"))
        self.assertEqual(roadmap.valider_donnees(json.loads(texte), "JeuTest"), ([], []))


if __name__ == "__main__":
    unittest.main(verbosity=2)
