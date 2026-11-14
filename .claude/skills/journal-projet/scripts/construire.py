#!/usr/bin/env python3
# construire.py : valide jeux/<Jeu>/journal/journal.json et génère la page principale du journal de projet
# (jeux/<Jeu>/journal/index.html) à partir de gabarit/journal.html. Bibliothèque standard seule, Python 3.10+.
#
# Depuis la racine du panel :
#   python .claude/skills/journal-projet/scripts/construire.py <Jeu> [--racine <panel>] [--sortie <dossier>]
#   … construire.py <Jeu> --verifier               valide seulement
#   … construire.py <Jeu> --initialiser            crée un journal.json squelette d'après NOTES.md
#   … construire.py <Jeu> --publication            JSON pour l'outil Artifact (fichiers changés depuis manifeste.json)
#   … construire.py <Jeu> --marquer-publie <url>   après une publication réussie : url et manifeste.json
#
# Textes de journal.json : seulement **gras** (<b>) et `code` (<code>) ; tout le reste est échappé, jamais de HTML.
# Code 1 et messages en français en cas d'erreur ; rien n'est écrit dans ce cas.

from __future__ import annotations

import argparse
import html
import re
import sys
from datetime import date
from html.parser import HTMLParser
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import commun as C  # noqa: E402

FORMAT = 1
ACCENT_DEFAUT = {"clair": "#5a3fd0", "sombre": "#a48cff"}
PIED_DEFAUT = ("Journal tenu par Claude et mis à jour à chaque jalon. Les onglets montrent une copie des pages "
               "à la date du journal ; le lien de chaque onglet ouvre la page d'origine.")
INTRO_DEFAUT = ("Ce que le jeu est, comment il se construit, tout ce que tu as décidé et quand. "
                "Chaque page déjà publiée a son onglet.")
VIDE = '<p class="muted vide">Rien pour l\'instant.</p>'
FICHIERS_IGNORES = {".DS_Store", "Thumbs.db", "desktop.ini"}
VIDES_HTML = {"area", "base", "br", "col", "embed", "hr", "img", "input", "link", "meta", "param", "source",
              "track", "wbr"}


# ---------------------------------------------------------------------------------------------------------------
# Validation
# ---------------------------------------------------------------------------------------------------------------

def _texte(v) -> bool:
    return isinstance(v, str) and v.strip() != ""


def _liste(v) -> bool:
    return isinstance(v, list)


def _non_vide(bloc) -> bool:
    """Un bloc (jeu_en_bref, methode) a-t-il du contenu affiché ?"""
    if not isinstance(bloc, dict):
        return False
    for cle, v in bloc.items():
        if cle == "sources":
            continue
        if (isinstance(v, str) and v.strip()) or (isinstance(v, list) and v):
            return True
    return False


def _chaines(v, chemin: str):
    if isinstance(v, str):
        yield chemin, v
    elif isinstance(v, list):
        for i, x in enumerate(v):
            yield from _chaines(x, f"{chemin}[{i}]")
    elif isinstance(v, dict):
        for k, x in v.items():
            yield from _chaines(x, f"{chemin}.{k}" if chemin else str(k))


