#!/usr/bin/env bash
# tests/user-hook.sh — 個人の hook の入口（harness user-hook / self-install --codex-home。決定 0023）のテスト
# （このリポジトリ専用。ペイロードではない）
#
# 使い方:  bash tests/user-hook.sh
# 終了コード: 全シナリオ pass で 0、1 つでも落ちれば 1。
#
# 守る不変条件:
#   - self-install は Codex の個人の hooks.json に user-hook の SessionStart と PreToolUse を 1 つずつ置く。
#     やり直しても増えず、ほかの hook は残す
#   - user-hook session-start は、配布物の無い clone・worktree で固定バージョンを install し、hook の JSON を 1 つ出す
#   - ハーネスの無いリポジトリ・git でないディレクトリでは何も出さない
#   - user-hook pre-tool-use は、プロジェクトの codex-deny.sh に判定を任せる
set -u

REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
WORK="$(mktemp -d)" || { echo "tests/user-hook.sh: mktemp -d に失敗した"; exit 2; }
trap 'rm -rf "$WORK"' EXIT INT TERM
export HOME="$WORK/home"; mkdir -p "$HOME"
unset CODEX_HOME HARNESS_SOURCE

passed=0; failed=0
failed_names=()
errors=()
OUT=""; CODE=0

g() { git -c user.email=t@t -c user.name=t "$@"; }

ok_or_fail() { # <名前>
  if [ "${#errors[@]}" -eq 0 ]; then passed=$((passed + 1)); echo "PASS  $1"
  else
    failed=$((failed + 1)); failed_names+=("$1"); echo "FAIL  $1"
    printf '      %s\n' "${errors[@]}"
    printf '%s\n' "$OUT" | tail -15 | sed 's/^/      | /'
  fi
  errors=()
}

json_ok() { # <文字列>  node があれば JSON として読めるか確かめる
  command -v node >/dev/null 2>&1 || return 0
  printf '%s' "$1" | node -e 'JSON.parse(require("fs").readFileSync(0,"utf8"))' 2>/dev/null
}

# ---------------------------------------------------------------- フィクスチャ
# source は作業ツリーの今の内容を 1 コミットにしたもの。manifest の source は公開 URL なので、install させるときは
# HARNESS_SOURCE でこの source を指す（tests/lockfile.sh と同じ）
SRC="$WORK/src"
mkdir -p "$SRC" && cp -R "$REPO/harness" "$REPO/bin" "$REPO/VERSION" "$REPO/CHANGELOG.md" "$SRC/" &&
  g -C "$SRC" init -q -b main . && g -C "$SRC" add -A && g -C "$SRC" commit -q -m v1 ||
  { echo "tests/user-hook.sh: source の準備に失敗した"; exit 2; }
BASE="$WORK/base"
mkdir -p "$BASE" && g -C "$BASE" init -q -b main . && g -C "$BASE" commit -q --allow-empty -m init &&
  (cd "$BASE" && bash "$SRC/bin/harness" init --source "$SRC") >"$WORK/init.out" 2>&1 &&
  g -C "$BASE" add -A && g -C "$BASE" commit -q --no-verify -m harness ||
  { echo "tests/user-hook.sh: init に失敗した"; cat "$WORK/init.out"; exit 2; }
BIN="$WORK/bin"
(cd "$BASE" && bash "$SRC/bin/harness" self-install --dir "$BIN") >/dev/null 2>&1 ||
  { echo "tests/user-hook.sh: self-install に失敗した"; exit 2; }
H="$BIN/harness"

hook_in() { # <cwd>  Codex が SessionStart / PreToolUse の hook に渡す JSON（cwd だけ使う）
  printf '{"session_id":"s","cwd":"%s","hook_event_name":"SessionStart","model":"m"}' "$1"
}

