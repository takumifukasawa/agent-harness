#!/usr/bin/env bash
# tests/lockfile.sh — lockfile 方式（1.0.0。決定 0013）のシナリオテスト（このリポジトリ専用。ペイロードではない）
#
# 使い方:  bash tests/lockfile.sh
# 終了コード: 全シナリオ pass で 0、1 つでも落ちれば 1。
#
# 守る不変条件:
#   - 導入先がコミットするのは manifest・seed（.githooks/ の pre-commit と pre-push を含む）・AGENTS.md・CLAUDE.md・
#     .claude/settings.json・.gitignore だけ。
#     それ以外の配布物は .gitignore の管理ブロックに載る
#   - manifest は source_commit（配った source のコミット）を持つ
#   - install は source_commit の版をそのまま入れ、manifest を変えない（source が先に進んでいても）
#   - source_commit が source に無ければ、install は何も書かずに止まり update を案内する
#   - update は版を上げ、source_commit を書き換える
#   - 既にコミットされた配布物は、update が index から外す手順を案内する（勝手には外さない）
#
# source は使い捨てのリポジトリ（このリポジトリの作業ツリーの今の内容を 1 コミットにしたもの）を使う。
# install は source のコミットを git archive で取り出すので、このリポジトリの未コミットの変更を試すには
# 作業ツリーの内容をコミットした source が要る。HOME も使い捨てにし、実際の PC のキャッシュに触らない。
set -u

REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
WORK="$(mktemp -d)" || { echo "tests/lockfile.sh: mktemp -d に失敗した"; exit 2; }
trap 'rm -rf "$WORK"' EXIT INT TERM
export HOME="$WORK/home"; mkdir -p "$HOME"

passed=0; failed=0
failed_names=()
errors=()
OUT=""; CODE=0

g() { git -c user.email=t@t -c user.name=t "$@"; }
# Windows では git が $WORK を C:/Users/… や /c/Users/… の形で返す（/tmp/… とは文字列で一致しない。8.3 の短い
# 名前のこともある）。出力の中のそれらを $WORK に戻してから比べる。どの形も Git Bash ではそのまま動く（2.7.1）
norm_paths() {
  if command -v cygpath >/dev/null 2>&1; then
    local m u; m="$(cygpath -m -l "$WORK")"; u="$(cygpath -u "$m")"
    sed -e "s#$m#$WORK#g" -e "s#$u#$WORK#g"
  else cat; fi
}

ok_or_fail() { # <名前>
  if [ "${#errors[@]}" -eq 0 ]; then passed=$((passed + 1)); echo "PASS  $1"
  else
    failed=$((failed + 1)); failed_names+=("$1"); echo "FAIL  $1"
    printf '      %s\n' "${errors[@]}"
    printf '%s\n' "$OUT" | tail -15 | sed 's/^/      | /'
  fi
  errors=()
}

# ---------------------------------------------------------------- フィクスチャ
# 使い捨ての source（v1）を作る
SRC="$WORK/src"
mkdir -p "$SRC" && cp -R "$REPO/harness" "$REPO/bin" "$REPO/VERSION" "$REPO/CHANGELOG.md" "$SRC/" &&
  g -C "$SRC" init -q -b main . && g -C "$SRC" add -A && g -C "$SRC" commit -q -m v1 ||
  { echo "tests/lockfile.sh: source の準備に失敗した"; exit 2; }
V1="$(git -C "$SRC" rev-parse HEAD)"

# 導入済みでコミット済みのプロジェクト（init 1 回。各シナリオは複製して使う）
BASE="$WORK/base"
mkdir -p "$BASE" && g -C "$BASE" init -q -b main . && g -C "$BASE" commit -q --allow-empty -m init &&
  (cd "$BASE" && bash "$SRC/bin/harness" init --source "$SRC") >"$WORK/init.out" 2>&1 &&
  g -C "$BASE" add -A && g -C "$BASE" commit -q --no-verify -m harness ||
  { echo "tests/lockfile.sh: init に失敗した"; cat "$WORK/init.out"; exit 2; }

clone_base() { # <dir>  BASE を clone する（コミットされた物だけが来る = 別の PC の clone と同じ）
  git clone -q "$BASE" "$1"
}

# ---------------------------------------------------------------- L1: コミットされる物
L1() {
  local tracked bad
  tracked="$(git -C "$BASE" ls-files)"
  bad="$(printf '%s\n' "$tracked" | grep -vE '^(\.harness/manifest\.json|\.harness/checks\.sh|\.githooks/pre-(commit|push)|AGENTS\.md|CLAUDE\.md|\.claude/settings\.json|\.gitignore|\.gitattributes|docs/.*)$' || true)"
  [ -z "$bad" ] || errors+=("コミットされてはいけない物が入った: $(printf '%s ' $bad)")
  for p in .harness/bin/harness .harness/scripts/check.sh .agents/skills/harness/SKILL.md .claude/agents/implementer.md .codex/hooks.json; do
    [ -f "$BASE/$p" ] || { errors+=("init が $p を配っていない"); continue; }
    git -C "$BASE" check-ignore -q "$p" || errors+=("$p が .gitignore に入っていない")
  done
  # 2.0.0（決定 0016）: pre-commit の入口はコミットする。git worktree add で作った作業ツリーにもフックが来るように
  [ "$(git -C "$BASE" ls-files -s -- .githooks/pre-commit | awk '{print $1}')" = 100755 ] ||
    errors+=(".githooks/pre-commit が実行ビット付きでコミットされていない")
  git -C "$BASE" check-ignore -q .githooks/pre-commit && errors+=(".githooks/pre-commit が ignore されている")
  # 公開リポジトリへの push の関門（決定 0028）
  [ "$(git -C "$BASE" ls-files -s -- .githooks/pre-push | awk '{print $1}')" = 100755 ] ||
    errors+=(".githooks/pre-push が実行ビット付きでコミットされていない")
  git -C "$BASE" check-ignore -q .harness/scripts/pre-push.sh || errors+=("pre-push.sh が .gitignore に入っていない")
  git -C "$BASE" check-ignore -q .public-check.local || errors+=("公開しない名前の一覧（.public-check.local）が ignore されていない")
  git -C "$BASE" check-ignore -q CLAUDE.md && errors+=("CLAUDE.md が ignore されている（プロジェクトの内容が消える）")
  grep -q "\"source_commit\": \"$V1\"" "$BASE/.harness/manifest.json" || errors+=("manifest に source_commit=$V1 が無い")
  [ "$(cat "$BASE/.harness/installed" 2>/dev/null)" = "$V1" ] || errors+=(".harness/installed が $V1 ではない")
  git -C "$BASE" check-ignore -q .harness/installed || errors+=(".harness/installed が ignore されていない")
  # push の前にセキュリティレビューの結果を確かめる関門（1.2.0。決定 0014）
  [ -f "$BASE/.harness/scripts/push-gate.sh" ] || errors+=("init が .harness/scripts/push-gate.sh を配っていない")
  git -C "$BASE" check-ignore -q .harness/scripts/push-gate.sh || errors+=("push-gate.sh が .gitignore に入っていない")
  if command -v node >/dev/null 2>&1; then
    node -e 'const s=require(process.argv[1]);const h=((s.hooks||{}).PreToolUse||[]).flatMap(e=>e.hooks||[]);process.exit(h.some(x=>String(x.command).includes(".harness/scripts/push-gate.sh"))?0:1)' "$BASE/.claude/settings.json" ||
      errors+=(".claude/settings.json の PreToolUse に push-gate が無い")
    node -e 'const s=require(process.argv[1]);const h=((s.hooks||{}).Stop||[]).flatMap(e=>e.hooks||[]);process.exit(h.some(x=>String(x.command).includes(".harness/scripts/stop-gate.sh"))?0:1)' "$BASE/.claude/settings.json" ||
      errors+=(".claude/settings.json の Stop に stop-gate が無い")
  fi
}
L1; ok_or_fail "L1: 配布物は .gitignore され、コミットされるのは manifest・seed・AGENTS.md・CLAUDE.md・settings だけ"

