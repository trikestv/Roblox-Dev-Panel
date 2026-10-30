#!/usr/bin/env bash
# Formate (StyLua) puis lint (Selene) le fichier .luau/.lua que Claude vient d'éditer.
# Sortie 2 = erreurs Selene renvoyées à Claude pour correction. Outil absent = ignoré.

input=$(cat)
file=$(printf '%s' "$input" | sed -n 's/.*"file_path"[[:space:]]*:[[:space:]]*"\([^"]*\)".*/\1/p' | head -n 1)
# Chemins Windows (JSON "C:\\x\\y") → "C:/x/y", lisible par Git Bash, StyLua et Selene.
file=${file//\\\\//}

case "$file" in
  *.luau | *.lua) ;;
  *) exit 0 ;;
esac
[ -f "$file" ] || exit 0

cd "$CLAUDE_PROJECT_DIR" || exit 0
# Outils installés par Rokit, visibles même avant un redémarrage de Claude Code.
PATH="$HOME/.rokit/bin:$PATH"

if command -v stylua >/dev/null 2>&1; then
  stylua "$file" >/dev/null 2>&1
fi

if command -v selene >/dev/null 2>&1; then
  if ! out=$(selene --display-style quiet "$file" 2>&1); then
    printf 'Selene a trouvé des problèmes dans %s :\n%s\n' "$file" "$out" >&2
    exit 2
  fi
fi

exit 0
