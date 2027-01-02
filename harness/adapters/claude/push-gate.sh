#!/usr/bin/env bash
# agent-harness managed: Claude Code の PreToolUse hook。git push の前に、まだ push していない範囲が
# セキュリティの観点でレビュー済みであることを確かめる（1.2.0。docs/decisions/0014）。
#
# 流れ（レビューは push 1 回につき 1 回。commit ごとにはしない）:
#   1. push を頼まれたら、push していない範囲（git log --branches --not --remotes）をまとめてレビューする
#   2. 問題なしなら印を付ける:  bash .harness/scripts/push-gate.sh --stamp
#      （印は .git/harness-push-reviewed。git の中なのでコミットされない。付くのは今のブランチの先端だけ。別のものを
#      push するなら --stamp <ブランチやタグ>...、git push --all / --tags などなら --stamp --all。2.17.1）
#   3. 問題があれば直し、push していないコミットを書き換えてから（git commit --amend、
#      git reset --soft <push 済みの基点> で作り直す など）1 に戻る。上流に乗ったものは書き換えない
# この hook は、push する先端（push の引数から決める。refspec が無ければ今のブランチ）が印に載っているときだけ通す。
# 手元の他のブランチは見ない（1.9.1。worktree を共有すると、別の作業場のブランチも手元に並ぶ）。
# --all / --mirror / --tags、push.default=matching、remote.*.push、glob や解決できない refspec のときは手元の全部を見る。
# 先端が 1 つでも変われば（コミットを足した、書き換えた）印は効かなくなり、もう一度レビューが要る。
#
# 止めるもの（判定できない形は止める側に倒す）:
#   - force push（--force / -f / --force-with-lease / refspec の +。位置を問わない。2.17.0）
#   - 印の無い先端を push する push（--stamp と同じコマンドの push は、印が間に合わないので止まる）
#   - push する範囲のコミットメッセージ・追加行に claude.ai のリンク（セッション・artifact など）がある push
#     （--stamp もこのときは印を付けない。1.5.0）
#   - push する先端でフルの検査（harness check --full）が通った記録が無い push（1.8.0。.harness/checks.sh に
#     on を書いた検査があるときだけ。1.9.0。git config harness.pushRequiresCheck false で外せる）
#   - コミットを作る・取り込む操作（commit / merge / rebase / pull など）と push が同じコマンド
#     （hook は実行前に走るので、そのコマンドで作られるコミットは印と照らせない）
#   - 展開（$( ) ` ` ${ }）・eval・xargs・sh -c・--git-dir・GIT_DIR= を通した push、シェルを通す git の alias
# 通すもの: push していないコミットが無い push、すべてが --dry-run の push。
# push 先のリポジトリは cd / pushd / git -C を追って決める。ヒアドキュメントの中身はコマンドとして見ない。
#
# この hook はエージェントの push だけを見る。ターミナルや `!` からの push も見るのは git の pre-push
# （harness/scripts/pre-push.sh。公開リポジトリだけ。決定 0028）。止めた push を `!` で打つよう利用者に案内しない。
# 印はエージェントでも書ける。これは「レビュー前にうっかり push する」ことを止める関門で、
# 悪意のあるエージェントを止める境界ではない（Claude Code の docs も deny / ask を境界ではないと書く）。
# permissions.ask の Bash(git push *) は、2026-10-16 の実機（auto モード）で確認が出なかったので使わない。
set -u

STAMP_NAME="harness-push-reviewed"

# push の前にフルの検査を求めるか（always / base / never）。git config > checks.sh の PUSH_FULL_CHECK > 既定 never（2.8.0）。
# checks.sh は source しない（check() が走る）。行頭の PUSH_FULL_CHECK=… だけを読む。
push_full_check_mode() { # <作業ツリー>
  local v
  v="$(git -C "$1" config --get harness.pushRequiresCheck 2>/dev/null || true)"
  case "$v" in true) echo always; return ;; false) echo never; return ;; esac
  v="$(sed -n 's/^[[:space:]]*PUSH_FULL_CHECK=["'"'"']\{0,1\}\([a-z]*\).*/\1/p' "$1/.harness/checks.sh" 2>/dev/null | tail -1)"
  case "$v" in always|base) echo "$v" ;; *) echo never ;; esac
}