def valider(data, jeu: str, dossier_jeu: Path) -> list[str]:
    err: list[str] = []
    if not isinstance(data, dict):
        return ["journal.json doit contenir un objet JSON."]
    if data.get("format") != FORMAT:
        err.append(f"« format » doit valoir {FORMAT} (trouvé : {data.get('format')!r}).")
    if data.get("jeu") != jeu:
        err.append(f"« jeu » doit être le nom du dossier, « {jeu} » (trouvé : {data.get('jeu')!r}).")
    url = data.get("url")
    if url is not None and not (isinstance(url, str) and C.URL_ARTIFACT_RE.match(url)):
        err.append(f"« url » : adresse d'artifact claude.ai attendue (https://claude.ai/artifact/<id>) ou null "
                   f"(trouvé : {url!r}).")
    if not _texte(data.get("titre")):
        err.append("« titre » manquant.")
    for cle in ("surtitre", "intro", "pied"):
        if cle in data and data[cle] is not None and not isinstance(data[cle], str):
            err.append(f"« {cle} » doit être un texte.")
    if C.lire_instant(data.get("etat_au"), offset_exige=True) is None:
        err.append(f"« etat_au » : date ISO 8601 avec décalage horaire attendue, ex. 2026-11-14T02:00:00+01:00 "
                   f"(trouvé : {data.get('etat_au')!r}).")

    theme = data.get("theme")
    if theme is not None:
        if not isinstance(theme, dict):
            err.append("« theme » doit être un objet.")
        else:
            acc = theme.get("accent")
            if acc is not None:
                _couleurs(acc, "theme.accent", err)
            bandes = theme.get("bandes", [])
            if not _liste(bandes):
                err.append("« theme.bandes » doit être une liste.")
            else:
                for i, b in enumerate(bandes):
                    _couleurs(b, f"theme.bandes[{i}]", err)

    chiffres = data.get("chiffres", [])
    if not _liste(chiffres):
        err.append("« chiffres » doit être une liste.")
    else:
        for i, c in enumerate(chiffres):
            if not isinstance(c, dict) or not (_texte(c.get("valeur")) and _texte(c.get("libelle"))
                                                 and _texte(c.get("source"))):
                err.append(f"chiffres[{i}] : « valeur », « libelle » et « source » sont obligatoires "
                           "(un chiffre n'entre que s'il est mesuré, avec sa source).")

    for bloc in ("jeu_en_bref", "methode"):
        b = data.get(bloc)
        if b is None:
            continue
        if not isinstance(b, dict):
            err.append(f"« {bloc} » doit être un objet.")
            continue
        for cle in ("texte", "cartes", "etapes", "sources"):
            if cle in b and not _liste(b[cle]):
                err.append(f"« {bloc}.{cle} » doit être une liste.")
        for i, carte in enumerate(b.get("cartes") or []):
            if not isinstance(carte, dict) or not (_texte(carte.get("titre")) or _texte(carte.get("texte"))):
                err.append(f"{bloc}.cartes[{i}] : « titre » ou « texte » attendu.")
        if _non_vide(b) and not (_liste(b.get("sources")) and any(_texte(s) for s in b["sources"])):
            err.append(f"« {bloc} » : « sources » obligatoires (au moins une) dès que la section a du contenu.")

    fil = data.get("fil", [])
    if not _liste(fil):
        err.append("« fil » doit être une liste.")
    else:
        for i, f in enumerate(fil):
            ou = f"fil[{i}]"
            if not isinstance(f, dict):
                err.append(f"{ou} : objet attendu.")
                continue
            du = C.lire_date(f.get("du"))
            if du is None:
                err.append(f"{ou} : « du » doit être une date valide AAAA-MM-JJ (trouvé : {f.get('du')!r}).")
            if f.get("au") is not None:
                au = C.lire_date(f.get("au"))
                if au is None:
                    err.append(f"{ou} : « au » doit être une date valide AAAA-MM-JJ ou null (trouvé : {f.get('au')!r}).")
                elif du is not None and au < du:
                    err.append(f"{ou} : « au » ({f['au']}) est avant « du » ({f['du']}).")
            if not _texte(f.get("titre")):
                err.append(f"{ou} : « titre » manquant.")
            pts = f.get("points")
            if not (_liste(pts) and pts and all(_texte(p) for p in pts)):
                err.append(f"{ou} : « points » doit contenir au moins un texte.")
            src = f.get("sources")
            if not (_liste(src) and src and all(_texte(s) for s in src)):
                err.append(f"{ou} : « sources » obligatoires (au moins une).")

    decisions = data.get("decisions", [])
    if not _liste(decisions):
        err.append("« decisions » doit être une liste.")
    else:
        for i, d in enumerate(decisions):
            ou = f"decisions[{i}]"
            if not isinstance(d, dict):
                err.append(f"{ou} : objet attendu.")
                continue
            if C.lire_date(d.get("date")) is None:
                err.append(f"{ou} : « date » manquante ou invalide (AAAA-MM-JJ) : une décision sans date n'entre pas "
                           "dans le journal.")
            for cle in ("sujet", "choix"):
                if not _texte(d.get(cle)):
                    err.append(f"{ou} : « {cle} » manquant.")
            if not _texte(d.get("source")):
                err.append(f"{ou} : « source » manquante : une décision sans source n'entre pas dans le journal "
                           "(écris-la d'abord dans docs/DECISIONS.md ou NOTES.md).")
            if "citation" in d and d["citation"] is not None and not isinstance(d["citation"], str):
                err.append(f"{ou} : « citation » doit être un texte.")

    def items(liste, ou_liste):
        if liste is None:
            return
        if not _liste(liste):
            err.append(f"« {ou_liste} » doit être une liste.")
            return
        for i, x in enumerate(liste):
            ou = f"{ou_liste}[{i}]"
            if not isinstance(x, dict):
                err.append(f"{ou} : objet attendu.")
                continue
            if not _texte(x.get("texte")):
                err.append(f"{ou} : « texte » manquant.")
            if not _texte(x.get("source")):
                err.append(f"{ou} : « source » manquante.")

    items(data.get("a_confirmer", []), "a_confirmer")
    items(data.get("a_faire", []), "a_faire")
    ch = data.get("chantiers")
    if ch is not None:
        if not isinstance(ch, dict):
            err.append("« chantiers » doit être un objet.")
        else:
            if ch.get("au") is not None and C.lire_instant(ch.get("au"), offset_exige=True) is None:
                err.append(f"« chantiers.au » : date ISO 8601 avec décalage horaire attendue (trouvé : {ch.get('au')!r}).")
            items(ch.get("ouverts", []), "chantiers.ouverts")
            items(ch.get("defauts", []), "chantiers.defauts")

    fichiers = data.get("fichiers")
    if fichiers is not None:
        if not isinstance(fichiers, dict):
            err.append("« fichiers » doit être un objet.")
        elif "liste" in fichiers:
            if not _liste(fichiers["liste"]):
                err.append("« fichiers.liste » doit être une liste.")
            else:
                for i, x in enumerate(fichiers["liste"]):
                    if not isinstance(x, dict) or not _texte(x.get("libelle")):
                        err.append(f"fichiers.liste[{i}] : « libelle » manquant.")

    onglets = data.get("onglets", [])
    journal = dossier_jeu / "journal"
    if not _liste(onglets):
        err.append("« onglets » doit être une liste.")
    else:
        vues: set[str] = set()
        for i, o in enumerate(onglets):
            ou = f"onglets[{i}]"
            if not isinstance(o, dict):
                err.append(f"{ou} : objet attendu.")
                continue
            cle = o.get("cle")
            if not isinstance(cle, str) or not C.CLE_RE.match(cle):
                err.append(f"{ou} : « cle » invalide {cle!r} (minuscules, chiffres et tirets, 40 caractères au plus, "
                           "ex. feuille-de-route).")
            elif cle == "projet":
                err.append(f"{ou} : « cle » « projet » réservée à l'onglet principal.")
            elif cle in vues:
                err.append(f"{ou} : clé « {cle} » en double.")
            else:
                vues.add(cle)
            if not _texte(o.get("titre")):
                err.append(f"{ou} : « titre » manquant.")
            if not (isinstance(o.get("url"), str) and C.URL_ARTIFACT_RE.match(o["url"])):
                err.append(f"{ou} : « url » doit être l'adresse de l'artifact d'origine "
                           f"(https://claude.ai/artifact/<id> ou https://claude.ai/code/artifact/<uuid>), trouvé : "
                           f"{o.get('url')!r}.")
            if C.chemin_relatif_sur(journal, o.get("source"), dossier_jeu) is None:
                err.append(f"{ou} : « source » doit être un chemin relatif au dossier journal/ qui reste dans "
                           f"jeux/{jeu}/ (trouvé : {o.get('source')!r}).")
            if o.get("date") is not None and C.lire_date(o.get("date")) is None:
                err.append(f"{ou} : « date » invalide (AAAA-MM-JJ).")

    for chemin, s in _chaines(data, ""):
        trouves = C.modeles_dans(s)
        if trouves:
            err.append(f"{chemin} : identifiant de modèle « {trouves[0]} » : écris « Claude » ou "
                       "« des agents Claude » (pas de nom de modèle dans les fichiers versionnés).")
    return err


