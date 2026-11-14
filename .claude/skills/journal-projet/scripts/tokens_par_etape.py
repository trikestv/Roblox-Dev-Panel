#!/usr/bin/env python3
# tokens_par_etape.py : tokens consommés par étape de la roadmap d'un jeu, par palier (phase) et au total, lus dans
# les journaux de Claude Code (JSONL). Bibliothèque standard seule, Python 3.10+.
#
#   python .claude/skills/journal-projet/scripts/tokens_par_etape.py <Jeu> [--logs <dossier>] [--json] [--racine <panel>]
#
# N'affiche jamais le contenu des journaux : seulement des nombres et des comptes de fichiers.
#
# Journaux : --logs, sinon <CLAUDE_CONFIG_DIR ou ~/.claude>/projects/<chemin du panel, chaque caractère hors
# [A-Za-z0-9] remplacé par « - »>, sinon les dossiers de projects/* dont les entrées ont « cwd » = racine du panel.
# Fichiers : <session>.jsonl, <session>/subagents/agent-*.jsonl, <session>/subagents/workflows/wf_*/agent-*.jsonl.
# Appel d'API = entrée « type: assistant » avec message.usage ; une réponse est répartie sur plusieurs entrées qui
# répètent message.id et usage : dédoublonnage par message.id (sinon requestId, sinon uuid).
# tokens = entree + cache_ecrit + sortie ; generes = sortie ; traites = entree + cache_ecrit + cache_lu + sortie.
#
# Attribution aux étapes de jeux/<Jeu>/ROADMAP.json, chaque appel compté une fois au plus, dans cet ordre :
#   1. session avec « ref » d'un workflow (wf_…) ou d'un agent en arrière-plan : tous les appels de ses fichiers ;
#   2. sessions « tour » : appels restants des transcripts principaux et des sous-agents au premier plan
#      (agent-<id>.meta.json, requestShape « foreground ») dont l'horodatage est dans [debut, fin] ;
#   3. étape sans session mais avec debut_le et fin_le : appels restants dans cette fenêtre (« approx. ») ;
#   4. sinon « non mesuré ».
# « Hors étapes » : appels de la période du jeu (premier au dernier horodatage de la roadmap) non attribués.

from __future__ import annotations

import argparse
import json
import os
import re
import sys
from datetime import datetime
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import commun as C  # noqa: E402

CHAMPS = ("entree", "cache_ecrit", "cache_lu", "sortie")
USAGE = {"entree": "input_tokens", "cache_ecrit": "cache_creation_input_tokens",
         "cache_lu": "cache_read_input_tokens", "sortie": "output_tokens"}
ORDRE_ORIGINE = {"workflow": 0, "arriere_plan": 1, "premier_plan": 2, "principal": 3}


# ---- Dossier des journaux ----

def encoder_chemin(chemin: str) -> str:
    """/home/user/Roblox-Dev-Panel -> -home-user-Roblox-Dev-Panel ; C:\\Users\\x\\P -> C--Users-x-P."""
    return re.sub(r"[^A-Za-z0-9]", "-", chemin)


def normaliser_cwd(chemin: str, windows: bool | None = None) -> str:
    windows = (os.name == "nt") if windows is None else windows
    c = chemin.strip()
    if windows:
        c = c.replace("\\", "/").casefold()
    return c.rstrip("/") or "/"


def base_claude(env: dict | None = None) -> Path:
    env = os.environ if env is None else env
    return Path(env["CLAUDE_CONFIG_DIR"]) if env.get("CLAUDE_CONFIG_DIR") else Path.home() / ".claude"


def _cwd_du_fichier(f: Path, max_lignes: int = 200) -> str | None:
    try:
        with open(f, encoding="utf-8", errors="replace") as h:
            for i, ligne in enumerate(h):
                if i >= max_lignes:
                    break
                if '"cwd"' not in ligne:
                    continue
                try:
                    d = json.loads(ligne)
                except ValueError:
                    continue
                if isinstance(d, dict) and isinstance(d.get("cwd"), str):
                    return d["cwd"]
    except OSError:
        return None
    return None


def dossiers_logs(racine: Path, logs: str | None = None, env: dict | None = None,
                  windows: bool | None = None) -> list[Path]:
    if logs:
        return [Path(logs)] if Path(logs).is_dir() else []
    projets = base_claude(env) / "projects"
    direct = projets / encoder_chemin(str(racine))
    if direct.is_dir():
        return [direct]
    if not projets.is_dir():
        return []
    cible = normaliser_cwd(str(racine), windows)
    trouves = []
    for d in sorted(projets.iterdir()):
        if not d.is_dir():
            continue
        for f in sorted(d.glob("*.jsonl")):
            cwd = _cwd_du_fichier(f)
            if cwd is not None and normaliser_cwd(cwd, windows) == cible:
                trouves.append(d)
                break
    return trouves