# PUSH_FULL_CHECK=base のとき、push 先のブランチが基点（PUSH_BASES。無ければ既定ブランチ）かどうか（決定 0045）。
# push 先を 1 つずつ決められない push（--all、タグ、detached HEAD など）は基点への push とみなす（求める側に倒す）。
pushes_to_base() { # <リポジトリ> <push 先のブランチ（空白区切り）| *>
  local bases b d
  [ "$2" != "*" ] && [ -n "$2" ] || return 0
  bases="$(sed -n 's/^[[:space:]]*PUSH_BASES=["'"'"']\{0,1\}\([^"'"'"'#]*\).*/\1/p' "$1/.harness/checks.sh" 2>/dev/null | tail -1)"
  if [ -z "$(printf '%s' "$bases" | tr -d ' ')" ]; then
    bases="$(git -C "$1" symbolic-ref -q --short refs/remotes/origin/HEAD 2>/dev/null)"; bases="${bases#*/}"
    [ -n "$bases" ] || bases="main master"
  fi
  for d in $2; do for b in $bases; do [ "$d" = "$b" ] && return 0; done; done
  return 1
}

# 未 push のコミットを持つ、ローカルのブランチ・タグ・HEAD の先端（重複なし）。HEAD を含めるのは、
# detached HEAD や rebase 中に `git push origin HEAD:main` するときのため。rev-list は 1 回だけ起動する
# （ref ごとに起動すると、タグの多いリポジトリで hook の timeout を超え、超えると素通りになる）。
unpushed_tips() { # <リポジトリ>
  local unpushed
  unpushed="$(git -C "$1" rev-list --branches --tags HEAD --not --remotes 2>/dev/null)" || return 0
  [ -n "$unpushed" ] || return 0
  { printf '%s\n' "$unpushed"; echo "--"
    git -C "$1" for-each-ref --format='%(objectname)' refs/heads refs/tags 2>/dev/null
    git -C "$1" rev-parse -q --verify HEAD 2>/dev/null
  } | awk '$0=="--"{r=1;next} !r{u[$0];next} ($0 in u) && !s[$0]++'
}

# claude.ai のセッション・artifact・チャット・共有のリンク（1.5.0）。公開されうる履歴に ID が残る。
# Remote Control のセッションの URL（Claude-Session: の行）や、Artifact の公開先の URL がコミットに乗りうる。
# {id} のような置き場の書き方は拾わない（ID の文字が続くものだけ）。
# 同じ正規表現を harness/scripts/doctor.sh（B15。追跡中のファイルに残ったリンク）も持つ。片方を直したら両方を直す（tests/doctor.sh の B15 が揃っているかを見る）。
CLAUDE_LINK_RE='claude\.ai/(code/)?(session_[A-Za-z0-9]+|artifact/[A-Za-z0-9_-]+|chat/[A-Za-z0-9_-]+|share/[A-Za-z0-9_-]+)'