def _couleurs(v, ou: str, err: list[str]) -> None:
    if not isinstance(v, dict):
        err.append(f"« {ou} » doit être un objet {{clair, sombre}}.")
        return
    for k in ("clair", "sombre"):
        if not (isinstance(v.get(k), str) and C.COULEUR_RE.match(v[k])):
            err.append(f"« {ou}.{k} » : couleur #rrggbb attendue (trouvé : {v.get(k)!r}).")


# ---------------------------------------------------------------------------------------------------------------
# Rendu
# ---------------------------------------------------------------------------------------------------------------

JETON = re.compile(r"`([^`\n]+)`|\*\*(?=\S)(.+?)(?<=\S)\*\*", re.S)
CODE = re.compile(r"`([^`\n]+)`")


def esc(s: str) -> str:
    return html.escape(s, quote=False)


def attr(s: str) -> str:
    """Valeur d'attribut entre guillemets doubles (l'apostrophe reste lisible)."""
    return html.escape(s, quote=False).replace('"', "&quot;")


def _code_seul(s: str) -> str:
    out, pos = [], 0
    for m in CODE.finditer(s):
        out += [esc(s[pos:m.start()]), f"<code>{esc(m.group(1))}</code>"]
        pos = m.end()
    out.append(esc(s[pos:]))
    return "".join(out)


def riche(s) -> str:
    """Texte de journal.json -> HTML : **gras** -> <b>, `code` -> <code>, tout le reste échappé."""
    s = "" if s is None else str(s)
    out, pos = [], 0
    for m in JETON.finditer(s):
        out.append(esc(s[pos:m.start()]))
        if m.group(1) is not None:
            out.append(f"<code>{esc(m.group(1))}</code>")
        else:
            out.append(f"<b>{_code_seul(m.group(2))}</b>")
        pos = m.end()
    out.append(esc(s[pos:]))
    return "".join(out)


def _sujet_texte(x: dict) -> str:
    """« <b>Sujet</b> : texte » ; texte seul s'il n'y a pas de sujet ; sans « : » si le texte commence par , . ; :"""
    texte = riche(x.get("texte", ""))
    sujet = x.get("sujet")
    if not _texte(sujet):
        return texte
    if re.match(r"^[,.;:)]", x.get("texte", "")):
        return f"<b>{riche(sujet)}</b>{texte}"
    return f"<b>{riche(sujet)}</b> : {texte}"


def _sources_details(entrees: list[str], resume: str = "Sources", ind: str = "      ") -> list[str]:
    vues, propres = set(), []
    for e in entrees:
        if e and e not in vues:
            vues.add(e)
            propres.append(e)
    if not propres:
        return []
    lignes = [f'{ind}<details class="sources"><summary>{esc(resume)}</summary>', f"{ind}  <ul>"]
    lignes += [f"{ind}    <li>{x}</li>" for x in propres]
    lignes += [f"{ind}  </ul>", f"{ind}</details>"]
    return lignes


def _src_liste(liste) -> list[str]:
    return [riche(s) for s in (liste or []) if _texte(s)]


def _section(aria: str, eyebrow: str, titre: str, corps: list[str]) -> list[str]:
    return ([f'    <section aria-label="{attr(aria)}">',
             f'      <div class="eyebrow">{esc(eyebrow)}</div>',
             f"      <h2>{riche(titre)}</h2>"]
            + (corps or [f"      {VIDE}"])
            + ["    </section>", ""])


def _cartes(cartes) -> list[str]:
    cartes = [c for c in (cartes or []) if isinstance(c, dict)]
    if not cartes:
        return []
    n = min(len(cartes), 3)
    lignes = [f'      <div class="colonnes" style="--cartes: {n}">']
    for c in cartes:
        h3 = f"<h3>{riche(c.get('titre'))}</h3>" if _texte(c.get("titre")) else ""
        p = f"<p>{riche(c.get('texte'))}</p>" if _texte(c.get("texte")) else ""
        lignes.append(f'        <div class="carte">{h3}{p}</div>')
    lignes.append("      </div>")
    return lignes


def _liste_items(items) -> list[str]:
    items = [x for x in (items or []) if isinstance(x, dict)]
    if not items:
        return []
    return ["      <ul>"] + [f"        <li>{_sujet_texte(x)}</li>" for x in items] + ["      </ul>"]


def _minuscule(s: str) -> str:
    """« Sur PC, … » -> « sur PC, … » (texte repris au milieu d'une phrase) ; « PC, … » reste tel quel."""
    return s[0].lower() + s[1:] if len(s) > 1 and s[0].isupper() and s[1].islower() else s


def _sources_items(items) -> list[str]:
    out = []
    for x in items or []:
        if isinstance(x, dict) and _texte(x.get("source")):
            etiquette = riche(x["sujet"]) + " : " if _texte(x.get("sujet")) else ""
            out.append(etiquette + riche(x["source"]))
    return out