def fichiers_logs(dossier: Path) -> list[tuple[Path, str, str | None]]:
    """(fichier, origine, réf) ; origine : principal, premier_plan, arriere_plan, workflow."""
    out: list[tuple[Path, str, str | None]] = []
    for f in sorted(dossier.glob("*.jsonl")):
        out.append((f, "principal", None))
    for sess in sorted(p for p in dossier.iterdir() if p.is_dir()):
        sub = sess / "subagents"
        if not sub.is_dir():
            continue
        for f in sorted(sub.glob("agent-*.jsonl")):
            ident = f.stem[len("agent-"):]
            forme = None
            meta = f.with_name(f.stem + ".meta.json")
            try:
                m = json.loads(meta.read_text(encoding="utf-8"))
                forme = m.get("requestShape") if isinstance(m, dict) else None
            except (OSError, ValueError):
                pass
            out.append((f, "premier_plan" if forme == "foreground" else "arriere_plan", ident))
        wfs = sub / "workflows"
        if wfs.is_dir():
            for wf in sorted(p for p in wfs.iterdir() if p.is_dir() and p.name.startswith("wf_")):
                for f in sorted(wf.rglob("agent-*.jsonl")):
                    out.append((f, "workflow", wf.name))
    return out


# ---- Lecture des appels ----

def _entier(v) -> int:
    return v if isinstance(v, int) and not isinstance(v, bool) and v >= 0 else 0


def lire_appels(fichiers: list[tuple[Path, str, str | None]]) -> tuple[dict, dict]:
    """Rend ({clé: appel}, stats). Un appel : origine, ref, ts (datetime|None), entree, cache_ecrit, cache_lu, sortie."""
    appels: dict[str, dict] = {}
    stats = {"fichiers": 0, "fichiers_illisibles": 0, "lignes_ignorees": 0}
    for f, origine, ref in sorted(fichiers, key=lambda x: ORDRE_ORIGINE[x[1]]):
        try:
            h = open(f, encoding="utf-8", errors="replace")
        except OSError:
            stats["fichiers_illisibles"] += 1
            continue
        stats["fichiers"] += 1
        with h:
            for ligne in h:
                if '"assistant"' not in ligne or '"usage"' not in ligne:
                    continue
                try:
                    d = json.loads(ligne)
                except ValueError:
                    stats["lignes_ignorees"] += 1
                    continue
                if not isinstance(d, dict) or d.get("type") != "assistant":
                    continue
                msg = d.get("message")
                usage = msg.get("usage") if isinstance(msg, dict) else None
                if not isinstance(usage, dict):
                    continue
                cle = (msg.get("id") if isinstance(msg.get("id"), str) and msg.get("id") else None) \
                    or (d.get("requestId") if isinstance(d.get("requestId"), str) and d.get("requestId") else None) \
                    or (d.get("uuid") if isinstance(d.get("uuid"), str) and d.get("uuid") else None)
                if cle is None:
                    stats["lignes_ignorees"] += 1
                    continue
                ts = C.lire_instant(d.get("timestamp"))
                valeurs = {k: _entier(usage.get(USAGE[k])) for k in CHAMPS}
                a = appels.get(cle)
                if a is None:
                    appels[cle] = {"origine": origine, "ref": ref, "ts": ts, **valeurs}
                else:
                    for k in CHAMPS:
                        a[k] = max(a[k], valeurs[k])
                    if ts is not None and (a["ts"] is None or ts < a["ts"]):
                        a["ts"] = ts
    return appels, stats


# ---- Attribution ----

def _vide() -> dict:
    return {"appels": 0, "tokens": 0, "generes": 0, "traites": 0, **{k: 0 for k in CHAMPS}}


def _ajouter(cumul: dict, a: dict) -> None:
    cumul["appels"] += 1
    for k in CHAMPS:
        cumul[k] += a[k]
    cumul["tokens"] += a["entree"] + a["cache_ecrit"] + a["sortie"]
    cumul["generes"] += a["sortie"]
    cumul["traites"] += a["entree"] + a["cache_ecrit"] + a["cache_lu"] + a["sortie"]


