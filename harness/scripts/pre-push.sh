#!/usr/bin/env bash
# agent-harness managed: git の pre-push hook の本体（決定 0028、0045）。.githooks/pre-push から呼ばれる。
# git が呼ぶので、エージェントの push だけでなく、ターミナルや Claude Code の `!` からの push でも動く。
#
# push 先が公開リポジトリか、公開状態を確認できないときだけ、push する範囲（内容・コミットメッセージ・ファイル名・
# ref 名・注釈付きタグの文）を次の 2 つで検査する。検査できないときも止める。
#   1. 秘密情報、登録済みの語、自分の非公開リポジトリの名前が無い（leak-audit の scan.py と gitleaks）
#   2. 誰も確認していない名前の候補が残っていない（leak-audit の find_candidates.py。uv で辞書を入れて動かす）
#
# push する範囲 = push する先端から、確認済みの基点のブランチにあるコミットを除いたもの。push 先のほかのブランチは
# 除かない（クラウドの AI が作業ブランチに push したものを、手元の検査で見落とさないため）。基点は、push 先の既定
# ブランチにある .harness/checks.sh の PUSH_BASES="main stage4" で決める。無ければ既定ブランチだけ。作業ツリーの
# checks.sh は見ない（検査する側のブランチが、自分の検査の範囲を狭められてしまう）。
#
# 使い方:
#   pre-push.sh <remote> <url>                       git の pre-push hook（標準入力に push する ref）
#   pre-push.sh --check <commit> --url <URL か remote 名> [--ref <push 先の ref>]   push せずに同じ検査をする
#   pre-push.sh --check-text <ファイル> [--url <URL か remote 名>]    これから送る文を検査する
#   pre-push.sh --common <語>...     一般語・技術用語だけで説明できる語を確認済みにする（AI が判定してよい）
#   pre-push.sh --approved <語>...   利用者が公開してよいと答えた語を .public-check.known に足す
#   pre-push.sh --list-common        --common で確認済みにした語を出す
#
# 出力（標準エラー。ほかの道具が読む。形を変えるときは v を上げる）。[harness-gate] の行には見つかった語を入れない:
#   [harness-gate] v=1 PASS visibility=public|unknown ref=<ref> tip=<sha> base=<sha,…> unknown=0 common=<数> approved=<数>
#   [harness-gate] v=1 SKIP visibility=private|local ref=<ref> tip=<sha>
#   [harness-gate] v=1 STOP reason=<unknown-names|leak|missing-tool|setup|error>[,…] tip=<sha,…>
#     ほかに reason=bypass を、関門を避ける指定を止めた .claude/settings.json の harness-cloud-guard が出す（tip は無い）
#   [harness-gate-detail] …     語と場所。見つかった名前を含む
# 終了コードは PASS / SKIP が 0、STOP が 1。
#
# これはうっかりを防ぐ関門で、境界ではない。git push --no-verify で迂回でき、--common と --approved はエージェントが
# 打っても利用者が打っても見分けられない。非公開のまま push したリポジトリを後から公開に変える操作も止まらない。
set -u

JANOME="janome==0.6.1"; WORDFREQ="wordfreq==3.1.1"
say() { printf '%s\n' "$*" >&2; }
detail() { sed 's/^/[harness-gate-detail] /' >&2; }
in_cloud() { [ "${CLAUDE_CODE_REMOTE:-}" = true ]; }

root="$(git rev-parse --show-toplevel)" || exit 1
common_dir="$(cd "$(git rev-parse --git-common-dir)" && pwd)" || exit 1     # worktree の間で共有する置き場
main="$(git worktree list --porcelain 2>/dev/null | sed -n '1s/^worktree //p')"
COMMON_WORDS="$common_dir/harness-common-words"       # --common の記録: <語><TAB><種類><TAB><日付>
CANDIDATES="$common_dir/harness-name-candidates"      # 最後に止めたときの候補の全件: <種類><TAB><語><TAB><場所>
# クラウドの準備（cloud-setup.sh）が入れた道具
CLOUD_DIR="$HOME/.cache/agent-harness/cloud"
in_cloud && export PATH="$CLOUD_DIR/bin:$HOME/.local/bin:$PATH"

