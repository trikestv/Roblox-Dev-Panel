#!/usr/bin/env python3
# preparer_pages.py : prépare la copie de chaque onglet du journal de projet dans jeux/<Jeu>/journal/pages/<cle>/.
# Bibliothèque standard seule, Python 3.10+.
#
#   python .claude/skills/journal-projet/scripts/preparer_pages.py <Jeu> [--cle <cle>] [--racine <panel>]
#
# Pour chaque onglet de journal.json : copie sa page source (« source », relatif au dossier journal/) vers
# pages/<cle>/index.html avec les fichiers relatifs qu'elle référence (img/src, script/src, link/href, srcset,
# url(...) des styles, url(...) des feuilles CSS jointes), chemins relatifs conservés. Une page jointe à un artifact
# doit être un document complet : <!doctype html>, <html lang="fr">, <head> avec <meta charset="utf-8">, viewport
# et <base target="_blank">. Ce qui manque est ajouté, rien n'est dupliqué ; une page sans doctype ni <head> (page
# principale d'un artifact relue avec l'outil Artifact) est enveloppée comme les copies de référence.
# Idempotent : une seconde exécution ne change aucun octet. Source égale à la destination : préparée sur place.
# Source ou fichier joint manquant : code 1 et la marche à suivre.

from __future__ import annotations

import argparse
import re
import shutil
import sys
from html.parser import HTMLParser
from pathlib import Path, PurePosixPath
from urllib.parse import unquote, urlsplit

sys.path.insert(0, str(Path(__file__).resolve().parent))
import commun as C  # noqa: E402
import construire  # noqa: E402

TETE = [
    '<meta charset="utf-8">',
    '<meta name="viewport" content="width=device-width, initial-scale=1, viewport-fit=cover">',
    '<base target="_blank">',
]
# Marqueur des copies préparées : la page du journal vérifie sa présence avant d'afficher l'onglet (une page
# d'erreur du serveur montre alors le message de repli).
MARQUEUR_NOM = "journal-projet"
MARQUEUR = f'<meta name="{MARQUEUR_NOM}" content="onglet">'
STYLE_ENVELOPPE = """<style>
  :root { color-scheme: light }
  body { margin: 0; font: 14px system-ui, -apple-system, "Segoe UI", sans-serif }
  img { max-width: 100% }
  [hidden] { display: none !important }
</style>"""

URL_CSS_RE = re.compile(r"url\(\s*(['\"]?)([^'\")]+)\1\s*\)|@import\s+(['\"])([^'\"]+)\3", re.I)
# Chemins de fichiers dans du JavaScript (data.js, scripts en ligne) : repérage heuristique, avertissement seulement.
JS_CHEMIN_RE = re.compile(r"[\"'`]((?:\./)?[A-Za-z0-9_][A-Za-z0-9_./-]*\.(?:png|jpe?g|gif|webp|svg|avif|mp4|webm|mp3|ogg|wav))[\"'`]",
                          re.I)


def message_manquant(url: str, chemin: str) -> str:
    return f"source manquante : relis-la depuis {url} (outil Artifact, action read, paths) dans {chemin}, puis relance"


class _Structure(HTMLParser):
    """Repère doctype, <html>, <head>, </head>, </html>, <base> et les <meta> utiles d'une page. Le contenu des
    <script>, <style> et commentaires n'est pas lu comme des balises : une chaîne « <html> » en JS ne compte pas."""

    def __init__(self, texte: str):
        super().__init__(convert_charrefs=True)
        self._debuts = [0]
        for i, c in enumerate(texte):
            if c == "\n":
                self._debuts.append(i + 1)
        self.doctype: tuple[int, int] | None = None
        self.html: tuple[int, int, str] | None = None
        self.html_fin = False
        self.head: tuple[int, int] | None = None
        self.head_fin: int | None = None
        self.base: list[tuple[int, int, str, dict]] = []
        self.charset = self.viewport = self.marqueur = False
        self.feed(texte)
        self.close()

    def _pos(self) -> int:
        ligne, col = self.getpos()
        return self._debuts[ligne - 1] + col

    def handle_decl(self, decl):
        if self.doctype is None and decl.lower().startswith("doctype"):
            debut = self._pos()
            self.doctype = (debut, debut + len(decl) + 3)

    def handle_starttag(self, tag, attrs):
        a = {k.lower(): (v or "") for k, v in attrs}
        brut = self.get_starttag_text() or ""
        debut = self._pos()
        if tag == "html" and self.html is None:
            self.html = (debut, debut + len(brut), brut)
        elif tag == "head" and self.head is None:
            self.head = (debut, debut + len(brut))
        elif tag == "base":
            self.base.append((debut, debut + len(brut), brut, a))
        elif tag == "meta":
            if "charset" in a or (a.get("http-equiv", "").lower() == "content-type" and "charset" in a.get("content", "")):
                self.charset = True
            nom = a.get("name", "").lower()
            if nom == "viewport":
                self.viewport = True
            elif nom == MARQUEUR_NOM:
                self.marqueur = True

    def handle_endtag(self, tag):
        if tag == "head" and self.head_fin is None:
            self.head_fin = self._pos()
        elif tag == "html":
            self.html_fin = True