def _insecable(s: str) -> str:
    """Espaces insécables dans les heures et les dates (« 1 h 45 », « 14 novembre ») : jamais coupées en fin de ligne."""
    s = re.sub(r"(\d) h\b", "\\1\u00a0h", s)
    s = re.sub(r"\bh (\d\d)\b", "h\u00a0\\1", s)
    return re.sub(r"(\d|1er) (?=[a-zéû]+\b)", "\\1\u00a0", s)


def rendre_projet(d: dict) -> list[str]:
    L: list[str] = []

    # Le jeu
    b = d.get("jeu_en_bref") or {}
    corps = [f"      <p>{riche(t)}</p>" for t in b.get("texte") or [] if _texte(t)]
    corps += _cartes(b.get("cartes"))
    if _texte(b.get("note")):
        corps.append(f'      <p class="muted">{riche(b["note"])}</p>')
    if corps:
        corps += _sources_details(_src_liste(b.get("sources")))
    L += [""] + _section("Le jeu", "Le jeu", b.get("titre") or "Le jeu en bref", corps)

    # La méthode
    m = d.get("methode") or {}
    corps = _cartes(m.get("cartes"))
    if _texte(m.get("intro_etapes")):
        corps.append(f"      <p>{riche(m['intro_etapes'])}</p>")
    etapes = [e for e in m.get("etapes") or [] if _texte(e)]
    if etapes:
        corps += ["      <ol>"] + [f"        <li>{riche(e)}</li>" for e in etapes] + ["      </ol>"]
    if _texte(m.get("note")):
        corps.append(f'      <p class="muted">{riche(m["note"])}</p>')
    if corps:
        corps += _sources_details(_src_liste(m.get("sources")))
    L += _section("La méthode", "La méthode", m.get("titre") or "Qui fait quoi, et comment une étape se termine", corps)

    # Le fil
    fil = sorted((f for f in d.get("fil") or [] if isinstance(f, dict)), key=lambda f: f["du"])
    corps, srcs = [], []
    if fil:
        corps.append('      <ol class="fil">')
        for f in fil:
            quand = C.plage_fr(C.lire_date(f["du"]), C.lire_date(f.get("au")) if f.get("au") else None)
            corps.append(f'        <li><span class="jour">{esc(quand)} : {riche(f["titre"])}</span>')
            corps.append("          <ul>")
            corps += [f"            <li>{riche(p)}</li>" for p in f["points"]]
            corps.append("          </ul></li>")
            srcs.append(f"{esc(quand)} : " + " ; ".join(_src_liste(f.get("sources"))))
        corps.append("      </ol>")
        corps += _sources_details(srcs)
    L += _section("Le fil de la construction", "Le fil", "Ce qui a été construit, jour par jour", corps)

    # Tes décisions
    decisions = sorted((x for x in d.get("decisions") or [] if isinstance(x, dict)), key=lambda x: x["date"])
    corps, srcs = [], []
    if decisions:
        corps += ['      <div class="table">', "        <table>",
                  "          <thead><tr><th>Date</th><th>Sujet</th><th>Ton choix</th></tr></thead>",
                  "          <tbody>"]
        for x in decisions:
            jour = C.date_courte(C.lire_date(x["date"]))
            cit = ""
            if _texte(x.get("citation")):
                cit = f'<span class="citation">« {riche(x["citation"])} »</span>'
            corps.append(f'            <tr><td class="date">{esc(jour)}</td><td class="sujet">{riche(x["sujet"])}</td>'
                         f"<td>{riche(x['choix'])}{cit}</td></tr>")
            srcs.append(f"{esc(jour)} · {riche(x['sujet'])} : {riche(x['source'])}")
        corps += ["          </tbody>", "        </table>", "      </div>"]
        corps += _sources_details(srcs)
    L += _section("Tes décisions", "Tes décisions", "Ce que tu as tranché, dans l'ordre", corps)

    # À confirmer
    items = d.get("a_confirmer") or []
    corps = []
    if items:
        corps.append("      <p>Pour ne pas bloquer, j'applique ma recommandation et je la note. "
                     "Chacun de ces points se change sans casser le reste.</p>")
        corps += _liste_items(items) + _sources_details(_sources_items(items))
    L += _section("À confirmer", "À confirmer", "Ce que j'ai décidé à ta place en attendant", corps)

    # À toi
    items = d.get("a_faire") or []
    corps = _liste_items(items) + _sources_details(_sources_items(items)) if items else []
    L += _section("Ce qui t'attend", "À toi", "Ce que toi seul peux faire", corps)

    # En ce moment
    ch = d.get("chantiers") or {}
    au = C.lire_instant(ch.get("au"), offset_exige=True) if ch.get("au") else None
    titre = "Les chantiers ouverts"
    if au is not None:
        titre += _insecable(f" le {C.date_longue(au.date())} à {C.heure_fr(au.hour, au.minute)}")
    ouverts = [x for x in ch.get("ouverts") or [] if isinstance(x, dict)]
    defauts = [x for x in ch.get("defauts") or [] if isinstance(x, dict)]
    corps = _liste_items(ouverts)
    if defauts:
        n = len(defauts)
        tete = (f"{C.nombre_fr(n).capitalize()} défaut connu reste à corriger" if n == 1
                else f"{C.nombre_fr(n).capitalize()} défauts connus restent à corriger")
        textes = [riche(_minuscule(x["texte"].strip().rstrip(".").strip())) for x in defauts]
        corps.append(f'      <p class="muted">{tete} : {" ; ".join(textes)}.</p>')
    if corps:
        corps += _sources_details(_sources_items(ouverts) + [riche(x["source"]) for x in defauts if _texte(x.get("source"))])
    L += _section("En ce moment", "En ce moment", titre, corps)

    # Les sources
    fi = d.get("fichiers") or {}
    corps = []
    liste = [x for x in fi.get("liste") or [] if isinstance(x, dict)]
    if liste:
        corps.append("      <ul>")
        for x in liste:
            lib = x.get("libelle", "")
            li = riche(lib) if "**" in lib else f"<b>{riche(lib)}</b>"
            if _texte(x.get("chemin")):
                li += f" : <code>{esc(x['chemin'])}</code>"
            note = (x.get("note") or "").strip()
            if note:
                # « , relié à Studio » ; « et `autre.md` » ; texte libre -> précédé d'une virgule.
                if re.match(r"^[,.;:)]", note):
                    li += riche(note)
                elif re.match(r"^(?:et|ou|puis)\b", note):
                    li += " " + riche(note)
                else:
                    li += ", " + riche(note)
            if not re.search(r"[.!?…]$", re.sub(r"<[^>]+>", "", li)):
                li += "."
            corps.append(f"        <li>{li}</li>")
        corps.append("      </ul>")
    if _texte(fi.get("note")):
        corps.append(f'      <p class="muted">{riche(fi["note"])}</p>')
    L += _section("Où sont les choses", "Les sources", fi.get("titre") or "Où tout est rangé", corps)
    return L[:-1] if L and L[-1] == "" else L


