# test_journal.py : tests du skill journal-projet (construire.py, preparer_pages.py, tokens_par_etape.py),
# bibliothèque standard seule.
#
# Lancement : python tests/journal/test_journal.py   (Python 3.10+)
# Chaque test travaille dans une racine de panel temporaire (--racine) : le vrai dossier jeux/ n'est jamais touché.

import copy
import hashlib
import json
import os
import re
import shutil
import subprocess
import sys
import tempfile
import unittest
from datetime import date, datetime
from pathlib import Path

RACINE_PANEL = Path(__file__).resolve().parents[2]
SKILL = RACINE_PANEL / ".claude" / "skills" / "journal-projet"
SCRIPTS = SKILL / "scripts"
sys.path.insert(0, str(SCRIPTS))

import commun as C  # noqa: E402
import construire  # noqa: E402
import preparer_pages  # noqa: E402
import tokens_par_etape as T  # noqa: E402

JEU = "JeuTest"
URL_JOURNAL = "https://claude.ai/artifact/AbCdEfGhIjKlMnOpQrStUv"
URL_ONGLET = "https://claude.ai/artifact/7quUkevK7GgYFZwsgyBahu"
URL_ONGLET2 = "https://claude.ai/code/artifact/0123abcd-4567-89ab-cdef-0123456789ab"


def journal_type() -> dict:
    return {
        "format": 1,
        "jeu": JEU,
        "url": None,
        "titre": "JeuTest, le journal de construction",
        "surtitre": "Jeu de test",
        "etat_au": "2026-11-14T02:00:00+01:00",
        "intro": "Ce que le jeu est.",
        "theme": {"accent": {"clair": "#5a3fd0", "sombre": "#a48cff"},
                  "bandes": [{"nom": "Espace", "clair": "#7a4fe0", "sombre": "#b08cff"}]},
        "chiffres": [{"valeur": "12 / 20", "libelle": "étapes faites", "source": "python scripts/roadmap.py etat JeuTest"}],
        "jeu_en_bref": {"titre": "Un jeu", "texte": ["Concept."], "cartes": [{"titre": "Une partie", "texte": "On joue."}],
                        "note": "Style néon.", "sources": ["NOTES.md, Concept"]},
        "methode": {"titre": "", "cartes": [{"titre": "Toi", "texte": "Tu décides."}], "intro_etapes": "Chaque étape :",
                    "etapes": ["**Un plan**, critiqué avant d'être suivi."], "note": "", "sources": ["CLAUDE.md"]},
        "fil": [{"du": "2026-11-05", "au": "2026-11-06", "titre": "le cœur du jeu", "points": ["Le noyau."],
                 "sources": ["CHANGELOG.md"]},
                {"du": "2026-11-01", "au": None, "titre": "la conception", "points": ["Les outils."],
                 "sources": ["commit 674cc68"]}],
        "decisions": [{"date": "2026-11-13", "sujet": "Grand hub", "choix": "Une grande map.",
                       "citation": "il faut faire une grande map", "source": "docs/DECISIONS.md"},
                      {"date": "2026-11-01", "sujet": "Caméra", "choix": "Les deux.", "source": "docs/DECISIONS.md"}],
        "a_confirmer": [{"sujet": "Boss", "texte": "il marche.", "source": "NOTES.md"}],
        "a_faire": [{"texte": "**Max Players à 30** dans les paramètres.", "source": "NOTES.md"}],
        "chantiers": {"au": "2026-11-14T01:45:00+01:00",
                      "ouverts": [{"sujet": "Hub", "texte": "en construction.", "source": "NOTES.md"}],
                      "defauts": [{"texte": "Sur PC, le menu est mal placé.", "source": "NOTES.md"},
                                  {"texte": "Sur serveur, le chargement est lent.", "source": "NOTES.md"}]},
        "fichiers": {"titre": "Où tout est rangé", "liste": [
            {"libelle": "Le jeu", "chemin": "jeux/JeuTest/", "note": "relié à Studio"},
            {"libelle": "La conception", "chemin": "docs/A.md", "note": "et `docs/B.md`"}], "note": "Rien n'est poussé."},
        "onglets": [{"cle": "feuille-de-route", "titre": "Feuille de route", "description": "Les étapes.",
                     "url": URL_ONGLET, "source": "pages/feuille-de-route/index.html", "date": "2026-11-13"}],
        "pied": "Journal tenu par Claude.",
        "cle_inconnue": {"gardee": True},
    }


PAGE_COMPLETE = """<!doctype html>
<html lang="fr">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1, viewport-fit=cover">
<base target="_blank">
<meta name="journal-projet" content="onglet">
</head>
<body>
<title>Feuille</title>
<p>Bonjour</p>
<img src="img/a.png" alt="">
</body>
</html>
"""


def sha_arbre(dossier: Path) -> dict:
    return {p.relative_to(dossier).as_posix(): hashlib.sha256(p.read_bytes()).hexdigest()
            for p in sorted(dossier.rglob("*")) if p.is_file()}


class Base(unittest.TestCase):
    def setUp(self):
        self._tmp = tempfile.TemporaryDirectory()
        self.racine = Path(self._tmp.name).resolve()
        self.jeu = self.racine / "jeux" / JEU
        self.journal = self.jeu / "journal"
        self.journal.mkdir(parents=True)
        (self.jeu / "NOTES.md").write_text("# JeuTest\n\n## Concept\nUn jeu de test\nsur deux lignes.\n\n## Boucle de jeu\n1. Jouer.\n",
                                           encoding="utf-8")

    def tearDown(self):
        self._tmp.cleanup()

    def ecrire_journal(self, data: dict) -> None:
        (self.journal / "journal.json").write_text(json.dumps(data, ensure_ascii=False, indent=2), encoding="utf-8")

    def ecrire_page(self, cle: str, texte: str = PAGE_COMPLETE, images=("img/a.png",)) -> None:
        d = self.journal / "pages" / cle
        d.mkdir(parents=True, exist_ok=True)
        (d / "index.html").write_text(texte, encoding="utf-8", newline="\n")
        for img in images:
            (d / img).parent.mkdir(parents=True, exist_ok=True)
            (d / img).write_bytes(b"\x89PNG" + img.encode())

    def lancer(self, script: str, *args, env=None, scripts_dir: Path = SCRIPTS):
        e = dict(os.environ)
        e["PYTHONIOENCODING"] = "utf-8"
        if env:
            e.update(env)
        return subprocess.run([sys.executable, str(scripts_dir / script), *args], capture_output=True, text=True,
                              encoding="utf-8", env=e, cwd=str(self.racine))

    def construire(self, *args, **kw):
        return self.lancer("construire.py", JEU, "--racine", str(self.racine), *args, **kw)

    def preparer(self, *args):
        return self.lancer("preparer_pages.py", JEU, "--racine", str(self.racine), *args)

    def erreurs(self, data: dict) -> list[str]:
        return construire.valider(data, JEU, self.jeu)