def _inserer(texte: str, pos: int, ajout: str) -> str:
    return texte[:pos] + ajout + texte[pos:]


def preparer_html(texte: str) -> str:
    """Rend un document complet ; ne touche pas une page qui a déjà tout (idempotent)."""
    if texte.startswith("\ufeff"):
        texte = texte[1:]
    st = _Structure(texte)
    if st.doctype is None and st.html is None and st.head is None:
        corps = texte.strip("\n")
        return ("<!doctype html>\n<html lang=\"fr\">\n<head>\n" + "\n".join(TETE) + "\n" + MARQUEUR + "\n"
                + STYLE_ENVELOPPE + "\n</head>\n<body>\n" + corps + "\n\n</body>\n</html>\n")
    # Chaque étape modifie le texte puis le relit : les positions restent justes.
    if st.doctype is None:
        texte = "<!doctype html>\n" + texte.lstrip()
        st = _Structure(texte)
    if st.html is None:
        texte = _inserer(texte, st.doctype[1], '\n<html lang="fr">')
        if not texte.endswith("\n"):
            texte += "\n"
        texte += "</html>\n"
        st = _Structure(texte)
    elif not re.search(r"\slang\s*=", st.html[2], re.I):
        texte = _inserer(texte, st.html[0] + 5, ' lang="fr"')
        st = _Structure(texte)
    if st.head is None:
        texte = _inserer(texte, st.html[1], "\n<head>\n</head>")
        st = _Structure(texte)
    for debut, fin, brut, attrs in reversed(st.base):
        if "target" not in attrs:
            ferme = brut.rstrip()
            ferme = ferme[:-2] if ferme.endswith("/>") else ferme[:-1]
            texte = texte[:debut] + ferme.rstrip() + ' target="_blank">' + texte[fin:]
    if st.base:
        st = _Structure(texte)
    manque = [ligne for ligne, present in zip(TETE, (st.charset, st.viewport, bool(st.base))) if not present]
    if not st.marqueur:
        # Le marqueur va en fin de <head> : la page affichée dans l'onglet est bien la copie (pas une page d'erreur).
        pos = st.head_fin if st.head_fin is not None else st.head[1]
        avant = "" if texte[:pos].endswith("\n") else "\n"
        texte = _inserer(texte, pos, avant + MARQUEUR + ("\n" if st.head_fin is not None else ""))
    if manque:
        texte = _inserer(texte, st.head[1], "\n" + "\n".join(manque))
    return texte


def _relatif(ref: str) -> str | None:
    """Chemin relatif local d'une référence (sans requête ni fragment), None pour une URL absolue, data:, #…"""
    ref = (ref or "").strip()
    if not ref or ref.startswith(("#", "data:", "blob:", "javascript:", "mailto:", "about:", "//", "{", "$")):
        return None
    parts = urlsplit(ref)
    if parts.scheme or parts.netloc or not parts.path or parts.path.startswith("/"):
        return None
    return unquote(parts.path)


