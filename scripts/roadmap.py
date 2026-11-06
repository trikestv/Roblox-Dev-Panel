#!/usr/bin/env python3
# roadmap.py : roadmap de chaque jeu (jeux/<Jeu>/ROADMAP.json) et chrono du temps de travail réel de Claude.
#
# Lancement depuis la racine du panel : python scripts/roadmap.py <commande>   (Python 3.10+, bibliothèque standard)
#   valider <Jeu> | --tous             schéma, ids, phases, dépendances, cycles, cohérence des statuts (code 1 si erreur)
#   etat <Jeu> [--json]                pourcentage, statuts, étape active, totaux, calibration, reste ajusté
#   demarrer <Jeu> <id> [--rouvrir]    étape en_cours + pointeur .claude/roadmap-actif.json (une seule étape active)
#   pause                              retire le pointeur (l'étape reste en_cours)
#   terminer <Jeu> <id> [--non-mesure] étape terminée, réel comparé à l'estimé
#   bloquer <Jeu> <id> "<raison>"  /  reprendre <Jeu> <id>
#   ajouter-temps <Jeu> <id> <secondes> --source workflow
#   hook-debut / hook-fin              hooks UserPromptSubmit / Stop (JSON du hook sur stdin) : silencieux, code 0
#   hook-attente / hook-reprise        début / fin d'une attente de l'utilisateur dans le tour (permission, question,
#                                      plan à approuver, dialogue MCP) : ce temps n'est pas crédité
#   hook-fin-session                   hook SessionEnd : retire le marqueur du tour de la session (rien n'est crédité)
#   calibration [--json]               ratio réel / estimé sur toutes les étapes terminées et mesurées
#
# Racine du panel : --racine, sinon la variable ROADMAP_RACINE, sinon le dossier parent de scripts/.
# État d'exécution (non versionné) : .claude/roadmap-actif.json et .claude/roadmap-tours/<session_id>.json.
# Marqueur de tour : {"debut": ISO, "attentes": [{"debut": ISO, "fin": ISO}], "attente_depuis": ISO}
#   attentes = attentes de l'utilisateur déjà closes dans ce tour (facultatif) ; attente_depuis = attente en cours
#   (absente s'il n'y en a pas). Un ancien marqueur avec seulement « debut » reste valide.
# Écritures atomiques (fichier temporaire puis remplacement), maj_le mis à jour, champs inconnus conservés.
# Commandes qui écrivent et hooks qui écrivent : sous le verrou .claude/.roadmap.lock (deux sessions de Claude en même temps).

from __future__ import annotations

import argparse
import json
import math
import os
import re
import sys
import tempfile
import time
from datetime import date, datetime, timedelta, timezone
from pathlib import Path

FORMAT = 1
STATUTS = ("a_faire", "en_cours", "terminee", "bloquee")
LIBELLES = {"a_faire": "à faire", "en_cours": "en cours", "terminee": "terminée", "bloquee": "bloquée"}
SOURCES = ("tour", "workflow")
RE_JEU = re.compile(r"^[A-Za-z][A-Za-z0-9_]{0,49}$")
RE_ETAPE = re.compile(r"^e\d{2,3}$")
RE_PHASE = re.compile(r"^[A-Za-z0-9_-]{1,32}$")
RE_SESSION = re.compile(r"^[A-Za-z0-9][A-Za-z0-9._-]{0,199}$")
RE_DATE = re.compile(r"^\d{4}-\d{2}-\d{2}$")
# Péremption d'un marqueur de tour (tour interrompu sans hook Stop), mesurée sur le TRAVAIL de Claude (temps écoulé
# moins les attentes de l'utilisateur) : un dialogue laissé ouvert toute la nuit ne périme pas le tour. Garde-fou
# absolu : 48 h écoulées depuis le début du tour, attentes comprises (session tuée pendant une attente).
DUREE_MAX_TOUR_S = 6 * 3600
DUREE_MAX_MARQUEUR_S = 48 * 3600
AJOUT_MAX_S = 48 * 3600
VERROU_ATTENTE_S = 5.0  # attente maximale du verrou (le hook a 15 s en tout)
VERROU_PERIME_S = 60.0  # verrou plus vieux : processus tué en pleine écriture, on le retire
VERROU_ATTENTE_FIN_SESSION_S = 0.5  # hook SessionEnd : il doit finir vite, il supprime le marqueur même sans verrou
COMMANDES_ECRITURE = ("demarrer", "pause", "terminer", "bloquer", "reprendre", "ajouter-temps")
# Au plus 500 attentes par tour : au-delà (tour pathologique), les suivantes sont ignorées et leur temps est crédité
# comme du travail. Seules les 500 premières entrées de « attentes » sont lues (même règle dans l'application).
ATTENTES_MAX = 500
# Événements de hook qui ouvrent une attente de l'utilisateur.
NOTIFICATIONS_ATTENTE = ("permission_prompt", "elicitation_dialog", "elicitation_url_dialog")
OUTILS_ATTENTE = ("AskUserQuestion", "ExitPlanMode")


class ErreurRoadmap(Exception):
    """Erreur d'utilisation ou de fichier, affichée en français et suivie du code 1."""


# ---------------------------------------------------------------------------------------------------------------
# Temps


def maintenant() -> datetime:
    # ROADMAP_MAINTENANT (ISO) : horloge figée, réservée aux tests.
    force = os.environ.get("ROADMAP_MAINTENANT")
    if force:
        d = lire_iso(force)
        if d is not None:
            return d
    return datetime.now(timezone.utc).replace(microsecond=0)


def iso(d: datetime) -> str:
    return d.astimezone(timezone.utc).replace(microsecond=0).strftime("%Y-%m-%dT%H:%M:%SZ")


def lire_iso(texte: object) -> datetime | None:
    if not isinstance(texte, str) or not texte:
        return None
    t = texte.strip()
    if t.endswith(("Z", "z")):
        t = t[:-1] + "+00:00"
    try:
        d = datetime.fromisoformat(t)
    except ValueError:
        return None
    if d.tzinfo is None:
        d = d.replace(tzinfo=timezone.utc)
    return d


def duree_texte(secondes: float | None) -> str:
    if secondes is None:
        return "non mesuré"
    s = int(round(secondes))
    h, reste = divmod(s, 3600)
    m, s = divmod(reste, 60)
    if h:
        return f"{h} h {m:02d} min"
    if m:
        return f"{m} min {s:02d} s" if s else f"{m} min"
    return f"{s} s"


def minutes_texte(minutes: float) -> str:
    return duree_texte(minutes * 60)


def nombre_fr(x: float, decimales: int = 2) -> str:
    return f"{x:.{decimales}f}".replace(".", ",")


def arrondi(x: float) -> int:
    # Arrondi au plus proche, 0,5 vers le haut (comme Math.round côté application).
    return int(math.floor(x + 0.5))


# ---------------------------------------------------------------------------------------------------------------
# Chemins et fichiers


