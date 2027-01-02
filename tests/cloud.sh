#!/usr/bin/env bash
# tests/cloud.sh — クラウドの会話の準備と hook のシナリオテスト（このリポジトリ専用。ペイロードではない。決定 0045）
#
# 使い方:  bash tests/cloud.sh
# settings.fragment.json のコマンドをそのまま取り出して動かす。agent-harness と leak-audit の取り先は手元のリポジトリ、
# gitleaks と uv は偽物にして、ネットワークには出ない。本物のクラウドで動くかは、ここでは確かめられない。
set -u
REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
WORK="$(mktemp -d)" || exit 2
trap 'rm -rf "$WORK"' EXIT INT TERM
export HOME="$WORK/home"; mkdir -p "$HOME"
unset CLAUDE_CONFIG_DIR CLAUDE_CODE_REMOTE HARNESS_SOURCE 2>/dev/null || true
passed=0; failed=0; OUT=""; CODE=0
g() { git -c user.email=t@t -c user.name=t "$@"; }
expect() { # <名前> <終了コード> [出力に含む正規表現] [含まない正規表現]
  if [ "$CODE" = "$2" ] && { [ -z "${3:-}" ] || printf '%s' "$OUT" | grep -qE -- "$3"; } &&
    { [ -z "${4:-}" ] || ! printf '%s' "$OUT" | grep -qE -- "$4"; }; then passed=$((passed + 1)); echo "PASS  $1"
  else failed=$((failed + 1)); echo "FAIL  $1（期待 $2 / 実際 ${CODE}）"; printf '%s\n' "$OUT" | sed 's/^/      | /'; fi
}
hook() { # <イベント> <コマンドに含まれる語> <標準入力>
  local c
  c="$(python3 - "$REPO/harness/adapters/claude/settings.fragment.json" "$1" "$2" <<'PY'
import json, sys
d = json.load(open(sys.argv[1], encoding="utf-8"))
print(next(h["command"] for e in d["hooks"][sys.argv[2]] for h in e["hooks"] if sys.argv[3] in h["command"]), end="")
PY
)"
  OUT="$(cd "$P" && printf '%s' "$3" | CLAUDE_PROJECT_DIR="$P" sh -c "$c" 2>&1)"; CODE=$?
}
json_ok() { printf '%s' "$OUT" | python3 -c 'import json,sys; d=json.load(sys.stdin); print(d["hookSpecificOutput"]["additionalContext"])' >"$WORK/ctx" 2>&1 || CODE=9; }

