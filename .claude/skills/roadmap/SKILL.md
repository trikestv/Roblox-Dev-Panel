---
name: roadmap
description: Crée, met à jour et suit la roadmap d'un jeu (jeux/<Jeu>/ROADMAP.json) - objectif « version 1 publiable », 4 à 6 phases, petites étapes vérifiables de 15 à 120 min de travail de Claude avec critères d'acceptation (playtest, screen_capture, tests), dépendances, skills et estimation - puis la tient à jour avec la CLI python scripts/roadmap.py (demarrer, terminer, bloquer, reprendre, pause, ajouter-temps après un workflow avec ses tokens, etat, detail, calibration). Le temps réel du travail de Claude est mesuré par les hooks du chrono, jamais le temps de l'utilisateur. À utiliser quand l'utilisateur veut une roadmap, un planning ou les étapes d'un jeu, demande où en est le jeu, son pourcentage de finition ou la prochaine étape, veut commencer, finir ou bloquer une étape, après le bouton « Mettre à jour » de l'onglet Roadmap de l'application, et avant tout travail sur une étape de la roadmap.
argument-hint: "<Jeu> [créer | mettre à jour | prochaine étape]"
---

# Roadmap d'un jeu

Chaque jeu a une roadmap : `jeux/<Jeu>/ROADMAP.json`, versionnée avec le jeu. L'onglet **Roadmap** de l'application l'affiche (pourcentage de finition en haut, phases, étapes, temps estimé et temps réel) et se recharge seul quand le fichier change. Jeu visé : `$ARGUMENTS`, sinon le jeu dont parle l'utilisateur ; s'il y a un doute, demande.

Tout passe par la CLI, depuis la racine du panel (Python 3.10+, `py -3` sous Windows si `python` manque) :

