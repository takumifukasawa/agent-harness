#!/usr/bin/env bash
# tests/push-gate.sh — harness/adapters/claude/push-gate.sh（push 前のレビューの関門）の
# シナリオテスト（このリポジトリ専用。ペイロードではない。決定 0014）
#
# 使い方:  bash tests/push-gate.sh
# 終了コード: 全シナリオ pass で 0、1 つでも落ちれば 1。
#
# 使い捨ての bare リポジトリと clone を作り、hook に Claude Code と同じ形の JSON を渡す。
# 印は `push-gate.sh --stamp` で付ける。jq が無い経路も見る。
set -u

REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
GATE="$REPO/harness/adapters/claude/push-gate.sh"
WORK="$(mktemp -d)" || { echo "tests/push-gate.sh: mktemp -d に失敗した"; exit 2; }
trap 'rm -rf "$WORK"' EXIT INT TERM

passed=0; failed=0
failed_names=()

g() { git -c user.email=t@t -c user.name=t "$@"; }
jstr() { local s="${1//\\/\\\\}"; s="${s//\"/\\\"}"; s="${s//$'\n'/\\n}"; printf '"%s"' "$s"; }

run_gate() { # <コマンド> [nojq]  → 出力を OUT に（cwd は ${W}）
  local payload; payload="{\"tool_name\":\"Bash\",\"tool_input\":{\"command\":$(jstr "$1")}}"
  if [ "${2:-}" = nojq ]; then
    OUT="$(printf '%s' "$payload" | (cd "$W" && PATH="$NOJQ_BIN" bash "$GATE") 2>&1)"
  else
    OUT="$(printf '%s' "$payload" | (cd "$W" && bash "$GATE") 2>&1)"
  fi
}
expect() { # <名前> <deny|allow> [出力に含む正規表現]
  local got=allow
  printf '%s' "$OUT" | grep -q '"permissionDecision":"deny"' && got=deny
  if [ "$got" = "$2" ] && { [ -z "${3:-}" ] || printf '%s' "$OUT" | grep -qE "$3"; }; then
    passed=$((passed + 1)); echo "PASS  $1"
  else
    failed=$((failed + 1)); failed_names+=("$1"); echo "FAIL  $1（期待 $2 / 実際 ${got}）"; printf '%s\n' "$OUT" | sed 's/^/      | /'
  fi
}
stamp() { (cd "$W" && bash "$GATE" --stamp "$@") >/dev/null 2>&1; }

# jq を外した PATH（jq のあるディレクトリには git なども居るので、jq 以外をリンクした置き場を作る）
NOJQ_BIN="$WORK/nojq-bin"; mkdir -p "$NOJQ_BIN"
for c in bash git sed awk tr cat date mkdir printf grep cut env sort wc pwd; do
  p="$(command -v "$c" 2>/dev/null)" && [ -n "$p" ] && [ -x "$p" ] && ln -sf "$p" "$NOJQ_BIN/$c"
  # Git Bash の ln -s は既定でコピーになる。コピーした exe は msys-2.0.dll などが隣に無いと起動できず、
  # この PATH では sed も git も黙って動かなかった（P22 が Windows でだけ落ちていた。2026-12-10）。依存する DLL も写す
  if [ -n "${p:-}" ] && [ -f "$NOJQ_BIN/$c" ] && [ ! -L "$NOJQ_BIN/$c" ] && command -v ldd >/dev/null 2>&1; then
    ldd "$p" 2>/dev/null | sed -n 's/.*=> \(\/[^ ]*\.dll\) .*/\1/p' | grep -vi '^/c/windows/' |
      while IFS= read -r dll; do [ -f "$NOJQ_BIN/${dll##*/}" ] || cp "$dll" "$NOJQ_BIN/"; done
  fi
done

# 使い捨ての origin と clone（push 済みのコミットが 1 つある状態）
g init -q -b main --bare "$WORK/o.git" && g clone -q "$WORK/o.git" "$WORK/w" 2>/dev/null
W="$WORK/w"
printf 'a\n' >"$W/a.sh" && g -C "$W" add a.sh && g -C "$W" commit -q -m base && g -C "$W" push -q origin main
mkdir -p "$WORK/other"   # git でないディレクトリ

