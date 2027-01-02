#!/usr/bin/env bash
# tests/pre-push.sh — harness/scripts/pre-push.sh（公開リポジトリへの push の関門）のシナリオテスト
# （このリポジトリ専用。ペイロードではない。決定 0028、0045）
#
# 使い方:  bash tests/pre-push.sh [gate|names]   分けて並列に回せる（引数なしは両方を順に）
# 終了コード: 全シナリオ pass で 0、1 つでも落ちれば 1。
#
# 関門には git と同じ引数と標準入力を直接渡す（公開の push 先は用意できないので）。入口（E 系）だけは本物の git push で見る。
# curl・gitleaks・leak-audit は偽物を置き、ネットワークにもインストール済みのスキルにも触らない。
set -u
case "${1:-}" in
  gate|names) PART="$1" ;;
  *) rc=0; for part in gate names; do bash "${BASH_SOURCE[0]}" "$part" || rc=1; done; exit "$rc" ;;
esac

REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
WORK="$(mktemp -d)" || { echo "tests/pre-push.sh: mktemp -d に失敗した"; exit 2; }
trap 'rm -rf "$WORK"' EXIT INT TERM
export HOME="$WORK/home"; mkdir -p "$HOME"
unset CLAUDE_CONFIG_DIR CLAUDE_CODE_REMOTE 2>/dev/null || true
ZERO=0000000000000000000000000000000000000000

passed=0; failed=0; failed_names=(); OUT=""; CODE=0
g() { git -c user.email=t@t -c user.name=t "$@"; }
expect() { # <名前> <pass|stop> [出力に含む正規表現] [含まない正規表現]
  local got=stop; [ "$CODE" = 0 ] && got=pass
  if [ "$got" = "$2" ] && { [ -z "${3:-}" ] || printf '%s' "$OUT" | grep -qE "$3"; } &&
    { [ -z "${4:-}" ] || ! printf '%s' "$OUT" | grep -qE "$4"; }; then
    passed=$((passed + 1)); echo "PASS  $1"
  else
    failed=$((failed + 1)); failed_names+=("$1"); echo "FAIL  $1（期待 $2 / 実際 ${got}）"; printf '%s\n' "$OUT" | sed 's/^/      | /'
  fi
}

# ---- 偽物: curl は $CURL_SAYS を返し、呼ばれた URL を残す。gitleaks は GLSECRET を見つける ----
BIN="$WORK/bin"; mkdir -p "$BIN"
cat >"$BIN/curl" <<'SH'
#!/usr/bin/env bash
for a in "$@"; do case "$a" in http*://*) printf '%s\n' "$a" >>"$CURL_LOG" ;; esac; done
printf '%s' "$CURL_SAYS"
SH
cat >"$BIN/gitleaks" <<'SH'
#!/usr/bin/env bash
for a in "$@"; do case "$a" in --log-opts=*) opts="${a#--log-opts=}" ;; esac; done
# 本物と同じく、範囲の空白が重なるか git が失敗すると、エラーを出して 0 で終わる
case "$opts" in *"  "*|*" ") echo "ERR ambiguous argument ''" >&2; exit 0 ;; esac
# shellcheck disable=SC2086
git log -1 $opts >/dev/null || exit 0
[ -z "${GL_ERR:-}" ] || { echo "ERR broken" >&2; exit 0; }
# shellcheck disable=SC2086
if git log -p $opts | grep -q GLSECRET; then echo "gitleaks: found"; exit 1; fi
SH
cat >"$BIN/gh" <<'SH'
#!/usr/bin/env bash
echo "$*" >>"$GH_LOG"
case "$1" in api) [ -n "${GH_API:-}" ] || exit 1; echo "$GH_API"; exit 0 ;; esac
[ -n "${GH_SAYS:-}" ] || exit 1
printf '%s\n' $GH_SAYS
SH
# uv: 「python」より前の指定を読み飛ばして、残りを手元の python3 で動かす。UV_FAIL なら辞書を取れない形
cat >"$BIN/uv" <<'SH'
#!/usr/bin/env bash
[ -z "${UV_FAIL:-}" ] || { echo "uv: no network" >&2; exit 2; }
while [ "$1" != python ] || [ "$2" = --with ]; do shift; done; shift
[ "$1" = -c ] && exit 0
exec python3 "$@"
SH
chmod +x "$BIN/curl" "$BIN/gitleaks" "$BIN/gh" "$BIN/uv"
export GH_LOG="$WORK/gh.log"; : >"$GH_LOG"
export PATH="$BIN:$PATH" CURL_LOG="$WORK/curl.log"
PUBLIC="200 application/x-git-upload-pack-advertisement"; PRIVATE="401 text/plain"
export CURL_SAYS="$PUBLIC"