# ---------------------------------------------------------------- L2: clone 直後に install
L2() {
  local C="$WORK/l2" before
  clone_base "$C"
  [ -f "$C/.harness/bin/harness" ] && errors+=("clone 直後に同梱 CLI がある（コミットされている）")
  before="$(cat "$C/.harness/manifest.json")"
  OUT="$(cd "$C" && HARNESS_SOURCE="$SRC" bash "$SRC/bin/harness" install 2>&1)"; CODE=$?
  [ "$CODE" = 0 ] || errors+=("install の終了コード $CODE")
  [ -f "$C/.harness/bin/harness" ] && [ -f "$C/.agents/skills/harness/SKILL.md" ] && [ -f "$C/.githooks/pre-commit" ] ||
    errors+=("install が配布物を入れていない")
  [ "$(cat "$C/.harness/manifest.json")" = "$before" ] || errors+=("install が manifest を変えた")
  [ -z "$(git -C "$C" status --porcelain)" ] || errors+=("install 後に git status が空でない: $(git -C "$C" status --porcelain | tr '\n' ' ')")
  [ "$(cat "$C/.harness/installed" 2>/dev/null)" = "$V1" ] || errors+=(".harness/installed が書かれていない")
  [ "$(git -C "$C" config core.hooksPath)" = ".githooks" ] || errors+=("install が core.hooksPath を設定していない")
  (cd "$C" && bash .harness/bin/harness status) | grep -q 'missing=0' || errors+=("install 後に missing がある")
}
L2; ok_or_fail "L2: clone 直後の install で配布物が入り、manifest と git status は変わらない"

# ---------------------------------------------------------------- L2w: linked worktree は install するまでコミットを止める
# core.hooksPath（.githooks）は相対パスで、設定は worktree 間で共有される。git worktree add で作った作業ツリーでは
# その作業ツリーの .githooks が使われる。1.x はフックを gitignore していたので新しい作業ツリーにはフックが無く、
# コミットが検査なしで通っていた（2.0.0。決定 0016）。
L2w() {
  local C="$WORK/l2w" wt="$WORK/l2w-linked" fix
  clone_base "$C"
  (cd "$C" && HARNESS_SOURCE="$SRC" bash "$SRC/bin/harness" install) >/dev/null 2>&1 || { errors+=("main の install に失敗した"); return; }
  printf '%s\n' "$SRC" >"$C/.harness/source.local"
  git -C "$C" worktree add -q --detach "$wt" HEAD >/dev/null 2>&1 || { errors+=("worktree add に失敗した"); return; }
  [ -x "$wt/.githooks/pre-commit" ] || errors+=("新しい作業ツリーに実行できるフックが無い")
  [ -f "$wt/.harness/scripts/check.sh" ] && errors+=("前提が崩れた: install 前の作業ツリーに検査ランナーがある")
  OUT="$(g -C "$wt" commit -q --allow-empty -m blocked 2>&1)"; CODE=$?
  [ "$CODE" != 0 ] || errors+=("install 前の作業ツリーでコミットが通った（検査が黙って飛んだ）")
  printf '%s\n' "$OUT" | grep -q '検査ランナー.*が無いので、コミットを止めた' || errors+=("止めた理由を言わない")
  # 直し方は、そのままコピペして回せるコマンド（main worktree の CLI で install）
  fix="$(printf '%s\n' "$OUT" | sed -n 's/^  直し方: //p')"
  printf '%s\n' "$fix" | norm_paths | grep -qF "$C/.harness/bin/harness\" install" || errors+=("直し方に main worktree の CLI での install が無い: $fix")
  OUT="$(bash -c "$fix" 2>&1)" || errors+=("直し方のコマンドが失敗した")
  [ -f "$wt/.harness/scripts/check.sh" ] || errors+=("直し方の後も検査ランナーが無い")
  [ -z "$(git -C "$wt" status --porcelain)" ] || errors+=("install 後の作業ツリーに差分がある: $(git -C "$wt" status --porcelain | tr '\n' ' ')")
  OUT="$(g -C "$wt" commit -q --allow-empty -m allowed 2>&1)"; CODE=$?
  [ "$CODE" = 0 ] || errors+=("install 後の作業ツリーでコミットできない")
}
L2w; ok_or_fail "L2w: linked worktree では install するまでコミットを止め、コピペできる直し方を出す"

# ---------------------------------------------------------------- L3: source が進んでも固定した版が入る
L3() {
  local C="$WORK/l3"
  printf '\n# L3-NEWER-MARKER\n' >>"$SRC/harness/scripts/session-start.sh"
  g -C "$SRC" commit -q -am v2
  clone_base "$C"
  OUT="$(cd "$C" && HARNESS_SOURCE="$SRC" bash "$SRC/bin/harness" install 2>&1)"; CODE=$?
  [ "$CODE" = 0 ] || errors+=("install の終了コード $CODE")
  grep -q 'L3-NEWER-MARKER' "$C/.harness/scripts/session-start.sh" 2>/dev/null &&
    errors+=("install が固定した版ではなく source の最新を入れた")
  [ -f "$C/.harness/scripts/session-start.sh" ] || errors+=("session-start.sh が入っていない")
}
L3; ok_or_fail "L3: source が先に進んでいても、install は manifest に固定した版を入れる"

# ---------------------------------------------------------------- L4: update が版を上げ、固定を書き換える
L4() {
  local C="$WORK/l4" v2
  v2="$(git -C "$SRC" rev-parse HEAD)"
  cp -a "$BASE" "$C"
  OUT="$(cd "$C" && HARNESS_SOURCE="$SRC" bash .harness/bin/harness update 2>&1)"; CODE=$?
  [ "$CODE" = 0 ] || errors+=("update の終了コード $CODE")
  grep -q "\"source_commit\": \"$v2\"" "$C/.harness/manifest.json" || errors+=("update が source_commit を $v2 に書き換えていない")
  grep -q 'L3-NEWER-MARKER' "$C/.harness/scripts/session-start.sh" || errors+=("update が新しい版を入れていない")
  [ "$(cat "$C/.harness/installed")" = "$v2" ] || errors+=(".harness/installed が新しい版になっていない")
  # 版を上げたときにコミットされるのは manifest だけ（配布物は ignore 済み）
  local changed; changed="$(git -C "$C" status --porcelain | awk '{print $2}' | tr '\n' ' ')"
  [ "$changed" = ".harness/manifest.json " ] || errors+=("update 後の変更が manifest だけではない: ${changed}")
}
L4; ok_or_fail "L4: update は版を上げて source_commit を書き換え、コミットに出るのは manifest だけ"