# ---------------------------------------------------------------------------------------------------------------

class TestValidation(Base):
    def test_journal_type_valide(self):
        self.assertEqual(self.erreurs(journal_type()), [])

    def test_decision_sans_date(self):
        d = journal_type()
        del d["decisions"][0]["date"]
        self.assertTrue(any("decisions[0]" in e and "date" in e for e in self.erreurs(d)))

    def test_decision_date_invalide(self):
        d = journal_type()
        d["decisions"][0]["date"] = "2026-02-30"
        self.assertTrue(any("decisions[0]" in e and "date" in e for e in self.erreurs(d)))

    def test_decision_sans_source(self):
        d = journal_type()
        d["decisions"][1]["source"] = " "
        self.assertTrue(any("decisions[1]" in e and "source" in e for e in self.erreurs(d)))

    def test_chiffre_sans_source(self):
        d = journal_type()
        del d["chiffres"][0]["source"]
        self.assertTrue(any(e.startswith("chiffres[0]") for e in self.erreurs(d)))

    def test_fil_sans_sources_ni_points(self):
        d = journal_type()
        d["fil"][0]["sources"] = []
        d["fil"][1]["points"] = []
        err = self.erreurs(d)
        self.assertTrue(any("fil[0]" in e and "sources" in e for e in err))
        self.assertTrue(any("fil[1]" in e and "points" in e for e in err))

    def test_listes_sans_source(self):
        d = journal_type()
        del d["a_confirmer"][0]["source"]
        del d["chantiers"]["defauts"][1]["texte"]
        err = self.erreurs(d)
        self.assertTrue(any(e.startswith("a_confirmer[0]") for e in err))
        self.assertTrue(any(e.startswith("chantiers.defauts[1]") for e in err))

    def test_bloc_sans_sources(self):
        d = journal_type()
        d["methode"]["sources"] = []
        self.assertTrue(any("methode" in e and "sources" in e for e in self.erreurs(d)))
        d["methode"] = {"titre": "", "cartes": [], "etapes": [], "sources": []}  # vide : pas de source exigée
        self.assertEqual(self.erreurs(d), [])

    def test_cle_onglet_invalide(self):
        for cle in ("Feuille_de_route", "-x", "", "a" * 41, "projet"):
            d = journal_type()
            d["onglets"][0]["cle"] = cle
            self.assertTrue(any("onglets[0]" in e and "cle" in e for e in self.erreurs(d)), cle)

    def test_cle_onglet_en_double(self):
        d = journal_type()
        d["onglets"].append(copy.deepcopy(d["onglets"][0]))
        self.assertTrue(any("onglets[1]" in e and "double" in e for e in self.erreurs(d)))

    def test_source_hors_du_jeu(self):
        for source in ("../../Autre/page.html", "../../../etc/passwd", "/etc/passwd", "C:\\pages\\x.html", ""):
            d = journal_type()
            d["onglets"][0]["source"] = source
            self.assertTrue(any("onglets[0]" in e and "source" in e for e in self.erreurs(d)), source)
        d = journal_type()
        d["onglets"][0]["source"] = "../docs/maquette.html"  # ailleurs dans le jeu : accepté
        self.assertEqual(self.erreurs(d), [])

    def test_url_onglet(self):
        d = journal_type()
        d["onglets"][0]["url"] = "https://example.com/artifact/abc"
        self.assertTrue(any("onglets[0]" in e and "url" in e for e in self.erreurs(d)))
        d["onglets"][0]["url"] = URL_ONGLET2
        self.assertEqual(self.erreurs(d), [])

    def test_identifiant_de_modele(self):
        # Identifiants écrits en morceaux : ce fichier versionné n'en contient aucun en clair.
        for texte in ("Claude Op" + "us 5.5", "Des Fa" + "ble 5.2", "claude-son" + "net-4-5", "Hai" + "ku 4"):
            d = journal_type()
            d["methode"]["cartes"][0]["texte"] = texte
            self.assertTrue(any("identifiant de modèle" in e for e in self.erreurs(d)), texte)
        self.assertEqual(C.modeles_dans("data:image/jpeg;base64,xOPus8AAA Claude et des agents Claude"), [])
        # Espace insécable (U+00A0) et fine insécable (U+202F) entre le nom et le numéro : refusés aussi.
        for sep in ("\u00a0", "\u202f", "\u2011"):
            texte = "Claude Op" + "us" + sep + "5.5"
            self.assertEqual(len(C.modeles_dans(texte)), 1, repr(sep))
            d = journal_type()
            d["pied"] = texte
            self.assertTrue(any("identifiant de modèle" in e for e in self.erreurs(d)), repr(sep))
        self.assertEqual(len(C.modeles_dans("claude" + "\u00a0opus" + "\u00a05")), 1)

    def test_couleurs_dates_jeu(self):
        d = journal_type()
        d["theme"]["accent"]["clair"] = "#12345"
        d["etat_au"] = "2026-11-14T02:00:00"  # sans décalage horaire
        d["jeu"] = "Autre"
        err = self.erreurs(d)
        self.assertTrue(any("theme.accent.clair" in e for e in err))
        self.assertTrue(any("etat_au" in e for e in err))
        self.assertTrue(any("« jeu »" in e for e in err))

    def test_cli_erreur_rien_genere(self):
        d = journal_type()
        del d["decisions"][0]["source"]
        self.ecrire_journal(d)
        r = self.construire()
        self.assertEqual(r.returncode, 1)
        self.assertIn("rien n'est généré", r.stderr)
        self.assertFalse((self.journal / "index.html").exists())
        self.assertEqual(self.construire("--verifier").returncode, 1)


# ---------------------------------------------------------------------------------------------------------------