# ---------------------------------------------------------------- U1: self-install が Codex の個人の hook を置く
U1() {
  local CH="$WORK/codex-home"
  OUT="$(bash "$H" self-install --dir "$BIN" --codex-home "$CH" 2>&1)"; CODE=$?
  [ "$CODE" = 0 ] || errors+=("self-install の終了コードが ${CODE}")
  [ -f "$CH/hooks.json" ] || { errors+=("hooks.json を置いていない"); return; }
  json_ok "$(cat "$CH/hooks.json")" || errors+=("hooks.json が JSON として読めない")
  grep -qF "\\\"$BIN/harness\\\" user-hook session-start" "$CH/hooks.json" || errors+=("SessionStart に user-hook session-start が無い: $(cat "$CH/hooks.json")")
  grep -qF "\\\"$BIN/harness\\\" user-hook pre-tool-use" "$CH/hooks.json" || errors+=("PreToolUse に user-hook pre-tool-use が無い")
  printf '%s\n' "$OUT" | grep -q '/hooks' || errors+=("Codex の /hooks で信頼することを言わない")
  if command -v node >/dev/null 2>&1; then
    # やり直しても増えない。ほかの hook は残す
    node -e '
      const fs=require("fs"),f=process.argv[1],j=JSON.parse(fs.readFileSync(f,"utf8"));
      j.hooks.SessionStart.push({hooks:[{type:"command",command:"echo mine",timeout:5}]});
      fs.writeFileSync(f,JSON.stringify(j));' "$CH/hooks.json"
    bash "$H" self-install --dir "$BIN" --codex-home "$CH" >/dev/null 2>&1
    [ "$(grep -o 'user-hook session-start' "$CH/hooks.json" | wc -l | tr -d ' ')" = 1 ] || errors+=("やり直すと user-hook session-start が増えた")
    [ "$(grep -o 'user-hook pre-tool-use' "$CH/hooks.json" | wc -l | tr -d ' ')" = 1 ] || errors+=("やり直すと user-hook pre-tool-use が増えた")
    grep -q 'echo mine' "$CH/hooks.json" || errors+=("ほかの hook を消した")
  fi
  # --codex-home が無ければ ~/.codex があるときだけ置く
  rm -rf "$HOME/.codex"
  bash "$H" self-install --dir "$BIN" >/dev/null 2>&1
  [ ! -e "$HOME/.codex/hooks.json" ] || errors+=("~/.codex が無いのに作った")
  mkdir -p "$HOME/.codex"
  bash "$H" self-install --dir "$BIN" >/dev/null 2>&1
  grep -q 'user-hook session-start' "$HOME/.codex/hooks.json" 2>/dev/null || errors+=("~/.codex があるのに置かなかった")
  return 0
}
U1; ok_or_fail "U1: self-install は Codex の個人の hooks.json に user-hook を置き、やり直しても増やさずほかの hook を残す"

# ---------------------------------------------------------------- U2: 配布物の無い clone で固定バージョンを install する
# clone は main worktree とつながらないので、bootstrap（プロジェクトの hook）では入らなかった
U2() {
  local C="$WORK/u2" pin
  git clone -q "$BASE" "$C"
  [ ! -f "$C/.harness/bin/harness" ] || errors+=("前提が崩れた: clone に CLI がある")
  pin="$(sed -n 's/^  "source_commit": *"\(.*\)",\{0,1\}$/\1/p' "$C/.harness/manifest.json")"
  OUT="$(cd "$WORK" && hook_in "$C" | HARNESS_SOURCE="$SRC" bash "$H" user-hook session-start 2>"$WORK/u2.err")"; CODE=$?
  [ "$CODE" = 0 ] || errors+=("終了コードが ${CODE}: $(cat "$WORK/u2.err")")
  [ -f "$C/.harness/bin/harness" ] || errors+=("install しなかった: $OUT / $(cat "$WORK/u2.err")")
  [ -f "$C/.agents/skills/session-catchup/SKILL.md" ] || errors+=("スキルが入っていない")
  [ "$(tr -d '\r\n' <"$C/.harness/installed" 2>/dev/null)" = "$pin" ] || errors+=("入ったのが固定バージョンでない")
  json_ok "$OUT" || errors+=("出力が JSON として読めない: $OUT")
  printf '%s\n' "$OUT" | grep -q '"systemMessage"' || errors+=("利用者に見える systemMessage を出さない")
  printf '%s\n' "$OUT" | grep -q 'SKILL.md を直接読む' || errors+=("この session ではスキルを直接読むことを伝えない")
  printf '%s\n' "$OUT" | grep -q 'reloadSkills' && errors+=("Codex に無い reloadSkills を出した")
  # 入った後は session-start.sh の現在地を文脈に渡すだけ（install しない）
  OUT="$(hook_in "$C" | bash "$H" user-hook session-start 2>/dev/null)"
  json_ok "$OUT" || errors+=("2 回目の出力が JSON として読めない: $OUT")
  printf '%s\n' "$OUT" | grep -q 'install した' && errors+=("入っているのにまた install した")
  return 0
}
U2; ok_or_fail "U2: user-hook session-start は、配布物の無い clone に固定バージョンを install する"

