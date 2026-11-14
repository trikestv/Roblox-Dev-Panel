# commun.py : fonctions partagées des scripts du skill journal-projet (bibliothèque standard seule, Python 3.10+).
#
# Chemins du panel et d'un jeu, lecture et écriture JSON (UTF-8, fins de ligne LF), dates et heures en français,
# détection des identifiants de modèle, URL d'artifact, empreintes sha256, chiffres compacts des tokens.

from __future__ import annotations

import errno
import hashlib
import json
import os
import re
import sys
from datetime import date, datetime, timedelta, timezone
from pathlib import Path, PurePosixPath

# .claude/skills/journal-projet/scripts/commun.py -> racine du panel 4 dossiers plus haut.
RACINE_DEFAUT = Path(__file__).resolve().parents[4]
DOSSIER_SKILL = Path(__file__).resolve().parents[1]
GABARIT = DOSSIER_SKILL / "gabarit" / "journal.html"

NOM_JEU_RE = re.compile(r"^[A-Za-z0-9][A-Za-z0-9 _.-]{0,63}$")
CLE_RE = re.compile(r"^[a-z0-9][a-z0-9-]{0,39}$")
COULEUR_RE = re.compile(r"^#[0-9a-fA-F]{6}$")
DATE_RE = re.compile(r"^\d{4}-\d{2}-\d{2}$")
URL_ARTIFACT_RE = re.compile(
    r"^https://claude\.ai/(?:artifact/[A-Za-z0-9_-]{6,64}"
    r"|code/artifact/[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12})$"
)
# Identifiants de modèle (un nom Fable, Opus, Sonnet ou Haiku suivi d'un numéro de version, ou « claude-<nom>-<n> ») : interdits dans les fichiers
# versionnés, on écrit « Claude » ou « des agents Claude ». Majuscule exigée pour la forme seule (évite les faux
# positifs dans du base64), toute casse après « claude- ».
# Séparateur : espace (y compris insécable U+00A0 et fine insécable U+202F, que la typographie française met entre un
# mot et un nombre), tiret, tiret insécable U+2011 ou souligné.
_SEP = r"[\s_\-\u2010\u2011]"
MODELE_RE = re.compile(
    rf"\b(?:Fable|Opus|Sonnet|Haiku|FABLE|OPUS|SONNET|HAIKU){_SEP}?v?\d+(?:[.,_-]\d+)*"
    rf"|\b[Cc]laude{_SEP}(?:fable|opus|sonnet|haiku){_SEP}?\d"
)

MOIS = ["janvier", "février", "mars", "avril", "mai", "juin", "juillet", "août", "septembre", "octobre",
        "novembre", "décembre"]
MOIS_COURTS = ["janv.", "févr.", "mars", "avr.", "mai", "juin", "juil.", "août", "sept.", "oct.", "nov.", "déc."]
NOMBRES = ["zéro", "un", "deux", "trois", "quatre", "cinq", "six", "sept", "huit", "neuf", "dix"]


def console_utf8() -> None:
    """Sortie en UTF-8 même sous Windows (console ou tube en cp1252)."""
    for flux in (sys.stdout, sys.stderr):
        try:
            flux.reconfigure(encoding="utf-8", errors="replace")
        except (AttributeError, ValueError):
            pass


def _sortie_coupee(erreur: OSError) -> bool:
    # Linux et macOS lèvent BrokenPipeError ; Windows lève OSError [Errno 22] (EINVAL) en écrivant dans un tube fermé.
    return isinstance(erreur, BrokenPipeError) or (os.name == "nt" and erreur.errno == errno.EINVAL)


def lancer(main) -> int:
    """Lance main() ; une sortie coupée (ex. « | head ») n'est pas une erreur : pas de trace, code 0."""
    try:
        code = main()
        sys.stdout.flush()
        return code
    except OSError as erreur:
        if not _sortie_coupee(erreur):
            raise
        try:
            # La sortie standard pointe vers nul : le vidage final de Python ne peut plus échouer.
            os.dup2(os.open(os.devnull, os.O_WRONLY), sys.stdout.fileno())
        except (OSError, ValueError):
            pass
        return 0