class TestRendu(Base):
    def generer(self, data: dict) -> str:
        self.ecrire_journal(data)
        r = self.construire()
        self.assertEqual(r.returncode, 0, r.stderr)
        return (self.journal / "index.html").read_text(encoding="utf-8")

    def test_page_principale(self):
        self.ecrire_page("feuille-de-route")
        page = self.generer(journal_type())
        self.assertTrue(page.startswith("<title>Journal JeuTest</title>\n"))
        self.assertIsNone(re.search(r"<!doctype|<html[\s>]|<head[\s>]|<body[\s>]", page, re.I))
        self.assertEqual(construire.verifier_equilibre(page), [])
        # Heures et dates en espaces insécables (jamais coupées en fin de ligne sur téléphone).
        self.assertIn("état au 14\u00a0novembre 2026, 2\u00a0h", page)
        self.assertIn("Jeu de test · état au 14 novembre 2026, 2 h", page.replace("\u00a0", " "))
        self.assertIn('role="tablist"', page)
        self.assertIn('data-cle="feuille-de-route"', page)
        self.assertIn('id="panneau-feuille-de-route"', page)
        self.assertIn('data-src="pages/feuille-de-route/index.html"', page)
        self.assertIn(f'<a href="{URL_ONGLET}" target="_blank" rel="noopener">Ouvrir la page seule</a>', page)
        self.assertIn("L'aperçu ne s'affiche pas ici", page)
        self.assertIn("history.replaceState", page)
        self.assertIn("ResizeObserver", page)
        self.assertIn('@media (prefers-color-scheme: dark)', page)
        self.assertIn(':root:not([data-theme="light"])', page)
        self.assertIn(':root[data-theme="dark"]', page)
        self.assertIn("--bande-1: #7a4fe0;", page)
        self.assertIn("--accent: #a48cff; --bande-1: #b08cff;", page)
        # Ordre des sections, comme le journal de référence.
        ordre = ["Le jeu", "La méthode", "Le fil de la construction", "Tes décisions", "À confirmer",
                 "Ce qui t'attend", "En ce moment", "Où sont les choses"]
        positions = [page.index(f'<section aria-label="{x}">') for x in ordre]
        self.assertEqual(positions, sorted(positions))
        self.assertLess(page.index("<footer>"), page.index('id="panneau-feuille-de-route"') + 10**6)
        # Fil trié, dates en français ; décisions triées ; citation entre guillemets.
        self.assertLess(page.index("1er novembre : la conception"), page.index("5 et 6 novembre : le cœur du jeu"))
        self.assertLess(page.index('<td class="date">1 nov.</td>'), page.index('<td class="date">13 nov.</td>'))
        self.assertIn("«\u00a0il faut faire une grande map\u00a0»", page)
        self.assertIn("<th>Date</th><th>Sujet</th><th>Ton choix</th>", page)
        self.assertIn("Les chantiers ouverts le 14\u00a0novembre à 1\u00a0h\u00a045", page)
        self.assertIn("Deux défauts connus restent à corriger : sur PC, le menu est mal placé ; "
                      "sur serveur, le chargement est lent.", page)
        self.assertIn("<b>Boss</b> : il marche.", page)
        self.assertIn("<b>Max Players à 30</b> dans les paramètres.", page)
        self.assertIn("<b>Le jeu</b> : <code>jeux/JeuTest/</code>, relié à Studio.", page)
        self.assertIn("<b>La conception</b> : <code>docs/A.md</code> et <code>docs/B.md</code>.", page)
        self.assertIn('<div class="chiffre"><b>12 / 20</b><span>étapes faites</span></div>', page)
        self.assertIn("Journal tenu par Claude.", page)

    def test_echappement_texte_riche(self):
        d = journal_type()
        d["intro"] = "<script>alert(1)</script> & <b>brut</b> **gras** et `x < y`"
        d["decisions"][0]["choix"] = '"><img src=x onerror=alert(1)>'
        page = self.generer(d)
        self.assertNotIn("<script>alert", page)
        self.assertNotIn("<img src=x", page)
        self.assertNotIn("<b>brut</b>", page)
        self.assertIn("&lt;script&gt;alert(1)&lt;/script&gt; &amp; &lt;b&gt;brut&lt;/b&gt; <b>gras</b> et "
                      "<code>x &lt; y</code>", page)
        self.assertEqual(construire.verifier_equilibre(page), [])

    def test_riche(self):
        self.assertEqual(construire.riche("**a `b` c**"), "<b>a <code>b</code> c</b>")
        self.assertEqual(construire.riche("`**pas gras**`"), "<code>**pas gras**</code>")
        self.assertEqual(construire.riche("2 ** 3 et *x*"), "2 ** 3 et *x*")
        self.assertEqual(construire.riche("[lien](http://x) <i>"), "[lien](http://x) &lt;i&gt;")

    def test_dates_et_heures(self):
        d = date.fromisoformat
        self.assertEqual(C.plage_fr(d("2026-11-01"), None), "1er novembre")
        self.assertEqual(C.plage_fr(d("2026-11-05"), d("2026-11-06")), "5 et 6 novembre")
        self.assertEqual(C.plage_fr(d("2026-11-05"), d("2026-11-08")), "Du 5 au 8 novembre")
        self.assertEqual(C.plage_fr(d("2026-10-31"), d("2026-11-01")), "31 octobre et 1er novembre")
        self.assertEqual(C.plage_fr(d("2026-10-28"), d("2026-11-02")), "Du 28 octobre au 2 novembre")
        self.assertEqual(C.plage_fr(d("2026-12-31"), d("2027-01-01")), "31 décembre 2026 et 1er janvier 2027")
        self.assertEqual(C.date_courte(d("2026-11-01")), "1 nov.")
        self.assertEqual(C.date_courte(d("2026-02-14")), "14 févr.")
        self.assertEqual(C.heure_fr(2, 0), "2 h")
        self.assertEqual(C.heure_fr(1, 45), "1 h 45")
        self.assertEqual(C.heure_fr(14, 5), "14 h 05")
        self.assertEqual(C.instant_fr(C.lire_instant("2026-11-14T02:00:00+01:00")), "14 novembre 2026, 2 h")
        self.assertEqual(C.instant_fr(C.lire_instant("2026-08-01T01:45:00+02:00")), "1er août 2026, 1 h 45")
        self.assertIsNone(C.lire_instant("2026-11-14T02:00:00", offset_exige=True))
        self.assertIsNotNone(C.lire_instant("2026-11-14T02:00:00.123Z", offset_exige=True))

    def test_sections_vides(self):
        d = {"format": 1, "jeu": JEU, "url": None, "titre": "T", "etat_au": "2026-11-14T02:00:00+01:00"}
        page = self.generer(d)
        self.assertEqual(page.count("Rien pour l'instant."), 8)
        self.assertNotIn('class="chiffres"', page)
        self.assertNotIn('class="mondes"', page)
        self.assertIn("État au 14 novembre 2026, 2 h", page.replace("\u00a0", " "))
        self.assertIn('data-cle="projet"', page)
        self.assertEqual(construire.verifier_equilibre(page), [])

    def test_sortie(self):
        self.ecrire_journal(journal_type())
        sortie = self.racine / "apercu"
        r = self.construire("--sortie", str(sortie))
        self.assertEqual(r.returncode, 0, r.stderr)
        self.assertTrue((sortie / "index.html").is_file())
        self.assertFalse((self.journal / "index.html").exists())
        self.assertIn("pages/feuille-de-route/index.html absent", r.stdout)

    def test_equilibre(self):
        self.assertEqual(construire.verifier_equilibre("<div><p>a<br>b</p><img src=x></div>"), [])
        self.assertTrue(construire.verifier_equilibre("<div><p>a</div>"))
        self.assertTrue(construire.verifier_equilibre("<section><div></section>"))
        self.assertTrue(construire.verifier_equilibre("<div>a</div></p>"))
        self.assertTrue(construire.verifier_equilibre("<main><div>"))

    def test_gabarit_desequilibre(self):
        copie = self.racine / ".claude" / "skills" / "journal-projet"
        shutil.copytree(SKILL / "scripts", copie / "scripts", ignore=shutil.ignore_patterns("__pycache__"))
        shutil.copytree(SKILL / "gabarit", copie / "gabarit")
        g = copie / "gabarit" / "journal.html"
        g.write_text(g.read_text(encoding="utf-8").replace("<main class=\"gouttiere\">",
                                                           "<main class=\"gouttiere\"><div>"), encoding="utf-8")
        self.ecrire_journal(journal_type())
        r = self.lancer("construire.py", JEU, "--racine", str(self.racine), scripts_dir=copie / "scripts")
        self.assertEqual(r.returncode, 1)
        self.assertIn("balises", r.stderr)
        self.assertFalse((self.journal / "index.html").exists())