def rendre(d: dict, jeu: str, gabarit: str) -> str:
    theme = d.get("theme") or {}
    accent = theme.get("accent") or ACCENT_DEFAUT
    bandes = [b for b in theme.get("bandes") or [] if isinstance(b, dict)]
    clair = [f"    --accent: {accent['clair']};"] + [f"    --bande-{i}: {b['clair']};" for i, b in enumerate(bandes, 1)]
    sombre = " ".join([f"--accent: {accent['sombre']};"] + [f"--bande-{i}: {b['sombre']};" for i, b in enumerate(bandes, 1)])

    bandes_html = ""
    if bandes:
        traits = "".join(f'<i style="background:var(--bande-{i})" title="{attr(b.get("nom") or "")}"></i>'
                         for i, b in enumerate(bandes, 1))
        bandes_html = f'  <div class="mondes" aria-hidden="true">{traits}</div>'

    etat = _insecable(C.instant_fr(C.lire_instant(d["etat_au"], offset_exige=True)))
    surtitre = d.get("surtitre") or ""
    eyebrow = f"{esc(surtitre)} · état au {esc(etat)}" if surtitre.strip() else f"État au {esc(etat)}"
    intro = d.get("intro")
    intro_html = f"  <p>{riche(intro)}</p>" if _texte(intro) else ""

    chiffres = [c for c in d.get("chiffres") or [] if isinstance(c, dict)]
    chiffres_html = ""
    if chiffres:
        n = min(len(chiffres), 4)
        lignes = [f'  <div class="chiffres" style="--colonnes: {n}; --colonnes-etroit: {min(n, 2)}">']
        lignes += [f'    <div class="chiffre"><b>{riche(c["valeur"])}</b><span>{riche(c["libelle"])}</span></div>'
                   for c in chiffres]
        lignes.append("  </div>")
        lignes += _sources_details([f"{riche(c['valeur'])} : {riche(c['source'])}" for c in chiffres],
                                   "Sources des chiffres", "  ")
        chiffres_html = "\n".join(lignes)

    onglets = [o for o in d.get("onglets") or [] if isinstance(o, dict)]
    boutons, panneaux = [], []
    for o in onglets:
        cle, titre = o["cle"], o["titre"]
        boutons.append(f'      <button role="tab" id="onglet-{cle}" aria-controls="panneau-{cle}" aria-selected="false" '
                       f'data-cle="{cle}">{esc(titre)}</button>')
        desc = f'<p class="muted">{riche(o["description"])}</p>' if _texte(o.get("description")) else ""
        panneaux += [
            "",
            f'  <div id="panneau-{cle}" role="tabpanel" aria-labelledby="onglet-{cle}" class="page-jointe" hidden>',
            '    <div class="bandeau">',
            f"      <div><h2>{esc(titre)}</h2>{desc}</div>",
            f'      <p><a href="{attr(o["url"])}" target="_blank" rel="noopener">Ouvrir la page seule</a></p>',
            "    </div>",
            f'    <div class="cadre"><iframe title="{attr(titre)}" data-src="pages/{cle}/index.html" loading="lazy"></iframe>'
            '<p class="repli muted" hidden>L\'aperçu ne s\'affiche pas ici. Ouvre la page par le lien ci-dessus.</p></div>',
            "  </div>",
        ]
    if panneaux:
        panneaux.append("")

    valeurs = {
        "JEU": esc(jeu),
        "JETONS_CLAIR": "\n".join(clair),
        "JETONS_SOMBRE": sombre,
        "BANDES": bandes_html,
        "SURTITRE_ETAT": eyebrow,
        "TITRE": riche(d["titre"]),
        "INTRO": intro_html,
        "CHIFFRES": chiffres_html,
        "BOUTONS": "\n".join(boutons),
        "PROJET": "\n".join(rendre_projet(d)),
        "PANNEAUX": "\n".join(panneaux),
        "PIED": riche(d["pied"]) if _texte(d.get("pied")) else esc(PIED_DEFAUT),
    }
    inconnus = sorted(set(re.findall(r"\{\{([A-Z_]+)\}\}", gabarit)) - set(valeurs))
    if inconnus:
        raise ValueError("gabarit : repère(s) inconnu(s) " + ", ".join("{{" + x + "}}" for x in inconnus))
    lignes = []
    for ligne in gabarit.splitlines():
        seul = re.fullmatch(r"[ \t]*\{\{([A-Z_]+)\}\}[ \t]*", ligne)
        if seul and not valeurs[seul.group(1)]:
            continue  # repère seul sur sa ligne et sans contenu (bandes, intro, chiffres, onglets absents)
        lignes.append(re.sub(r"\{\{([A-Z_]+)\}\}", lambda m: valeurs[m.group(1)], ligne).rstrip())
    return "\n".join(lignes).rstrip("\n") + "\n"