# ---- 偽の leak-audit: 一覧の語を、範囲の中身・メッセージ・ref 名・--text のファイルから探す ----
export LEAK_AUDIT_DIR="$WORK/leak-audit"; mkdir -p "$LEAK_AUDIT_DIR/scripts"
cat >"$LEAK_AUDIT_DIR/scripts/scan.py" <<'PYEOF'
import re, subprocess, sys
a = sys.argv[1:]
def val(k): return a[a.index(k) + 1] if k in a else None
text = val("--ref") or ""
if val("--range"):
    revs = val("--range").split()
    text += subprocess.run(["git", "log", "-p", *revs], capture_output=True, encoding="utf-8", check=True).stdout
if val("--text"):
    text += open(val("--text"), encoding="utf-8").read()
terms = [t.strip() for t in open(val("--terms"), encoding="utf-8")] if val("--terms") else []
hits = [t for t in terms if t and re.search(t, text, re.I)]
if hits: print("scan: found " + ",".join(hits))
sys.exit(1 if hits else 0)
PYEOF

# 偽の候補出し: X で始まり 4 字以上続く語を候補にする。Corp で終われば会社名の形。--base の木にある語は出さない
cat >"$LEAK_AUDIT_DIR/scripts/find_candidates.py" <<'PYEOF'
import re, subprocess, sys
a = sys.argv[1:]
STRICT = "--strict" in a
LIMIT = "--timeout" in a
import os
if os.environ.get("NAMES_SLOW"): print("not finished", file=sys.stderr); sys.exit(3 if LIMIT else 0)
def vals(k): return [a[i + 1] for i, x in enumerate(a) if x == k]
def git(*x): return subprocess.run(["git", *x], capture_output=True, encoding="utf-8", check=True).stdout
text = " ".join(vals("--ref"))
for v in vals("--range"): text += "\n".join(l for l in git("log", "-p", *v.split()).splitlines() if l[:1] in "+ ")
for v in vals("--text"): text += open(v, encoding="utf-8").read()
base = "".join(git("grep", "-h", "", b) for b in vals("--base"))
words = {w for w in re.findall(r"X[A-Za-z]{4,}", text) if w not in base}
print(f"# {len(words)} candidates")
for w in sorted(words): print("\t".join(["1", "ja-org" if w.endswith("Corp") else "capitalized", w, "somewhere:1"]))
PYEOF

# ---- リポジトリ: push 先（ローカルの bare）と作業ツリー ----
g init -q -b main --bare "$WORK/o.git"; g init -q -b main "$WORK/w"; W="$WORK/w"
mkdir -p "$W/.harness/scripts" && cp "$REPO/harness/scripts/pre-push.sh" "$W/.harness/scripts/"
printf '.harness/\n.public-check.*\n' >"$W/.gitignore"
printf 'PRIVNAME\n' >"$W/.public-check.local"
commit() { printf '%s\n' "$1" >>"$W/f.txt"; g -C "$W" add -A; g -C "$W" commit -q -m "${2:-c}"; }
commit base
URL="https://example.invalid/o/r.git"
# 関門が push 先のブランチを聞くとき（ls-remote）だけ、ローカルの bare に向ける
git -C "$W" config "url.$WORK/o.git.insteadOf" "$URL"
sha() { git -C "$W" rev-parse "${1:-HEAD}"; }
gate() { # <標準入力> [URL]  git と同じ引数で呼ぶ
  : >"$CURL_LOG"
  OUT="$(cd "$W" && printf '%s\n' "$1" | bash .harness/scripts/pre-push.sh origin "${2:-$URL}" 2>&1)"; CODE=$?
}
new_main() { echo "refs/heads/main $(sha) refs/heads/main $ZERO"; }
pp() { OUT="$(cd "$W" && bash .harness/scripts/pre-push.sh "$@" 2>&1)"; CODE=$?; }
word_state() { rm -f "$W/.git/harness-common-words" "$W/.public-check.known"; }