# ---------------------------------------------------------------------------------------------------------------

class TestGabaritEtCli(Base):
    def test_gabarit_cadre(self):
        g = C.GABARIT.read_text(encoding="utf-8")
        self.assertIn('role="tablist" aria-label="Pages du journal"', g)
        self.assertIn("doc.documentElement.getBoundingClientRect().height", g)
        self.assertNotIn("doc.body.getBoundingClientRect", g)
        self.assertIn('meta[name="journal-projet"]', g)
        self.assertIn('ev.key === "Home"', g)
        # Une page arrivée après le délai de repli est montrée.
        self.assertRegex(g, r"cadre\.hidden = false;\s*repli\.hidden = true;")

    def test_sortie_coupee(self):
        code = ("import sys; sys.path.insert(0, %r); import commun as C\n"
                "def m():\n    for i in range(200000):\n        print('ligne', i)\n    return 0\n"
                "raise SystemExit(C.lancer(m))\n") % str(SCRIPTS)
        proc = subprocess.Popen([sys.executable, "-c", code], stdout=subprocess.PIPE, stderr=subprocess.PIPE)
        proc.stdout.readline()
        proc.stdout.close()
        err = proc.stderr.read().decode("utf-8", "replace")
        proc.stderr.close()
        self.assertEqual(proc.wait(timeout=60), 0, err)
        self.assertNotIn("Traceback", err)


class TestInitialiser(Base):
    def test_squelette_depuis_notes(self):
        r = self.construire("--initialiser")
        self.assertEqual(r.returncode, 0, r.stderr)
        data = C.lire_json(self.journal / "journal.json")
        self.assertEqual(data["jeu"], JEU)
        self.assertIsNone(data["url"])
        self.assertEqual(data["titre"], "JeuTest, le journal de construction")
        self.assertEqual(data["jeu_en_bref"]["texte"], ["Un jeu de test sur deux lignes."])
        self.assertEqual(data["decisions"], [])
        self.assertEqual(data["onglets"], [])
        self.assertIsNotNone(C.lire_instant(data["etat_au"], offset_exige=True))
        self.assertEqual(construire.valider(data, JEU, self.jeu), [])
        self.assertEqual(self.construire().returncode, 0)
        # Pas d'écrasement.
        r2 = self.construire("--initialiser")
        self.assertEqual(r2.returncode, 1)
        self.assertIn("existe déjà", r2.stderr)

    def test_concept_deduit_et_marqueurs(self):
        (self.jeu / "NOTES.md").write_text("# Importe\n\n## Concept (déduit)\n\nUn simulateur de pêche où le joueur "
                                           "vend ses prises.\n\n## Systèmes\nx\n", encoding="utf-8")
        r = self.construire("--initialiser")
        self.assertEqual(r.returncode, 0, r.stderr)
        data = C.lire_json(self.journal / "journal.json")
        self.assertEqual(data["jeu_en_bref"]["texte"], ["Un simulateur de pêche où le joueur vend ses prises."])
        self.assertEqual(data["jeu_en_bref"]["sources"], ["NOTES.md, section Concept (déduit)"])
        for corps in ("À définir", "_À définir._", "…", "En 2 ou 3 phrases : ce que fait le joueur, où, et pourquoi "
                      "c'est amusant. Public visé."):
            (self.journal / "journal.json").unlink()
            (self.jeu / "NOTES.md").write_text(f"# Neuf\n\n## Concept\n{corps}\n\n## Boucle de jeu\n1. x\n",
                                               encoding="utf-8")
            r = self.construire("--initialiser")
            self.assertEqual(r.returncode, 0, r.stderr)
            self.assertIn("concept introuvable", r.stdout, corps)
            data = C.lire_json(self.journal / "journal.json")
            self.assertEqual(data["jeu_en_bref"]["texte"], [], corps)
            self.assertEqual(data["jeu_en_bref"]["sources"], [], corps)

    def test_import_en_cours(self):
        (self.jeu / "NOTES.md").write_text("# JeuTest\n\nImport : en cours : dossier créé.\n", encoding="utf-8")
        r = self.construire("--initialiser")
        self.assertEqual(r.returncode, 1)
        self.assertFalse((self.journal / "journal.json").exists())


# ---------------------------------------------------------------------------------------------------------------