# ---------------------------------------------------------------------------------------------------------------
# Équilibre des balises
# ---------------------------------------------------------------------------------------------------------------

class _Equilibre(HTMLParser):
    def __init__(self):
        super().__init__(convert_charrefs=True)
        self.pile: list[tuple[str, int]] = []
        self.erreurs: list[str] = []

    def handle_starttag(self, tag, attrs):
        if tag not in VIDES_HTML:
            self.pile.append((tag, self.getpos()[0]))

    def handle_startendtag(self, tag, attrs):
        pass

    def handle_endtag(self, tag):
        ligne = self.getpos()[0]
        if tag in VIDES_HTML:
            return
        if self.pile and self.pile[-1][0] == tag:
            self.pile.pop()
            return
        if any(t == tag for t, _ in self.pile):
            while self.pile and self.pile[-1][0] != tag:
                t, l = self.pile.pop()
                self.erreurs.append(f"<{t}> ouverte ligne {l} jamais fermée (avant </{tag}> ligne {ligne})")
            self.pile.pop()
        else:
            self.erreurs.append(f"</{tag}> ligne {ligne} sans balise ouvrante")


def verifier_equilibre(page: str) -> list[str]:
    p = _Equilibre()
    p.feed(page)
    p.close()
    return p.erreurs + [f"<{t}> ouverte ligne {l} jamais fermée" for t, l in p.pile]


# ---------------------------------------------------------------------------------------------------------------
# Fichiers publiés et manifeste
# ---------------------------------------------------------------------------------------------------------------

def fichiers_publies(journal: Path, data: dict) -> list[str]:
    """Chemins relatifs au dossier journal/ : index.html puis tout pages/<cle>/** des onglets listés."""
    out = ["index.html"]
    for o in data.get("onglets") or []:
        dossier = journal / "pages" / o["cle"]
        if not dossier.is_dir():
            continue
        for f in sorted(dossier.rglob("*")):
            if f.is_file() and f.name not in FICHIERS_IGNORES and not f.name.startswith(".") \
                    and not f.name.endswith(".tmp"):
                out.append(f.relative_to(journal).as_posix())
    return out


def copie_preparee(journal: Path, cle: str) -> bool:
    """La copie pages/<cle>/index.html porte-t-elle le marqueur posé par preparer_pages.py ?"""
    try:
        texte = (journal / "pages" / cle / "index.html").read_text(encoding="utf-8", errors="replace")
    except OSError:
        return False
    return re.search(r"<meta\s+name=[\"']?journal-projet[\"']?\s", texte, re.I) is not None


def modeles_dans_pages(journal: Path, data: dict) -> list[str]:
    """Identifiants de modèle dans les fichiers texte des copies d'onglets (pages/<cle>/**), avec fichier et ligne."""
    err = []
    for rel in fichiers_publies(journal, data):
        if rel == "index.html":
            continue
        for ligne, ident in C.modeles_dans_fichier(journal / rel):
            err.append(f"{rel}, ligne {ligne} : identifiant de modèle « {ident} » : écris « Claude » ou « des agents "
                       "Claude » dans la page d'origine (ou dans cette copie si elle est la source), puis relance "
                       "preparer_pages.py.")
    return err


def _charger(racine: Path, jeu: str) -> tuple[Path, Path, dict]:
    dj = C.dossier_jeu(racine, jeu)
    journal = dj / "journal"
    fichier = journal / "journal.json"
    if not fichier.is_file():
        C.echec(f"{C.chemin_affiche(fichier, racine)} n'existe pas : lance d'abord "
                f"construire.py {jeu} --initialiser, puis complète-le.")
    try:
        data = C.lire_json(fichier)
    except (OSError, ValueError) as e:
        C.echec(f"{C.chemin_affiche(fichier, racine)} illisible : {e}")
    erreurs = valider(data, jeu, dj)
    if not erreurs:
        erreurs = modeles_dans_pages(journal, data)
    if erreurs:
        C.echec(f"journal.json de {jeu} : {len(erreurs)} erreur(s), rien n'est généré.\n"
                + "\n".join(f"  - {e}" for e in erreurs))
    return dj, journal, data


def _generer(data: dict, jeu: str) -> str:
    try:
        gabarit = C.GABARIT.read_text(encoding="utf-8")
    except OSError as e:
        C.echec(f"Gabarit illisible ({C.GABARIT}) : {e}")
    try:
        page = rendre(data, jeu, gabarit)
    except ValueError as e:
        C.echec(str(e))
    erreurs = verifier_equilibre(page)
    if erreurs:
        C.echec("Page générée mal formée (balises déséquilibrées), rien n'est écrit :\n"
                + "\n".join(f"  - {e}" for e in erreurs[:20]))
    if not page.startswith(f"<title>Journal {esc(jeu)}</title>"):
        C.echec("Page générée : elle doit commencer par <title>Journal <Jeu></title>.")
    if re.search(r"<!doctype|<html[\s>]|<head[\s>]|<body[\s>]", page, re.I):
        C.echec("Page générée : la page principale d'un artifact ne doit contenir ni doctype, ni <html>, <head> ou <body>.")
    return page