# ---------------------------------------------------------------- L5: 他の人が上げた版を pull した後
L5() {
  local C="$WORK/l5" A="$WORK/l5-a"
  clone_base "$C"; (cd "$C" && HARNESS_SOURCE="$SRC" bash "$SRC/bin/harness" install) >/dev/null 2>&1
  # 別の clone（A さん）で update して manifest を push した、を BASE への commit で模す
  clone_base "$A"; (cd "$A" && HARNESS_SOURCE="$SRC" bash "$SRC/bin/harness" install) >/dev/null 2>&1
  (cd "$A" && HARNESS_SOURCE="$SRC" bash .harness/bin/harness update) >/dev/null 2>&1
  g -C "$A" commit -q --no-verify -am "bump harness" && g -C "$A" push -q origin HEAD:main 2>/dev/null ||
    g -C "$BASE" pull -q "$A" main
  g -C "$C" pull -q origin main 2>/dev/null || g -C "$C" pull -q "$A" main
  OUT="$(cd "$C" && bash .harness/bin/harness status 2>&1)"
  printf '%s\n' "$OUT" | grep -q 'harness install で揃える' || errors+=("版ずれを status が案内しない")
  OUT="$(cd "$C" && bash .harness/scripts/session-start.sh 2>&1)"
  printf '%s\n' "$OUT" | grep -q 'harness install で揃える' || errors+=("版ずれを SessionStart が案内しない")
  OUT="$(cd "$C" && HARNESS_SOURCE="$SRC" bash "$SRC/bin/harness" install 2>&1)"; CODE=$?
  [ "$CODE" = 0 ] || errors+=("install の終了コード $CODE")
  grep -q 'L3-NEWER-MARKER' "$C/.harness/scripts/session-start.sh" || errors+=("pull 後の install が新しい固定の版を入れていない")
}
L5; ok_or_fail "L5: 他の clone が上げた manifest を pull すると版ずれを案内し、install で揃う"

# ---------------------------------------------------------------- L6: 固定したコミットが source に無い
L6() {
  local C="$WORK/l6" S2="$WORK/src-rewritten"
  # 履歴を作り直した source（固定したコミットを持たない）
  mkdir -p "$S2" && cp -R "$SRC/harness" "$SRC/bin" "$SRC/VERSION" "$SRC/CHANGELOG.md" "$S2/" &&
    g -C "$S2" init -q -b main . && g -C "$S2" add -A && g -C "$S2" commit -q -m fresh
  clone_base "$C"
  OUT="$(cd "$C" && HARNESS_SOURCE="$S2" bash "$SRC/bin/harness" install 2>&1)"; CODE=$?
  [ "$CODE" != 0 ] || errors+=("固定したコミットが無いのに install が成功した")
  printf '%s\n' "$OUT" | grep -q 'harness update' || errors+=("update を案内していない")
  [ -f "$C/.harness/bin/harness" ] && errors+=("止まるはずの install が配布物を書いた")
  return 0
}
L6; ok_or_fail "L6: 固定したコミットが source に無ければ、install は何も書かずに止まり update を案内する"

# ---------------------------------------------------------------- L7: source_commit の無い古い manifest
L7() {
  local C="$WORK/l7"
  cp -a "$BASE" "$C"
  sed '/"source_commit"/d' "$C/.harness/manifest.json" >"$C/m.tmp" && mv "$C/m.tmp" "$C/.harness/manifest.json"
  OUT="$(cd "$C" && HARNESS_SOURCE="$SRC" bash "$SRC/bin/harness" install 2>&1)"; CODE=$?
  [ "$CODE" != 0 ] || errors+=("source_commit が無いのに install が成功した")
  printf '%s\n' "$OUT" | grep -q 'harness update' || errors+=("update を案内していない")
  return 0
}
L7; ok_or_fail "L7: source_commit の無い（1.0.0 より前の）manifest では install は止まり update を案内する"

# ---------------------------------------------------------------- L8: 配布物をコミット済みの古い導入先の移行
L8() {
  local C="$WORK/l8" n_before n_after
  cp -a "$BASE" "$C"
  # 1.0.0 より前の導入先を模す: 配布物を強制的にコミットし、.gitignore の管理ブロックを消す
  awk '/^# >>> agent-harness managed/{s=1;next} /^# <<< agent-harness managed/{s=0;next} !s' "$C/.gitignore" >"$C/gi.tmp" &&
    cat "$C/gi.tmp" >"$C/.gitignore" && rm -f "$C/gi.tmp"
  g -C "$C" add -A && g -C "$C" commit -q --no-verify -m "old style"
  n_before="$(git -C "$C" ls-files | wc -l | tr -d ' ')"
  OUT="$(cd "$C" && HARNESS_SOURCE="$SRC" bash .harness/bin/harness update 2>&1)"; CODE=$?
  [ "$CODE" = 0 ] || errors+=("update の終了コード $CODE")
  # 1.3.0 から update が自動で index から外す（作業ツリーのファイルは残す）
  printf '%s\n' "$OUT" | grep -q '追跡から外した' || errors+=("update が追跡から外したことを言わない")
  n_after="$(git -C "$C" ls-files | wc -l | tr -d ' ')"
  [ "$n_after" -lt "$n_before" ] || errors+=("update が配布物を追跡から外していない（${n_before} → ${n_after}）")
  [ -z "$(git -C "$C" ls-files -ci --exclude-standard)" ] || errors+=("ignore 対象なのに追跡されたままのファイルがある")
  [ -f "$C/.harness/bin/harness" ] && [ -f "$C/.githooks/pre-commit" ] || errors+=("追跡を外したら作業ツリーのファイルが消えた")
  git -C "$C" ls-files --error-unmatch CLAUDE.md AGENTS.md .harness/manifest.json >/dev/null 2>&1 ||
    errors+=("共有するファイル（CLAUDE.md / AGENTS.md / manifest）まで外れた")
  grep -qxF '# >>> agent-harness managed (do not commit; restore with: harness install)' "$C/.gitignore" ||
    errors+=("update が .gitignore の管理ブロックを足していない")
  OUT="$(cd "$C" && bash .harness/bin/harness doctor 2>&1)"
  printf '%s\n' "$OUT" | grep -q '^OK .*配布物は git に追跡されていない' || errors+=("外した後も doctor が OK にならない")
}
L8; ok_or_fail "L8: 配布物をコミット済みの導入先は、update が index から外す（作業ツリーと共有ファイルは残す）"

# ---------------------------------------------------------------- L9: clone 直後の案内
L9() {
  local C="$WORK/l9" cmd
  clone_base "$C"
  OUT="$(cd "$C" && bash "$SRC/bin/harness" doctor 2>&1)"; CODE=$?
  printf '%s\n' "$OUT" | grep -q 'harness install' || errors+=("clone 直後の doctor が install を案内しない")
  OUT="$(cd "$C" && bash "$SRC/bin/harness" check 2>&1)"; CODE=$?
  [ "$CODE" != 0 ] || errors+=("clone 直後の check が成功した")
  printf '%s\n' "$OUT" | grep -q 'harness install' || errors+=("clone 直後の check が install を案内しない")
  # コミットされている .claude/settings.json の SessionStart は、スクリプトが無くても黙らない
  if command -v node >/dev/null 2>&1; then
    cmd="$(node -e 'const s=require(process.argv[1]);const h=s.hooks.SessionStart.flatMap(e=>e.hooks).find(h=>h.command.includes(".harness/"));console.log(h?h.command:"")' "$C/.claude/settings.json")"
    if [ -z "$cmd" ]; then errors+=("settings.json に harness の SessionStart が無い")
    else
      OUT="$(cd "$C" && CLAUDE_PROJECT_DIR="$C" bash -c "$cmd" 2>&1)"; CODE=$?
      [ "$CODE" = 0 ] || errors+=("SessionStart のコマンドが非 0 で終わった（${CODE}）")
      printf '%s\n' "$OUT" | grep -q 'harness install' || errors+=("SessionStart が install を案内しない")
    fi
  fi
}
L9; ok_or_fail "L9: clone 直後（配布物なし）は doctor・check・SessionStart が install を案内する"

