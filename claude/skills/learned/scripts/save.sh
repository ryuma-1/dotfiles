#!/usr/bin/env bash
# 標準入力の1行目をタイトル (ファイル名)，2行目以降を本文として，学びを1つのノートに保存する．
# 同じタイトルがあれば「タイトル 2.md」のように番号を付ける．
# 引数に既存のノートのタイトルを渡すと，両方のノートの末尾に「関連：[[タイトル]]」を書く．
# 既存のノートに対して行う変更は，この1行の追記だけ．
# Vault の場所は LEARNED_VAULT で変更できる (既定値: ~/git/notes)．
set -euo pipefail

vault="${LEARNED_VAULT:-$HOME/git/notes}"
if [[ ! -d "$vault" ]]; then
  echo "Vault が見つかりません: $vault (LEARNED_VAULT を設定してください)" >&2
  exit 1
fi

IFS= read -r title || true
body="$(cat)"
if [[ -z "$title" || -z "$body" ]]; then
  echo "タイトルと本文の両方が必要です" >&2
  exit 1
fi

# ファイル名や Obsidian のリンクに使えない文字は，見た目の近い全角文字にする
name="$title"
name="${name//\//／}"; name="${name//\\/＼}"; name="${name//:/：}"; name="${name//\*/＊}"
name="${name//\?/？}"; name="${name//\"/”}"; name="${name//</＜}"; name="${name//>/＞}"
name="${name//|/｜}"; name="${name//\#/＃}"; name="${name//^/＾}"; name="${name//\[/［}"
name="${name//\]/］}"
if [[ "$name" == .* ]]; then name="．${name#.}"; fi
if (( $(printf '%s' "$name" | wc -c) > 240 )); then
  echo "タイトルが長すぎます" >&2
  exit 1
fi

mkdir -p "$vault/learned"

links=""
related=()
for t in "$@"; do
  if [[ -f "$vault/learned/$t.md" ]]; then
    links="$links${links:+，}[[$t]]"
    related+=("$vault/learned/$t.md")
  else
    echo "ノートがないためリンクしません: $t" >&2
  fi
done
if [[ -n "$links" ]]; then body="$body"$'\n\n'"関連：$links"; fi

file="$vault/learned/$name.md"
i=2
while [[ -e "$file" ]]; do file="$vault/learned/$name $i.md"; i=$((i + 1)); done

set -o noclobber
printf -- '---\ndate: %s\n---\n\n%s\n' "$(date '+%Y-%m-%dT%H:%M:%S')" "$body" > "$file"

new="[[$(basename "$file" .md)]]"
for f in ${related[@]+"${related[@]}"}; do
  if grep -qF "$new" "$f"; then continue; fi
  {
    if [[ -n "$(tail -c 1 "$f")" ]]; then echo; fi
    if [[ "$(tail -n 1 "$f")" != 関連：* ]]; then echo; fi
    echo "関連：$new"
  } >> "$f"
done

echo "$file"