# ---------------------------------------------------------------- U3: linked worktree でも入る（分岐元の固定バージョン）
U3() {
  local C="$WORK/u3" W="$WORK/u3-wt"
  git clone -q "$BASE" "$C"
  g -C "$C" worktree add -q "$W" -b u3 >/dev/null 2>&1 || { errors+=("worktree を作れない"); return; }
  OUT="$(hook_in "$W" | HARNESS_SOURCE="$SRC" bash "$H" user-hook session-start 2>/dev/null)"
  [ -f "$W/.harness/bin/harness" ] || errors+=("worktree に install しなかった: $OUT")
  [ -z "$(git -C "$W" status --porcelain)" ] || errors+=("install した後に差分がある: $(git -C "$W" status --porcelain | tr '\n' ' ')")
  return 0
}
U3; ok_or_fail "U3: user-hook session-start は、配布物の無い linked worktree にも固定バージョンを install する"

# ---------------------------------------------------------------- U4: ハーネスの無いところでは何もしない
U4() {
  local P="$WORK/plain"
  mkdir -p "$P" && g -C "$P" init -q .
  OUT="$(hook_in "$P" | bash "$H" user-hook session-start 2>&1)"; CODE=$?
  [ "$CODE" = 0 ] || errors+=("ハーネスの無いリポジトリで終了コードが ${CODE}")
  [ -z "$OUT" ] || errors+=("ハーネスの無いリポジトリで何か出した: $OUT")
  [ ! -e "$P/.harness" ] || errors+=("ハーネスの無いリポジトリに .harness を作った")
  OUT="$(hook_in "$WORK/home" | bash "$H" user-hook session-start 2>&1)"; CODE=$?
  [ "$CODE" = 0 ] && [ -z "$OUT" ] || errors+=("git でないディレクトリで何か出した（${CODE}）: $OUT")
  OUT="$(hook_in "$P" | bash "$H" user-hook pre-tool-use 2>&1)"; CODE=$?
  [ "$CODE" = 0 ] && [ -z "$OUT" ] || errors+=("ハーネスの無いリポジトリで pre-tool-use が何か出した（${CODE}）: $OUT")
  return 0
}
U4; ok_or_fail "U4: ハーネスの無いリポジトリ・git でないディレクトリでは何も出さない"

# ---------------------------------------------------------------- U5: pre-tool-use はプロジェクトの deny に任せる
U5() {
  local C="$WORK/u2"   # U2 で入れた clone
  [ -f "$C/.harness/scripts/codex-deny.sh" ] || { errors+=("前提が崩れた: codex-deny.sh が無い"); return; }
  OUT="$(printf '{"cwd":"%s","hook_event_name":"PreToolUse","tool_name":"Bash","tool_input":{"command":"git push --force origin main"}}' "$C" |
    bash "$H" user-hook pre-tool-use 2>&1)"
  printf '%s\n' "$OUT" | grep -q '"permissionDecision":"deny"' || errors+=("git push --force を止めない: $OUT")
  OUT="$(printf '{"cwd":"%s","hook_event_name":"PreToolUse","tool_name":"Bash","tool_input":{"command":"ls"}}' "$C" |
    bash "$H" user-hook pre-tool-use 2>&1)"
  [ -z "$OUT" ] || errors+=("ls を止めた: $OUT")
  return 0
}
U5; ok_or_fail "U5: user-hook pre-tool-use は、プロジェクトの codex-deny.sh で標準 deny を効かせる"

# ---------------------------------------------------------------- U6: install に失敗したら直し方を出す（curl は勧めない）
U6() {
  local C="$WORK/u6"
  git clone -q "$BASE" "$C"
  OUT="$(hook_in "$C" | HARNESS_SOURCE="$WORK/nowhere" bash "$H" user-hook session-start 2>/dev/null)"; CODE=$?
  [ "$CODE" = 0 ] || errors+=("install に失敗したとき終了コードが ${CODE}")
  json_ok "$OUT" || errors+=("出力が JSON として読めない: $OUT")
  printf '%s\n' "$OUT" | grep -q 'install に失敗' || errors+=("失敗を言わない: $OUT")
  printf '%s\n' "$OUT" | grep -qF "$H\\\" install" || errors+=("この CLI での install を案内しない: $OUT")
  printf '%s\n' "$OUT" | grep -q 'curl' && errors+=("curl を勧めた")
  return 0
}
U6; ok_or_fail "U6: install に失敗したら、この CLI での install を案内する（curl は勧めない）"

echo
echo "tests/user-hook.sh: pass=$passed fail=$failed"
[ "$failed" = 0 ] || { printf '  failed: %s\n' "${failed_names[@]}"; exit 1; }
