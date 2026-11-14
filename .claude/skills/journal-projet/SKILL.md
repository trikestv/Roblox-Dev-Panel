---
name: journal-projet
description: Crée et tient à jour le journal de projet d'un jeu de jeux/<Jeu>/ - un artifact claude.ai privé qui garde la trace de la construction - onglet « Le projet » (le jeu en bref, la méthode, le fil jour par jour, toutes les décisions de l'utilisateur datées avec ses mots, ce qui attend sa confirmation, ce que lui seul peut faire, chantiers ouverts et défauts connus, où sont les fichiers) et un onglet par artifact déjà publié du jeu (roadmap, aperçus de modèles, pages de validation, maquettes). Données dans jeux/<Jeu>/journal/journal.json, faits tirés seulement du dépôt et des artifacts du jeu, rien d'inventé. À utiliser à chaque jalon - fin d'une étape de la roadmap ou commit notable, chaque décision de l'utilisateur, chaque nouvel artifact du jeu - et sur /journal-projet <Jeu> ; aussi quand l'utilisateur demande le journal, la trace, l'historique, un récapitulatif ou « qu'est-ce qu'on a décidé ».
argument-hint: "<Jeu>"
---

# Journal de projet d'un jeu

Jeu visé : `$ARGUMENTS`, sinon le jeu dont parle l'utilisateur ; s'il y a un doute, demande. Toutes les commandes se lancent depuis la racine du panel (Python 3.10+, `py -3` sous Windows si `python` manque) ; `S=.claude/skills/journal-projet/scripts`.

| Fichier (`jeux/<Jeu>/journal/`, versionné) | Rôle |
|---|---|
| `journal.json` | Seule source des faits du journal (format ci-dessous) |
| `index.html` | Page principale, **générée** par `construire.py` : ne pas l'éditer à la main |
| `pages/<cle>/…` | Copie préparée de la page de chaque onglet, avec ses images (`preparer_pages.py`) |
| `manifeste.json` | sha256 de chaque fichier tel que publié la dernière fois (écrit par `--marquer-publie`) |

| Commande | Effet |
|---|---|
| `python $S/construire.py <Jeu> --initialiser` | `journal.json` squelette d'après `NOTES.md` (refuse s'il existe) |
| `python $S/construire.py <Jeu> [--verifier] [--sortie <dossier>]` | Valide ; génère `index.html` (sauf `--verifier`) |
| `python $S/preparer_pages.py <Jeu> [--cle <cle>]` | Copie et complète la page de chaque onglet dans `pages/<cle>/` |
| `python $S/construire.py <Jeu> --publication` | JSON pour l'outil Artifact : `file_path`, `root`, `files` changés, `supprimes`, `url`, `title`, `icon` |
| `python $S/construire.py <Jeu> --marquer-publie <url>` | Après une publication réussie : `url` dans `journal.json`, `manifeste.json` |
| `python $S/tokens_par_etape.py <Jeu> [--json]` | Tokens par étape, par palier et au total, lus dans les journaux de Claude Code (nombres seulement) |

## 1. Quand mettre à jour

À chaque jalon, sans attendre qu'on le demande : fin d'une étape de la roadmap ou commit notable, chaque décision de l'utilisateur, chaque nouvel artifact du jeu (nouvel onglet). Mets aussi `etat_au` à l'heure du point (ISO 8601 avec décalage, ex. `2026-11-14T02:00:00+01:00`) et `chantiers.au`. Pas encore de journal : `--initialiser`, puis complète-le.

## 2. Rassembler les faits

Lis, pour le jeu :
1. `jeux/<Jeu>/NOTES.md`, `docs/DECISIONS.md`, `CHANGELOG.md`, le cahier des charges s'il existe (`docs/CAHIER_DES_CHARGES.md`).
2. `git log --date=iso -- jeux/<Jeu>` (dates et messages des commits).
3. `python scripts/roadmap.py etat <Jeu> --json` (étapes faites, en cours, temps) et `python $S/tokens_par_etape.py <Jeu>`.
4. Les artifacts du jeu (outil Artifact, action `read`) : ce qu'ils montrent et les mots de l'utilisateur qu'ils citent.