class TestPublication(Base):
    def preparer_jeu(self, url=None):
        d = journal_type()
        d["url"] = url
        d["onglets"].append({"cle": "hub", "titre": "Hub", "description": "", "url": URL_ONGLET2,
                             "source": "pages/hub/index.html"})
        self.ecrire_journal(d)
        self.ecrire_page("feuille-de-route")
        self.ecrire_page("hub", images=("img/a.png", "img/sous/b.jpg"))
        self.ecrire_page("ancien", images=("img/z.png",))  # onglet retiré de journal.json : jamais publié
        self.assertEqual(self.construire().returncode, 0)

    def publication(self):
        r = self.construire("--publication")
        self.assertEqual(r.returncode, 0, r.stderr)
        return json.loads(r.stdout), r.stderr

    def test_sans_manifeste(self):
        self.preparer_jeu()
        p, err = self.publication()
        self.assertEqual(p["file_path"], "jeux/JeuTest/journal/index.html")
        self.assertEqual(p["root"], "jeux/JeuTest/journal")
        self.assertEqual(p["files"], ["pages/feuille-de-route/img/a.png", "pages/feuille-de-route/index.html",
                                      "pages/hub/img/a.png", "pages/hub/img/sous/b.jpg", "pages/hub/index.html"])
        self.assertEqual(p["supprimes"], [])
        self.assertIsNone(p["url"])
        self.assertEqual(p["title"], "Journal JeuTest")
        self.assertEqual(p["icon"], "book")
        self.assertIn("image(s) nouvelle(s) ou modifiée(s)", err)

    def test_index_perime(self):
        self.preparer_jeu()
        d = C.lire_json(self.journal / "journal.json")
        d["intro"] = "Autre intro."
        self.ecrire_journal(d)
        r = self.construire("--publication")
        self.assertEqual(r.returncode, 1)
        self.assertIn("pas à jour", r.stderr)

    def test_marquer_puis_changements(self):
        self.preparer_jeu()
        r = self.construire("--marquer-publie", URL_JOURNAL)
        self.assertEqual(r.returncode, 0, r.stderr)
        self.assertEqual(C.lire_json(self.journal / "journal.json")["url"], URL_JOURNAL)
        m = C.lire_json(self.journal / "manifeste.json")
        self.assertEqual(m["url"], URL_JOURNAL)
        self.assertIn("index.html", m["fichiers"])
        self.assertIn("pages/hub/img/sous/b.jpg", m["fichiers"])
        self.assertNotIn("pages/ancien/index.html", m["fichiers"])
        p, _ = self.publication()
        self.assertEqual((p["files"], p["supprimes"], p["url"]), ([], [], URL_JOURNAL))
        self.assertNotIn("icon", p)
        # Une image modifiée, une image supprimée.
        (self.journal / "pages/hub/img/a.png").write_bytes(b"autre")
        (self.journal / "pages/hub/img/sous/b.jpg").unlink()
        p, _ = self.publication()
        self.assertEqual(p["files"], ["pages/hub/img/a.png"])
        self.assertEqual(p["supprimes"], ["pages/hub/img/sous/b.jpg"])
        # Onglet retiré : ses fichiers deviennent des suppressions.
        d = C.lire_json(self.journal / "journal.json")
        d["onglets"] = d["onglets"][:1]
        self.ecrire_journal(d)
        self.assertEqual(self.construire().returncode, 0)
        p, _ = self.publication()
        self.assertEqual(p["supprimes"], ["pages/hub/img/a.png", "pages/hub/img/sous/b.jpg", "pages/hub/index.html"])

    def test_marquer_autre_url(self):
        self.preparer_jeu(url=URL_JOURNAL)
        autre = "https://claude.ai/artifact/ZZZZZZZZZZZZZZZZZZZZZZ"
        r = self.construire("--marquer-publie", autre)
        self.assertEqual(r.returncode, 1)
        self.assertFalse((self.journal / "manifeste.json").exists())
        self.assertEqual(C.lire_json(self.journal / "journal.json")["url"], URL_JOURNAL)
        r = self.construire("--marquer-publie", autre, "--forcer")
        self.assertEqual(r.returncode, 0, r.stderr)
        self.assertEqual(C.lire_json(self.journal / "journal.json")["url"], autre)
        self.assertEqual(self.construire("--marquer-publie", "pas-une-url").returncode, 1)


# ---------------------------------------------------------------------------------------------------------------

