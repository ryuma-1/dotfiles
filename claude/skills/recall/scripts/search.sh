#!/usr/bin/env bash
# /learned の記録を読み出す (読み取り専用，新しい日付から順に表示)．
#   引数なし: 全記録の見出しを1行ずつ表示する
#   引数あり: いずれかの語を含む記録を，補足も含めて表示する (大文字小文字は区別しない)
# Vault の場所は LEARNED_VAULT で変更できる (既定値: ~/git/notes)．
set -euo pipefail

dir="${LEARNED_VAULT:-$HOME/git/notes}/learned"
if [[ ! -d "$dir" ]]; then
  echo "記録が見つかりません: $dir" >&2
  exit 1
fi

files=()
for f in "$dir"/[0-9]*.md; do
  if [[ -f "$f" ]]; then files=("$f" ${files[@]+"${files[@]}"}); fi
done
if [[ ${#files[@]} -eq 0 ]]; then
  echo "記録がまだありません: $dir" >&2
  exit 1
fi

TERMS="$(printf '%s\n' "$@")" awk '
  function flush_entry(  i) {
    if (entry == "") return
    for (i = 1; i <= n; i++)
      if (terms[i] != "" && index(tolower(entry), tolower(terms[i]))) { print entry; break }
    entry = ""
  }
  BEGIN { n = split(ENVIRON["TERMS"], terms, "\n"); list = (ENVIRON["TERMS"] == "") }
  FNR == 1 { flush_entry(); date = FILENAME; sub(/.*\//, "", date); sub(/\.md$/, "", date) }
  /^## [0-9][0-9]:[0-9][0-9] / {
    flush_entry()
    entry = "## " date " " substr($0, 4)
    if (list) { print substr(entry, 4); entry = "" }
    next
  }
  entry != "" { entry = entry "\n" $0 }
  END { flush_entry() }
' "${files[@]}"