class Panel:
    def __init__(self, racine: Path):
        self.racine = racine.resolve()
        self.jeux = self.racine / "jeux"
        self.claude = self.racine / ".claude"
        self.actif = self.claude / "roadmap-actif.json"
        self.tours = self.claude / "roadmap-tours"
        self.verrou = self.claude / ".roadmap.lock"

    def dossier_jeu(self, jeu: str) -> Path:
        if not isinstance(jeu, str) or not RE_JEU.match(jeu):
            raise ErreurRoadmap(
                f"Nom de jeu invalide : « {jeu} » (une lettre puis lettres, chiffres ou _, 50 caractères au plus)."
            )
        dossier = (self.jeux / jeu).resolve()
        if dossier.parent != self.jeux.resolve():
            raise ErreurRoadmap(f"Le jeu « {jeu} » sort du dossier jeux/.")
        return dossier

    def fichier_roadmap(self, jeu: str) -> Path:
        return self.dossier_jeu(jeu) / "ROADMAP.json"

    def jeux_avec_roadmap(self) -> list[str]:
        if not self.jeux.is_dir():
            return []
        noms = []
        for d in sorted(self.jeux.iterdir(), key=lambda p: p.name.lower()):
            if d.is_dir() and RE_JEU.match(d.name) and (d / "ROADMAP.json").is_file():
                noms.append(d.name)
        return noms

    def tous_les_jeux(self) -> list[str]:
        if not self.jeux.is_dir():
            return []
        return sorted((d.name for d in self.jeux.iterdir() if d.is_dir() and RE_JEU.match(d.name)), key=str.lower)


def lire_json(chemin: Path) -> object:
    with open(chemin, "r", encoding="utf-8-sig") as f:
        return json.load(f)


def ecrire_json_atomique(chemin: Path, donnees: object) -> None:
    texte = json.dumps(donnees, ensure_ascii=False, indent=2) + "\n"
    chemin.parent.mkdir(parents=True, exist_ok=True)
    fd, temp = tempfile.mkstemp(prefix=f".{chemin.name}.", suffix=".tmp", dir=str(chemin.parent))
    try:
        with os.fdopen(fd, "w", encoding="utf-8", newline="\n") as f:
            f.write(texte)
            f.flush()
            os.fsync(f.fileno())
        # Windows : le remplacement échoue si un autre programme lit le fichier à cet instant ; on réessaie.
        for essai in range(10):
            try:
                os.replace(temp, chemin)
                break
            except PermissionError:
                if essai == 9:
                    raise
                time.sleep(0.05)
    except BaseException:
        try:
            os.unlink(temp)
        except OSError:
            pass
        raise


def supprimer(chemin: Path) -> None:
    try:
        chemin.unlink()
    except FileNotFoundError:
        pass


class Verrou:
    """Verrou inter-processus par création exclusive d'un fichier (Windows et Linux, bibliothèque standard).

    Évite qu'un hook de fin de tour et la CLI d'une autre session lisent puis réécrivent la même roadmap en même
    temps (mise à jour perdue). Sans dossier panel, rien à protéger : pas de verrou.
    """

    def __init__(self, panel: Panel, attente_s: float = VERROU_ATTENTE_S):
        self.chemin = panel.verrou
        self.pris = False
        self.actif = panel.racine.is_dir()
        self.attente_s = attente_s

    def __enter__(self) -> "Verrou":
        if not self.actif:
            return self
        self.chemin.parent.mkdir(exist_ok=True)
        limite = time.monotonic() + self.attente_s
        while True:
            try:
                fd = os.open(str(self.chemin), os.O_CREAT | os.O_EXCL | os.O_WRONLY)
            except (FileExistsError, PermissionError):  # Windows : PermissionError si le verrou est en cours de suppression
                try:
                    perime = time.time() - self.chemin.stat().st_mtime > VERROU_PERIME_S
                except OSError:
                    perime = False
                if perime:
                    try:
                        supprimer(self.chemin)
                    except OSError:
                        pass
                    continue
                if time.monotonic() > limite:
                    raise ErreurRoadmap(
                        f"Roadmap occupée par un autre processus ({self.chemin.name}) : réessaie dans un instant "
                        f"(verrou de plus de {int(VERROU_PERIME_S)} s retiré automatiquement)."
                    ) from None
                time.sleep(0.05)
                continue
            with os.fdopen(fd, "w", encoding="utf-8") as f:
                f.write(str(os.getpid()))
            self.pris = True
            return self

    def __exit__(self, *exc: object) -> None:
        if self.pris:
            supprimer(self.chemin)
            self.pris = False


def charger_roadmap(panel: Panel, jeu: str) -> dict:
    chemin = panel.fichier_roadmap(jeu)
    if not chemin.is_file():
        raise ErreurRoadmap(
            f"Pas de roadmap pour {jeu} : {chemin.relative_to(panel.racine).as_posix()} est absent "
            "(skill roadmap pour la créer)."
        )
    try:
        donnees = lire_json(chemin)
    except (OSError, UnicodeDecodeError) as e:
        raise ErreurRoadmap(f"Lecture impossible de {chemin.name} ({jeu}) : {e}") from e
    except json.JSONDecodeError as e:
        raise ErreurRoadmap(f"JSON invalide dans jeux/{jeu}/ROADMAP.json, ligne {e.lineno}, colonne {e.colno} : {e.msg}") from e
    if not isinstance(donnees, dict):
        raise ErreurRoadmap(f"jeux/{jeu}/ROADMAP.json doit contenir un objet JSON.")
    return donnees


def sauver_roadmap(panel: Panel, jeu: str, donnees: dict) -> None:
    donnees["maj_le"] = iso(maintenant())
    ecrire_json_atomique(panel.fichier_roadmap(jeu), donnees)


def trouver_etape(donnees: dict, id_etape: str) -> dict:
    for e in donnees.get("etapes") or []:
        if isinstance(e, dict) and e.get("id") == id_etape:
            return e
    raise ErreurRoadmap(f"Étape « {id_etape} » introuvable dans la roadmap de {donnees.get('jeu', '?')}.")


# ---------------------------------------------------------------------------------------------------------------
# Validation


def est_nombre(x: object) -> bool:
    return isinstance(x, (int, float)) and not isinstance(x, bool) and math.isfinite(x)