# ---------------------------------------------------------------- シナリオ
run_gate "git status";                     expect "P1: push でないコマンドは通す" allow
run_gate "git push";                       expect "P2: push していないコミットが無ければ通す" allow

printf 'b\n' >>"$W/a.sh" && g -C "$W" commit -q -am src
run_gate "git push"
expect "P3: 印の無い先端があれば止め、レビューと印の付け方を言う" deny 'まだレビューされていない.*--stamp'

stamp
run_gate "git push origin main";           expect "P4: 印を付けたら通す" allow

printf 'c\n' >>"$W/a.sh" && g -C "$W" commit -q -am more
run_gate "git push"
expect "P5: 印の後にコミットを足すと、印は効かなくなる" deny 'まだレビューされていない'
stamp

g -C "$W" commit -q --amend -m more-amended
run_gate "git push"
expect "P6: push していないコミットを書き換えると、印は効かなくなる" deny 'まだレビューされていない'
stamp

g -C "$W" branch -q side && g -C "$W" checkout -q side && printf 'd\n' >>"$W/a.sh" && g -C "$W" commit -q -am side &&
  g -C "$W" checkout -q main
run_gate "git push origin side"
expect "P7: HEAD 以外のブランチにある印の無いコミットも見る" deny 'まだレビューされていない'
stamp

run_gate "git push --dry-run; git push"
expect "P8: dry-run と本物の push が混ざれば、本物として関門を通す（印があるので通る）" allow
printf 'e\n' >>"$W/a.sh" && g -C "$W" commit -q -am e
run_gate "git push --dry-run; git push";   expect "P9: dry-run と本物の push が混ざり、印が無ければ止める" deny 'まだレビューされていない'
run_gate "git push --dry-run";             expect "P10: すべて dry-run なら通す" allow

run_gate "git commit -m z && git push"
expect "P11: commit と push が同じコマンドなら止める（hook は実行前に走る）" deny '同じコマンド'
run_gate "git pull && git push";           expect "P12: pull と push が同じコマンドでも止める" deny '同じコマンド'

run_gate "git -C . push";                  expect "P13: git -C を追って push 先を決める" deny 'まだレビューされていない'
run_gate "cd $WORK/other && git -C $W push"
expect "P14: cd の後の git -C（絶対パス）も追う" deny 'まだレビューされていない'
run_gate "cd $WORK/other; git push"
expect "P15: cd で git でない場所へ移ってからの push は、このリポジトリの関門にかけない" allow

run_gate 'git push $(echo origin) main';   expect "P16: 展開を含む push は止める" deny '展開'
run_gate "echo origin | xargs git push";   expect "P17: xargs を通した push は止める" deny 'xargs'
run_gate "git --git-dir=$W/.git push";     expect "P18: --git-dir を付けた push は止める" deny 'git-dir'
g -C "$W" config alias.p push
run_gate "git p origin main";              expect "P19: git の alias（p = push）は展開して見る" deny 'まだレビューされていない'

run_gate "cat > notes.md <<'EOF'
git push origin main
EOF"
expect "P20: ヒアドキュメントの中の git push はコマンドとして見ない" allow
run_gate "bash .harness/scripts/push-gate.sh --stamp"
expect "P21: 印を付けるコマンド自体は通す（push の語を含むが push ではない）" allow

run_gate "git push" nojq;                  expect "P22: jq が無くても同じに判定する" deny 'まだレビューされていない'
run_gate 'echo "未 push の件数: $(git -C . rev-list --count HEAD)"'
expect "P32: push ではないコマンドは、git と push の文字と展開を含んでも止めない" allow
run_gate 'git $(echo push) origin';        expect "P33: git のサブコマンドが展開なら止める" deny '展開'

