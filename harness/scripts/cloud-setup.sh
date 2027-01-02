#!/usr/bin/env bash
# agent-harness managed: クラウドの会話（CLAUDE_CODE_REMOTE=true）の準備（決定 0045）。
# .claude/settings.json の SessionStart hook が、manifest に固定したバージョンの agent-harness を clone し、その中の
# このファイルを呼ぶ（配布物は gitignore なので、クラウドの clone には無い）。入れるもの:
#   ハーネスの配布物、git の hook の設定、leak-audit、gitleaks、uv、名前の候補を出す辞書
# どれか 1 つでも失敗したら、済んだ印（.git/harness-cloud-ready）を付けない。印が無い間は、git の pre-push と
# .claude/settings.json の harness-cloud-guard が push を止める。次に会話が始まるとき（再開を含む）にやり直す。
#
# 使い方: cloud-setup.sh <プロジェクト>   標準入力に SessionStart hook の JSON
# 標準出力: SessionStart hook の JSON。1 行目は次のどちらか（ほかの道具が読む。形を変えるときは v を上げる）
#   [harness-cloud] v=1 READY harness=<バージョン>
#   [harness-cloud] v=1 FAILED step=<harness|hooks-path|leak-audit|gitleaks|uv|dictionary>[,…]
set -u

# 入れる道具のバージョン。バージョンを上げるときは pre-push.sh の JANOME / WORDFREQ も見る
LEAK_AUDIT_URL="${HARNESS_LEAK_AUDIT_URL:-https://github.com/takumifukasawa/agent-skills.git}"
LEAK_AUDIT_COMMIT="${HARNESS_LEAK_AUDIT_COMMIT:-8265f94fa5c28727fa8cc52c23dc0090f10ec8df}"
GITLEAKS_VERSION=8.30.1
GITLEAKS_SHA_X64=551f6fc83ea457d62a0d98237cbad105af8d557003051f41f3e7ca7b3f2470eb
GITLEAKS_SHA_ARM64=e4a487ee7ccd7d3a7f7ec08657610aa3606637dab924210b3aee62570fb4b080
UV_VERSION=0.10.7

[ "${CLAUDE_CODE_REMOTE:-}" = true ] || { echo "cloud-setup: クラウドの会話の中だけで使う" >&2; exit 1; }
SRC="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
payload="$(cat)"
cd "${1:-.}" && ROOT="$(git rev-parse --show-toplevel)" && cd "$ROOT" || exit 1
GD="$(cd "$(git rev-parse --git-common-dir)" && pwd)" || exit 1
DIR="$HOME/.cache/agent-harness/cloud"; mkdir -p "$DIR/bin" || exit 1
LOG="$DIR/setup.log"; : >"$LOG"
export PATH="$DIR/bin:$HOME/.local/bin:$PATH"

