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
SID=s1; passed=0; failed=0; failed_names=()
g() { git -C "$W" -c user.email=t@t -c user.name=t "$@"; }
new_repo() { # <名前> [有効にする行]
  W="$WORK/$1"; mkdir -p "$W/.harness/scripts" "$W/docs"
  cp "$REPO/harness/scripts/check.sh" "$REPO/harness/adapters/claude/stop-gate.sh" "$W/.harness/scripts/"
  case "${2-}" in *check*) printf '%s\n' "$2" ;; *) printf '%s\ncheck "unit" "test ! -f broken"\n' "${2-STOP_CHECK=always}" ;; esac >"$W/.harness/checks.sh"
  echo a >"$W/a.txt"; git init -q -b main "$W"; g add -A; g commit -q -m base
  hook --baseline
}
hook() { # <--baseline | stop> [active] [追加の JSON]
  local arg=""; [ "$1" = --baseline ] && arg=--baseline
  OUT="$(printf '{"session_id":"%s","hook_event_name":"Stop","stop_hook_active":%s,"last_assistant_message":"\\"type\\":\\"subagent\\""%s}' \
    "$SID" "${2:-false}" "${3:-}" | (cd "$W" && bash .harness/scripts/stop-gate.sh $arg) 2>&1)"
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
n="$(wc -l <"$W/.git/harness-check-runs")"; OUT="$(cd "$W" && bash .harness/scripts/check.sh 2>&1 | grep 'NOTE: 検査の間に')"
case "$OUT" in *a.txt*) [ "$n" = "$(wc -l <"$W/.git/harness-check-runs")" ] && OUT="" ;; *) OUT="NOTE が無い: $OUT" ;; esac
                                          expect "S20: 検査の間に中身が変わったら、記録を残さず、変わったファイルを言う" allow
g config harness.stopRequiresCheck false
hook stop;                                expect "S21: git config の false が checks.sh より優先される" allow

ON='STOP_CHECK=always
check on "a.txt" "a" "! grep -q BROKEN a.txt"'
new_repo narrow "$ON"; start="$(g rev-parse --short=12 HEAD)"
echo BROKEN >"$W/a.txt"; g commit -q -am c
hook stop;                                expect "S24: 勧める検査は、開始時のコミットからの差分にする" block "check --since ${start}"
chk --since auto; hook stop true;         expect "S25: 既定ブランチでコミットした後の --since auto は変更を見ていないので、通ったと数えない" block '範囲が狭く'
chk --since "$start"; hook stop true;     expect "S26: 勧めた範囲で回すと、壊れた変更を見つける" block '落ちている'
echo ok >"$W/a.txt"; g commit -q -am d; chk --since "$start"; hook stop true
                                          expect "S27: 直して勧めた範囲で通れば通す" allow
# main を取り込んだブランチ（決定 0035）。b.txt は main から来る。a.txt は自分で変える
M='STOP_CHECK=always
check on "a.txt" "a" "! grep -q BROKEN a.txt"
check on "b.txt" "b" "! grep -q BROKEN b.txt"'
main_adds() { # <a.txt の中身。空なら変えない> <b.txt の中身>
  g checkout -q main; [ -z "$1" ] || echo "$1" >"$W/a.txt"; echo "$2" >"$W/b.txt"; g add -A; g commit -q -m "main $2"; g checkout -q task
}
new_repo merged "$M"; g checkout -q -b task; hook --baseline
echo mine >"$W/a.txt"; g commit -q -am mine; main_adds "" one; g merge -q --no-edit main
hook stop;                                expect "S36: main を取り込んだ後も、検査の記録が無ければ差し戻す。勧める範囲は取り込んだ main から" block "記録が無い.*check --since $(g rev-parse --short=12 main)"
chk --since auto; hook stop true;         expect "S37: main から来ただけのファイルを見ていない検査も、通ったと数える" allow
echo more >"$W/c.txt"; g add -A; g commit -q -m c; main_adds "" two; g merge -q --no-edit main; main_adds "" three; g merge -q --no-edit main
chk --since auto; hook stop;              expect "S38: 続けて 2 回取り込んでも、来ただけのファイルは数えない" allow
new_repo resolved "$M"; g checkout -q -b task; hook --baseline
echo mine >"$W/c.txt"; g add -A; g commit -q -m mine; main_adds "" one; g merge -q --no-edit main; echo BROKEN >"$W/b.txt"; g commit -q -am b
hook stop;                                expect "S39: main から来たファイルを変えれば、記録を求める" block '記録が無い'
chk --since HEAD~1 --only a; chk --since "$(g rev-parse HEAD)"; hook stop true
                                          expect "S40: 変えたファイルを見ていない検査は、通ったと数えない" block '範囲が狭く'
