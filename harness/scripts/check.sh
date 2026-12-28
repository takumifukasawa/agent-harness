#!/usr/bin/env bash
# harness check — プロジェクトが .harness/checks.sh に登録した検査を順に実行する。
# エージェントはこの結果を「実装完了の客観条件」として使う。LLM は使わない。
#
# 使い方:  bash .harness/scripts/check.sh [--full] [--fast] [--since <ref>] [--only <表示名の一部>] [--jobs N|auto]
#   既定   : 差分に関係する検査だけ回す（1.8.0。決定 0015）。checks.sh で `on "<パス…>"` を書いた検査は、
#            push していないコミットと作業中の変更がそのパスに当たるときだけ回る。on の無い検査は毎回回る。
#            .harness/checks.sh 自体が変わっていれば全部回す。差分が求められなければ（git の外など）全部回す。
#   --full : 全部回す。全部通り、コミットしていない変更が無ければ、HEAD を「フルの検査が通った」と記録する
#            （.git/harness-check-passed。push の関門がこれを求める）。
#   --fast : pre-commit 用。checks.sh で `fast` と印を付けた検査だけ実行する。`related "<コマンド>"` も書いた
#            検査は、本来のコマンドの代わりに「<コマンド> <ステージしたファイル…>」を回す（1.12.0。prettier --check
#            など、リポジトリ全体を見ると遅い検査のため。GitHub issue #3）。ステージしたファイルが無ければ飛ばし、
#            ステージした削除があれば本来のコマンドを回す（--since と同じ規則）。
#   --since <ref>: タスク単位の軽い検査（1.11.0。決定 0015 の追補）。差分の起点を「push していない範囲」ではなく
#            <ref>（タスクを始めたコミット）にする。さらに `related "<コマンド>"` を書いた検査は、本来のコマンドの
#            代わりに「<コマンド> <変わったファイル…>」を回す（vitest related / jest --findRelatedTests など、関係する
#            テストだけを選ぶコマンド）。消したファイルがあるときは選び損ねうるので本来のコマンドを回す
#            （検査に `related-on-delete` を付ければ、消したファイルがあっても related を回す。2.30.0。決定 0033。
#            on を書いた検査では、on のパスの外で消したファイルは数えない。2.33.0）。
#            フルの検査の記録は残さない（計画の最終レビューの前とリリースの前は --full）。
#            作業ツリーに .harness/state/task-scope.json（harness task start が書くタスクの範囲）があれば、検査に
#            HARNESS_TASK_SCOPE=<その絶対パス> を渡し、paths の外の変更を `WARN out of scope: <file>` で言う（2.6.0。
#            落とさない・検査の選び方は広げない。docs/spec/task-test-scope.md）。
#   --since auto: 起点を自分で求める（2.1.0）。既定ブランチ以外のブランチ（と切り離した HEAD）では既定ブランチ
#            から分かれた点（git merge-base）。既定ブランチの上では、上流があれば上流との分かれた点、無ければ HEAD
#            （コミットしていない変更だけ。上流と共通の履歴が無いときも HEAD）。既定ブランチは origin/HEAD → main → master の順に探し、
#            HARNESS_BASE_BRANCH で上書きできる。ローカルと origin の両方があれば分かれた点の新しい方。
#            既定ブランチの外で既定ブランチが分からなければ止める。起点を記録していないセッションの「実装後の検査」に使う。
#   --only <表示名の一部>: 表示名がこの拡張正規表現に合う検査だけ実行する（作業の途中で、変更に関係する
#            検査だけを回すため。完了の判定はフルの check で行う。決定 0015）。--fast と併用すると両方に合うものだけ。
#   --log <file>: 検査の出力を全部 <file> に書き、標準出力には 5 行以内の要約だけを出す（2.11.0。決定 0024）。
#            エージェントが出力を読むたびに context が膨らみ、以降の turn すべてで送り直されるため。
#   --retry: 落ちた検査を 1 回だけ単独で回し直し、分類する（2.11.0。決定 0024）。
#            既知の失敗 = docs/tech-debt.md の「既知の失敗」を含む行に `<表示名>` があり、返済済でない（回し直さない）
#            単独で通った = 回し直しで通った / このタスクのせい = 回し直しても落ちた。
#            終了コードは「このタスクのせい」が 1 つでもあれば 1、無ければ 0。checks.sh で `rerun "<コマンド>"` を
#            書いた検査は、回し直しにそのコマンドを使う（HARNESS_CHECK_FAILED_LOG=<1 回目の出力のファイル>を渡す。
#            落ちた spec だけを回し直すため）。related で回した検査なら、渡したファイルを 1 行 1 つで
#            HARNESS_CHECK_RELATED_FILES に入れる（2.13.0。1 回目の出力から spec を拾えないときに同じ範囲を回し直すため）。
#            tech-debt の行が「既知の失敗: `<表示名>` `<spec など>` …」と表示名の後ろに対象を挙げていれば、その検査
#            全体は既知の失敗にしない（2.13.0。決定 0026）。rerun に対象を 1 行 1 つで HARNESS_CHECK_KNOWN_UNITS に渡し、
#            rerun が「落ちたのは対象だけ」と判断して終了コード 3（HARNESS_CHECK_KNOWN_EXIT）で終われば既知の失敗に分類する。
#   --task <ID>: 実装役のタスクごとの検査（2.11.0。決定 0024）。--since（無ければ auto）に --retry を足し、
#            ログを .harness/state/reports/<ID>-check.log に書く（--log で変えられる）。
#
# 各検査の所要時間（秒）と、遅い順の要約を最後に出す。どこが遅いかを推定でなく実測で掴むため
# （`docs/spec/check-speed.md` の A）。粒度は秒。macOS 既定の bash 3.2 と BSD date には
# ミリ秒を外部プロセス無しで取る手段が無いので、組み込みの $SECONDS を使う（決定 0006）。
#
# .harness/checks.sh の書き方（seed ファイル。プロジェクトが編集する）:
#   check fast "lint"        "npm run lint"
#   check      "unit tests"  "npm test"
#   check      "structure"   "bash scripts/structural-test.sh"
#
# 検査コマンドのエラー出力は「何が違反か」だけでなく「どう直すか / どの doc を読むか」を含めること。
# エージェントはエラー出力をそのまま文脈に取り込むので、そこが最も安い指示経路になる。
set -u

