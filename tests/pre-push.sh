#!/usr/bin/env bash
# tests/pre-push.sh — harness/scripts/pre-push.sh（公開リポジトリへの push の関門）のシナリオテスト
# （このリポジトリ専用。ペイロードではない。決定 0028）
#
# 使い方:  bash tests/pre-push.sh
# 終了コード: 全シナリオ pass で 0、1 つでも落ちれば 1。
#
# 関門には git と同じ引数と標準入力を直接渡す（公開の push 先は用意できないので）。入口（E 系）だけは本物の git push で見る。
# curl・gitleaks・leak-audit は偽物を置き、ネットワークにもインストール済みのスキルにも触らない。
set -u

REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
WORK="$(mktemp -d)" || { echo "tests/pre-push.sh: mktemp -d に失敗した"; exit 2; }
trap 'rm -rf "$WORK"' EXIT INT TERM
export HOME="$WORK/home"; mkdir -p "$HOME"
unset CLAUDE_CONFIG_DIR 2>/dev/null || true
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
[ -n "${GH_SAYS:-}" ] || exit 1
printf '%s\n' $GH_SAYS
SH
chmod +x "$BIN/curl" "$BIN/gitleaks" "$BIN/gh"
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
reviewed() { (cd "$W" && bash .harness/scripts/pre-push.sh --reviewed "$@") >/dev/null 2>&1; }

# ---------------------------------------------------------------- 公開かどうか
CURL_SAYS="$PRIVATE"
gate "$(new_main)";                    expect "K1: 非公開（401）なら通す" pass
gate "$(new_main)" "$WORK/o.git";      expect "K2: ローカルのパスへの push は通す" pass
CURL_SAYS="$PUBLIC"
gate "(delete) $ZERO refs/heads/x $(sha)"
[ -s "$CURL_LOG" ] && CODE=9
expect "K3: 削除だけの push は、公開状態も聞かずに通す" pass
gate "$(new_main)"
expect "K4: 公開で記録が無ければ止め、候補の出し方と記録の付け方を言う" stop "公開リポジトリ（example.invalid/o/r.git）.*止めた" "見つかったか"
printf '%s' "$OUT" | grep -q 'find_candidates.py" --history' && printf '%s' "$OUT" | grep -q -- "--reviewed $(git -C "$W" rev-parse --short HEAD)" || CODE=9
[ "$CODE" = 9 ] && CODE=0; expect "K4b: 直し方にそのまま回せるコマンドがある" stop
CURL_SAYS="000 "
gate "$(new_main)";                    expect "K5: 公開かどうか確認できなければ止め、理由を言う" stop "確認できない（HTTP の応答が 000"
CURL_SAYS="200 text/html"
gate "$(new_main)";                    expect "K6: git の応答でない 200（ログイン画面など）は確認できない扱い" stop "確認できない"
CURL_SAYS="$PRIVATE"
AT="@"   # そのまま書くと、メールアドレスの形として leak-audit に止められる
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

# ---------------------------------------------------------------- 候補を確認した記録
reviewed
gate "$(new_main)";                    expect "R1: 記録を付ければ通る" pass
g -C "$W" push -q origin main 2>/dev/null || g -C "$W" push -q "$WORK/o.git" main
BASE_SHA="$(sha)"
commit two
gate "refs/heads/main $(sha) refs/heads/main $BASE_SHA"
expect "R2: コミットを足すと記録は効かなくなる" stop "確認した記録が無い"
reviewed; commit three; TIP="$(sha)"
gate "refs/heads/main $(sha HEAD~1) refs/heads/main $BASE_SHA"
expect "R3: 記録のあるコミットだけの push は通る" pass
gate "refs/heads/v $BASE_SHA refs/heads/v $ZERO"
expect "R4: push 先に既にあるコミットを指す新しい ref には、記録を求めない" pass
reviewed no-such-ref && CODE=0 || CODE=1; OUT=""
expect "R5: 解決できない ref には記録を付けずに失敗する" stop
g -C "$W" worktree add -q --detach "$WORK/wt" HEAD
(cd "$WORK/wt" && bash "$W/.harness/scripts/pre-push.sh" --reviewed) >/dev/null
gate "refs/heads/main $TIP refs/heads/main $BASE_SHA"
expect "R6: linked worktree で付けた記録は、main の作業ツリーからの push でも効く" pass

# ---------------------------------------------------------------- 秘密情報と登録済みの語（記録があっても止める）
try() { # <名前> <標準入力>
  reviewed; gate "$2"; expect "$1" stop "$3"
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
reviewed; gate "$(new_main)" "https://example.invalid/new.git"
expect "S8: 手元の追跡 ref が「もう上がっている」と言っても、push 先に無ければ全履歴を見る" stop "scan: found PRIVNAME"
g -C "$W" update-ref -d refs/remotes/origin/main; g -C "$W" reset -q --hard "$TIP"

# ---------------------------------------------------------------- 自分の非公開リポジトリの名前（gh で集める。決定 0032）
NAMES="$W/.git/harness-private-names"
export GH_SAYS="secret-game ab plain"
commit "about Secret Game"
rm -f "$NAMES"; : >"$GH_LOG"; try "N1: 非公開リポジトリの名前は、登録しなくても止める（大文字小文字と区切りの違いも）" "$(upd)" "scan: found"
printf '%s' "$OUT" | grep -q 'public-check.known に足す' && CODE=1 || CODE=0; expect "N1b: 公開してよい名前の外し方を言う" stop
printf 'Secret-Game\n' >"$W/.public-check.known"; reviewed; gate "$(upd)"
expect "N2: .public-check.known にある名前では止めない" pass
rm -f "$W/.public-check.known"; g -C "$W" reset -q --hard "$TIP"
commit "explains secret-gamepad and ab"; reviewed; gate "$(upd)"
expect "N3: 長い語の一部と、2 文字以下の名前には当てない" pass
[ "$(grep -c 'repo list --visibility private' "$GH_LOG")" = 1 ] && CODE=0 || CODE=1; OUT="$(cat "$GH_LOG")"
expect "N4: gh に聞くのは 1 日 1 回" pass
g -C "$W" reset -q --hard "$TIP"; commit "secret_game"
touch -t 202001010000 "$NAMES"; GH_SAYS=""; try "N5: gh が失敗したら、前回の一覧で止める" "$(upd)" "scan: found"
g -C "$W" reset -q --hard "$TIP"; rm -f "$NAMES"

# ---------------------------------------------------------------- 検査できないとき
reviewed
LEAK_AUDIT_DIR="$WORK/none" gate "$(upd)"
expect "M1: 公開で leak-audit が無ければ止め、入れ方を言う" stop "検査に要るものが無い.*leak-audit"
GL_ERR=1 gate "$(upd)"
expect "M1b: gitleaks がエラーを出して 0 で終わっても、通さない" stop "検査が失敗した"
mv "$W/.public-check.local" "$W/.public-check.off"; gate "$(upd)"
expect "M2: gh も登録済みの語の一覧も無ければ、注意を出して通す（記録はある）" pass "注意: 非公開リポジトリの名前を集められず.*登録済みの語の一覧"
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

echo
echo "tests/pre-push.sh: pass=$passed fail=$failed"
[ "$failed" = 0 ] || { printf '  failed: %s\n' "${failed_names[@]}"; exit 1; }