def echec(message: str, code: int = 1) -> None:
    print(message, file=sys.stderr)
    raise SystemExit(code)


def lire_json(chemin: Path):
    with open(chemin, encoding="utf-8-sig") as f:
        return json.load(f)


def json_texte(donnees) -> str:
    return json.dumps(donnees, ensure_ascii=False, indent=2) + "\n"


def ecrire_texte(chemin: Path, texte: str) -> bool:
    """Écrit en UTF-8 avec des fins de ligne LF ; ne réécrit pas un fichier identique. Rend True s'il a changé."""
    donnees = texte.encode("utf-8")
    if chemin.is_file() and chemin.read_bytes() == donnees:
        return False
    chemin.parent.mkdir(parents=True, exist_ok=True)
    tmp = chemin.with_name(chemin.name + ".tmp")
    tmp.write_bytes(donnees)
    os.replace(tmp, chemin)
    return True


def ecrire_json(chemin: Path, donnees) -> bool:
    return ecrire_texte(chemin, json_texte(donnees))


def racine_panel(valeur: str | None) -> Path:
    return Path(valeur).resolve() if valeur else RACINE_DEFAUT


def dossier_jeu(racine: Path, jeu: str) -> Path:
    if not NOM_JEU_RE.match(jeu or "") or ".." in jeu:
        echec(f"Nom de jeu invalide : « {jeu} » (un dossier de jeux/, sans chemin).")
    dossier = racine / "jeux" / jeu
    if not dossier.is_dir():
        echec(f"Jeu introuvable : {chemin_affiche(dossier, racine)} n'existe pas.")
    return dossier


def chemin_affiche(chemin: Path, racine: Path) -> str:
    """Chemin relatif à la racine du panel, avec des « / » (messages, JSON)."""
    try:
        return chemin.resolve().relative_to(racine.resolve()).as_posix()
    except ValueError:
        return chemin.as_posix()


def chemin_relatif_sur(base: Path, relatif: str, limite: Path) -> Path | None:
    """Résout `relatif` (chemin relatif, « / » ou « \\ ») depuis `base` ; None s'il est absolu ou sort de `limite`."""
    if not isinstance(relatif, str) or not relatif.strip():
        return None
    rel = relatif.replace("\\", "/")
    if rel.startswith("/") or re.match(r"^[A-Za-z]:", rel) or "\x00" in rel:
        return None
    cible = Path(os.path.normpath(base / PurePosixPath(rel)))
    lim = Path(os.path.normpath(limite))
    try:
        cible.relative_to(lim)
        # Un lien symbolique en chemin ne doit pas faire sortir de la limite (ex. docs/lien -> /etc).
        cible.resolve().relative_to(lim.resolve())
    except (ValueError, OSError, RuntimeError):
        return None
    return cible


def sha256_fichier(chemin: Path) -> str:
    h = hashlib.sha256()
    with open(chemin, "rb") as f:
        for bloc in iter(lambda: f.read(1 << 20), b""):
            h.update(bloc)
    return h.hexdigest()


def modeles_dans(texte: str) -> list[str]:
    return [m.group(0) for m in MODELE_RE.finditer(texte)]


DATA_URI_RE = re.compile(r"data:[^\"')\s]+")
EXTENSIONS_TEXTE = {".html", ".htm", ".js", ".mjs", ".css", ".json", ".svg", ".txt", ".md", ".xml"}


def modeles_dans_fichier(chemin: Path, tout_fichier: bool = False) -> list[tuple[int, str]]:
    """(ligne, identifiant) des identifiants de modèle d'un fichier texte (html, js, css, json…, ou tout fichier si
    `tout_fichier`) ; les data: URI en base64 sont ignorées."""
    if not tout_fichier and chemin.suffix.lower() not in EXTENSIONS_TEXTE:
        return []
    try:
        texte = chemin.read_bytes().decode("utf-8", errors="replace")
    except OSError:
        return []
    out = []
    for n, ligne in enumerate(texte.splitlines(), 1):
        for m in modeles_dans(DATA_URI_RE.sub("", ligne)):
            out.append((n, m))
    return out