harness() { HARNESS_SOURCE="$SRC" bash "$SRC/bin/harness" install && [ -f .harness/scripts/pre-push.sh ]; }
hooks_path() {
  git config core.hooksPath .githooks && [ -x .githooks/pre-push ] && grep -qF '.harness/scripts/pre-push.sh' .githooks/pre-push
}
leak_audit() {
  local t="$DIR/leak-audit-src"
  rm -rf "$t" "$DIR/leak-audit"
  git init -q "$t" && git -C "$t" fetch -q --depth 1 "$LEAK_AUDIT_URL" "$LEAK_AUDIT_COMMIT" &&
    git -C "$t" checkout -q --detach FETCH_HEAD && [ "$(git -C "$t" rev-parse HEAD)" = "$LEAK_AUDIT_COMMIT" ] &&
    cp -R "$t/security/leak-audit" "$DIR/leak-audit" && [ -f "$DIR/leak-audit/scripts/find_candidates.py" ]
}
gitleaks_bin() {
  local arch sha f="$DIR/gitleaks.tar.gz"
  command -v gitleaks && return 0
  case "$(uname -s)-$(uname -m)" in
    Linux-x86_64|Linux-amd64) arch=x64; sha="$GITLEAKS_SHA_X64" ;;
    Linux-aarch64|Linux-arm64) arch=arm64; sha="$GITLEAKS_SHA_ARM64" ;;
    *) echo "gitleaks: 用意の無い環境 $(uname -sm)"; return 1 ;;
  esac
  curl -fsSL --max-time 90 -o "$f" \
    "https://github.com/gitleaks/gitleaks/releases/download/v${GITLEAKS_VERSION}/gitleaks_${GITLEAKS_VERSION}_linux_${arch}.tar.gz" &&
    echo "$sha  $f" | sha256sum -c - && tar xzf "$f" -C "$DIR/bin" gitleaks && command -v gitleaks
}
uv_bin() {
  command -v uv && return 0
  python3 -m pip install -q "uv==$UV_VERSION" || python3 -m pip install -q --break-system-packages "uv==$UV_VERSION"
  command -v uv
}
dictionary() {   # 指定は pre-push.sh と同じにする（違うと、push のときに取り直しになる）
  local j w
  j="$(sed -n 's/^JANOME="\([^"]*\)".*/\1/p' "$SRC/harness/scripts/pre-push.sh")"
  w="$(sed -n 's/.*WORDFREQ="\([^"]*\)".*/\1/p' "$SRC/harness/scripts/pre-push.sh" | head -1)"
  [ -n "$j" ] && [ -n "$w" ] &&
    uv run -q --no-project --python 3 --with "$j" --with "$w" python -c 'import janome, wordfreq' </dev/null
}
# 始めた時点のコミット。push 先にあると確かめられたときだけ、1 回だけ記録する（pre-push.sh が基点に加える）
record_start() {
  local head
  [ ! -f "$GD/harness-cloud-start" ] || return 0
  head="$(git rev-parse -q --verify HEAD)" || return 0
  [ -n "$(git for-each-ref --contains "$head" --count=1 --format=x refs/remotes)" ] ||
    GIT_TERMINAL_PROMPT=0 git ls-remote origin </dev/null 2>/dev/null | grep -q "^$head" || return 0
  printf '%s\n' "$head" >"$GD/harness-cloud-start"
}

failed=""
step() { # <名前> <関数>
  echo "== $1" >>"$LOG"
  "$2" >>"$LOG" 2>&1 </dev/null || { echo "FAILED $1" >>"$LOG"; failed="${failed:+$failed,}$1"; }
}
rm -f "$GD/harness-cloud-ready"
record_start
step hooks-path hooks_path
step harness harness
step leak-audit leak_audit
step gitleaks gitleaks_bin
step uv uv_bin
step dictionary dictionary

ver="$(tr -d '\r\n' <"$SRC/VERSION")"
if [ -z "$failed" ]; then
  printf '%s\n' "$ver" >"$GD/harness-cloud-ready"
  line="[harness-cloud] v=1 READY harness=${ver}"
  ctx="$line"
else
  line="[harness-cloud] v=1 FAILED step=${failed}"
  ctx="$line
クラウドの準備に失敗したので、この会話からは push できない（記録: ${LOG}）。commit は残し、push できないことと記録の最後の行を返答に書く。--no-verify や設定の変更で避けない。"
fi
# 並行して走るほかの SessionStart hook は、配布物が無いうちに終わっている。その分をここで済ませる
[ ! -f .harness/scripts/stop-gate.sh ] || printf '%s' "$payload" | bash .harness/scripts/stop-gate.sh --baseline >/dev/null 2>&1
[ ! -f .harness/scripts/session-start.sh ] || ctx="$ctx
$(bash .harness/scripts/session-start.sh 2>/dev/null)"

json_str() { # JSON の文字列の中身に直す
  printf '%s' "$1" | tr -d '\r' | awk '{ gsub(/\\/, "\\\\"); gsub(/"/, "\\\""); gsub(/\t/, "\\t"); printf "%s%s", (NR>1 ? "\\n" : ""), $0 }'
}
printf '{"systemMessage": "%s", "hookSpecificOutput": {"hookEventName": "SessionStart", "additionalContext": "%s", "reloadSkills": true}}\n' \
  "$(json_str "$line")" "$(json_str "$ctx")"
