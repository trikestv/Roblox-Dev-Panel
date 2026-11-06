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

    @unittest.skipUnless(shutil.which("bash"), "bash absent")
    def test_script_bash_du_hook(self):
        bash = shutil.which("bash")
        git_bash = Path(r"C:\Program Files\Git\bin\bash.exe")
        if os.name == "nt" and git_bash.exists():
            bash = str(git_bash)  # pas le bash de WSL
        self.cli("demarrer", "JeuTest", "e01", maintenant="2026-11-06T09:00:00Z")
        env = dict(self.env, CLAUDE_PROJECT_DIR=str(RACINE_PANEL))
        for mode, heure in (("debut", "2026-11-06T10:00:00Z"), ("fin", "2026-11-06T10:01:40Z")):
            env["ROADMAP_MAINTENANT"] = heure
            r = subprocess.run(
                [bash, str(HOOK), mode], input=b'{"session_id": "sessB"}', capture_output=True, env=env, timeout=60
            )
            self.assertEqual((r.returncode, r.stdout, r.stderr), (0, b"", b""), mode)
        self.assertEqual(self.etape("e01")["reel_s"], 100)
        r = subprocess.run([bash, str(HOOK), "autre"], input=b"", capture_output=True, env=env, timeout=60)
        self.assertEqual((r.returncode, r.stdout), (0, b""))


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