# ---- Dates et heures ----

def lire_date(texte) -> date | None:
    if not isinstance(texte, str) or not DATE_RE.match(texte):
        return None
    try:
        return date.fromisoformat(texte)
    except ValueError:
        return None


def lire_instant(texte, offset_exige: bool = False) -> datetime | None:
    """ISO 8601 (« Z » accepté). Sans décalage horaire : None si `offset_exige`, sinon considéré UTC."""
    if not isinstance(texte, str) or not re.match(r"^\d{4}-\d{2}-\d{2}[T ]\d{2}:\d{2}", texte):
        return None
    t = texte.strip()
    if t.endswith(("Z", "z")):
        t = t[:-1] + "+00:00"
    # Python 3.10 : fromisoformat n'accepte que 3 ou 6 décimales.
    m = re.match(r"^(.*T\d{2}:\d{2}:\d{2})\.(\d+)(.*)$", t)
    if m:
        t = f"{m.group(1)}.{(m.group(2) + '000000')[:6]}{m.group(3)}"
    try:
        dt = datetime.fromisoformat(t)
    except ValueError:
        return None
    if dt.tzinfo is None:
        if offset_exige:
            return None
        dt = dt.replace(tzinfo=timezone.utc)
    return dt


def jour_fr(n: int) -> str:
    return "1er" if n == 1 else str(n)


def date_longue(d: date, annee: bool = False) -> str:
    """« 1er novembre », « 14 novembre 2026 »."""
    texte = f"{jour_fr(d.day)} {MOIS[d.month - 1]}"
    return f"{texte} {d.year}" if annee else texte


def date_courte(d: date) -> str:
    """« 1 nov. » (colonne Date du tableau des décisions)."""
    return f"{d.day} {MOIS_COURTS[d.month - 1]}"


def heure_fr(h: int, m: int) -> str:
    """« 2 h », « 1 h 45 », « 14 h 05 »."""
    return f"{h} h" if m == 0 else f"{h} h {m:02d}"


def instant_fr(dt: datetime, annee: bool = True) -> str:
    """« 14 novembre 2026, 2 h » : l'heure locale écrite dans la chaîne ISO (son décalage), sans conversion."""
    return f"{date_longue(dt.date(), annee)}, {heure_fr(dt.hour, dt.minute)}"


def plage_fr(du: date, au: date | None) -> str:
    """« 1er novembre », « 5 et 6 novembre », « Du 5 au 8 novembre », « 31 octobre et 1er novembre »."""
    if au is None or au == du:
        return date_longue(du)
    annee = du.year != au.year
    if au - du == timedelta(days=1):
        if du.month == au.month and not annee:
            return f"{jour_fr(du.day)} et {jour_fr(au.day)} {MOIS[au.month - 1]}"
        return f"{date_longue(du, annee)} et {date_longue(au, annee)}"
    if du.month == au.month and not annee:
        return f"Du {jour_fr(du.day)} au {jour_fr(au.day)} {MOIS[au.month - 1]}"
    return f"Du {date_longue(du, annee)} au {date_longue(au, annee)}"


def nombre_fr(n: int) -> str:
    return NOMBRES[n] if 0 <= n < len(NOMBRES) else str(n)


def maintenant_iso() -> str:
    return datetime.now().astimezone().replace(microsecond=0).isoformat()


def tokens_compacts(n: int) -> str:
    """820 -> « 820 », 1 234 -> « 1,2 k », 820 000 -> « 820 k », 39 400 000 -> « 39,4 M », 9,9 G."""
    n = int(n)
    if n < 1000:
        return str(n)
    for diviseur, unite in ((1000, "k"), (1_000_000, "M"), (1_000_000_000, "G")):
        v = n / diviseur
        texte = f"{v:.1f}" if v < 99.95 else f"{v:.0f}"
        if unite != "G" and float(texte) >= 1000:
            continue
        return texte.removesuffix(".0").replace(".", ",") + f" {unite}"
    return str(n)
