#!/usr/bin/env bash
# スキルの書式の検査。公式の書き方（platform.claude.com の agent-skills/best-practices。2027-01-03 に確認）のうち、
# 機械で決まるものだけを見る。agent-skills の scripts/check-skills.sh と同じ決まり。
# 使い方: bash tests/lint-skills.sh [<スキルのフォルダを並べたディレクトリ>]（既定: harness/skills）
set -u
cd "${1:-$(dirname "$0")/../harness/skills}" || exit 2
bad=0; n=0
ng() { echo "$1: $2"; bad=1; }
chars() { printf '%s' "$1" | LC_ALL=C tr -d '\200-\277' | wc -c | tr -d ' '; }   # どの locale でも UTF-8 の字数になる
for d in */; do
  d="${d%/}"; f="$d/SKILL.md"; n=$((n + 1))
  [ -f "$f" ] || { ng "$d" "SKILL.md が無い"; continue; }
  name="$(sed -n 's/^name: *//p' "$f" | head -1)"; desc="$(sed -n 's/^description: *//p' "$f" | head -1)"
  [ "$name" = "$d" ] || ng "$f" "name（${name}）がディレクトリ名と違う。agentskills の仕様で一致が要る"
  printf '%s' "$name" | grep -qE '^[a-z0-9-]{1,64}$' || ng "$f" "name は a-z、0-9、- だけで 64 字まで"
  case "$name" in *claude*|*anthropic*) ng "$f" "name に claude と anthropic は使えない" ;; esac
  [ -n "$desc" ] || ng "$f" "description が無い"
  c="$(chars "$desc")"; [ "$c" -le 1024 ] || ng "$f" "description が ${c} 字。1024 字までに減らす"
  t="$(printf '%s' "$desc" | grep -oE '<[^ <>][^<>]*>' | head -1)"; [ -z "$t" ] || ng "$f" "description に ${t} がある。<…> を使わず、値の例で書く"
  printf '%s' "$desc" | grep -qE ': |:$| #|^[][{}&*!%@`,?>|"-]' && ng "$f" "description が引用符なしの YAML として読めない（「: 」「 #」か、記号で始まる）。「 - 」などに言い換える"
  [ "$(wc -l <"$f" | tr -d ' ')" -lt 500 ] || ng "$f" "500 行以上ある。詳細を同じフォルダの別ファイルへ移す"
  for r in "$d"/*.md "$d"/*/*.md; do
    [ -f "$r" ] && [ "$r" != "$f" ] && [ "$(wc -l <"$r" | tr -d ' ')" -gt 100 ] || continue
    head -20 "$r" | grep -qE '^(#+ *)?(目次|Contents)' || ng "$r" "100 行を超えるのに目次が無い。見出しの下に「目次: …」を 1 行足す"
  done
done
[ "$n" -gt 0 ] || { echo "スキルが 1 つも無い"; exit 2; }
exit "$bad"