BIN="$WORK/bin"; mkdir -p "$BIN"; export PATH="$BIN:$PATH"
printf '#!/bin/sh\nexit 0\n' >"$BIN/gitleaks"
printf '#!/bin/sh\n[ -z "${UV_FAIL:-}" ]\n' >"$BIN/uv"; chmod +x "$BIN"/*
# agent-harness の取り先: 今の作業ツリーの中身を 1 つの commit にしたもの
S="$WORK/src"; mkdir -p "$S"
(cd "$REPO" && git ls-files -z -co --exclude-standard -- bin harness VERSION CHANGELOG.md .gitattributes | tar --null -cf - -T -) | tar xf - -C "$S"
g init -q -b main "$S"; g -C "$S" add -A; g -C "$S" commit -q -m src
L="$WORK/skills"; mkdir -p "$L/security/leak-audit/scripts"; : >"$L/security/leak-audit/scripts/scan.py"; : >"$L/security/leak-audit/scripts/find_candidates.py"
g init -q -b main "$L"; g -C "$L" add -A; g -C "$L" commit -q -m s
export HARNESS_LEAK_AUDIT_URL="$L" HARNESS_LEAK_AUDIT_COMMIT="$(git -C "$L" rev-parse HEAD)"
# 導入済みのプロジェクトを作り、clone し直す（配布物も git の設定も無い、クラウドと同じ形）
O="$WORK/orig"; g init -q -b main "$O"
(cd "$O" && HARNESS_SOURCE="$S" bash "$S/bin/harness" init --source "$S") >"$WORK/init.log" 2>&1
sed -i.bak "s|^  \"source\": .*|  \"source\": \"$S\",|" "$O/.harness/manifest.json"; rm -f "$O/.harness/manifest.json.bak"
g -C "$O" add -A; g -C "$O" commit -q --no-verify -m init
P="$WORK/p"; git clone -q "$O" "$P"
GD="$P/.git"; HEAD0="$(git -C "$P" rev-parse HEAD)"; START='{"session_id":"s1","hook_event_name":"SessionStart","source":"startup"}'
bash_in() { python3 -c 'import json,sys; print(json.dumps({"tool_name":"Bash","tool_input":{"command":sys.argv[1]}}), end="")' "$1"; }

# ---- 手元では何もしない ----
hook SessionStart harness-cloud-ready "$START"
[ -e "$GD/harness-cloud-ready" ] || [ -e "$HOME/.cache/agent-harness/cloud" ] && CODE=9
expect "A1: 手元では準備を動かさない" 0 "" "harness-cloud\]"
hook PreToolUse harness-cloud-guard "$(bash_in 'git push')"; expect "A2: 手元では guard が止めない" 0
printf 'CLOUD_NO_PROMPTS=always\n' >>"$P/.harness/checks.sh"
hook PreToolUse harness-cloud-no-prompts '{}'; expect "A3: 手元では質問を断らない" 0
hook PermissionRequest harness-cloud-no-prompts '{}'; [ -z "$OUT" ] || CODE=9; expect "A4: 手元では承認を断らない" 0

export CLAUDE_CODE_REMOTE=true
# ---- 準備の前・失敗 ----
hook PreToolUse harness-cloud-guard "$(bash_in 'cd x && git push origin HEAD')"
expect "G1: 準備が済むまで push を止める（git の hook が無くても）" 2 '^\[harness-gate\] v=1 STOP reason=setup$'
hook PreToolUse harness-cloud-guard "$(bash_in 'git status && cat .githooks/pre-push')"; expect "G2: push でないコマンドは通す" 0
UV_FAIL=1 hook SessionStart harness-cloud-ready "$START"; json_ok; OUT="$(cat "$WORK/ctx")"
[ ! -e "$GD/harness-cloud-ready" ] || CODE=9
expect "S1: 1 つでも失敗したら済んだ印を付けず、どれが失敗したかを言う" 0 '^\[harness-cloud\] v=1 FAILED step=dictionary$'
git -C "$P" config --get core.hooksPath >/dev/null && CODE=0 || CODE=1; OUT=""
expect "S2: ほかの準備が失敗しても git の hook は有効にする" 0
HARNESS_LEAK_AUDIT_COMMIT=0000000000000000000000000000000000000001 hook SessionStart harness-cloud-ready "$START"; json_ok; OUT="$(cat "$WORK/ctx")"
expect "S3: 固定した leak-audit を取れなければ失敗にする" 0 'FAILED step=leak-audit$'
mv "$S" "$S.off"; hook SessionStart harness-cloud-ready "$START"; json_ok; OUT="$(cat "$WORK/ctx")"; mv "$S.off" "$S"
expect "S4: agent-harness を取れなくても、形の決まった 1 行を出す" 0 '^\[harness-cloud\] v=1 FAILED step=harness$'

# ---- 準備が済む ----
hook SessionStart harness-cloud-ready "$START"; json_ok; OUT="$(cat "$WORK/ctx")"
[ -f "$GD/harness-cloud-ready" ] && [ -f "$P/.harness/scripts/pre-push.sh" ] && [ -f "$HOME/.cache/agent-harness/cloud/leak-audit/scripts/scan.py" ] || CODE=9
expect "S5: 全部済めば印を付け、やり直しもできる" 0 "^\[harness-cloud\] v=1 READY harness=$(cat "$REPO/VERSION")$"
OUT="$(git -C "$P" status --porcelain | grep -v 'checks.sh')"; [ -z "$OUT" ] && CODE=0 || CODE=1
expect "S6: 準備で作業ツリーに差分を作らない" 0
OUT="$(cat "$GD/harness-cloud-start")"; [ "$OUT" = "$HEAD0" ] && CODE=0 || CODE=1; expect "S7: 始めた時点のコミットを記録する" 0
g -C "$P" commit -q --no-verify --allow-empty -m later; rm "$GD/harness-cloud-ready"; hook SessionStart harness-cloud-ready "$START"
[ "$(cat "$GD/harness-cloud-start")" = "$HEAD0" ] || CODE=9; expect "S8: やり直しても、始めた時点の記録は上書きしない" 0 READY
rm "$GD/harness-cloud-start" "$GD/harness-cloud-ready"; hook SessionStart harness-cloud-ready "$START"
[ ! -e "$GD/harness-cloud-start" ] || CODE=9; expect "S9: push 先に無いコミットは、始めた時点として記録しない" 0 READY
hook SessionStart harness-cloud-ready "$START"; expect "S10: 済んでいれば、次からは普段の表示だけ" 0 "session-catchup" "harness-cloud\]"
OUT="$(cd "$P" && bash .harness/bin/harness autoupdate check --force 2>&1)"; CODE=$?
expect "S11: クラウドでは自動 update をしない" 0 "止めている（クラウドの会話"

# ---- 準備の後の guard ----
hook PreToolUse harness-cloud-guard "$(bash_in 'git push -u origin HEAD')"; expect "G3: 準備が済めば push を通す（検査は git の pre-push）" 0
for c in 'git push --no-verify' 'git push origin x --no-verif' 'git -c core.hooksPath=/dev/null push' 'git config core.hooksPath /tmp/x' 'GIT_CONFIG_COUNT=1 git push'; do
  hook PreToolUse harness-cloud-guard "$(bash_in "$c")"; expect "G4: 関門を避ける指定を止める: $c" 2 'STOP reason=bypass$'
done
git -C "$P" config core.hooksPath /tmp/none
hook PreToolUse harness-cloud-guard "$(bash_in 'git push')"; git -C "$P" config core.hooksPath .githooks
expect "G5: git の hook の設定が外れていれば止める" 2 "STOP reason=setup"

# ---- 質問と承認 ----
hook PreToolUse harness-cloud-no-prompts '{}'; expect "Q1: CLOUD_NO_PROMPTS=always なら質問を断り、文章で書かせる" 2 "返答に文章で書き"
hook PermissionRequest harness-cloud-no-prompts '{}'
OUT="$(printf '%s' "$OUT" | python3 -c 'import json,sys; print(json.load(sys.stdin)["hookSpecificOutput"]["decision"]["behavior"])' 2>&1)"
expect "Q2: 承認の要求を断る" 0 "^deny$"
git -C "$P" checkout -q -- .harness/checks.sh
hook PreToolUse harness-cloud-no-prompts '{}'; expect "Q3: 設定が無ければ質問を断らない" 0
hook PermissionRequest harness-cloud-no-prompts '{}'; [ -z "$OUT" ] || CODE=9; expect "Q4: 設定が無ければ承認を断らない" 0

echo; echo "tests/cloud.sh: pass=$passed fail=$failed"
[ "$failed" = 0 ]