# ---------------------------------------------------------------- L10: CRLF の .gitignore
L10() {
  local C="$WORK/l10" n
  cp -a "$BASE" "$C"
  # Windows の core.autocrlf で .gitignore が CRLF になった状態
  awk '{printf "%s\r\n", $0}' "$C/.gitignore" >"$C/gi.tmp" && cat "$C/gi.tmp" >"$C/.gitignore" && rm -f "$C/gi.tmp"
  (cd "$C" && HARNESS_SOURCE="$SRC" bash .harness/bin/harness update) >/dev/null 2>&1
  (cd "$C" && HARNESS_SOURCE="$SRC" bash .harness/bin/harness update) >/dev/null 2>&1
  n="$(tr -d '\r' <"$C/.gitignore" | grep -cxF '# >>> agent-harness managed (do not commit; restore with: harness install)')"
  [ "$n" = 1 ] || errors+=("管理ブロックが ${n} 個ある（CRLF の .gitignore でダブった）")
  OUT="$(cd "$C" && bash .harness/bin/harness doctor 2>&1)"
  printf '%s\n' "$OUT" | grep -q '^OK .*配布物の管理ブロックがある' || errors+=("CRLF の .gitignore で doctor が管理ブロックを見つけられない")
}
L10; ok_or_fail "L10: CRLF の .gitignore でも管理ブロックはダブらず、doctor も見つける"

# ---------------------------------------------------------------- L11: 廃止した settings の項目
L11() {
  local C="$WORK/l11"
  command -v node >/dev/null 2>&1 || return 0
  cp -a "$BASE" "$C"
  # 1.1.0 が足した ask と、プロジェクトが自分で書いた ask がある状態
  node -e 'const fs=require("fs"),f=process.argv[1],s=JSON.parse(fs.readFileSync(f,"utf8"));s.permissions.ask=["Bash(git push *)","Bash(rm -rf *)"];fs.writeFileSync(f,JSON.stringify(s,null,2))' "$C/.claude/settings.json"
  (cd "$C" && HARNESS_SOURCE="$SRC" bash .harness/bin/harness update) >/dev/null 2>&1
  node -e 'const s=require(process.argv[1]);const a=(s.permissions||{}).ask||[];process.exit(a.includes("Bash(git push *)")?1:0)' "$C/.claude/settings.json" ||
    errors+=("廃止した ask の Bash(git push *) が残っている")
  node -e 'const s=require(process.argv[1]);const a=(s.permissions||{}).ask||[];process.exit(a.includes("Bash(rm -rf *)")?0:1)' "$C/.claude/settings.json" ||
    errors+=("プロジェクトが書いた ask まで消えた")
}
L11; ok_or_fail "L11: update は廃止した settings の項目を消し、プロジェクトが書いた項目は残す"

# ---------------------------------------------------------------- L12: source の clone が遅れている
L12() {
  local C="$WORK/l12" S3="$WORK/src-clone"
  git clone -q "$SRC" "$S3"
  printf '\n# L12-NEWER\n' >>"$SRC/harness/scripts/session-start.sh" && g -C "$SRC" commit -q -am v-l12
  cp -a "$BASE" "$C"
  OUT="$(cd "$C" && HARNESS_SOURCE="$S3" bash .harness/bin/harness update 2>&1)"
  printf '%s\n' "$OUT" | grep -q '上流より 1 コミット遅れている' || errors+=("source の clone が遅れていることを言わない")
  [ "$(git -C "$S3" rev-parse HEAD)" != "$(git -C "$SRC" rev-parse HEAD)" ] || errors+=("update が source の clone を勝手に pull した")
}
L12; ok_or_fail "L12: source のローカルの clone が上流より遅れていれば、update が警告する（pull はしない）"

# ---------------------------------------------------------------- L13: .gitignore の管理ブロックを動かさない（issue #1）
L13() {
  local C="$WORK/l13"
  cp -a "$BASE" "$C"
  printf 'node_modules/\n' >>"$C/.gitignore"
  g -C "$C" add .gitignore && g -C "$C" commit -q --no-verify -m "project ignore after the block"
  OUT="$(cd "$C" && HARNESS_SOURCE="$SRC" bash .harness/bin/harness install 2>&1)" || errors+=("install が失敗した")
  git -C "$C" diff --quiet -- .gitignore || errors+=("install が .gitignore を並び替えた: $(git -C "$C" diff -- .gitignore | grep '^[-+][^-+]' | tr '\n' ' ')")
  OUT="$(cd "$C" && HARNESS_SOURCE="$SRC" bash .harness/bin/harness update 2>&1)" || errors+=("update が失敗した")
  git -C "$C" diff --quiet -- .gitignore || errors+=("update が .gitignore を並び替えた")
  # 末尾に改行の無い、ブロックの無い .gitignore には末尾に足す（最後の行とつながらない）
  printf 'dist/' >"$C/.gitignore"
  (cd "$C" && HARNESS_SOURCE="$SRC" bash .harness/bin/harness install) >/dev/null 2>&1
  [ "$(head -1 "$C/.gitignore")" = "dist/" ] || errors+=("改行の無い最後の行にブロックがつながった: $(head -1 "$C/.gitignore")")
  [ "$(grep -c '^# >>> agent-harness managed' "$C/.gitignore")" = 1 ] || errors+=("管理ブロックが 1 つになっていない")
}
L13; ok_or_fail "L13: install / update は .gitignore の管理ブロックを元の位置で差し替え、後ろの行を前へ動かさない"

# ---------------------------------------------------------------- L14: linked worktree は main worktree の source.local を借りる
L14() {
  local C="$WORK/l14" W="$WORK/l14-wt"
  cp -a "$BASE" "$C"
  printf '%s\n' "$SRC" >"$C/.harness/source.local"
  g -C "$C" worktree add -q "$W" -b l14 >/dev/null 2>&1 || { errors+=("worktree を作れない"); return; }
  [ ! -f "$W/.harness/source.local" ] || errors+=("前提が崩れた: worktree に source.local がある")
  OUT="$(cd "$W" && bash "$SRC/bin/harness" install 2>&1)" || errors+=("worktree で HARNESS_SOURCE なしの install が失敗した")
  printf '%s\n' "$OUT" | grep -q 'main worktree の .harness/source.local' || errors+=("由来に main worktree の source.local と出ない")
  [ -f "$W/.harness/bin/harness" ] || errors+=("worktree に CLI が入っていない")
  [ -z "$(git -C "$W" status --porcelain)" ] || errors+=("install 後の worktree に差分がある: $(git -C "$W" status --porcelain | tr '\n' ' ')")
  # main worktree 自身を指す source.local は借りない（agent-harness 自身の dogfood。learnings 2026-09-18）
  printf '%s\n' "$C" >"$C/.harness/source.local"
  OUT="$(cd "$W" && bash "$SRC/bin/harness" status 2>&1)"
  printf '%s\n' "$OUT" | grep -q 'main worktree の' && errors+=("main worktree 自身を指す source.local を借りた")
  # main worktree では今までどおり自分の source.local
  printf '%s\n' "$SRC" >"$C/.harness/source.local"
  OUT="$(cd "$C" && bash "$SRC/bin/harness" status 2>&1)"
  printf '%s\n' "$OUT" | grep -q 'main worktree の' && errors+=("main worktree で main worktree の由来と出た")
  return 0
}
L14; ok_or_fail "L14: linked worktree の install は main worktree の source.local を借りる（main 自身を指すものは借りない）"