# .public-check.* は gitignore するので、linked worktree には無い。そのときは main の作業ツリーのものを使う
local_file() { # <名前>
  local p
  for p in "$root/$1" "$main/$1"; do if [ -f "$p" ]; then echo "$p"; return 0; fi; done
  return 1
}

# ---- 語の確認を記録する ----
# 会社名・人名・アプリ ID・チケット番号の形をした語は、AI の判定では通さない
needs_user() { case "$1" in ja-org|ja-proper-org|ja-proper-person|app-id|ticket-key) return 0 ;; esac; return 1; }
# 利用者に聞く語（「株式会社◯◯」など）の一部か。本体だけを AI が確認済みにするのを防ぐ。含んでいる語を出す
part_of_firm() { # <小文字の語>
  W="$1" awk -F'\t' '$1 ~ /^(ja-org|ja-proper-org|ja-proper-person|app-id|ticket-key)$/ && index(tolower($2), ENVIRON["W"]) { print $2; exit }' "$CANDIDATES" 2>/dev/null
}
lower() { printf '%s' "$1" | tr 'A-Z' 'a-z'; }
case "${1:-}" in
  --common)
    shift; [ $# -gt 0 ] || { say "使い方: pre-push.sh --common <語>..."; exit 1; }
    n=0; bad=0
    for w in "$@"; do
      kind="$(W="$(lower "$w")" awk -F'\t' 'tolower($2)==ENVIRON["W"]{print $1; exit}' "$CANDIDATES" 2>/dev/null)"
      if [ -z "$kind" ]; then say "記録しなかった: ${w}（最後に止まったときの候補に無い）"; bad=1
      elif needs_user "$kind"; then say "記録しなかった: ${w}（${kind}。利用者に聞き、公開してよいと答えたら --approved で記録する）"; bad=1
      elif firm="$(part_of_firm "$(lower "$w")")" && [ -n "$firm" ]; then
        say "記録しなかった: ${w}（利用者に聞く語「${firm}」の一部。利用者が公開してよいと答えたら --approved で記録する）"; bad=1
      else printf '%s\t%s\t%s\n' "$(lower "$w")" "$kind" "$(date +%Y-%m-%d)" >>"$COMMON_WORDS" || exit 1; n=$((n + 1)); fi
    done
    echo "pre-push --common: ${n} 語を、一般語・技術用語として記録した"
    exit "$bad" ;;
  --approved)
    shift; [ $# -gt 0 ] || { say "使い方: pre-push.sh --approved <語>..."; exit 1; }
    f="$(local_file .public-check.known)" || f="${main:-$root}/.public-check.known"
    (cd "$(dirname "$f")" && git check-ignore -q .public-check.known) ||
      { say "記録しなかった: .public-check.known が .gitignore に無い。足してからもう一度実行する（語の一覧をコミットしないため）。"; exit 1; }
    [ ! -s "$f" ] || [ -z "$(tail -c 1 "$f")" ] || echo >>"$f"
    printf '%s\n' "$@" >>"$f" || exit 1
    echo "pre-push --approved: $# 語を、利用者が公開してよいと答えた語として .public-check.known に足した"
    exit 0 ;;
  --list-common) [ ! -f "$COMMON_WORDS" ] || sort -u "$COMMON_WORDS"; exit 0 ;;
  --reviewed)
    say "pre-push --reviewed は廃止した（決定 0045）。確認はコミットではなく語ごとに記録する。"
    say "push するか --check を実行し、出てきた語を --common（一般語・技術用語）か --approved（利用者が公開してよいと答えた語）で記録する。"
    exit 1 ;;
esac