class TestPreparerPages(Base):
    def journal_onglet(self, source: str, cle: str = "maquette"):
        d = journal_type()
        d["onglets"] = [{"cle": cle, "titre": "Maquette", "description": "", "url": URL_ONGLET, "source": source}]
        self.ecrire_journal(d)

    def test_enveloppe_et_fichiers_joints(self):
        docs = self.jeu / "docs"
        (docs / "img").mkdir(parents=True)
        (docs / "fonts").mkdir()
        (docs / "js").mkdir()
        for f in ("img/a.png", "img/b 1.png", "img/c.png", "img/d.jpg", "img/e.webp", "fonts/f.woff2", "img/g.png"):
            (docs / f).write_bytes(f.encode())
        (docs / "style.css").write_text("@font-face { src: url(fonts/f.woff2) }\n.x { background: url('img/e.webp') }",
                                        encoding="utf-8")
        (docs / "js/app.js").write_text('const IMAGES = ["img/g.png"]; // via un script', encoding="utf-8")
        (docs / "maquette.html").write_text(
            '<title>Maquette</title>\n<link rel="stylesheet" href="style.css">\n'
            '<link rel="stylesheet" href="https://fonts.googleapis.com/css2?family=Inter">\n'
            '<img src="img/a.png" srcset="img/b%201.png 1x, img/c.png 2x" alt="">\n'
            '<div style="background:url(&quot;img/d.jpg&quot;)">x</div>\n'
            '<a href="autre.html">lien</a> <img src="data:image/png;base64,AAAA"> <img src="https://x.y/z.png">\n'
            '<script src="js/app.js"></script>\n', encoding="utf-8")
        self.journal_onglet("../docs/maquette.html")
        r = self.preparer()
        self.assertEqual(r.returncode, 0, r.stderr)
        dest = self.journal / "pages" / "maquette"
        page = (dest / "index.html").read_text(encoding="utf-8")
        self.assertTrue(page.startswith('<!doctype html>\n<html lang="fr">\n<head>\n<meta charset="utf-8">\n'
                                        '<meta name="viewport" content="width=device-width, initial-scale=1, '
                                        'viewport-fit=cover">\n<base target="_blank">\n'))
        self.assertIn("<body>\n<title>Maquette</title>", page)
        self.assertTrue(page.endswith("</body>\n</html>\n"))
        for f in ("style.css", "img/a.png", "img/b 1.png", "img/c.png", "img/d.jpg", "img/e.webp", "fonts/f.woff2",
                  "js/app.js", "img/g.png"):
            self.assertTrue((dest / f).is_file(), f)
        self.assertFalse((dest / "autre.html").exists())
        # Seconde exécution : aucun octet changé.
        avant = sha_arbre(dest)
        mtime = (dest / "index.html").stat().st_mtime_ns
        r2 = self.preparer()
        self.assertEqual(r2.returncode, 0, r2.stderr)
        self.assertEqual(sha_arbre(dest), avant)
        self.assertEqual((dest / "index.html").stat().st_mtime_ns, mtime)
        self.assertIn("inchangée", r2.stdout)

    def test_page_deja_prete_sur_place(self):
        self.ecrire_page("maquette")
        self.journal_onglet("pages/maquette/index.html")
        avant = sha_arbre(self.journal / "pages")
        r = self.preparer()
        self.assertEqual(r.returncode, 0, r.stderr)
        self.assertIn("sur place", r.stdout)
        self.assertEqual(sha_arbre(self.journal / "pages"), avant)

    def test_complete_sans_dupliquer(self):
        page = ('<!DOCTYPE html>\n<html>\n<head>\n<meta name=viewport content="width=device-width">\n'
                "<title>x</title>\n</head>\n<body><p>x</p></body>\n</html>\n")
        self.ecrire_page("maquette", page, images=())
        self.journal_onglet("pages/maquette/index.html")
        self.assertEqual(self.preparer().returncode, 0)
        texte = (self.journal / "pages/maquette/index.html").read_text(encoding="utf-8")
        self.assertEqual(texte.lower().count("<base"), 1)
        self.assertEqual(texte.lower().count("charset"), 1)
        self.assertEqual(texte.lower().count("viewport"), 1)
        self.assertIn('<html lang="fr">', texte)
        avant = sha_arbre(self.journal / "pages")
        self.assertEqual(self.preparer().returncode, 0)
        self.assertEqual(sha_arbre(self.journal / "pages"), avant)
        # La fonction seule : idempotente.
        une = preparer_pages.preparer_html("<p>x</p>")
        self.assertEqual(preparer_pages.preparer_html(une), une)

    def test_source_manquante(self):
        self.journal_onglet("pages/maquette/index.html")
        r = self.preparer()
        self.assertEqual(r.returncode, 1)
        self.assertIn(f"source manquante : relis-la depuis {URL_ONGLET} (outil Artifact, action read, paths) "
                      "dans jeux/JeuTest/journal/pages/maquette/index.html, puis relance", r.stderr)

    def test_fichier_joint_manquant(self):
        self.ecrire_page("maquette", images=())
        self.journal_onglet("pages/maquette/index.html")
        r = self.preparer()
        self.assertEqual(r.returncode, 1)
        self.assertIn("source manquante : relis-la depuis", r.stderr)
        self.assertIn("dans jeux/JeuTest/journal/pages/maquette/img/a.png, puis relance", r.stderr)

    def test_cle_inconnue(self):
        self.journal_onglet("pages/maquette/index.html")
        r = self.preparer("--cle", "absente")
        self.assertEqual(r.returncode, 1)

    def test_refuse_identifiant_de_modele(self):
        # Identifiants écrits en morceaux : ce fichier versionné n'en contient aucun en clair.
        self.ecrire_page("maquette", PAGE_COMPLETE.replace("Bonjour", "Fait par Claude Op" + "us 5.5"))
        self.journal_onglet("pages/maquette/index.html")
        r = self.preparer()
        self.assertEqual(r.returncode, 1)
        self.assertIn("pages/maquette/index.html, ligne 11 : identifiant de modèle", r.stderr)
        # construire.py refuse aussi une copie qui en contient (validation, --verifier, --publication).
        for args in ((), ("--verifier",), ("--publication",)):
            r = self.construire(*args)
            self.assertEqual(r.returncode, 1, args)
            self.assertIn("pages/maquette/index.html, ligne 11 : identifiant de modèle", r.stderr)
        # Dans un fichier joint (data.js) aussi.
        self.ecrire_page("maquette", PAGE_COMPLETE.replace('<img src="img/a.png" alt="">',
                                                           '<script src="data.js"></script>'), images=())
        (self.journal / "pages/maquette/data.js").write_text('var A = 1;\nvar B = "Hai' + 'ku\u00a04";\n',
                                                             encoding="utf-8")
        r = self.preparer()
        self.assertEqual(r.returncode, 1)
        self.assertIn("pages/maquette/data.js, ligne 2", r.stderr)

    def test_structure_lue_par_html_parser(self):
        P = preparer_pages.preparer_html
        # Une chaîne « <html> » dans un script n'est pas une balise : la page sans doctype est enveloppée.
        src = '<title>T</title>\n<script>var s = "<html><body>" + x + "</body></html>";</script>'
        out = P(src)
        self.assertTrue(out.startswith('<!doctype html>\n<html lang="fr">\n<head>\n<meta charset="utf-8">'))
        self.assertIn('<script>var s = "<html><body>" + x + "</body></html>";</script>', out)
        # Avec doctype, sans <head> ni <html> : rien n'est injecté dans le script.
        src = ('<!doctype html><title>T</title><script>var d = "<!doctype html><html><head><meta charset=utf-8>'
               '</head><body>" + 1;</script><p>x</p>')
        out = P(src)
        self.assertIn('<script>var d = "<!doctype html><html><head><meta charset=utf-8></head><body>" + 1;</script>', out)
        self.assertIn('<!doctype html>\n<html lang="fr">\n<head>\n<meta charset="utf-8">', out)
        self.assertTrue(out.endswith("</html>\n"))
        self.assertEqual(construire.verifier_equilibre(out), [])
        # <base href> sans target : target="_blank" ajouté, pas de second <base>.
        out = P('<!doctype html>\n<html lang="fr">\n<head>\n<meta charset="utf-8">\n<base href="./">\n</head>'
                '<body>x</body></html>')
        self.assertIn('<base href="./" target="_blank">', out)
        self.assertEqual(out.lower().count("<base"), 1)
        # Commentaire avant le doctype : pas de second doctype.
        out = P('<!-- généré -->\n<!doctype html>\n<html><head><title>x</title></head><body>y</body></html>')
        self.assertEqual(out.lower().count("<!doctype"), 1)
        # « <head> » dans un commentaire : les métas vont dans le vrai <head>.
        out = P('<!doctype html>\n<html>\n<!-- <head> commentaire -->\n<head><title>D</title></head><body>d</body></html>')
        self.assertIn('<!-- <head> commentaire -->\n<head>\n<meta charset="utf-8">', out)
        # Toutes ces sorties sont stables et portent le marqueur.
        for src in ('<p>x</p>', '<!doctype html><title>A</title><p>a</p>', out):
            une = P(src)
            self.assertEqual(P(une), une)
            self.assertIn('<meta name="journal-projet" content="onglet">', une)
            self.assertIn('<html lang="fr">', une)
            self.assertEqual(construire.verifier_equilibre(une), [])

    def test_fichiers_plus_references_retires(self):
        docs = self.jeu / "docs"
        (docs / "img").mkdir(parents=True)
        for f in ("a.png", "d.png"):
            (docs / "img" / f).write_bytes(b"\x89PNG" + f.encode())
        page = '<title>M</title>\n<img src="img/a.png">\n<div style="background-image:url(img/d.png)">x</div>\n'
        (docs / "m.html").write_text(page, encoding="utf-8")
        self.journal_onglet("../docs/m.html")
        self.assertEqual(self.preparer().returncode, 0)
        dest = self.journal / "pages" / "maquette"
        self.assertTrue((dest / "img/d.png").is_file())
        self.assertEqual(self.construire().returncode, 0)
        r = self.construire("--marquer-publie", URL_JOURNAL)
        self.assertEqual(r.returncode, 0, r.stderr)
        (docs / "m.html").write_text(page.replace('<div style="background-image:url(img/d.png)">x</div>\n', ""),
                                     encoding="utf-8")
        r = self.preparer()
        self.assertEqual(r.returncode, 0, r.stderr)
        self.assertIn("1 fichier(s) qui ne sont plus référencés retiré(s)", r.stdout)
        self.assertFalse((dest / "img/d.png").exists())
        self.assertTrue((dest / "img/a.png").is_file())
        r = self.construire("--publication")
        self.assertEqual(r.returncode, 0, r.stderr)
        self.assertEqual(json.loads(r.stdout)["supprimes"], ["pages/maquette/img/d.png"])

    def test_source_sur_place_fichier_orphelin_signale(self):
        self.ecrire_page("maquette", images=("img/a.png", "img/vieux.png"))
        self.journal_onglet("pages/maquette/index.html")
        r = self.preparer()
        self.assertEqual(r.returncode, 0, r.stderr)
        self.assertIn("img/vieux.png", r.stdout)
        self.assertTrue((self.journal / "pages/maquette/img/vieux.png").is_file())

    @unittest.skipIf(os.name == "nt", "liens symboliques : droits d'administrateur sous Windows")
    def test_lien_symbolique_hors_du_jeu(self):
        dehors = self.racine / "dehors"
        dehors.mkdir()
        (dehors / "secret.html").write_text("<p>secret</p>", encoding="utf-8")
        (self.jeu / "docs").mkdir()
        os.symlink(dehors, self.jeu / "docs" / "lien")
        self.journal_onglet("../docs/lien/secret.html")
        self.assertTrue(any("source" in e for e in self.erreurs(C.lire_json(self.journal / "journal.json"))))
        self.assertEqual(self.preparer().returncode, 1)
        self.assertFalse((self.journal / "pages" / "maquette").exists())
        # Fichier joint par un lien symbolique : refusé aussi.
        page = PAGE_COMPLETE.replace('<img src="img/a.png" alt="">', '<img src="lien/x.png" alt="">')
        self.ecrire_page("maquette", page, images=())
        (dehors / "x.png").write_bytes(b"\x89PNG")
        os.symlink(dehors, self.journal / "pages" / "maquette" / "lien")
        self.journal_onglet("pages/maquette/index.html")
        r = self.preparer()
        self.assertEqual(r.returncode, 1)
        self.assertIn("sort du dossier de la page", r.stderr)

    def test_copie_non_preparee_refusee_a_la_publication(self):
        self.ecrire_page("maquette", PAGE_COMPLETE.replace('<meta name="journal-projet" content="onglet">\n', ""))
        self.journal_onglet("pages/maquette/index.html")
        r = self.construire()
        self.assertEqual(r.returncode, 0, r.stderr)
        self.assertIn("pas encore préparée", r.stdout)
        r = self.construire("--publication")
        self.assertEqual(r.returncode, 1)
        self.assertIn("marqueur journal-projet absent", r.stderr)
        self.assertEqual(self.preparer().returncode, 0)
        self.assertEqual(self.construire("--publication").returncode, 0)