# ---------------------------------------------------------------- L15: .harness/state/ がコミットされていれば doctor が FAIL（issue #1）
L15() {
  local C="$WORK/l15"
  cp -a "$BASE" "$C"
  mkdir -p "$C/.harness/state/reports" && echo report >"$C/.harness/state/reports/T01.md"
  g -C "$C" add -f .harness/state/reports/T01.md
  OUT="$(cd "$C" && HARNESS_SOURCE="$SRC" bash .harness/bin/harness doctor 2>&1)"
  printf '%s\n' "$OUT" | grep -q '^FAIL.*\.harness/state/ のファイルが git に追跡されている' || errors+=("add -f した .harness/state で FAIL にならない")
  printf '%s\n' "$OUT" | grep -q 'git rm -r -q --cached -- .harness/state' || errors+=("直し方が出ない")
  g -C "$C" rm -r -q --cached -- .harness/state
  OUT="$(cd "$C" && HARNESS_SOURCE="$SRC" bash .harness/bin/harness doctor 2>&1)"
  printf '%s\n' "$OUT" | grep -q '\.harness/state/ のファイルが git に追跡されている' && errors+=("外した後も FAIL が出る")
  [ -f "$C/.harness/state/reports/T01.md" ] || errors+=("作業ツリーのレポートが消えた")
  return 0
}
L15; ok_or_fail "L15: .harness/state/ のファイルが index にあれば doctor が FAIL にし、外し方を案内する"

# ---------------------------------------------------------------- L16: 1.x（pre-commit が managed）からの update
# 1.x の導入先を模す: pre-commit を 1.x の中身にし、manifest では managed、.gitignore の管理ブロックに載せ、index から外す。
OLD_HOOK='#!/usr/bin/env bash
# agent-harness managed: 速い検査だけを pre-commit で回す（有効化: git config core.hooksPath .githooks）
exec bash "$(git rev-parse --show-toplevel)/.harness/scripts/check.sh" --fast'
make_v1_project() { # <dir> <フックの中身>
  local C="$1" h
  cp -a "$BASE" "$C"
  printf '%s\n' "$2" >"$C/.githooks/pre-commit"
  h="$(printf '%s\n' "$OLD_HOOK" | git hash-object --stdin)"
  sed "s#\"path\":\".githooks/pre-commit\",\"src\":\"@pre-commit\",\"ownership\":\"seed\",\"sha256\":\"[^\"]*\"#\"path\":\".githooks/pre-commit\",\"src\":\"@pre-commit\",\"ownership\":\"managed\",\"sha256\":\"$h\"#" \
    "$C/.harness/manifest.json" >"$C/m.tmp" && cat "$C/m.tmp" >"$C/.harness/manifest.json" && rm -f "$C/m.tmp"
  awk '{print} /^# >>> agent-harness managed/{print "/.githooks/pre-commit"}' "$C/.gitignore" >"$C/gi.tmp" &&
    cat "$C/gi.tmp" >"$C/.gitignore" && rm -f "$C/gi.tmp"
  g -C "$C" rm -q --cached .githooks/pre-commit && g -C "$C" commit -q --no-verify -am "v1 style"
}
L16() {
  local C="$WORK/l16" D="$WORK/l16-custom"
  make_v1_project "$C" "$OLD_HOOK"
  grep -q '"ownership":"managed","sha256"' "$C/.harness/manifest.json" || { errors+=("setup: manifest を 1.x の形にできなかった"); return; }
  git -C "$C" check-ignore -q .githooks/pre-commit || { errors+=("setup: pre-commit が ignore されていない"); return; }
  OUT="$(cd "$C" && HARNESS_SOURCE="$SRC" bash .harness/bin/harness update 2>&1)"; CODE=$?
  [ "$CODE" = 0 ] || errors+=("update の終了コード $CODE")
  printf '%s\n' "$OUT" | grep -q 'track \.githooks/pre-commit' || errors+=("update が pre-commit を入口に差し替えたと言わない")
  grep -q 'コミットを止めた' "$C/.githooks/pre-commit" || errors+=("pre-commit が 2.0.0 の入口になっていない")
  git -C "$C" check-ignore -q .githooks/pre-commit && errors+=("update 後も pre-commit が ignore されている")
  grep -q '"path":".githooks/pre-commit","src":"@pre-commit","ownership":"seed"' "$C/.harness/manifest.json" || errors+=("manifest が seed になっていない")
  # コミットしていない間は doctor が言う。コミットすれば消える
  OUT="$(cd "$C" && bash .harness/bin/harness doctor 2>&1)"
  if [ "$(git -C "$C" config --bool core.filemode)" = false ]; then
    # Windows（core.filemode=false）では update が実行ビット付きで index に載せる（2.7.1）。doctor は index を見るので言わない
    [ "$(git -C "$C" ls-files -s -- .githooks/pre-commit | cut -c1-6)" = 100755 ] || errors+=("core.filemode=false で update が pre-commit を 100755 で index に載せない")
  else
    printf '%s\n' "$OUT" | grep -q '^WARN .*pre-commit がコミットされていない' || errors+=("update 直後に doctor がコミットを促さない")
  fi
  g -C "$C" add .githooks/pre-commit .gitignore .harness/manifest.json
  OUT="$(cd "$C" && bash .harness/bin/harness doctor 2>&1)"
  printf '%s\n' "$OUT" | grep -q 'pre-commit がコミットされていない' && errors+=("index に載せた後も doctor がコミットを促す")
  # 手を入れたフックは残す（seed はプロジェクトの資産）。残したことは言う
  make_v1_project "$D" "$OLD_HOOK
echo custom"
  OUT="$(cd "$D" && HARNESS_SOURCE="$SRC" bash .harness/bin/harness update 2>&1)" || errors+=("custom: update が失敗した")
  grep -q '^echo custom$' "$D/.githooks/pre-commit" || errors+=("custom: 手を入れた pre-commit を上書きした")
  printf '%s\n' "$OUT" | grep -q 'keep  \.githooks/pre-commit' || errors+=("custom: 残したことを言わない")
  return 0
}
L16; ok_or_fail "L16: 1.x からの update は、手を入れていない pre-commit を入口に差し替えてコミットさせ、手を入れたものは残す"

# ---------------------------------------------------------------- L17: git でない source から導入してもコミットできる
# PR #5 の最初の版は、pre-commit で manifest の source_commit と .harness/installed を比べて止めていた。git でない
# source（git archive で展開したものなど）では source_commit が空で installed も無いので、全コミットが止まり、
# install も通らないので直せなかった（seed なので update でも直らない）。入口は版を比べない。
L17() {
  local S="$WORK/l17-src" P="$WORK/l17"
  mkdir -p "$S" "$P" && cp -R "$REPO/harness" "$REPO/bin" "$REPO/VERSION" "$REPO/CHANGELOG.md" "$S/"
  g -C "$P" init -q -b main . && g -C "$P" commit -q --allow-empty -m init
  OUT="$(cd "$P" && bash "$S/bin/harness" init --source "$S" 2>&1)" || { errors+=("git でない source から init できない"); return; }
  [ "$(git -C "$P" config core.hooksPath)" = ".githooks" ] || errors+=("前提が崩れた: core.hooksPath が設定されていない")
  g -C "$P" add -A
  OUT="$(g -C "$P" commit -q -m harness 2>&1)"; CODE=$?
  [ "$CODE" = 0 ] || errors+=("git でない source から導入したプロジェクトでコミットが止まった")
}
L17; ok_or_fail "L17: git でない source から導入しても、pre-commit はコミットを止めない（版を比べない）"