AT="@"   # そのまま書くと、メールアドレスの形として leak-audit に止められる
if [ "$PART" = gate ]; then
# ---------------------------------------------------------------- 公開かどうか
CURL_SAYS="$PRIVATE"
gate "$(new_main)";                    expect "K1: 非公開（401）なら検査せずに通し、そう言う" pass "^\[harness-gate\] v=1 SKIP visibility=private ref=refs/heads/main tip="
gate "$(new_main)" "$WORK/o.git";      expect "K2: ローカルのパスへの push は通す" pass "SKIP visibility=local"
CURL_SAYS="$PUBLIC"
gate "(delete) $ZERO refs/heads/x $(sha)"
[ -s "$CURL_LOG" ] && CODE=9
expect "K3: 削除だけの push は、公開状態も聞かずに通す" pass
gate "$(new_main)"
expect "K4: 公開でも、見つかるものが無ければ通し、通過の 1 行を出す" pass "^\[harness-gate\] v=1 PASS visibility=public ref=refs/heads/main tip=$(sha) base= unknown=0 common=0 approved=0$"
CURL_SAYS="000 "
gate "$(new_main)";                    expect "K5: 公開かどうか確認できなくても、検査はする（見つからなければ通す）" pass "PASS visibility=unknown"
commit "XnewName"; gate "$(new_main)"; expect "K5b: 確認できないまま止めるときは、理由を言う" stop "確認できない（HTTP の応答が 000"
g -C "$W" reset -q --hard HEAD~1
CURL_SAYS="200 text/html"
gate "$(new_main)";                    expect "K6: git の応答でない 200（ログイン画面など）は確認できない扱い" pass "visibility=unknown"
CURL_SAYS="$PRIVATE"
for pair in "git${AT}example.invalid:o/r.git|https://example.invalid/o/r.git" \
  "ssh://git${AT}example.invalid:2222/o/r.git|https://example.invalid/o/r.git" \
  "git${AT}ssh.github.com:o/r.git|https://github.com/o/r.git" \
  "https://user:tok${AT}example.invalid:8443/o/r/|https://example.invalid:8443/o/r"; do
  gate "$(new_main)" "${pair%%|*}"
  [ "$(cat "$CURL_LOG")" = "${pair#*|}/info/refs?service=git-upload-pack" ] || { CODE=9; OUT="聞いた URL: $(cat "$CURL_LOG")"; }
  expect "K7: ${pair%%|*} を HTTPS の URL に直して聞く（認証情報は送らない）" pass
done
CURL_SAYS="$PUBLIC"
gate "$(new_main)" "https://user:tok${AT}example.invalid/o/r.git"
expect "K8: 出力に URL の認証情報を出さない" stop "example.invalid/o/r.git" "tok"

fi

