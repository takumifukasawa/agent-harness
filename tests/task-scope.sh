#!/usr/bin/env bash
# tests/task-scope.sh — タスクの範囲（test_scope）のシナリオテスト（このリポジトリ専用。ペイロードではない）
#
# 使い方:  bash tests/task-scope.sh
# 終了コード: 全シナリオ pass で 0、1 つでも落ちれば 1。
#
# 対象: docs/spec/task-test-scope.md（決定 0020）
#   - harness task start <id> [--worktree <dir>] が .harness/state/task-scope.json を書く / 消す
#   - harness task done <id> がそのタスクのファイルだけを消す
#   - harness check --since が HARNESS_TASK_SCOPE を検査に渡し、paths の外の変更を WARN で言う（落とさない・広げない）
#   - ファイルが無ければ何も言わない。--full には渡さない。paths のグロブの端のケース
set -u

REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
HARNESS="$REPO/bin/harness"
RUNNER="$REPO/harness/scripts/check.sh"
WORK="$(mktemp -d)" || { echo "tests/task-scope.sh: mktemp -d に失敗した"; exit 2; }
trap 'rm -rf "$WORK"' EXIT INT TERM

passed=0; failed=0
failed_names=()
OUT=""; RC=0
ok() { passed=$((passed + 1)); echo "PASS  $1"; }
ng() { failed=$((failed + 1)); failed_names+=("$1"); echo "FAIL  $1"; printf '%s\n' "$OUT" | sed 's/^/      | /'; }
g() { git -c user.email=t@t -c user.name=t -c commit.gpgsign=false "$@"; }

# ---------------------------------------------------------------- harness task start / done
P="$WORK/p"; mkdir -p "$P/.harness/state" && git init -q "$P"
printf '%s\n' '.harness/state/' >"$P/.gitignore"
echo x >"$P/README"; g -C "$P" add -A; g -C "$P" commit -q -m init
SCOPE="$P/.harness/state/task-scope.json"
write_stages() {
  cat >"$P/.harness/state/stages.json" <<'EOF'
{
  "tasks": [
    {"id": "T01", "title": "括弧 {[ と \"引用符\" を含む", "test_scope": {"paths": ["src/a/**", "docs/a.md"], "tests": ["unit a"], "note": "n, }"}, "files_scope": []},
    {
      "id": "T02",
      "title": "test_scope 無し"
    },
    {
      "id": "T03",
      "test_scope": {
        "paths": [
          "src/c/"
        ],
        "tests": []
      }
    },
    {"id": "T04", "test_scope": {"tests": ["x"]}},
    {"id": "T05", "test_scope": "src/e/**"}
  ],
  "timings": []
}
EOF
}
task() { OUT="$(cd "$P" && bash "$HARNESS" task "$@" 2>&1)"; RC=$?; }

write_stages
task start T01
{ [ "$RC" -eq 0 ] && [ -f "$SCOPE" ] && grep -q '"task": "T01"' "$SCOPE" && grep -q '"src/a/\*\*", "docs/a.md"' "$SCOPE" \
  && grep -q '"note": "n, }"' "$SCOPE" && printf '%s' "$OUT" | grep -q 'T01 の test_scope を .harness/state/task-scope.json に書いた' \
  && grep -q '"id": "T01", "started_at": "' "$P/.harness/state/stages.json"; } \
  && ok "S1: start は test_scope をそのまま task-scope.json に書き、task を足す（文字列の中の括弧・引用符に惑わされない）" || ng "S1"
if command -v node >/dev/null 2>&1; then
  OUT="$(node -e 'JSON.parse(require("fs").readFileSync(process.argv[1],"utf8"))' "$SCOPE" 2>&1)"
  [ $? -eq 0 ] && ok "S2: 書いた task-scope.json は JSON として読める" || ng "S2"
else
  echo "SKIP  S2: node が無い（JSON の妥当性は他のシナリオの grep で見る）"
fi

task start T03
{ [ "$RC" -eq 0 ] && grep -q '"task": "T03"' "$SCOPE" && grep -q '"src/c/"' "$SCOPE" && ! grep -q 'src/a' "$SCOPE"; } \
  && ok "S3: 展開した書式（1 フィールド 1 行）の test_scope も読み、前のタスクのファイルを置き換える" || ng "S3"

task start T02
{ [ "$RC" -eq 0 ] && [ ! -f "$SCOPE" ] && printf '%s' "$OUT" | grep -q 'T02 には test_scope が無いので、前のタスクの' \
  && grep -q '"id": "T02", "started_at": "' "$P/.harness/state/stages.json"; } \
  && ok "S4: test_scope の無いタスクの start は、前のタスクの task-scope.json を消す（時刻は記録する）" || ng "S4"