# ---- 何を検査するか ----
# pushes: 1 行に「<先端> <push 先の ref>」
mode=push; url=""; text=""; pushes=""; ref="-"
case "${1:-}" in
  --check|--check-text)
    mode="${1#--}"; what="${2:-}"; shift; [ $# -eq 0 ] || shift
    while [ $# -gt 0 ]; do
      case "$1" in
        --url) url="${2:-}" ;;
        --ref) ref="${2:-}" ;;
        *) say "分からない指定: $1"; say "[harness-gate] v=1 STOP reason=error"; exit 1 ;;
      esac
      shift; [ $# -eq 0 ] || shift
    done
    u="$(git remote get-url --push "$url" 2>/dev/null)" && url="$u"
    if [ "$mode" = check ]; then
      tip="$(git rev-parse -q --verify "${what}^{commit}" 2>/dev/null)" && [ -n "$what" ] && [ -n "$url" ] && [ -n "$ref" ] ||
        { say "使い方: pre-push.sh --check <commit> --url <URL か remote 名> [--ref <push 先の ref>]（commit が見つからないときもここに来る）"
          say "[harness-gate] v=1 STOP reason=error"; exit 1; }
      pushes="$tip $ref"
    else
      [ -f "$what" ] && [ -r "$what" ] || { say "ファイルを読めない: ${what}"; say "[harness-gate] v=1 STOP reason=error"; exit 1; }
      text="$(cd "$(dirname "$what")" && pwd)/$(basename "$what")"
    fi ;;
  *)
    url="${2:-${1:-origin}}"
    while read -r lref lsha rref rsha; do
      [ -n "${rsha:-}" ] || continue
      case "$lsha" in *[!0]*) ;; *) continue ;; esac     # 削除は何も公開しない
      pushes="${pushes}${lsha} ${rref}
"
    done
    [ -n "$pushes" ] || exit 0 ;;
esac
pushes="$(printf '%s' "$pushes" | sed '/^$/d')"
tips="$(printf '%s\n' "$pushes" | cut -d' ' -f1 | paste -sd, -)"
each_push() { # <関数>  先端と ref を渡して呼ぶ
  local a b
  while read -r a b; do [ -n "$a" ] && "$1" "$a" "$b"; done <<EOF2
$pushes
EOF2
}

if [ "$mode" = push ] && in_cloud && [ ! -f "$common_dir/harness-cloud-ready" ]; then
  say "agent-harness: クラウドの準備が済んでいないので push を止めた。何も push していない。"
  say "  準備の記録: ${CLOUD_DIR}/setup.log。commit は残し、止まったことと記録の最後の行を返答に書いて終える。--no-verify で避けない。"
  say "[harness-gate] v=1 STOP reason=setup tip=${tips}"
  exit 1
fi

# ---- 公開かどうか ----
# クラウドでは通信に認証が足され、非公開のリポジトリも認証なしの HTTP で読めてしまう（2027-01-03 に確認）。
# GitHub の API だけを見て、答えが取れなければ「確認できない」= 公開と同じ扱いにする。
cloud_visibility() { # <ホスト> <パス>
  local name got
  name="${2%.git}"
  case "$1" in github.com) ;; *) WHY="クラウドでは github.com のリポジトリだけを確認できる"; return ;; esac
  got="$(GH_PROMPT_DISABLED=1 gh api "repos/${name}" --jq .private </dev/null 2>/dev/null)"
  case "$got" in true) VIS=private ;; false) VIS=public ;; *) WHY="gh api で公開状態を取れない" ;; esac
}
# TARGET に表示用の名前（認証情報は落とす）、VIS に local / public / private / unknown、WHY に確認できない理由
TARGET="push 先"; VIS=unknown; WHY=""
visibility() {
  local scheme=https rest host path res
  case "$url" in
    file://*|/*|./*|../*|[A-Za-z]:[/\\]*) VIS=local; return ;;
    http://*|https://*|ssh://*|git+ssh://*|ssh+git://*|git://*)
      rest="${url#*://}"; host="${rest%%/*}"; host="${host##*@}"; path="${rest#*/}"
      case "$url" in
        http://*) scheme=http ;;
        https://*) ;;
        *) host="${host%%:*}" ;;                    # ssh / git のポートは HTTP では使えない
      esac ;;
    *:*) host="${url%%:*}"; host="${host##*@}"; path="${url#*:}" ;;
    *) if [ -d "$url" ]; then VIS=local; else WHY="push 先の URL を読み取れない"; fi; return ;;
  esac
  case "$url" in
    http://*|https://*) ;;
    *) # ~/.ssh/config の別名（git@github-work:… など）を実際のホスト名に直す
      if command -v ssh >/dev/null 2>&1; then
        res="$(ssh -G -- "$host" </dev/null 2>/dev/null | awk '$1=="hostname"{print $2; exit}')"
        [ -n "$res" ] && host="$res"
      fi
      case "$host" in ssh.github.com|altssh.gitlab.com|altssh.bitbucket.org) host="${host#*ssh.}" ;; esac ;;
  esac
  while :; do case "$path" in /*) path="${path#/}" ;; */) path="${path%/}" ;; *) break ;; esac; done
  TARGET="${host}/${path}"
  if in_cloud; then cloud_visibility "$host" "$path"; return; fi
  command -v curl >/dev/null 2>&1 || { WHY="curl が無い"; return; }
  # -q: ~/.curlrc を読まない（認証を足されると、非公開のリポジトリが公開に見える）
  res="$(curl -q -sL --proto '=http,https' --max-time 8 -H 'Git-Protocol: version=2' -o /dev/null \
    -w '%{http_code} %{content_type}' "${scheme}://${host}/${path}/info/refs?service=git-upload-pack" </dev/null 2>/dev/null)"
  case "$res" in
    "200 application/x-git-upload-pack-advertisement"*) VIS=public ;;
    "401 "*) VIS=private ;;
    *) WHY="HTTP の応答が ${res%% *}（000 は接続できない）" ;;
  esac
}
if [ -n "$url" ]; then visibility; else VIS=unchecked; TARGET="送り先"; fi
skip_line() { say "[harness-gate] v=1 SKIP visibility=${VIS} ref=$2 tip=$1"; }
case "$VIS" in
  local|private)
    if [ "$mode" = check-text ]; then skip_line - -; else each_push skip_line; fi
    exit 0 ;;