# 未 push の範囲のコミットメッセージと、差分の追加行にある claude.ai のリンク（1 行 1 件:「<短い hash> <どこ>: <リンク>」）
# 範囲は <先端...> から上流に乗っていない分。先端を省くと、手元の全部のブランチ・タグ・HEAD。
claude_links() { # <リポジトリ> [<先端>...]
  local dir="$1"; shift
  [ $# -gt 0 ] || set -- --branches --tags HEAD
  git -C "$dir" log "$@" --not --remotes -p --no-color --no-ext-diff --format='%x01%h%n%B' 2>/dev/null |
    CLAUDE_LINK_RE="$CLAUDE_LINK_RE" awk '
      BEGIN { re=ENVIRON["CLAUDE_LINK_RE"] }
      index($0, "\001")==1 { h=substr($0,2); msg=1; next }
      msg && /^diff --git / { msg=0 }
      {
        where=""
        if (msg) where="メッセージ"
        else if (substr($0,1,1)=="+" && substr($0,1,4)!="+++ ") where="追加行"
        if (where!="" && match($0, re)) print h " " where ": " substr($0, RSTART, RLENGTH)
      }' | sort -u
}
links_fix='push していないコミットからリンクを外してから（メッセージは git commit --amend か git rebase -i の reword、ファイルは直して amend。上流に乗ったものは書き換えない）、もう一度レビューして印を付ける。Co-Authored-By: の行は残してよい。'

# ---- 印を付ける（レビューで問題なしと判断した後に、エージェントか人が実行する） ----
if [ "${1:-}" = "--stamp" ]; then
  gd="$(git rev-parse --absolute-git-dir 2>/dev/null)" || { echo "push-gate --stamp: git のリポジトリの中で実行する" >&2; exit 1; }
  shift
  # 印を付けるのは名指しされたものだけ（2.17.1）。無ければ今のブランチ（refspec の無い git push と同じ範囲）。
  # 手元の全部に付けると、レビューしていない別のブランチまで関門を通る
  if [ "${1:-}" = "--all" ] && [ $# -eq 1 ]; then
    what="手元のブランチとタグ"; tips="$(unpushed_tips .)"
  else
    [ $# -gt 0 ] || set -- HEAD
    what="$*"; tips=""
    for t in "$@"; do
      case "$t" in -*) echo "push-gate --stamp: ${t} は使えない。使い方: --stamp [<ブランチやタグ>... | --all]" >&2; exit 1 ;; esac
      c="$(git rev-parse -q --verify "$t^{commit}" 2>/dev/null)" ||
        { echo "push-gate --stamp: ${t} が見つからない。印は付けていない。push するブランチかタグの名前を渡す。" >&2; exit 1; }
      [ -n "$(git rev-list -1 "$c" --not --remotes 2>/dev/null)" ] || continue
      case " $tips " in *" $c "*) ;; *) tips="$tips $c" ;; esac
    done
  fi
  if [ -z "$tips" ]; then
    echo "push-gate --stamp: ${what} に push していないコミットは無い（印は要らない）。別のブランチを push するなら --stamp <ブランチ> と名指しする。"
    exit 0
  fi
  # 先端ごとに見る（1.9.1）。リンクのある先端があっても、ほかの先端には印を付ける
  now="$(date +%Y-%m-%dT%H:%M:%S%z)"; ok=""; bad=""
  for t in $tips; do
    links="$(claude_links . "$t")"
    if [ -n "$links" ]; then
      bad="$bad
  $(git log -1 --format='%h %s' "$t")$(git for-each-ref --points-at "$t" --format=' [%(refname:short)]' refs/heads refs/tags | tr -d '\n')
$(printf '%s\n' "$links" | sed 's/^/    /')"
    else
      printf '%s\t%s\n' "$t" "$now" >>"$gd/$STAMP_NAME"
      ok="$ok
  $(git log -1 --format='%h %s' "$t")"
    fi
  done
  [ -n "$ok" ] && echo "push-gate --stamp: レビュー済みの印を付けた:$ok"
  if [ -n "$bad" ]; then
    { echo "push-gate --stamp: 次の先端には印を付けなかった。push していないコミットに claude.ai のリンク（セッション・artifact など）がある:$bad"
      echo "$links_fix"
      echo "印を付けた先端（上の一覧）は、そのブランチだけを push すれば通る（例: git push origin <ブランチ>）。"; } >&2
    exit 1
  fi
  echo "印は付いた。push は別のコマンドで実行する（hook はコマンドの実行前に走るので、--stamp と同じコマンドの push は止まる）。"
  exit 0
fi

payload="$(cat)"

deny() { # 理由
  printf '{"hookSpecificOutput":{"hookEventName":"PreToolUse","permissionDecision":"deny","permissionDecisionReason":"%s"}}\n' "$1"
  exit 0
}