def valider_donnees(donnees: object, jeu: str) -> tuple[list[str], list[str]]:
    """Renvoie (erreurs, avertissements) en français."""
    err: list[str] = []
    avert: list[str] = []
    if not isinstance(donnees, dict):
        return ["la racine du fichier doit être un objet JSON"], avert

    if donnees.get("format") != FORMAT:
        err.append(f"« format » doit valoir {FORMAT} (trouvé : {donnees.get('format')!r})")
    if donnees.get("jeu") != jeu:
        err.append(f"« jeu » doit valoir « {jeu} », le nom du dossier (trouvé : {donnees.get('jeu')!r})")
    if not isinstance(donnees.get("objectif"), str) or not donnees.get("objectif", "").strip():
        err.append("« objectif » manquant ou vide (une phrase : ce que veut dire « version 1 publiable »)")
    creee = donnees.get("creee_le")
    if not isinstance(creee, str) or not RE_DATE.match(creee):
        err.append(f"« creee_le » doit être une date AAAA-MM-JJ (trouvé : {creee!r})")
    else:
        try:
            date.fromisoformat(creee)
        except ValueError:
            err.append(f"« creee_le » n'est pas une date valide : {creee}")
    if lire_iso(donnees.get("maj_le")) is None:
        err.append(f"« maj_le » doit être une date ISO 8601 (trouvé : {donnees.get('maj_le')!r})")

    phases = donnees.get("phases")
    ids_phases: set[str] = set()
    if not isinstance(phases, list):
        err.append("« phases » doit être une liste")
        phases = []
    for i, p in enumerate(phases):
        ou = f"phases[{i}]"
        if not isinstance(p, dict):
            err.append(f"{ou} doit être un objet")
            continue
        pid = p.get("id")
        if not isinstance(pid, str) or not RE_PHASE.match(pid):
            err.append(f"{ou} : id de phase invalide {pid!r}")
        elif pid in ids_phases:
            err.append(f"{ou} : id de phase en double « {pid} »")
        else:
            ids_phases.add(pid)
        if not isinstance(p.get("titre"), str) or not p.get("titre", "").strip():
            err.append(f"{ou} ({pid}) : « titre » manquant ou vide")
        if "description" in p and not isinstance(p["description"], str):
            err.append(f"{ou} ({pid}) : « description » doit être un texte")

    etapes = donnees.get("etapes")
    if not isinstance(etapes, list):
        err.append("« etapes » doit être une liste")
        etapes = []
    ids: dict[str, dict] = {}
    for i, e in enumerate(etapes):
        if not isinstance(e, dict):
            err.append(f"etapes[{i}] doit être un objet")
            continue
        eid = e.get("id")
        if not isinstance(eid, str) or not RE_ETAPE.match(eid):
            err.append(f"etapes[{i}] : id invalide {eid!r} (attendu e01, e02… : « e » puis 2 ou 3 chiffres)")
        elif eid in ids:
            err.append(f"etapes[{i}] : id en double « {eid} »")
        else:
            ids[eid] = e

    for i, e in enumerate(etapes):
        if not isinstance(e, dict):
            continue
        eid = e.get("id")
        ou = f"étape {eid}" if isinstance(eid, str) else f"etapes[{i}]"
        if e.get("phase") not in ids_phases:
            err.append(f"{ou} : phase inconnue {e.get('phase')!r}")
        if not isinstance(e.get("titre"), str) or not e.get("titre", "").strip():
            err.append(f"{ou} : « titre » manquant ou vide")
        if "description" in e and not isinstance(e["description"], str):
            err.append(f"{ou} : « description » doit être un texte")
        crit = e.get("criteres")
        if not isinstance(crit, list) or not all(isinstance(c, str) and c.strip() for c in crit):
            err.append(f"{ou} : « criteres » doit être une liste de textes non vides")
        elif not crit:
            avert.append(f"{ou} : aucun critère d'acceptation")
        if "skills" in e and (not isinstance(e["skills"], list) or not all(isinstance(s, str) for s in e["skills"])):
            err.append(f"{ou} : « skills » doit être une liste de noms")
        if "notes" in e and not isinstance(e["notes"], str):
            err.append(f"{ou} : « notes » doit être un texte")

        deps = e.get("dependances", [])
        if not isinstance(deps, list) or not all(isinstance(d, str) for d in deps):
            err.append(f"{ou} : « dependances » doit être une liste d'ids d'étapes")
        else:
            for d in deps:
                if d == eid:
                    err.append(f"{ou} : dépend d'elle-même")
                elif d not in ids:
                    err.append(f"{ou} : dépendance inconnue « {d} »")

        statut = e.get("statut")
        if statut not in STATUTS:
            err.append(f"{ou} : statut invalide {statut!r} (a_faire, en_cours, terminee ou bloquee)")
        if statut == "bloquee":
            if not isinstance(e.get("bloquee_raison"), str) or not e.get("bloquee_raison", "").strip():
                err.append(f"{ou} : bloquée sans « bloquee_raison »")
        elif "bloquee_raison" in e:
            err.append(f"{ou} : « bloquee_raison » présent alors que l'étape n'est pas bloquée")

        est = e.get("estimation_min")
        if not est_nombre(est) or est <= 0:
            err.append(f"{ou} : « estimation_min » doit être un nombre de minutes > 0 (trouvé : {est!r})")
        elif est > 480:
            avert.append(f"{ou} : estimation de {est} min, à découper en étapes plus petites")

        reel = e.get("reel_s")
        sessions = e.get("sessions")
        if "reel_s" not in e:
            err.append(f"{ou} : champ « reel_s » manquant (0, ou null si non mesuré)")
            reel = "invalide"
        elif reel is not None and (not est_nombre(reel) or reel < 0):
            err.append(f"{ou} : « reel_s » doit être un nombre de secondes ≥ 0 ou null (trouvé : {reel!r})")
            reel = "invalide"
        if not isinstance(sessions, list):
            err.append(f"{ou} : « sessions » doit être une liste")
        else:
            total = 0.0
            sessions_ok = True
            for j, s in enumerate(sessions):
                ous = f"{ou}, sessions[{j}]"
                if not isinstance(s, dict):
                    err.append(f"{ous} doit être un objet")
                    sessions_ok = False
                    continue
                if lire_iso(s.get("debut")) is None or lire_iso(s.get("fin")) is None:
                    err.append(f"{ous} : « debut » et « fin » doivent être des dates ISO 8601")
                if not est_nombre(s.get("duree_s")) or s.get("duree_s") < 0:
                    err.append(f"{ous} : « duree_s » doit être un nombre ≥ 0")
                    sessions_ok = False
                else:
                    total += s["duree_s"]
                if s.get("source") not in SOURCES:
                    err.append(f"{ous} : « source » doit valoir tour ou workflow")
                if "attente_s" in s and (not est_nombre(s["attente_s"]) or s["attente_s"] < 0):
                    err.append(f"{ous} : « attente_s » (attente de l'utilisateur exclue) doit être un nombre ≥ 0")
            if sessions_ok:
                if reel is None and sessions:
                    err.append(f"{ou} : « reel_s » est null alors que des sessions sont enregistrées")
                elif est_nombre(reel) and abs(reel - total) > 1:
                    err.append(f"{ou} : « reel_s » ({reel}) ≠ somme des sessions ({total:g}) : ne pas les éditer à la main")

        debut, fin = e.get("debut_le"), e.get("fin_le")
        for champ, val in (("debut_le", debut), ("fin_le", fin)):
            if val is not None and lire_iso(val) is None:
                err.append(f"{ou} : « {champ} » doit être une date ISO 8601 ou null")
            if champ not in e:
                err.append(f"{ou} : champ « {champ} » manquant (null si inconnu)")
        if statut == "terminee" and fin is None:
            err.append(f"{ou} : terminée sans « fin_le »")
        if statut in ("a_faire", "en_cours", "bloquee") and fin is not None:
            err.append(f"{ou} : « fin_le » renseigné alors que l'étape n'est pas terminée")
        if statut == "en_cours" and debut is None:
            err.append(f"{ou} : en cours sans « debut_le »")
        if statut == "a_faire" and debut is not None:
            avert.append(f"{ou} : à faire mais « debut_le » renseigné")
        d1, d2 = lire_iso(debut), lire_iso(fin)
        if d1 and d2 and d2 < d1:
            avert.append(f"{ou} : « fin_le » antérieur à « debut_le »")
        if statut == "terminee" and isinstance(deps, list):
            for d in deps:
                if d in ids and ids[d].get("statut") != "terminee":
                    avert.append(f"{ou} : terminée alors que sa dépendance {d} ne l'est pas")

    # Cycles (parcours en profondeur, trois couleurs).
    couleur: dict[str, int] = {}
    cycles: list[str] = []

    def visiter(n: str, pile: list[str]) -> None:
        couleur[n] = 1
        deps_n = ids[n].get("dependances", [])
        for d in deps_n if isinstance(deps_n, list) else []:
            if d not in ids or d == n:
                continue
            if couleur.get(d) == 1:
                cycle = pile[pile.index(d):] + [d] if d in pile else [n, d]
                cycles.append(" → ".join(cycle))
            elif couleur.get(d) is None:
                visiter(d, pile + [d])
        couleur[n] = 2

    for n in ids:
        if couleur.get(n) is None:
            visiter(n, [n])
    for c in cycles:
        err.append(f"cycle de dépendances : {c}")
    return err, avert


def valider_jeu(panel: Panel, jeu: str) -> tuple[list[str], list[str]]:
    try:
        donnees = charger_roadmap(panel, jeu)
    except ErreurRoadmap as e:
        return [str(e)], []
    return valider_donnees(donnees, jeu)