Règles :
- **Rien d'inventé.** Chaque entrée a sa `source` : le fichier le plus précis du dépôt (`jeux/<Jeu>/docs/DECISIONS.md, 2026-11-07`), un commit (`commit 1a2b3c4`), ou l'artifact qui le montre (`onglet grand-hub (VCA5…)`). Sans date ou sans source, une décision n'entre pas.
- **Décision prise dans la conversation** : écris-la d'abord dans `docs/DECISIONS.md` (ou `NOTES.md`) avec sa date et les mots de l'utilisateur, puis cite ce fichier.
- **Un chiffre n'entre que s'il est mesuré** (tests, modèles comptés, étapes, tokens lus dans les journaux), avec la commande en source (`python scripts/roadmap.py etat <Jeu>`, `tokens_par_etape.py <Jeu>`).
- **Les mots de l'utilisateur** vont tels quels dans `citation` (fautes comprises) ; `choix` les reformule en clair.
- **Aucun identifiant de modèle** dans les fichiers versionnés : « Claude », « des agents Claude ». `construire.py` refuse un nom de modèle suivi de son numéro de version (Fable, Opus, Sonnet, Haiku), dans `journal.json` comme dans les fichiers texte de `pages/<cle>/` ; `preparer_pages.py` s'arrête (code 1) sur une page ou un fichier joint qui en contient, avec le fichier et la ligne. Corrige la page d'origine, ou la copie si elle est la source, puis relance.
- Tutoiement, phrases simples, en français.

## 3. Format de `journal.json` (format 1)

Les clés inconnues sont gardées et ignorées. Dans les textes, seulement `**gras**` et `` `code` `` ; tout le reste est échappé (jamais de HTML).

```json
{
  "format": 1, "jeu": "<Jeu>", "url": null,
  "titre": "<Jeu>, le journal de construction", "surtitre": "Tower defense Roblox",
  "etat_au": "2026-11-14T02:00:00+01:00", "intro": "…",
  "theme": {"accent": {"clair": "#5a3fd0", "sombre": "#a48cff"},
            "bandes": [{"nom": "Espace", "clair": "#7a4fe0", "sombre": "#b08cff"}]},
  "chiffres": [{"valeur": "12 / 20", "libelle": "étapes du plan terminées", "source": "python scripts/roadmap.py etat <Jeu>"}],
  "jeu_en_bref": {"titre": "…", "texte": ["…"], "cartes": [{"titre": "…", "texte": "…"}], "note": "…", "sources": ["NOTES.md, Concept"]},
  "methode": {"titre": "…", "cartes": [], "intro_etapes": "…", "etapes": ["**Un plan**, critiqué avant d'être suivi."], "note": "…", "sources": ["…"]},
  "fil": [{"du": "2026-11-05", "au": "2026-11-06", "titre": "le cœur du jeu", "points": ["…"], "sources": ["CHANGELOG.md"]}],
  "decisions": [{"date": "2026-11-13", "sujet": "Grand hub", "choix": "…", "citation": "<mots exacts>", "source": "…"}],
  "a_confirmer": [{"sujet": "…", "texte": "…", "source": "…"}],
  "a_faire": [{"sujet": "…", "texte": "…", "source": "…"}],
  "chantiers": {"au": "2026-11-14T02:00:00+01:00", "ouverts": [{"sujet": "…", "texte": "…", "source": "…"}], "defauts": [{"texte": "…", "source": "…"}]},
  "fichiers": {"titre": "Où tout est rangé sur ton PC", "liste": [{"libelle": "Le jeu", "chemin": "Roblox-Dev-Panel/jeux/<Jeu>/", "note": "relié à Studio par Script Sync"}], "note": "…"},
  "onglets": [{"cle": "feuille-de-route", "titre": "Feuille de route", "description": "…", "url": "https://claude.ai/artifact/<id>", "source": "pages/feuille-de-route/index.html", "date": "2026-11-13"}],
  "pied": "…"
}
```

- Rendu : `sujet` en gras suivi de « : texte » (sans sujet, le texte seul, qui peut porter son propre `**gras**`) ; une `note` de fichier commence par une virgule implicite (« et … » reste collé) ; les défauts forment une phrase (« Deux défauts connus restent à corriger : … ; … ») ; une section vide affiche « Rien pour l'instant. ». Les sources de chaque section sont listées dans un bloc repliable « Sources ».
- `fil` : une entrée par jour ou par suite de jours (`au` null pour un seul jour) ; les dates s'écrivent « 1er novembre », « 5 et 6 novembre ».
- `chiffres` : 4 au plus pour une ligne pleine ; pas de chiffre, pas de grille.