# ---------------------------------------------------------------- L18: linked worktree の install は払い出しの事故を言う
# worktree が古い分岐点で払い出された（14 / 25 コミット遅れ。learnings 2026-09-18）ことに、実装役が手で
# merge-base を叩くまで気付けなかった。install の最後に、main worktree のブランチより遅れていることと、
# install の後に作業ツリーへ残った差分を言う（決定 0017）。install 自体は成功なので終了コードは 0 のまま。
L18() {
  local C="$WORK/l18" W="$WORK/l18-wt" W2="$WORK/l18-wt2"
  cp -a "$BASE" "$C"
  printf '%s\n' "$SRC" >"$C/.harness/source.local"
  g -C "$C" worktree add -q "$W" -b l18-old >/dev/null 2>&1 || { errors+=("worktree を作れない"); return; }
  g -C "$C" commit -q --no-verify --allow-empty -m a && g -C "$C" commit -q --no-verify --allow-empty -m b
  OUT="$(cd "$W" && bash "$SRC/bin/harness" install 2>&1)"; CODE=$?
  [ "$CODE" = 0 ] || errors+=("遅れた worktree で install の終了コードが ${CODE}")
  printf '%s\n' "$OUT" | grep -q 'main より 2 コミット遅れている' || errors+=("遅れ（main より 2 コミット）を言わない")
  printf '%s\n' "$OUT" | grep -qF 'git merge --ff-only main' || errors+=("自分のコミットが無いのに ff の直し方を出さない")
  # 自分のコミットがあれば ff は勧めない
  g -C "$W" commit -q --no-verify --allow-empty -m own
  OUT="$(cd "$W" && bash "$SRC/bin/harness" install 2>&1)"
  printf '%s\n' "$OUT" | grep -qF 'git merge --ff-only' && errors+=("自分のコミットがあるのに ff を勧めた")
  printf '%s\n' "$OUT" | grep -q 'main に無いコミットが 1 件' || errors+=("自分のコミットの件数を言わない")
  # 追いついている worktree では何も言わない。差分があればそれは言う
  g -C "$C" worktree add -q "$W2" -b l18-new >/dev/null 2>&1 || { errors+=("2 本目の worktree を作れない"); return; }
  OUT="$(cd "$W2" && bash "$SRC/bin/harness" install 2>&1)"
  printf '%s\n' "$OUT" | grep -q '注意:' && errors+=("追いついていて差分も無い worktree で注意を出した")
  : >"$W2/stray.txt"
  OUT="$(cd "$W2" && bash "$SRC/bin/harness" install 2>&1)"
  printf '%s\n' "$OUT" | grep -q 'stray.txt' || errors+=("install の後の差分（stray.txt）を言わない")
  # main worktree では言わない（差分があっても）
  : >"$C/stray.txt"
  OUT="$(cd "$C" && bash "$SRC/bin/harness" install 2>&1)"
  printf '%s\n' "$OUT" | grep -q '注意:' && errors+=("main worktree で注意を出した")
  return 0
}
L18; ok_or_fail "L18: linked worktree の install は、main worktree のブランチより遅れていることと残った差分を言う"