def cmd_construire(racine: Path, jeu: str, sortie: str | None) -> None:
    dj, journal, data = _charger(racine, jeu)
    page = _generer(data, jeu)
    cible = (Path(sortie).resolve() if sortie else journal) / "index.html"
    change = C.ecrire_texte(cible, page)
    onglets = data.get("onglets") or []
    print(f"Journal {jeu} : {C.chemin_affiche(cible, racine)} {'généré' if change else 'inchangé'} "
          f"({len(page.encode('utf-8')) // 1024} Ko).")
    print(f"  {len(data.get('decisions') or [])} décision(s), {len(data.get('fil') or [])} entrée(s) du fil, "
          f"{len(data.get('chiffres') or [])} chiffre(s), {len(onglets)} onglet(s) en plus de « Le projet ».")
    for o in onglets:
        if not (journal / "pages" / o["cle"] / "index.html").is_file():
            print(f"  Attention : pages/{o['cle']}/index.html absent : lance preparer_pages.py {jeu} --cle {o['cle']}.")
        elif not copie_preparee(journal, o["cle"]):
            print(f"  Attention : pages/{o['cle']}/index.html pas encore préparée : lance preparer_pages.py {jeu} "
                  f"--cle {o['cle']}.")
    if data.get("url") is None:
        print("  Pas encore publié (url null) : construire.py --publication, puis l'outil Artifact.")


def cmd_verifier(racine: Path, jeu: str) -> None:
    _, _, data = _charger(racine, jeu)
    _generer(data, jeu)
    print(f"journal.json de {jeu} valide ({len(data.get('decisions') or [])} décision(s), "
          f"{len(data.get('onglets') or [])} onglet(s)).")


# Paragraphe qui n'est qu'un marqueur de squelette (« À définir », « À confirmer », « … », « TODO ») : pas un fait.
MARQUEUR_RE = re.compile(r"^[\s*_>(\[-]*(?:à|a)\s+(?:définir|definir|confirmer|compléter|completer|remplir|venir)\b"
                         r"[\s.…!)\]*_]*$|^[\s.…*_-]*$|^\s*(?:TODO|TBD|\.\.\.)\s*$"
                         # Consignes des modèles de NOTES.md (nouveau-jeu, importer-jeu) laissées telles quelles.
                         r"|^(?:en\s+)?\d+\s+ou\s+\d+\s+phrases\b", re.I)


def _section_md(texte: str, titre: str) -> tuple[str, str]:
    """(titre exact de la section « ## <titre>… », premier paragraphe qui n'est pas un marqueur) ; ("", "") sinon."""
    for m in re.finditer(rf"^##[ \t]+({titre}\b[^\n]*?)[ \t]*\n(.*?)(?=^##?[ \t]|\Z)", texte, re.M | re.S | re.I):
        for p in re.split(r"\n\s*\n", m.group(2)):
            p = re.sub(r"\s*\n\s*", " ", p.strip())
            if p and not MARQUEUR_RE.match(p) and not p.startswith("<!--"):
                return m.group(1).strip(), p
    return "", ""


def cmd_initialiser(racine: Path, jeu: str) -> None:
    dj = C.dossier_jeu(racine, jeu)
    fichier = dj / "journal" / "journal.json"
    if fichier.exists():
        C.echec(f"{C.chemin_affiche(fichier, racine)} existe déjà : rien n'est écrasé. Modifie-le directement.")
    notes = dj / "NOTES.md"
    if not notes.is_file():
        C.echec(f"{C.chemin_affiche(notes, racine)} manque : termine d'abord /nouveau-jeu ou /importer-jeu.")
    texte = notes.read_text(encoding="utf-8-sig")
    if "Import : en cours" in texte:
        C.echec("NOTES.md contient encore « Import : en cours » : termine d'abord /importer-jeu.")
    m = re.search(r"^#[ \t]+(.+?)\s*$", texte, re.M)
    nom = m.group(1).strip() if m else jeu
    section, concept = _section_md(texte, "Concept")
    textes = [concept] if concept else []
    sources = [f"NOTES.md, section {section}"] if concept else []
    if C.modeles_dans(" ".join(textes)):
        textes, sources = [], []
    data = {
        "format": FORMAT,
        "jeu": jeu,
        "url": None,
        "titre": f"{nom}, le journal de construction",
        "surtitre": "Jeu Roblox",
        "etat_au": C.maintenant_iso(),
        "intro": INTRO_DEFAUT,
        "chiffres": [],
        "jeu_en_bref": {"titre": "", "texte": textes, "cartes": [], "note": "", "sources": sources},
        "methode": {"titre": "", "cartes": [], "intro_etapes": "", "etapes": [], "note": "", "sources": []},
        "fil": [],
        "decisions": [],
        "a_confirmer": [],
        "a_faire": [],
        "chantiers": {"au": None, "ouverts": [], "defauts": []},
        "fichiers": {
            "titre": "Où tout est rangé sur ton PC",
            "liste": [
                {"libelle": "Le jeu", "chemin": f"{racine.name}/jeux/{jeu}/", "note": ", relié à Studio par Script Sync."},
                {"libelle": "La mémoire du jeu", "chemin": "NOTES.md", "note": ""},
            ],
            "note": "",
        },
        "onglets": [],
        "pied": PIED_DEFAUT,
    }
    erreurs = valider(data, jeu, dj)
    if erreurs:
        C.echec("Squelette invalide :\n" + "\n".join(f"  - {e}" for e in erreurs))
    C.ecrire_json(fichier, data)
    print(f"{C.chemin_affiche(fichier, racine)} créé (titre « {data['titre']} », "
          f"{'concept repris de NOTES.md' if textes else 'concept introuvable dans NOTES.md'}).")
    print("Complète-le d'après NOTES.md, docs/DECISIONS.md, CHANGELOG.md et git log (rien d'inventé), "
          f"puis lance construire.py {jeu}.")