# ---- 2026-10-16 のレビューの指摘（素通りする形）----
run_gate "bc <<<foo
git push origin HEAD"
expect "P23: ヒアストリング（<<<）の後ろの push も見る" deny 'まだレビューされていない'
run_gate 'echo "a <<EOF"
git push origin HEAD'
expect "P24: 閉じの行が無い <<EOF（引用符の中など）の後ろの push も見る" deny 'まだレビューされていない'
run_gate "git push origin HEAD # -n";      expect "P25: コメントの -n を dry-run と見ない" deny 'まだレビューされていない'
run_gate "git -C
git push"
expect "P26: git -C の後ろに語が無くても止まる（無限ループで timeout になり素通りしない）" deny 'git -C'
run_gate "git subtree push --prefix=x origin main"; expect "P27: git subtree push も push として見る" deny 'まだレビューされていない'
run_gate "git -c alias.q=push q origin";   expect "P28: git -c alias.* は止める" deny 'alias'
run_gate "export GIT_DIR=$W/.git; git push"; expect "P29: export GIT_DIR の後の push は止める" deny 'GIT_DIR'
stamp
g -C "$W" checkout -q --detach && printf 'f\n' >>"$W/a.sh" && g -C "$W" commit -q -am detached
run_gate "git push origin HEAD:main";      expect "P30: detached HEAD のコミットも見る" deny 'まだレビューされていない'
g -C "$W" checkout -q main
printf 'g\n' >>"$W/a.sh" && g -C "$W" commit -q -am g
OUT="$(printf '{"tool_name":"Bash","tool_input":{"command":"git push"},"cwd":"%s"}' "$W" | (cd "$WORK/other" && bash "$GATE") 2>&1)"
expect "P31: hook の pwd が別の場所でも、payload の cwd のリポジトリを見る" deny 'まだレビューされていない'

# ---- 1.5.0: claude.ai のリンク（セッション・artifact）を push させない ----
# このファイル自体にリンクの文字列を書かない（このリポジトリの push で止まるので、組み立てる）
HOST="claude.ai"
stamp_out() { STAMP_OUT="$( (cd "$W" && bash "$GATE" --stamp "$@") 2>&1)"; STAMP_RC=$?; }
g -C "$W" checkout -q -B main origin/main 2>/dev/null; g -C "$W" reset -q --hard origin/main
for b in $(g -C "$W" for-each-ref --format='%(refname:short)' refs/heads | grep -v '^main$'); do g -C "$W" branch -q -D "$b"; done
printf 'h\n' >>"$W/a.sh" && g -C "$W" commit -q -am "feat: x

Claude-Session: https://$HOST/code/session_01AbCdEfGh"
stamp_out
[ "$STAMP_RC" -ne 0 ] && printf '%s' "$STAMP_OUT" | grep -q 'session_01AbCdEfGh' \
  && { passed=$((passed + 1)); echo "PASS  P34: メッセージにセッションの URL があれば --stamp は印を付けない"; } \
  || { failed=$((failed + 1)); failed_names+=("P34"); echo "FAIL  P34"; printf '%s\n' "$STAMP_OUT" | sed 's/^/      | /'; }
run_gate "git push";                       expect "P35: 印が無ければ従来どおり止める" deny 'まだレビューされていない'
printf '%s\t%s\n' "$(g -C "$W" rev-parse HEAD)" now >>"$W/.git/harness-push-reviewed"   # 古い版の印・手で書いた印
run_gate "git push";                       expect "P36: 印があってもメッセージのリンクで止め、外し方を言う" deny 'claude.ai のリンク.*amend'
g -C "$W" commit -q --amend -m "feat: x

Co-Authored-By: someone <noreply@example.com>"
printf 'See https://%s/code/artifact/0a1b2c3d-4e5f\n' "$HOST" >"$W/note.md" && g -C "$W" add note.md && g -C "$W" commit -q -m note
stamp_out
[ "$STAMP_RC" -ne 0 ] && printf '%s' "$STAMP_OUT" | grep -q '追加行: .*artifact/0a1b2c3d' \
  && { passed=$((passed + 1)); echo "PASS  P37: 差分の追加行に artifact の URL があれば --stamp は印を付けない"; } \
  || { failed=$((failed + 1)); failed_names+=("P37"); echo "FAIL  P37"; printf '%s\n' "$STAMP_OUT" | sed 's/^/      | /'; }