# ---------------------------------------------------------------- L19: 配布物の無い linked worktree は main worktree から写す
# 外部の worktree 管理ツールが worktree を作って agent をすぐ起動すると、配布物（スキル・CLI・push の関門）が
# 無いまま始まる。SessionStart の案内は model の文脈に入るだけで、最初の指示が別の作業だと読まれなかった
# （導入先、2026-12-06）。main worktree に同じ版が入っていれば、ネットワークに出ずに写す（決定 0019）。
L19() {
  local C="$WORK/l19" W="$WORK/l19-wt" W2="$WORK/l19-wt2" W3="$WORK/l19-wt3" W4="$WORK/l19-wt4" W5="$WORK/l19-wt5"
  local pin cmd keep
  # main worktree は、固定した版を install 済みのもの（BASE は L5 で manifest だけ進んでいるので、clone して install する）
  clone_base "$C"
  (cd "$C" && HARNESS_SOURCE="$SRC" bash "$SRC/bin/harness" install) >/dev/null 2>&1 || { errors+=("main の install に失敗した"); return; }
  pin="$(sed -n 's/^  "source_commit": *"\(.*\)",\{0,1\}$/\1/p' "$C/.harness/manifest.json")"
  g -C "$C" worktree add -q "$W" -b l19 >/dev/null 2>&1 || { errors+=("worktree を作れない"); return; }
  [ ! -f "$W/.harness/bin/harness" ] || errors+=("前提が崩れた: worktree に CLI がある")
  # source は解決しない（存在しない source を指しても写せる = ネットワークにも出ない）
  OUT="$(cd "$W" && HARNESS_SOURCE="$WORK/nowhere" bash "$C/.harness/bin/harness" bootstrap 2>"$WORK/l19.err")"; CODE=$?
  [ "$CODE" = 0 ] || errors+=("bootstrap の終了コードが ${CODE}: $(cat "$WORK/l19.err")")
  [ -f "$W/.harness/bin/harness" ] || errors+=("bootstrap が写さなかった。出力: ${OUT} / stderr: $(cat "$WORK/l19.err")")
  local f
  for f in .harness/bin/harness .harness/scripts/session-start.sh .harness/scripts/push-gate.sh \
           .claude/skills/session-catchup/SKILL.md .agents/skills/session-catchup/SKILL.md .claude/agents/implementer.md; do
    [ -f "$W/$f" ] || errors+=("写っていない: $f")
  done
  [ -x "$C/.harness/bin/harness" ] && { [ -x "$W/.harness/bin/harness" ] || errors+=("実行ビットが写っていない"); }
  [ "$(tr -d '\r\n' <"$W/.harness/installed" 2>/dev/null)" = "$pin" ] || errors+=(".harness/installed が固定した版になっていない")
  [ -z "$(git -C "$W" status --porcelain)" ] || errors+=("写した後に差分がある: $(git -C "$W" status --porcelain | tr '\n' ' ')")
  printf '%s\n' "$OUT" | grep -q '"reloadSkills": *true' || errors+=("reloadSkills を出さない")
  printf '%s\n' "$OUT" | grep -q '"systemMessage"' || errors+=("利用者に見える systemMessage を出さない")
  if command -v node >/dev/null 2>&1; then
    printf '%s' "$OUT" | node -e 'JSON.parse(require("fs").readFileSync(0,"utf8"))' 2>/dev/null || errors+=("出力が JSON として読めない: $OUT")
  fi
  keep="$(cat "$C/.harness/scripts/gc.sh")"
  printf '# local edit\n' >>"$C/.harness/scripts/gc.sh"
  # main 側で手直しされた（drift）ファイルがあれば写さず、固定したバージョンを source から install する（決定 0022）
  g -C "$C" worktree add -q "$W2" -b l19-2 >/dev/null 2>&1
  OUT="$(cd "$W2" && HARNESS_SOURCE="$SRC" bash "$C/.harness/bin/harness" bootstrap 2>"$WORK/l19.err")"; CODE=$?
  [ "$CODE" = 0 ] || errors+=("drift のとき bootstrap が非 0（${CODE}）")
  [ -f "$W2/.harness/bin/harness" ] || errors+=("drift のとき固定バージョンを install しなかった: $OUT")
  grep -q '# local edit' "$W2/.harness/scripts/gc.sh" 2>/dev/null && errors+=("main で手直ししたファイルを写した")
  printf '%s\n' "$OUT" | grep -q 'gc.sh' || errors+=("drift したファイルの名前を言わない")
  printf '%s\n' "$OUT" | grep -q '"reloadSkills": *true' || errors+=("install したのに reloadSkills を出さない")
  printf '%s\n' "$keep" >"$C/.harness/scripts/gc.sh"
  # main に入っているバージョンが違えば、この worktree の固定バージョン（分岐元の commit のもの）を install する。
  # worktree 管理ツールは main worktree のブランチではなく origin/main などから切る（決定 0022）
  cp "$C/.harness/installed" "$WORK/l19.installed"; printf 'deadbeef\n' >"$C/.harness/installed"
  g -C "$C" worktree add -q "$W3" -b l19-3 >/dev/null 2>&1
  OUT="$(cd "$W3" && HARNESS_SOURCE="$SRC" bash "$C/.harness/bin/harness" bootstrap 2>"$WORK/l19.err")"; CODE=$?
  [ "$CODE" = 0 ] || errors+=("バージョン違いのとき bootstrap が非 0（${CODE}）")
  [ -f "$W3/.harness/bin/harness" ] || errors+=("バージョン違いのとき固定バージョンを install しなかった: $OUT / $(cat "$WORK/l19.err")")
  [ "$(tr -d '\r\n' <"$W3/.harness/installed" 2>/dev/null)" = "$pin" ] || errors+=("worktree に入ったのが固定バージョンでない")
  [ -z "$(git -C "$W3" status --porcelain)" ] || errors+=("install した後に差分がある: $(git -C "$W3" status --porcelain | tr '\n' ' ')")
  printf '%s\n' "$OUT" | grep -q 'deadbeef' || errors+=("main に入っているバージョンを言わない")
  if command -v node >/dev/null 2>&1; then
    printf '%s' "$OUT" | node -e 'JSON.parse(require("fs").readFileSync(0,"utf8"))' 2>/dev/null || errors+=("install したときの出力が JSON として読めない: $OUT")
  fi
  # install もできなければ（source に届かない）、main の CLI での install を案内する。curl は勧めない
  local W8="$WORK/l19-wt8"
  g -C "$C" worktree add -q "$W8" -b l19-8 >/dev/null 2>&1
  OUT="$(cd "$W8" && HARNESS_SOURCE="$WORK/nowhere" bash "$C/.harness/bin/harness" bootstrap 2>/dev/null)"; CODE=$?
  [ "$CODE" = 0 ] || errors+=("install に失敗したとき bootstrap が非 0（${CODE}）")
  [ ! -f "$W8/.harness/bin/harness" ] || errors+=("source に届かないのに CLI がある")
  printf '%s\n' "$OUT" | grep -q 'install にも失敗' || errors+=("install に失敗したことを言わない: $OUT")
  printf '%s\n' "$OUT" | norm_paths | grep -qF "$C/.harness/bin/harness\\\" install" || errors+=("main の CLI での install を案内しない: $OUT")
  printf '%s\n' "$OUT" | grep -q 'curl' && errors+=("curl を勧めた: $OUT")
  cp "$WORK/l19.installed" "$C/.harness/installed"
  # main で CLAUDE.md を直してあっても（コミットされるファイル。update が雛形に入れ替えることもある）写す。
  # worktree の CLAUDE.md は checkout したものを残す（2.5.0 まで、main との食い違いで全部止まっていた）
  local W6="$WORK/l19-wt6" keep
  g -C "$C" worktree add -q "$W6" -b l19-6 >/dev/null 2>&1
  keep="$(cat "$C/CLAUDE.md")"
  printf '\n# project note on main\n' >>"$C/CLAUDE.md"
  OUT="$(cd "$W6" && bash "$C/.harness/bin/harness" bootstrap 2>&1)"
  [ -f "$W6/.harness/bin/harness" ] || errors+=("main の CLAUDE.md が違うと写さない: $OUT")
  grep -q 'project note on main' "$W6/CLAUDE.md" && errors+=("worktree の CLAUDE.md を main の中身で上書きした")
  [ -z "$(git -C "$W6" status --porcelain)" ] || errors+=("CLAUDE.md の件で写した後に差分がある: $(git -C "$W6" status --porcelain | tr '\n' ' ')")
  printf '%s\n' "$keep" >"$C/CLAUDE.md"
  # CLAUDE.md をコミットしていない導入先では、worktree に無いので main のものを写す
  local W7="$WORK/l19-wt7"
  g -C "$C" worktree add -q "$W7" -b l19-7 >/dev/null 2>&1
  rm -f "$W7/CLAUDE.md"
  OUT="$(cd "$W7" && bash "$C/.harness/bin/harness" bootstrap 2>&1)"
  cmp -s "$C/CLAUDE.md" "$W7/CLAUDE.md" || errors+=("worktree に CLAUDE.md が無いのに main から写さない: $OUT")
  # main worktree そのものでは使えない
  OUT="$(cd "$C" && bash "$C/.harness/bin/harness" bootstrap 2>&1)"; CODE=$?
  [ "$CODE" != 0 ] || errors+=("main worktree で bootstrap が成功した")
  # コミットされている .claude/settings.json の SessionStart が、写して JSON を返す
  if command -v node >/dev/null 2>&1; then
    cmd="$(node -e 'const s=require(process.argv[1]);const h=s.hooks.SessionStart.flatMap(e=>e.hooks).find(h=>h.command.includes(".harness/"));console.log(h?h.command:"")' "$C/.claude/settings.json")"
    g -C "$C" worktree add -q "$W4" -b l19-4 >/dev/null 2>&1
    OUT="$(cd "$W4" && CLAUDE_PROJECT_DIR="$W4" bash -c "$cmd" 2>/dev/null)"; CODE=$?
    [ "$CODE" = 0 ] || errors+=("SessionStart のコマンドが非 0（${CODE}）")
    [ -f "$W4/.claude/skills/session-catchup/SKILL.md" ] || errors+=("SessionStart がスキルを写していない")
    printf '%s' "$OUT" | node -e 'JSON.parse(require("fs").readFileSync(0,"utf8"))' 2>/dev/null || errors+=("SessionStart の出力が JSON として読めない: $OUT")
    # main に CLI が無ければ、利用者にも見える案内（JSON）を出す
    mv "$C/.harness/bin/harness" "$WORK/l19.cli"
    g -C "$C" worktree add -q "$W5" -b l19-5 >/dev/null 2>&1
    OUT="$(cd "$W5" && CLAUDE_PROJECT_DIR="$W5" bash -c "$cmd" 2>/dev/null)"
    printf '%s' "$OUT" | node -e 'const j=JSON.parse(require("fs").readFileSync(0,"utf8"));if(!/install/.test(j.systemMessage))process.exit(1)' 2>/dev/null ||
      errors+=("main に CLI が無いとき、systemMessage で install を案内しない: $OUT")
    mv "$WORK/l19.cli" "$C/.harness/bin/harness"
  fi
  return 0
}
L19; ok_or_fail "L19: 配布物の無い linked worktree は、同じバージョンが入った main worktree から写し、写せなければ固定バージョンを install する"

# ---------------------------------------------------------------- L20: キャッシュに固定 commit があれば fetch しない
# bootstrap が SessionStart hook から install を呼ぶので、ネットワークに出ずに終わらせたい（決定 0022）。
# 固定 commit は動かないので、キャッシュにあれば取り直す意味が無い。
L20() {
  local R="$WORK/l20.git" C="$WORK/l20" C2="$WORK/l20-2" url
  git clone -q --bare "$SRC" "$R" || { errors+=("bare を作れない"); return; }
  url="file://$R"
  clone_base "$C"
  (cd "$C" && HARNESS_SOURCE="$url" bash "$SRC/bin/harness" install) >/dev/null 2>"$WORK/l20.err" ||
    { errors+=("1 回目の install に失敗した: $(cat "$WORK/l20.err")"); return; }
  # source に届かなくしても、キャッシュにある固定 commit で入る
  mv "$R" "$R.gone"
  clone_base "$C2"
  OUT="$(cd "$C2" && HARNESS_SOURCE="$url" bash "$SRC/bin/harness" install 2>&1)"; CODE=$?
  [ "$CODE" = 0 ] || errors+=("キャッシュに固定 commit があるのに fetch しようとして失敗した: $OUT")
  [ -f "$C2/.harness/bin/harness" ] || errors+=("キャッシュから入らなかった")
  mv "$R.gone" "$R"
  return 0
}
L20; ok_or_fail "L20: source のキャッシュに固定 commit があれば、install は fetch しない"

