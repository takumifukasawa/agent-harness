#!/usr/bin/env bash
# tests/check-runner.sh — harness/scripts/check.sh（検査の実行役）自身のシナリオテスト
#
# 使い方:  bash tests/check-runner.sh
# 終了コード: 全シナリオ pass で 0、1 つでも落ちれば 1。
#
# 使い捨てのリポジトリに .harness/checks.sh を書き、check.sh を直接回す（init は通さない。速さのため）。
set -u

REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
RUNNER="$REPO/harness/scripts/check.sh"
WORK="$(mktemp -d)" || { echo "tests/check-runner.sh: mktemp -d に失敗した"; exit 2; }
trap 'rm -rf "$WORK"' EXIT INT TERM

passed=0; failed=0
failed_names=()
ok()   { passed=$((passed + 1)); echo "PASS  $1"; }
ng()   { failed=$((failed + 1)); failed_names+=("$1"); echo "FAIL  $1"; printf '%s\n' "$OUT" | sed 's/^/      | /'; }

P="$WORK/p"; mkdir -p "$P/.harness" && git init -q "$P"
checks() { printf '%s\n' "$@" >"$P/.harness/checks.sh"; }
run() { OUT="$(cd "$P" && HARNESS_FAST_WARN_SEC="${WARN:-5}" bash "$RUNNER" "$@" 2>&1)"; RC=$?; }

# ---- C1〜C3: --fast で重い fast の検査を言う（決定 0015）----
checks 'check fast "quick" "true"' 'check fast "slow" "sleep 2"' 'check "full only" "sleep 2"'
WARN=1 run --fast
{ [ "$RC" -eq 0 ] && printf '%s' "$OUT" | grep -q 'NOTE: fast の検査が 1 秒を超えた' \
  && printf '%s' "$OUT" | sed -n '/NOTE: fast/,$p' | grep -qE '^ +[0-9]+s  slow$' \
  && ! printf '%s' "$OUT" | sed -n '/NOTE: fast/,$p' | grep -qE '^ +[0-9]+s  quick$'; } \
  && ok "C1: --fast で閾値を超えた fast の検査だけを挙げ、落とさない" || ng "C1"
WARN=1 run
printf '%s' "$OUT" | grep -q 'NOTE: fast の検査' && ng "C2" || ok "C2: フルの検査では言わない"
WARN=5 run --fast
printf '%s' "$OUT" | grep -q 'NOTE: fast の検査' && ng "C3" || ok "C3: 閾値（既定 5 秒）以内なら言わない"

# ---- C4〜C7: --only で表示名に合う検査だけ回す（決定 0015）----
checks 'check fast "lint a" "true"' 'check "unit b" "true"' 'check "unit c" "false"'
run --only 'unit b'
{ [ "$RC" -eq 0 ] && printf '%s' "$OUT" | grep -q 'pass=1 fail=0 skipped=2'; } && ok "C4: --only に合う検査だけ回す" || ng "C4"
run --only 'lint|unit c'
{ [ "$RC" -ne 0 ] && printf '%s' "$OUT" | grep -q 'pass=1 fail=1 skipped=1'; } && ok "C5: --only は拡張正規表現。落ちれば終了コードも落ちる" || ng "C5"
run --fast --only 'unit'
printf '%s' "$OUT" | grep -q 'pass=0 fail=0 skipped=3' && ok "C6: --fast と --only の両方に合うものだけ" || ng "C6"
run --only
{ [ "$RC" -eq 2 ] && printf '%s' "$OUT" | grep -q -- '--only の後ろに'; } && ok "C7: --only の値が無ければ使い方を言って止まる" || ng "C7"

# ---- C8〜C13: 並列（--jobs / CHECK_JOBS / check serial。決定 0015）----
# 後に登録した検査ほど早く終わるようにして、表示が登録順になるかを見る
checks 'check "a" "sleep 2; echo out-a"' 'check "b" "sleep 1; echo out-b; exit 3"' 'check "c" "echo out-c"'
run --jobs 3
names="$(printf '%s\n' "$OUT" | sed -n 's/^── //p' | tr '\n' ' ')"
{ [ "$names" = "a b c " ] && [ "$RC" -eq 1 ] && printf '%s' "$OUT" | grep -q 'pass=2 fail=1' \
  && printf '%s' "$OUT" | sed -n '/^── b$/,/^── c$/p' | grep -q 'out-b' \
  && printf '%s' "$OUT" | sed -n '/^── b$/,/^── c$/p' | grep -q 'FAIL'; } \
  && ok "C8: 並列でも登録順に出し、各検査の出力はその見出しの下に出る。落ちれば終了コードも落ちる" || ng "C8"
# 並列かどうかは秒数ではなく「3 件が同時に走っていたか」で見る。各検査は自分の印を置き、3 つの印が揃うまで待つ
# （最大 30 秒）。直列なら揃わずに落ちる。秒数で見ると、負荷の高い PC ではランナーの起動待ちが乗って揺れた
# （2026-11-26 に C11 が外側 6 秒以上、C9 がランナー自身でも 7 秒で落ちた。どちらも各検査は 2 秒で並列に走っていた）。
barrier_checks() { # <印の置き場>
  local b="$1" n; rm -rf "$b"; mkdir -p "$b"
  for n in x y z; do
    printf 'check "%s" "touch %s/%s; i=0; while [ \\$i -lt 300 ]; do [ -e %s/x ] && [ -e %s/y ] && [ -e %s/z ] && exit 0; sleep 0.1; i=\\$((i+1)); done; echo not-concurrent; exit 1"\n' \
      "$n" "$b" "$n" "$b" "$b" "$b"
  done
}
barrier_checks "$WORK/b9" >"$P/.harness/checks.sh"
run --jobs 3
{ [ "$RC" -eq 0 ] && printf '%s' "$OUT" | grep -q 'pass=3 fail=0'; } && ok "C9: 並列で回る（3 件が同時に走る）" || ng "C9"
# serial: 走っている間に他の検査が走っていないことを、走っている印のファイルで確かめる
L="$WORK/locks"; mkdir -p "$L"
checks "check \"p1\" \"touch $L/p1; sleep 2; rm $L/p1\"" \
       "check serial \"s\" \"ls $L | grep -q . && { echo others-running; exit 1; }; touch $L/s; sleep 1; rm $L/s\"" \
       "check \"p2\" \"sleep 0.3; [ -e $L/s ] && { echo serial-still-running; exit 1; }; true\""