printf 'Artifact: https://%s/code/artifact/{uuid}\n' "$HOST" >"$W/note.md" && g -C "$W" commit -q --amend -am note
stamp_out
[ "$STAMP_RC" -eq 0 ] && { passed=$((passed + 1)); echo "PASS  P38: {uuid} のような置き場の書き方と Co-Authored-By は通す"; } \
  || { failed=$((failed + 1)); failed_names+=("P38"); echo "FAIL  P38"; printf '%s\n' "$STAMP_OUT" | sed 's/^/      | /'; }
run_gate "git push";                       expect "P39: リンクを外して印を付ければ通す" allow
run_gate "git push" nojq;                  expect "P40: jq が無くても通す" allow

# ---- 1.8.0: ハーネスを入れたリポジトリでは、push する先端でフルの検査が通った記録を求める ----
mkdir -p "$W/.harness" && printf '%s\n' 'check "all" "true"' >"$W/.harness/checks.sh"   # 追跡しない（検査の登録として置くだけ）
run_gate "git push";                       expect "P45: checks.sh に on を書いた検査が無ければ、フルの検査を求めない（1.9.0）" allow
printf '%s\n' 'check "all" "true"' 'check fast on "src/" "src" "true"' >"$W/.harness/checks.sh"
run_gate "git push";                       expect "P59: on があっても、PUSH_FULL_CHECK を書かなければフルの検査を求めない（2.8.0 の既定）" allow
g -C "$W" config harness.pushRequiresCheck true
run_gate "git push";                       expect "P60: git config harness.pushRequiresCheck true なら checks.sh に書かなくても求める" deny 'フルの検査が通っていない'
g -C "$W" config --unset harness.pushRequiresCheck
printf '%s\n' 'PUSH_FULL_CHECK=always' 'check "all" "true"' 'check fast on "src/" "src" "true"' >"$W/.harness/checks.sh"
run_gate "git push";                       expect "P41: PUSH_FULL_CHECK=always で on を書いた検査があれば、印があってもフルの検査の記録が無ければ止め、--full を言う" deny 'フルの検査が通っていない.*check --full'
printf '%s\t%s\n' "$(g -C "$W" rev-parse 'HEAD^{tree}')" now >>"$W/.git/harness-check-passed"
run_gate "git push";                       expect "P42: 先端の中身（ツリー）にフルの検査の記録があれば通す" allow
g -C "$W" commit -q --amend -m "i: メッセージだけ直す" && stamp
run_gate "git push";                       expect "P42b: メッセージだけ直したコミットは、中身が同じなので記録が効く" allow
printf 'i\n' >>"$W/a.sh" && g -C "$W" commit -q -am i && stamp
run_gate "git push";                       expect "P43: 記録の後に中身を変えたコミットを足すと、記録は効かなくなる" deny 'フルの検査が通っていない'
g -C "$W" config harness.pushRequiresCheck false
run_gate "git push";                       expect "P44: git config harness.pushRequiresCheck false なら PUSH_FULL_CHECK=always より優先して求めない" allow
g -C "$W" config --unset harness.pushRequiresCheck

# ---- PUSH_FULL_CHECK=base: 基点のブランチへの push のときだけ記録を求める（決定 0045）----
BASE_CHECKS() { printf '%s\n' 'PUSH_FULL_CHECK=base' "$@" 'check on "src/" "src" "true"' >"$W/.harness/checks.sh"; }
BASE_CHECKS
run_gate "git push origin HEAD:work";      expect "P70: base なら、作業ブランチへの push には求めない" allow
run_gate "git push origin HEAD:main";      expect "P71: base でも、既定ブランチへの push には求める" deny 'フルの検査が通っていない'
run_gate "git push origin HEAD:refs/heads/main"; expect "P72: refs/heads/ を付けた書き方も基点とみなす" deny 'フルの検査が通っていない'
run_gate "git push";                       expect "P73: refspec の無い push は今のブランチ（main）で決める" deny 'フルの検査が通っていない'
run_gate "git push --all";                 expect "P74: push 先を決められなければ求める" deny
BASE_CHECKS 'PUSH_BASES="trunk stage4"'
run_gate "git push origin HEAD:stage4";    expect "P75: PUSH_BASES のブランチへの push には求める" deny 'フルの検査が通っていない'
run_gate "git push origin HEAD:main";      expect "P76: PUSH_BASES に無いブランチへの push には求めない" allow
run_gate "git push origin HEAD:work HEAD:trunk"; expect "P77: 1 つでも基点があれば求める" deny 'フルの検査が通っていない'