def exiger_valide(donnees: dict, jeu: str) -> None:
    err, _ = valider_donnees(donnees, jeu)
    if err:
        raise ErreurRoadmap(
            f"La roadmap de {jeu} est invalide, rien n'a été modifié :\n"
            + "\n".join(f"  - {m}" for m in err)
            + f"\nCorrige-la puis relance (python scripts/roadmap.py valider {jeu})."
        )


# ---------------------------------------------------------------------------------------------------------------
# Calculs


def etapes_valides(donnees: dict) -> list[dict]:
    return [e for e in donnees.get("etapes") or [] if isinstance(e, dict)]


def estimation(e: dict) -> float:
    v = e.get("estimation_min")
    return float(v) if est_nombre(v) and v > 0 else 0.0


def pourcentage(donnees: dict) -> int:
    etapes = etapes_valides(donnees)
    total = sum(estimation(e) for e in etapes)
    if total <= 0:
        return 0
    fait = sum(estimation(e) for e in etapes if e.get("statut") == "terminee")
    return arrondi(100 * fait / total)


def base_calibration(roadmaps: list[dict]) -> tuple[float, float, int]:
    reel_min = 0.0
    est_min = 0.0
    n = 0
    for donnees in roadmaps:
        for e in etapes_valides(donnees):
            reel = e.get("reel_s")
            if e.get("statut") == "terminee" and est_nombre(reel) and reel > 0 and estimation(e) > 0:
                reel_min += reel / 60
                est_min += estimation(e)
                n += 1
    return reel_min, est_min, n


def ratio_calibration(roadmaps: list[dict]) -> float | None:
    reel_min, est_min, n = base_calibration(roadmaps)
    if n == 0 or est_min <= 0:
        return None
    return reel_min / est_min


def toutes_les_roadmaps(panel: Panel) -> list[dict]:
    resultat = []
    for jeu in panel.jeux_avec_roadmap():
        try:
            donnees = lire_json(panel.fichier_roadmap(jeu))
        except (OSError, ValueError):
            continue
        if isinstance(donnees, dict):
            resultat.append(donnees)
    return resultat


def lire_actif(panel: Panel) -> dict | None:
    try:
        actif = lire_json(panel.actif)
    except (OSError, ValueError):
        return None
    if not isinstance(actif, dict) or not isinstance(actif.get("jeu"), str) or not isinstance(actif.get("etape"), str):
        return None
    if not RE_JEU.match(actif["jeu"]) or not RE_ETAPE.match(actif["etape"]):
        return None
    return actif


def calculer_etat(panel: Panel, jeu: str, donnees: dict) -> dict:
    etapes = etapes_valides(donnees)
    comptes = {s: 0 for s in STATUTS}
    for e in etapes:
        if e.get("statut") in comptes:
            comptes[e["statut"]] += 1
    total = sum(estimation(e) for e in etapes)
    termine = sum(estimation(e) for e in etapes if e.get("statut") == "terminee")
    reste = total - termine
    reel = sum(e["reel_s"] for e in etapes if est_nombre(e.get("reel_s")))
    ratio = ratio_calibration(toutes_les_roadmaps(panel))
    reste_ajuste = reste * ratio if ratio is not None else reste

    phases = []
    for p in donnees.get("phases") or []:
        if not isinstance(p, dict):
            continue
        dans = [e for e in etapes if e.get("phase") == p.get("id")]
        t = sum(estimation(e) for e in dans)
        f = sum(estimation(e) for e in dans if e.get("statut") == "terminee")
        phases.append(
            {
                "id": p.get("id"),
                "titre": p.get("titre"),
                "pourcentage": arrondi(100 * f / t) if t > 0 else 0,
                "etapes": len(dans),
                "terminees": sum(1 for e in dans if e.get("statut") == "terminee"),
            }
        )

    actif = lire_actif(panel)
    etape_active = None
    if actif:
        titre = None
        if actif["jeu"] == jeu:
            titre = next((e.get("titre") for e in etapes if e.get("id") == actif["etape"]), None)
        etape_active = {
            "jeu": actif["jeu"],
            "etape": actif["etape"],
            "titre": titre,
            "depuis": actif.get("depuis"),
            "dans_ce_jeu": actif["jeu"] == jeu,
        }

    attente = attente_en_cours(panel, maintenant())
    err, avert = valider_donnees(donnees, jeu)
    return {
        "jeu": jeu,
        "objectif": donnees.get("objectif"),
        "maj_le": donnees.get("maj_le"),
        "pourcentage": pourcentage(donnees),
        "statuts": comptes,
        "total_etapes": len(etapes),
        "etape_active": etape_active,
        "attente_utilisateur_depuis": iso(attente) if attente else None,
        "estime_total_min": round(total, 2),
        "estime_termine_min": round(termine, 2),
        "reste_min": round(reste, 2),
        "reel_mesure_s": int(round(reel)),
        "calibration": round(ratio, 4) if ratio is not None else None,
        "reste_ajuste_min": round(reste_ajuste, 2),
        "phases": phases,
        "valide": not err,
        "erreurs": err,
        "avertissements": avert,
    }


# ---------------------------------------------------------------------------------------------------------------
# Chrono : tours de Claude et étape active


def lire_marqueur(chemin: Path) -> dict | None:
    """Marqueur de tour lu avec tolérance : une date ou une attente invalide est ignorée, jamais d'exception.

    Renvoie {"brut": dict lu, "debut": datetime | None, "attentes": [(début, fin)], "attentes_brutes": [dict],
    "attente_depuis": datetime | None}, ou None si le fichier est absent, illisible ou n'est pas un objet JSON.
    """
    try:
        brut = lire_json(chemin)
    except (OSError, ValueError, RecursionError):
        return None
    if not isinstance(brut, dict):
        return None
    attentes: list[tuple[datetime, datetime]] = []
    attentes_brutes: list[dict] = []
    liste = brut.get("attentes")
    # Seules les ATTENTES_MAX premières entrées sont lues (liste énorme : le reste est ignoré).
    for a in liste[:ATTENTES_MAX] if isinstance(liste, list) else []:
        if not isinstance(a, dict):
            continue
        d, f = lire_iso(a.get("debut")), lire_iso(a.get("fin"))
        if d is not None and f is not None and f >= d:
            attentes.append((d, f))
            attentes_brutes.append({"debut": a["debut"], "fin": a["fin"]})
    return {
        "brut": brut,
        "debut": lire_iso(brut.get("debut")),
        "attentes": attentes,
        "attentes_brutes": attentes_brutes,
        "attente_depuis": lire_iso(brut.get("attente_depuis")),
    }


def attente_coherente(m: dict | None, t: datetime) -> datetime | None:
    """Début de l'attente en cours du marqueur si elle est cohérente (début du tour <= attente_depuis <= t), sinon
    None. Règle unique de hook_attente, hook_reprise, attentes_jusqu_a et attente_en_cours (et de l'application)."""
    if not m or m["debut"] is None:
        return None
    depuis = m["attente_depuis"]
    if depuis is None or depuis < m["debut"] or depuis > t:
        return None
    return depuis


def attentes_jusqu_a(m: dict | None, fin: datetime) -> list[tuple[datetime, datetime]]:
    """Attentes du tour vues à l'instant « fin » : les closes, plus l'attente en cours comptée jusqu'à « fin »."""
    if not m:
        return []
    attentes = list(m["attentes"])
    depuis = attente_coherente(m, fin)
    if depuis is not None and depuis < fin:
        attentes.append((depuis, fin))
    return attentes