task start T09
{ [ "$RC" -eq 0 ] && [ ! -f "$SCOPE" ] && ! printf '%s' "$OUT" | grep -q 'test_scope'; } \
  && ok "S5: tasks に無い id（review など）では何も書かず、何も言わない" || ng "S5"

task start T04
{ [ "$RC" -eq 1 ] && [ ! -f "$SCOPE" ] && printf '%s' "$OUT" | grep -q 'T04 の test_scope に paths' \
  && printf '%s' "$OUT" | grep -q '時刻は記録した' && grep -q '"id": "T04", "started_at": "' "$P/.harness/state/stages.json"; } \
  && ok "S6: paths の無い test_scope は exit 1 で直し方を言う（時刻は記録する。書きかけのファイルを残さない）" || ng "S6"
task start T05
{ [ "$RC" -eq 1 ] && printf '%s' "$OUT" | grep -q 'T05 の test_scope がオブジェクトではない'; } \
  && ok "S7: オブジェクトでない test_scope は exit 1 で書き方を言う" || ng "S7"

task start T01
task done T03
{ [ "$RC" -eq 0 ] && [ -f "$SCOPE" ] && printf '%s' "$OUT" | grep -q 'T01 のもの（T03 ではない）なので残した'; } \
  && ok "S8: done は他のタスクの task-scope.json を消さない" || ng "S8"
task done T01
{ [ "$RC" -eq 0 ] && [ ! -f "$SCOPE" ] && printf '%s' "$OUT" | grep -q 'task-scope.json（T01）を消した'; } \
  && ok "S9: done はそのタスクの task-scope.json を消す" || ng "S9"

W="$WORK/wt"; g -C "$P" worktree add -q "$W" -b t01 2>/dev/null
task start T01 --worktree "$W"
{ [ "$RC" -eq 0 ] && [ -f "$W/.harness/state/task-scope.json" ] && [ ! -f "$SCOPE" ] \
  && grep -q '"task": "T01"' "$W/.harness/state/task-scope.json" && g -C "$W" check-ignore -q .harness/state/task-scope.json; } \
  && ok "S10: --worktree <dir> はその作業ツリーに書く（stages.json は統括の作業ツリーのものを読む）" || ng "S10"
task done T01 --worktree "$W"
{ [ "$RC" -eq 0 ] && [ ! -f "$W/.harness/state/task-scope.json" ]; } \
  && ok "S11: done --worktree <dir> はその作業ツリーのファイルを消す" || ng "S11"
task start T01 --worktree "$WORK/nowhere"
{ [ "$RC" -eq 1 ] && printf '%s' "$OUT" | grep -q -- '--worktree のディレクトリ' && ! grep -q '"id": "T01", "started_at": "[^"]*", "done_at": null' "$P/.harness/state/stages.json"; } \
  && ok "S12: --worktree のディレクトリが無ければ、何も記録せず exit 1" || ng "S12"
task start T01 --bogus
{ [ "$RC" -eq 1 ] && printf '%s' "$OUT" | grep -q '知らない引数（--bogus）'; } \
  && ok "S13: 知らない引数は使い方を言って止まる" || ng "S13"

write_stages; task start T01
printf '%s\n' '{' '  "tasks": [' '    {"id": "T06", "test_scope": {"paths": [], "tests": [], "note": ""}}' '  ],' '  "timings": []' '}' >"$P/.harness/state/stages.json"
task start T06
{ [ "$RC" -eq 0 ] && [ ! -f "$SCOPE" ] && printf '%s' "$OUT" | grep -q 'paths が空なので'; } \
  && ok "S15: paths が空（雛形のまま）なら書かず、前のタスクのファイルも消す" || ng "S15"

printf '%s\n' '{' '  "tasks": [ {"id": "T01", "test_scope": {"paths": ["a"]}' '  "timings": []' '}' >"$P/.harness/state/stages.json"
task start T01
{ [ "$RC" -eq 1 ] && printf '%s' "$OUT" | grep -q 'JSON として読めない'; } \
  && ok "S14: 閉じていない stages.json は黙って範囲を落とさず exit 1" || ng "S14"

# ---------------------------------------------------------------- harness check --since
C="$WORK/c"; mkdir -p "$C/.harness/state" "$C/src/a" "$C/src/b" "$C/docs" && git init -q "$C"
printf '%s\n' '.harness/state/' 'env.out' 'b.out' 'c.out' >"$C/.gitignore"
# 検査は HARNESS_TASK_SCOPE を env.out に書く。src/b/ の検査は on で絞る（範囲の外の変更で全部に広げないかを見る）。
printf '%s\n' 'check "env" "printf \"%s\" \"\${HARNESS_TASK_SCOPE-unset}\" >env.out"' \
  'check on "src/b/" "b only" "echo ran >b.out"' >"$C/.harness/checks.sh"
