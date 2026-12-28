#!/usr/bin/env bash
# agent-harness managed: Claude Code の Stop hook（決定 0030）。
# 変えた内容で harness check が通っていないまま終わろうとしたら、差し戻して検査を回させる。
# 検査そのものはここでは回さない（通った記録があるかを見るだけ）。検査は check.sh が回し、結果を記録する。
#
# 既定は無効。有効にするのは次のどちらか:
#   .harness/checks.sh の行頭に STOP_CHECK=always（プロジェクトとして commit する）
#   git config harness.stopRequiresCheck true（その clone だけ。false なら checks.sh より優先して無効）
#
# 差し戻さないとき:
#   - セッションの開始時（か、前に通した時点）から中身が変わっていない。docs/ だけの変更も含む
#   - 同じ中身（docs/ を除く）で harness check が通った記録があり、その検査が、開始時から変わったファイルを全部見ている
#     （--fast と --only の結果は数えない。--since の範囲が狭くて変更を見ていない検査も数えない。
#     既定ブランチの取り込みで来て、来たときのままのファイルは、変わったファイルに入れない。決定 0035）
#   - 検査が通った後に、既定ブランチを取り込んだだけで、自分の変更は通ったときのまま（決定 0038）
#   - subagent などが裏で動いているか、harness check が走っている（終われば続きの turn でまた見る）
#   - 差し戻した後、中身も変えず検査も回さずにまた止まった（質問して待つときなど）。3 回差し戻しても通らない。
#     どちらも、検査が通っていないことを利用者に 1 行で伝えて通す。同じ中身では繰り返さない
#
# 使い方:
#   stop-gate.sh                       Stop hook（標準入力に hook の JSON）
#   stop-gate.sh --baseline            SessionStart hook（標準入力に hook の JSON）。開始時の中身を控える
#   stop-gate.sh --tree                有効なら、作業ツリーの中身のハッシュを出す（check.sh が呼ぶ）
#   stop-gate.sh --record <tree> <pass|fail> <full|diff>   検査の結果を記録する（check.sh が呼ぶ）。
#                                      diff なら、検査が見た「変わったファイル」を標準入力に 1 行 1 つで渡す
#
# うっかりを防ぐ関門で、境界ではない。判定できないとき（git の外など）は通す。
set -u
MAX_BLOCKS=3

mode="${1:-stop}"
payload=""
case "$mode" in stop|--baseline) payload="$(cat)" ;; esac

cd "${CLAUDE_PROJECT_DIR:-.}" 2>/dev/null || exit 0
root="$(git rev-parse --show-toplevel 2>/dev/null)" && cd "$root" || exit 0
[ -f .harness/checks.sh ] && [ -f .harness/scripts/check.sh ] || exit 0

# 読み方は doctor.sh の表示と同じ（互いを source しないので複製。片方を直したら両方を直す）
enabled() {
  case "$(git config --get harness.stopRequiresCheck 2>/dev/null)" in true) return 0 ;; false) return 1 ;; esac
  [ "$(sed -n 's/^[[:space:]]*STOP_CHECK=["'"'"']\{0,1\}\([a-z]*\).*/\1/p' .harness/checks.sh | tail -1)" = always ]
}
enabled || exit 0

gd="$(git rev-parse --absolute-git-dir 2>/dev/null)" || exit 0   # worktree ごとに別の場所になる
runs="$gd/harness-check-runs"