def tour_trop_long(debut: datetime, fin: datetime, attentes: list[tuple[datetime, datetime]]) -> bool:
    """Vrai si le tour [debut, fin] est périmé : plus de 6 h de travail (attentes retirées) ou plus de 48 h écoulées."""
    ecoule = (fin - debut).total_seconds()
    return ecoule > DUREE_MAX_MARQUEUR_S or ecoule - chevauchement_s(debut, fin, attentes) > DUREE_MAX_TOUR_S


def marqueur_frais(m: dict | None, maintenant_: datetime) -> bool:
    if not m or m["debut"] is None or maintenant_ < m["debut"]:
        return False
    return not tour_trop_long(m["debut"], maintenant_, attentes_jusqu_a(m, maintenant_))


def chevauchement_s(debut: datetime, fin: datetime, attentes: list[tuple[datetime, datetime]]) -> float:
    """Secondes de [debut, fin] couvertes par les attentes, intervalles fusionnés (jamais comptés deux fois)."""
    morceaux = sorted((max(d, debut), min(f, fin)) for d, f in attentes if min(f, fin) > max(d, debut))
    total = 0.0
    courant: list[datetime] | None = None
    for d, f in morceaux:
        if courant is not None and d <= courant[1]:
            courant[1] = max(courant[1], f)
        else:
            if courant is not None:
                total += (courant[1] - courant[0]).total_seconds()
            courant = [d, f]
    if courant is not None:
        total += (courant[1] - courant[0]).total_seconds()
    return total


def marqueur_du_tour(panel: Panel, maintenant_: datetime) -> tuple[Path, dict] | None:
    """Marqueur du tour en cours (pour créditer le temps écoulé quand la CLI change d'étape au milieu d'un tour).

    Session connue par l'environnement si Claude Code la fournit ; sinon le marqueur récent le plus jeune.
    """
    if not panel.tours.is_dir():
        return None
    for var in ("CLAUDE_SESSION_ID", "CLAUDE_CODE_SESSION_ID"):
        sid = os.environ.get(var, "")
        if RE_SESSION.match(sid):
            chemin = panel.tours / f"{sid}.json"
            m = lire_marqueur(chemin)
            if marqueur_frais(m, maintenant_):
                return chemin, m
    meilleur = None
    for chemin in panel.tours.glob("*.json"):
        m = lire_marqueur(chemin)
        if not marqueur_frais(m, maintenant_):
            continue
        if meilleur is None or m["debut"] > meilleur[1]["debut"]:
            meilleur = (chemin, m)
    return meilleur


def attente_en_cours(panel: Panel, maintenant_: datetime) -> datetime | None:
    """Début de l'attente de l'utilisateur en cours dans le tour suivi (celui de marqueur_du_tour, dont le temps est
    crédité ; l'application suit le même), sinon None. Une autre session qui attend ne compte pas : son attente ne
    change pas le temps de l'étape, qui continue de courir avec le tour suivi."""
    tour = marqueur_du_tour(panel, maintenant_)
    return attente_coherente(tour[1], maintenant_) if tour else None

def ajouter_session(etape: dict, debut: datetime, fin: datetime, duree_s: int, source: str, attente_s: int = 0) -> None:
    sessions = etape.get("sessions")
    if not isinstance(sessions, list):
        sessions = []
        etape["sessions"] = sessions
    session = {"debut": iso(debut), "fin": iso(fin), "duree_s": duree_s, "source": source}
    if attente_s > 0:
        session["attente_s"] = attente_s  # attente de l'utilisateur pendant [debut, fin], exclue de duree_s
    sessions.append(session)
    reel = etape.get("reel_s")
    if est_nombre(reel):
        etape["reel_s"] = int(round(reel)) + duree_s
    else:
        # null (non mesuré) ou absent : repart de la somme des sessions.
        etape["reel_s"] = int(round(sum(s.get("duree_s", 0) for s in sessions if isinstance(s, dict) and est_nombre(s.get("duree_s")))))


def crediter_segment(
    panel: Panel, fin: datetime, debut_tour: datetime | None, attentes: list[tuple[datetime, datetime]] | None = None
) -> int:
    """Crédite à l'étape active le temps du tour en cours depuis max(début du tour, début du pointeur).

    Le chevauchement du segment avec les attentes de l'utilisateur (« attentes », l'attente en cours déjà fermée à
    « fin » par l'appelant) est retiré. Renvoie la durée créditée (0 si rien). N'échoue jamais sur une donnée
    incohérente : elle est ignorée.
    """
    actif = lire_actif(panel)
    if actif is None or debut_tour is None:
        return 0
    attentes = attentes or []
    # Tour périmé : plus de 6 h de TRAVAIL (attentes retirées) ou plus de 48 h écoulées.
    if fin < debut_tour or tour_trop_long(debut_tour, fin, attentes):
        return 0
    depuis = lire_iso(actif.get("depuis"))
    debut = max(debut_tour, depuis) if depuis else debut_tour
    longueur = (fin - debut).total_seconds()
    if longueur <= 0:
        return 0
    attente = chevauchement_s(debut, fin, attentes)
    duree = int(round(longueur - attente))
    if duree <= 0:
        return 0
    try:
        donnees = charger_roadmap(panel, actif["jeu"])
        etape = trouver_etape(donnees, actif["etape"])
    except ErreurRoadmap:
        return 0
    if etape.get("statut") != "en_cours":
        return 0
    if etape.get("reel_s") is not None and not est_nombre(etape.get("reel_s")):
        return 0
    ajouter_session(etape, debut, fin, duree, "tour", int(round(attente)))
    sauver_roadmap(panel, actif["jeu"], donnees)
    return duree


def crediter_tour_en_cours(panel: Panel) -> int:
    # Crédit en milieu de tour (demarrer, pause, terminer, bloquer) : le marqueur n'est pas modifié, les segments
    # suivants du tour ont leurs propres bornes.
    t = maintenant()
    m = marqueur_du_tour(panel, t)
    if m is None:
        return 0
    return crediter_segment(panel, t, m[1]["debut"], attentes_jusqu_a(m[1], t))


def lire_stdin_hook() -> dict:
    try:
        brut = sys.stdin.buffer.read()
        donnees = json.loads(brut.decode("utf-8", errors="replace") or "{}")
    except (OSError, ValueError, AttributeError, RecursionError):
        return {}
    return donnees if isinstance(donnees, dict) else {}


def chemin_marqueur(panel: Panel, entree: dict) -> Path | None:
    sid = entree.get("session_id")
    if not isinstance(sid, str) or not RE_SESSION.match(sid):
        return None
    return panel.tours / f"{sid}.json"


def hook_debut(panel: Panel, entree: dict) -> None:
    chemin = chemin_marqueur(panel, entree)
    if chemin is None:
        return
    t = maintenant()
    panel.tours.mkdir(parents=True, exist_ok=True)
    # Un marqueur déjà là vient d'un tour interrompu (pas de hook Stop) : on repart de maintenant, sans ses attentes.
    ecrire_json_atomique(chemin, {"debut": iso(t)})
    # Ménage : marqueurs périmés des autres sessions (plus de 6 h de travail, attentes retirées, ou 48 h écoulées ;
    # une session qui attend l'utilisateur depuis la veille garde son tour). Début dans le futur (horloge) : gardé.
    for autre in panel.tours.glob("*.json"):
        m = lire_marqueur(autre)
        if m is None or m["debut"] is None:
            supprimer(autre)
        elif m["debut"] <= t and not marqueur_frais(m, t):
            supprimer(autre)