g -C "$W" push -q "$WORK/o.git" main; BASE_SHA="$(sha)"
g -C "$W" worktree add -q --detach "$WORK/wt" HEAD
if [ "$PART" = names ]; then
# ---------------------------------------------------------------- 誰も確認していない名前（決定 0045）
upd() { echo "refs/heads/work $(sha) refs/heads/work $ZERO"; }
commit "XnewName and XsomeCorp"
gate "$(upd)"
expect "W1: 確認していない候補があれば止め、語と場所は detail の行に出す" stop "^\[harness-gate-detail\] capitalized	XnewName	somewhere:1$"
OUT="$(printf '%s\n' "$OUT" | grep -v '^\[harness-gate-detail\]')"
expect "W2: detail 以外の行には見つかった語を出さず、理由の行がある" stop "^\[harness-gate\] v=1 STOP reason=unknown-names tip=$(sha)$" "XnewName|XsomeCorp"
pp --common XnewName XsomeCorp
expect "W3: 会社名の形の語は --common で記録しない" stop "記録しなかった: XsomeCorp（ja-org"
gate "$(upd)";                         expect "W4: 判定した語は消え、残りで止まる" stop "XsomeCorp" "XnewName"
pp --common Xelsewhere;                expect "W5: 止まったときの候補に無い語は --common で記録しない" stop "候補に無い"
pp --approved XsomeCorp;               expect "W6: 利用者が答えた語は --approved で記録する" pass "1 語"
gate "$(upd)";                         expect "W7: 確認済みの語だけなら通り、数を分けて出す" pass "PASS .* unknown=0 common=1 approved=1$"
pp --list-common;                      expect "W8: AI が判定した語を後から読める" pass "^xnewname	capitalized"
pp --reviewed;                         expect "W9: 廃止した --reviewed は失敗し、新しい手順を言う" stop "廃止.*"
mv "$W/.gitignore" "$W/.gi"; pp --approved Xother; mv "$W/.gi" "$W/.gitignore"
expect "W10: 語の一覧がコミットされうる状態では、--approved は記録しない" stop ".gitignore に無い"
word_state
printf 'XnewName\nXsomeCorp\n' >"$W/.public-check.known"
OUT="$(cd "$WORK/wt" && printf '%s\n' "$(upd)" | bash "$W/.harness/scripts/pre-push.sh" origin "$URL" 2>&1)"; CODE=$?
expect "W11: linked worktree では main の作業ツリーの一覧を使う" pass "approved=2"
word_state; UV_FAIL=1 gate "$(upd)"
expect "W12: 辞書を取れなければ通さない" stop "STOP reason=missing-tool"

# ---------------------------------------------------------------- 基点
g -C "$W" push -q "$WORK/o.git" HEAD:claude/x
gate "$(upd)";                         expect "B1: 基点でないブランチに push 済みのコミットも検査する" stop "XnewName"
gate "refs/heads/work $(sha) refs/heads/claude/x $(sha)"
expect "B2: push 先のブランチが自分の先端まで進んでいても、基点でなければ検査する" stop "XnewName"
SIDE="$(sha)"; g -C "$W" reset -q --hard "$BASE_SHA"
mkdir -p "$W/.harness"; printf 'PUSH_BASES="main claude/x"  # 基点\n' >"$W/.harness/checks.sh"
gate "refs/heads/work $SIDE refs/heads/work $ZERO"
expect "B3: 作業ツリーの PUSH_BASES は基点を増やさない" stop "XnewName"
g -C "$W" add -f .harness/checks.sh; g -C "$W" commit -q -m bases; g -C "$W" push -q "$WORK/o.git" main
gate "refs/heads/work $SIDE refs/heads/work $ZERO"
expect "B4: push 先の既定ブランチにある PUSH_BASES は基点になる" pass "base=$(sha),$SIDE "
# push 先の main が、手元に無いコミットまで進んでいる形
g clone -q "$WORK/o.git" "$WORK/other"; (cd "$WORK/other" && echo more >more.txt && g add -A && g commit -q -m more && g push -q origin main)
gate "refs/heads/work $SIDE refs/heads/work $ZERO"
expect "B5: 基点の先端が手元に無ければ取ってくる（ref は作らない）" pass "base=$(git -C "$WORK/o.git" rev-parse main),"
pp --check "$SIDE" --url "https://example.invalid/none.git"
expect "B6: push 先のブランチを聞けなければ通さない" stop "STOP reason=error"
g -C "$WORK/o.git" update-ref refs/heads/main "$BASE_SHA"; g -C "$WORK/o.git" update-ref -d refs/heads/claude/x
g -C "$W" reset -q --hard "$BASE_SHA"; rm -f "$W/.harness/checks.sh"

