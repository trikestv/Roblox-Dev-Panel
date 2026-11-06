#!/usr/bin/env bash
# Chrono de la roadmap : temps de travail réel de Claude sur l'étape active (python scripts/roadmap.py hook-<mode>).
# Modes : debut (UserPromptSubmit), fin (Stop), attente (PermissionRequest, Notification, PreToolUse
# AskUserQuestion|ExitPlanMode), reprise (PostToolUse, PostToolUseFailure), fin-session (SessionEnd).
# Le JSON du hook arrive sur stdin (session_id). Silencieux et sans échec possible : n'écrit rien, sort toujours
# avec le code 0 (même sans Python). Une sortie de UserPromptSubmit irait dans le contexte de Claude, un code 2 le
# bloquerait.

mode=${1:-}
case "$mode" in
  debut | fin | attente | reprise | fin-session) ;;
  *) exit 0 ;;
esac

if [ -n "${CLAUDE_PROJECT_DIR:-}" ]; then
  racine=$CLAUDE_PROJECT_DIR
else
  case $0 in
    */*) racine=${0%/*}/../.. ;;
    *) racine=../.. ;;
  esac
fi
# CDPATH neutralisé et sortie de cd jetée : un chemin relatif suivrait CDPATH et cd l'afficherait sur stdout.
CDPATH='' cd -- "$racine" >/dev/null 2>&1 || exit 0

# Voie rapide de « reprise » (après chaque appel d'outil) : commandes internes de bash seulement (ni sous-shell, ni
# cat, ni Python). D'abord, sans même lire stdin : aucun marqueur de tour n'a d'attente en cours -> rien à faire
# (presque toujours). Fichiers ordinaires : la commande read les lit par blocs.
if [ "$mode" = reprise ]; then
  en_attente=''
  for f in .claude/roadmap-tours/*.json; do
    [ -f "$f" ] || continue
    contenu=''
    IFS= read -r -d '' contenu 2>/dev/null <"$f"
    if [[ $contenu == *'"attente_depuis"'* ]]; then
      en_attente=1
      break
    fi
  done
  [ -n "$en_attente" ] || exit 0
fi

# Tête de stdin par la commande interne read (code non nul en fin de flux, normal). Sur un tube, read lit octet par
# octet : on s'arrête à 4096 caractères (session_id est en tête du JSON) ; le reste n'est lu, par cat, que si
# Python doit tourner.
entree=''
IFS= read -r -d '' -n 4096 entree 2>/dev/null

# Reprise : seulement si le marqueur de CETTE session a une attente en cours.
if [ "$mode" = reprise ]; then
  re_cle='"session_id"[[:space:]]*:[[:space:]]*"([^"]*)"'
  re_sid='^[A-Za-z0-9][A-Za-z0-9._-]{0,199}$'
  if [[ $entree =~ $re_cle ]]; then
    sid=${BASH_REMATCH[1]}
    [[ $sid =~ $re_sid ]] || exit 0
    marqueur=.claude/roadmap-tours/$sid.json
    [ -f "$marqueur" ] || exit 0
    contenu=''
    IFS= read -r -d '' contenu 2>/dev/null <"$marqueur"
    [[ $contenu == *'"attente_depuis"'* ]] || exit 0
  elif [ "${#entree}" -lt 4096 ]; then
    exit 0 # entrée lue en entier, sans session_id
  fi
  # session_id absent de la tête (entrée tronquée) : Python décide sur l'entrée complète.
fi

[ -f scripts/roadmap.py ] || exit 0

# Premier Python 3.10+ qui marche vraiment (sous Windows, python3/python peuvent être l'alias du Microsoft Store).
for candidat in "python3" "python" "py -3"; do
  set -- $candidat
  command -v "$1" >/dev/null 2>&1 || continue
  if "$@" -c 'import sys; raise SystemExit(sys.version_info < (3, 10))' >/dev/null 2>&1; then
    { printf '%s' "$entree"; cat 2>/dev/null; } | "$@" scripts/roadmap.py "hook-$mode" >/dev/null 2>&1
    break
  fi
done

exit 0