# --- コマンドの取り出し（harness/adapters/codex/deny.sh と同じやり方。jq があれば使う） ---
unescape_u_lines() { # 退避文字（\ の代わり）
  local first=0 line hex
  while IFS= read -r line; do
    if [ "$first" -eq 0 ]; then printf '%s' "$line"; first=1; continue; fi
    hex="${line:0:4}"; line="${line:4}"
    case "$hex" in
      005[cC]) printf '%s' "$1" ;;
      00[0-7][0-9a-fA-F]) printf "\\x${hex:2:2}" ;;
      *) printf '?' ;;
    esac
    printf '%s' "$line"
  done
}
json_unescape() {
  local s="$1" BS=$'\001'
  s="${s//\\\\/$BS}"
  case "$s" in
    *'\u'*)
      s="$(printf '%s\n' "$s" | sed 's/\\u/\
/g' | unescape_u_lines "$BS"; printf x)"
      s="${s%x}" ;;
  esac
  s="${s//\\\"/\"}"; s="${s//\\\//\/}"
  s="${s//\\n/$'\n'}"; s="${s//\\t/$'\t'}"; s="${s//\\r/$'\r'}"
  s="${s//\\b/ }"; s="${s//\\f/ }"
  printf '%s' "${s//$BS/\\}"
}
cmd=""
if command -v jq >/dev/null 2>&1; then
  cmd="$(printf '%s' "$payload" | jq -r '.tool_input.command | if type == "string" then . else empty end' 2>/dev/null || true)"