run --jobs 4
{ [ "$RC" -eq 0 ] && printf '%s' "$OUT" | grep -q 'pass=3 fail=0'; } && ok "C10: check serial は他と同時に走らない" || ng "C10"
{ printf 'CHECK_JOBS=3\n'; barrier_checks "$WORK/b11"; } >"$P/.harness/checks.sh"
run
{ [ "$RC" -eq 0 ] && printf '%s' "$OUT" | grep -q 'pass=3 fail=0'; } && ok "C11: checks.sh の CHECK_JOBS で並列になる（3 件が同時に走る）" || ng "C11"
# 直列の確認は下限（負荷で遅くなる側には揺れない）
printf 'CHECK_JOBS=3\n' >"$P/.harness/checks.sh"
printf '%s\n' 'check "x" "sleep 2"' 'check "y" "sleep 2"' 'check "z" "sleep 2"' >>"$P/.harness/checks.sh"
s0=$SECONDS; run --jobs 1; el=$((SECONDS - s0))
{ [ "$RC" -eq 0 ] && [ "$el" -ge 6 ]; } && ok "C12: --jobs 1 は CHECK_JOBS より優先して直列（実測 ${el}s）" || ng "C12"
checks 'check fast "f1" "true"' 'check "n1" "true"' 'check fast "f2" "false"'
run --fast --jobs 2
{ [ "$RC" -eq 1 ] && printf '%s' "$OUT" | grep -q 'pass=1 fail=1 skipped=1'; } && ok "C13: 並列でも --fast の絞り込みと集計は同じ" || ng "C13"

# ---- C14〜C17: 同じ作業ツリーでの二重起動の防止（決定 0015）----
checks 'check fast "f" "true"' 'check "slow" "sleep 3"'
( cd "$P" && bash "$RUNNER" >"$WORK/first.log" 2>&1 ) &
first=$!
sleep 1
s0=$SECONDS; run; el=$((SECONDS - s0)); wait "$first"; frc=$?
{ [ "$RC" -eq 0 ] && [ "$frc" -eq 0 ] && printf '%s' "$OUT" | grep -q '別の harness check' && [ "$el" -ge 4 ]; } \
  && ok "C14: 先の check が走っている間、後の check は待ってから回る（実測 ${el}s）" || ng "C14"
( cd "$P" && bash "$RUNNER" >"$WORK/first.log" 2>&1 ) &
first=$!
sleep 1
run --fast; wait "$first"
{ [ "$RC" -eq 0 ] && ! printf '%s' "$OUT" | grep -q '別の harness check'; } && ok "C15: --fast は待たない（pre-commit を重い check の後ろで止めない）" || ng "C15"
LK="$(cd "$P" && git rev-parse --absolute-git-dir)/harness-check.lock"
mkdir -p "$LK" && echo 999999 >"$LK/pid"
checks 'check "q" "true"'
run
{ [ "$RC" -eq 0 ] && ! printf '%s' "$OUT" | grep -q '別の harness check'; } && ok "C16: 持ち主のプロセスが無いロックは引き継ぐ" || ng "C16"
[ ! -e "$LK" ] && ok "C17: 終わればロックを外す" || { OUT="lock remains: $LK"; ng "C17"; }
# C55（2.7.1）: linked worktree でもロックが取れて終わる。git はそこで絶対パスを返し、Windows ではそれが D:/… の形。
# 修正前は相対とみなして ROOT を前に付け、mkdir が必ず失敗して「別の check が走っている」と永久に待った（Windows 実機）
g() { git -c user.email=t@t -c user.name=t "$@"; }
g -C "$P" add -A >/dev/null 2>&1; g -C "$P" commit -q --allow-empty -m c55 >/dev/null 2>&1
WT="$WORK/c55-wt"; git -C "$P" worktree add -q --detach "$WT" HEAD 2>/dev/null
mkdir -p "$WT/.harness" && checks 'check "q" "true"' && cp "$P/.harness/checks.sh" "$WT/.harness/checks.sh"
( cd "$WT" && bash "$RUNNER" >"$WORK/c55.log" 2>&1 ) & c55=$!
i=0; while kill -0 "$c55" 2>/dev/null && [ "$i" -lt 30 ]; do sleep 1; i=$((i + 1)); done
if kill -0 "$c55" 2>/dev/null; then kill "$c55" 2>/dev/null; wait "$c55" 2>/dev/null; RC=124; else wait "$c55"; RC=$?; fi
OUT="$(cat "$WORK/c55.log")"
{ [ "$RC" -eq 0 ] && ! printf '%s' "$OUT" | grep -q '別の harness check'; } \
  && ok "C55: linked worktree でもロックを取って回り終わる（Windows の D:/… の絶対パス）" || ng "C55"
git -C "$P" worktree remove --force "$WT" 2>/dev/null

# ---- C18〜C25: 既定は差分に関係する検査だけ / --full と記録（1.8.0。決定 0015）----
g() { git -c user.email=t@t -c user.name=t "$@"; }
git init -q --bare "$WORK/o.git"; g clone -q "$WORK/o.git" "$WORK/r" 2>/dev/null
R="$WORK/r"; mkdir -p "$R/.harness" "$R/src" "$R/docs"
printf '%s\n' 'check "always" "true"' 'check on "src/" "src tests" "true"' 'check on "*.md" "md lint" "true"' \
  'check on "lib" "lib tests" "true"' >"$R/.harness/checks.sh"
echo a >"$R/src/a.sh"; echo r >"$R/README.md"; g -C "$R" add -A && g -C "$R" commit -q -m base && g -C "$R" push -q origin HEAD 2>/dev/null
runr() { OUT="$(cd "$R" && bash "$RUNNER" "$@" 2>&1)"; RC=$?; }
runr
{ [ "$RC" -eq 0 ] && printf '%s' "$OUT" | grep -q 'pass=1 fail=0 skipped=3' && printf '%s' "$OUT" | grep -q '飛ばした検査 3 件'; } \
  && ok "C18: 差分が無ければ on の無い検査だけ回し、飛ばした件数を言う" || ng "C18"
echo b >>"$R/src/a.sh"
runr
{ printf '%s' "$OUT" | grep -q '^── src tests' && ! printf '%s' "$OUT" | grep -q '^── md lint'; } \
  && ok "C19: コミットしていない変更が on のパス（末尾 /）に当たる検査を回す" || ng "C19"
g -C "$R" commit -q -am src && echo n >"$R/docs/new.md"
runr
{ printf '%s' "$OUT" | grep -q '^── src tests' && printf '%s' "$OUT" | grep -q '^── md lint'; } \
  && ok "C20: push していないコミットと、追跡していない新しいファイル（グロブ *.md）も差分に入る" || ng "C20"