echo a >"$C/src/a/x.ts"; echo b >"$C/src/b/y.ts"; g -C "$C" add -A; g -C "$C" commit -q -m base
BASE="$(g -C "$C" rev-parse HEAD)"
CSCOPE="$C/.harness/state/task-scope.json"
CSCOPE_ABS="$(g -C "$C" rev-parse --show-toplevel)/.harness/state/task-scope.json"   # macOS の /var → /private/var
scope() { printf '{"task": "T07", "paths": [%s], "tests": [], "note": ""}\n' "$1" >"$CSCOPE"; }
run() { rm -f "$C/env.out" "$C/b.out"; OUT="$(cd "$C" && bash "$RUNNER" "$@" 2>&1)"; RC=$?; }

echo a2 >>"$C/src/a/x.ts"
run --since "$BASE"
{ [ "$RC" -eq 0 ] && [ "$(cat "$C/env.out")" = "unset" ] && ! printf '%s' "$OUT" | grep -q 'out of scope\|タスクの範囲'; } \
  && ok "C1: task-scope.json が無ければ何も言わず、HARNESS_TASK_SCOPE も渡さない" || ng "C1"

scope '"src/a/**"'
run --since "$BASE"
{ [ "$RC" -eq 0 ] && [ "$(cat "$C/env.out")" = "$CSCOPE_ABS" ] && ! printf '%s' "$OUT" | grep -q '^WARN' \
  && printf '%s' "$OUT" | grep -q 'タスクの範囲（T07）: 範囲の外の変更 0 件'; } \
  && ok "C2: --since で task-scope.json があれば HARNESS_TASK_SCOPE=<絶対パス> を検査に渡す。範囲内なら WARN なし" || ng "C2"

echo n >"$C/docs/new.md"
run --since "$BASE"
{ [ "$RC" -eq 0 ] && printf '%s\n' "$OUT" | grep -qx 'WARN out of scope: docs/new.md' \
  && [ "$(printf '%s\n' "$OUT" | grep -c '^WARN out of scope:')" -eq 1 ] && [ ! -f "$C/b.out" ] \
  && printf '%s' "$OUT" | grep -q '範囲の外の変更 1 件（WARN。落とさない）' \
  && [ "$(printf '%s\n' "$OUT" | grep -n 'WARN out of scope' | cut -d: -f1)" -lt "$(printf '%s\n' "$OUT" | grep -n '^── ' | head -1 | cut -d: -f1)" ]; } \
  && ok "C3: 範囲の外の変更は検査の前に WARN で言い、落とさず、検査の選び方も広げない" || ng "C3"
rm "$C/docs/new.md"

run --full
{ [ "$RC" -eq 0 ] && [ "$(cat "$C/env.out")" = "unset" ] && ! printf '%s' "$OUT" | grep -q 'WARN\|タスクの範囲'; } \
  && ok "C4: --full では task-scope.json があっても渡さず、何も言わない" || ng "C4"
rm -f "$C/env.out"; OUT="$(cd "$C" && HARNESS_TASK_SCOPE=/elsewhere bash "$RUNNER" --full 2>&1)"; RC=$?
{ [ "$RC" -eq 0 ] && [ "$(cat "$C/env.out")" = "unset" ]; } \
  && ok "C5: 外から来た HARNESS_TASK_SCOPE も --full の検査には渡さない（全部を範囲で絞らせない）" || ng "C5"

printf '%s\n' '{"task": "T07", "paths": ["src/a/**"' >"$CSCOPE"
run --since "$BASE"
{ [ "$RC" -eq 0 ] && [ "$(cat "$C/env.out")" = "unset" ] && printf '%s' "$OUT" | grep -q 'WARN .harness/state/task-scope.json を読めない' \
  && ! printf '%s' "$OUT" | grep -q 'out of scope'; } \
  && ok "C6: 読めない task-scope.json は WARN で直し方を言い、渡さず、範囲の判定もしない" || ng "C6"
printf '%s\n' '{"task": "T07", "paths": "src/a/**"}' >"$CSCOPE"
run --since "$BASE"
{ [ "$RC" -eq 0 ] && ! printf '%s' "$OUT" | grep -q 'out of scope'; } \
  && ok "C7: paths が文字列 1 つでも読める（配列でなくてもよい）" || ng "C7"