fi
if [ -z "$cmd" ]; then
  cmd="$(printf '%s' "$payload" | sed -n 's/.*"command"[[:space:]]*:[[:space:]]*"\(\([^"\\]*\(\\.\)*\)*\)".*/\1/p')"
  cmd="$(json_unescape "$cmd")"
fi
[ -n "$cmd" ] || exit 0
# hook に渡される作業ディレクトリ（Claude Code の Bash は cd をコール間で持ち越す）。無ければ hook の pwd
pcwd=""
if command -v jq >/dev/null 2>&1; then
  pcwd="$(printf '%s' "$payload" | jq -r '.cwd // empty' 2>/dev/null || true)"
fi
[ -n "$pcwd" ] || pcwd="$(printf '%s' "$payload" | sed -n 's/.*"cwd"[[:space:]]*:[[:space:]]*"\([^"\\]*\)".*/\1/p')"
# push の語が無く、push に展開される git の alias も無ければ見るまでもない（ほとんどのコマンドはここで抜ける）
push_aliases="$(git config --get-regexp '^alias\.' 2>/dev/null | awk '$0 ~ /push/ {sub(/^alias\./,"",$1); print $1}')"
has_push_word() { # <文字列>
  case "$1" in *push*) return 0 ;; esac
  local a
  for a in $push_aliases; do case "$1" in *"$a"*) return 0 ;; esac; done
  return 1
}
has_push_word "$cmd" || exit 0

# ヒアドキュメントの中身（ファイルに書く文章など）はコマンドではないので外す。
# 区切りの語（<<EOF / <<'EOF' / <<-"EOF"）を覚え、その語だけの行までを捨てる。
# ヒアストリング（<<<）は対象外。閉じの行が見つからなければ捨てずに戻す（止める側に倒す。
# 引用符の中の "<<EOF" のような、ヒアドキュメントでないものを取り違えたときもこれで救われる）。
cmd="$(printf '%s\n' "$cmd" | awk '
  skip { t=$0; sub(/^\t+/,"",t); buf=buf $0 "\n"; if (t==delim) { skip=0; buf="" } ; next }
  {
    print
    line=$0; gsub(/<<</,"   ",line)
    if (match(line, /<<-?[ \t]*["'\'']?[A-Za-z_][A-Za-z0-9_]*["'\'']?/)) {
      d=substr(line, RSTART, RLENGTH); sub(/^<<-?[ \t]*/,"",d); gsub(/["'\'']/,"",d); delim=d; skip=1; buf=""
    }
  }
  END { if (skip) printf "%s", buf }')"
has_push_word "$cmd" || exit 0

# 展開（$( ) ` ` ${ }）は、push が実際に見つかったコマンドでだけ止める（下の n_push の後）。
# 「git」と「push」の文字が離れて出てくるだけの、push ではないコマンドまで止めないため。

case "$cmd" in
  *GIT_DIR=*|*GIT_WORK_TREE=*) deny "agent-harness: push-gate: GIT_DIR / GIT_WORK_TREE を設定するコマンドの push は、どのリポジトリに効くかを判定できないので止めた。" ;;
esac

# --- git push を探す（区切りでコマンドに分け、語に分けてから見る。deny.sh と同じ正規化） ---
norm="${cmd//\\$'\n'/ }"
# リダイレクト（2>&1、>/dev/null、< in など）は語ごと外す。残すと push の引数（refspec）に見えてしまう
norm="$(printf '%s\n' "$norm" | sed -e 's/^#.*$//' -e 's/[[:space:]]#.*$//' \
  -e 's/[0-9]*[<>]&[0-9-]*//g' -e 's/[0-9&]*>>\{0,1\}[[:space:]]*[^[:space:];&|()]*//g' -e 's/[0-9]*<<*[[:space:]]*[^[:space:];&|()]*//g' |
  tr -d "\"'\\\\" | tr ';&|(){}' '\n\n\n\n\n\n\n' | tr '\t\r<>' '    ')"
takes_value() {
  case "$1" in -c|-C|--git-dir|--work-tree|--namespace|--config-env|--super-prefix|--exec-path) return 0;; esac
  return 1
}
abs_dir() { # <基準> <パス>  → 絶対パス（辿れなければ空）
  local d="$2"
  case "$d" in "~") d="$HOME" ;; "~/"*) d="$HOME/${d#\~/}" ;; esac
  # Windows（Git Bash）の C:/… も絶対パス。Claude Code は scratchpad などをこの形で渡す（2.7.1）
  case "$d" in /*|[A-Za-z]:/*) ;; *) d="$1/$d" ;; esac
  (cd "$d" 2>/dev/null && pwd) || true
}
creates_commit() {
  case "$1" in commit|merge|rebase|cherry-pick|revert|am|pull|commit-tree|update-ref|reset|stash) return 0;; esac
  return 1
}
cwd="$(pwd)"
[ -n "$pcwd" ] && [ -d "$pcwd" ] && cwd="$pcwd"
n_push=0; n_dry=0; has_commit=1
targets=""; line_cmd=""
scan_git() { # $@ = git の後ろの語
  local gdir="$cwd" t sub alias
  while [ $# -gt 0 ]; do
    case "$1" in
      --) shift; break ;;
      -C) [ $# -ge 2 ] || deny "agent-harness: push-gate: git -C の後ろにディレクトリが無い。判定できないので止めた。"
          gdir="$(abs_dir "$gdir" "$2")"
          [ -n "$gdir" ] || deny "agent-harness: push-gate: git -C の先が辿れない。push 先を判定できないので止めた。"
          shift 2 ;;
      -c) case "${2:-}" in alias.*) deny "agent-harness: push-gate: git -c alias.* を付けた git は、何が実行されるかを判定できないので止めた。" ;; esac
          [ $# -ge 2 ] && shift 2 || shift ;;
      --git-dir|--git-dir=*|--work-tree|--work-tree=*)
        deny "agent-harness: push-gate: --git-dir / --work-tree を付けた git は、どのリポジトリに効くかを判定できないので止めた。cd してから素の git push を使う。" ;;
      -*) if takes_value "$1" && [ $# -ge 2 ]; then shift; fi; shift ;;
      *) break ;;
    esac
  done
  sub="${1:-}"; [ -n "$sub" ] || return 0; shift
  case "$sub" in *'$'*) deny "agent-harness: push-gate: git のサブコマンドが展開（${sub}）になっていて、push かどうか判定できない。展開を使わずに書く。" ;; esac
  # git の alias（git p = push など）は展開して見る。シェルを通す alias（!...）が push / commit を含めば止める
  if [ "$sub" != push ] && alias="$(git -C "$gdir" config --get "alias.${sub}" 2>/dev/null)" && [ -n "$alias" ]; then
    case "$alias" in
      '!'*) case "$alias" in *push*|*commit*) deny "agent-harness: push-gate: git の alias（${sub}）がシェルを通して push / commit を含む。判定できないので止めた。素の git push を使う。" ;; esac
            return 0 ;;
    esac
    set -f; set -- $alias "$@"; set +f
    sub="$1"; shift
  fi
  if creates_commit "$sub"; then has_commit=0; return 0; fi
  # git subtree push も push として見る
  if [ "$sub" = subtree ] && [ "${1:-}" = push ]; then sub=push; shift; fi
  [ "$sub" = push ] || return 0
  n_push=$((n_push + 1))
  for t in "$@"; do
    case "$t" in --dry-run|-n) n_dry=$((n_dry + 1)); return 0 ;; --*) ;; -*n*) n_dry=$((n_dry + 1)); return 0 ;; esac
  done
  # force push（2.17.0。決定 0030）。settings の deny は `git push --force*` の前方一致なので、後ろに付けた --force や
  # refspec の + を拾えない。見分け方は harness/adapters/codex/deny.sh の judge_git と同じ（片方を直したら両方を直す）
  # 省略形（--force-w など）も拾う。-o の値は見ない。文章として書いただけのもの（grep や echo の引数など）は止めない。
  local prev=""
  case "$line_cmd" in grep|rg|echo|printf|gh) ;; *)
    for t in "$@"; do
      if [ "$prev" = -o ] || [ "$prev" = --push-option ]; then prev=""; continue; fi
      prev="$t"
      case "$t" in
        --force*) ;;
        --*|-o*) continue ;;
        -*f*) ;;
        +*) ;;
        *) continue ;;
      esac
      deny "agent-harness: push-gate: force push（${t}）は止める（AGENTS.md）。push 済みの履歴を壊すので、承認で通す手段は用意していない。必要なら、理由を利用者に伝えて止まる。"
    done ;;
  esac
  # push される ref（1.9.1）。関門は push するものだけを見る（手元の無関係なブランチで止めない）。
  # 「*」= 手元の全部（--all など・push.default=matching・remote.*.push・glob の refspec）、「-」= コミットを上げない（削除だけ）
  local specs="" dests="" s remote_seen=0 all=0 del=0
  while [ $# -gt 0 ]; do
    case "$1" in
      --all|--branches|--mirror|--tags) all=1 ;;
      -d|--delete) del=1 ;;
      -o|--push-option|--repo|--receive-pack|--exec) [ $# -ge 2 ] && shift ;;
      --repo=*) remote_seen=1 ;;
      -*) ;;
      *) if [ "$remote_seen" -eq 0 ]; then remote_seen=1
         elif [ "$1" = tag ] && [ $# -ge 2 ]; then shift; specs="$specs refs/tags/$1"; dests="$dests ?"
         else
           case "$1" in *'*'*) all=1 ;; esac
           s="${1#+}"; s="${s%%:*}"
           [ -n "$s" ] && dests="$dests $(dest_branch "$gdir" "${1#+}")"
           [ -n "$s" ] && specs="$specs $s"      # 「:<先>」は削除なのでコミットは上がらない
         fi ;;
    esac
    shift
  done
  if [ "$all" -eq 1 ]; then specs="*"
  elif [ -n "$specs" ]; then [ "$del" -eq 1 ] && specs="-"
  elif [ "$del" -eq 1 ]; then specs="-"
  elif [ "$(git -C "$gdir" config --get push.default 2>/dev/null)" = matching ] ||
       [ -n "$(git -C "$gdir" config --get-regexp '^remote\..*\.push$' 2>/dev/null)" ]; then specs="*"
  else specs="HEAD"                                # refspec 無し: 今のブランチ（push.default の既定 simple）
    s="$(git -C "$gdir" rev-parse --abbrev-ref '@{push}' 2>/dev/null)" && dests="${s#*/}" || dests="$(dest_branch "$gdir" HEAD)"
  fi
  case " $dests " in *" ? "*) dests="*" ;; esac
  [ "$specs" != "*" ] || dests="*"
  targets="$targets