| Commande | Effet |
|---|---|
| `python scripts/roadmap.py valider <Jeu>` / `--tous` | Schéma, ids, phases, dépendances, cycles, statuts ; code 1 et messages en cas d'erreur |
| `python scripts/roadmap.py etat <Jeu> [--json]` | %, statuts, étape active ; par palier (phase) et au total : %, étapes terminées, estimé, réel (tours / workflows), écart, tokens, nombre de workflows ; calibration, reste ajusté, tokens par heure réelle et tokens restants estimés |
| `python scripts/roadmap.py detail <Jeu> <id> [--json]` | Une étape : chaque workflow ou agent (nom, date, durée, tokens, agents, outils, réf.) et le résumé de ses tours (nombre, durée, attentes retirées, tokens avec entrée / cache écrit / cache lu / sortie, outils) |
| `python scripts/roadmap.py demarrer <Jeu> <id>` | Étape `en_cours` et étape active du panel (une seule à la fois) ; `--rouvrir` pour une étape terminée |
| `python scripts/roadmap.py pause` | Arrête le chrono (l'étape reste `en_cours`) |
| `python scripts/roadmap.py terminer <Jeu> <id>` | Étape `terminee`, affiche réel / estimé ; `--non-mesure` pour une étape finie avant le chrono |
| `python scripts/roadmap.py bloquer <Jeu> <id> "<raison>"` / `reprendre <Jeu> <id>` | Blocage et levée du blocage |
| `python scripts/roadmap.py ajouter-temps <Jeu> <id> <secondes> --source workflow\|agent --nom "<nom>" --tokens N --agents N --outils N --ref <id>` | Temps et tokens d'un workflow ou d'un agent en arrière-plan (options facultatives ; l'ancienne forme marche toujours) |
| `python scripts/roadmap.py calibration` | Ratio réel / estimé sur toutes les étapes terminées et mesurées, tous jeux |

## 1. Lire le jeu avant d'écrire la roadmap

1. `jeux/<Jeu>/NOTES.md` en entier : concept, intentions de l'utilisateur, systèmes et leur état, décisions, TODO. S'il contient encore `Import : en cours`, le jeu n'est pas encore lisible : la roadmap commence par les étapes de `/importer-jeu` (audit, liaison Script Sync en Keep Studio, sauvegarde `.rbxlx`, playtest de référence, NOTES.md), suivies d'une étape « réviser la roadmap avec l'utilisateur » ; n'invente pas le contenu de la v1 avant l'import.
2. Les documents qu'il cite (cahier des charges, `docs/` du jeu, `CHANGELOG.md`) : ce qu'ils demandent devient des étapes.
3. `jeux/<Jeu>/graphify-out/GRAPH_REPORT.md` s'il existe (modules centraux, communautés) ; sinon un coup d'œil aux dossiers du jeu. Ce que le code fait déjà est **terminé**, ce qui n'est qu'un bouchon ne l'est pas.
4. Roadmap déjà présente : `python scripts/roadmap.py etat <Jeu>` et lis le fichier. On la **met à jour**, on ne la réécrit pas.

## 2. Construire une bonne roadmap

- **Objectif** : une phrase qui dit ce que « version 1 publiable » veut dire pour ce jeu (contenu minimal, plateformes, ce qui est hors v1).
- **4 à 6 phases**, dans l'ordre, par exemple : `p1` Prototype jouable (la boucle de jeu tourne, même moche), `p2` Systèmes (progression, sauvegarde, économie, sécurité serveur), `p3` Contenu (niveaux, ennemis, objets), `p4` Polish (UI finale, VFX, animations, sons, mobile), `p5` Publication (tests multi-joueurs, performance, page du jeu, publication). Adapte les titres au jeu.
- **Étapes petites et vérifiables** : 15 à 120 min de travail de Claude chacune. Plus grosse : découpe-la. Titre à l'infinitif ou nominal court (« Placer et vendre une tour »), description de ce qui change dans le code ou la place.
- **Critères d'acceptation** vérifiables par Claude, jamais « ça marche » : « playtest de 2 min sans erreur ni warning dans la console », « screen_capture du HUD sur écran téléphone : rien de coupé », « TestVFX passe », « l'achat est refusé côté serveur sans assez de pièces (test via execute_luau) », « luau-lsp strict sans erreur ». Ce qui ne se vérifie que par l'utilisateur (fluidité, ressenti) : le dire dans le critère (« avis de l'utilisateur sur la fluidité »).
- **Dépendances** : seulement les vraies (l'étape ne peut pas commencer sans l'autre), sans cycle. Une étape de Polish ne dépend pas de toutes les étapes de Contenu.
- **Skills** : les skills du panel utiles à l'étape (`ui-studio`, `vfx-roblox`, `animation-roblox`, `modele-3d-blender`, `roblox-dev:roblox-security`, `roblox-dev:roblox-datastores`…), d'après la table « Utilisation automatique » de `CLAUDE.md`.
- Ce qui est déjà fait (d'après NOTES.md et le code) entre comme étapes **terminées non mesurées** (§ 5) : le pourcentage reflète alors le vrai avancement.

## 3. Estimer en minutes de travail de Claude

`estimation_min` est le temps de travail de Claude (tours et workflows, vérifications comprises : playtest, captures, corrections), **pas** le temps d'un humain ni la durée calendaire. Repères avant toute calibration : un module simple avec son test 15 à 30 min ; une UI complète avec captures mobile 45 à 90 min ; un effet VFX en couches vérifié 30 à 60 min ; une animation polie dans Blender 60 à 120 min ; un système serveur sécurisé avec DataStore 60 à 120 min.

Puis `python scripts/roadmap.py calibration` : ratio réel / estimé sur toutes les étapes terminées et mesurées de tous les jeux. Au-dessus de 1, Claude met plus longtemps que prévu ; garde les estimations honnêtes (ne les gonfle pas pour coller au ratio), l'application et `etat` affichent déjà le « reste ajusté » = reste estimé × ratio. Tu peux réviser l'estimation d'une étape **pas encore commencée** si tu en sais plus ; jamais celle d'une étape terminée.

## 4. Écrire ou modifier le fichier

Format (version 1), JSON UTF-8, indentation de 2 espaces :

```json
{
  "format": 1,
  "jeu": "<Jeu>",
  "objectif": "…",
  "creee_le": "2026-11-06",
  "maj_le": "2026-11-06T10:00:00Z",
  "phases": [{ "id": "p1", "titre": "Prototype jouable", "description": "…" }],
  "etapes": [
    {
      "id": "e01",
      "phase": "p1",
      "titre": "…",
      "description": "…",
      "criteres": ["playtest de 2 min sans erreur dans la console"],
      "skills": ["ui-studio"],
      "dependances": [],
      "statut": "a_faire",
      "estimation_min": 45,
      "reel_s": 0,
      "sessions": [],
      "debut_le": null,
      "fin_le": null,
      "notes": ""
    }
  ]
}
```

- Ids : `e01`, `e02`… (`e100` au-delà de 99), **stables pour toujours** : une étape abandonnée se supprime, son id ne se réutilise pas ; une nouvelle étape prend l'id libre suivant. Ordre du tableau = ordre de travail conseillé.
- Statuts : `a_faire`, `en_cours`, `terminee`, `bloquee` (avec `bloquee_raison`). Change-les **par la CLI**, pas à la main.
- À la main, tu ne touches qu'à la structure : objectif, phases, ajout/suppression/découpage d'étapes, titres, descriptions, critères, dépendances, skills, notes, estimations des étapes non commencées. Puis `python scripts/roadmap.py valider <Jeu>`, à corriger jusqu'à « roadmap valide ».
- **Ne modifie jamais `reel_s` ni `sessions`** : la validation refuse un `reel_s` différent de la somme des sessions, et le temps mesuré est la seule donnée qu'on ne peut pas reconstituer.
- Avant une refonte (plus de quelques étapes supprimées ou redécoupées), montre le plan à l'utilisateur et attends son accord.

## 5. Étapes finies avant le chrono

Pour ce qui était déjà fait quand la roadmap est créée : ajoute l'étape avec son estimation (ce qu'elle aurait coûté), puis `python scripts/roadmap.py terminer <Jeu> <id> --non-mesure`. Elle passe `terminee` avec `reel_s: null` : elle compte dans le pourcentage, l'application affiche « non mesuré », et elle reste hors de la calibration. Jamais de temps inventé.

## 6. Protocole de travail sur une étape

1. **Avant de travailler** sur une étape : `python scripts/roadmap.py demarrer <Jeu> <id>`. La commande rappelle les critères et signale les dépendances non terminées (préviens l'utilisateur si tu commences quand même). Une seule étape active pour tout le panel : démarrer une autre étape déplace le pointeur (l'ancienne reste `en_cours`).
2. Le chrono est automatique (`.claude/hooks/roadmap-chrono.sh`, voir « Mesure du temps » ci-dessous) : la durée de chaque tour de Claude, moins ses attentes de l'utilisateur, va à l'étape active (session `tour`).
3. **Travail sans rapport avec l'étape** (question générale, autre jeu, réglage du panel) : `python scripts/roadmap.py pause` d'abord, `demarrer` ensuite pour reprendre.
4. **Workflow ou agent en arrière-plan** sur l'étape : il tourne après la fin du tour, les hooks ne le voient pas. À sa notification de fin (`<task-notification>`), recopie son bloc `<usage>` :
   ```
   python scripts/roadmap.py ajouter-temps <Jeu> <id> <duration_ms / 1000> --source workflow --nom "<nom du workflow>" --tokens <subagent_tokens> --agents <agent_count> --outils <tool_uses> --ref <id de la tâche>
   ```
   `--source agent` pour un agent lancé en arrière-plan avec l'outil Agent (pas d'`agent_count` : omets `--agents`). Ex. `<duration_ms>754000</duration_ms>` → `754`. Une fois par workflow ou agent ; une valeur absente de la notification : omets l'option (jamais 0 inventé). Les agents lancés au premier plan pendant un tour sont déjà comptés dans le tour : pas d'`ajouter-temps` pour eux.