scope ''
run --since "$BASE"
{ [ "$RC" -eq 0 ] && printf '%s' "$OUT" | grep -q 'paths が空。範囲の外の判定はしない' && ! printf '%s' "$OUT" | grep -q '^WARN'; } \
  && ok "C8: paths が空なら判定しないと言う（全部を範囲の外にしない）" || ng "C8"
g -C "$C" checkout -q -- src/a/x.ts

# ---- グロブの端のケース。ファイルを作って --since の差分に入れ、WARN の出方で見る ----
mkdir -p "$C/src/a/deep/er" "$C/lib/a" "$C/libx" "$C/tools" "$C/sp ace"
for f in src/a/x2.ts src/a/deep/er/z.ts src/x.ts src/y.ts lib/a/b.ts libx/c.ts docs/r.md tools/t.sh tools/sub.sh.bak "sp ace/f g.txt" q1.txt q12.txt; do
  echo e >"$C/$f"
done
scope '"src/a/", "src/**/x.ts", "lib", "*.md", "./tools/*.sh", "sp ace/f g.txt", "q?.txt"'
run --since "$BASE"
warned="$(printf '%s\n' "$OUT" | sed -n 's/^WARN out of scope: //p' | sort | tr '\n' '|')"
{ [ "$RC" -eq 0 ] && [ "$warned" = "libx/c.ts|q12.txt|src/y.ts|tools/sub.sh.bak|" ]; } \
  && ok "C9: グロブ（末尾 / / **/ は 0 段にも合う / ディレクトリ名はその下 / * は / をまたぐ / 先頭 ./ / 空白 / ?）" \
  || { OUT="$OUT
warned=$warned"; ng "C9"; }

# ---- グロブを含むディレクトリ指定は、その下にも合う（2.6.0 の検算。クォートでグロブが文字どおりになっていた）----
rm -rf "$C/src/a/deep" "$C/lib" "$C/libx" "$C/tools" "$C/sp ace" "$C/docs/r.md" "$C/q1.txt" "$C/q12.txt" \
  "$C/src/a/x2.ts" "$C/src/x.ts" "$C/src/y.ts"
mkdir -p "$C/pkg/m/comp" "$C/pkg/comp" "$C/pkg/m/other" "$C/mod/x/view" "$C/mod/view"
for f in pkg/m/comp/a.ts pkg/comp/b.ts pkg/m/other/c.ts mod/x/view/v.ts mod/view/w.ts; do echo e >"$C/$f"; done
scope '"pkg/**/comp", "mod/**/view/"'
run --since "$BASE"
warned="$(printf '%s\n' "$OUT" | sed -n 's/^WARN out of scope: //p' | sort | tr '\n' '|')"
{ [ "$RC" -eq 0 ] && [ "$warned" = "pkg/m/other/c.ts|" ]; } \
  && ok "C10: グロブを含むディレクトリ名・末尾 / はその下に合う（**/ の 0 段も）" \
  || { OUT="$OUT
warned=$warned"; ng "C10"; }

# on も同じ照らし方: グロブを含む末尾 / とディレクトリ名が、その下の変更で検査を選ぶ。
rm -rf "$C/pkg" "$C/mod" "$CSCOPE"
printf '%s\n' 'check on "mod/*/view/" "view slash" "echo ran >b.out"' 'check on "mod/*/list" "list dir" "echo ran >c.out"' \
  >"$C/.harness/checks.sh"
g -C "$C" add .harness/checks.sh && g -C "$C" commit -q -m checks
BASE2="$(g -C "$C" rev-parse HEAD)"
mkdir -p "$C/mod/x/view" "$C/mod/x/list"
echo e >"$C/mod/x/view/v.ts"; echo e >"$C/mod/x/list/l.ts"
rm -f "$C/c.out"; run --since "$BASE2"
{ [ "$RC" -eq 0 ] && [ -f "$C/b.out" ] && [ -f "$C/c.out" ]; } \
  && ok "C11: on のグロブを含む末尾 / とディレクトリ名が、その下の変更で検査を選ぶ" || ng "C11"
rm -rf "$C/mod/x/view" "$C/mod/x/list"; mkdir -p "$C/mod/x/other"; echo e >"$C/mod/x/other/o.ts"
rm -f "$C/c.out"; run --since "$BASE2"
{ [ "$RC" -eq 0 ] && [ ! -f "$C/b.out" ] && [ ! -f "$C/c.out" ]; } \
  && ok "C12: on のグロブは、合わないディレクトリの変更では検査を選ばない" || ng "C12"

echo
echo "tests/task-scope.sh: pass=$passed fail=$failed"
[ "$failed" = 0 ] || { printf '  failed: %s\n' "${failed_names[@]}"; exit 1; }