${gdir}	${specs# }	${dests# }"
}
# refspec の push 先のブランチ名。ブランチと決められなければ「?」
dest_branch() { # <リポジトリ> <refspec>
  local d="${2##*:}"
  if [ "$d" = HEAD ] || [ "$d" = "@" ]; then d="$(git -C "$1" symbolic-ref -q --short HEAD 2>/dev/null)"; fi
  d="${d#refs/heads/}"
  case "$d" in ''|refs/*|*'*'*) echo "?" ;; *) echo "$d" ;; esac
}
while IFS= read -r line; do
  set -f; set -- $line; set +f
  line_cmd="${1:-}"
  while [ $# -gt 0 ]; do
    case "$1" in
      cd|pushd)
        shift
        if [ $# -gt 0 ]; then cwd="$(abs_dir "$cwd" "$1")"; shift; else cwd="$HOME"; fi
        [ -n "$cwd" ] || cwd="/nonexistent-push-gate" ;;     # 辿れない cd の後の push は下で止まる
      GIT_DIR=*|GIT_WORK_TREE=*)
        case "$line" in *push*) deny "agent-harness: push-gate: GIT_DIR / GIT_WORK_TREE を付けた push は、どのリポジトリに効くかを判定できないので止めた。" ;; esac
        shift ;;
      eval|xargs|sh|bash|zsh)
        # 語としての push（git push を渡している）があれば止める。push-gate.sh のようなファイル名は除く
        case " $line " in *" push "*) deny "agent-harness: push-gate: ${1} を通した push は、実行前に何が push されるか判定できない。素の git push を使う。" ;; esac
        shift ;;
      git|*/git) shift; scan_git "$@"; break ;;
      *) shift ;;
    esac
  done