esac

cd "$root" || exit 1
work="$(mktemp -d)" || exit 1
trap 'rm -rf "$work"' EXIT
reasons=""; notes=""
because() { case ",$reasons," in *",$1,"*) ;; *) reasons="${reasons:+$reasons,}$1" ;; esac; }

# ---- 基点: push 先の実際の ref で決める ----
# 手元の追跡 ref（refs/remotes/…）は使わない。remote の URL を別のリポジトリに差し替えた直後は、前の push 先の
# 状態が残っていて「もう上がっている」と誤る（非公開のリポジトリの履歴を、新しい公開リポジトリへ出すとき）。
bases=""
have() { git cat-file -e "${1}^{commit}" 2>/dev/null; }
remote_sha() { awk -v r="refs/heads/$1" '$1!="ref:" && $2==r{print $1; exit}' "$work/refs"; }
fetch_tip() { # <ブランチ>  先端のコミットが手元に無ければ取ってきて（ref は作らない）、ハッシュを出す
  local sha; sha="$(remote_sha "$1")"; [ -n "$sha" ] || return 1
  have "$sha" || GIT_TERMINAL_PROMPT=0 git fetch -q --no-tags --no-write-fetch-head "$url" "refs/heads/$1" </dev/null >/dev/null 2>&1
  have "$sha" && printf '%s' "$sha"
}
if [ -n "$url" ]; then
  if GIT_TERMINAL_PROMPT=0 git ls-remote --symref "$url" HEAD 'refs/heads/*' </dev/null >"$work/refs" 2>/dev/null; then
    def="$(sed -n 's|^ref: refs/heads/\(.*\)[[:space:]]HEAD$|\1|p' "$work/refs" | head -1)"
    names_b=""
    if [ -n "$def" ] && sha="$(fetch_tip "$def")"; then
      names_b="$(git show "${sha}:.harness/checks.sh" 2>/dev/null |
        sed -n 's/^[[:space:]]*PUSH_BASES=["'"'"']\{0,1\}\([^"'"'"'#]*\).*/\1/p' | tail -1)"
    fi
    set -f
    for b in $names_b; do sha="$(fetch_tip "$b")" && bases="$bases $sha"; done
    set +f
    # 登録が無いか、登録したブランチが 1 つも push 先に無ければ、既定ブランチだけ
    if [ -z "$bases" ] && [ -n "$def" ]; then sha="$(fetch_tip "$def")" && bases="$sha"; fi
  else
    because error; notes="${notes}- push 先のブランチの一覧を取れない（接続か認証を確かめる）。
"
  fi
fi
# クラウドの会話を始めた時点のコミット（公開済み）。手元の確認の記録はクラウドに無いので、始める前の語で止めない
if [ "$mode" = push ] && in_cloud && start="$(cat "$common_dir/harness-cloud-start" 2>/dev/null)" && [ -n "$start" ] && have "$start"; then
  bases="$bases $start"