def evenement_d_attente(entree: dict) -> bool:
    """Vrai si l'événement de hook ouvre une attente de l'utilisateur."""
    evenement = entree.get("hook_event_name")
    if evenement == "PermissionRequest":
        return True
    if evenement == "Notification":
        type_ = entree.get("notification_type")
        return type_ is None or type_ in NOTIFICATIONS_ATTENTE
    if evenement == "PreToolUse":
        return entree.get("tool_name") in OUTILS_ATTENTE
    return False


def hook_attente(panel: Panel, entree: dict) -> None:
    # PermissionRequest, Notification (permission, dialogue MCP), PreToolUse AskUserQuestion / ExitPlanMode.
    if not evenement_d_attente(entree):
        return
    chemin = chemin_marqueur(panel, entree)
    if chemin is None or not chemin.is_file():
        return
    with Verrou(panel):
        m = lire_marqueur(chemin)  # relu sous le verrou
        t = maintenant()
        if not marqueur_frais(m, t):
            return
        if attente_coherente(m, t) is not None:
            return  # attente déjà ouverte : on garde la plus ancienne
        m["brut"]["attente_depuis"] = iso(t)
        ecrire_json_atomique(chemin, m["brut"])


def hook_reprise(panel: Panel, entree: dict) -> None:
    # PostToolUse / PostToolUseFailure : ferme l'attente en cours ; sans attente, le fichier n'est pas réécrit.
    chemin = chemin_marqueur(panel, entree)
    if chemin is None or not chemin.is_file():
        return
    m = lire_marqueur(chemin)
    if m is None or "attente_depuis" not in m["brut"]:
        return
    with Verrou(panel):
        m = lire_marqueur(chemin)  # relu sous le verrou : deux hooks en parallèle ne ferment pas deux fois l'attente
        if m is None or "attente_depuis" not in m["brut"]:
            return
        t = maintenant()
        brut = m["brut"]
        del brut["attente_depuis"]
        attentes = m["attentes_brutes"]
        depuis = attente_coherente(m, t)
        # Attente incohérente (date illisible, dans le futur, antérieure au tour) : simplement abandonnée.
        if depuis is not None and len(attentes) < ATTENTES_MAX:
            attentes.append({"debut": iso(depuis), "fin": iso(t)})
        brut["attentes"] = attentes
        ecrire_json_atomique(chemin, brut)


def hook_fin(panel: Panel, entree: dict) -> None:
    chemin = chemin_marqueur(panel, entree)
    if chemin is None or not chemin.is_file():
        return
    with Verrou(panel):
        try:
            m = lire_marqueur(chemin)
            t = maintenant()
            crediter_segment(panel, t, m["debut"] if m else None, attentes_jusqu_a(m, t))
        finally:
            supprimer(chemin)


def hook_fin_session(panel: Panel, entree: dict) -> None:
    # SessionEnd : un tour interrompu n'a pas de fin connue, rien n'est crédité. Hook limité dans le temps :
    # verrou attendu au plus 0,5 s, puis suppression quand même.
    chemin = chemin_marqueur(panel, entree)
    if chemin is None or not chemin.is_file():
        return
    try:
        with Verrou(panel, VERROU_ATTENTE_FIN_SESSION_S):
            supprimer(chemin)
    except ErreurRoadmap:
        supprimer(chemin)


HOOKS = {
    "hook-debut": hook_debut,
    "hook-fin": hook_fin,
    "hook-attente": hook_attente,
    "hook-reprise": hook_reprise,
    "hook-fin-session": hook_fin_session,
}


# ---------------------------------------------------------------------------------------------------------------
# Commandes


def afficher(texte: str = "") -> None:
    print(texte)


def cmd_valider(panel: Panel, args: argparse.Namespace) -> int:
    if args.tous:
        jeux = panel.jeux_avec_roadmap()
        sans = [j for j in panel.tous_les_jeux() if j not in jeux]
        if not jeux:
            afficher("Aucune roadmap trouvée dans jeux/.")
    else:
        if not args.jeu:
            raise ErreurRoadmap("Précise un jeu ou --tous.")
        panel.dossier_jeu(args.jeu)
        jeux, sans = [args.jeu], []
    total_err = 0
    for jeu in jeux:
        err, avert = valider_jeu(panel, jeu)
        total_err += len(err)
        if err:
            afficher(f"{jeu} : {len(err)} erreur(s)")
            for m in err:
                afficher(f"  ERREUR : {m}")
        else:
            afficher(f"{jeu} : roadmap valide")
        for m in avert:
            afficher(f"  attention : {m}")
    for jeu in sans:
        afficher(f"{jeu} : pas de roadmap (ROADMAP.json absent)")

    actif = lire_actif(panel)
    if actif:
        try:
            etape = trouver_etape(charger_roadmap(panel, actif["jeu"]), actif["etape"])
            if etape.get("statut") != "en_cours":
                afficher(
                    f"attention : l'étape active {actif['jeu']}/{actif['etape']} n'est pas en cours "
                    "(python scripts/roadmap.py pause)"
                )
        except ErreurRoadmap:
            afficher(
                f"attention : l'étape active {actif['jeu']}/{actif['etape']} est introuvable "
                "(python scripts/roadmap.py pause)"
            )
    return 1 if total_err else 0


def cmd_etat(panel: Panel, args: argparse.Namespace) -> int:
    try:
        donnees = charger_roadmap(panel, args.jeu)
    except ErreurRoadmap as e:
        if args.json:
            print(json.dumps({"jeu": args.jeu, "erreur": str(e)}, ensure_ascii=False, indent=2))
            return 1
        raise
    etat = calculer_etat(panel, args.jeu, donnees)
    if args.json:
        print(json.dumps(etat, ensure_ascii=False, indent=2))
        return 0

    c = etat["statuts"]
    afficher(f"Roadmap {args.jeu} : {etat['pourcentage']} % terminé")
    afficher(f"Objectif : {etat['objectif']}")
    afficher(
        f"Étapes : {etat['total_etapes']} — {c['terminee']} terminée(s), {c['en_cours']} en cours, "
        f"{c['a_faire']} à faire, {c['bloquee']} bloquée(s)"
    )
    for p in etat["phases"]:
        afficher(f"  {p['id']} {p['titre']} : {p['pourcentage']} % ({p['terminees']}/{p['etapes']} étapes)")
    a = etat["etape_active"]
    if a is None:
        afficher("Étape active : aucune")
    elif a["dans_ce_jeu"]:
        afficher(f"Étape active : {a['etape']} {a['titre'] or '(introuvable)'} (depuis {a['depuis']})")
    else:
        afficher(f"Étape active : dans un autre jeu ({a['jeu']}/{a['etape']})")
    if etat["attente_utilisateur_depuis"]:
        afficher(
            f"Claude attend l'utilisateur depuis {etat['attente_utilisateur_depuis']} "
            "(permission, question ou plan à approuver) : ce temps n'est pas compté."
        )
    afficher(
        f"Estimé : {minutes_texte(etat['estime_total_min'])} au total, {minutes_texte(etat['estime_termine_min'])} terminé"
    )
    afficher(f"Réel mesuré (travail de Claude) : {duree_texte(etat['reel_mesure_s'])}")
    if etat["calibration"] is None:
        afficher("Calibration : pas encore de donnée (aucune étape terminée et mesurée)")
        afficher(f"Reste : {minutes_texte(etat['reste_min'])} (non ajusté)")
    else:
        afficher(f"Calibration : réel / estimé = {nombre_fr(etat['calibration'])} (tous les jeux)")
        afficher(f"Reste : {minutes_texte(etat['reste_min'])} estimé, {minutes_texte(etat['reste_ajuste_min'])} ajusté")
    if not etat["valide"]:
        afficher(f"Roadmap invalide : {len(etat['erreurs'])} erreur(s), voir python scripts/roadmap.py valider {args.jeu}")
    return 0