done <<EOF
$norm
EOF
[ "$n_push" -gt 0 ] || exit 0
case "$cmd" in
  *'$('*|*'`'*|*'${'*) deny "agent-harness: push-gate: 展開を含むコマンドの push は、実行前に何が push されるか判定できない。展開を使わない git push に書き直す。" ;;
esac
[ "$n_dry" -eq "$n_push" ] && exit 0                    # すべての push が dry-run のときだけ素通り（dry-run の push は targets に入れない）
if [ "$has_commit" -eq 0 ]; then
  deny "agent-harness: push-gate: コミットを作る・取り込む操作（commit / merge / rebase / pull など）と push が同じコマンドに入っている。分けて実行する（先にコミットし、レビューして印を付けてから push する）。"
fi

# --- 関門（push 先のリポジトリごと） ---
# 印があるか: 先端そのものか、印の付いた先端の祖先なら済み（`git push origin HEAD~1:main` など。
# 祖先の範囲は、印を付けたときのレビューの範囲に含まれる）
is_stamped() { # <リポジトリ> <印のファイル> <コミット>
  awk -F'\t' -v t="$3" '$1==t{f=1} END{exit f?0:1}' "$2" 2>/dev/null && return 0
  [ -f "$2" ] || return 1
  local s
  for s in $(tail -n 300 "$2" | cut -f1 | sort -u); do
    git -C "$1" merge-base --is-ancestor "$3" "$s" 2>/dev/null && return 0
  done
  return 1
}
gate_repo() { # <リポジトリのディレクトリ> <push される ref（空白区切り）| * | -> <push 先のブランチ（空白区切り）| *>
  local dir="$1" spec="$2" dests="$3" mode gd tips="" t c missing="" stamp scope stamp_cmd
  [ -d "$dir" ] || deny "agent-harness: push-gate: push 先のディレクトリ（${dir}）が辿れない。判定できないので止めた。"
  gd="$(git -C "$dir" rev-parse --absolute-git-dir 2>/dev/null)" || return 0   # git の外での push は git 自身が失敗する
  [ "$spec" = "-" ] && return 0                                                # 削除だけの push はコミットを上げない
  if [ "$spec" != "*" ]; then
    for t in $spec; do   # push される ref を解決する。解決できなければ手元の全部を見る（止める側に倒す）
      c="$(git -C "$dir" rev-parse -q --verify "$t^{commit}" 2>/dev/null)" || { spec="*"; break; }
      [ -n "$(git -C "$dir" rev-list -1 "$c" --not --remotes 2>/dev/null)" ] && tips="$tips $c"
    done
  fi
  if [ "$spec" = "*" ]; then tips="$(unpushed_tips "$dir")"; scope="--branches --tags HEAD "
  else scope="$(for t in $spec; do printf '%s ' "$t"; done)"; fi
  [ -n "$(printf '%s' "$tips" | tr -d '[:space:]')" ] || return 0
  # エラー文で勧める印のコマンド。push するものと同じ範囲を名指しする（2.17.1）
  stamp_cmd="bash .harness/scripts/push-gate.sh --stamp"
  case "$spec" in "*") stamp_cmd="$stamp_cmd --all" ;; HEAD) ;; *) stamp_cmd="$stamp_cmd ${scope% }" ;; esac
  stamp="$gd/$STAMP_NAME"
  for t in $tips; do
    is_stamped "$dir" "$stamp" "$t" || missing="$missing ${t:0:7}"
  done
  if [ -z "$missing" ]; then
    # shellcheck disable=SC2086
    links="$(claude_links "$dir" $tips)"
    [ -n "$links" ] && deny "agent-harness: push-gate: push するコミットに claude.ai のリンク（セッション・artifact など）がある（$(printf '%s' "$links" | tr '\n' ';' | sed 's/"/ /g')）。${links_fix}"
    # フルの検査（harness check --full）が push する先端で通っていること（1.8.0。決定 0015）。
    # 2.8.0 から既定では求めない（決定 0015 の追補。フルは計画の最終レビューの前とリリースの前に回す。
    # push のたびに求めると、検査の時間とトークンが反復ごとに膨らむ）。求めるのは次のどちらか:
    #   git config harness.pushRequiresCheck true（その clone だけ。false なら checks.sh より優先して外す）
    #   .harness/checks.sh の行頭に PUSH_FULL_CHECK=always（プロジェクトとして commit する）。base なら、PUSH_BASES の
    #   ブランチへの push のときだけ求める（作業ブランチの push には求めない。決定 0045）
    # 求めるときも、on を書いた検査があるときだけ（1.9.0）。on が無ければ普段の check が毎回全部回る。
    if [ -f "$dir/.harness/checks.sh" ] &&
       grep -qE '^[[:space:]]*check([[:space:]]+(fast|serial))*[[:space:]]+on[[:space:]]' "$dir/.harness/checks.sh" 2>/dev/null &&
       mode="$(push_full_check_mode "$dir")" && [ "$mode" != never ] &&
       { [ "$mode" = always ] || pushes_to_base "$dir" "$dests"; }; then
      local unchecked=""
      local tr
      for t in $tips; do   # 記録は検査した中身（ツリー）のハッシュ。先端のツリーと照らす
        tr="$(git -C "$dir" rev-parse -q --verify "$t^{tree}" 2>/dev/null)"
        awk -F'\t' -v t="$tr" 't!="" && $1==t{f=1} END{exit f?0:1}' "$gd/harness-check-passed" 2>/dev/null || unchecked="$unchecked ${t:0:7}"
      done
      [ -n "$unchecked" ] && deny "agent-harness: push-gate: push する先端でフルの検査が通っていない（${unchecked# }）。普段の harness check は差分に関係する検査だけなので、push の前に bash .harness/bin/harness check --full を回す（全部通れば検査した中身が記録され、その中身のコミットなら push できる）。落ちたら直してコミットし、レビューと印をやり直す。このプロジェクトで求めないなら .harness/checks.sh の PUSH_FULL_CHECK を外す（この clone だけなら git config harness.pushRequiresCheck false）。"
    fi
    return 0
  fi
  case "$cmd" in
    *--stamp*) deny "agent-harness: push-gate: --stamp と push が同じコマンドに入っている。hook はコマンドの実行前に走るので、同じコマンドの中で付ける印は間に合わない（印の無い先端:${missing}）。先に ${stamp_cmd} だけを実行し、そのあと push を別のコマンドで実行する。" ;;
  esac
  deny "agent-harness: push-gate: push する範囲がまだレビューされていない（印の無い先端:${missing}）。git log ${scope}--not --remotes の範囲をセキュリティの観点でレビューし、問題なければ ${stamp_cmd} で印を付けてから、push を別のコマンドで実行する（同じコマンドの中の印は間に合わない）。問題があれば直し、push していないコミットを書き換えてから（上流に乗ったものは書き換えない）レビューし直す。"
}
seen=""
while IFS= read -r t; do
  [ -n "$t" ] || continue
  case "$seen" in *"|$t|"*) continue ;; esac
  seen="$seen|$t|"
  r="${t#*	}"
  gate_repo "${t%%	*}" "${r%%	*}" "${r#*	}"
done <<EOF3
$targets
EOF3
exit 0