5. **Critères vérifiés** (playtest, console, captures, tests réellement faits dans ce tour ou un précédent) : `python scripts/roadmap.py terminer <Jeu> <id>`. Elle affiche réel / estimé : dis-le en une ligne à l'utilisateur avec le nouveau pourcentage. Jamais `terminer` sur un critère non vérifié.
6. **Bloquée** (outil absent, étape manuelle de l'utilisateur, décision attendue) : `python scripts/roadmap.py bloquer <Jeu> <id> "<raison>"`, puis passe à une autre étape possible. Blocage levé : `reprendre <Jeu> <id>`, puis `demarrer`.
7. Besoin nouveau en cours de route : ajoute d'abord une étape (§ 4), puis démarre-la.
8. **NOTES.md à jour** : à chaque étape terminée ou bloquée, mets à jour l'état des systèmes, les décisions et le TODO de `jeux/<Jeu>/NOTES.md`. La roadmap dit quoi faire et combien de temps ça a pris ; NOTES.md dit comment le jeu est construit.

## 7. Rendre compte

Après création ou mise à jour : `python scripts/roadmap.py valider <Jeu>` puis `etat <Jeu>`, et donne à l'utilisateur en quelques lignes : l'objectif, les phases avec leur nombre d'étapes, le pourcentage, le temps estimé restant (et ajusté s'il y a une calibration), la prochaine étape conseillée (première `a_faire` dont les dépendances sont terminées) ; rappelle que l'onglet **Roadmap** de l'application affiche le détail.

## Mesure du temps