class _Refs(HTMLParser):
    ATTRS = {"src", "poster"}

    def __init__(self):
        super().__init__(convert_charrefs=True)
        self.refs: list[tuple[str, bool]] = []  # (référence, stricte)
        self._dans: str | None = None

    def handle_starttag(self, tag, attrs):
        a = {k: (v or "") for k, v in attrs}
        if tag in ("a", "iframe", "form"):
            pass
        else:
            for k in self.ATTRS:
                if a.get(k):
                    self.refs.append((a[k], True))
            if tag == "link" and a.get("href"):
                self.refs.append((a["href"], True))
            if a.get("srcset"):
                for cand in a["srcset"].split(","):
                    morceau = cand.strip().split()
                    if morceau and not morceau[0].startswith("data:"):
                        self.refs.append((morceau[0], True))
        if a.get("style"):
            self.refs += [(r, True) for r in refs_css(a["style"])]
        self._dans = tag if tag in ("style", "script") else None

    def handle_endtag(self, tag):
        self._dans = None

    def handle_data(self, data):
        if self._dans == "style":
            self.refs += [(r, True) for r in refs_css(data)]
        elif self._dans == "script":
            self.refs += [(r, False) for r in JS_CHEMIN_RE.findall(data)]


def refs_css(texte: str) -> list[str]:
    out = []
    for m in URL_CSS_RE.finditer(texte):
        out.append(m.group(2) or m.group(4))
    return out


def references(page: str) -> list[tuple[str, bool]]:
    p = _Refs()
    p.feed(page)
    p.close()
    return p.refs


def preparer_onglet(racine: Path, dj: Path, journal: Path, o: dict) -> tuple[list[str], list[str], list[str]]:
    """Rend (erreurs, avertissements, résumé) pour un onglet ; n'écrit rien si une erreur est trouvée."""
    cle, url = o["cle"], o["url"]
    err: list[str] = []
    avert: list[str] = []
    src = C.chemin_relatif_sur(journal, o["source"], dj)
    dest_dir = journal / "pages" / cle
    dest = dest_dir / "index.html"
    if src is None or not src.is_file():
        chemin = C.chemin_affiche(src, racine) if src else o["source"]
        return [f"onglet {cle} : " + message_manquant(url, chemin)], [], []
    try:
        texte = src.read_bytes().decode("utf-8")
    except UnicodeDecodeError:
        return [f"onglet {cle} : {C.chemin_affiche(src, racine)} n'est pas en UTF-8."], [], []
    page = preparer_html(texte)
    base_src = src.parent
    a_copier: dict[str, Path] = {}
    vus: set[str] = set()
    file_refs = [(r, s, base_src) for r, s in references(page)]
    while file_refs:
        ref, stricte, base = file_refs.pop(0)
        rel = _relatif(ref)
        if rel is None:
            continue
        cible = C.chemin_relatif_sur(base, rel, base_src)
        if cible is None:
            if stricte:
                err.append(f"onglet {cle} : « {ref} » sort du dossier de la page "
                           f"({C.chemin_affiche(base_src, racine)}) : place ce fichier à côté de la page.")
            continue
        relp = cible.relative_to(base_src).as_posix()
        if relp in vus:
            continue
        vus.add(relp)
        if not cible.is_file():
            if stricte:
                publie = PurePosixPath(relp).as_posix()
                err.append(f"onglet {cle} : " + message_manquant(url, C.chemin_affiche(cible, racine))
                           + f" (chemin publié : {publie})")
            else:
                avert.append(f"onglet {cle} : « {ref} » cité dans un script n'existe pas (vérifie s'il s'agit d'un fichier).")
            continue
        a_copier[relp] = cible
        suffixe = cible.suffix.lower()
        if suffixe in (".css", ".js"):
            try:
                contenu = cible.read_text(encoding="utf-8", errors="replace")
            except OSError:
                contenu = ""
            if suffixe == ".css":
                file_refs += [(r, True, cible.parent) for r in refs_css(contenu)]
            else:
                # Dans un script, un chemin se résout depuis la page, pas depuis le fichier .js.
                file_refs += [(r, False, base_src) for r in JS_CHEMIN_RE.findall(contenu)]
    if err:
        return err, avert, []
    # Aucun identifiant de modèle dans une copie versionnée : la page et ses fichiers texte sont relus ligne à ligne.
    for chemin in [src] + list(a_copier.values()):
        for ligne, ident in C.modeles_dans_fichier(chemin, tout_fichier=chemin is src):
            err.append(f"onglet {cle} : {C.chemin_affiche(chemin, racine)}, ligne {ligne} : identifiant de modèle "
                       f"« {ident} » : écris « Claude » ou « des agents Claude » dans ce fichier, puis relance.")
    if err:
        return err, avert, []
    copies = 0
    # Fichiers de pages/<cle>/ que la page ne référence plus : retirés si la copie est entièrement dérivée d'une
    # source extérieure à pages/<cle>/ (ils passeront dans « supprimes » de construire.py --publication), sinon signalés.
    derivee = not _dans(src, dest_dir)
    gardes = {"index.html"} | set(a_copier)
    if not derivee:
        gardes |= {src.resolve().relative_to(dest_dir.resolve()).as_posix()}
    orphelins = sorted(f for f in (dest_dir.rglob("*") if dest_dir.is_dir() else [])
                       if f.is_file() and f.relative_to(dest_dir).as_posix() not in gardes
                       and not f.name.startswith(".") and not f.name.endswith(".tmp")
                       and f.name not in construire.FICHIERS_IGNORES)
    if src.resolve() != dest.resolve():
        for relp, cible in a_copier.items():
            out = dest_dir / PurePosixPath(relp)
            if out.resolve() == cible.resolve():
                continue
            if not out.is_file() or out.read_bytes() != cible.read_bytes():
                out.parent.mkdir(parents=True, exist_ok=True)
                shutil.copyfile(cible, out)
                copies += 1
    change = C.ecrire_texte(dest, page)
    retires = 0
    if derivee:
        for f in orphelins:
            f.unlink()
            retires += 1
        for d in sorted((x for x in dest_dir.rglob("*") if x.is_dir()), key=lambda x: len(x.parts), reverse=True):
            if not any(d.iterdir()):
                d.rmdir()
    elif orphelins:
        avert.append(f"onglet {cle} : fichier(s) que la page ne référence pas (ils seraient publiés) : "
                     + ", ".join(f.relative_to(dest_dir).as_posix() for f in orphelins[:10])
                     + (" …" if len(orphelins) > 10 else "") + " : supprime-les s'ils ne servent plus.")
    resume = [f"{cle} : pages/{cle}/index.html {'préparée' if change else 'inchangée'}"
              f"{' (sur place)' if src.resolve() == dest.resolve() else ''}, {len(a_copier)} fichier(s) joint(s)"
              f"{f', {copies} copié(s)' if copies else ''}"
              f"{f', {retires} fichier(s) qui ne sont plus référencés retiré(s)' if retires else ''}."]
    return [], avert, resume


