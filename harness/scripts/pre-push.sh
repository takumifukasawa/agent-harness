#!/usr/bin/env bash
# agent-harness managed: git の pre-push hook の本体（決定 0028）。.githooks/pre-push から呼ばれる。
# git が呼ぶので、エージェントの push だけでなく、ターミナルや Claude Code の `!` からの push でも動く。
#
# push 先が公開リポジトリか、公開状態を確認できないときだけ、次の 2 つを求める。どちらかが欠ければ push を止める。
#   1. push する範囲（内容・コミットメッセージ・ファイル名・ref 名・注釈付きタグの文）に、秘密情報、登録済みの語、自分の非公開リポジトリの名前が無い。
#      検査は leak-audit スキルの scan.py と gitleaks。無ければ検査できないので止める
#   2. 未登録の固有名詞の候補を人が確認した記録が、push する先端（かその子孫）にある。記録の付け方:
#        bash .harness/scripts/pre-push.sh --reviewed [<ref>...]     （省くと HEAD）
#      候補が非公開の名前かどうかは機械では決められないので、この hook は記録の有無だけを見る
#
# 公開かどうかは、push 先を認証なしの HTTP で読めるかで決める（読める = 公開、401 = 非公開、ほか = 確認できない）。
# ローカルのパスへの push は見ない。
#
# これはうっかりを防ぐ関門で、境界ではない。git push --no-verify で迂回でき、記録はエージェントでも付けられる。
# 非公開のまま push したリポジトリを後から公開に変える操作も、push ではないので止まらない。
set -u

RECORD_NAME="harness-public-reviewed"
say() { printf '%s\n' "$*" >&2; }

record_file() { # worktree の間で共有する（記録はコミットに付くので、どの作業ツリーから push しても同じ）
  local d
  d="$(git rev-parse --git-common-dir 2>/dev/null)" && d="$(cd "$d" 2>/dev/null && pwd)" || return 1
  printf '%s/%s' "$d" "$RECORD_NAME"
}

if [ "${1:-}" = "--reviewed" ]; then
  shift
  [ $# -gt 0 ] || set -- HEAD
  rec="$(record_file)" || { say "pre-push --reviewed: git のリポジトリの中で実行する"; exit 1; }
  for r in "$@"; do
    c="$(git rev-parse -q --verify "${r}^{commit}" 2>/dev/null)" ||
      { say "pre-push --reviewed: ${r} がコミットとして解決できない"; exit 1; }
    printf '%s\t%s\n' "$c" "$(date +%Y-%m-%dT%H:%M:%S%z)" >>"$rec" || exit 1
    echo "pre-push --reviewed: 候補を確認した記録を付けた: $(git log -1 --format='%h %s' "$c")"
  done
  exit 0
fi

# ---- push される ref（git が標準入力で渡す: <local ref> <local sha> <remote ref> <remote sha>） ----
remote="${1:-origin}"; url="${2:-$remote}"
is_zero() { case "$1" in *[!0]*) return 1 ;; esac; return 0; }
pushes=""
while read -r lref lsha rref rsha; do
  [ -n "${rsha:-}" ] || continue
  is_zero "$lsha" && continue                       # 削除は何も公開しない
  pushes="${pushes}${lsha} ${rref} ${rsha}
"
done
[ -n "$pushes" ] || exit 0

# ---- 公開かどうか ----
# TARGET に表示用の名前（認証情報は落とす）、VIS に local / public / private / unknown、WHY に確認できない理由
TARGET="$remote"; VIS=unknown; WHY=""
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
visibility
case "$VIS" in local|private) exit 0 ;; esac

root="$(git rev-parse --show-toplevel)" || exit 1
cd "$root" || exit 1
main="$(git worktree list --porcelain 2>/dev/null | sed -n '1s/^worktree //p')"

# ---- push 先にまだ無い範囲 ----
# 手元の追跡 ref（refs/remotes/…）は使わない。remote の URL を別のリポジトリに差し替えた直後は、前の push 先の
# 状態が残っていて「もう上がっている」と誤る（非公開のリポジトリの履歴を、新しい公開リポジトリへ出すとき）。
known=""                                            # push 先にあり、手元にもあるコミット
need_heads=0
while read -r lsha rref rsha; do
  [ -n "$lsha" ] || continue
  if ! is_zero "$rsha" && git cat-file -e "${rsha}^{commit}" 2>/dev/null; then known="$known $rsha"; else need_heads=1; fi
