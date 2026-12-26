#!/usr/bin/env bash
# 標準入力の1行目を見出し，2行目以降を本文として，今日の学びファイルに追記する．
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
  echo "見出しと本文の両方が必要です" >&2
  exit 1
fi

repo="$(basename "$(git rev-parse --show-toplevel 2>/dev/null || pwd)")"
now="$(date '+%Y-%m-%d %H:%M')"
file="$vault/learned/${now% *}.md"

mkdir -p "$vault/learned"
{
  if [[ -s "$file" ]]; then echo; fi
  printf '## %s %s — %s\n\n%s\n' "${now#* }" "$repo" "$title" "$body"
} >> "$file"

echo "$file"