## 4. Ajouter un onglet (nouvel artifact du jeu)

1. Ajoute l'entrée dans `onglets` : `cle` (minuscules et tirets, unique, pas `projet`), `titre`, `description`, `url` de l'artifact d'origine, `source` = chemin **relatif au dossier `journal/`** qui reste dans `jeux/<Jeu>/` (en général `pages/<cle>/index.html`, ou `../docs/maquette.html` si la page source est ailleurs dans le jeu), `date`.
2. Source absente du dépôt : récupère-la (§ 6).
3. `python $S/preparer_pages.py <Jeu> --cle <cle>` : copie la page et ses fichiers relatifs dans `pages/<cle>/`, ajoute doctype, `<html lang="fr">`, `<meta charset>`, viewport, `<base target="_blank">` (ou `target="_blank"` sur un `<base>` existant) et le marqueur `<meta name="journal-projet" content="onglet">` s'ils manquent (une page principale d'artifact, sans doctype ni `<head>`, est enveloppée). Relancer ne change rien. Sans ce marqueur, l'onglet affiche le message de repli (une page d'erreur du serveur n'est pas prise pour la copie).
   - Les fichiers joints doivent être **sous le dossier de la page source** (`img/a.png`, pas `../commun/logo.png`) : sinon le script s'arrête ; copie-les à côté de la page et corrige la référence.
   - Source hors de `pages/<cle>/` : les fichiers de `pages/<cle>/` que la page ne référence plus sont retirés (ils passent dans `supprimes` de `--publication`). Source dans `pages/<cle>/` : ils sont seulement signalés.

L'onglet montre une **copie** (un artifact ne peut pas en afficher un autre), toujours avec le lien « Ouvrir la page seule » vers l'original et un message de repli si le cadre ne s'affiche pas.

## 5. Publier

Privé par défaut : c'est l'utilisateur qui le partage. Rien n'est envoyé à un service externe (seule la feuille de style Google Fonts est chargée).

1. `python $S/preparer_pages.py <Jeu>`
2. `python $S/construire.py <Jeu>` (valide, génère `index.html`, vérifie l'équilibre des balises).
3. Regarde avec Read **chaque image nouvelle ou modifiée** (`--publication` les liste sur stderr) avant de la publier.
4. `python $S/construire.py <Jeu> --publication` → `file_path`, `root`, `files`, `supprimes`, `url`.
5. Journal déjà publié (`url` non nulle) : outil Artifact action `read` sur l'`url`, puis action `list` avec `scope: "files"` ; compare avec `files` et `supprimes`. Puis publie avec `url`, `file_path`, `root` et `files` = une map `{chemin: chemin}` des `files`, plus `chemin: null` pour chaque entrée de `supprimes` (et pour un fichier publié qui n'a plus lieu d'être). **Jamais avec `edits`** (incompatible avec `files`). Plus de 255 fichiers : plusieurs publications sur la même `url`.
   Première publication (`url` null) : publie avec `file_path`, `root`, `files` (la liste), `title` et `icon: "book"`.
6. `python $S/construire.py <Jeu> --marquer-publie <url>` (refuse une autre adresse que celle de `journal.json` sans `--forcer`).
7. Première fois : note l'adresse du journal dans `NOTES.md` du jeu.
8. Commit local (`journal/` et `NOTES.md`) ; pas de push sans demande de l'utilisateur.

Donne ensuite le lien à l'utilisateur, en une ligne.

## 6. Récupérer une source manquante

`preparer_pages.py` s'arrête sur « source manquante : relis-la depuis <url> (outil Artifact, action read, paths) dans <chemin>, puis relance » : outil Artifact, action `read` avec `url` = celle de l'onglet et `paths` = le chemin publié (`index.html` pour la page, sinon le chemin indiqué), enregistre le fichier obtenu à `<chemin>`, puis relance `preparer_pages.py`. Regarde chaque image récupérée avant de la publier.