# ---------------------------------------------------------------------------------------------------------------

SECRET = "SECRET-CONTENU-42"


def entree(id_msg, ts, usage, cwd="/x", request=None, sans_id=False):
    msg = {"role": "assistant", "content": [{"type": "text", "text": SECRET}],
           "usage": {"input_tokens": usage[0], "cache_creation_input_tokens": usage[1],
                     "cache_read_input_tokens": usage[2], "output_tokens": usage[3]}}
    if not sans_id:
        msg["id"] = id_msg
    d = {"type": "assistant", "timestamp": ts, "cwd": cwd, "uuid": f"u-{id_msg}-{ts}", "message": msg}
    if request:
        d["requestId"] = request
    return json.dumps(d)


def ecrire_lignes(f: Path, lignes):
    f.parent.mkdir(parents=True, exist_ok=True)
    f.write_text("\n".join(lignes) + "\n", encoding="utf-8")


J = "2026-11-10T"


class TestTokens(Base):
    def setUp(self):
        super().setUp()
        roadmap = {
            "format": 1, "jeu": JEU, "objectif": "", "creee_le": "2026-11-10", "maj_le": "2026-11-10T00:00:00Z",
            "phases": [{"id": "p1", "titre": "Un"}, {"id": "p2", "titre": "Deux"}],
            "etapes": [
                {"id": "e1", "phase": "p1", "titre": "Étape 1", "statut": "terminee",
                 "sessions": [{"debut": J + "10:00:00Z", "fin": J + "11:00:00Z", "duree_s": 3600, "source": "tour"}]},
                {"id": "e2", "phase": "p1", "titre": "Étape 2", "statut": "terminee",
                 "sessions": [{"debut": J + "12:00:00Z", "fin": J + "13:00:00Z", "duree_s": 3600, "source": "tour"},
                              {"debut": J + "10:00:00Z", "fin": J + "10:59:00Z", "duree_s": 60, "source": "agent",
                               "ref": "agent-bg1"}]},
                {"id": "e3", "phase": "p1", "titre": "Étape 3", "statut": "terminee", "sessions": [],
                 "debut_le": J + "14:00:00Z", "fin_le": J + "15:00:00Z"},
                {"id": "e4", "phase": "p2", "titre": "Étape 4", "statut": "terminee",
                 "sessions": [{"debut": J + "10:00:00Z", "fin": J + "11:00:00Z", "duree_s": 60, "source": "workflow",
                               "ref": "wf_abc123"}]},
                {"id": "e5", "phase": "p2", "titre": "Étape 5", "statut": "en_cours", "sessions": [],
                 "debut_le": J + "16:00:00Z", "fin_le": None},
                {"id": "e6", "phase": "p2", "titre": "Étape 6", "statut": "terminee",
                 "sessions": [{"debut": J + "15:00:00Z", "fin": J + "15:10:00Z", "duree_s": 60, "source": "workflow",
                               "ref": "wf_inconnu"}]},
            ],
        }
        (self.jeu / "ROADMAP.json").write_text(json.dumps(roadmap, ensure_ascii=False), encoding="utf-8")
        self.logs = self.racine / "logs"
        cwd = str(self.racine)
        ecrire_lignes(self.logs / "s1.jsonl", [
            json.dumps({"type": "user", "cwd": cwd, "message": {"content": SECRET}}),
            entree("m1", J + "10:10:00.000Z", (10, 100, 1000, 5), cwd),
            entree("m1", J + "10:10:01.000Z", (10, 100, 1000, 5), cwd),  # même réponse, entrée répétée
            entree("m1", J + "10:10:02.000Z", (10, 100, 1000, 5), cwd),
            '{"type": "assistant", "message": {"usage": ' + SECRET,  # ligne tronquée
            entree("x", J + "12:30:00Z", (2, 20, 200, 8), cwd, request="req-m2", sans_id=True),
            entree("m3", J + "13:30:00Z", (5, 0, 0, 5), cwd),
            entree("m4", J + "14:30:00Z", (3, 0, 0, 1), cwd),
            entree("m5", "2026-11-11T10:00:00Z", (100, 0, 0, 100), cwd),
        ])
        sub = self.logs / "s1" / "subagents"
        ecrire_lignes(sub / "agent-fg1.jsonl", [entree("f1", J + "10:20:00Z", (1, 2, 3, 4))])
        (sub / "agent-fg1.meta.json").write_text('{"requestShape": "foreground"}', encoding="utf-8")
        ecrire_lignes(sub / "agent-bg1.jsonl", [entree("b1", J + "10:30:00Z", (7, 0, 0, 7))])
        (sub / "agent-bg1.meta.json").write_text('{"requestShape": "background"}', encoding="utf-8")
        ecrire_lignes(sub / "workflows" / "wf_abc123" / "agent-x.jsonl", [entree("w1", J + "10:40:00Z", (20, 0, 0, 2))])
        ecrire_lignes(sub / "workflows" / "wf_abc123" / "agent-y.jsonl", [entree("w2", J + "10:50:00Z", (30, 0, 0, 3))])

    def tokens(self, *args, env=None):
        return self.lancer("tokens_par_etape.py", JEU, "--racine", str(self.racine), *args, env=env)

    def resultat(self, *args, env=None):
        r = self.tokens("--json", *args, env=env)
        self.assertEqual(r.returncode, 0, r.stderr)
        self.assertNotIn(SECRET, r.stdout + r.stderr)
        return json.loads(r.stdout)

    def test_attribution(self):
        d = self.resultat("--logs", str(self.logs))
        e = {x["id"]: x for x in d["etapes"]}
        self.assertEqual(d["lignes_ignorees"], 1)
        self.assertEqual(d["fichiers"], 5)
        # e1 : tours = m1 (une fois malgré 3 entrées) + sous-agent au premier plan ; pas l'agent en arrière-plan
        # ni le workflow, pourtant dans la fenêtre.
        self.assertEqual((e["e1"]["methode"], e["e1"]["appels"], e["e1"]["tokens"], e["e1"]["generes"],
                          e["e1"]["traites"]), ("tours", 2, 122, 9, 1125))
        self.assertEqual((e["e1"]["entree"], e["e1"]["cache_ecrit"], e["e1"]["cache_lu"], e["e1"]["sortie"]),
                         (11, 102, 1003, 9))
        # e2 : agent en arrière-plan par sa réf. + tour (appel identifié par requestId).
        self.assertEqual((e["e2"]["methode"], e["e2"]["appels"], e["e2"]["tokens"], e["e2"]["generes"],
                          e["e2"]["traites"]), ("ref + tours", 2, 44, 15, 244))
        self.assertEqual((e["e3"]["methode"], e["e3"]["appels"], e["e3"]["tokens"]), ("approx.", 1, 4))
        self.assertEqual((e["e4"]["methode"], e["e4"]["appels"], e["e4"]["tokens"]), ("ref", 2, 55))
        self.assertEqual((e["e5"]["methode"], e["e5"]["appels"]), ("non mesuré", 0))
        self.assertEqual((e["e6"]["methode"], e["e6"]["sessions_non_mesurees"]), ("non mesuré", 1))
        p = {x["id"]: x for x in d["paliers"]}
        self.assertEqual((p["p1"]["appels"], p["p1"]["tokens"], p["p1"]["generes"], p["p1"]["traites"],
                          p["p1"]["mesurees"], p["p1"]["etapes"]), (5, 170, 25, 1373, 3, 3))
        self.assertEqual((p["p2"]["appels"], p["p2"]["tokens"], p["p2"]["mesurees"], p["p2"]["etapes"]), (2, 55, 1, 3))
        self.assertEqual((d["total"]["appels"], d["total"]["tokens"], d["total"]["mesurees"]), (7, 225, 4))
        # m3 dans la période du jeu mais hors étapes ; m5 hors période.
        self.assertEqual((d["hors_etapes"]["appels"], d["hors_etapes"]["tokens"]), (1, 10))

    def test_sortie_texte_sans_contenu(self):
        r = self.tokens("--logs", str(self.logs))
        self.assertEqual(r.returncode, 0, r.stderr)
        self.assertNotIn(SECRET, r.stdout + r.stderr)
        self.assertNotIn(str(self.logs), r.stdout)
        self.assertIn("e1  Étape 1 : tours, 2 appel(s), 122 tokens", r.stdout)
        self.assertIn("e5  Étape 5 : non mesuré", r.stdout)
        self.assertIn("Total : 4/6 étape(s) mesurée(s), 7 appel(s), 225 tokens", r.stdout)
        self.assertIn("Hors étapes", r.stdout)

    def test_detection_dossier_encode(self):
        cfg = self.racine / "cfg"
        cible = cfg / "projects" / T.encoder_chemin(str(self.racine))
        cible.parent.mkdir(parents=True)
        shutil.move(str(self.logs), str(cible))
        d = self.resultat(env={"CLAUDE_CONFIG_DIR": str(cfg)})
        self.assertEqual(d["total"]["tokens"], 225)

    def test_detection_par_cwd(self):
        cfg = self.racine / "cfg"
        (cfg / "projects").mkdir(parents=True)
        (cfg / "projects" / "autre").mkdir()
        ecrire_lignes(cfg / "projects" / "autre" / "z.jsonl", [entree("q", J + "10:10:00Z", (1, 1, 1, 1), "/ailleurs")])
        shutil.move(str(self.logs), str(cfg / "projects" / "nom-different"))
        d = self.resultat(env={"CLAUDE_CONFIG_DIR": str(cfg)})
        self.assertEqual(d["dossiers"], 1)
        self.assertEqual(d["total"]["tokens"], 225)

    def test_aucun_journal(self):
        cfg = self.racine / "vide"
        cfg.mkdir()
        r = self.tokens(env={"CLAUDE_CONFIG_DIR": str(cfg)})
        self.assertEqual(r.returncode, 1)
        self.assertIn("--logs", r.stderr)

    def test_chemins_windows(self):
        self.assertEqual(T.encoder_chemin(r"C:\Users\x\Roblox-Dev-Panel"), "C--Users-x-Roblox-Dev-Panel")
        self.assertEqual(T.encoder_chemin("/home/user/Roblox-Dev-Panel"), "-home-user-Roblox-Dev-Panel")
        self.assertEqual(T.normaliser_cwd("C:\\Users\\X\\Roblox-Dev-Panel\\", windows=True),
                         T.normaliser_cwd("c:/users/x/roblox-dev-panel", windows=True))
        self.assertNotEqual(T.normaliser_cwd("/home/A", windows=False), T.normaliser_cwd("/home/a", windows=False))
        cfg = self.racine / "cfgwin"
        ecrire_lignes(cfg / "projects" / "C--Users-X-Panel-copie" / "s.jsonl",
                      [json.dumps({"type": "user", "cwd": "c:\\users\\X\\panel\\"})])
        trouves = T.dossiers_logs(Path("C:/Users/x/Panel"), env={"CLAUDE_CONFIG_DIR": str(cfg)}, windows=True)
        self.assertEqual([p.name for p in trouves], ["C--Users-X-Panel-copie"])
        self.assertEqual(T.dossiers_logs(Path("C:/Users/x/Panel"), env={"CLAUDE_CONFIG_DIR": str(cfg)}, windows=False),
                         [])

    def test_lignes_invalides_sans_plantage(self):
        ecrire_lignes(self.logs / "casse.jsonl", ['{"type": "assistant", "usage": 1, "message": "x"}',
                                                  '{"type": "assistant", "message": {"usage": {"input_tokens": "a"}}}',
                                                  "\x00\x01 assistant usage", "[]"])
        d = self.resultat("--logs", str(self.logs))
        self.assertEqual(d["total"]["tokens"], 225)


if __name__ == "__main__":
    unittest.main(verbosity=1)