chk --since auto; hook stop true;         expect "S41: main から来た後に壊したファイルを見つける" block '落ちている'
# 検査が通った後に main を取り込んだだけなら、もう一度は求めない（決定 0038）
new_repo again "$M"; g checkout -q -b task; hook --baseline
main_adds "" zero; g merge -q --no-ff --no-edit main
hook stop;                                expect "S44: 自分では何も変えず main を取り込んだだけなら通す" allow
echo mine >"$W/a.txt"; g commit -q -am mine; chk --since auto; main_adds "" one; g merge -q --no-edit main
hook stop;                                expect "S45: 検査が通った後に main を取り込んだだけなら、もう一度は求めない" allow
echo more >"$W/a.txt"; g commit -q -am more; chk --since auto; main_adds "" two; g merge -q --no-edit main; echo BROKEN >"$W/a.txt"; g commit -q -am b
hook stop;                                expect "S46: 取り込んだ後に自分のファイルを変えれば求める" block '記録が無い'
new_repo conflict "$M"; g checkout -q -b task; hook --baseline
echo mine >"$W/a.txt"; g commit -q -am mine; chk --since auto; main_adds theirs one; g merge -q --no-edit main >/dev/null 2>&1
echo both >"$W/a.txt"; g add -A; g commit -q --no-edit
hook stop;                                expect "S47: 競合を解いて自分のファイルの中身が変われば求める" block '記録が無い'
new_repo narrow "$M"; g checkout -q -b task; hook --baseline
echo mine >"$W/a.txt"; g commit -q -am mine; echo c >"$W/c.txt"; g add -A; g commit -q -m c; chk --since HEAD~1; main_adds "" one; g merge -q --no-edit main
hook stop;                                expect "S48: 取り込む前の検査が自分の変更の一部しか見ていなければ求める" block
new_repo around "$M"; g checkout -q -b task; hook --baseline
echo BROKEN >"$W/a.txt"; g commit -q -am mine; g checkout -q main; g merge -q --no-ff --no-edit task; g checkout -q task
echo c >"$W/c.txt"; g add -A; g commit -q -m c; g merge -q --no-edit main; chk --since auto
hook stop;                                expect "S42: 検査せずに main へ入れた自分の変更は、main から戻しても数える" block '範囲が狭く'
new_repo other "$M"; g checkout -q -b side; echo s >"$W/b.txt"; g add -A; g commit -q -m side; g checkout -q -b task main; hook --baseline
echo mine >"$W/a.txt"; g commit -q -am mine; g merge -q --no-edit side; chk --since "$(g rev-parse side)"
hook stop;                                expect "S43: 既定ブランチに入っていないブランチから来たファイルは数える" block '範囲が狭く'
new_repo cnt; for i in 1 2 3; do echo "$i$i" >"$W/a.txt"; hook stop "$([ $i = 1 ] && echo false || echo true)"; done
echo 44 >"$W/a.txt"; hook stop;           expect "S28: 利用者の新しい指示では 1 回目から数え直す" block '1/3 回目'
for ty in workflow teammate; do
  hook stop false ",\"background_tasks\":[{\"id\":\"1\",\"type\":\"${ty}\",\"status\":\"running\"}]"
                                          expect "S29: ${ty} が動いている間は差し戻さない" allow
done
SID=s2; hook --baseline; hook stop;       expect "S30: 別のセッションは、そのセッションの開始時から見る" allow
SID=s1; hook stop;                        expect "S31: 前のセッションの控えは変わらない" block
SID=s3; hook stop;                        expect "S32: 開始時の控えが無ければ、HEAD からの変更を見る" block
SID=s1; new_repo inner; git -C "$W" worktree add -q "$W/wt-in" -b in
hook stop;                                expect "S33: リポジトリの中に作った worktree は変更に数えない" allow
if [ "$(id -u)" != 0 ]; then
  echo q >"$W/noread"; chmod 000 "$W/noread"
  hook stop;                              expect "S34: 中身を読めなければ、そう伝えて通す" warn '読めず'
  chmod 600 "$W/noread"
fi
if command -v node >/dev/null 2>&1; then
  new_repo frag; rm -rf "$W/.git/harness-stop-gate"
  c="$(node -e 'const f=require(process.argv[1]);console.log(f.hooks.SessionStart.flatMap(e=>e.hooks).map(h=>h.command).find(c=>c.includes("stop-gate.sh")))' "$REPO/harness/adapters/claude/settings.fragment.json")"
  OUT="$(printf '{"session_id":"s1","source":"startup"}' | (cd "$W" && CLAUDE_PROJECT_DIR="$W" bash -c "$c") 2>&1)"
  [ -s "$W/.git/harness-stop-gate/s1" ] || OUT="控えが作られていない"
                                          expect "S35: 配布する SessionStart のコマンドが、開始時の中身を控える" allow
fi

miss=0; for i in 1 2 3 4 5; do new_repo "racy$i"; echo b >"$W/a.txt"; hook stop; case "$OUT" in *block*) ;; *) miss=$((miss + 1)) ;; esac; done
[ "$miss" = 0 ] || OUT="5 回中 ${miss} 回見逃した"
                                          expect "S23: コミットの直後に同じサイズで書き換えても見逃さない" block
new_repo wt; git -C "$W" worktree add -q "$WORK/wt2" -b wt2; echo z >"$W/a.txt"; chk; W="$WORK/wt2"
hook --baseline; echo y >"$W/a.txt"
hook stop;                                expect "S22: linked worktree では、その作業ツリーの中身を見る" block

echo
echo "tests/stop-gate.sh: pass=$passed fail=$failed"
[ "$failed" = 0 ] || { printf '  failed: %s\n' "${failed_names[@]}"; exit 1; }
