#!/usr/bin/env bash
# tests/stop-gate.sh — harness/adapters/claude/stop-gate.sh（Stop hook の関門）のシナリオテスト
# （このリポジトリ専用。ペイロードではない。決定 0030）
#
# 使い方:  bash tests/stop-gate.sh        終了コード: 全シナリオ pass で 0、1 つでも落ちれば 1
# 使い捨てのリポジトリに check.sh と関門を置き、Claude Code と同じ形の JSON を渡す。
set -u
REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
WORK="$(mktemp -d)" || { echo "tests/stop-gate.sh: mktemp -d に失敗した"; exit 2; }
trap 'rm -rf "$WORK"' EXIT INT TERM
unset CLAUDE_PROJECT_DIR
passed=0; failed=0; failed_names=()
g() { git -C "$W" -c user.email=t@t -c user.name=t "$@"; }
new_repo() { # <名前> [有効にする行]
  W="$WORK/$1"; mkdir -p "$W/.harness/scripts" "$W/docs"
  cp "$REPO/harness/scripts/check.sh" "$REPO/harness/adapters/claude/stop-gate.sh" "$W/.harness/scripts/"
  printf '%s\ncheck "unit" "test ! -f broken"\n' "${2-STOP_CHECK=always}" >"$W/.harness/checks.sh"
  echo a >"$W/a.txt"; git init -q -b main "$W"; g add -A; g commit -q -m base
  hook --baseline
}
hook() { # <--baseline | stop> [active] [追加の JSON]
  local arg=""; [ "$1" = --baseline ] && arg=--baseline
  OUT="$(printf '{"session_id":"s1","hook_event_name":"Stop","stop_hook_active":%s,"last_assistant_message":"\\"type\\":\\"subagent\\""%s}' \
    "${2:-false}" "${3:-}" | (cd "$W" && bash .harness/scripts/stop-gate.sh $arg) 2>&1)"
}
chk() { (cd "$W" && bash .harness/scripts/check.sh "$@") >/dev/null 2>&1; }
expect() { # <名前> <block|allow|warn> [正規表現]
  local got=allow
  case "$OUT" in *'"decision":"block"'*) got=block ;; *systemMessage*) got=warn ;; ?*) got="other" ;; esac
  if [ "$got" = "$2" ] && { [ -z "${3:-}" ] || printf '%s' "$OUT" | grep -qE "$3"; }; then
    passed=$((passed + 1)); echo "PASS  $1"
  else
    failed=$((failed + 1)); failed_names+=("$1"); echo "FAIL  $1（期待 $2 / 実際 ${got}）"; printf '%s\n' "$OUT" | sed 's/^/      | /'
  fi
}

new_repo off ""
echo b >"$W/a.txt"; hook stop;            expect "S1: 既定（STOP_CHECK なし）では何もしない" allow
g config harness.stopRequiresCheck true
hook stop;                                expect "S2: git config で有効にできる" block

new_repo r
hook stop;                                expect "S3: 何も変えていなければ通す（質問だけの turn）" allow
echo n >"$W/docs/n.md"; hook stop;        expect "S4: docs/ だけの変更は通す" allow
echo b >"$W/a.txt"; idx="$(g diff --cached --name-only; g status --porcelain)"
hook stop;                                expect "S5: 検査していない変更があれば差し戻す" block '1/3 回目.*記録が無い'
printf '%s' "$OUT" | node -e 'JSON.parse(require("fs").readFileSync(0,"utf8"))' 2>/dev/null || { command -v node >/dev/null && OUT=badjson; }
                                          expect "S5b: 差し戻しの出力は JSON として読める" block
OUT=""; [ "$idx" = "$(g diff --cached --name-only; g status --porcelain)" ] || OUT="index か作業ツリーが変わった"
                                          expect "S6: 関門は index と作業ツリーを変えない" allow
chk --since auto; hook stop true;         expect "S7: harness check が通れば通す" allow
g add -A; g commit -q -m c; hook stop;    expect "S8: 検査した中身をそのままコミットしても通す" allow
echo new >"$W/new.txt"; hook stop;        expect "S9: 追跡していない新しいファイルも変更として見る" block
hook stop true;                           expect "S10: 変更も検査もせずにまた止まったら、伝えて通す" warn '変更も検査もしていない'
hook stop;                                expect "S11: 同じ中身では繰り返さない" allow
echo c >"$W/a.txt"; chk --fast; chk --only unit
hook stop;                                expect "S12: --fast と --only の結果は通った記録に数えない" block '記録が無い'
touch "$W/broken"; chk; hook stop true;   expect "S13: 検査が落ちていれば、そう言って差し戻す" block '2/3 回目.*落ちている'
echo d >"$W/a.txt"; chk; hook stop true;  expect "S14: 3 回目まで差し戻す" block '3/3 回目'
echo e >"$W/a.txt"; chk; hook stop true;  expect "S15: 3 回差し戻しても通らなければ、伝えて通す" warn '3 回差し戻しても'
rm "$W/broken"; echo f >"$W/a.txt"
hook stop false ',"background_tasks":[{"id":"1","type":"subagent","status":"running","description":"x"}]'
                                          expect "S16: subagent が動いている間は差し戻さない" allow
hook stop false ',"background_tasks":[{"id":"1","type":"subagent","status":"completed"},{"id":"2","type":"shell","status":"running"}]'
                                          expect "S17: 終わった subagent と shell だけなら見る" block
mkdir "$W/.git/harness-check.lock"; echo $$ >"$W/.git/harness-check.lock/pid"
hook stop;                                expect "S18: harness check が走っている間は差し戻さない" allow
rm -rf "$W/.git/harness-check.lock"
hook --baseline; hook stop;               expect "S19: 再開で --baseline が呼ばれても、検査していない変更を忘れない" block
printf 'STOP_CHECK=always\ncheck "unit" "echo x >>a.txt"\n' >"$W/.harness/checks.sh"
chk; hook stop;                           expect "S20: 検査の間に中身が変わったら、通った記録にしない" block
g config harness.stopRequiresCheck false
hook stop;                                expect "S21: git config の false が checks.sh より優先される" allow

miss=0; for i in 1 2 3 4 5; do new_repo "racy$i"; echo b >"$W/a.txt"; hook stop; case "$OUT" in *block*) ;; *) miss=$((miss + 1)) ;; esac; done
[ "$miss" = 0 ] || OUT="5 回中 ${miss} 回見逃した"
                                          expect "S23: コミットの直後に同じサイズで書き換えても見逃さない" block
new_repo wt; git -C "$W" worktree add -q "$WORK/wt2" -b wt2; echo z >"$W/a.txt"; chk; W="$WORK/wt2"
hook --baseline; echo y >"$W/a.txt"
hook stop;                                expect "S22: linked worktree では、その作業ツリーの中身を見る" block

echo
echo "tests/stop-gate.sh: pass=$passed fail=$failed"
[ "$failed" = 0 ] || { printf '  failed: %s\n' "${failed_names[@]}"; exit 1; }