def deps_non_terminees(donnees: dict, etape: dict) -> list[str]:
    par_id = {e.get("id"): e for e in etapes_valides(donnees)}
    return [d for d in etape.get("dependances") or [] if par_id.get(d, {}).get("statut") != "terminee"]


def cmd_demarrer(panel: Panel, args: argparse.Namespace) -> int:
    donnees = charger_roadmap(panel, args.jeu)
    exiger_valide(donnees, args.jeu)
    etape = trouver_etape(donnees, args.id)
    statut = etape.get("statut")
    if statut == "bloquee":
        raise ErreurRoadmap(
            f"{args.id} est bloquée ({etape.get('bloquee_raison')}). "
            f"Lève le blocage d'abord : python scripts/roadmap.py reprendre {args.jeu} {args.id}"
        )
    if statut == "terminee" and not args.rouvrir:
        raise ErreurRoadmap(f"{args.id} est déjà terminée. Pour la rouvrir : demarrer {args.jeu} {args.id} --rouvrir")

    actif = lire_actif(panel)
    if actif and actif["jeu"] == args.jeu and actif["etape"] == args.id and statut == "en_cours":
        afficher(f"{args.jeu} {args.id} « {etape.get('titre')} » est déjà l'étape active (depuis {actif.get('depuis')}).")
        return 0
    if actif:
        credit = crediter_tour_en_cours(panel)
        if credit:
            afficher(f"{duree_texte(credit)} crédité(s) à {actif['jeu']} {actif['etape']} (tour en cours).")
        if not (actif["jeu"] == args.jeu and actif["etape"] == args.id):
            afficher(f"{actif['jeu']} {actif['etape']} reste en cours ; l'étape active change.")
        donnees = charger_roadmap(panel, args.jeu)
        etape = trouver_etape(donnees, args.id)

    t = maintenant()
    if statut == "terminee":
        etape["fin_le"] = None
        afficher(f"{args.id} rouverte (fin_le effacé).")
    etape["statut"] = "en_cours"
    if etape.get("debut_le") is None:
        etape["debut_le"] = iso(t)
    sauver_roadmap(panel, args.jeu, donnees)
    ecrire_json_atomique(panel.actif, {"jeu": args.jeu, "etape": args.id, "depuis": iso(t)})

    afficher(f"Étape démarrée : {args.jeu} {args.id} « {etape.get('titre')} » (estimé {minutes_texte(estimation(etape))}).")
    manquantes = deps_non_terminees(donnees, etape)
    if manquantes:
        afficher(f"attention : dépendance(s) non terminée(s) : {', '.join(manquantes)}")
    crit = etape.get("criteres") or []
    if crit:
        afficher("Critères à vérifier avant « terminer » :")
        for c in crit:
            afficher(f"  - {c}")
    return 0


def cmd_pause(panel: Panel, args: argparse.Namespace) -> int:
    actif = lire_actif(panel)
    if actif is None:
        supprimer(panel.actif)
        afficher("Aucune étape active.")
        return 0
    credit = crediter_tour_en_cours(panel)
    supprimer(panel.actif)
    suite = f" ({duree_texte(credit)} crédité(s) pour le tour en cours)" if credit else ""
    afficher(f"Pause : {actif['jeu']} {actif['etape']} reste en cours, le chrono est arrêté{suite}.")
    return 0


def liberer_si_active(panel: Panel, jeu: str, id_etape: str) -> int:
    actif = lire_actif(panel)
    if actif and actif["jeu"] == jeu and actif["etape"] == id_etape:
        credit = crediter_tour_en_cours(panel)
        supprimer(panel.actif)
        return credit
    return 0


def cmd_terminer(panel: Panel, args: argparse.Namespace) -> int:
    donnees = charger_roadmap(panel, args.jeu)
    exiger_valide(donnees, args.jeu)
    etape = trouver_etape(donnees, args.id)
    if etape.get("statut") == "terminee":
        afficher(f"{args.id} est déjà terminée (le {etape.get('fin_le')}).")
        return 0
    if args.non_mesure:
        # Vérifié avant tout changement : rien n'est crédité ni retiré si la commande est refusée.
        if etape.get("sessions"):
            raise ErreurRoadmap(f"{args.id} a déjà des sessions mesurées : --non-mesure est réservé aux étapes jamais chronométrées.")
        actif = lire_actif(panel)
        if actif and actif["jeu"] == args.jeu and actif["etape"] == args.id:
            supprimer(panel.actif)  # étape non chronométrée : le tour en cours n'est pas crédité
    else:
        liberer_si_active(panel, args.jeu, args.id)
    donnees = charger_roadmap(panel, args.jeu)
    etape = trouver_etape(donnees, args.id)
    etape["statut"] = "terminee"
    etape["fin_le"] = iso(maintenant())
    etape.pop("bloquee_raison", None)
    if args.non_mesure:
        etape["reel_s"] = None
    sauver_roadmap(panel, args.jeu, donnees)

    reel = etape.get("reel_s")
    est = estimation(etape)
    afficher(f"Étape terminée : {args.jeu} {args.id} « {etape.get('titre')} ».")
    if est_nombre(reel) and reel > 0:
        ecart = reel / 60 / est if est else 0
        afficher(f"Réel : {duree_texte(reel)} pour {minutes_texte(est)} estimé(s) (réel / estimé = {nombre_fr(ecart)}).")
    else:
        afficher(f"Réel : non mesuré (estimé {minutes_texte(est)}) ; l'étape ne compte pas dans la calibration.")
    manquantes = deps_non_terminees(donnees, etape)
    if manquantes:
        afficher(f"attention : dépendance(s) non terminée(s) : {', '.join(manquantes)}")
    afficher(f"Roadmap {args.jeu} : {pourcentage(donnees)} % terminé.")
    return 0


def cmd_bloquer(panel: Panel, args: argparse.Namespace) -> int:
    raison = (args.raison or "").strip()
    if not raison:
        raise ErreurRoadmap("Donne la raison du blocage entre guillemets.")
    donnees = charger_roadmap(panel, args.jeu)
    exiger_valide(donnees, args.jeu)
    etape = trouver_etape(donnees, args.id)
    if etape.get("statut") == "terminee":
        raise ErreurRoadmap(f"{args.id} est terminée : on ne bloque pas une étape terminée.")
    credit = liberer_si_active(panel, args.jeu, args.id)
    donnees = charger_roadmap(panel, args.jeu)
    etape = trouver_etape(donnees, args.id)
    etape["statut"] = "bloquee"
    etape["bloquee_raison"] = raison
    sauver_roadmap(panel, args.jeu, donnees)
    suite = f", {duree_texte(credit)} crédité(s), chrono arrêté" if credit else ""
    afficher(f"Étape bloquée : {args.jeu} {args.id} « {etape.get('titre')} » — {raison}{suite}.")
    return 0


def cmd_reprendre(panel: Panel, args: argparse.Namespace) -> int:
    donnees = charger_roadmap(panel, args.jeu)
    exiger_valide(donnees, args.jeu)
    etape = trouver_etape(donnees, args.id)
    if etape.get("statut") != "bloquee":
        raise ErreurRoadmap(f"{args.id} n'est pas bloquée (statut : {LIBELLES.get(etape.get('statut'), etape.get('statut'))}).")
    etape["statut"] = "en_cours" if etape.get("debut_le") else "a_faire"
    etape.pop("bloquee_raison", None)
    sauver_roadmap(panel, args.jeu, donnees)
    afficher(
        f"Blocage levé : {args.jeu} {args.id} est {LIBELLES[etape['statut']]}. "
        f"Pour chronométrer : python scripts/roadmap.py demarrer {args.jeu} {args.id}"
    )
    return 0