FAST=0; ONLY=""; CLI_JOBS=""; FULL=0; SINCE=""; LOG_FILE=""; RETRY=0; TASK_ID=""
# 通った検査の出力は出さない（2.8.0。読むのは失敗した検査の出力だけで、通った分はトークンを食うだけ）。
# --verbose か HARNESS_CHECK_VERBOSE=1 で、今までどおり全部を流す（長い検査の途中経過を見たいとき）。
VERBOSE="${HARNESS_CHECK_VERBOSE:-0}"
# 通った検査でも、行頭が WARN の行だけは出す（2.8.1。doctor の WARN など「直した方がよいもの」を隠さない）
WARN_RE='^[[:space:]]*WARN([[:space:]:]|$)'
while [ $# -gt 0 ]; do
  case "$1" in
    --fast) FAST=1; shift ;;
    --full) FULL=1; shift ;;
    --verbose) VERBOSE=1; shift ;;
    --since) [ $# -ge 2 ] && [ -n "$2" ] || { echo "harness check: --since の後ろにタスクを始めたコミット（ref）か auto を書く。例: --since auto（既定ブランチから分かれた点）、--since \$(git rev-parse HEAD) を始めに控えておく" >&2; exit 2; }
            SINCE="$2"; shift 2 ;;
    --since=*) SINCE="${1#--since=}"; shift ;;
    --only) [ $# -ge 2 ] && [ -n "$2" ] || { echo "harness check: --only の後ろに表示名（の一部。拡張正規表現）を書く。例: --only 'push gate|lint'" >&2; exit 2; }
            ONLY="$2"; shift 2 ;;
    --only=*) ONLY="${1#--only=}"; shift ;;
    -j|--jobs) [ $# -ge 2 ] || { echo "harness check: $1 の後ろに並列数（数字か auto）を書く" >&2; exit 2; }
            CLI_JOBS="$2"; shift 2 ;;
    --jobs=*) CLI_JOBS="${1#--jobs=}"; shift ;;
    --log) [ $# -ge 2 ] && [ -n "$2" ] || { echo "harness check: --log の後ろに出力を書くファイルを書く。例: --log .harness/state/reports/T03-check.log" >&2; exit 2; }
            LOG_FILE="$2"; shift 2 ;;
    --log=*) LOG_FILE="${1#--log=}"; shift ;;
    --retry) RETRY=1; shift ;;
    --task) [ $# -ge 2 ] && [ -n "$2" ] || { echo "harness check: --task の後ろにタスク id を書く。例: --task T03 --since <start_commit>" >&2; exit 2; }
            TASK_ID="$2"; shift 2 ;;
    --task=*) TASK_ID="${1#--task=}"; shift ;;
    *) echo "harness check: 知らない引数（$1）。使い方: harness check [--full] [--fast] [--since <ref>|auto] [--only '<表示名の一部>'] [--jobs N|auto] [--verbose] [--log <file>] [--retry] [--task <ID>]" >&2; exit 2 ;;
  esac
done
if [ -n "$TASK_ID" ]; then
  case "$TASK_ID" in *[!A-Za-z0-9._-]*|.*) echo "harness check: --task の id（${TASK_ID}）は英数字と . _ - だけで書く（ログのファイル名に使う）" >&2; exit 2 ;; esac
  if [ "$FULL" = 1 ] || [ "$FAST" = 1 ]; then
    echo "harness check: --task は --full / --fast と一緒に使えない（--task はタスク単位の軽い検査。--since で差分を絞る）" >&2; exit 2
  fi
  [ -n "$SINCE" ] || SINCE=auto
  RETRY=1
fi
if [ -n "$SINCE" ] && { [ "$FULL" = 1 ] || [ "$FAST" = 1 ]; }; then
  echo "harness check: --since は --full / --fast と一緒に使えない（--since はタスク単位の軽い検査、--full は全部、--fast は pre-commit 用）" >&2; exit 2
fi

ROOT="$(git rev-parse --show-toplevel 2>/dev/null || pwd)"
CHECKS="$ROOT/.harness/checks.sh"