def _ref_correspond(ref_session: str, origine: str, ref_fichier: str | None) -> bool:
    if not ref_fichier:
        return False
    r = ref_session.strip()
    if r.startswith("wf_"):
        if origine != "workflow":
            return False
    else:
        if origine not in ("arriere_plan", "premier_plan"):
            return False
        r = r.removeprefix("agent-")
    if r == ref_fichier:
        return True
    return min(len(r), len(ref_fichier)) >= 8 and (r.startswith(ref_fichier) or ref_fichier.startswith(r))


def attribuer(roadmap: dict, appels: dict) -> dict:
    etapes = [e for e in roadmap.get("etapes") or [] if isinstance(e, dict)]
    phases = [p for p in roadmap.get("phases") or [] if isinstance(p, dict)]
    pris: dict[str, str] = {}
    res: dict[str, dict] = {}
    bornes: list[datetime] = []

    for e in etapes:
        eid = str(e.get("id"))
        sessions = [s for s in e.get("sessions") or [] if isinstance(s, dict)]
        r = {"id": eid, "titre": e.get("titre") or "", "phase": e.get("phase"), "statut": e.get("statut"),
             "methodes": [], "sessions_non_mesurees": 0, **_vide()}
        res[eid] = r
        for champ in ("debut_le", "fin_le"):
            t = C.lire_instant(e.get(champ))
            if t:
                bornes.append(t)
        for s in sessions:
            for champ in ("debut", "fin"):
                t = C.lire_instant(s.get(champ))
                if t:
                    bornes.append(t)

    # 1. Références de workflows et d'agents en arrière-plan.
    for e in etapes:
        r = res[str(e.get("id"))]
        for s in e.get("sessions") or []:
            if not isinstance(s, dict) or s.get("source") not in ("workflow", "agent"):
                continue
            ref = s.get("ref")
            trouve = False
            if isinstance(ref, str) and ref.strip():
                for cle, a in appels.items():
                    if _ref_correspond(ref, a["origine"], a["ref"]):
                        trouve = True
                        if cle not in pris:
                            pris[cle] = r["id"]
                            _ajouter(r, a)
            if trouve:
                if "ref" not in r["methodes"]:
                    r["methodes"].append("ref")
            else:
                r["sessions_non_mesurees"] += 1

    # 2. Tours : transcripts principaux et sous-agents au premier plan, dans la fenêtre de chaque tour.
    for e in etapes:
        r = res[str(e.get("id"))]
        fenetres = []
        for s in e.get("sessions") or []:
            if isinstance(s, dict) and s.get("source") == "tour":
                d, f = C.lire_instant(s.get("debut")), C.lire_instant(s.get("fin"))
                if d and f and d <= f:
                    fenetres.append((d, f))
                else:
                    r["sessions_non_mesurees"] += 1
        if not fenetres:
            continue
        r["methodes"].append("tours")
        for cle, a in appels.items():
            if cle in pris or a["origine"] not in ("principal", "premier_plan") or a["ts"] is None:
                continue
            if any(d <= a["ts"] <= f for d, f in fenetres):
                pris[cle] = r["id"]
                _ajouter(r, a)

    # 3. Étapes sans session : fenêtre debut_le .. fin_le.
    for e in etapes:
        r = res[str(e.get("id"))]
        if e.get("sessions"):
            continue
        d, f = C.lire_instant(e.get("debut_le")), C.lire_instant(e.get("fin_le"))
        if not (d and f and d <= f):
            continue
        r["methodes"].append("approx.")
        for cle, a in appels.items():
            if cle not in pris and a["ts"] is not None and d <= a["ts"] <= f:
                pris[cle] = r["id"]
                _ajouter(r, a)

    for r in res.values():
        r["methode"] = " + ".join(r["methodes"]) if r["methodes"] else "non mesuré"
        r["partiel"] = bool(r["methodes"]) and r["sessions_non_mesurees"] > 0
        del r["methodes"]

    # Paliers et total.
    ids_phases = [str(p.get("id")) for p in phases]
    for r in res.values():
        if str(r["phase"]) not in ids_phases:
            ids_phases.append(str(r["phase"]))
    titres = {str(p.get("id")): p.get("titre") or "" for p in phases}
    paliers = []
    total = {**_vide(), "etapes": len(res), "mesurees": 0}
    for pid in ids_phases:
        membres = [r for r in res.values() if str(r["phase"]) == pid]
        if not membres:
            continue
        cumul = {**_vide(), "etapes": len(membres), "mesurees": 0}
        for r in membres:
            if r["methode"] != "non mesuré":
                cumul["mesurees"] += 1
                _somme_cumul(cumul, r)
        paliers.append({"id": pid, "titre": titres.get(pid, ""), **cumul})
        total["mesurees"] += cumul["mesurees"]
        _somme_cumul(total, cumul)

    hors = None
    if bornes:
        debut, fin = min(bornes), max(bornes)
        hors = {**_vide(), "debut": debut.isoformat(), "fin": fin.isoformat()}
        for cle, a in appels.items():
            if cle not in pris and a["ts"] is not None and debut <= a["ts"] <= fin:
                _ajouter(hors, a)
    return {"etapes": list(res.values()), "paliers": paliers, "total": total, "hors_etapes": hors}