# ---- 1.9.1: 関門は push するものだけを見る（worktree を共有する別の作業場のブランチで止めない）----
rm -rf "$W/.harness"
stamp
g -C "$W" worktree add -q -b wt "$WORK/wt" main 2>/dev/null
printf 'w\n' >>"$WORK/wt/a.sh" && g -C "$WORK/wt" commit -q -am "wt: x"        # 別の作業場の、印の無いコミット
run_gate "git push -u origin main 2>&1 | tail -3"
expect "P46: 別の作業場のブランチに印が無くても、印のある今のブランチの push は通す（2>&1 を refspec と見ない）" allow
run_gate "git push";                       expect "P47: refspec の無い push は今のブランチだけを見る" allow
run_gate "git push origin wt";             expect "P48: 印の無いブランチを名指しした push は止める" deny 'まだレビューされていない.*wt --not --remotes'
run_gate "git push --all origin";          expect "P49: --all は手元の全部を見る" deny 'まだレビューされていない'
g -C "$W" config push.default matching
run_gate "git push";                       expect "P50: push.default=matching なら手元の全部を見る" deny 'まだレビューされていない'
g -C "$W" config --unset push.default
run_gate "git push origin --delete wt";    expect "P51: 削除だけの push はコミットを上げないので通す" allow

printf 'See https://%s/code/artifact/0a1b2c3d-9f\n' "$HOST" >"$WORK/wt/n2.md" && g -C "$WORK/wt" add n2.md && g -C "$WORK/wt" commit -q -m "wt: link"
printf 'j\n' >>"$W/a.sh" && g -C "$W" commit -q -am j
stamp_out --all
[ "$STAMP_RC" -ne 0 ] && printf '%s' "$STAMP_OUT" | grep -q '印を付けた:' && printf '%s' "$STAMP_OUT" | grep -q '印を付けなかった.*' \
  && printf '%s' "$STAMP_OUT" | grep -q 'artifact/0a1b2c3d-9f' \
  && { passed=$((passed + 1)); echo "PASS  P52: 別のブランチにリンクがあっても、--stamp --all はリンクの無い先端に印を付け、付けなかった先端を言う"; } \
  || { failed=$((failed + 1)); failed_names+=("P52"); echo "FAIL  P52"; printf '%s\n' "$STAMP_OUT" | sed 's/^/      | /'; }
run_gate "git push origin main";           expect "P53: 別のブランチのリンクでは、今のブランチの push を止めない（2026-11-25 の実例）" allow
printf '%s\t%s\n' "$(g -C "$W" rev-parse wt)" now >>"$W/.git/harness-push-reviewed"
run_gate "git push origin wt:wt";          expect "P54: push するブランチにリンクがあれば、印があっても止める" deny 'push するコミットに claude.ai のリンク'

printf 'k\n' >>"$W/a.sh" && g -C "$W" commit -q -am k
run_gate "bash .harness/scripts/push-gate.sh --stamp && git push origin main"
expect "P55: --stamp と push が同じコマンドなら、別のコマンドに分けるよう言う" deny 'stamp と push が同じコマンド.*別のコマンド'
printf 'l\n' >>"$W/a.sh" && g -C "$W" commit -q -am l && stamp
run_gate "git push origin HEAD~1:main";    expect "P56: 印の付いた先端の祖先を push するなら通す" allow
run_gate "git push origin no-such-ref";    expect "P57: 解決できない refspec は手元の全部を見る（止める側に倒す。wt のリンクで止まる）" deny 'claude\.ai のリンク'