def _manifeste(journal: Path) -> dict | None:
    f = journal / "manifeste.json"
    if not f.is_file():
        return None
    try:
        m = C.lire_json(f)
    except (OSError, ValueError) as e:
        C.echec(f"manifeste.json illisible : {e}")
    if not isinstance(m, dict) or not isinstance(m.get("fichiers"), dict):
        C.echec("manifeste.json mal formé : clé « fichiers » attendue.")
    return m


def _verifier_a_jour(journal: Path, data: dict, jeu: str) -> None:
    page = _generer(data, jeu)
    index = journal / "index.html"
    if not index.is_file() or index.read_text(encoding="utf-8") != page:
        C.echec(f"index.html n'est pas à jour avec journal.json : lance d'abord construire.py {jeu}.")
    manquants = [o["cle"] for o in data.get("onglets") or [] if not (journal / "pages" / o["cle"] / "index.html").is_file()]
    if manquants:
        C.echec("Copie de page absente pour l'onglet " + ", ".join(manquants)
                + f" : lance preparer_pages.py {jeu}.")
    non_preparees = [o["cle"] for o in data.get("onglets") or [] if not copie_preparee(journal, o["cle"])]
    if non_preparees:
        C.echec("Copie non préparée (marqueur journal-projet absent, l'onglet afficherait le message de repli) : "
                + ", ".join(non_preparees) + f" : lance preparer_pages.py {jeu}.")


def cmd_publication(racine: Path, jeu: str) -> None:
    _, journal, data = _charger(racine, jeu)
    _verifier_a_jour(journal, data, jeu)
    actuels = fichiers_publies(journal, data)
    manifeste = _manifeste(journal)
    anciens = (manifeste or {}).get("fichiers", {})
    if manifeste is None:
        files = [p for p in actuels if p != "index.html"]
    else:
        files = [p for p in actuels if p != "index.html" and anciens.get(p) != C.sha256_fichier(journal / p)]
    supprimes = sorted(p for p in anciens if p != "index.html" and p not in actuels)
    sortie = {
        "file_path": C.chemin_affiche(journal / "index.html", racine),
        "root": C.chemin_affiche(journal, racine),
        "files": files,
        "supprimes": supprimes,
        "url": data.get("url"),
        "title": f"Journal {jeu}",
    }
    if data.get("url") is None:
        sortie["icon"] = "book"
    if manifeste and data.get("url") and manifeste.get("url") not in (None, data.get("url")):
        print(f"Attention : manifeste.json a été écrit pour {manifeste.get('url')}, pas pour {data['url']}.",
              file=sys.stderr)
    images = [p for p in files if re.search(r"\.(png|jpe?g|gif|webp|svg|avif)$", p, re.I)]
    if images:
        print(f"{len(images)} image(s) nouvelle(s) ou modifiée(s) à regarder (Read) avant de publier :", file=sys.stderr)
        for p in images:
            print(f"  {C.chemin_affiche(journal / p, racine)}", file=sys.stderr)
    if len(files) > 250:
        print(f"Attention : {len(files)} fichiers ; une publication en envoie au plus 255 : publie en plusieurs fois "
              "sur la même url.", file=sys.stderr)
    print(C.json_texte(sortie), end="")


def cmd_marquer_publie(racine: Path, jeu: str, url: str, forcer: bool) -> None:
    if not C.URL_ARTIFACT_RE.match(url or ""):
        C.echec(f"Adresse d'artifact invalide : {url!r} (https://claude.ai/artifact/<id>).")
    _, journal, data = _charger(racine, jeu)
    _verifier_a_jour(journal, data, jeu)
    actuelle = data.get("url")
    if actuelle is not None and actuelle != url and not forcer:
        C.echec(f"journal.json pointe vers {actuelle}, pas vers {url} : rien n'est écrit. "
                "Ajoute --forcer seulement si le journal a vraiment changé d'adresse.")
    if actuelle != url:
        data["url"] = url
        C.ecrire_json(journal / "journal.json", data)
    fichiers = {p: C.sha256_fichier(journal / p) for p in fichiers_publies(journal, data)}
    C.ecrire_json(journal / "manifeste.json", {"format": 1, "url": url, "publie_le": C.maintenant_iso(),
                                               "fichiers": fichiers})
    print(f"Journal {jeu} marqué publié sur {url} : manifeste.json écrit ({len(fichiers)} fichier(s)).")
    if actuelle is None:
        print("Première publication : note cette adresse dans NOTES.md.")


def main(argv: list[str] | None = None) -> int:
    C.console_utf8()
    p = argparse.ArgumentParser(description="Valide journal.json et génère la page du journal de projet d'un jeu.")
    p.add_argument("jeu")
    p.add_argument("--racine", help="racine du panel (par défaut : celle qui contient ce skill)")
    p.add_argument("--sortie", help="dossier où écrire index.html (par défaut : jeux/<Jeu>/journal/)")
    g = p.add_mutually_exclusive_group()
    g.add_argument("--verifier", action="store_true", help="valide seulement")
    g.add_argument("--initialiser", action="store_true", help="crée journal.json d'après NOTES.md")
    g.add_argument("--publication", action="store_true", help="JSON des fichiers à publier avec l'outil Artifact")
    g.add_argument("--marquer-publie", metavar="URL", help="après publication : url et manifeste.json")
    p.add_argument("--forcer", action="store_true", help="avec --marquer-publie : accepter une autre url")
    a = p.parse_args(argv)
    racine = C.racine_panel(a.racine)
    if a.verifier:
        cmd_verifier(racine, a.jeu)
    elif a.initialiser:
        cmd_initialiser(racine, a.jeu)
    elif a.publication:
        cmd_publication(racine, a.jeu)
    elif a.marquer_publie:
        cmd_marquer_publie(racine, a.jeu, a.marquer_publie, a.forcer)
    else:
        cmd_construire(racine, a.jeu, a.sortie)
    return 0


if __name__ == "__main__":
    raise SystemExit(C.lancer(main))