done <<EOF2
$pushes
EOF2
if [ "$need_heads" = 1 ]; then                      # 新しい ref。取れなければ除かず、全履歴を見る
  known="$known $(GIT_TERMINAL_PROMPT=0 git ls-remote --heads "$url" </dev/null 2>/dev/null | cut -f1 |
    git cat-file --batch-check='%(objectname) %(objecttype)' 2>/dev/null | awk '$2=="commit" && !s[$1]++{print $1}' | tr '\n' ' ')"
fi
# 語の間の空白は 1 つにする（gitleaks は --log-opts を空白 1 つずつで区切り、重なると空の引数を git に渡す）
# shellcheck disable=SC2086
known="$(printf '%s ' $known)"; known="${known% }"
not=""
[ -n "$(printf '%s' "$known" | tr -d ' ')" ] && not=" --not $known"

# ---- 1. 秘密情報と登録済みの語 ----
find_leak_audit() {
  local b
  if [ -n "${LEAK_AUDIT_DIR:-}" ] && [ -f "$LEAK_AUDIT_DIR/scripts/scan.py" ]; then echo "$LEAK_AUDIT_DIR"; return; fi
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

# 登録済みの語は gitignore するので、linked worktree には無い。そのときは main の作業ツリーのものを使う
terms=""
for p in "$root/.public-check.local" "$main/.public-check.local"; do
  if [ -f "$p" ]; then terms="$p"; break; fi
done
local_terms="$terms"

# 自分の非公開リポジトリの名前（決定 0032）。手で登録しなくても止まるように、gh で 1 日 1 回集めて .git の中に置く。
# gh が無い・失敗したときは前回の一覧を使い、それも無ければ注意だけ出して続ける（gh の無い PC で push できなくなるため）。
names="$(git rev-parse --git-common-dir)/harness-private-names"
if [ -z "$(find "$names" -mmin -1440 2>/dev/null)" ] && command -v gh >/dev/null 2>&1; then
  if got="$(GH_PROMPT_DISABLED=1 gh repo list --visibility private --limit 1000 --json name -q '.[].name' </dev/null 2>/dev/null)"; then
    printf '%s\n' "$got" >"$names.$$" && mv -f "$names.$$" "$names"
  fi
fi
work="$(mktemp -d)" || exit 1
trap 'rm -rf "$work"' EXIT
if [ -s "$names" ]; then
  kn=/dev/null
  for p in "$root/.public-check.known" "$main/.public-check.known"; do
    if [ -f "$p" ]; then kn="$p"; break; fi
  done
  [ -z "$terms" ] || { cat "$terms"; echo; } >"$work/terms"
  # 公開してよいと確認済みの名前と 2 文字以下は除く。区切り（- _ .）は空白や区切り無しでも当て、英数字の途中には当てない
  # NR==FNR は使わない（1 つ目のファイルが空だと、2 つ目を 1 つ目と取り違えて何も登録しない）
  awk 'FILENAME == ARGV[1] { sub(/\r$/, ""); k[tolower($0)] = 1; next }
    { sub(/\r$/, "") } length($0) > 2 && !(tolower($0) in k) {
      gsub(/[-_.]+/, "[-_. ]?"); print "(?<![A-Za-z0-9])" $0 "(?![A-Za-z0-9])" }' "$kn" "$names" >>"$work/terms"
  terms="$work/terms"
fi

scan() { # scan.py の引数
  if [ -n "$terms" ]; then set -- --terms "$terms" "$@"; fi
  # shellcheck disable=SC2086
  $PY "$la/scripts/scan.py" --quiet "$@" </dev/null >&2
}
leaks() { # <範囲>。gitleaks は中の git が失敗しても 0 で終わるので、エラーの出力があれば失敗とみなす
  local err rc
  err="$(gitleaks git "--log-opts=$1" --redact --no-banner --log-level error -v . </dev/null 2>&1 >&3)"; rc=$?
  [ -z "$err" ] || say "$err"
  [ "$rc" = 0 ] && [ -z "$err" ]
} 3>&2
hits=0; unreviewed=""
rec="$(record_file)" || exit 1
is_reviewed() { # <コミット>。記録のあるコミットの祖先は、そのときの確認の範囲に含まれる
  local s
  [ -f "$rec" ] || return 1
  for s in $(tail -n 300 "$rec" | cut -f1 | sort -u); do
    [ "$s" = "$1" ] && return 0
    git merge-base --is-ancestor "$1" "$s" 2>/dev/null && return 0
  done
  return 1
}
while read -r lsha rref rsha; do
  [ -n "$lsha" ] || continue
  if [ -z "$missing" ]; then
    scan --range "${lsha}${not}" --ref "$rref" || hits=1
    leaks "${lsha}${not}" || hits=1
    if [ "$(git cat-file -t "$lsha" 2>/dev/null)" = tag ]; then
      tmp="$(mktemp)" || exit 1
      git cat-file tag "$lsha" | sed '1,/^$/d' >"$tmp"
      scan --text "$tmp" || hits=1
      rm -f "$tmp"
    fi
  fi
  c="$(git rev-parse -q --verify "${lsha}^{commit}" 2>/dev/null)" || continue   # コミットでないものを指すタグ
  # shellcheck disable=SC2086
  if ! new="$(git rev-list -n 1 "$c" $not 2>/dev/null)"; then new="$c"; fi
  [ -n "$new" ] || continue
  is_reviewed "$c" || unreviewed="$unreviewed $(git rev-parse --short "$c")"
done <<EOF3
$pushes
EOF3

[ -s "$names" ] || [ -n "$local_terms" ] || say "agent-harness: 注意: 非公開リポジトリの名前を集められず（gh が無いか、ログインしていない）、登録済みの語の一覧（.public-check.local）も無いので、固有名詞は検査していない。"
[ "$hits" = 0 ] && [ -z "$missing" ] && [ -z "$unreviewed" ] && exit 0

say ""
if [ "$VIS" = public ]; then say "agent-harness: 公開リポジトリ（${TARGET}）への push を止めた。何も push していない。"
else say "agent-harness: push 先（${TARGET}）が公開かどうかを確認できない（${WHY}）ので、公開とみなして push を止めた。何も push していない。"; fi
if [ -n "$missing" ]; then
  say "- 検査に要るものが無い:${missing}"
  say "  直し方: 入れてから push し直す（leak-audit の場所は環境変数 LEAK_AUDIT_DIR でも渡せる）。"
fi
if [ "$hits" = 1 ]; then
  say "- 秘密情報・登録済みの語・自分の非公開リポジトリの名前のどれかが見つかったか、検査が失敗した（上の出力）。"
  say "  直し方: push していないコミットを書き換えて消す（直前なら git commit --amend、それより前なら git rebase -i）。"
  say "  ref 名なら名前を変える。公開してよい文の誤検出なら、その行に当たる正規表現を .leak-audit-allow に足す。"
  say "  非公開リポジトリの名前でも、公開してよいと利用者が決めたものや、一般的な単語と同じだけのものは、その名前を .public-check.known に足す（コミットしない）。"
fi
if [ -n "$unreviewed" ]; then
  say "- 未登録の固有名詞の候補を確認した記録が無い（先端:${unreviewed}）。"
  say "  直し方:"
  say "  1. 候補を出す: uv run --with janome --with wordfreq python \"${la:-<leak-audit の場所>}/scripts/find_candidates.py\" --history"
  say "  2. 人が候補を見て、公開してよいかを判断する（エージェントは候補を利用者に見せて判断を受ける。利用者が公開の push を先に承認しているときは、このリポジトリの中で付けた名前だけなら自分で進めてよい。人名・会社名・未公開の製品名・ほかのプロジェクトの名前や、迷う語は、直し方の案を添えて聞く）。出現数の多い順なので、切れたら --top を上げる。"
  say "     公開しない名前は .public-check.local に足し、コミットから消す。公開してよい語は .public-check.known に足すと、次から新しい語だけが出る（どちらもコミットしない）。"
  say "  3. 記録を付ける: bash .harness/scripts/pre-push.sh --reviewed$(printf '%s' "$unreviewed")"
fi
say "直してから push し直す。--no-verify で避けない。"
exit 1
