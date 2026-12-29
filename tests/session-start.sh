#!/usr/bin/env bash
# tests/session-start.sh — harness/scripts/session-start.sh の出力のテスト（このリポジトリ専用。ペイロードではない）
#
# 使い方:  bash tests/session-start.sh
# 終了コード: 全件 pass で 0、1 つでも落ちれば 1。
#
# 表明すること（2.5.2）:
#   S1: NEXT の項目は見出し（最初の `**…**`）だけを出し、後ろの段落は出さない
#   S2: 見出しが無ければ最初の「。」まで。それも無ければ行全体
#   S3: 字下げした行（項目の下の箇条書き）と空の項目（`1.` だけ）は数えない
#   S4: 6 件目以降は出さず「ほか N 件」と言う
#   S5: 最終更新の行は日付まで
#   S7: 8,000 字を超える handoff のときだけ、縮め方を 1 行で知らせる（決定 0042）
#   S8: 既定ブランチの上でだけ、聞かずに縮めるよう言う
#   S6: 出力が UTF-8 として正しい（マルチバイト文字の途中で切っていない）
set -u

REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SCRIPT="$REPO/harness/scripts/session-start.sh"
WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT INT TERM

errors=()
has()    { printf '%s\n' "$OUT" | grep -qF -- "$1" || errors+=("$2（期待: $1）"); }
hasnot() { printf '%s\n' "$OUT" | grep -qF -- "$1" && errors+=("$2（出てはいけない: $1）"); }

git init -q "$WORK/p"
git -C "$WORK/p" symbolic-ref HEAD refs/heads/main
mkdir -p "$WORK/p/docs"
cat >"$WORK/p/docs/handoff.md" <<'EOF'
# handoff

最終更新: 2026-12-10（**長い要約。** これは出ない）

## NEXT（依存順）

1.
1. **見出しA（括弧の中に。句点）。** 本文A。長い段落が続く。
   - 字下げした補足は数えない
2. 見出しの無い項目B。後ろの文は出ない。
3. 句点も見出しも無い項目C
- **見出しD** 本文D
* **見出しE** 本文E
4. **見出しF** 本文F
5. **見出しG** 本文G

## 未確定事項

1. **ここは NEXT ではない**
EOF

OUT="$(cd "$WORK/p" && bash "$SCRIPT" 2>&1)"

has    "[harness]   1. 見出しA（括弧の中に。句点）。"   "S1: 見出しを出す"
hasnot "本文A"                                          "S1: 見出しの後ろは出さない"
has    "[harness]   2. 見出しの無い項目B。"              "S2: 最初の「。」まで"
hasnot "後ろの文は出ない"                                "S2: 「。」の後ろは出さない"
has    "[harness]   3. 句点も見出しも無い項目C"          "S2: 行全体"
hasnot "字下げした補足"                                  "S3: 字下げした行は数えない"
has    "[harness]   - 見出しD"                           "S1: - の項目"
has    "[harness]   * 見出しE"                           "S1: * の項目"
hasnot "見出しF"                                        "S4: 6 件目は出さない"
has    "[harness]   ほか 2 件"                           "S4: 残りの件数"
hasnot "ここは NEXT ではない"                            "NEXT の外は出さない"
has    "[harness] docs/handoff.md 最終更新: 2026-12-10" "S5: 日付"
hasnot "長い要約"                                       "S5: 日付の後ろは出さない"
[ "$(printf '%s\n' "$OUT" | grep -c '^\[harness\]   [0-9]\.$')" = 0 ] || errors+=("S3: 空の項目を出した")
printf '%s' "$OUT" | iconv -f UTF-8 -t UTF-8 >/dev/null 2>&1 || errors+=("S6: UTF-8 として不正")

hasnot "が大きい"                                       "S7: 小さい handoff では知らせない"
awk 'BEGIN { for (i = 0; i < 9000; i++) printf "%s", (i % 50 == 49) ? "あ\n" : "あ" }' >>"$WORK/p/docs/handoff.md"
OUT="$(cd "$WORK/p" && bash "$SCRIPT" 2>&1)"
has    "docs/handoff.md（9431 字） が大きい"             "S7: 大きい handoff を知らせる"
has    "docs-compact"                                   "S7: 縮め方を言う"
# S8. 既定ブランチの上では聞かずに縮めさせ、作業ブランチの上では縮めさせない（決定 0042 の追補）。
awk 'BEGIN { for (i = 0; i < 21000; i++) printf "%s", (i % 50 == 49) ? "あ\n" : "あ" }' >"$WORK/p/docs/learnings.md"
OUT="$(cd "$WORK/p" && bash "$SCRIPT" 2>&1)"
has    "聞かずに docs-compact"                          "S8: 既定ブランチでは縮めさせる"
has    "docs/learnings.md（21420 字）"                  "S8: learnings も知らせる"
git -C "$WORK/p" symbolic-ref HEAD refs/heads/topic
OUT="$(cd "$WORK/p" && bash "$SCRIPT" 2>&1)"
has    "既定ブランチの session に任せる"                "S8: 作業ブランチでは任せる"
hasnot "聞かずに"                                       "S8: 作業ブランチでは縮めさせない"

if [ ${#errors[@]} -eq 0 ]; then
  echo "PASS session-start"
  exit 0
fi
echo "FAIL session-start"
for e in "${errors[@]}"; do echo "  - $e"; done
echo "--- 出力"; printf '%s\n' "$OUT"
exit 1