# ---------------------------------------------------------------- push しない検査（--check / --check-text）
git -C "$W" remote add origin "$URL"
pp --check "$SIDE" --url origin --ref refs/heads/work
expect "C0: --url には remote 名も書ける（insteadOf で手元のパスになる）" pass "SKIP visibility=local ref=refs/heads/work"
pp --check "$SIDE" --url "$URL" --ref refs/heads/work
expect "C1: --check は push と同じ検査をする" stop "STOP reason=unknown-names tip=$SIDE$"
pp --check HEAD --url "$URL";          expect "C2: --check も通れば PASS の行を出す" pass "PASS visibility=public ref=- tip=$BASE_SHA base=$BASE_SHA "
pp --check no-such --url "$URL";       expect "C3: 見つからない commit は STOP" stop "STOP reason=error"
pp --check HEAD;                       expect "C4: push 先が無ければ STOP" stop "STOP reason=error"
CURL_SAYS="$PRIVATE"; pp --check "$SIDE" --url "$URL"; CURL_SAYS="$PUBLIC"
expect "C5: 非公開なら SKIP" pass "SKIP visibility=private"
printf 'ask XnewName\n' >"$WORK/t.txt"; pp --check-text "$WORK/t.txt"
expect "C6: --check-text は文の中の候補で止める" stop "STOP reason=unknown-names"
w=XsomeCorp; w="${w%Corp}"; echo "XsomeCorp $w" >"$WORK/t.txt"; pp --check-text "$WORK/t.txt"; pp --common "$w"
expect "C8b: 会社名の形の語の一部だけを --common で記録しない" stop "記録しなかった: ${w}（利用者に聞く語「XsomeCorp」の一部"
for i in {a..z}{a..n}; do echo "Xmany$i"; done >"$WORK/t.txt"; pp --check-text "$WORK/t.txt"
n="$(printf '%s\n' "$OUT" | grep -c 'gate-detail.*Xmany')"
expect "C9: 候補が多ければ種類ごとに 30 件で切り、残りの件数・一覧の場所・基点の登録を案内する" stop "ほか 334 件"
[ "$n" = 30 ] && [ "$(wc -l <"$W/.git/harness-name-candidates" | tr -d ' ')" = 364 ] && printf '%s' "$OUT" | grep -q PUSH_BASES && CODE=0 || CODE=1
expect "C9b: 出すのは 30 件、ファイルには全件" pass
pp --common Xmanyzn;                       expect "C9c: 画面に出ていない候補も --common で記録できる" pass "1 語"
printf 'about PRIVNAME\n' >"$WORK/t.txt"; pp --check-text "$WORK/t.txt"
expect "C7: --check-text は登録済みの語でも止める" stop "detail\] scan: found PRIVNAME"
printf 'plain\n' >"$WORK/t.txt"; pp --check-text "$WORK/t.txt" --url "$URL"
expect "C8: 何も無い文は通す" pass "PASS visibility=public ref=- tip=- "
pp --check-text "$WORK/none.txt";      expect "C9: 読めないファイルは STOP" stop "STOP reason=error"