rm "$R/docs/new.md"; mkdir -p "$R/lib/x"; echo l >"$R/lib/x/y.sh"
runr
printf '%s' "$OUT" | grep -q '^── lib tests' && ok "C21: 末尾 / の無いディレクトリ名も、その下のファイルに当たる" || ng "C21"
rm -rf "$R/lib"; echo '# changed' >>"$R/.harness/checks.sh"
runr
{ printf '%s' "$OUT" | grep -q 'pass=4 fail=0 skipped=0' && ! printf '%s' "$OUT" | grep -q '差分に関係する'; } \
  && ok "C22: .harness/checks.sh 自体が変われば全部回す" || ng "C22"
GDR="$(cd "$R" && git rev-parse --absolute-git-dir)"
grep -q . "$GDR/harness-check-passed" 2>/dev/null && ok "C22b: 差分モードでも結果として全部回って通れば、通った記録を残す" || { OUT="記録が無い"; ng "C22b"; }
rm -f "$GDR/harness-check-passed"
echo u >"$R/untracked.txt"
runr --full
{ printf '%s' "$OUT" | grep -q 'pass=4' && printf '%s' "$OUT" | grep -q '追跡していない新しいファイル.*残さない' && [ ! -s "$GDR/harness-check-passed" ]; } \
  && ok "C23: --full でも追跡していない新しいファイルがあれば、通った記録を残さない" || ng "C23"
rm "$R/untracked.txt"
runr --full
g -C "$R" commit -q -am checks
{ printf '%s' "$OUT" | grep -q 'フルの検査が通ったことを記録した' && grep -q "^$(g -C "$R" rev-parse 'HEAD^{tree}')	" "$GDR/harness-check-passed"; } \
  && ok "C24: コミット前に --full が全部通れば、検査した中身を記録し、そのままコミットした先端の中身と一致する" || ng "C24"
runr --only 'md lint'
{ printf '%s' "$OUT" | grep -q 'pass=1 fail=0 skipped=3' && ! printf '%s' "$OUT" | grep -q '差分に関係する'; } \
  && ok "C25: --only は差分に関係なく、名前で選んだ検査を回す（記録はしない）" || ng "C25"

# ---- C26〜C33: --since（タスク単位の軽い検査）と related（1.11.0。決定 0015 の追補）----
S="$WORK/s"; mkdir -p "$S/.harness" "$S/src" "$S/docs" && git init -q "$S"
printf '%s\n' 'check "always" "true"' \
  'check on "src/" related "bash rel.sh" "unit" "bash full.sh"' \
  'check on "docs/" "docs lint" "true"' >"$S/.harness/checks.sh"
printf '%s\n' 'printf "%s\n" "$@" >rel.out' >"$S/rel.sh"
printf '%s\n' 'echo full >full.out' >"$S/full.sh"
printf '%s\n' 'rel.out' 'full.out' >"$S/.gitignore"
echo a >"$S/src/a.ts"; echo b >"$S/src/b.ts"; echo x >"$S/docs/x.md"
g -C "$S" add -A && g -C "$S" commit -q -m base
START="$(g -C "$S" rev-parse HEAD)"
runs() { rm -f "$S/rel.out" "$S/full.out"; OUT="$(cd "$S" && bash "$RUNNER" "$@" 2>&1)"; RC=$?; }
runs --since "$START"
{ [ "$RC" -eq 0 ] && printf '%s' "$OUT" | grep -q 'pass=1 fail=0 skipped=2' && printf '%s' "$OUT" | grep -q "${START} からの差分"; } \
  && ok "C26: --since で差分が無ければ on の検査は飛ばす（remote が無くても使える）" || ng "C26"
echo a2 >>"$S/src/a.ts"; g -C "$S" commit -q -am a; echo n >"$S/src/n m.ts"
runs --since "$START"
{ [ "$RC" -eq 0 ] && printf '%s' "$OUT" | grep -q '^── unit (related: 2 files)' && [ ! -f "$S/full.out" ] \
  && [ "$(sort "$S/rel.out" | tr '\n' '|')" = "src/a.ts|src/n m.ts|" ] && ! printf '%s' "$OUT" | grep -q '^── docs lint'; } \
  && ok "C27: related の検査は、起点からのコミット・未追跡を含む変わったファイルだけを渡して回す（空白入りの名前も 1 引数）" || ng "C27"
GDS="$(cd "$S" && git rev-parse --absolute-git-dir)"
[ ! -s "$GDS/harness-check-passed" ] && ok "C28: --since はフルの検査の記録を残さない" || { OUT="記録が残った"; ng "C28"; }
rm "$S/src/n m.ts"; g -C "$S" rm -q src/b.ts
runs --since "$START"
{ [ "$RC" -eq 0 ] && [ -f "$S/full.out" ] && [ ! -f "$S/rel.out" ] && printf '%s' "$OUT" | grep -q '消したファイルがある'; } \
  && ok "C29: 消したファイルがあれば related ではなく本来のコマンドを回す" || ng "C29"
g -C "$S" commit -q -m rm-b
runs --since no-such-ref
[ "$RC" -eq 2 ] && printf '%s' "$OUT" | grep -q 'コミットとして解決できない' && ok "C30: 解決できない ref は exit 2 で止まる" || ng "C30"
runs --since "$START" --full
[ "$RC" -eq 2 ] && ok "C31: --since と --full は一緒に使えない" || ng "C31"
runs --full
{ [ "$RC" -eq 0 ] && [ -f "$S/full.out" ] && [ ! -f "$S/rel.out" ] && printf '%s' "$OUT" | grep -q '^── unit$'; } \
  && ok "C32: --since の無いときは related を使わず本来のコマンドを回す" || ng "C32"
NOW="$(g -C "$S" rev-parse HEAD)"; echo y >"$S/docs/y.md"
runs --since "$NOW"
{ printf '%s' "$OUT" | grep -q '^── docs lint' && ! printf '%s' "$OUT" | grep -q '^── unit'; } \
  && ok "C33: 起点より前の変更は差分に入らない（run 全体ではなくタスクの分だけを見る）" || ng "C33"

# ---- C33b〜C33e: related-on-delete（2.30.0。決定 0033）----
D="$WORK/d"; mkdir -p "$D/.harness" "$D/src" && git init -q "$D"
printf '%s\n' 'check on "src/" related "bash rel.sh" related-on-delete "e2e" "bash full.sh"' \
  'check fast on "src/" related "bash rel2.sh" "unit" "bash full2.sh"' >"$D/.harness/checks.sh"