def _somme_cumul(cumul: dict, r: dict) -> None:
    for k in ("appels", "tokens", "generes", "traites", *CHAMPS):
        cumul[k] += r[k]


# ---- Sortie ----

def _ligne_chiffres(c: dict) -> str:
    return (f"{c['appels']} appel(s), {C.tokens_compacts(c['tokens'])} tokens, "
            f"{C.tokens_compacts(c['generes'])} générés, {C.tokens_compacts(c['traites'])} traités")


def afficher(jeu: str, res: dict, stats: dict, nb_dossiers: int) -> None:
    print(f"Tokens par étape : {jeu}")
    print(f"Journaux : {stats['fichiers']} fichier(s) lu(s) dans {nb_dossiers} dossier(s), "
          f"{stats['fichiers_illisibles']} illisible(s), {stats['lignes_ignorees']} ligne(s) ignorée(s).")
    print("tokens = entrée + cache écrit + sortie ; générés = sortie ; traités = tout, cache lu compris.")
    for p in res["paliers"]:
        print()
        print(f"{p['id']} {p['titre']}".rstrip())
        for r in (x for x in res["etapes"] if str(x["phase"]) == p["id"]):
            meth = r["methode"] + (" (partiel)" if r["partiel"] else "")
            if r["methode"] == "non mesuré":
                print(f"  {r['id']}  {r['titre']} : non mesuré")
            else:
                print(f"  {r['id']}  {r['titre']} : {meth}, {_ligne_chiffres(r)}")
        print(f"  Palier {p['id']} : {p['mesurees']}/{p['etapes']} étape(s) mesurée(s), {_ligne_chiffres(p)}")
    t = res["total"]
    print()
    print(f"Total : {t['mesurees']}/{t['etapes']} étape(s) mesurée(s), {_ligne_chiffres(t)}")
    if res["hors_etapes"] is not None:
        print(f"Hors étapes (dans la période du jeu) : {_ligne_chiffres(res['hors_etapes'])}")


def main(argv: list[str] | None = None) -> int:
    C.console_utf8()
    p = argparse.ArgumentParser(description="Tokens par étape de la roadmap, lus dans les journaux de Claude Code.")
    p.add_argument("jeu")
    p.add_argument("--logs", help="dossier des journaux (par défaut : détecté d'après la racine du panel)")
    p.add_argument("--json", action="store_true", help="sortie JSON")
    p.add_argument("--racine", help="racine du panel (par défaut : celle qui contient ce skill)")
    a = p.parse_args(argv)
    racine = C.racine_panel(a.racine)
    dj = C.dossier_jeu(racine, a.jeu)
    fichier = dj / "ROADMAP.json"
    if not fichier.is_file():
        C.echec(f"{C.chemin_affiche(fichier, racine)} n'existe pas : pas de roadmap, pas de tokens par étape.")
    try:
        roadmap = C.lire_json(fichier)
    except (OSError, ValueError):
        C.echec("ROADMAP.json illisible (JSON invalide).")
    if not isinstance(roadmap, dict):
        C.echec("ROADMAP.json : objet JSON attendu.")
    dossiers = dossiers_logs(racine, a.logs)
    if not dossiers:
        C.echec("Aucun journal de Claude Code trouvé pour ce panel : indique le dossier avec --logs <dossier>.")
    fichiers = []
    for d in dossiers:
        fichiers += fichiers_logs(d)
    appels, stats = lire_appels(fichiers)
    res = attribuer(roadmap, appels)
    if a.json:
        sortie = {"jeu": a.jeu, "dossiers": len(dossiers), **stats, "appels_lus": len(appels), **res}
        print(C.json_texte(sortie), end="")
    else:
        afficher(a.jeu, res, stats, len(dossiers))
    return 0


if __name__ == "__main__":
    raise SystemExit(C.lancer(main))