# 作業ツリーの中身（コミットしていない変更と、追跡していないファイルを含む。gitignore は除く）のハッシュ。
# 一時の index に載せるので、本物の index と作業ツリーは変えない。
TMP_IDX=""
trap '[ -z "$TMP_IDX" ] || rm -f "$TMP_IDX" "$TMP_IDX.lock"' EXIT
trap 'exit 1' INT TERM
work_tree() { # 結果は TREE に入れる（失敗したら空）
  local idx p
  TREE=""
  TMP_IDX="$(mktemp)" || return 1
  idx="$(git rev-parse --git-path index)"
  # -p で更新時刻を保つ。新しくなると、index を書いた直後に変わった同じサイズのファイルを、git が変更なしと見誤る
  if [ -f "$idx" ]; then cp -p "$idx" "$TMP_IDX"; else rm -f "$TMP_IDX"; fi
  set -- .
  # リポジトリの中に作った別の worktree は、この作業ツリーの変更ではない
  while IFS= read -r p; do
    case "$p" in "$root"/*) set -- "$@" ":(exclude,literal)${p#"$root"/}" ;; esac
  done <<EOF_WT
$(git worktree list --porcelain 2>/dev/null | sed -n 's/^worktree //p')
EOF_WT
  TREE="$(GIT_INDEX_FILE="$TMP_IDX" git add -A -- "$@" >/dev/null 2>&1 && GIT_INDEX_FILE="$TMP_IDX" git write-tree 2>/dev/null)"
  rm -f "$TMP_IDX" "$TMP_IDX.lock"; TMP_IDX=""
  [ -n "$TREE" ]
}
changed() { # <tree か commit> <tree>  docs/ を除いて変わったファイル
  git -c core.quotePath=false diff --no-renames --name-only "$1" "$2" -- . ':(exclude)docs' 2>/dev/null
}
same() { # <tree> <tree>  docs/ を除いて同じ中身か（片方が読めなければ違うとみなす）
  [ -n "$1" ] && [ -n "$2" ] || return 1
  [ "$1" = "$2" ] || git diff --quiet "$1" "$2" -- . ':(exclude)docs' 2>/dev/null
}

case "$mode" in
  --tree) work_tree && printf '%s' "$TREE"; exit 0 ;;
  --record)
    [ -n "${2:-}" ] || exit 0
    scope=full
    if [ "${4:-}" != full ]; then scope="$(git hash-object -w --stdin 2>/dev/null)" || exit 0; fi
    printf '%s\t%s\t%s\t%s\n' "$2" "${3:-fail}" "$(date +%Y-%m-%dT%H:%M:%S%z)" "$scope" >>"$runs"
    exit 0 ;;
  stop|--baseline) ;;
  *) echo "stop-gate: 知らない引数（${mode}）" >&2; exit 2 ;;
esac

# 文字列の中の引用符は \" になっているので、本文に似た文字があっても当たらない
sid="$(printf '%s' "$payload" | sed -n 's/.*"session_id"[[:space:]]*:[[:space:]]*"\([A-Za-z0-9_-]*\)".*/\1/p' | head -1)"
[ -n "$sid" ] || exit 0
state="$gd/harness-stop-gate/$sid"
mkdir -p "$gd/harness-stop-gate" 2>/dev/null || exit 0

base=""; count=0; last=""; last_runs=0; base_commit=""
if [ -f "$state" ]; then { read -r base; read -r count; read -r last; read -r last_runs; read -r base_commit; } <"$state"; fi
case "$count" in ''|*[!0-9]*) count=0 ;; esac
head_commit() { git rev-parse -q --verify HEAD 2>/dev/null; }
save() { printf '%s\n%s\n%s\n%s\n%s\n' "$base" "$count" "$last" "$last_runs" "$base_commit" >"$state" 2>/dev/null; }

if [ "$mode" = --baseline ]; then
  # 再開や context の要約の後にも呼ばれる。控えがあれば変えない（検査していない変更を見逃さないため）
  [ -f "$state" ] && exit 0
  find "$gd/harness-stop-gate" -type f -mtime +30 -exec rm -f {} + 2>/dev/null
  work_tree && { base="$TREE"; base_commit="$(head_commit)"; save; }
  exit 0
fi

# 裏で動いているものを待つための停止
printf '%s' "$payload" | tr '{' '\n' |
  grep -E '"type"[[:space:]]*:[[:space:]]*"(subagent|workflow|teammate)"' |
  grep -qvE '"status"[[:space:]]*:[[:space:]]*"(completed|failed|killed|stopped|cancelled)"' && exit 0
lock="$(git rev-parse --git-path harness-check.lock 2>/dev/null)"
if [ -f "$lock/pid" ] && kill -0 "$(cat "$lock/pid")" 2>/dev/null; then exit 0; fi

if ! work_tree; then
  printf '{"systemMessage":"[harness] 作業ツリーの中身を読めず、検査が通ったかを確かめられなかった（読めないファイルなど。git add -A --dry-run で原因が分かる）"}\n'
  exit 0
fi
now="$TREE"
if [ -z "$base" ]; then   # 途中で有効にしたとき
  base_commit="$(head_commit)"; base="$(git rev-parse -q --verify 'HEAD^{tree}' 2>/dev/null)"