Seul le temps de travail de Claude compte, jamais celui de l'utilisateur :
- **Tour** : de la demande (`UserPromptSubmit`) à la fin de la réponse (`Stop`). Le temps entre deux tours (l'utilisateur lit, réfléchit) n'est pas compté.
- **Attentes de l'utilisateur exclues** : dialogue de permission (`PermissionRequest`, notification `permission_prompt`), question `AskUserQuestion`, plan à approuver `ExitPlanMode`, dialogue d'un serveur MCP (notifications `elicitation_dialog`, `elicitation_url_dialog`). L'attente s'ouvre à ces hooks et se ferme à la fin de l'outil suivant (`PostToolUse`, `PostToolUseFailure`) ou au `Stop`. La session enregistrée garde la durée retirée dans `attente_s` (présent seulement s'il est > 0).
- **Approximations** : aucun hook ne signale l'accord de l'utilisateur, donc une attente de permission se termine à la fin de l'outil autorisé, dont la durée d'exécution n'est pas comptée ; après un **refus**, l'attente se termine à la fin de l'outil suivant ou du tour. En mode auto ou sans permissions, il n'y a pas de dialogue de permission : aucune attente de permission n'est retirée (les questions `AskUserQuestion`, les plans `ExitPlanMode` et les dialogues MCP le restent).
- Un tour de plus de 6 h de **travail** (attentes retirées) ou de plus de 48 h écoulées est ignoré (marqueur périmé) : un dialogue laissé ouvert toute la nuit ne fait pas perdre le tour. Un tour interrompu par l'utilisateur (Échap) ne déclenche pas `Stop` : il n'est pas compté, et l'application affiche « Claude travaille » jusqu'à la demande suivante ou la fin de la session (`SessionEnd` retire le marqueur, sans rien créditer).
- `etat` signale une attente en cours dans le tour suivi (« Claude attend l'utilisateur depuis… ») ; celle d'une autre session n'est pas signalée, puisque le temps de l'étape continue avec le tour suivi.

## Tokens

- **tokens** = entrée + cache écrit + sortie (`input_tokens + cache_creation_input_tokens + output_tokens` de chaque réponse de l'API), soit à 1-3 % près le chiffre que Claude Code donne pour un agent ou un workflow (`subagent_tokens`). Le **cache lu** (`cache_read_input_tokens`) est montré à part (détail des tours), jamais additionné.
- **Tours** : au `Stop` (et quand `demarrer`, `pause`, `terminer`, `bloquer` créditent le tour en cours), le chrono lit le transcript de la session (`transcript_path` du hook), à partir de sa taille au début du tour (`transcript_offset`, 64 Mo au plus), compte chaque réponse une fois (une réponse est écrite en plusieurs entrées, parfois étalées sur plusieurs secondes, qui répètent le même `message.id` et le même usage) et compte les appels d'outils (ids `tool_use` distincts). Une réponse appartient au segment qui contient sa **première** entrée, repérée par sa position dans le transcript : `demarrer` note la taille du transcript au moment de la commande dans `roadmap-actif.json` (`transcript_offset`, avec `depuis_precis` à la milliseconde), et la réponse qui lance `demarrer`, `terminer`, `pause` ou `bloquer` revient à l'étape qu'elle quitte, une seule fois. Les sous-agents **de premier plan** du tour (`<session>/subagents/agent-*.jsonl` dont le `.meta.json` dit `"requestShape": "foreground"`) sont ajoutés d'après la date de première entrée de chaque réponse, avec la même borne précise de part et d'autre d'un changement d'étape ; les agents de fond et `subagents/workflows/**` ne le sont jamais (ils passent par `ajouter-temps`, sinon double compte). La session enregistre `tokens`, `tokens_detail` (`entree`, `cache_ecrit`, `cache_lu`, `sortie`), `outils` et `agents` (sous-agents comptés, s'il y en a).
- **Non mesuré** : transcript absent ou illisible → la session n'a pas de champ `tokens` (jamais 0 pour « inconnu ») ; `etat` et l'application marquent alors les totaux « partiel », comme pour une étape terminée non mesurée (`reel_s` null ou 0).
- **Limites** : la disposition des sous-agents est lue au mieux (fichier ou meta absent, autre disposition : ignoré sans erreur) ; le travail de l'agent principal quand il traite une notification de fin de workflow ou d'agent n'est pas compté (ni avec le workflow ni dans un tour) ; les tokens du tour en cours ne sont comptés qu'à sa fin.
- `etat` donne aussi les **tokens par heure réelle** (somme des tokens / heures des sessions qui en ont, tous les jeux) et les **tokens restants estimés** (reste ajusté × ce rythme).

## Fichiers d'exécution (non versionnés)

`.claude/roadmap-actif.json` (étape active : `jeu`, `etape`, `depuis` ; pour les tokens `depuis_precis`, `transcript`, `transcript_offset`) et `.claude/roadmap-tours/<session>.json` (tour en cours : `debut`, attentes closes `attentes`, attente en cours `attente_depuis`, `transcript` et `transcript_offset` pour les tokens) sont propres au PC et ignorés par Git, comme `.claude/.roadmap.lock` (verrou pris quelques millisecondes par chaque écriture ; un verrou de plus de 60 s est retiré tout seul). Pointeur vers une étape introuvable ou qui n'est plus en cours (signalé par `valider`) : `python scripts/roadmap.py pause`.