# ---- 出力をファイルへ（--log / --task。決定 0024）----
# 以降の出力はすべてログに書き、標準出力（fd 3）には最後に 5 行以内の要約だけを出す。途中で止まったら
# （exit 2 など）、cleanup がログの末尾を添えて言う（黙って何も出さずに終わらない）。
[ -n "$TASK_ID" ] && [ -z "$LOG_FILE" ] && LOG_FILE="$ROOT/.harness/state/reports/${TASK_ID}-check.log"
SUMMARY_DONE=0; LOG_SHOW=""
if [ -n "$LOG_FILE" ]; then
  mkdir -p "$(dirname "$LOG_FILE")" 2>/dev/null && : >"$LOG_FILE" 2>/dev/null ||
    { echo "harness check: ログのファイル（${LOG_FILE}）に書けない。書ける場所を --log で渡す" >&2; exit 2; }
  case "$LOG_FILE" in "$ROOT"/*) LOG_SHOW="${LOG_FILE#"$ROOT"/}" ;; *) LOG_SHOW="$LOG_FILE" ;; esac
  exec 3>&1 >"$LOG_FILE" 2>&1
fi

# この作業ツリーに入っている版（.harness/installed）が manifest の固定（source_commit）と違うと、AGENTS.md の
# ルールと検査ランナーの版が食い違う（長く使う worktree のブランチが新しい版へ進んだ後など。issue #8）。
# エージェントが最初に読む check の冒頭と要約の最後に 1 行出す。検査の結果は変えない（版のずれで止めると、
# pull や古いブランチへの切り替えの後にも止まる。決定 0016）。
STALE_MSG=""
stale_pin="$(sed -n 's/^  "source_commit": *"\(.*\)",\{0,1\}$/\1/p' "$ROOT/.harness/manifest.json" 2>/dev/null | head -1)"
stale_here="$(tr -d '\r\n' 2>/dev/null <"$ROOT/.harness/installed" || true)"
if [ -n "$stale_pin" ] && [ "$stale_here" != "$stale_pin" ]; then
  STALE_MSG="harness: この作業ツリーに入っている版（${stale_here:-不明}）が manifest の固定（${stale_pin}）と違う。AGENTS.md のルールと検査ランナーが食い違いうる。直し方: bash .harness/bin/harness install"
  echo "$STALE_MSG"
fi

if [ ! -f "$CHECKS" ]; then
  echo "harness check: $CHECKS が無い。harness init で seed されるはずのファイル。" >&2
  echo "  直し方: agent-harness の harness/checks.seed.sh を .harness/checks.sh にコピーし、検査を登録する。" >&2
  exit 2
fi

# ---- 二重起動の防止（決定 0015）----
# 同じ作業ツリーでフルの check が 2 つ同時に走ると、取り合って両方遅くなる（2026-11-24 に実際に起きた）。
# 後から来た方は、先の check が終わるまで待つ。--fast（pre-commit）は軽いので取らない（重い check の後ろで
# コミットを待たせない）。持ち主のプロセスがもう無いロックは引き継ぐ。HARNESS_CHECK_NO_LOCK=1 で取らない。
LOCKDIR=""; QUEUE_PIDS=""; QUEUE_TMPD=""; SERIAL_LOG=""; RETRY_DIR=""
cleanup() {
  local rc="${1:-0}" p
  for p in $QUEUE_PIDS; do kill "$p" 2>/dev/null; done
  [ -n "$QUEUE_TMPD" ] && rm -rf "$QUEUE_TMPD"
  [ -n "$SERIAL_LOG" ] && rm -f "$SERIAL_LOG"
  [ -n "$RETRY_DIR" ] && rm -rf "$RETRY_DIR"
  if [ -n "$LOCKDIR" ] && [ "$(cat "$LOCKDIR/pid" 2>/dev/null)" = "$$" ]; then rm -rf "$LOCKDIR"; fi
  if [ -n "$LOG_FILE" ] && [ "$SUMMARY_DONE" = 0 ]; then
    { echo "harness check: 要約を出す前に止まった（終了コード ${rc}）。ログ ${LOG_SHOW} の末尾:"
      tail -n 3 "$LOG_FILE" 2>/dev/null | sed 's/^/  /'; } >&3
  fi
}
trap 'cleanup $?' EXIT
trap 'exit 130' INT TERM
if [ "$FAST" = 0 ] && [ "${HARNESS_CHECK_NO_LOCK:-0}" != 1 ]; then
  LOCKDIR="$(cd "$ROOT" && git rev-parse --git-path harness-check.lock 2>/dev/null)" || LOCKDIR=""
  if [ -n "$LOCKDIR" ]; then
    # linked worktree では git が絶対パスを返す。Windows ではそれが D:/… の形（/ で始まらない）。相対とみなして
    # ROOT を前に付けると mkdir が必ず失敗し、「別の check が走っている」と言いながら永久に待つ（2.7.1）
    case "$LOCKDIR" in /*|[A-Za-z]:/*) ;; *) LOCKDIR="$ROOT/$LOCKDIR" ;; esac
    said=0
    while ! mkdir "$LOCKDIR" 2>/dev/null; do
      owner="$(cat "$LOCKDIR/pid" 2>/dev/null)"
      if [ -n "$owner" ] && ! kill -0 "$owner" 2>/dev/null; then rm -rf "$LOCKDIR"; continue; fi
      if [ "$said" = 0 ]; then
        echo "harness check: この作業ツリーで別の harness check（pid ${owner:-?}）が走っている。終わるのを待つ（取り合うと両方遅くなる）。"
        echo "  待たずに回すなら HARNESS_CHECK_NO_LOCK=1。走っている方が要らなければ止める。"
        said=1
      fi
      sleep 2
    done
    echo "$$" >"$LOCKDIR/pid"
  fi
fi

pass=0; fail=0; skipped=0
product=0    # seed 以外の検査（プロダクトの検査）の実行件数。0 なら pass は何も保証しない（決定 0012）
failed_names=()
# --retry のための、落ちた検査の記録（表示名の元の名前・コマンド・rerun のコマンド・1 回目の出力）
F_BASE=(); F_NAME=(); F_CMD=(); F_RERUN=(); F_LOG=(); F_RELF=()
timings=""   # "<秒>\t<表示名>" の行を貯める。遅い順の要約に使う（配列だと空のとき set -u で落ちる）
# --fast で、これより長くかかった fast の検査を最後に言う（pre-commit のたびに走るので、重い検査に fast を
# 付けるとコミットが遅くなる。2026-11-25 に 1 秒 → 約 4.6 分になっていた。決定 0015）。判定はしない（落とさない）
FAST_WARN_SEC="${HARNESS_FAST_WARN_SEC:-5}"
case "$FAST_WARN_SEC" in ''|*[!0-9]*) FAST_WARN_SEC=5 ;; esac
slow_fast=""
# 落ちた検査の出力がこの行数を超えたら、短い reporter にするよう最後に言う（2.12.0。決定 0025）。落ちた出力は
# エージェントの context に載り、以降の全 turn で送り直される。判定はしない（落とさない）
FAIL_OUT_MAX="${HARNESS_FAIL_OUTPUT_LINES:-200}"
case "$FAIL_OUT_MAX" in ''|*[!0-9]*) FAIL_OUT_MAX=200 ;; esac
big_fail=""

# ---- 並列数（決定 0015）----
# 優先順: --jobs > 環境変数 HARNESS_CHECK_JOBS > checks.sh の先頭に書いた CHECK_JOBS=N > 1（直列。従来どおり）。
# auto は CPU 数。並列のときも、出力は検査ごとにファイルへ分け、登録順に表示する（どれがなぜ落ちたか読めるように）。
# 他の検査と同時に走らせられない検査（同じポートや固定のファイルを使うなど）は check serial で登録する。
JOBS=""
resolve_jobs() {
  [ -n "$JOBS" ] && return 0
  local j="${CLI_JOBS:-${HARNESS_CHECK_JOBS:-${CHECK_JOBS:-1}}}"
  if [ "$j" = auto ]; then j="$(getconf _NPROCESSORS_ONLN 2>/dev/null || echo 1)"; fi
  case "$j" in ''|*[!0-9]*|0) echo "harness check: 並列数（${j}）は 1 以上の数字か auto。1（直列）で回す" >&2; j=1 ;; esac
  JOBS="$j"
}
Q_NAME=(); Q_CMD=(); Q_SERIAL=(); Q_BASE=(); Q_RERUN=(); Q_RELF=()

# ---- 差分（既定。--full / --fast / --only のときは使わない）----
# 変わったファイル = push していないコミット（HEAD から上流に無い分）+ コミットしていない変更 + 追跡していない新しいファイル。
CHANGED_MODE=0; CHANGED=""; unaffected=0; related_n=0
# --fast で related に渡すファイル = ステージした追加・変更（名前の変更は追加 + 削除として見る）。
# git の外なら STAGED_OK=0 で、related を使わず本来のコマンドを回す。
STAGED=""; STAGED_OK=0
# 消したファイル（1 行 1 つ）。検査に HARNESS_CHECK_DELETED_FILES で渡す（related-on-delete の検査が、消したファイルも
# 見て選べるように。2.30.0）。外から来た値は使わない。
DELETED_FILES=""; full_on_delete=0
if [ "$FAST" = 1 ] && git -C "$ROOT" rev-parse --is-inside-work-tree >/dev/null 2>&1; then
  STAGED="$(git -C "$ROOT" -c core.quotePath=false diff --cached --no-renames --name-only --diff-filter=ACM -- 2>/dev/null | awk 'NF')"
  DELETED_FILES="$(git -C "$ROOT" -c core.quotePath=false diff --cached --no-renames --name-only --diff-filter=D -- 2>/dev/null)"
  STAGED_OK=1
fi
SINCE_NOTE=""
if [ "$SINCE" = auto ]; then
  # --since auto: タスクの起点を求める。既定ブランチの外では既定ブランチから分かれた点、既定ブランチの上では
  # 上流との分かれた点か HEAD。求められなければ止める（黙って全部や何も無しにしない）。
  git -C "$ROOT" rev-parse -q --verify HEAD >/dev/null 2>&1 ||
    { echo "harness check: --since auto はコミットのある git の作業ツリーで使う。最初のコミットの前は harness check を使う" >&2; exit 2; }
  base_branch="${HARNESS_BASE_BRANCH:-}"
  if [ -z "$base_branch" ]; then
    base_branch="$(git -C "$ROOT" symbolic-ref -q --short refs/remotes/origin/HEAD 2>/dev/null)"; base_branch="${base_branch#origin/}"
  fi
  if [ -z "$base_branch" ]; then
    for b in main master; do
      if git -C "$ROOT" rev-parse -q --verify "refs/heads/$b" >/dev/null 2>&1; then base_branch="$b"; break; fi
    done
  fi
  current="$(git -C "$ROOT" symbolic-ref -q --short HEAD 2>/dev/null)"
  if [ -n "$base_branch" ] && [ "$current" = "$base_branch" ]; then
    if upstream="$(git -C "$ROOT" rev-parse -q --verify '@{upstream}' 2>/dev/null)" && [ -n "$upstream" ]; then
      SINCE="$(git -C "$ROOT" merge-base HEAD "$upstream" 2>/dev/null)"
      SINCE_NOTE="上流との分かれた点"
      if [ -z "$SINCE" ]; then
        # 上流と共通の履歴が無い（手元の履歴を作り直した後など。issue #11）。上流が無いのと同じに扱う。
        # 既定ブランチの上なので、HEAD に倒しても「タスクのコミットを黙って外す」ことにはならない
        # （上流が無いときと同じ制限。始めに控えた --since <ref> で広げられる）。
        SINCE="$(git -C "$ROOT" rev-parse HEAD)"
        SINCE_NOTE="HEAD（上流と共通の履歴が無い）。コミットしていない変更だけ"
      fi
    else
      SINCE="$(git -C "$ROOT" rev-parse HEAD)"
      SINCE_NOTE="HEAD。コミットしていない変更だけ"
    fi
  else
    # 既定ブランチの外（と切り離した HEAD）。既定ブランチが分からないときに HEAD へ倒すと、タスクのコミットが
    # 黙って検査から外れるので止める。ローカルと origin の両方があれば、分かれた点の新しい方を使う（ローカルの
    # 既定ブランチが古いと、他の人のコミットまで差分に入るため）。
    [ -n "$base_branch" ] ||
      { echo "harness check: --since auto の既定ブランチが分からない（origin/HEAD も main も master も無い）。HARNESS_BASE_BRANCH=<既定ブランチ> を設定するか、--since <タスクを始めたコミット> を渡す" >&2; exit 2; }
    found=0; SINCE=""
    for r in "refs/heads/$base_branch" "refs/remotes/origin/$base_branch"; do
      git -C "$ROOT" rev-parse -q --verify "$r" >/dev/null 2>&1 || continue
      found=1
      mb="$(git -C "$ROOT" merge-base HEAD "$r" 2>/dev/null)" || continue
      if [ -z "$SINCE" ] || git -C "$ROOT" merge-base --is-ancestor "$SINCE" "$mb" 2>/dev/null; then SINCE="$mb"; fi
    done
    [ "$found" = 1 ] ||
      { echo "harness check: --since auto の既定ブランチ（${base_branch}）が見つからない（ローカルにも origin にも無い）。HARNESS_BASE_BRANCH を直すか、--since <タスクを始めたコミット> を渡す" >&2; exit 2; }
    SINCE_NOTE="${base_branch} から分かれた点"
  fi
  [ -n "$SINCE" ] ||
    { echo "harness check: --since auto の起点が求められない（${base_branch:-既定ブランチ} と共通の履歴が無い）。--since <タスクを始めたコミット> を渡す" >&2; exit 2; }
fi
if [ -n "$SINCE" ]; then
  # --since: <ref> から作業ツリーまで（その間のコミット + コミットしていない変更）+ 追跡していない新しいファイル。
  # remote が無くても使える。ref が解決できなければ止める（黙って全部や何も無しにしない）。
  git -C "$ROOT" rev-parse -q --verify "${SINCE}^{commit}" >/dev/null 2>&1 ||
    { echo "harness check: --since の ref（${SINCE}）がコミットとして解決できない。タスクを始めたときの git rev-parse HEAD を渡す" >&2
      [ -n "$STALE_MSG" ] && echo "  $STALE_MSG" >&2
      exit 2; }
  CHANGED="$( { git -C "$ROOT" -c core.quotePath=false diff --no-renames --name-only "$SINCE" -- 2>/dev/null
                git -C "$ROOT" -c core.quotePath=false ls-files --others --exclude-standard 2>/dev/null
              } | awk 'NF && !s[$0]++')"
  DELETED_FILES="$(git -C "$ROOT" -c core.quotePath=false diff --no-renames --name-only --diff-filter=D "$SINCE" -- 2>/dev/null)"
  CHANGED_MODE=1
  if printf '%s\n' "$CHANGED" | grep -qxF '.harness/checks.sh'; then CHANGED_MODE=0; fi   # 検査の登録が変われば全部
  if [ -n "$SINCE_NOTE" ]; then
    # --since auto: 長い検査の前に、求めた範囲を言う。ブランチに前のタスクのコミットが載っていると、
    # その分まで「関係あり」になって重い検査が回る（終わってからの要約では遅い）。
    since_commits="$(git -C "$ROOT" rev-list --count "${SINCE}..HEAD" 2>/dev/null || echo 0)"
    since_files="$(printf '%s' "$CHANGED" | awk 'NF' | wc -l | tr -d ' ')"
    echo "harness check: --since auto の範囲は $(printf '%.12s' "$SINCE")（${SINCE_NOTE}）から。コミット ${since_commits} 件とコミットしていない変更、変わったファイル ${since_files} 件。"
    if [ "$since_commits" -gt 1 ]; then
      # 件名を見せて、前のタスクのコミットかどうかをエージェントが見分けられるようにする（起点を控えていない
      # セッションでも、この一覧から今のタスクの直前のコミットを選べる）。
      echo "  この範囲のコミット（新しい順。多ければ先頭の 5 件）:"
      git -C "$ROOT" log --format='    %h %s' -n 5 "${SINCE}..HEAD" 2>/dev/null
      echo "  前のタスクのコミットが混ざっていれば、その分の検査も回る。今のタスクだけを見るなら、今のタスクの直前のコミットを --since <ref> で渡す（始めに git rev-parse HEAD を控えていればそれ）。"
    fi
  fi
elif [ "$FULL" = 0 ] && [ "$FAST" = 0 ] && [ -z "$ONLY" ]; then
  if git -C "$ROOT" rev-parse -q --verify HEAD >/dev/null 2>&1 && [ -n "$(git -C "$ROOT" remote 2>/dev/null)" ]; then
    CHANGED="$( { git -C "$ROOT" -c core.quotePath=false log --format= --name-only HEAD --not --remotes 2>/dev/null
                  git -C "$ROOT" -c core.quotePath=false diff --name-only HEAD 2>/dev/null
                  git -C "$ROOT" -c core.quotePath=false ls-files --others --exclude-standard 2>/dev/null
                } | awk 'NF && !s[$0]++')"
    CHANGED_MODE=1
    if printf '%s\n' "$CHANGED" | grep -qxF '.harness/checks.sh'; then CHANGED_MODE=0; fi   # 検査の登録が変われば全部
  fi
fi
# ---- タスクの範囲（test_scope。docs/spec/task-test-scope.md。決定 0020）----
# harness task start <id> が、タスクを走らせる作業ツリーに .harness/state/task-scope.json を書く
# （{"task": "T03", "paths": [<グロブ>…], "tests": […], "note": "…"}）。--since のときだけ使う:
#   (a) 検査に HARNESS_TASK_SCOPE=<そのファイルの絶対パス> を渡す。プロジェクトの「変わったファイル → 回すテスト」の
#       hook が、差分から選んだものに宣言した範囲のテストを足す（和を取る）ため。harness 自身は検査の選び方を変えない。
#   (b) 変わったファイルのうち paths に合わないものを `WARN out of scope: <file>` で言う。落とさない。全部に広げもしない。
# --full / --fast / 既定の検査では渡さない（外から来た HARNESS_TASK_SCOPE も消す。--full を範囲で絞らせない）。
unset HARNESS_TASK_SCOPE
SCOPE_FILE="$ROOT/.harness/state/task-scope.json"
SCOPE_TASK=""; SCOPE_PATHS=""; SCOPE_OUT_N=0; SCOPE_STATE=""
# JSON オブジェクトのファイルの、最上位の key の文字列（配列なら要素の文字列を 1 行ずつ）を出す。jq / node を前提にしない。
# bin/harness の json_top_strings と同じ読み方（互いを source しないので複製している。直すときは両方）。
# 終了コード: 0 = 出した（空の配列なら何も出さない） / 1 = key が無いか、文字列でも配列でもない / 2 = 壊れている。
scope_strings() { # file key
  awk -v want="$2" '
    { buf = buf $0 "\n" }
    function unesc(s,    o, j, ch) {
      o = ""
      for (j = 1; j <= length(s); j++) {
        ch = substr(s, j, 1)
        if (ch == "\\" && j < length(s)) { j++; ch = substr(s, j, 1); if (ch == "n") ch = "\n"; else if (ch == "t") ch = "\t" }
        o = o ch
      }
      return o
    }
    END {
      n = length(buf); d = 0; instr = 0; esc = 0; state = 1
      for (i = 1; i <= n; i++) {
        c = substr(buf, i, 1)
        if (instr) {
          if (esc) { str = str c; esc = 0; continue }
          if (c == "\\") { esc = 1; str = str c; continue }
          if (c != "\"") { str = str c; continue }
          instr = 0
          if (typ[d] == "{" && expk[d]) { key[d] = str; expk[d] = 0 }
          else if (d == 1 && key[1] == want && pending) { print unesc(str); state = 0; pending = 0 }
          else if (d == 2 && typ[1] == "{" && key[1] == want && typ[2] == "[") { print unesc(str) }
          continue
        }
        if (c ~ /[ \t\r\n]/) continue
        if (d == 1 && pending && c != "\"") { pending = 0; if (c == "[") state = 0 }
        if (c == "\"") { instr = 1; str = ""; continue }
        if (c == ":") { if (d == 1 && key[1] == want) pending = 1; continue }
        if (c == ",") { if (typ[d] == "{") expk[d] = 1; continue }
        if (c == "{" || c == "[") { d++; typ[d] = c; expk[d] = (c == "{"); key[d] = ""; continue }
        if (c == "}" || c == "]") { d--; continue }
      }
      if (instr || d != 0) exit 2
      exit state
    }
  ' "$1"
}
# paths のグロブに合うか。on と同じく `*` は / もまたぐ。末尾 / はその下全部、ディレクトリ名だけならその下も合う
# （グロブを含んでいても。src/**/dir は src/a/dir/f.ts に合う）。`**/` は 0 段のディレクトリにも合う
# （src/**/x.ts は src/x.ts に、src/**/dir/ は src/dir/f.ts にも合う）。先頭の ./ は落とす。
in_scope() { # <ファイル>   SCOPE_PATHS（1 行 1 グロブ）と照らす
  local f="$1" p q z s dir
  while IFS= read -r p; do
    p="${p#./}"
    [ -n "$p" ] || continue
    dir=0; case "$p" in */) dir=1; p="${p%/}" ;; esac
    # `/**/` を `/` に詰めた形（0 段）。${p//…/…} は bash 3.2 だと置換後の文字列にバックスラッシュが残るので使わない。
    z=""; s="$p"
    while case "$s" in */\*\*/*) true ;; *) false ;; esac; do z="$z${s%%/\*\*/*}/"; s="${s#*/\*\*/}"; done
    z="$z$s"
    for q in "$p" "$z" "${p#\*\*/}" "${z#\*\*/}"; do
      [ -n "$q" ] || continue
      # クォートしない: その下を照らす分岐でも、グロブをグロブとして効かせる。
      # shellcheck disable=SC2254
      if [ "$dir" = 1 ]; then
        case "$f" in $q/*) return 0 ;; esac
      else
        case "$f" in $q|$q/*) return 0 ;; esac
      fi
    done
  done <<EOF_SCOPE
$SCOPE_PATHS
EOF_SCOPE
  return 1
}
if [ -n "$SINCE" ] && [ -f "$SCOPE_FILE" ]; then
  src=0; SCOPE_PATHS="$(scope_strings "$SCOPE_FILE" paths)" || src=$?
  SCOPE_TASK="$(scope_strings "$SCOPE_FILE" task 2>/dev/null | head -1)"
  if [ "$src" != 0 ]; then
    SCOPE_STATE=unreadable
    echo "WARN .harness/state/task-scope.json を読めない（JSON が閉じていないか、paths が文字列の配列ではない）。範囲の判定はせず、検査にも渡さない。"
    echo "  直し方: {\"task\": \"<id>\", \"paths\": [\"src/x/**\"], \"tests\": [], \"note\": \"\"} の形に直す（docs/spec/task-test-scope.md）。"
  elif [ -z "$SCOPE_PATHS" ]; then
    SCOPE_STATE=empty
    echo "harness check: .harness/state/task-scope.json（${SCOPE_TASK:-不明}）の paths が空。範囲の外の判定はしない。"
  else
    SCOPE_STATE=ok
    [ "$CHANGED_MODE" = 1 ] && export HARNESS_TASK_SCOPE="$SCOPE_FILE"
    while IFS= read -r f; do
      [ -n "$f" ] || continue
      in_scope "$f" && continue
      SCOPE_OUT_N=$((SCOPE_OUT_N + 1))
      echo "WARN out of scope: $f"
    done <<EOF_SCOPE_CHANGED
$CHANGED
EOF_SCOPE_CHANGED
    if [ "$SCOPE_OUT_N" -gt 0 ]; then
      echo "  上の ${SCOPE_OUT_N} 件は、タスク（${SCOPE_TASK:-不明}）が宣言した範囲（.harness/state/task-scope.json の paths）の外。"
      echo "  意図した変更なら paths に足して報告に理由を書く。意図していなければ戻す。検査の選び方はこれで広げていない。"
    fi
  fi
fi
affected() { # <パス…（空白区切り。末尾 / はその下全部、* などのグロブ可）> <照らすファイル（1 行 1 つ）>
  local f p pats
  [ -n "$2" ] || return 1
  set -f; pats=($1); set +f      # グロブはここでは展開しない（下の case で照らす）
  [ "${#pats[@]}" -gt 0 ] || return 1   # bash 3.2 は空の配列を "${pats[@]}" で展開すると set -u で落ちる
  while IFS= read -r f; do
    for p in "${pats[@]}"; do
      # クォートしない: 末尾 / やその下を照らす分岐でも、グロブをグロブとして効かせる（2.6.0。src/**/dir/ が src/a/dir/f に合う）。
      # shellcheck disable=SC2254
      case "$p" in */) case "$f" in $p*) return 0 ;; esac ;; esac
      # shellcheck disable=SC2254
      case "$f" in $p|$p/*) return 0 ;; esac
    done
  done <<EOF_CHANGED
$2
EOF_CHANGED
  return 1
}

export HARNESS_CHECK_DELETED_FILES="$DELETED_FILES"

check() {
  local speed="" serial=0 on="" has_on=0 name cmd related="" on_delete=0 rerun="" base
  while :; do
    case "${1:-}" in
      fast) speed="fast"; shift ;;
      serial) serial=1; shift ;;
      on) on="${2:-}"; has_on=1; shift 2 2>/dev/null || shift ;;
      related) related="${2:-}"; shift 2 2>/dev/null || shift ;;
      related-on-delete) on_delete=1; shift ;;
      rerun) rerun="${2:-}"; shift 2 2>/dev/null || shift ;;
      *) break ;;
    esac
  done
  name="${1:-}"; cmd="${2:-}"; base="$name"
  if [ -z "$name" ] || [ -z "$cmd" ]; then
    echo "harness check: checks.sh の書式エラー。check [fast] [serial] [on \"<パス…>\"] [related \"<コマンド>\"] [related-on-delete] [rerun \"<コマンド>\"] \"<表示名>\" \"<コマンド>\" の形で書く（name='$name')" >&2
    fail=$((fail + 1)); failed_names+=("(malformed check)"); return
  fi
  if [ "$FAST" = 1 ] && [ "$speed" != "fast" ]; then
    skipped=$((skipped + 1)); return
  fi
  if [ -n "$ONLY" ] && ! printf '%s\n' "$name" | grep -qE -- "$ONLY"; then
    skipped=$((skipped + 1)); return
  fi
  if [ "$CHANGED_MODE" = 1 ] && [ "$has_on" = 1 ] && ! affected "$on" "$CHANGED"; then
    skipped=$((skipped + 1)); unaffected=$((unaffected + 1)); return
  fi
  # --since で related があれば、変わったファイル（今あるもの）だけを渡して関係するテストを選ばせる。
  # --fast なら、ステージしたファイルだけを渡す（pre-commit で整形・lint をリポジトリ全体にかけない）。
  # 消したファイルがあると、それを import していたテストを選べないので本来のコマンドを回す。related-on-delete を
  # 付けた検査は、それでも related を回す（消したファイルは HARNESS_CHECK_DELETED_FILES で渡る）。
  # on を書いた検査では、on のパスの外で消したファイル（文書など）は数えない（2.33.0）。
  local rel_files="" use_rel=0 relf="" gone=0
  if [ -n "$related" ]; then
    if [ -n "$DELETED_FILES" ] && { [ "$has_on" = 0 ] || affected "$on" "$DELETED_FILES"; }; then gone=1; fi
    if [ -n "$SINCE" ] && [ "$CHANGED_MODE" = 1 ] && { [ "$gone" = 0 ] || [ "$on_delete" = 1 ]; }; then
      rel_files="$CHANGED"; use_rel=1
    elif [ "$FAST" = 1 ] && [ "$STAGED_OK" = 1 ] && { [ "$gone" = 0 ] || [ "$on_delete" = 1 ]; }; then
      rel_files="$STAGED"; use_rel=1
    elif [ "$gone" = 1 ]; then
      full_on_delete=1
    fi
  fi
  if [ "$use_rel" = 1 ]; then
    local f args="" nf=0
    while IFS= read -r f; do
      [ -n "$f" ] && [ -e "$ROOT/$f" ] || continue
      args="$args $(printf '%q' "$f")"; nf=$((nf + 1)); relf="${relf}${f}
"
    done <<EOF_REL
$rel_files
EOF_REL
    # 消しただけの差分でも、related-on-delete の検査は回す（渡すファイルは 0 件）。
    if [ "$nf" -eq 0 ] && { [ "$on_delete" = 0 ] || [ -z "$DELETED_FILES" ]; }; then
      skipped=$((skipped + 1)); unaffected=$((unaffected + 1)); return
    fi
    cmd="${related}${args}"; name="$name (related: ${nf} files)"; related_n=$((related_n + 1))
  fi
  case "$name" in
    "docs index exists"|"doctor: FAIL 0") ;;   # seed（checks.seed.sh）の検査。名前を変えたら tests/seed.sh が落ちる
    *) product=$((product + 1)) ;;
  esac
  resolve_jobs
  if [ "$JOBS" -gt 1 ]; then
    Q_NAME+=("$name"); Q_CMD+=("$cmd"); Q_SERIAL+=("$serial"); Q_BASE+=("$base"); Q_RERUN+=("$rerun"); Q_RELF+=("$relf"); return
  fi
  printf '── %s\n' "$name"
  local start=$SECONDS rc=0 log
  log="$(mktemp)" || { echo "harness check: mktemp に失敗した（検査の出力の置き場）" >&2; exit 2; }
  SERIAL_LOG="$log"   # 中断されたら cleanup が消す
  if [ "$VERBOSE" = 1 ]; then
    # 流しながら、--retry の分類用にファイルにも残す
    { (cd "$ROOT" && bash -c "$cmd") 2>&1 || echo "$?" >"$log.rc"; } | tee "$log"
    [ -f "$log.rc" ] && { rc="$(cat "$log.rc")"; rm -f "$log.rc"; }
  else
    (cd "$ROOT" && bash -c "$cmd") >"$log" 2>&1 || rc=$?
    if [ "$rc" -eq 0 ]; then grep -E "$WARN_RE" "$log"; else cat "$log"; fi
  fi
  record "$name" "$cmd" "$rc" $((SECONDS - start)) "$base" "$rerun" "$log" "$relf"
  rm -f "$log"; SERIAL_LOG=""
}

join_cl() { if [ -n "$1" ]; then printf '%s, %s' "$1" "$2"; else printf '%s' "$2"; fi; }
record() { # <表示名> <コマンド> <終了コード> <秒> [<元の表示名> <rerun> <出力のファイル> <related で渡したファイル>]  — 結果の行を出し、集計に足す
  local name="$1" cmd="$2" rc="$3" sec="$4" base="${5:-$1}" rerun="${6:-}" out="${7:-}" relf="${8:-}" keep=""
  if [ "$rc" -eq 0 ]; then
    printf '   PASS (%ss)\n' "$sec"; pass=$((pass + 1))
  else
    printf '   FAIL (%ss) (%s)\n' "$sec" "$cmd"; fail=$((fail + 1)); failed_names+=("$name")
    if [ -n "$out" ] && [ -f "$out" ]; then
      local nl; nl="$(wc -l <"$out" | tr -d ' ')"
      [ "${nl:-0}" -gt "$FAIL_OUT_MAX" ] && big_fail="$(join_cl "$big_fail" "${base} ${nl} 行")"
    fi
    if [ "$RETRY" = 1 ]; then
      [ -n "$RETRY_DIR" ] || RETRY_DIR="$(mktemp -d)" || { echo "harness check: mktemp -d に失敗した（回し直しの置き場）" >&2; exit 2; }
      keep="$RETRY_DIR/f${#F_NAME[@]}.log"
      if [ -n "$out" ] && [ -f "$out" ]; then cp "$out" "$keep"; else : >"$keep"; fi
      F_BASE+=("$base"); F_NAME+=("$name"); F_CMD+=("$cmd"); F_RERUN+=("$rerun"); F_LOG+=("$keep"); F_RELF+=("$relf")
    fi
  fi
  timings="${timings}${sec}	${name}
"
  if [ "$FAST" = 1 ] && [ "$sec" -gt "$FAST_WARN_SEC" ]; then
    slow_fast="${slow_fast}    ${sec}s  ${name}
"
  fi
}

# 並列で回す（JOBS > 1 のとき、checks.sh を読み終えてから）。bash 3.2 には wait -n が無いので、
# 終わった印のファイルを短い間隔で見る。表示は登録順に、先頭から終わったものを流す。
run_queue() {
  local n=${#Q_NAME[@]} launched=0 printed=0 running i rc sec tmpd
  [ "$n" -gt 0 ] || return 0
  tmpd="$(mktemp -d)" || { echo "harness check: mktemp -d に失敗した（並列実行の置き場）" >&2; exit 2; }
  QUEUE_TMPD="$tmpd"   # 中断されたら cleanup が消す
  while [ "$printed" -lt "$n" ]; do
    running=0; i=$printed
    while [ "$i" -lt "$launched" ]; do [ -f "$tmpd/$i.done" ] || running=$((running + 1)); i=$((i + 1)); done
    while [ "$launched" -lt "$n" ] && [ "$running" -lt "$JOBS" ]; do
      # serial は単独で走らせる: 走っているものが終わるのを待ち、走っている間は次を始めない
      if [ "${Q_SERIAL[$launched]}" = 1 ] && [ "$running" -gt 0 ]; then break; fi
      if [ "$launched" -gt 0 ] && [ "${Q_SERIAL[$((launched - 1))]}" = 1 ] && [ ! -f "$tmpd/$((launched - 1)).done" ]; then break; fi
      (
        s=$SECONDS; r=0
        (cd "$ROOT" && bash -c "${Q_CMD[$launched]}") >"$tmpd/$launched.log" 2>&1 </dev/null || r=$?
        printf '%s %s\n' "$r" $((SECONDS - s)) >"$tmpd/$launched.tmp" && mv "$tmpd/$launched.tmp" "$tmpd/$launched.done"
      ) &
      QUEUE_PIDS="$QUEUE_PIDS $!"
      launched=$((launched + 1)); running=$((running + 1))
    done
    if [ -f "$tmpd/$printed.done" ]; then
      while [ "$printed" -lt "$launched" ] && [ -f "$tmpd/$printed.done" ]; do
        printf '── %s\n' "${Q_NAME[$printed]}"
        read -r rc sec <"$tmpd/$printed.done"
        if [ "$VERBOSE" = 1 ] || [ "$rc" -ne 0 ]; then cat "$tmpd/$printed.log"; else grep -E "$WARN_RE" "$tmpd/$printed.log"; fi
        record "${Q_NAME[$printed]}" "${Q_CMD[$printed]}" "$rc" "$sec" "${Q_BASE[$printed]}" "${Q_RERUN[$printed]}" "$tmpd/$printed.log" "${Q_RELF[$printed]}"
        printed=$((printed + 1))
      done
    else
      sleep 0.2 2>/dev/null || sleep 1
    fi
  done
  wait 2>/dev/null
  QUEUE_PIDS=""; QUEUE_TMPD=""; rm -rf "$tmpd"
}

# Stop hook の関門（決定 0030）のための記録。STOP_CHECK=always のプロジェクトだけ中身のハッシュが返る。
# 検査の間に中身が変わったら、何を検査したか言えないので記録しない（下の final の後で比べる）。
STOP_GATE="$ROOT/.harness/scripts/stop-gate.sh"; STOP_TREE=""
stop_tree() { [ -f "$STOP_GATE" ] && (cd "$ROOT" && CLAUDE_PROJECT_DIR="$ROOT" bash "$STOP_GATE" --tree </dev/null 2>/dev/null); }
if [ "$FAST" = 0 ] && [ -z "$ONLY" ]; then STOP_TREE="$(stop_tree)"; fi

# shellcheck disable=SC1090
source "$CHECKS"
run_queue

# ---- 落ちた検査の回し直しと分類（--retry / --task。決定 0024）----
# 既知の失敗は回し直さない。それ以外は 1 回だけ単独で（並列にせず）回し直す。rerun を書いた検査はそのコマンドで、
# 1 回目の出力のファイルを HARNESS_CHECK_FAILED_LOG で渡す（落ちた spec だけを回し直すため）。
CL_TASK=""; CL_FLAKY=""; CL_KNOWN=""; task_n=0
TECH_DEBT="${HARNESS_TECH_DEBT:-$ROOT/docs/tech-debt.md}"
KNOWN_EXIT=3
# docs/tech-debt.md の「既知の失敗」を含み返済済でない行のうち、`<表示名>` を含む行を見る。
#   表示名の後ろに `…` が無い行がある → "whole"（検査全体が既知の失敗）
#   後ろに `…` が並ぶ行だけ → その中身を 1 行 1 つ（spec など。rerun が判断する対象）
#   当たる行が無い → 何も出さない
known_units() { # <表示名>
  [ -f "$TECH_DEBT" ] || return 0
  grep -F '既知の失敗' "$TECH_DEBT" 2>/dev/null | grep -vF '返済済' | awk -v key="\`$1\`" '
    { i = index($0, key); if (!i) next
      rest = substr($0, i + length(key)); n = 0
      while (match(rest, /`[^`]+`/)) { print substr(rest, RSTART + 1, RLENGTH - 2); n++; rest = substr(rest, RSTART + RLENGTH) }
      if (n == 0) whole = 1 }
    END { if (whole) print "\001whole" }' | awk '/^\001whole$/ { w = 1; next } { u[++n] = $0 } END { if (w) print "\001whole"; else for (i = 1; i <= n; i++) print u[i] }'
}
if [ "$RETRY" = 1 ] && [ "${#F_NAME[@]}" -gt 0 ]; then
  echo
  echo "── 落ちた検査の回し直し（--retry。1 回だけ単独で）"
  i=0
  while [ "$i" -lt "${#F_NAME[@]}" ]; do
    b="${F_BASE[$i]}"
    units="$(known_units "$b")"
    if [ "$units" = "$(printf '\001whole')" ]; then
      echo "   分類: ${F_NAME[$i]} = 既知の失敗（docs/tech-debt.md に載っている。回し直さない）"
      CL_KNOWN="$(join_cl "$CL_KNOWN" "$b")"
    else
      rcmd="${F_RERUN[$i]:-${F_CMD[$i]}}"
      printf '── %s（回し直し）\n' "${F_NAME[$i]}"
      if [ -n "$units" ] && [ -z "${F_RERUN[$i]}" ]; then
        echo "   docs/tech-debt.md に、この検査の一部（$(printf '%s' "$units" | paste -sd ' ' -)）が既知の失敗として載っているが、rerun が無いので切り分けられない。checks.sh のこの検査に rerun \"<コマンド>\" を書き、HARNESS_CHECK_KNOWN_UNITS の対象だけが落ちたら終了コード 3 で終える。"
      fi
      s0=$SECONDS; r=0
      (cd "$ROOT" && HARNESS_CHECK_RERUN=1 HARNESS_CHECK_FAILED_LOG="${F_LOG[$i]}" HARNESS_CHECK_RELATED_FILES="${F_RELF[$i]}" \
        HARNESS_CHECK_KNOWN_UNITS="$units" HARNESS_CHECK_KNOWN_EXIT="$KNOWN_EXIT" bash -c "$rcmd") </dev/null 2>&1 || r=$?
      if [ "$r" -eq "$KNOWN_EXIT" ] && [ -n "$units" ] && [ -n "${F_RERUN[$i]}" ]; then
        echo "   分類: ${F_NAME[$i]} = 既知の失敗（rerun が、落ちたのは docs/tech-debt.md に載った対象だけと判断した。$((SECONDS - s0))s）"
        CL_KNOWN="$(join_cl "$CL_KNOWN" "$b")"
      elif [ "$r" -eq 0 ]; then
        echo "   分類: ${F_NAME[$i]} = 単独で回し直して通った（$((SECONDS - s0))s。${rcmd}）"
        CL_FLAKY="$(join_cl "$CL_FLAKY" "$b")"
      else
        echo "   分類: ${F_NAME[$i]} = このタスクのせい（回し直しても落ちた。$((SECONDS - s0))s。${rcmd}）"
        CL_TASK="$(join_cl "$CL_TASK" "$b")"; task_n=$((task_n + 1))
      fi
    fi
    i=$((i + 1))
  done
fi

echo
echo "harness check: pass=$pass fail=$fail skipped=$skipped  (${SECONDS}s)"
if [ "$CHANGED_MODE" = 1 ] && [ -n "$SINCE" ]; then
  echo "  ${SINCE}${SINCE_NOTE:+（--since auto: ${SINCE_NOTE}）} からの差分に関係する検査だけ回した（変わったファイル $(printf '%s' "$CHANGED" | awk 'NF' | wc -l | tr -d ' ') 件。飛ばした検査 ${unaffected} 件。関係するテストだけ選んだ検査 ${related_n} 件）。"
  [ "$full_on_delete" = 1 ] && echo "  消したファイルがあるので、related を書いた検査も本来のコマンドで回した（related-on-delete を付けた検査は除く）。"
  echo "  タスク単位の軽い検査。import をたどらない影響（文言・CSS・設定）は拾えないので、計画の最終レビューの前とリリースの前に harness check --full を回す（push の関門が求めたときも）。"
  if [ "$SCOPE_STATE" = ok ]; then
    echo "  タスクの範囲（${SCOPE_TASK:-不明}）: 範囲の外の変更 ${SCOPE_OUT_N} 件（WARN。落とさない）。検査に HARNESS_TASK_SCOPE=.harness/state/task-scope.json を渡した。"
  fi
elif [ "$FAST" = 1 ] && { [ "$related_n" -gt 0 ] || [ "$unaffected" -gt 0 ]; }; then
  echo "  related を書いた fast の検査には、ステージしたファイルだけを渡した（渡した検査 ${related_n} 件。ステージしたファイルが無いので飛ばした検査 ${unaffected} 件）。"
elif [ "$FAST" = 1 ] && [ "$full_on_delete" = 1 ]; then
  echo "  ステージした削除があるので、related を書いた fast の検査も本来のコマンドで回した。"
elif [ "$CHANGED_MODE" = 1 ]; then
  echo "  差分に関係する検査だけ回した（変わったファイル $(printf '%s' "$CHANGED" | awk 'NF' | wc -l | tr -d ' ') 件。関係しないので飛ばした検査 ${unaffected} 件）。全部回すのは harness check --full（計画の最終レビューの前とリリースの前。push の関門が求めたときも）。"
fi
# フルの検査が全部通ったら、検査した中身（追跡しているファイルのツリー）のハッシュを記録する（push の関門が
# push する先端のツリーと照らす。決定 0015）。ツリーで持つので、検査の後に中身を変えずにコミットしたり、
# コミットメッセージだけを直したりしても効く。追跡していない新しいファイルがあると、検査した中身と push する
# 中身がずれうるので記録しない。
if [ "$fail" -eq 0 ] && [ "$FAST" = 0 ] && [ -z "$ONLY" ] && [ -z "$SINCE" ] && [ "$skipped" -eq 0 ]; then
  if gd="$(git -C "$ROOT" rev-parse --absolute-git-dir 2>/dev/null)" && git -C "$ROOT" rev-parse -q --verify HEAD >/dev/null 2>&1; then
    if [ -n "$(git -C "$ROOT" ls-files --others --exclude-standard 2>/dev/null | head -1)" ]; then
      echo "  追跡していない新しいファイルがあるので、push 用の記録（フルの検査が通った）は残さない。コミットするか .gitignore に入れてから harness check --full を回す。"
    else
      snap="$(git -C "$ROOT" stash create 2>/dev/null)"   # コミットしていない変更を含む中身（作業ツリーは変えない）
      tree="$(git -C "$ROOT" rev-parse -q --verify "${snap:-HEAD}^{tree}" 2>/dev/null)"
      if [ -n "$tree" ]; then
        printf '%s\t%s\n' "$tree" "$(date +%Y-%m-%dT%H:%M:%S%z)" >>"$gd/harness-check-passed"
        echo "  フルの検査が通ったことを記録した（中身 ${tree:0:7}。この中身のコミットなら push の関門を通る）。"
      fi
    fi
  fi
fi

# 遅い順の要約。どの検査を直せば効くかを、推定ではなく実測で決めるための材料
# （`docs/spec/check-speed.md` の A3）。秒未満は 0s と出るので、合計と食い違う分は
# 「1 秒未満の検査の積み上げ」と読む。
if [ -n "$timings" ]; then
  slow="$(printf '%s' "$timings" | sort -rn | head -5 | awk -F'\t' '{ printf "    %ss  %s\n", $1, $2 }')"
  if [ -n "$slow" ]; then
    echo "  遅い順（上位 5 件）:"
    printf '%s\n' "$slow"
  fi
fi
if [ -n "$slow_fast" ]; then
  echo "  NOTE: fast の検査が ${FAST_WARN_SEC} 秒を超えた（pre-commit のたびに走る）:"
  printf '%s' "$slow_fast"
  echo "    数秒で終わらない検査（シナリオテストなど）は、.harness/checks.sh で fast を外してフルの検査に回す。"
  echo "    検査は減らない（harness check では今までどおり走る）。"
fi
# seed の検査しか無いと pass は常に空振りする（決定 0012）。pre-commit（--fast）では毎回うるさいので出さない。
if [ "$FAST" = 0 ] && [ "$product" -eq 0 ] && [ "$unaffected" -eq 0 ]; then
  # 宛先はエージェント。pass に添えた注記は「エラー文の修復手順」として読まれず、登録されないまま
  # NOTE だけが出続けうる。人に頼ませる形にもしない（頼み忘れる）。2.6.1
  echo "  NOTE: プロダクトの検査が 0 件。この pass は何も保証しない。"
  echo "    エージェントへ: このタスクの完了報告の前に、プロジェクトのテスト・lint・型検査のコマンド"
  echo "    （package.json の scripts、Makefile など）を .harness/checks.sh に check \"<表示名>\" \"<コマンド>\" の形で"
  echo "    登録し、harness check でこの NOTE が消えたことを確かめる（例は同ファイル冒頭のコメントと .agents/skills/harness/SKILL.md の「別のプロジェクトへ入れる」の 1）。確認は求めない。"
  echo "    テスト基盤が無ければ登録も導入もせず、完了報告に 1 行書く。"
fi
if [ -n "$big_fail" ]; then
  echo "  NOTE: 落ちた検査の出力が ${FAIL_OUT_MAX} 行を超えた（${big_fail}）。落ちた出力はエージェントの context に載り続ける。"
  echo "    失敗したテスト名と先頭のエラーだけを出す reporter にする（.agents/skills/check-tuning/SKILL.md の手順 2）。"
fi
[ -n "$STALE_MSG" ] && echo "  $STALE_MSG"
final=0
if [ "$fail" -gt 0 ]; then
  printf '  failed: %s\n' "${failed_names[@]}"
  echo "  失敗した検査の出力を読み、修復手順があればそれに従う。無ければ直した後に検査側へ手順を足す。"
  final=1
  if [ "$RETRY" = 1 ]; then
    echo "  分類（--retry）: このタスクのせい=[${CL_TASK}] 単独で回し直して通った=[${CL_FLAKY}] 既知の失敗=[${CL_KNOWN}]"
    [ "$task_n" -eq 0 ] && { echo "  このタスクのせいの失敗は無いので、終了コードは 0。報告に分類を書く。"; final=0; }
  fi
fi
STOP_NOTE=""
if [ -n "$STOP_TREE" ]; then
  stop_after="$(stop_tree)"
  if [ "$stop_after" = "$STOP_TREE" ]; then
    stop_result=pass; [ "$final" -eq 0 ] || stop_result=fail
    stop_scope=full; [ "$CHANGED_MODE" = 1 ] && stop_scope=diff
    printf '%s\n' "$CHANGED" | (cd "$ROOT" && CLAUDE_PROJECT_DIR="$ROOT" bash "$STOP_GATE" --record "$STOP_TREE" "$stop_result" "$stop_scope")
  else
    STOP_NOTE="検査の間に中身が変わったので、Stop hook 用の記録を残さない（$(git -C "$ROOT" -c core.quotePath=false diff --name-only "$STOP_TREE" "$stop_after" 2>/dev/null | head -3 | paste -sd ' ' -)）。検査が作るファイルなら .gitignore に入れる。"
    echo "  NOTE: $STOP_NOTE"
  fi
fi
# ---- 5 行以内の要約（--log / --task）----
if [ -n "$LOG_FILE" ]; then
  {
    head_sha="$(git -C "$ROOT" rev-parse --short=12 HEAD 2>/dev/null || echo -)"
    printf 'harness check: pass=%s fail=%s skipped=%s (%ss) HEAD=%s' "$pass" "$fail" "$skipped" "$SECONDS" "$head_sha"
    [ -n "$SINCE" ] && printf ' since=%.12s' "$SINCE"
    [ -n "$TASK_ID" ] && printf ' task=%s' "$TASK_ID"
    echo
    if [ "$fail" -gt 0 ]; then
      if [ "$RETRY" = 1 ]; then
        line="落ちた検査:"
        [ -n "$CL_TASK" ] && line="$line このタスクのせい=[${CL_TASK}]"
        [ -n "$CL_FLAKY" ] && line="$line 単独で回し直して通った=[${CL_FLAKY}]"
        [ -n "$CL_KNOWN" ] && line="$line 既知の失敗=[${CL_KNOWN}]"
        echo "$line"
      else
        old_ifs="$IFS"; IFS=','; echo "落ちた検査: ${failed_names[*]}"; IFS="$old_ifs"
      fi
    fi
    note=""
    [ "$SCOPE_OUT_N" -gt 0 ] && note="${note} 範囲の外の変更 ${SCOPE_OUT_N} 件（WARN out of scope）。"
    [ "$FAST" = 0 ] && [ "$product" -eq 0 ] && [ "$unaffected" -eq 0 ] && note="${note} プロダクトの検査が 0 件（NOTE）。"
    [ -n "$STALE_MSG" ] && note="${note} 入っている版が manifest の固定と違う（harness install）。"
    [ -n "$big_fail" ] && note="${note} 落ちた出力が ${FAIL_OUT_MAX} 行超（${big_fail}。check-tuning スキルで reporter を短く）。"
    warn_n="$(grep -cE "$WARN_RE" "$LOG_FILE" 2>/dev/null || true)"
    [ "${warn_n:-0}" -gt "$SCOPE_OUT_N" ] && note="${note} WARN $((warn_n - SCOPE_OUT_N)) 行。"
    [ -n "$STOP_NOTE" ] && note="${note} ${STOP_NOTE}"
    [ -n "$note" ] && echo "注意:${note}"
    echo "ログ: ${LOG_SHOW}（落ちた検査の出力は grep -n -A30 '^── <表示名>' で読む。全文を読まない）"
  } >&3
  SUMMARY_DONE=1
fi
exit "$final"