fi
pass() { base="$now"; base_commit="$(head_commit)"; count=0; last=""; last_runs=0; save; exit 0; }
same "$base" "$now" && pass
# 開始時から後に取り込んだ、既定ブランチのコミット（無ければ空）。自分のコミットがそこに入っていれば空にする
# （検査せずに既定ブランチへ入れた変更を、取り込み直すと数えなくなるため）。
# 既定ブランチの探し方は check.sh の --since auto と同じ（互いを source しないので複製）
merged_default() {
  local b r p refs="" own
  [ -n "$base_commit" ] || return 0
  b="${HARNESS_BASE_BRANCH:-}"
  [ -n "$b" ] || { b="$(git symbolic-ref -q --short refs/remotes/origin/HEAD 2>/dev/null)"; b="${b#origin/}"; }
  if [ -z "$b" ]; then
    for r in main master; do
      if git rev-parse -q --verify "refs/heads/$r" >/dev/null 2>&1 || git rev-parse -q --verify "refs/remotes/origin/$r" >/dev/null 2>&1; then b="$r"; break; fi
    done
  fi
  [ -n "$b" ] && [ "$(git symbolic-ref -q --short HEAD 2>/dev/null)" != "$b" ] || return 0
  for r in "refs/heads/$b" "refs/remotes/origin/$b"; do
    git rev-parse -q --verify "$r" >/dev/null 2>&1 && refs="$refs $r"
  done
  own="$(git rev-list --first-parent "$base_commit..HEAD" 2>/dev/null)"
  for p in $(git rev-list --first-parent --merges --parents "$base_commit..HEAD" 2>/dev/null | awk 'NF==3 {print $3}'); do
    for r in $refs; do
      git merge-base --is-ancestor "$p" "$r" 2>/dev/null || continue
      git rev-list "$base_commit..$p" 2>/dev/null | grep -qxF "$own" || printf '%s' "$p"
      return 0
    done
  done
}
merged="$(merged_default)"
mine() { # 開始時から変わったファイル。取り込みで来たときのままのものを除く
  if [ -z "$merged" ]; then changed "$base" "$now"; return; fi
  { changed "$merged" "$now"; echo "//"; changed "$base" "$now"; } | awk '$0=="//" && !r {r=1; next} !r {seen[$0]; next} ($0 in seen)'
}
# 記録の検査が、開始時から変わったファイルを全部見ているか（$1 = 記録の scope）
covers() {
  [ "$1" = full ] && return 0
  [ -n "$1" ] && [ -n "$base" ] || return 1
  [ -z "$({ git cat-file blob "$1" 2>/dev/null; echo "//"; mine; } |
    awk '$0=="//" && !r {r=1; next} !r {seen[$0]; next} !($0 in seen)')" ]
}
# 通った中身（$1）から変わったのが、取り込みで来て来たときのままのファイルだけか。合わせた状態は取り込む前に検査する
only_merged() {
  [ -n "$merged" ] && git rev-parse -q --verify "$1^{tree}" >/dev/null 2>&1 || return 1
  [ -z "$({ changed "$merged" "$now"; echo "//"; changed "$1" "$now"; } |
    awk '$0=="//" && !r {r=1; next} !r {seen[$0]; next} ($0 in seen)')" ]
}
[ -n "$merged" ] && [ -z "$(mine)" ] && pass   # 取り込んだだけで、自分では何も変えていない
narrow=0
if [ -f "$runs" ]; then
  while IFS='	' read -r t result _ scope; do
    [ "$result" = pass ] && { same "$t" "$now" || only_merged "$t"; } || continue
    covers "$scope" && pass
    narrow=1
  done <<EOF_RUNS
$(tail -n 50 "$runs" | awk -F'\t' '!s[$1 $2 $4]++')
EOF_RUNS
fi
# 勧める検査。開始時のコミットからの差分で、変わったファイルを全部見られるならそれ。見られなければ全部回す
# （--since auto は、既定ブランチの上でコミットした後だと範囲が空になる）
cmd="bash .harness/bin/harness check --full"
if [ -n "$merged" ]; then   # mine は、取り込んだコミットからの差分に必ず入っている
  cmd="bash .harness/bin/harness check --since $(printf '%.12s' "$merged")"
elif [ -n "$base_commit" ] && [ -z "$({ changed "$base_commit" "$now"; echo "//"; changed "$base" "$now"; } |
    awk '$0=="//" && !r {r=1; next} !r {seen[$0]; next} !($0 in seen)')" ]; then
  cmd="bash .harness/bin/harness check --since $(printf '%.12s' "$base_commit")"
fi

n_runs=0; [ -f "$runs" ] && n_runs="$(wc -l <"$runs" | tr -d ' ')"
give_up() { # <理由>
  printf '{"systemMessage":"[harness] 検査が通っていないまま止まった（%s）。確かめるには %s"}\n' "$1" "$cmd"
  pass
}
if printf '%s' "$payload" | grep -qE '"stop_hook_active"[[:space:]]*:[[:space:]]*true'; then
  [ "$last" = "$now" ] && [ "$last_runs" = "$n_runs" ] && give_up "差し戻した後、変更も検査もしていない"
  [ "$count" -ge "$MAX_BLOCKS" ] && give_up "${MAX_BLOCKS} 回差し戻しても通らない"
else
  count=0   # 利用者の新しい指示から数え直す
fi
count=$((count + 1)); last="$now"; last_runs="$n_runs"; save

if [ -f "$runs" ] && [ "$(tail -n 1 "$runs" | cut -f1,2)" = "${now}	fail" ]; then
  why="今の中身で harness check が落ちている。落ちた検査を直してから、"
elif [ "$narrow" = 1 ]; then
  why="通った検査は範囲が狭く、変えたファイルの一部を見ていない。"
else
  why="変えた内容で harness check が通った記録が無い。"
fi
printf '{"decision":"block","reason":"agent-harness: stop-gate（%s/%s 回目）: %s%s を回し、結果を報告する。検査やテストを弱めて通さない。利用者の判断や回答が要って進めないときは、何が要るかを書いてそのまま止まってよい（次は止めない）。"}\n' "$count" "$MAX_BLOCKS" "$why" "$cmd"
exit 0