fi
# 語の間の空白は 1 つにする（gitleaks は --log-opts を空白 1 つずつで区切り、重なると空の引数を git に渡す）
# shellcheck disable=SC2086
bases="$(printf '%s\n' $bases | awk 'NF && !s[$0]++' | paste -sd' ' -)"
not=""; [ -z "$bases" ] || not=" --not $bases"

# ---- 検査の道具 ----
find_leak_audit() {
  local b
  if [ -n "${LEAK_AUDIT_DIR:-}" ] && [ -f "$LEAK_AUDIT_DIR/scripts/scan.py" ]; then echo "$LEAK_AUDIT_DIR"; return; fi
  if in_cloud && [ -f "$CLOUD_DIR/leak-audit/scripts/scan.py" ]; then echo "$CLOUD_DIR/leak-audit"; return; fi
  for b in "${CLAUDE_CONFIG_DIR:-}" "$HOME"/.claude* "$HOME/.agents" "$HOME/.codex"; do
    if [ -n "$b" ] && [ -f "$b/skills/leak-audit/scripts/scan.py" ]; then echo "$b/skills/leak-audit"; return; fi
  done
  # plugin のキャッシュには古いものも残るので、新しい順に見る
  ls -dt "$HOME"/.claude*/plugins/cache/*/*/*/leak-audit 2>/dev/null | while IFS= read -r b; do
    if [ -f "$b/scripts/scan.py" ]; then echo "$b"; break; fi
  done
}
PY=""
for p in python3 python "py -3"; do
  # shellcheck disable=SC2086
  if $p -c 'import sys; sys.exit(sys.version_info < (3, 8))' </dev/null >/dev/null 2>&1; then PY="$p"; break; fi
done
la="$(find_leak_audit)"
missing=""
[ -n "$la" ] || missing="$missing leak-audit スキル（agent-skills リポジトリの install.sh で入る）。"
[ -n "$PY" ] || missing="$missing Python 3.8 以上。"
command -v gitleaks >/dev/null 2>&1 || missing="$missing gitleaks（brew install gitleaks / scoop install gitleaks）。"
command -v uv >/dev/null 2>&1 || missing="$missing uv（brew install uv / scoop install uv）。"
if [ -n "$la" ] && ! grep -q -- '"--timeout"' "$la/scripts/find_candidates.py" 2>/dev/null; then
  missing="$missing 新しい leak-audit（今のものは push の範囲だけを見る指定に対応していない。agent-skills を更新する）。"
fi

terms="$(local_file .public-check.local)" || terms=""
local_terms="$terms"
known="$(local_file .public-check.known)" || known=/dev/null

# 自分の非公開リポジトリの名前（決定 0032）。手で登録しなくても止まるように、gh で 1 日 1 回集めて .git の中に置く。
# gh が無い・失敗したときは前回の一覧を使い、それも無ければ注意だけ出して続ける（gh の無い PC で push できなくなるため）。
names="$common_dir/harness-private-names"
if [ -z "$(find "$names" -mmin -1440 2>/dev/null)" ] && command -v gh >/dev/null 2>&1; then
  if got="$(GH_PROMPT_DISABLED=1 gh repo list --visibility private --limit 1000 --json name -q '.[].name' </dev/null 2>/dev/null)"; then
    printf '%s\n' "$got" >"$names.$$" && mv -f "$names.$$" "$names"
  fi
fi
if [ -s "$names" ]; then
  [ -z "$terms" ] || { cat "$terms"; echo; } >"$work/terms"
  # 公開してよいと確認済みの名前と 2 文字以下は除く。区切り（- _ .）は空白や区切り無しでも当て、英数字の途中には当てない
  # NR==FNR は使わない（1 つ目のファイルが空だと、2 つ目を 1 つ目と取り違えて何も登録しない）
  awk 'FILENAME == ARGV[1] { sub(/\r$/, ""); k[tolower($0)] = 1; next }
    { sub(/\r$/, "") } length($0) > 2 && !(tolower($0) in k) {
      gsub(/[-_.]+/, "[-_. ]?"); print "(?<![A-Za-z0-9])" $0 "(?![A-Za-z0-9])" }' "$known" "$names" >>"$work/terms"
  terms="$work/terms"
fi

