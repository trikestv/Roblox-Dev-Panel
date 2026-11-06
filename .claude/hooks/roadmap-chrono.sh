#!/usr/bin/env bash
# Chrono de la roadmap : temps de travail réel de Claude sur l'étape active (python scripts/roadmap.py).
# Argument : debut (hook UserPromptSubmit) ou fin (hook Stop). Le JSON du hook arrive sur stdin (session_id).
# Silencieux et sans échec possible : n'écrit rien, sort toujours avec le code 0 (même sans Python).

mode=${1:-}
case "$mode" in
  debut | fin) ;;
  *) exit 0 ;;
esac

entree=$(cat 2>/dev/null)

racine=${CLAUDE_PROJECT_DIR:-$(cd "$(dirname "$0")/../.." 2>/dev/null && pwd)}
cd "$racine" 2>/dev/null || exit 0
[ -f scripts/roadmap.py ] || exit 0

# Premier Python 3.10+ qui marche vraiment (sous Windows, python3/python peuvent être l'alias du Microsoft Store).
for candidat in "python3" "python" "py -3"; do
  set -- $candidat
  command -v "$1" >/dev/null 2>&1 || continue
  if "$@" -c 'import sys; raise SystemExit(sys.version_info < (3, 10))' >/dev/null 2>&1; then
    printf '%s' "$entree" | "$@" scripts/roadmap.py "hook-$mode" >/dev/null 2>&1
    break
  fi
done

exit 0
