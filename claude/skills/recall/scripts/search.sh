#!/usr/bin/env bash
# /learned の記録を読み出す (読み取り専用，新しい順に表示)．
#   引数なし: 全記録のタイトルを1行ずつ表示する
#   引数あり: いずれかの語を含む記録を，補足も含めて表示する (大文字小文字は区別しない)
# Vault の場所は LEARNED_VAULT で変更できる (既定値: ~/git/notes)．
set -euo pipefail

dir="${LEARNED_VAULT:-$HOME/git/notes}/learned"
if [[ ! -d "$dir" ]]; then
  echo "記録が見つかりません: $dir" >&2
  exit 1
fi

files=("$dir"/*.md)
if [[ ! -e "${files[0]}" ]]; then
  echo "記録がまだありません: $dir" >&2
  exit 1
fi

# 1記録を1行 (改行は \037) にまとめて日付順に並べ，最後に改行へ戻す
TERMS="$(printf '%s\n' "$@")" awk '
  function flush_entry(  i, head) {
    if (title == "") return
    head = date " " repo " — " title
    if (list) print head
    else for (i = 1; i <= n; i++)
      if (terms[i] != "" && index(tolower(head body), tolower(terms[i]))) { print "## " head body; break }
  }
  BEGIN { n = split(ENVIRON["TERMS"], terms, "\n"); list = (ENVIRON["TERMS"] == "") }
  FNR == 1 {
    flush_entry()
    title = FILENAME; sub(/.*\//, "", title); sub(/\.md$/, "", title)
    date = "日付なし"; repo = "-"; body = ""; meta = ($0 == "---")
    if (meta) next
  }
  meta && $0 == "---" { meta = 0; next }
  meta && /^date: / { date = substr($0, 7, 16); sub(/T/, " ", date); next }
  meta && /^repo: / { repo = substr($0, 7); gsub(/"/, "", repo); next }
  meta { next }
  { body = body "\037" $0 }
  END { flush_entry() }
' "${files[@]}" | LC_ALL=C sort -r | tr '\037' '\n'