def _dans(chemin: Path, dossier: Path) -> bool:
    try:
        chemin.resolve().relative_to(dossier.resolve())
        return True
    except ValueError:
        return False


def main(argv: list[str] | None = None) -> int:
    C.console_utf8()
    p = argparse.ArgumentParser(description="Prépare les copies des pages des onglets du journal de projet.")
    p.add_argument("jeu")
    p.add_argument("--cle", help="un seul onglet")
    p.add_argument("--racine", help="racine du panel (par défaut : celle qui contient ce skill)")
    a = p.parse_args(argv)
    racine = C.racine_panel(a.racine)
    dj = C.dossier_jeu(racine, a.jeu)
    journal = dj / "journal"
    fichier = journal / "journal.json"
    if not fichier.is_file():
        C.echec(f"{C.chemin_affiche(fichier, racine)} n'existe pas : lance d'abord construire.py {a.jeu} --initialiser.")
    try:
        data = C.lire_json(fichier)
    except (OSError, ValueError) as e:
        C.echec(f"journal.json illisible : {e}")
    erreurs = [e for e in construire.valider(data, a.jeu, dj)
               if e.startswith(("onglets", "« onglets", "« jeu", "« format", "journal.json"))]
    if erreurs:
        C.echec("journal.json : onglets invalides, rien n'est préparé.\n" + "\n".join(f"  - {e}" for e in erreurs))
    onglets = [o for o in data.get("onglets") or []]
    if a.cle:
        onglets = [o for o in onglets if o.get("cle") == a.cle]
        if not onglets:
            C.echec(f"Aucun onglet « {a.cle} » dans journal.json.")
    if not onglets:
        print(f"Journal {a.jeu} : aucun onglet à préparer.")
        return 0
    toutes_err: list[str] = []
    for o in onglets:
        err, avert, resume = preparer_onglet(racine, dj, journal, o)
        toutes_err += err
        for ligne in resume:
            print(ligne)
        for ligne in avert:
            print("Attention : " + ligne)
    if toutes_err:
        print("\n".join(toutes_err), file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    raise SystemExit(C.lancer(main))
