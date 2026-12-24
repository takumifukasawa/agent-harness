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
#   - 同じ中身（docs/ を除く）で harness check が通った記録がある（--fast と --only の結果は数えない）
#   - subagent などが裏で動いているか、harness check が走っている（終われば続きの turn でまた見る）
#   - 差し戻した後、中身も変えず検査も回さずにまた止まった（質問して待つときなど）。3 回差し戻しても通らない。
#     どちらも、検査が通っていないことを利用者に 1 行で伝えて通す。同じ中身では繰り返さない
#
# 使い方:
#   stop-gate.sh                       Stop hook（標準入力に hook の JSON）
#   stop-gate.sh --baseline            SessionStart hook（標準入力に hook の JSON）。開始時の中身を控える
#   stop-gate.sh --tree                有効なら、作業ツリーの中身のハッシュを出す（check.sh が呼ぶ）
#   stop-gate.sh --record <tree> <pass|fail>   検査の結果を記録する（check.sh が呼ぶ）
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
work_tree() {
  local idx tmp t
  tmp="$(mktemp)" || return 1
  idx="$(git rev-parse --git-path index)"
  # -p で更新時刻を保つ。新しくなると、index を書いた直後に変わった同じサイズのファイルを、git が変更なしと見誤る
  if [ -f "$idx" ]; then cp -p "$idx" "$tmp"; else rm -f "$tmp"; fi
  t="$(GIT_INDEX_FILE="$tmp" git add -A . >/dev/null 2>&1 && GIT_INDEX_FILE="$tmp" git write-tree 2>/dev/null)"
  rm -f "$tmp" "$tmp.lock"
  [ -n "$t" ] && printf '%s' "$t"
}
same() { # <tree> <tree>  docs/ を除いて同じ中身か（片方が読めなければ違うとみなす）
  [ -n "$1" ] && [ -n "$2" ] || return 1
  [ "$1" = "$2" ] || git diff --quiet "$1" "$2" -- . ':(exclude)docs' 2>/dev/null
}

case "$mode" in
  --tree) work_tree; exit 0 ;;
  --record)
    [ -n "${2:-}" ] && printf '%s\t%s\t%s\n' "$2" "${3:-fail}" "$(date +%Y-%m-%dT%H:%M:%S%z)" >>"$runs"
    exit 0 ;;
  stop|--baseline) ;;
  *) echo "stop-gate: 知らない引数（${mode}）" >&2; exit 2 ;;
esac

# 文字列の中の引用符は \" になっているので、本文に似た文字があっても当たらない
sid="$(printf '%s' "$payload" | sed -n 's/.*"session_id"[[:space:]]*:[[:space:]]*"\([A-Za-z0-9_-]*\)".*/\1/p' | head -1)"
[ -n "$sid" ] || exit 0
state="$gd/harness-stop-gate/$sid"
mkdir -p "$gd/harness-stop-gate" 2>/dev/null || exit 0

base=""; count=0; last=""; last_runs=0
if [ -f "$state" ]; then { read -r base; read -r count; read -r last; read -r last_runs; } <"$state"; fi
case "$count" in ''|*[!0-9]*) count=0 ;; esac
save() { printf '%s\n%s\n%s\n%s\n' "$base" "$count" "$last" "$last_runs" >"$state" 2>/dev/null; }

if [ "$mode" = --baseline ]; then
  # 再開や context の要約の後にも呼ばれる。控えがあれば変えない（検査していない変更を見逃さないため）
  [ -f "$state" ] && exit 0
  find "$gd/harness-stop-gate" -type f -mtime +30 -exec rm -f {} + 2>/dev/null
  base="$(work_tree)"; [ -n "$base" ] && save
  exit 0
fi

# 裏で動いているものを待つための停止
printf '%s' "$payload" | tr '{' '\n' |
  grep -E '"type"[[:space:]]*:[[:space:]]*"(subagent|workflow|teammate)"' |
  grep -qvE '"status"[[:space:]]*:[[:space:]]*"(completed|failed|killed|stopped|cancelled)"' && exit 0
lock="$(git rev-parse --git-path harness-check.lock 2>/dev/null)"
if [ -f "$lock/pid" ] && kill -0 "$(cat "$lock/pid")" 2>/dev/null; then exit 0; fi

now="$(work_tree)"; [ -n "$now" ] || exit 0
[ -n "$base" ] || base="$(git rev-parse -q --verify 'HEAD^{tree}' 2>/dev/null)"   # 途中で有効にしたとき
pass() { base="$now"; count=0; last=""; last_runs=0; save; exit 0; }
same "$base" "$now" && pass
if [ -f "$runs" ]; then
  for t in $(tail -n 50 "$runs" | awk -F'\t' '$2=="pass" && !s[$1]++ {print $1}'); do same "$t" "$now" && pass; done
fi

n_runs=0; [ -f "$runs" ] && n_runs="$(wc -l <"$runs" | tr -d ' ')"
give_up() { # <理由>
  printf '{"systemMessage":"[harness] 検査が通っていないまま止まった（%s）。確かめるには bash .harness/bin/harness check --since auto"}\n' "$1"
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
else
  why="変えた内容で harness check が通った記録が無い。"
fi
printf '{"decision":"block","reason":"agent-harness: stop-gate（%s/%s 回目）: %sbash .harness/bin/harness check --since auto を回し、結果を報告する。検査やテストを弱めて通さない。利用者の判断や回答が要って進めないときは、何が要るかを書いてそのまま止まってよい（次は止めない）。"}\n' "$count" "$MAX_BLOCKS" "$why"
exit 0
