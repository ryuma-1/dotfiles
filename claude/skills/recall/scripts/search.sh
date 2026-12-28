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

# 1記録を1行 (改行は \037) にまとめて日付順に並べ，最後に改行へ戻す．
# 他の記録からリンクされていれば，末尾に「リンク元：[[タイトル]]」を付ける (ファイルには書かない)
# LC_ALL=C: macOS の awk は，en_US.UTF-8 などで異なる漢字の文字列を等しいと判定することがあるため
TERMS="$(printf '%s\n' "$@")" LC_ALL=C awk '
  BEGIN { n = split(ENVIRON["TERMS"], terms, "\n"); list = (ENVIRON["TERMS"] == "") }
  FNR == 1 {
    k++
    title[k] = FILENAME; sub(/.*\//, "", title[k]); sub(/\.md$/, "", title[k])
    date[k] = "日付なし"; meta = ($0 == "---")
    if (meta) next
  }
  meta && $0 == "---" { meta = 0; next }
  meta && /^date: / { date[k] = substr($0, 7, 16); sub(/T/, " ", date[k]); next }
  meta { next }
  {
    body[k] = body[k] "\037" $0
    rest = $0
    while (match(rest, /\[\[[^]]+\]\]/)) {
      to = substr(rest, RSTART + 2, RLENGTH - 4); sub(/[|#].*/, "", to); sub(/.*\//, "", to)
      rest = substr(rest, RSTART + RLENGTH)
      if (to != title[k] && !((to, k) in seen)) {
        seen[to, k] = 1
        from[to] = from[to] (from[to] == "" ? "" : "，") "[[" title[k] "]]"
      }
    }
  }
  END {
    for (j = 1; j <= k; j++) {
      head = date[j] " — " title[j]
      if (list) { print head; continue }
      for (i = 1; i <= n; i++)
        if (terms[i] != "" && index(tolower(head body[j]), tolower(terms[i]))) {
          back = from[title[j]]
          print "## " head body[j] (back == "" ? "" : "\037\037リンク元：" back)
          break
        }
    }
  }
' "${files[@]}" | LC_ALL=C sort -r | tr '\037' '\n'