# ---------------------------------------------------------------- クラウド（CLAUDE_CODE_REMOTE=true）
GHURL="https://tok${AT}github.com/o/r.git"; git -C "$W" config --add "url.$WORK/o.git.insteadOf" "$GHURL"
cloud() { CLAUDE_CODE_REMOTE=true gate "refs/heads/work $SIDE refs/heads/work $ZERO" "${1:-$GHURL}"; }
GH_API=true cloud;                     expect "L1: 準備の済んだ印が無ければ、非公開でも止める" stop "STOP reason=setup"
echo 1 >"$W/.git/harness-cloud-ready"
GH_API=true cloud;                     expect "L2: 公開かどうかは gh api で決める（HTTP は公開と答えている）" pass "SKIP visibility=private"
grep -q 'api repos/o/r --jq .private' "$GH_LOG" && CODE=0 || CODE=1; OUT="$(cat "$GH_LOG")"
expect "L3: URL の認証情報と .git を落として聞く" pass "" "tok"
GH_API=false cloud;                    expect "L4: 公開なら検査する" stop "STOP reason=unknown-names"
GH_API="" cloud;                       expect "L5: gh が答えなければ公開とみなす" stop "STOP reason=unknown-names"
echo "$SIDE" >"$W/.git/harness-cloud-start"
GH_API=false cloud;                    expect "L6: クラウドでは、始めた時点のコミットも基点にする" pass "base=$BASE_SHA,$SIDE "
gate "refs/heads/work $SIDE refs/heads/work $ZERO"
expect "L7: 手元では、始めた時点の記録を基点にしない" stop "XnewName"
CLAUDE_CODE_REMOTE=true GH_API=false pp --check "$SIDE" --url "$GHURL"
expect "L8: --check では、始めた時点の記録を基点にしない" stop "XnewName"
rm -f "$W/.git/harness-cloud-start" "$W/.git/harness-cloud-ready"
fi

if [ "$PART" = gate ]; then
TIP="$(sha)"
# ---------------------------------------------------------------- 秘密情報と登録済みの語
try() { # <名前> <標準入力>
  gate "$2"; expect "$1" stop "$3"
}
upd() { echo "refs/heads/main $(sha) refs/heads/main $BASE_SHA"; }
commit "PRIVNAME"
try "S1: 内容にある登録済みの語" "$(upd)" "scan: found PRIVNAME"
printf 'x\n' >"$W/f.txt"; g -C "$W" commit -q -am "remove"
try "S2: 後のコミットで消しても、履歴に残っていれば止める" "$(upd)" "scan: found PRIVNAME"
OUT="$(cd "$WORK/wt" && printf '%s\n' "$(upd)" | bash "$W/.harness/scripts/pre-push.sh" origin "$URL" 2>&1)"; CODE=$?
expect "S3: linked worktree では main の作業ツリーの一覧を使う" stop "scan: found PRIVNAME"
g -C "$W" reset -q --hard "$TIP"
commit ok "about PRIVNAME";            try "S4: コミットメッセージ" "$(upd)" "scan: found"
g -C "$W" reset -q --hard "$TIP"
try "S5: ref 名" "refs/heads/main $TIP refs/heads/PRIVNAME $ZERO" "scan: found"
g -C "$W" tag -a -m "for PRIVNAME" v1
try "S6: 注釈付きタグの文" "refs/tags/v1 $(sha v1) refs/tags/v1 $ZERO" "scan: found"
commit GLSECRET;                       try "S7: gitleaks が見つけたもの" "$(upd)" "gitleaks: found"
g -C "$W" reset -q --hard "$TIP"

# 非公開の push 先の追跡 ref が残ったまま、remote を新しい公開リポジトリに差し替えた形
commit PRIVNAME; g init -q --bare "$WORK/new.git"
git -C "$W" update-ref refs/remotes/origin/main HEAD
git -C "$W" config "url.$WORK/new.git.insteadOf" "https://example.invalid/new.git"
gate "$(new_main)" "https://example.invalid/new.git"
expect "S8: 手元の追跡 ref が「もう上がっている」と言っても、push 先に無ければ全履歴を見る" stop "scan: found PRIVNAME"
g -C "$W" update-ref -d refs/remotes/origin/main; g -C "$W" reset -q --hard "$TIP"