# ---- 1. 秘密情報と登録済みの語 ----
scan() { # scan.py の引数
  if [ -n "$terms" ]; then set -- --terms "$terms" "$@"; fi
  # shellcheck disable=SC2086
  $PY "$la/scripts/scan.py" --quiet "$@" </dev/null >"$work/scan" 2>&1 && return 0
  detail <"$work/scan"; because leak
}
leaks() { # gitleaks の引数。中の git が失敗しても 0 で終わるので、エラーの出力があれば失敗とみなす
  local rc
  gitleaks "$@" --redact --no-banner --log-level error -v >"$work/gl" 2>"$work/gl-err" <"${text:-/dev/null}"; rc=$?
  [ "$rc" = 0 ] && [ ! -s "$work/gl-err" ] && return 0
  cat "$work/gl" "$work/gl-err" | detail; because leak
}

# ---- 2. 誰も確認していない名前 ----
UV_NET=--offline     # 辞書が手元にあればネットワークに出ない
uv_python() { uv run -q $UV_NET --no-project --python 3 --with "$JANOME" --with "$WORDFREQ" python "$@" </dev/null; }
if command -v uv >/dev/null 2>&1; then uv_python -c 'import janome, wordfreq' >/dev/null 2>&1 || UV_NET=""; fi
# 名前の候補出しにかける時間の上限（秒。この検査全体の始まりから数える）。超えたら通さずに止める
NAMES_LIMIT="${HARNESS_NAMES_TIMEOUT:-180}"
common_n=0; approved_n=0
: >"$work/unknown"
unknown_names() { # find_candidates.py の引数。確認済みの語を除いた残りを $work/unknown に足す
  local b left rc
  set -f; for b in $bases; do set -- "$@" --base "$b"; done; set +f
  left=$((NAMES_LIMIT - SECONDS)); [ "$left" -gt 0 ] || left=1
  uv_python "$la/scripts/find_candidates.py" --names --strict --top 0 --timeout "$left" --known /dev/null "$@" \
    >"$work/cand" 2>"$work/cand-err"; rc=$?
  if [ "$rc" = 3 ]; then
    detail <"$work/cand-err"; because error
    notes="${notes}- 名前の候補を出す検査が ${NAMES_LIMIT} 秒で終わらなかったので、通さずに止めた。PC の負荷が高ければ下がってからやり直す。
  差分が大きいだけなら、環境変数 HARNESS_NAMES_TIMEOUT=<秒> で上限を延ばせる。
"
    return
  elif [ "$rc" != 0 ]; then
    detail <"$work/cand-err"; because missing-tool
    notes="${notes}- 名前の候補を出せなかった（上の出力）。辞書（janome と wordfreq）は uv が取ってくるので、ネットワークを確かめる。
"
    return
  fi
  cut -f1 "$COMMON_WORDS" 2>/dev/null >"$work/common"
  awk -F'\t' -v out="$work/unknown" '
    FILENAME==ARGV[1] { sub(/\r$/, ""); if ($0 != "") ok[tolower($0)]=1; next }
    FILENAME==ARGV[2] { common[tolower($0)]=1; next }
    /^#/ || NF<4 { next }
    { t=tolower($3) }
    t in ok { a++; next }
    t in common { c++; next }
    { print $2 "\t" $3 "\t" $4 >>out }
    END { print c+0, a+0 }' "$known" "$work/common" "$work/cand" >"$work/n"
  read -r c a <"$work/n"; common_n=$((common_n + c)); approved_n=$((approved_n + a))
}