# ---------------------------------------------------------------- L21: deny から ask へ移した項目（2.14.0）
L21() {
  local C="$WORK/l21"
  command -v node >/dev/null 2>&1 || return 0
  cp -a "$BASE" "$C"
  # 2.13.0 までの断片が足した deny と、プロジェクトが自分で書いた deny がある状態
  node -e 'const fs=require("fs"),f=process.argv[1],s=JSON.parse(fs.readFileSync(f,"utf8"));s.permissions.deny=["Bash(git push --force*)","Bash(git reset --hard*)","Bash(git branch -D*)","Bash(rm -rf /*)"];delete s.permissions.ask;fs.writeFileSync(f,JSON.stringify(s,null,2))' "$C/.claude/settings.json"
  (cd "$C" && HARNESS_SOURCE="$SRC" bash .harness/bin/harness update) >/dev/null 2>&1
  node -e '
    const s=require(process.argv[1]),p=s.permissions||{},d=p.deny||[],a=p.ask||[],e=[];
    for (const x of ["Bash(git reset --hard*)","Bash(git branch -D*)"]) { if (d.includes(x)) e.push("deny に残った: "+x); if (!a.includes(x)) e.push("ask に無い: "+x); }
    for (const x of ["Bash(git push --force*)","Bash(git push -f*)","Bash(gh repo delete*)","Bash(rm -rf /*)"]) if (!d.includes(x)) e.push("deny から消えた: "+x);
    if (e.length) { console.log(e.join("; ")); process.exit(1); }' "$C/.claude/settings.json" >"$WORK/l21.out" ||
    errors+=("$(cat "$WORK/l21.out")")
}
L21; ok_or_fail "L21: update は git reset --hard と git branch -D を deny から ask へ移し、force push とプロジェクトの deny は残す"

# ---------------------------------------------------------------- L22: Codex の hooks.json の _harness（2.14.1）
# 2.14.0 で入れた導入先が update で直ること。手で同じ修正を当てていた導入先（status が modified=1）も、
# update で衝突にも restore にもならず modified=0 に戻ること。
L22() {
  local S="$WORK/src22" A="$WORK/l22a" B="$WORK/l22b" st
  mkdir -p "$S" && cp -R "$REPO/harness" "$REPO/bin" "$REPO/VERSION" "$REPO/CHANGELOG.md" "$S/" || { errors+=("source の準備に失敗"); return; }
  sed -i.bak 's/"description":/"_harness":/' "$S/harness/adapters/codex/hooks.json" && rm -f "$S/harness/adapters/codex/hooks.json.bak"
  g -C "$S" init -q -b main . && g -C "$S" add -A && g -C "$S" commit -q -m old || { errors+=("old の commit に失敗"); return; }
  for C in "$A" "$B"; do
    mkdir -p "$C" && g -C "$C" init -q -b main . && g -C "$C" commit -q --allow-empty -m init &&
      (cd "$C" && bash "$S/bin/harness" init --source "$S") >/dev/null 2>&1 || { errors+=("$C の init に失敗"); return; }
    grep -q '"_harness"' "$C/.codex/hooks.json" || { errors+=("前提: old の source が _harness を配っていない"); return; }
  done
  cp "$REPO/harness/adapters/codex/hooks.json" "$S/harness/adapters/codex/hooks.json"
  g -C "$S" commit -q -am new
  # B は導入先で先に手で直した状態（配布元の修正と同じ内容）
  cp "$REPO/harness/adapters/codex/hooks.json" "$B/.codex/hooks.json"
  st="$(cd "$B" && HARNESS_SOURCE="$S" bash .harness/bin/harness status 2>&1)"
  printf '%s\n' "$st" | grep -q 'modified=1 ' || errors+=("前提: 手で直した B の status が modified=1 になっていない")
  for C in "$A" "$B"; do
    OUT="$(cd "$C" && HARNESS_SOURCE="$S" bash .harness/bin/harness update 2>&1)"; CODE=$?
    [ "$CODE" = 0 ] || errors+=("$(basename "$C"): update の終了コード $CODE")
    cmp -s "$C/.codex/hooks.json" "$REPO/harness/adapters/codex/hooks.json" ||
      errors+=("$(basename "$C"): update 後の .codex/hooks.json が新しい正本と一致しない")
    printf '%s\n' "$OUT" | grep -qE 'CONFLICT .codex/hooks.json|restore .codex/hooks.json' &&
      errors+=("$(basename "$C"): .codex/hooks.json が衝突か restore になった")
    st="$(cd "$C" && HARNESS_SOURCE="$S" bash .harness/bin/harness status 2>&1)"
    printf '%s\n' "$st" | grep -q 'modified=0 missing=0' || errors+=("$(basename "$C"): update 後の status が modified=0 missing=0 でない")
    (cd "$C" && CODEX_HOME="$WORK/no-codex" bash .harness/bin/harness doctor 2>&1) | grep -q 'hooks.json を読めない' &&
      errors+=("$(basename "$C"): update 後も doctor が hooks.json を読めないと言う")
  done
}
L22; ok_or_fail "L22: 2.14.0 の _harness 入り .codex/hooks.json は update で直り、手で直していた導入先も modified=0 に戻る"

# ---------------------------------------------------------------- L23: 既存の導入先への pre-push（決定 0028）
# pre-push を配る前のバージョンの導入先を模す: ファイルも manifest の行も無い。update で入り、自前のフックは残す。
L23() {
  local C="$WORK/l23" D="$WORK/l23-own" p
  for p in "$C" "$D"; do
    clone_base "$p"
    g -C "$p" rm -q .githooks/pre-push
    grep -v '"path":".githooks/pre-push"' "$p/.harness/manifest.json" >"$p/m.tmp" && cat "$p/m.tmp" >"$p/.harness/manifest.json" && rm "$p/m.tmp"
  done
  mkdir -p "$D/.githooks"; printf '#!/bin/sh\necho own\n' >"$D/.githooks/pre-push"
  OUT="$(cd "$C" && HARNESS_SOURCE="$SRC" bash "$SRC/bin/harness" update 2>&1)" || errors+=("update に失敗した")
  [ -x "$C/.githooks/pre-push" ] || errors+=("update が実行できる pre-push を入れていない")
  git -C "$C" check-ignore -q .githooks/pre-push && errors+=("pre-push が ignore されている")
  OUT="$(cd "$D" && HARNESS_SOURCE="$SRC" bash "$SRC/bin/harness" update 2>&1)" || errors+=("own: update に失敗した")
  grep -q '^echo own$' "$D/.githooks/pre-push" || errors+=("own: 自前の pre-push を上書きした")
  printf '%s\n' "$OUT" | grep -q 'keep  \.githooks/pre-push' || errors+=("own: 関門が動いていないことを言わない")
}
L23; ok_or_fail "L23: 既存の導入先には update で pre-push が入り、自前の pre-push は残して関門が動いていないと言う"

echo
echo "tests/lockfile.sh: pass=$passed fail=$failed"
[ "$failed" = 0 ] || { printf '  failed: %s\n' "${failed_names[@]}"; exit 1; }