# ---------------------------------------------------------------- 自分の非公開リポジトリの名前（gh で集める。決定 0032）
NAMES="$W/.git/harness-private-names"
export GH_SAYS="secret-game ab plain"
commit "about Secret Game"
rm -f "$NAMES"; : >"$GH_LOG"; try "N1: 非公開リポジトリの名前は、登録しなくても止める（大文字小文字と区切りの違いも）" "$(upd)" "scan: found"
printf '%s' "$OUT" | grep -q -- '--approved <名前>' && CODE=1 || CODE=0; expect "N1b: 公開してよい名前の外し方を言う" stop
printf 'Secret-Game\n' >"$W/.public-check.known"; gate "$(upd)"
expect "N2: .public-check.known にある名前では止めない" pass
rm -f "$W/.public-check.known"; g -C "$W" reset -q --hard "$TIP"
commit "explains secret-gamepad and ab"; gate "$(upd)"
expect "N3: 長い語の一部と、2 文字以下の名前には当てない" pass
[ "$(grep -c 'repo list --visibility private' "$GH_LOG")" = 1 ] && CODE=0 || CODE=1; OUT="$(cat "$GH_LOG")"
expect "N4: gh に聞くのは 1 日 1 回" pass
g -C "$W" reset -q --hard "$TIP"; commit "secret_game"
touch -t 202001010000 "$NAMES"; GH_SAYS=""; try "N5: gh が失敗したら、前回の一覧で止める" "$(upd)" "scan: found"
g -C "$W" reset -q --hard "$TIP"; rm -f "$NAMES"

# ---------------------------------------------------------------- 検査できないとき
LEAK_AUDIT_DIR="$WORK/none" gate "$(upd)"
expect "M1: 公開で leak-audit が無ければ止め、入れ方を言う" stop "検査に要るものが無い.*leak-audit"
sed -i.bak "s/--timeout/--old/" "$LEAK_AUDIT_DIR/scripts/find_candidates.py"; gate "$(upd)"; mv "$LEAK_AUDIT_DIR/scripts/find_candidates.py.bak" "$LEAK_AUDIT_DIR/scripts/find_candidates.py"
expect "M1c: 範囲の指定に対応していない古い leak-audit なら止め、更新を言う" stop "agent-skills を更新"
NAMES_SLOW=1 gate "$(upd)"
expect "M1d: 候補出しが上限の時間で終わらなければ止める" stop "STOP reason=error"
GL_ERR=1 gate "$(upd)"
expect "M1b: gitleaks がエラーを出して 0 で終わっても、通さない" stop "検査が失敗した"
mv "$W/.public-check.local" "$W/.public-check.off"; gate "$(upd)"
expect "M2: gh も登録済みの語の一覧も無ければ、注意を出して続ける" pass "注意: 非公開リポジトリの名前を集められず.*登録済みの語の一覧"
mv "$W/.public-check.off" "$W/.public-check.local"

# ---------------------------------------------------------------- 入口（.githooks/pre-push）を本物の git push で
P="$WORK/p"; mkdir -p "$P"; g init -q -b main "$P"; g -C "$P" commit -q --allow-empty -m init
(cd "$P" && bash "$REPO/bin/harness" init --source "$REPO") >/dev/null 2>&1
printf '#!/usr/bin/env bash\ncat >"%s/stdin"; echo "$@" >"%s/args"; echo STOPPED; exit 1\n' "$WORK" "$WORK" >"$P/.harness/scripts/pre-push.sh"
g init -q --bare "$WORK/po.git"
OUT="$(g -C "$P" push "$WORK/po.git" main 2>&1)"; CODE=$?
expect "E1: git push が入口を通り、関門が落ちれば何も push されない" stop "STOPPED"
grep -q "refs/heads/main" "$WORK/stdin" && grep -q "po.git" "$WORK/args" && [ -z "$(git -C "$WORK/po.git" for-each-ref)" ] && CODE=0 || CODE=1
OUT="args: $(cat "$WORK/args") stdin: $(cat "$WORK/stdin")"; expect "E2: 入口は引数と標準入力をそのまま関門に渡す" pass
rm "$P/.harness/scripts/pre-push.sh"
OUT="$(g -C "$P" push "$WORK/po.git" main 2>&1)"; CODE=$?
expect "E3: 関門が無い作業ツリーからの push は止め、install を案内する" stop "push を止めた"
fi

echo
echo "tests/pre-push.sh $PART: pass=$passed fail=$failed"
[ "$failed" = 0 ] || { printf '  failed: %s\n' "${failed_names[@]}"; exit 1; }