check_push() { # <先端> <push 先の ref>
  local sha="$1" ref="$2"
  set --; [ "$ref" = - ] || set -- --ref "$ref"
  scan --range "${sha}${not}" "$@"
  leaks git "--log-opts=${sha}${not}" .
  if [ "$(git cat-file -t "$sha" 2>/dev/null)" = tag ]; then
    git cat-file tag "$sha" | sed '1,/^$/d' >"$work/tag"
    scan --text "$work/tag"
    unknown_names --text "$work/tag"
  fi
  git rev-parse -q --verify "${sha}^{commit}" >/dev/null 2>&1 || { because error; notes="${notes}- コミットでないものを指す ref は検査できない。
"; return; }
  unknown_names --range "${sha}${not}" "$@"
}
if [ -n "$missing" ]; then because missing-tool
elif [ -z "$reasons" ]; then
  if [ "$mode" = check-text ]; then scan --text "$text"; leaks stdin; unknown_names --text "$text"
  else each_push check_push; fi
fi
if [ -s "$work/unknown" ]; then
  because unknown-names
  sort -u "$work/unknown" -o "$work/unknown"
  cp "$work/unknown" "$CANDIDATES"
fi

[ -s "$names" ] || [ -n "$local_terms" ] || say "agent-harness: 注意: 非公開リポジトリの名前を集められず（gh が無いか、ログインしていない）、登録済みの語の一覧（.public-check.local）も無い。一般的な単語と同じ名前は見つけられない。"
if [ -z "$reasons" ]; then
  pass_line() { say "[harness-gate] v=1 PASS visibility=${VIS} ref=$2 tip=$1 base=$(printf '%s' "$bases" | tr ' ' ,) unknown=0 common=${common_n} approved=${approved_n}"; }
  if [ "$mode" = check-text ]; then pass_line - -; else each_push pass_line; fi
  exit 0
fi

# ---- 止めた理由と直し方 ----
self="bash .harness/scripts/pre-push.sh"
say ""
case "$mode,$VIS" in
  push,public) say "agent-harness: 公開リポジトリ（${TARGET}）への push を止めた。何も push していない。" ;;
  push,*) say "agent-harness: push 先（${TARGET}）が公開かどうかを確認できない（${WHY}）ので、公開とみなして push を止めた。何も push していない。" ;;
  *) say "agent-harness: 検査に通らなかった。" ;;
esac
[ -z "$missing" ] || { say "- 検査に要るものが無い:${missing}"
  say "  直し方: 入れてからやり直す（leak-audit の場所は環境変数 LEAK_AUDIT_DIR でも渡せる）。"; }
[ -z "$notes" ] || printf '%s' "$notes" >&2
case ",$reasons," in *,leak,*)
  say "- 秘密情報・登録済みの語・自分の非公開リポジトリの名前のどれかが見つかったか、検査が失敗した（上の出力）。"
  say "  直し方: push していないコミットを書き換えて消す（直前なら git commit --amend、それより前なら git rebase -i）。"
  say "  ref 名なら名前を変える。公開してよい文の誤検出なら、その行に当たる正規表現を .leak-audit-allow に足す。"
  say "  非公開リポジトリの名前でも、公開してよいと利用者が決めたものや、一般的な単語と同じだけのものは、利用者に確かめてから ${self} --approved <名前> で記録する。" ;;
esac
case ",$reasons," in *,unknown-names,*)
  say "- 誰も確認していない名前の候補がある（種類、語、場所）:"
  # 種類ごとに先頭の 30 件だけ出す（AI の文脈に全部入るため。基点が古いと 1 万件を超える）
  awk -F'\t' -v max=30 '
    $1!=k { if (n>max) print k "\tほか " n-max " 件"; k=$1; n=0 }
    { if (++n<=max) print }
    END { if (n>max) print k "\tほか " n-max " 件" }' "$work/unknown" | detail
  n="$(wc -l <"$work/unknown" | tr -d ' ')"
  say "  全 ${n} 件の一覧: ${CANDIDATES}"
  [ "$n" -le 300 ] || say "  候補が多いので、基点が古い可能性がある。公開済みで確認済みのブランチがほかにあるなら、push 先の既定ブランチの .harness/checks.sh に PUSH_BASES=\"main stage4\" のように書く（利用者に確かめてから）。"
  say "  1. 一般語と技術用語だけで説明できる語は、AI が判定してよい: ${self} --common <語>..."
  say "  2. 人名・会社名・製品名・ほかのプロジェクトの名前らしい語と、迷う語は、AI が確認済みにしない。push もしない。"
  say "     「このリポジトリのコードで定義した名前だから」は、通す理由にならない。commit を残し、語と場所と直し方の案を返答に書き、公開してよいかを利用者に聞いて終える。"
  say "  3. 利用者が公開してよいと答えた語だけを記録する: ${self} --approved <語>..."
  say "     公開しない語は、push していないコミットから消し、.public-check.local に足す（コミットしない）。" ;;
esac
say "直してからやり直す。--no-verify で避けない。"
say "[harness-gate] v=1 STOP reason=${reasons} tip=${tips:--}"
exit 1