def cmd_ajouter_temps(panel: Panel, args: argparse.Namespace) -> int:
    try:
        secondes = float(args.secondes)
    except ValueError:
        raise ErreurRoadmap(f"Durée invalide : « {args.secondes} » (nombre de secondes attendu).") from None
    if not math.isfinite(secondes) or secondes <= 0 or secondes > AJOUT_MAX_S:
        raise ErreurRoadmap(f"Durée hors limites : {args.secondes} s (entre 1 s et {AJOUT_MAX_S // 3600} h).")
    duree = int(round(secondes))
    if duree <= 0:
        raise ErreurRoadmap("Durée trop courte (moins d'une seconde).")
    donnees = charger_roadmap(panel, args.jeu)
    exiger_valide(donnees, args.jeu)
    etape = trouver_etape(donnees, args.id)
    fin = maintenant()
    ajouter_session(etape, fin - timedelta(seconds=duree), fin, duree, args.source)
    sauver_roadmap(panel, args.jeu, donnees)
    afficher(
        f"{duree_texte(duree)} ajouté(s) à {args.jeu} {args.id} (source {args.source}) : "
        f"réel {duree_texte(etape['reel_s'])} pour {minutes_texte(estimation(etape))} estimé(s)."
    )
    return 0


def cmd_calibration(panel: Panel, args: argparse.Namespace) -> int:
    roadmaps = toutes_les_roadmaps(panel)
    reel_min, est_min, n = base_calibration(roadmaps)
    ratio = ratio_calibration(roadmaps)
    if args.json:
        print(
            json.dumps(
                {
                    "calibration": round(ratio, 4) if ratio is not None else None,
                    "etapes": n,
                    "reel_min": round(reel_min, 2),
                    "estime_min": round(est_min, 2),
                },
                ensure_ascii=False,
                indent=2,
            )
        )
        return 0
    if ratio is None:
        afficher("Calibration : pas encore de donnée (aucune étape terminée avec un temps réel mesuré).")
        return 0
    afficher(
        f"Calibration : réel / estimé = {nombre_fr(ratio)} sur {n} étape(s) terminée(s) et mesurée(s) "
        f"({minutes_texte(reel_min)} réel(s) pour {minutes_texte(est_min)} estimé(s))."
    )
    if ratio > 1.2:
        afficher("Claude met plus de temps que prévu : augmente les prochaines estimations.")
    elif ratio < 0.8:
        afficher("Claude va plus vite que prévu : réduis les prochaines estimations.")
    else:
        afficher("Estimations justes.")
    return 0


def construire_parseur() -> argparse.ArgumentParser:
    p = argparse.ArgumentParser(
        prog="roadmap.py",
        description="Roadmap des jeux du panel et temps de travail réel de Claude.",
    )
    p.add_argument("--racine", help="racine du panel (défaut : ROADMAP_RACINE, sinon le dossier parent de scripts/)")
    sous = p.add_subparsers(dest="commande", required=True, metavar="commande")

    s = sous.add_parser("valider", help="vérifie une roadmap ou toutes (--tous)")
    s.add_argument("jeu", nargs="?")
    s.add_argument("--tous", action="store_true", help="toutes les roadmaps de jeux/")
    s.set_defaults(fonction=cmd_valider)

    s = sous.add_parser("etat", help="avancement d'un jeu")
    s.add_argument("jeu")
    s.add_argument("--json", action="store_true", help="sortie JSON")
    s.set_defaults(fonction=cmd_etat)

    s = sous.add_parser("demarrer", help="démarre une étape et lance le chrono")
    s.add_argument("jeu")
    s.add_argument("id")
    s.add_argument("--rouvrir", action="store_true", help="rouvre une étape terminée")
    s.set_defaults(fonction=cmd_demarrer)

    s = sous.add_parser("pause", help="arrête le chrono (l'étape reste en cours)")
    s.set_defaults(fonction=cmd_pause)

    s = sous.add_parser("terminer", help="termine une étape")
    s.add_argument("jeu")
    s.add_argument("id")
    s.add_argument("--non-mesure", action="store_true", help="étape finie avant le chrono : reel_s = null")
    s.set_defaults(fonction=cmd_terminer)

    s = sous.add_parser("bloquer", help="bloque une étape")
    s.add_argument("jeu")
    s.add_argument("id")
    s.add_argument("raison")
    s.set_defaults(fonction=cmd_bloquer)

    s = sous.add_parser("reprendre", help="lève le blocage d'une étape")
    s.add_argument("jeu")
    s.add_argument("id")
    s.set_defaults(fonction=cmd_reprendre)

    s = sous.add_parser("ajouter-temps", help="ajoute du temps mesuré (workflow en arrière-plan)")
    s.add_argument("jeu")
    s.add_argument("id")
    s.add_argument("secondes")
    s.add_argument("--source", choices=SOURCES, default="workflow")
    s.set_defaults(fonction=cmd_ajouter_temps)

    for nom, aide in (
        ("hook-debut", "hook UserPromptSubmit (JSON sur stdin)"),
        ("hook-fin", "hook Stop (JSON sur stdin)"),
        ("hook-attente", "hooks PermissionRequest, Notification, PreToolUse : l'utilisateur est attendu"),
        ("hook-reprise", "hooks PostToolUse, PostToolUseFailure : fin de l'attente en cours"),
        ("hook-fin-session", "hook SessionEnd : retire le marqueur du tour"),
    ):
        s = sous.add_parser(nom, help=aide)
        s.set_defaults(fonction=None, hook=nom)

    s = sous.add_parser("calibration", help="ratio réel / estimé, tous jeux confondus")
    s.add_argument("--json", action="store_true", help="sortie JSON")
    s.set_defaults(fonction=cmd_calibration)
    return p


def racine_par_defaut(option: str | None) -> Path:
    if option:
        return Path(option)
    env = os.environ.get("ROADMAP_RACINE")
    if env:
        return Path(env)
    return Path(__file__).resolve().parents[1]


def configurer_sorties() -> None:
    # Sortie redirigée (outil Bash de Claude, application) : UTF-8 ; console : caractères impossibles remplacés.
    for flux in (sys.stdout, sys.stderr):
        try:
            if flux.isatty():
                flux.reconfigure(errors="replace")
            else:
                flux.reconfigure(encoding="utf-8", errors="replace")
        except (AttributeError, ValueError, OSError):
            pass


def main(argv: list[str] | None = None) -> int:
    argv = sys.argv[1:] if argv is None else argv
    # Hooks : aucune sortie, jamais d'échec, quel que soit l'état du disque ou des arguments.
    if argv and argv[-1] in HOOKS:
        try:
            args = construire_parseur().parse_args(argv)
            panel = Panel(racine_par_defaut(args.racine))
            HOOKS[args.hook](panel, lire_stdin_hook())
        except BaseException:  # noqa: BLE001 - un hook ne doit jamais faire échouer le tour de Claude
            pass
        return 0

    configurer_sorties()
    args = construire_parseur().parse_args(argv)
    panel = Panel(racine_par_defaut(args.racine))
    try:
        if args.commande in COMMANDES_ECRITURE:
            with Verrou(panel):
                return args.fonction(panel, args)
        return args.fonction(panel, args)
    except ErreurRoadmap as e:
        print(f"Erreur : {e}", file=sys.stderr)
        return 1
    except OSError as e:
        print(f"Erreur d'accès disque : {e}", file=sys.stderr)
        return 1


if __name__ == "__main__":
    sys.exit(main())