printf '%s\n' 'printf "%s\n" "$#" "$@" "gone=$HARNESS_CHECK_DELETED_FILES" >rel.out' >"$D/rel.sh"
echo 'echo full >full.out' >"$D/full.sh"; echo 'echo rel >rel2.out' >"$D/rel2.sh"; echo 'echo full >full2.out' >"$D/full2.sh"
echo '*.out' >"$D/.gitignore"; echo a >"$D/src/a.ts"; echo b >"$D/src/b.ts"
g -C "$D" add -A && g -C "$D" commit -q -m base; DSTART="$(g -C "$D" rev-parse HEAD)"
rund() { rm -f "$D"/*.out; OUT="$(cd "$D" && HARNESS_CHECK_DELETED_FILES=outside bash "$RUNNER" "$@" 2>&1)"; RC=$?; }
g -C "$D" rm -q src/b.ts; echo a2 >>"$D/src/a.ts"
rund --since "$DSTART"
{ [ "$RC" -eq 0 ] && [ ! -f "$D/full.out" ] && [ "$(tr '\n' '|' <"$D/rel.out")" = "1|src/a.ts|gone=src/b.ts|" ] \
  && [ -f "$D/full2.out" ] && [ ! -f "$D/rel2.out" ]; } \
  && ok "C33b: related-on-delete の検査は、消したファイルがあっても related を回す（付けていない検査は本来のコマンド）" || ng "C33b"
g -C "$D" checkout -q -- src/a.ts
rund --since "$DSTART"
{ [ "$RC" -eq 0 ] && [ ! -f "$D/full.out" ] && [ "$(tr '\n' '|' <"$D/rel.out")" = "0|gone=src/b.ts|" ]; } \
  && ok "C33c: 消しただけの差分でも related-on-delete の検査を飛ばさない" || ng "C33c"
rund --full
{ [ "$RC" -eq 0 ] && [ -f "$D/full.out" ] && [ ! -f "$D/rel.out" ]; } \
  && ok "C33d: --full では related-on-delete の検査も本来のコマンドを回す" || ng "C33d"
g -C "$D" commit -q -m rm-b; echo a3 >>"$D/src/a.ts"
rund --since "$(g -C "$D" rev-parse HEAD)"
[ "$(tr '\n' '|' <"$D/rel.out")" = "1|src/a.ts|gone=|" ] \
  && ok "C33e: 消したファイルが無ければ HARNESS_CHECK_DELETED_FILES は空（外の値を引き継がない）" || ng "C33e"

# ---- C33f〜C33h: 消したファイルが on のパスの外だけなら related のまま（2.33.0。決定 0033 の追補）----
O="$WORK/o"; mkdir -p "$O/.harness" "$O/src" "$O/docs" && git init -q "$O"
printf '%s\n' 'check fast on "src/" related "bash rel.sh" "unit" "bash full.sh"' \
  'check fast related "bash rel2.sh" "fmt" "bash full2.sh"' >"$O/.harness/checks.sh"
echo 'echo rel >rel.out' >"$O/rel.sh"; echo 'echo full >full.out' >"$O/full.sh"
echo 'echo rel >rel2.out' >"$O/rel2.sh"; echo 'echo full >full2.out' >"$O/full2.sh"
echo '*.out' >"$O/.gitignore"; echo a >"$O/src/a.ts"; echo b >"$O/src/b.ts"; echo x >"$O/docs/x.md"
g -C "$O" add -A && g -C "$O" commit -q -m base; OSTART="$(g -C "$O" rev-parse HEAD)"
runo() { rm -f "$O"/*.out; OUT="$(cd "$O" && bash "$RUNNER" "$@" 2>&1)"; RC=$?; }
g -C "$O" rm -q docs/x.md; echo a2 >>"$O/src/a.ts"; g -C "$O" add src/a.ts
runo --since "$OSTART"
{ [ "$RC" -eq 0 ] && [ -f "$O/rel.out" ] && [ ! -f "$O/full.out" ] && [ -f "$O/full2.out" ] && [ ! -f "$O/rel2.out" ]; } \
  && ok "C33f: 消したファイルが on のパスの外だけなら related のまま回す（on の無い検査は本来のコマンド）" || ng "C33f"
runo --fast
{ [ "$RC" -eq 0 ] && [ -f "$O/rel.out" ] && [ ! -f "$O/full.out" ] && [ -f "$O/full2.out" ]; } \
  && ok "C33g: --fast でも同じ" || ng "C33g"
g -C "$O" rm -q src/b.ts
runo --since "$OSTART"
{ [ "$RC" -eq 0 ] && [ -f "$O/full.out" ] && [ ! -f "$O/rel.out" ]; } \
  && ok "C33h: on のパスの中でも消していれば、本来のコマンドを回す" || ng "C33h"

# ---- C34〜C37: --fast（pre-commit）と related（1.12.0。GitHub issue #3）----
F="$WORK/f"; mkdir -p "$F/.harness" "$F/src" && git init -q "$F"
printf '%s\n' 'check fast related "bash rel.sh" "fmt" "bash full.sh"' \
  'check fast "quick" "true"' \
  'check "slow" "true"' >"$F/.harness/checks.sh"
printf '%s\n' 'printf "%s\n" "$@" >rel.out' >"$F/rel.sh"
printf '%s\n' 'echo full >full.out' >"$F/full.sh"
printf '%s\n' 'rel.out' 'full.out' >"$F/.gitignore"
echo a >"$F/src/a.ts"; echo b >"$F/src/b.ts"
g -C "$F" add -A && g -C "$F" commit -q -m base
runf() { rm -f "$F/rel.out" "$F/full.out"; OUT="$(cd "$F" && bash "$RUNNER" "$@" 2>&1)"; RC=$?; }
echo a2 >>"$F/src/a.ts"; echo n >"$F/src/n m.ts"; g -C "$F" add src/a.ts "src/n m.ts"; echo b2 >>"$F/src/b.ts"
runf --fast
{ [ "$RC" -eq 0 ] && printf '%s' "$OUT" | grep -q '^── fmt (related: 2 files)' && [ ! -f "$F/full.out" ] \
  && [ "$(sort "$F/rel.out" | tr '\n' '|')" = "src/a.ts|src/n m.ts|" ] && ! printf '%s' "$OUT" | grep -q '^── slow'; } \
  && ok "C34: --fast の related の検査には、ステージしたファイルだけを渡す（ステージしていない変更は渡さない）" || ng "C34"
g -C "$F" commit -q -m a
runf --fast
{ [ "$RC" -eq 0 ] && [ ! -f "$F/full.out" ] && [ ! -f "$F/rel.out" ] && printf '%s' "$OUT" | grep -q '^── quick'; } \
  && ok "C35: ステージしたファイルが無ければ、--fast の related の検査は飛ばす（ほかの fast の検査は回す）" || ng "C35"
g -C "$F" rm -q -f src/b.ts
runf --fast
{ [ "$RC" -eq 0 ] && [ -f "$F/full.out" ] && [ ! -f "$F/rel.out" ] && printf '%s' "$OUT" | grep -q 'ステージした削除がある'; } \
  && ok "C36: ステージした削除があれば、--fast でも related ではなく本来のコマンドを回す" || ng "C36"
g -C "$F" commit -q -m rm-b >/dev/null
runf
{ [ "$RC" -eq 0 ] && [ -f "$F/full.out" ] && [ ! -f "$F/rel.out" ] && printf '%s' "$OUT" | grep -q '^── fmt$'; } \
  && ok "C37: --fast でも --since でもなければ、related を書いた fast の検査は本来のコマンドを回す" || ng "C37"

# ---- C38〜C46: --since auto（2.1.0。起点を記録していないセッションの実装後の検査）----
A="$WORK/a"; mkdir -p "$A/.harness" "$A/src" && git init -q -b main "$A"
printf '%s\n' 'check "always" "true"' 'check on "src/" related "bash rel.sh" "unit" "bash full.sh"' >"$A/.harness/checks.sh"
printf '%s\n' 'printf "%s\n" "$@" >rel.out' >"$A/rel.sh"
printf '%s\n' 'echo full >full.out' >"$A/full.sh"
printf '%s\n' 'rel.out' 'full.out' >"$A/.gitignore"
runa() { rm -f "$A/rel.out" "$A/full.out"; OUT="$(cd "$A" && bash "$RUNNER" "$@" 2>&1)"; RC=$?; }
runa --since auto
[ "$RC" -eq 2 ] && printf '%s' "$OUT" | grep -q 'コミットのある git の作業ツリー' && ok "C38: コミットが無ければ --since auto は exit 2 で止まる" || ng "C38"
echo a >"$A/src/a.ts"; echo b >"$A/src/b.ts"
g -C "$A" add -A && g -C "$A" commit -q -m base
echo old >>"$A/src/b.ts"; g -C "$A" commit -q -am "earlier work on main"
FORK="$(g -C "$A" rev-parse HEAD)"
g -C "$A" switch -q -c task
echo a2 >>"$A/src/a.ts"; g -C "$A" commit -q -am task; echo n >"$A/src/n.ts"
runa --since auto
{ [ "$RC" -eq 0 ] && [ "$(sort "$A/rel.out" | tr '\n' '|')" = "src/a.ts|src/n.ts|" ] \
  && printf '%s' "$OUT" | grep -q "${FORK}（--since auto: main から分かれた点）"; } \
  && ok "C39: 既定ブランチ以外では、既定ブランチから分かれた点からの変更（コミット・未追跡）だけを渡す" || ng "C39"
g -C "$A" switch -q --detach
runa --since auto
{ [ "$RC" -eq 0 ] && [ "$(sort "$A/rel.out" | tr '\n' '|')" = "src/a.ts|src/n.ts|" ]; } \
  && ok "C40: 切り離した HEAD でも既定ブランチから分かれた点を起点にする" || ng "C40"
rm "$A/src/n.ts"; g -C "$A" switch -q main
runa --since auto
{ [ "$RC" -eq 0 ] && [ ! -f "$A/rel.out" ] && [ ! -f "$A/full.out" ] && printf '%s' "$OUT" | grep -q 'HEAD。コミットしていない変更だけ'; } \
  && ok "C41: 上流の無い既定ブランチの上では HEAD が起点（それまでのコミットは差分に入らない）" || ng "C41"
echo b3 >>"$A/src/b.ts"
runa --since auto
{ [ "$RC" -eq 0 ] && [ "$(cat "$A/rel.out")" = "src/b.ts" ]; } \
  && ok "C42: 既定ブランチの上でもコミットしていない変更は渡す" || ng "C42"
g -C "$A" checkout -q -- src/b.ts; g -C "$A" branch -q -m main trunk; g -C "$A" switch -q task
runa --since auto
{ [ "$RC" -eq 2 ] && [ ! -f "$A/rel.out" ] && printf '%s' "$OUT" | grep -q 'HARNESS_BASE_BRANCH=<既定ブランチ>'; } \
  && ok "C43: 既定ブランチが分からなければ、既定ブランチの外では HEAD に倒さず exit 2（タスクのコミットを黙って外さない）" || ng "C43"
rm -f "$A/rel.out"; OUT="$(cd "$A" && HARNESS_BASE_BRANCH=trunk bash "$RUNNER" --since auto 2>&1)"; RC=$?
{ [ "$RC" -eq 0 ] && [ "$(cat "$A/rel.out" 2>/dev/null)" = "src/a.ts" ] && printf '%s' "$OUT" | grep -q 'trunk から分かれた点'; } \
  && ok "C44: 既定ブランチが main / master でなければ HARNESS_BASE_BRANCH で指定する" || ng "C44"
rm -f "$A/rel.out"; OUT="$(cd "$A" && HARNESS_BASE_BRANCH=develop bash "$RUNNER" --since auto 2>&1)"; RC=$?
{ [ "$RC" -eq 2 ] && [ ! -f "$A/rel.out" ] && printf '%s' "$OUT" | grep -q '既定ブランチ（develop）が見つからない'; } \
  && ok "C45: HARNESS_BASE_BRANCH のブランチがローカルにも origin にも無ければ exit 2" || ng "C45"
# C46: ローカルの既定ブランチが古く、タスクは origin/<既定> から切った（worktree を作るアプリでよくある形）。
g -C "$A" switch -q trunk; g -C "$A" switch -q -c others; echo m >"$A/src/m.ts"; g -C "$A" add -A; g -C "$A" commit -q -m "others' work"
g -C "$A" update-ref refs/remotes/origin/trunk HEAD; g -C "$A" switch -q -c task2 origin/trunk; g -C "$A" branch -q -D others
echo t >"$A/src/t.ts"; g -C "$A" add -A; g -C "$A" commit -q -m task2
rm -f "$A/rel.out"; OUT="$(cd "$A" && HARNESS_BASE_BRANCH=trunk bash "$RUNNER" --since auto 2>&1)"; RC=$?
{ [ "$RC" -eq 0 ] && [ "$(cat "$A/rel.out" 2>/dev/null)" = "src/t.ts" ]; } \
  && ok "C46: ローカルと origin の既定ブランチのうち、分かれた点の新しい方を起点にする（古いローカルの分だけ範囲を広げない）" || ng "C46"

# ---- C47〜C50: 入っている版が manifest の固定と違えば言う（2.2.0。issue #8）----
V="$WORK/v"; mkdir -p "$V/.harness" && git init -q "$V"
printf '%s\n' 'check "ok" "true"' >"$V/.harness/checks.sh"
printf '%s\n' '{' '  "harness_version": "2.2.0",' '  "source_commit": "1111111111111111111111111111111111111111",' '  "files": []' '}' >"$V/.harness/manifest.json"
runv() { OUT="$(cd "$V" && bash "$RUNNER" "$@" 2>&1)"; RC=$?; }
echo 1111111111111111111111111111111111111111 >"$V/.harness/installed"
runv
{ [ "$RC" -eq 0 ] && ! printf '%s' "$OUT" | grep -q 'manifest の固定'; } \
  && ok "C47: 入っている版が manifest の固定と同じなら何も言わない" || ng "C47"
echo 0000000000000000000000000000000000000000 >"$V/.harness/installed"
runv
{ [ "$RC" -eq 0 ] && [ "$(printf '%s' "$OUT" | grep -c '（0000000000000000000000000000000000000000）が manifest の固定（1111111111111111111111111111111111111111）と違う')" -eq 2 ] \
  && printf '%s\n' "$OUT" | head -1 | grep -q '直し方: bash .harness/bin/harness install' \
  && printf '%s\n' "$OUT" | tail -1 | grep -q '直し方: bash .harness/bin/harness install'; } \
  && ok "C48: 版が違えば冒頭と最後に 1 行ずつ直し方を出し、検査の結果は変えない" || ng "C48"
rm "$V/.harness/installed"
runv
{ [ "$RC" -eq 0 ] && printf '%s' "$OUT" | grep -q '入っている版（不明）が manifest の固定' && ! printf '%s' "$OUT" | grep -q 'No such file'; } \
  && ok "C49: .harness/installed が無ければ版は不明として言う（読めないエラーは出さない）" || ng "C49"
runv --since nosuchref
{ [ "$RC" -eq 2 ] && printf '%s' "$OUT" | grep -q 'ref（nosuchref）がコミットとして解決できない' \
  && printf '%s' "$OUT" | grep -q '  harness: この作業ツリーに入っている版'; } \
  && ok "C50: --since の ref が解決できないエラーにも版のずれを添える（古い版が知らない引数を ref と読んだときの手がかり）" || ng "C50"

# ---- C51〜C52: --since auto の範囲を長い検査の前に言う（2.3.0）----
# A のブランチ task2 は trunk から分かれた後のコミットが 1 件。
rm -f "$A/rel.out"; OUT="$(cd "$A" && HARNESS_BASE_BRANCH=trunk bash "$RUNNER" --since auto 2>&1)"; RC=$?
{ [ "$RC" -eq 0 ] && printf '%s' "$OUT" | grep -q 'harness check: --since auto の範囲は .*（trunk から分かれた点）から。コミット 1 件' \
  && ! printf '%s' "$OUT" | grep -q '前のタスクのコミット' \
  && [ "$(printf '%s\n' "$OUT" | grep -n -- '--since auto の範囲' | cut -d: -f1)" -lt "$(printf '%s\n' "$OUT" | grep -n '^── ' | head -1 | cut -d: -f1)" ]; } \
  && ok "C51: --since auto は検査の前に範囲（起点・コミット数・ファイル数）を言う" || ng "C51"
echo t2 >>"$A/src/t.ts"; g -C "$A" commit -q -am "task2 again"
rm -f "$A/rel.out"; OUT="$(cd "$A" && HARNESS_BASE_BRANCH=trunk bash "$RUNNER" --since auto 2>&1)"; RC=$?
{ [ "$RC" -eq 0 ] && printf '%s' "$OUT" | grep -q 'コミット 2 件' \
  && printf '%s\n' "$OUT" | grep -qE '^    [0-9a-f]{7,} task2 again$' && printf '%s\n' "$OUT" | grep -qE '^    [0-9a-f]{7,} task2$' \
  && printf '%s' "$OUT" | grep -q -- '今のタスクの直前のコミットを --since <ref> で渡す'; } \
  && ok "C52: 範囲にコミットが 2 件以上あれば、件名を並べ、今のタスクだけを見る --since <ref> を勧める" || ng "C52"

# ---- C53〜C54: 既定ブランチの上流が共通の履歴を持たない（2.3.1。issue #11）----
U="$WORK/u"; mkdir -p "$U/.harness" "$U/src" && git init -q -b main "$U"
printf '%s\n' 'check on "src/" related "bash rel.sh" "unit" "bash full.sh"' >"$U/.harness/checks.sh"
printf '%s\n' 'printf "%s\n" "$@" >rel.out' >"$U/rel.sh"; printf '%s\n' 'echo full >full.out' >"$U/full.sh"
printf '%s\n' 'rel.out' 'full.out' >"$U/.gitignore"
echo a >"$U/src/a.ts"; g -C "$U" add -A && g -C "$U" commit -q -m base
g -C "$U" switch -q --orphan other; g -C "$U" rm -rq --cached . ; g -C "$U" commit -q --allow-empty -m "unrelated root"
g -C "$U" remote add origin "$WORK/nowhere.git"; g -C "$U" update-ref refs/remotes/origin/main HEAD; g -C "$U" switch -q -f main; g -C "$U" branch -q -D other
g -C "$U" config branch.main.remote origin; g -C "$U" config branch.main.merge refs/heads/main
echo b >>"$U/src/a.ts"
rm -f "$U/rel.out"; OUT="$(cd "$U" && bash "$RUNNER" --since auto 2>&1)"; RC=$?
{ [ "$RC" -eq 0 ] && [ "$(cat "$U/rel.out" 2>/dev/null)" = "src/a.ts" ] && printf '%s' "$OUT" | grep -q 'HEAD（上流と共通の履歴が無い）'; } \
  && ok "C53: 既定ブランチの上流と共通の履歴が無ければ、止めずに HEAD を起点にしてコミットしていない変更を渡す" || ng "C53"
g -C "$U" switch -q -c task; g -C "$U" branch -q -D main; g -C "$U" update-ref -d refs/heads/main 2>/dev/null
rm -f "$U/rel.out"; OUT="$(cd "$U" && HARNESS_BASE_BRANCH=main bash "$RUNNER" --since auto 2>&1)"; RC=$?
{ [ "$RC" -eq 2 ] && [ ! -f "$U/rel.out" ] && printf '%s' "$OUT" | grep -q '共通の履歴が無い'; } \
  && ok "C54: 既定ブランチの外で既定ブランチと共通の履歴が無ければ、今までどおり exit 2（タスクのコミットを黙って外さない）" || ng "C54"

# ---- C55〜C58: 通った検査の出力は出さず、落ちた検査の出力だけを出す（2.8.0。トークンを食うだけなので）----
checks 'check "ok" "echo out-ok"' 'check "ng" "echo out-ng; exit 1"'
run
{ [ "$RC" -eq 1 ] && ! printf '%s' "$OUT" | grep -q 'out-ok' && printf '%s' "$OUT" | grep -q 'out-ng' \
  && printf '%s' "$OUT" | grep -q '^── ok$'; } && ok "C55: 直列では通った検査の出力を出さず（見出しと PASS は出す）、落ちた検査の出力は出す" || ng "C55"
run --jobs 2
{ [ "$RC" -eq 1 ] && ! printf '%s' "$OUT" | grep -q 'out-ok' && printf '%s' "$OUT" | grep -q 'out-ng'; } \
  && ok "C56: 並列でも同じ" || ng "C56"
run --verbose
{ printf '%s' "$OUT" | grep -q 'out-ok' && printf '%s' "$OUT" | grep -q 'out-ng'; } && ok "C57: --verbose なら通った検査の出力も出す" || ng "C57"
OUT="$(cd "$P" && HARNESS_CHECK_VERBOSE=1 bash "$RUNNER" --jobs 2 2>&1)"; RC=$?
printf '%s' "$OUT" | grep -q 'out-ok' && ok "C58: HARNESS_CHECK_VERBOSE=1 でも（並列でも）出す" || ng "C58"

# ---- C59〜C60: 通った検査でも行頭が WARN の行は出す（2.8.1。doctor の WARN を隠さない）----
checks 'check "ok" "echo out-ok; echo \"WARN  something\"; echo \"  WARN: x\"; echo \"NOWARN\""'
run
{ [ "$RC" -eq 0 ] && printf '%s' "$OUT" | grep -q '^WARN  something' && printf '%s' "$OUT" | grep -q '^  WARN: x' \
  && ! printf '%s' "$OUT" | grep -q 'out-ok' && ! printf '%s' "$OUT" | grep -q 'NOWARN'; } \
  && ok "C59: 直列では通った検査の WARN の行だけを出す" || ng "C59"
run --jobs 2
{ printf '%s' "$OUT" | grep -q '^WARN  something' && ! printf '%s' "$OUT" | grep -q 'out-ok'; } && ok "C60: 並列でも同じ" || ng "C60"

# ---- C61〜C70: --log / --retry / --task（2.11.0。決定 0024。実装役の context を膨らませない）----
P2="$WORK/p2"; mkdir -p "$P2/.harness" "$P2/docs" && git init -q "$P2"
g2() { git -C "$P2" -c user.email=t@example.com -c user.name=t "$@"; }
echo a >"$P2/a.txt"; g2 add -A; g2 commit -q -m base
BASE2="$(git -C "$P2" rev-parse HEAD)"
echo b >>"$P2/a.txt"; g2 commit -q -am task
F="$WORK/flaky"; rm -f "$F"
printf '%s\n' \
  'check "ok" "echo out-ok"' \
  'check "always ng" "echo out-ng-long; exit 1"' \
  "check \"flaky\" \"[ -e $F ] && exit 0; touch $F; echo out-flaky; exit 1\"" \
  'check "debt" "echo out-debt; exit 1"' \
  'check "paid" "exit 1"' >"$P2/.harness/checks.sh"
cat >"$P2/docs/tech-debt.md" <<'EOF_TD'
| 1 | 既知の失敗: `debt` が環境で落ちる | x | 2026-12-19 | 未着手 |
| 2 | 既知の失敗: `paid` | x | 2026-12-19 | 返済済 (abc) |
| 3 | `always ng` の速さ | x | 2026-12-19 | 未着手 |
EOF_TD
run2() { OUT="$(cd "$P2" && bash "$RUNNER" "$@" 2>&1)"; RC=$?; }
run2 --task T03 --since "$BASE2"
LOG2="$P2/.harness/state/reports/T03-check.log"
lines="$(printf '%s\n' "$OUT" | wc -l | tr -d ' ')"
{ [ "$lines" -le 5 ] && [ -f "$LOG2" ] && printf '%s' "$OUT" | grep -q '^harness check: pass=1 fail=4 ' \
  && printf '%s' "$OUT" | grep -q 'task=T03' && printf '%s' "$OUT" | grep -q '^ログ: .harness/state/reports/T03-check.log' \
  && ! printf '%s' "$OUT" | grep -q 'out-ng-long' && grep -q 'out-ng-long' "$LOG2"; } \
  && ok "C61: --task は出力をログに書き、標準出力は 5 行以内の要約だけ" || ng "C61"
{ printf '%s' "$OUT" | grep -q 'このタスクのせい=\[always ng, paid\]' && printf '%s' "$OUT" | grep -q '単独で回し直して通った=\[flaky\]' \
  && printf '%s' "$OUT" | grep -q '既知の失敗=\[debt\]'; } \
  && ok "C62: 落ちた検査を分類する（tech-debt の既知の失敗 / 単独で通った / このタスクのせい。返済済と「既知の失敗」の無い行は既知にしない）" || ng "C62"
{ [ "$RC" -eq 1 ] && [ "$(grep -c '^── debt（回し直し）' "$LOG2")" -eq 0 ] && grep -q '^── flaky（回し直し）' "$LOG2"; } \
  && ok "C63: このタスクのせいがあれば終了コード 1。既知の失敗は回し直さない" || ng "C63"
rm -f "$F"
printf '%s\n' 'check "ok" "true"' "check \"flaky\" \"[ -e $F ] && exit 0; touch $F; exit 1\"" 'check "debt" "exit 1"' >"$P2/.harness/checks.sh"
run2 --task T04 --since "$BASE2" --jobs 3
{ [ "$RC" -eq 0 ] && printf '%s' "$OUT" | grep -q '単独で回し直して通った=\[flaky\] 既知の失敗=\[debt\]' && ! printf '%s' "$OUT" | grep -q 'このタスクのせい'; } \
  && ok "C64: このタスクのせいが無ければ終了コード 0（並列でも分類する）" || ng "C64"
printf '%s\n' 'check rerun "[ -s \"\$HARNESS_CHECK_FAILED_LOG\" ] && grep -q spec-b \"\$HARNESS_CHECK_FAILED_LOG\" && [ \"\$HARNESS_CHECK_RERUN\" = 1 ]" "e2e" "echo failed: spec-b; exit 1"' >"$P2/.harness/checks.sh"
run2 --task T05 --since "$BASE2"
{ [ "$RC" -eq 0 ] && printf '%s' "$OUT" | grep -q '単独で回し直して通った=\[e2e\]'; } \
  && ok "C65: rerun を書いた検査は、1 回目の出力のファイルを HARNESS_CHECK_FAILED_LOG で受けたそのコマンドで回し直す" || ng "C65"
printf '%s\n' 'check "ng" "exit 1"' >"$P2/.harness/checks.sh"
run2 --since "$BASE2"
{ [ "$RC" -eq 1 ] && ! printf '%s' "$OUT" | grep -q '回し直し'; } && ok "C66: --retry も --task も無ければ回し直さない（今までどおり）" || ng "C66"
run2 --retry --log "$WORK/r.log"
{ [ "$RC" -eq 1 ] && printf '%s' "$OUT" | grep -q 'このタスクのせい=\[ng\]' && grep -q '^── ng（回し直し）' "$WORK/r.log"; } \
  && ok "C67: --retry と --log は --task 無しでも使える" || ng "C67"
run2 --task T06 --since no-such-ref
{ [ "$RC" -eq 2 ] && printf '%s' "$OUT" | grep -q '要約を出す前に止まった（終了コード 2）' && printf '%s' "$OUT" | grep -q 'no-such-ref'; } \
  && ok "C68: ログに書くモードで途中で止まっても、末尾を添えて標準出力で言う" || ng "C68"
run2 --task T07 --full
{ [ "$RC" -eq 2 ] && printf '%s' "$OUT" | grep -q -- '--task は --full'; } && ok "C69: --task は --full と一緒に使えない" || ng "C69"
run2 --task '../x'
{ [ "$RC" -eq 2 ] && printf '%s' "$OUT" | grep -q 'id（../x）は'; } && ok "C70: --task の id にパスの区切りを許さない" || ng "C70"

# ---- C71〜C73: 落ちた検査の出力が大きければ reporter の案内を出す（2.12.0。決定 0025）----
printf '%s\n' 'check "big" "seq 1 250; exit 1"' 'check "small" "seq 1 10; exit 1"' 'check "bigok" "seq 1 500"' >"$P2/.harness/checks.sh"
run2 --since "$BASE2"
{ [ "$RC" -eq 1 ] && printf '%s' "$OUT" | grep -q 'NOTE: 落ちた検査の出力が 200 行を超えた（big 250 行）' && printf '%s' "$OUT" | grep -q 'check-tuning'; } \
  && ok "C71: 落ちた検査の出力が 200 行を超えれば、その検査と行数を挙げて reporter の案内を出す（通った検査・小さい出力は挙げない）" || ng "C71"
OUT="$(cd "$P2" && HARNESS_FAIL_OUTPUT_LINES=5 bash "$RUNNER" --since "$BASE2" 2>&1)"
printf '%s' "$OUT" | grep -q '（big 250 行, small 10 行）' && ok "C72: 閾値は HARNESS_FAIL_OUTPUT_LINES で変えられる" || ng "C72"
run2 --task T08 --since "$BASE2"
lines="$(printf '%s\n' "$OUT" | wc -l | tr -d ' ')"
{ [ "$lines" -le 5 ] && printf '%s' "$OUT" | grep -q '^注意:.*落ちた出力が 200 行超（big 250 行'; } \
  && ok "C73: --task の要約では注意の行に入れる（5 行以内のまま）" || ng "C73"

# ---- C74〜C78: rerun に related のファイルと spec 単位の既知の失敗を渡す（2.13.0。決定 0026）----
# checks.sh 自体が範囲で変わると全部回す（related を使わない）ので、checks.sh を commit してから起点を取る
printf '%s\n' 'check related "echo got; exit 1; :" rerun "printf %s \"\$HARNESS_CHECK_RELATED_FILES\" | grep -qx src/x.ts" "unit" "exit 1"' >"$P2/.harness/checks.sh"
g2 add -A; g2 commit -q -m checks; BASE3="$(git -C "$P2" rev-parse HEAD)"
mkdir -p "$P2/src"; echo s >"$P2/src/x.ts"; g2 add -A; g2 commit -q -m src
run2 --task T09 --since "$BASE3"
{ [ "$RC" -eq 0 ] && printf '%s' "$OUT" | grep -q '単独で回し直して通った=\[unit\]'; } \
  && ok "C74: related で回した検査の rerun に、渡したファイルを HARNESS_CHECK_RELATED_FILES で渡す" || ng "C74"
cat >"$P2/docs/tech-debt.md" <<'EOF_TD'
| 1 | 既知の失敗: `e2e` `narrow.spec.ts` `wide.spec.ts` | x | 2026-12-19 | 未着手 |
| 2 | 既知の失敗: `e2e` `old.spec.ts` | x | 2026-12-19 | 返済済 (abc) |
EOF_TD
printf '%s\n' 'check rerun "u=\$(printf %s \"\$HARNESS_CHECK_KNOWN_UNITS\" | paste -sd , -); [ \"\$u\" = narrow.spec.ts,wide.spec.ts ] && exit \"\$HARNESS_CHECK_KNOWN_EXIT\"; exit 9" "e2e" "exit 1"' >"$P2/.harness/checks.sh"
run2 --task T10 --since "$BASE2"
{ [ "$RC" -eq 0 ] && printf '%s' "$OUT" | grep -q '既知の失敗=\[e2e\]'; } \
  && ok "C75: 表示名の後ろに対象を挙げた行は、対象を HARNESS_CHECK_KNOWN_UNITS で rerun に渡し、終了コード 3 なら既知の失敗（返済済の行の対象は渡さない）" || ng "C75"
printf '%s\n' 'check rerun "exit 1" "e2e" "exit 1"' >"$P2/.harness/checks.sh"
run2 --task T11 --since "$BASE2"
{ [ "$RC" -eq 1 ] && printf '%s' "$OUT" | grep -q 'このタスクのせい=\[e2e\]'; } \
  && ok "C76: 対象を挙げた行があっても、rerun が 3 以外で落ちればこのタスクのせい（検査全体を既知にしない）" || ng "C76"
printf '%s\n' 'check "e2e" "exit 3"' >"$P2/.harness/checks.sh"
run2 --task T12 --since "$BASE2"
{ [ "$RC" -eq 1 ] && printf '%s' "$OUT" | grep -q 'このタスクのせい=\[e2e\]' \
  && grep -q 'rerun が無いので切り分けられない' "$P2/.harness/state/reports/T12-check.log"; } \
  && ok "C77: rerun の無い検査は終了コード 3 でも既知にせず、rerun を書くよう言う" || ng "C77"
printf '| 1 | 既知の失敗: `e2e` | x | 2026-12-19 | 未着手 |\n| 2 | 既知の失敗: `e2e` `narrow.spec.ts` | x | 2026-12-19 | 未着手 |\n' >"$P2/docs/tech-debt.md"
run2 --task T13 --since "$BASE2"
{ [ "$RC" -eq 0 ] && printf '%s' "$OUT" | grep -q '既知の失敗=\[e2e\]' && ! grep -q '^── e2e（回し直し）' "$P2/.harness/state/reports/T13-check.log"; } \
  && ok "C78: 対象の無い行（検査全体）が 1 つでもあれば、今までどおり検査全体を既知の失敗にして回し直さない" || ng "C78"

echo
echo "tests/check-runner.sh: pass=$passed fail=$failed"
[ "$failed" = 0 ] || { printf '  failed: %s\n' "${failed_names[@]}"; exit 1; }