# P58（2.7.1）: Windows の C:/… の cd も絶対パスとして辿る。修正前は相対とみなして今の場所に繋ぎ、
# 「push 先のディレクトリが辿れない」で止めていた（Claude Code は scratchpad をこの形で渡す。2026-12-10、Windows 実機）
if command -v cygpath >/dev/null 2>&1; then
  run_gate "cd $(cygpath -m "$WORK/other") && git push"
  expect "P58: cd C:/… の先を辿る（git でない場所なら関門にかけない）" allow
else
  echo "SKIP  P58: cygpath が無い（Windows の Git Bash だけで意味がある）"
fi

# P61〜（2.17.0。決定 0030）: force push は書く位置を問わず止める（settings の deny は前方一致なので後ろの --force を拾えない）
for c in "git push origin main --force" "git push origin main -f" "git push -uf origin main" "git push origin +main" \
  "git push origin +HEAD:main" "git push --force-with-lease=main origin main" "git -C . push origin main --force" "git push --force-w origin main"; do
  run_gate "$c"; expect "P61: ${c} を止める" deny 'force push'
done
g -C "$W" checkout -q main; stamp
run_gate "git push --follow-tags origin main"; expect "P62: --follow-tags は force とみなさない" allow
run_gate "git push -o foo -ofoo origin main";  expect "P63: -o の値の f は force とみなさない" allow
run_gate 'grep -rn "git push --force" harness/'; expect "P64: 文章として書いただけの force push は止めない（grep）" allow
run_gate 'echo "do not git push -f" >> notes.md'; expect "P65: 文章として書いただけの force push は止めない（echo）" allow

# P66〜（2.17.1）: --stamp が印を付けるのは、今のブランチか名指しした ref だけ（レビューしていない別のブランチに付けない）
g -C "$W" branch -q -D side2 2>/dev/null
g -C "$W" checkout -q -b side2 origin/main && printf 's\n' >>"$W/a.sh" && g -C "$W" commit -q -am side2 && g -C "$W" checkout -q main
printf 'm\n' >>"$W/a.sh" && g -C "$W" commit -q -am m
stamp
run_gate "git push origin main";           expect "P66: 引数の無い --stamp は今のブランチに印を付ける" allow
run_gate "git push origin side2";          expect "P67: 引数の無い --stamp は別のブランチに印を付けない。止めた文は名指しの --stamp を言う" deny 'まだレビューされていない.*--stamp side2 で'
run_gate "git push --all origin";          expect "P68: --all の push を止めた文は --stamp --all を言う" deny 'tags HEAD --not --remotes.*push-gate.sh --stamp --all で'
before="$(wc -l <"$W/.git/harness-push-reviewed")"
stamp_out side2 no-such-ref; rc1=$STAMP_RC; stamp_out --al; rc2=$STAMP_RC
if [ "$rc1" -ne 0 ] && [ "$rc2" -ne 0 ] && [ "$before" = "$(wc -l <"$W/.git/harness-push-reviewed")" ]; then
  passed=$((passed + 1)); echo "PASS  P69: 見つからない ref や知らない引数があれば、1 つも印を付けずに失敗する"
else failed=$((failed + 1)); failed_names+=("P69"); echo "FAIL  P69（rc=$rc1/${rc2}）"; fi
stamp side2
run_gate "git push origin side2";          expect "P70: 名指しした --stamp はそのブランチに印を付ける" allow
g -C "$W" checkout -q side2 && printf 't\n' >>"$W/a.sh" && g -C "$W" commit -q -am t && g -C "$W" checkout -q main
g -C "$W" branch -q -D wt 2>/dev/null || { g -C "$W" worktree remove --force "$WORK/wt" && g -C "$W" branch -q -D wt; }
stamp --all
run_gate "git push --all origin";          expect "P71: --stamp --all は手元の全部に印を付ける" allow

echo
echo "tests/push-gate.sh: pass=$passed fail=$failed"
[ "$failed" = 0 ] || { printf '  failed: %s\n' "${failed_names[@]}"; exit 1; }
