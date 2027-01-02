#!/usr/bin/env bash
# tests/doctor.sh — harness doctor のシナリオテスト（このリポジトリ専用。ペイロードではない）
#
# 使い方:  bash tests/doctor.sh [<シナリオ名の部分一致>]
#   引数なし: 全シナリオを実行する。
#   引数あり: シナリオ名（scenario の第 1 引数）にその文字列を含むものだけ実行する。
#             例:  bash tests/doctor.sh "B6"        core.hooksPath のシナリオだけ
#                  bash tests/doctor.sh "gitignore"  gitignore 関連だけ
# 終了コード: 全シナリオ pass で 0、1 つでも落ちれば 1。フィルタに 1 件も一致しなければ 1。
#
# 枠:  scenario "<名前>" <setup関数> <expect関数>
#   setup 関数 : ${WORK}（使い捨ての一時ディレクトリ）にプロジェクトを作り、$PROJ を設定する
#   expect 関数: run_doctor / run_doctor_no_path などを呼び、expect_* で表明する
# シナリオを足すときは、先に落ちるシナリオを書いてから doctor.sh に診断項目を足す（TDD）。
#
# source の解決順（init / update / status / diff / upstream）は tests/source.sh で表明する。
# 上書きが無いときに status / doctor がネットワークへ出ないことは、このスイートで確認する。
#
# 直し方が単一の実行可能なコマンドである項目は、expect 関数の中で
# 「壊す → doctor で当該行が出る → apply_fix で直し方どおりに実行 → doctor で当該行が消える」
# まで表明する。T14 時点でこの枠に乗っているのは B3（manifest 破損。決定 0003 のとおり、
# version/source/agents の見出しが読めれば harness update、読めなければ壊れたものを退避して
# harness init --source をやり直す）/ B4（managed・seed ファイルの欠落）/ B5（CRLF 化。決定
# 0002 以降 update が生バイトで復元する）/ B6（git hooks。プロジェクトルートが git リポジトリで
# なければ git init から）/ B7（版ずれ・マーカー重複。決定 0002 以降 update が畳む）。
# B8 の「既存ファイルを書き換えた」系（.claude/skills のドリフトなど）はまだ個別の手順を
# 決めていないため、この枠にまだ入れていない。
#
# フィクスチャ共有: harness init はプロセス生成とファイル I/O が支配的で 1 回 ≒ 11 秒かかる。
# 26 シナリオの大半が「まず素の harness init をする」という同じ前提から始まるので、その前提を
# ensure_fixture で 1 回だけ作り、setup_init はそれを cp -a で複製するだけにする（init は再実行
# しない）。複製が「init 直後の状態」とずれていないかは、最初のシナリオ（D1）が複製直後の
# doctor で FAIL 0 になることを確認して担保する。ずれれば D1 が落ちて気付ける。
#
# 確認項目の束ね: 互いに干渉しない WARN（B4 の seed ファイル欠落 / B5 の .gitattributes /
# B6 の hooksPath / B11 の gitignore）は、ensure_warn_bundle が 1 つのプロジェクトでまとめて
# 壊し、doctor の前後 2 回分の出力をキャッシュする。対応する scenario はそのキャッシュを読んで
# 自分の持ち場だけを assert する（往復は 1 回に減るが、scenario 本体の本数・assert の本数は
# 個別に検証していたときのまま変えていない）。診断を途中で止めうる FAIL（manifest 破損など）
# は束ねず独立に残す。
#
# 同じ理由で、互いに独立して検証できる FAIL（B4 の managed ファイル欠落 / B8 の
# implementer.md 欠落 / B9 の role-reviewer 欠落。いずれも harness update で復元できる）は
# ensure_fail_bundle が同様に 1 つのプロジェクトにまとめて壊す。
set -u
unset HARNESS_SOURCE   # 付いたまま回すと、使い捨てではなくその作業ツリーに書き込む

REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
BASH_BIN="$(command -v bash)"
FILTER="${1:-}"
# 分割（決定 0015）: DOCTOR_SHARD=i/n なら、登録順の番号を n で割った余りが i-1 のシナリオだけ回す。
# .harness/checks.sh に 1/n〜n/n を並べて並列に回す。各分割はフィクスチャを自分で作るので互いに干渉しない。
SHARD_I=1; SHARD_N=1; SCENARIO_NO=0
if [ -n "${DOCTOR_SHARD:-}" ]; then
  case "$DOCTOR_SHARD" in
    [1-9]*/[1-9]*) SHARD_I="${DOCTOR_SHARD%/*}"; SHARD_N="${DOCTOR_SHARD#*/}" ;;
    *) echo "tests/doctor.sh: DOCTOR_SHARD は i/n の形（例: 2/4）。値: $DOCTOR_SHARD"; exit 2 ;;
  esac
  case "$SHARD_I$SHARD_N" in *[!0-9]*) echo "tests/doctor.sh: DOCTOR_SHARD は i/n の形（例: 2/4）。値: $DOCTOR_SHARD"; exit 2 ;; esac
  [ "$SHARD_I" -le "$SHARD_N" ] || { echo "tests/doctor.sh: DOCTOR_SHARD の i が n を超えている（${DOCTOR_SHARD}）"; exit 2; }
fi

passed=0; failed=0
failed_names=()
WORK=""; PROJ=""; OUT=""; CODE=0
# D3/A3 のシナリオが使う: harness init 自身の失敗時の出力を、その後の doctor 呼び出し
# （OUT/CODE を上書きする）とは別に保持しておく。
PARTIAL_INIT_OUT=""; PARTIAL_INIT_CODE=0
errors=()

# ---------------------------------------------------------------- 表明
expect_code() { # 期待する終了コード
  [ "$CODE" = "$1" ] || errors+=("終了コード: 期待 $1 / 実際 $CODE")
}
expect_out() { # 出力にこの正規表現があること
  printf '%s\n' "$OUT" | grep -qE "$1" || errors+=("出力に /$1/ が無い")
}
expect_not_out() { # 出力にこの正規表現が無いこと
  if printf '%s\n' "$OUT" | grep -qE "$1"; then errors+=("出力に /$1/ があってはいけない"); fi
}

# ---------------------------------------------------------------- 実行
run_doctor() { # 導入済みプロジェクトで CLI 経由の doctor を回す
  OUT="$(cd "$PROJ" && bash .harness/bin/harness doctor 2>&1)"; CODE=$?
}
run_doctor_in() { # <dir> [args...] 任意のディレクトリで、このリポジトリの bin/harness から doctor を回す
  local dir="$1"; shift
  OUT="$(cd "$dir" && bash "$REPO/bin/harness" doctor "$@" 2>&1)"; CODE=$?
}
run_doctor_without_path() { # PATH を潰して doctor.sh を直接回す（git 不在の再現）
  OUT="$(cd "$PROJ" && PATH=/nonexistent "$BASH_BIN" .harness/scripts/doctor.sh 2>&1)"; CODE=$?
}
run_doctor_with_broken_git() { # git だけが使えない PATH で doctor.sh を直接回す（git 無しでも内容比較が効くか）
  OUT="$(cd "$PROJ" && PATH="$WORK/nogit:$PATH" "$BASH_BIN" .harness/scripts/doctor.sh 2>&1)"; CODE=$?
}
# ディレクトリ単位ではなく実行ファイル単位で隠す: <探索元 PATH> を先頭から辿り、node/jq 以外の
# 実行ファイルだけを <出力先> へ最初に見つかったものだけスタブ化する（PATH の優先順位はそのまま
# 保たれる）。symlink が使えない環境（例: 非特権ユーザー・Developer Mode 無効の Windows Git
# Bash/MSYS2）では ln -s が黙って失敗し、出力先が git/sed 等を欠いたほぼ空のディレクトリになる。
# T01 が macOS の PATH 丸ごと除外方式で踏んだのと同型の「node/jq と無関係な理由で診断が総崩れ」
# が今度は Windows で再発しうる（最終レビュー指摘）。ln -s が失敗したら cp にフォールバックする。
#
# 1 ファイル単位で両方失敗しても、それだけで即失敗にはしない。実測（この macOS 機。実際の
# 開発機の $PATH で run_doctor_without_node_jq を素通しした際に発覚）で /usr/bin/sudo が
# `-r-s--x--x`（所有者以外は読めない setuid）のため、symlink を強制的に使えなくして cp だけに
# フォールバックさせると cp 自体が Permission denied で失敗した。sudo は doctor の診断に無関係で、
# それを理由にスタブ化全体を失敗させるのは過検知（sudo に限らず、読み取り制限つきの setuid
# バイナリが PATH 上にあるだけで再現しうる）。「握り潰さない」対象は個々のファイルの読み取り
# 権限ではなく、フォールバック機構そのものが効いていない状態（T01 が踏んだのと同型の、ほぼ何も
# stub 化できない総崩れ）。そこでファイルごとの失敗はスキップしつつ件数を数え、1 件も stub 化
# できなかったときだけ失敗を返す（呼び出し元が errors に積む）。
build_exe_stub() { # <探索元 PATH（コロン区切り）> <出力先ディレクトリ>
  local src_path="$1" dest="$2" dir f name
  rm -rf "$dest"; mkdir -p "$dest"
  local IFS=':'
  local stubbed=0 stub_fail_names=""
  for dir in $src_path; do
    [ -d "$dir" ] || continue
    for f in "$dir"/*; do
      [ -f "$f" ] && [ -x "$f" ] || continue
      name="$(basename "$f")"
      case "$name" in node|jq|node.exe|jq.exe) continue;; esac  # Windows の実体は .exe
      [ -e "$dest/$name" ] && continue
      if ln -s "$f" "$dest/$name" 2>/dev/null || cp "$f" "$dest/$name" 2>/dev/null; then
        stubbed=$((stubbed + 1))
      else
        stub_fail_names="$stub_fail_names $name"
      fi
    done
  done
  if [ -n "$stub_fail_names" ]; then
    echo "      （setup: ln -s も cp も失敗した実行ファイルをスキップ:${stub_fail_names}）" >&2
  fi
  [ "$stubbed" -gt 0 ]
}
run_doctor_without_node_jq() { # node/jq の実行ファイルだけを隠して doctor を回す（C3 の検証）
  # PATH=/nonexistent（run_doctor_without_path）は git/sed/awk まで消してしまい、C3（node/jq が
  # 無くても「全項目」が動く）の検証にならない（manifest が読めず B4/B5/B8 が丸ごとスキップされる）。
  # 「node/jq を含むディレクトリごと PATH から外す」だと、macOS 15+ のように jq が /usr/bin に
  # git・sed・tr 等と同居している実機で、それらまで道連れに消えてしまう（実測。tech-debt #3）。
  local stub="$WORK/stub-no-node-jq"
  if ! build_exe_stub "$PATH" "$stub"; then
    errors+=("setup: PATH 上のどの実行ファイルも stub化できなかった（ln -s も cp も失敗した。symlink 不可と cp 不可が重なっている）")
    return 1
  fi
  OUT="$(cd "$PROJ" && PATH="$stub" "$BASH_BIN" .harness/bin/harness doctor 2>&1)"; CODE=$?
}
apply_fix() { # <直し方どおりのコマンド文字列> — $PROJ の中でコピペしたのと同じように実行する
  ( cd "$PROJ" && eval "$1" ) >/dev/null 2>&1
}
# GNU sed の `sed -i 'expr' file` は BSD/macOS sed では通らない（-i の直後に空でもバックアップ拡張子の
# 引数が要る。付けないと sed 側の解釈がずれ、次の引数=ファイルパスをスクリプトとして食って
# 「invalid command code」で壊れる。実測: macOS 実機）。両方で同じ結果になる tmp+mv に統一する。
sed_i() { # <sed 式> <file>
  local tmp; tmp="$(mktemp)"
  sed "$1" "$2" >"$tmp" && mv "$tmp" "$2"
}

# ---------------------------------------------------------------- フィクスチャ（init 済みツリーの共有）
# SHARED はスイート全体で使う一時置き場。フィクスチャ本体はこの下に作り、個々のシナリオの
# ${WORK}（scenario ごとに作って rm -rf する）とは別に、最後にまとめて消す。
SHARED="$(mktemp -d)" || { echo "tests/doctor.sh: mktemp -d に失敗した（フィクスチャ置き場）"; exit 2; }
# Ctrl-C / CI のタイムアウト kill / 途中の exit のいずれでも使い捨てディレクトリを残さない
# （$WORK は scenario() が毎回作り直すので、trap 発火時点の最新値をそのまま参照すればよい）。
trap 'rm -rf "$WORK" "$SHARED" 2>/dev/null' EXIT INT TERM

FIXTURE_DONE=0; FIXTURE=""
ensure_fixture() { # 使い捨てプロジェクトに harness init した雛形ツリーを 1 回だけ作る
  [ "$FIXTURE_DONE" = 1 ] && return 0
  FIXTURE="$SHARED/fixture"; mkdir -p "$FIXTURE"
  (
    cd "$FIXTURE" &&
    git init -q . &&
    git -c user.email=t@t -c user.name=t commit -q --allow-empty -m init &&
    bash "$REPO/bin/harness" init --source "$REPO" &&
    # 2.0.0 から .githooks/pre-commit は seed（コミットする）。導入先が init の後にコミットした形に寄せて
    # index に載せる（載せないと全シナリオに B6 の「コミットされていない」WARN が混ざる）。
    git add .githooks/pre-commit .githooks/pre-push
  ) >"$SHARED/fixture-init.log" 2>&1 || { errors+=("setup: フィクスチャ構築（harness init）に失敗した。出力: $(tail -20 "$SHARED/fixture-init.log")"); return 1; }
  # init が 0 で終わっても、雛形が欠けていることがあった（2026-11-25、並列実行のときに AGENTS.md が無かった）。
  # 欠けたフィクスチャで全シナリオが巻き添えで落ちる前に、ここで init の出力ごと報告する。
  if [ ! -f "$FIXTURE/AGENTS.md" ]; then
    errors+=("setup: harness init は成功を返したが AGENTS.md が無い。init の出力（末尾 40 行）: $(tail -40 "$SHARED/fixture-init.log")")
    return 1
  fi
  FIXTURE_DONE=1
}

# ---------------------------------------------------------------- setup 部品
setup_empty() { # 未導入（git リポジトリですらない）ディレクトリ
  PROJ="$WORK/empty"; mkdir -p "$PROJ"
}
setup_init() { # 使い捨てプロジェクトをフィクスチャ（${FIXTURE}）から複製する。harness init は走らせない
  ensure_fixture || return 1
  PROJ="$WORK/p"
  cp -a "$FIXTURE" "$PROJ" 2>/dev/null || { errors+=("setup: フィクスチャの複製に失敗した"); return 1; }
}

# ---------------------------------------------------------------- 束ね: 干渉しない WARN（B4/B5/B6/B11）
# .gitattributes の行 / core.hooksPath / .gitignore の行 / seed ファイル（docs/tech-debt.md）の欠落は、
# 別ファイル・別設定で互いに干渉しない WARN。4 シナリオ分の「壊す→doctor→直す→doctor」を 1 回の
# 往復にまとめ、各シナリオはキャッシュされた doctor 出力（前 / 後）を読むだけにする。直し方は元の
# シナリオごとの文言をそのまま使う（hooksPath は git config core.hooksPath .githooks 単体、他は
# harness update。apply_plan は mode に関わらずこの 3 つを毎回打ち直し、欠けた seed ファイルも
# 復元する＝実測済み。詳細は setup_missing_seed_file の注記）ので、両方適用しても矛盾はしない。
WARN_BUNDLE_DONE=0; WARN_BUNDLE_DIR=""
WARN_BUNDLE_OUT_BEFORE=""; WARN_BUNDLE_CODE_BEFORE=0
WARN_BUNDLE_OUT_AFTER=""; WARN_BUNDLE_CODE_AFTER=0
ensure_warn_bundle() {
  [ "$WARN_BUNDLE_DONE" = 1 ] && return 0
  ensure_fixture || return 1
  WARN_BUNDLE_DIR="$SHARED/warn-bundle"
  cp -a "$FIXTURE" "$WARN_BUNDLE_DIR" 2>/dev/null || { errors+=("setup: WARN 束ねフィクスチャの複製に失敗した"); return 1; }
  ( grep -vxF '.harness/** text eol=lf' "$WARN_BUNDLE_DIR/.gitattributes" >"$WARN_BUNDLE_DIR/.gitattributes.tmp" &&
    mv "$WARN_BUNDLE_DIR/.gitattributes.tmp" "$WARN_BUNDLE_DIR/.gitattributes" ) ||
    { errors+=("setup: .gitattributes の書き換えに失敗した"); return 1; }
  git -C "$WARN_BUNDLE_DIR" config --unset core.hooksPath ||
    { errors+=("setup: core.hooksPath の解除に失敗した"); return 1; }
  # B11 は state/ backup/ conflicts/ の 3 つを見る。3 つとも消してから doctor に通す
  # （以前は state/ だけを消しており、backup/ conflicts/ の欠落検知は未検証だった。low 指摘）。
  ( grep -vxF '.harness/state/' "$WARN_BUNDLE_DIR/.gitignore" | grep -vxF '.harness/backup/' | grep -vxF '.harness/conflicts/' \
      >"$WARN_BUNDLE_DIR/.gitignore.tmp" &&
    mv "$WARN_BUNDLE_DIR/.gitignore.tmp" "$WARN_BUNDLE_DIR/.gitignore" ) ||
    { errors+=("setup: .gitignore の書き換えに失敗した"); return 1; }
  rm -f "$WARN_BUNDLE_DIR/docs/tech-debt.md"
  WARN_BUNDLE_OUT_BEFORE="$(cd "$WARN_BUNDLE_DIR" && bash .harness/bin/harness doctor 2>&1)"; WARN_BUNDLE_CODE_BEFORE=$?
  ( cd "$WARN_BUNDLE_DIR" && git config core.hooksPath .githooks ) >/dev/null 2>&1
  ( cd "$WARN_BUNDLE_DIR" && bash .harness/bin/harness update ) >/dev/null 2>&1
  WARN_BUNDLE_OUT_AFTER="$(cd "$WARN_BUNDLE_DIR" && bash .harness/bin/harness doctor 2>&1)"; WARN_BUNDLE_CODE_AFTER=$?
  WARN_BUNDLE_DONE=1
}

# ------------------------------------------------ 束ね: 独立に検証できる FAIL（欠落 → update で復元）
# manifest 記載の managed ファイル（state-template/progress.json）/ .claude/agents/implementer.md /
# .agents/skills/role-reviewer は、どれも「manifest 記載ファイルが無い」という独立の FAIL で、
# B3 の manifest 破損のように後続の診断をスキップさせるものではない。直し方はどれも harness
# update 1 回。3 シナリオ分の往復を 1 回にまとめる。
FAIL_BUNDLE_DONE=0; FAIL_BUNDLE_DIR=""
FAIL_BUNDLE_OUT_BEFORE=""; FAIL_BUNDLE_CODE_BEFORE=0
FAIL_BUNDLE_OUT_AFTER=""; FAIL_BUNDLE_CODE_AFTER=0
ensure_fail_bundle() {
  [ "$FAIL_BUNDLE_DONE" = 1 ] && return 0
  ensure_fixture || return 1
  FAIL_BUNDLE_DIR="$SHARED/fail-bundle"
  cp -a "$FIXTURE" "$FAIL_BUNDLE_DIR" 2>/dev/null || { errors+=("setup: FAIL 束ねフィクスチャの複製に失敗した"); return 1; }
  rm -f "$FAIL_BUNDLE_DIR/.harness/state-template/progress.json"
  rm -f "$FAIL_BUNDLE_DIR/.claude/agents/implementer.md"
  rm -rf "$FAIL_BUNDLE_DIR/.agents/skills/role-reviewer"
  FAIL_BUNDLE_OUT_BEFORE="$(cd "$FAIL_BUNDLE_DIR" && bash .harness/bin/harness doctor 2>&1)"; FAIL_BUNDLE_CODE_BEFORE=$?
  ( cd "$FAIL_BUNDLE_DIR" && bash .harness/bin/harness update ) >/dev/null 2>&1
  FAIL_BUNDLE_OUT_AFTER="$(cd "$FAIL_BUNDLE_DIR" && bash .harness/bin/harness doctor 2>&1)"; FAIL_BUNDLE_CODE_AFTER=$?
  FAIL_BUNDLE_DONE=1
}

# ---------------------------------------------------------------- 枠
scenario() { # <名前> <setup関数> <expect関数>
  local name="$1" setup="$2" expect="$3"
  SCENARIO_NO=$((SCENARIO_NO + 1))
  [ $(( (SCENARIO_NO - 1) % SHARD_N )) -eq $((SHARD_I - 1)) ] || return 0
  if [ -n "$FILTER" ]; then
    case "$name" in
      *"$FILTER"*) ;;
      *) return 0;;
    esac
  fi
  errors=(); PROJ=""; OUT=""; CODE=0
  WORK="$(mktemp -d)" || { echo "tests/doctor.sh: mktemp -d に失敗した"; exit 2; }
  # setup が非ゼロで返ったら expect を丸ごと飛ばす（従来どおり）が、その場合を明示的な失敗として
  # 記録する。以前は「setup 失敗 → expect 未実行 → errors が空 → PASS」という表明ゼロの緑があった。
  local setup_rc=0
  "$setup" || setup_rc=$?
  if [ "$setup_rc" -eq 0 ]; then
    "$expect"
  else
    errors+=("setup が失敗した（戻り値 ${setup_rc}）。expect は実行していない")
  fi
  rm -rf "$WORK"
  if [ "${#errors[@]}" -eq 0 ]; then
    printf 'PASS  %s\n' "$name"; passed=$((passed + 1))
  else
    printf 'FAIL  %s\n' "$name"
    printf '        - %s\n' "${errors[@]}"
    printf '      直近の出力:\n'
    printf '%s\n' "$OUT" | sed 's/^/        | /'
    failed=$((failed + 1)); failed_names+=("$name")
  fi
}

# ================================================================ シナリオ

# D1. 導入直後の doctor は FAIL 0 で exit 0。各行は「OK|WARN|FAIL  項目  →  直し方」形式、最後に集計行。
# フィクスチャの複製（cp -a）が「実際に harness init した直後の状態」とずれていないことも、
# ここで最初に確かめる（ずれれば FAIL 0 にならず、この最初のシナリオが落ちて気付ける）。
expect_fresh_install() {
  run_doctor
  expect_code 0
  expect_out '^(OK|WARN|FAIL) '
  expect_out '^harness doctor: OK=[0-9]+ WARN=[0-9]+ FAIL=0 INFO=[0-9]+$'
  expect_not_out '^FAIL '
  # WARN / FAIL 行には直し方（→）が付く
  if printf '%s\n' "$OUT" | grep -E '^(WARN|FAIL) ' | grep -qv '→'; then
    errors+=("直し方（→）の無い WARN / FAIL 行がある")
  fi
}
scenario "D1: init 直後の doctor は FAIL 0 / exit 0" setup_init expect_fresh_install

# A1. help に doctor の usage 行がある。
expect_help_has_doctor() {
  OUT="$(cd "$PROJ" && bash .harness/bin/harness help 2>&1)"; CODE=$?
  expect_code 0
  expect_out 'harness doctor'
}
scenario "A1: help に doctor の usage 行がある" setup_init expect_help_has_doctor

# low 指摘: doctor はオプションを取らない。--fix / --json を黙って無視すると「指定どおり動いた」
# と誤解されうる（spec: --fix は範囲外、--json は要望が出るまで未実装）。usage を出して非 0 で終わる。
expect_unknown_option() {
  run_doctor_in "$PROJ" --fix
  expect_code 2
  expect_out '未知の引数'
  expect_out 'harness doctor'
  run_doctor_in "$PROJ" --json
  expect_code 2
  expect_out '未知の引数'
}
scenario "doctor は未知のオプション（--fix / --json 等）を usage 付きで拒否する" setup_init expect_unknown_option

# D3 / A3. 未導入ディレクトリでは導入コピーが無い旨と harness init の案内を出して exit 2。
expect_not_installed() {
  run_doctor_in "$PROJ"
  expect_code 2
  expect_out '導入コピーが無い'
  expect_out 'harness init'
}
scenario "D3: 未導入ディレクトリで exit 2 と harness init の案内" setup_empty expect_not_installed

# D3/A3 拡張（no-silent-failures A3）: 「未導入（何も無い）」と「中途半端に配られた状態
# （manifest は無いが配布物はある）」を区別する。既存の D3 は完全に空のディレクトリしか見ておらず、
# 部分配布後の失敗は検証していなかった（反証役の指摘）。
#
# 実機再現と同じ方法で再現する: docs をファイルで塞ぐと、seed 雛形の配布（mkdir -p docs/...）が
# 失敗し、manifest.json を書く前に init 全体が落ちる（20 件超のファイルは既に配られている）。
setup_partial_install() {
  PROJ="$WORK/partial"; mkdir -p "$PROJ" || return 1
  ( cd "$PROJ" && git init -q . ) >/dev/null 2>&1
  touch "$PROJ/docs" || return 1
  PARTIAL_INIT_OUT="$(cd "$PROJ" && bash "$REPO/bin/harness" init --source "$REPO" 2>&1)"
  PARTIAL_INIT_CODE=$?
  if [ "$PARTIAL_INIT_CODE" -eq 0 ]; then
    errors+=("setup: harness init が成功してしまった（docs をファイルで塞ぐ再現が効かなくなった）")
    return 1
  fi
  if [ -f "$PROJ/.harness/manifest.json" ]; then
    errors+=("setup: manifest.json が書かれてしまった（残骸シナリオの前提が崩れた）")
    return 1
  fi
  if [ ! -e "$PROJ/.harness/scripts" ]; then
    errors+=("setup: 残骸が実際に残っていない（前提が崩れた）")
    return 1
  fi
  return 0
}
expect_partial_install() {
  # 1. その場で分かる（失敗直後の init 自身の出力）。反証役の指摘: stdout に流れる '+' 行だけでは
  # 「manifest は書いていない」という明示が無く、失敗直後の出力を見逃すと二度と得られない。
  OUT="$PARTIAL_INIT_OUT"; CODE="$PARTIAL_INIT_CODE"
  expect_code 1
  expect_out 'manifest\.json'
  expect_out '完了していない'
  expect_out '残っている'

  # 2. doctor を後から回しても分かる。「未導入（$ROOT/.harness/manifest.json が見つからない）」と
  # 同じ文言では「本当に何も無い」のか「途中まで配られている」のかが区別できないので、別の文言で
  # 報告する（修正前は manifest.json が無いというだけで即 exit 2 し、残骸には一切触れなかった）。
  run_doctor_in "$PROJ"
  expect_code 2
  expect_out '中途半端'
  expect_not_out '^harness doctor: 導入コピーが無い（'
  expect_out 'manifest\.json'
  expect_out '自動では消さない'
}
scenario "D3/A3: manifest.json を書く前に init が失敗すると、その場と doctor の両方で残骸に気づける" \
  setup_partial_install expect_partial_install

# B1. git が無ければ FAIL（PATH を潰した sub-shell で再現）。exit は 1。
# 注: bash の版判定は BASH_VERSINFO[0] で行うが、BASH_VERSINFO は readonly で上書きできないため
#     「bash < 4」のシナリオはここでは再現しない（実機が bash 3 の環境で doctor を回して確認する）。
expect_missing_git() {
  run_doctor_without_path
  expect_code 1
  expect_out '^FAIL .*git'
  expect_out '^harness doctor: OK=[0-9]+ WARN=[0-9]+ FAIL=[1-9][0-9]* INFO=[0-9]+$'
}
scenario "B1: git 不在なら FAIL / exit 1" setup_init expect_missing_git

# C3. node / jq が無くても「全項目」が実行できる。PATH 全潰し（B1 のシナリオ）は git/sed/awk も
# 道連れにして manifest が読めなくなり、B4/B5/B7/B11 が丸ごとスキップされるため C3 の検証にならない
# （最終レビュー low 指摘）。node/jq のディレクトリだけを外し、他の診断が一通り動くことを見る。
expect_no_node_jq() {
  run_doctor_without_node_jq
  expect_code 0
  expect_out '^WARN .*node'
  expect_out '^WARN .*jq'
  expect_not_out '^FAIL '
  # node/jq を隠しても他の診断（B4/B5/B7/B11）は最後まで実行される。
  expect_out '^OK .*manifest 記載ファイル'
  expect_out '^OK .*改行'
  expect_out '^OK .*AGENTS\.md'
  expect_out '^OK .*gitignore'
}
scenario "C3: node / jq が無くても全項目が実行できる（PATH から node/jq のディレクトリだけを外す）" setup_init expect_no_node_jq

# C3. build_exe_stub（旧 run_doctor_without_node_jq に埋め込まれていたスタブ化ロジック）は
# `ln -s` 失敗を `2>/dev/null` で握り潰すだけでフォールバックが無かった。Windows の Git Bash
# （MSYS2）は非特権ユーザー・Developer Mode 無効では symlink 作成に失敗するため、その場合
# スタブ先が git/sed 等を欠いたほぼ空のディレクトリになり、T01 が macOS で直したのと同型の
# 「node/jq と無関係な理由で診断が総崩れ」が今度は Windows で再発しうる（最終レビュー指摘）。
#
# この機の実 $PATH（数千ファイル、うち一部は GB 級のバイナリ）に対して ln を丸ごと壊すと、
# cp フォールバックが実バイナリを大量にコピーしにかかり非現実的に遅い（実測: 一度タイムアウトで
# kill された）。実 PATH を汚さない小さな使い捨てのソースディレクトリに対して build_exe_stub を
# 直接呼び、ln -s 失敗時に cp へフォールバックすることだけを見る（doctor 全体の統合的な確認は
# 下の「C3: node / jq が無くても全項目が実行できる」が実 PATH の ln -s 経路で担保している）。
expect_stub_ln_failure_falls_back_to_cp() {
  local src="$WORK/fake-src" fakebin="$WORK/fake-no-ln" dest="$WORK/fake-dest" saved_path="$PATH" i
  mkdir -p "$src" "$fakebin"
  for i in 1 2 3; do
    printf '#!/bin/sh\necho "tool%s"\n' "$i" > "$src/tool$i"
    chmod +x "$src/tool$i"
  done
  printf '#!/bin/sh\nexit 1\n' > "$fakebin/ln"
  chmod +x "$fakebin/ln"
  PATH="$fakebin:$PATH"
  build_exe_stub "$src" "$dest"
  local rc=$?
  PATH="$saved_path"
  [ "$rc" -eq 0 ] || errors+=("build_exe_stub が ln -s 失敗時に cp へフォールバックしなかった（rc=${rc}）")
  for i in 1 2 3; do
    if [ -L "$dest/tool$i" ]; then
      errors+=("tool${i} が symlink のまま stub 化されている（ln -s は失敗させたはず）")
    elif [ ! -f "$dest/tool$i" ]; then
      errors+=("tool${i} が cp フォールバックでも stub 化されなかった")
    fi
  done
}
scenario "C3: build_exe_stub は ln -s が失敗しても cp にフォールバックする" setup_empty expect_stub_ln_failure_falls_back_to_cp

# C3. ln -s も cp も両方失敗する（フォールバック先まで潰れている）極端な環境では、黙って通さず
# 検出できることを確認する（握り潰さない。受け入れ条件）。build_exe_stub は 1 ファイル単位の
# 失敗では失敗にしない（下の setup コメント、または harness/scripts/doctor.sh 相当のコメントに
# ある sudo の実測どおり、setuid で読み取り制限のあるバイナリなどは無関係な理由で cp が失敗し
# うるため）。ここでは 1 件も stub 化できない状況（フォールバック機構そのものが効いていない）を
# 作り、build_exe_stub が失敗を返す（0 件も stub 化しない）ことを見る。
expect_stub_double_failure_is_detected_not_swallowed() {
  local src="$WORK/fake-src" fakebin="$WORK/fake-no-ln-cp" dest="$WORK/fake-dest" saved_path="$PATH" i
  mkdir -p "$src" "$fakebin"
  for i in 1 2 3; do
    printf '#!/bin/sh\necho "tool%s"\n' "$i" > "$src/tool$i"
    chmod +x "$src/tool$i"
  done
  printf '#!/bin/sh\nexit 1\n' > "$fakebin/ln"
  printf '#!/bin/sh\nexit 1\n' > "$fakebin/cp"
  chmod +x "$fakebin/ln" "$fakebin/cp"
  PATH="$fakebin:$PATH"
  build_exe_stub "$src" "$dest"
  local rc=$?
  PATH="$saved_path"
  [ "$rc" -ne 0 ] || errors+=("build_exe_stub が ln -s も cp も失敗する状況で成功（rc=0）を返した（握り潰している）")
  [ -e "$dest/tool1" ] && errors+=("stub化できていないはずの tool1 が \$dest に存在する")
}
scenario "C3: build_exe_stub は ln -s も cp も失敗したら失敗を返す（握り潰さない）" \
  setup_empty expect_stub_double_failure_is_detected_not_swallowed

# B3. manifest が壊れていれば FAIL（存在はするが harness_version 等が読めない形にする）。
# version/source/agents の見出しごと読めないケース: harness update は source を解決できず
# 失敗し、harness init は manifest.json があるだけで拒否するので、壊れたものを退避してから
# 元の source を指定して init をやり直す以外に道が無い（決定 0003。実測済み）。
setup_broken_manifest() {
  setup_init || return 1
  printf '{ "broken"\n' > "$PROJ/.harness/manifest.json"
}
expect_broken_manifest() {
  run_doctor
  expect_code 1
  expect_out '^FAIL .*manifest'
  expect_out 'init --source'
  # 黙ってスキップしない: manifest に依存する診断を飛ばしたことが出力で分かる
  expect_out '^WARN .*スキップ'
  apply_fix "mv .harness/manifest.json .harness/manifest.json.broken && bash .harness/bin/harness init --source '$REPO'"
  run_doctor
  expect_code 0
  expect_not_out '^FAIL .*manifest'
  expect_not_out '^WARN .*スキップ'
}
scenario "B3: manifest が壊れていれば FAIL（退避して init --source で直る）" setup_broken_manifest expect_broken_manifest

# B3. manifest のエントリが 1 行 1 件で書かれていなければ FAIL（bin/harness も同じ前提で読めない）。
# 偽の全快の再発防止: 以前は grep -c の `|| echo 0` が "0\n0" を作って整数比較が壊れ、
# 「エントリ 0 件」のガードが常に偽になり、managed ファイルを消しても FAIL 0 / exit 0 を返していた。
setup_manifest_entries_one_line() {
  setup_init || return 1
  # files の各エントリを 1 行に畳む（整形ツールを通した manifest を模す）。見出しキーは 1 行 1 個のまま。
  awk '/^    \{"path"/ { sub(/^ +/, ""); printf "%s", $0; next } { print }' \
    "$PROJ/.harness/manifest.json" > "$PROJ/.harness/manifest.tmp" &&
    mv "$PROJ/.harness/manifest.tmp" "$PROJ/.harness/manifest.json" || return 1
  # 壊れた manifest を「全部そろっている」と報告しないことを見るため、managed ファイルも消しておく
  rm -f "$PROJ/.harness/scripts/gc.sh" "$PROJ/.harness/state-template/progress.json"
}
expect_manifest_entries_one_line() {
  run_doctor
  expect_code 1
  expect_out '^FAIL .*manifest'
  expect_not_out 'integer expression expected'
  expect_not_out '^OK .*manifest 記載ファイル'
  expect_out '^WARN .*スキップ'
  # version/source/agents の見出しは読めているので、files の記載が壊れていても
  # harness update がツリーの実物から作り直せる（決定 0003。実測済み）。
  apply_fix "bash .harness/bin/harness update"
  run_doctor
  expect_code 0
  expect_not_out '^FAIL .*manifest'
}
scenario "B3: エントリが 1 行 1 件でなければ FAIL（偽の全快を出さない。update で直る）" setup_manifest_entries_one_line expect_manifest_entries_one_line

# B3. files が空なら FAIL（エントリ 0 件のガードが効いているか）。
setup_manifest_empty_files() {
  setup_init || return 1
  awk '/^  "files": \[/ { print "  \"files\": []"; skip = 1; next }
       skip == 1 && /^  \]/ { skip = 0; next }
       skip == 1 { next }
       { print }' \
    "$PROJ/.harness/manifest.json" > "$PROJ/.harness/manifest.tmp" &&
    mv "$PROJ/.harness/manifest.tmp" "$PROJ/.harness/manifest.json" || return 1
  rm -f "$PROJ/.harness/scripts/gc.sh"
}
expect_manifest_empty_files() {
  run_doctor
  expect_code 1
  expect_out '^FAIL .*manifest'
  expect_not_out 'integer expression expected'
  expect_not_out '^OK .*manifest 記載ファイル'
  expect_out '^WARN .*スキップ'
  apply_fix "bash .harness/bin/harness update"
  run_doctor
  expect_code 0
  expect_not_out '^FAIL .*manifest'
}
scenario "B3: files が空なら FAIL（update で直る）" setup_manifest_empty_files expect_manifest_empty_files

# B4. manifest 記載の managed ファイルを削除すると FAIL で一覧に出る（update で直る）。
# 束ね: 下の B8（implementer.md 欠落）/ B9（role-reviewer 欠落）と同じプロジェクトにまとめて
# 壊し、doctor の前後 2 回分の出力を ensure_fail_bundle でキャッシュする。
setup_missing_managed_file() { ensure_fail_bundle && PROJ="$FAIL_BUNDLE_DIR"; }
expect_missing_managed_file() {
  OUT="$FAIL_BUNDLE_OUT_BEFORE"; CODE="$FAIL_BUNDLE_CODE_BEFORE"
  expect_code 1
  expect_out '^FAIL .*state-template/progress\.json'
  OUT="$FAIL_BUNDLE_OUT_AFTER"; CODE="$FAIL_BUNDLE_CODE_AFTER"
  expect_code 0
  expect_not_out '^FAIL .*state-template/progress\.json'
}
scenario "B4: managed ファイルの欠落は FAIL（update で直る）" setup_missing_managed_file expect_missing_managed_file

# B4. manifest 記載の seed ファイルを削除すると WARN（FAIL にはしない）。update を走らせると
# 実は復元される（apply_plan は seed が無ければ雛形から作る。実測済み。doctor 自体の直し方の
# 文言は「手で作る」寄りだが、実際に往復しても矛盾は出ない）。
# 束ね: 下の B5/B6/B11 と同じ ensure_warn_bundle のキャッシュを読む。
setup_missing_seed_file() { ensure_warn_bundle && PROJ="$WARN_BUNDLE_DIR"; }
expect_missing_seed_file() {
  OUT="$WARN_BUNDLE_OUT_BEFORE"; CODE="$WARN_BUNDLE_CODE_BEFORE"
  expect_code 0
  expect_out '^WARN .*docs/tech-debt\.md'
  expect_not_out '^FAIL .*docs/tech-debt\.md'
  OUT="$WARN_BUNDLE_OUT_AFTER"; CODE="$WARN_BUNDLE_CODE_AFTER"
  expect_code 0
  expect_not_out '^WARN .*docs/tech-debt\.md'
}
scenario "B4: seed ファイルの欠落は WARN" setup_missing_seed_file expect_missing_seed_file

# B5. managed ファイルを CRLF 化すると FAIL（autocrlf を疑う直し方付き）。
setup_crlf_managed_file() {
  setup_init || return 1
  awk '{printf "%s\r\n", $0}' "$PROJ/.harness/scripts/gc.sh" > "$PROJ/.harness/scripts/gc.sh.tmp" &&
    mv "$PROJ/.harness/scripts/gc.sh.tmp" "$PROJ/.harness/scripts/gc.sh"
}
expect_crlf_managed_file() {
  run_doctor
  expect_code 1
  expect_out '^FAIL .*scripts/gc\.sh'
  expect_out 'autocrlf'
  # update は git checkout を経由せず生バイトで復元するので、core.autocrlf の設定に
  # 関係なく直る（決定 0002 / 0003。実測済み）。
  apply_fix "bash .harness/bin/harness update"
  run_doctor
  expect_code 0
  expect_not_out '^FAIL .*scripts/gc\.sh'
}
scenario "B5: managed ファイルの CRLF 化は FAIL（update で直る）" setup_crlf_managed_file expect_crlf_managed_file

# B5. .gitattributes から .harness/** の行を消すと WARN。
# 束ね: 上の B4（seed 欠落）と下の B6/B11 と同じプロジェクトにまとめて壊し、doctor の前後
# 2 回分の出力を ensure_warn_bundle でキャッシュする。
setup_missing_gitattributes_line() { ensure_warn_bundle && PROJ="$WARN_BUNDLE_DIR"; }
expect_missing_gitattributes_line() {
  OUT="$WARN_BUNDLE_OUT_BEFORE"; CODE="$WARN_BUNDLE_CODE_BEFORE"
  expect_code 0
  expect_out '^WARN .*gitattributes'
  OUT="$WARN_BUNDLE_OUT_AFTER"; CODE="$WARN_BUNDLE_CODE_AFTER"
  expect_code 0
  expect_not_out '^WARN .*gitattributes'
  expect_out '^OK .*gitattributes'
}
scenario "B5: .gitattributes に .harness/** eol=lf が無ければ WARN（update で直る）" setup_missing_gitattributes_line expect_missing_gitattributes_line

# B6. core.hooksPath を外すと WARN（直し方に git config core.hooksPath .githooks）。
# 束ね: 上の B4/B5 と同じ ensure_warn_bundle のキャッシュを読む。
setup_no_hookspath() { ensure_warn_bundle && PROJ="$WARN_BUNDLE_DIR"; }
expect_no_hookspath() {
  OUT="$WARN_BUNDLE_OUT_BEFORE"; CODE="$WARN_BUNDLE_CODE_BEFORE"
  expect_code 0
  # `hooks` だけで照合しない: 0.7.0 で Codex 側の hook（`Codex の標準 deny hook …`）が
  # 別項目として増え、B6 とは無関係な WARN/OK がここに混ざるようになった。B6 が見ているのは
  # git hooks なので、対象をそこに限る（表明の数も意味も変えない）。
  expect_out '^WARN .*git hooks'
  expect_out 'git config core\.hooksPath \.githooks'
  OUT="$WARN_BUNDLE_OUT_AFTER"; CODE="$WARN_BUNDLE_CODE_AFTER"
  expect_code 0
  expect_not_out '^WARN .*git hooks'
  expect_out '^OK .*git hooks'
}
scenario "B6: core.hooksPath が外れていれば WARN（直し方のコマンドで直る）" setup_no_hookspath expect_no_hookspath

# B6（2.0.0。決定 0016）: .githooks/pre-commit は seed（コミットする）。コミットしていないと、git worktree add
# で作った作業ツリーにはフックが無く（core.hooksPath は相対パス）、そこでのコミットは検査なしで通る。
setup_hook_untracked() {
  setup_init || return 1
  git -C "$PROJ" rm -q --cached .githooks/pre-commit >/dev/null 2>&1 ||
    { errors+=("setup: pre-commit を index から外せなかった"); return 1; }
}
expect_hook_untracked() {
  run_doctor
  expect_code 0
  expect_out '^WARN .*git hooks: \.githooks/pre-commit がコミットされていない'
  expect_out '→.*git add --chmod=\+x \.githooks/pre-commit'
  expect_not_out '^OK .*git hooks'
  # 直し方どおり index に載せると OK
  git -C "$PROJ" add --chmod=+x .githooks/pre-commit
  run_doctor
  expect_not_out '^WARN .*git hooks'
  expect_out '^OK .*git hooks'
}
scenario "B6: seed の pre-commit がコミットされていなければ WARN（linked worktree で検査が飛ぶ）" \
  setup_hook_untracked expect_hook_untracked

# 1.x の manifest（pre-commit は managed＝gitignore が正しい形）では、追跡していなくても言わない。
setup_hook_untracked_v1() {
  setup_hook_untracked || return 1
  sed_i 's#\("path":"\.githooks/pre-commit","src":"@pre-commit","ownership":"\)seed#\1managed#' "$PROJ/.harness/manifest.json"
  grep -q '"path":".githooks/pre-commit","src":"@pre-commit","ownership":"managed"' "$PROJ/.harness/manifest.json" ||
    { errors+=("setup: manifest の ownership を managed にできなかった"); return 1; }
}
expect_hook_untracked_v1() {
  run_doctor
  expect_not_out 'pre-commit がコミットされていない'
  expect_out '^OK .*git hooks'
}
scenario "B6: 1.x の manifest（pre-commit が managed）なら、追跡していなくても WARN にしない" \
  setup_hook_untracked_v1 expect_hook_untracked_v1

# B6. プロジェクトルートが git リポジトリでなければ（.git が無い）、core.hooksPath はそもそも
# 設定できない（git config core.hooksPath ... は fatal: not in a git directory で落ちる。
# 実測済み）。「未設定」と混同せず、根本原因を先に告げる（決定 0003）。
# .git ごと消す性質上、他の WARN 束ね（git config を使う）とは同居できないので独立させる。
setup_no_git_repo() {
  setup_init || return 1
  rm -rf "$PROJ/.git"
}
expect_no_git_repo() {
  run_doctor
  expect_code 0
  expect_out '^WARN .*git リポジトリではない'
  expect_out 'fatal: not in a git directory'
  expect_out 'git init'
  # 2.0.0 から直し方に git add --chmod=+x .githooks/pre-commit も入る（入れないと B6 の「コミットされていない」WARN が残る）
  expect_out 'git add --chmod=\+x \.githooks/pre-commit'
  apply_fix "git init . && git config core.hooksPath .githooks && git add --chmod=+x .githooks/pre-commit"
  run_doctor
  expect_code 0
  expect_not_out '^WARN .*git リポジトリではない'
  expect_out '^OK .*git hooks'
}
scenario "B6: プロジェクトルートが git リポジトリでなければ根本原因を告げる（git init で直る）" setup_no_git_repo expect_no_git_repo

# B6. core.hooksPath は正しく .githooks を指しているのに .githooks/pre-commit 自体が無い状態
# （clone のされ方や手違いで managed ファイルだけ抜け落ちた等）だと、旧コードは 1 つの if で
# 「hooksPath が .githooks になっていない、または pre-commit が無い」とまとめて報告していた。
# 現在値は既に .githooks なので前置きが事実と矛盾し、直し方の `git config core.hooksPath
# .githooks` も no-op（設定はすでに正しいので何も変わらない）だった（最終レビュー指摘。実機で
# 再現）。同じ状態は B4（manifest 記載ファイルの存在チェック）が独立に FAIL で捕捉して
# harness update という有効な直し方を出すため doctor 全体は exit 1 になり黙っては通らないが、
# ここで直すのは B6 の行そのものが自己矛盾している点。
setup_hookspath_ok_precommit_missing() {
  setup_init || return 1
  ( cd "$PROJ" && git config core.hooksPath .githooks ) >/dev/null 2>&1 ||
    { errors+=("setup: git config core.hooksPath .githooks に失敗した"); return 1; }
  rm -f "$PROJ/.githooks/pre-commit"
}
expect_hookspath_ok_precommit_missing() {
  run_doctor
  # hooksPath 自体は正しいので、「.githooks になっていない」という矛盾した前置きを出さない。
  expect_not_out 'hooksPathが?\.githooksになっていない'
  expect_not_out 'hooksPath が \.githooks になっていない'
  # 状態に合った文言（hooksPath は正しいが pre-commit が無い）を出す。
  expect_out 'git hooks.*\.githooks.*設定されているが.*pre-commit.*無い'
  # 直し方は実際にファイルを復元できるもの（harness update）で、no-op の git config 単体ではない。
  expect_out 'bash \.harness/bin/harness update'
  expect_not_out '→  git config core\.hooksPath \.githooks$'
}
scenario "B6: hooksPath は正しいが pre-commit 自体が無ければ矛盾しない文言と有効な直し方を出す" \
  setup_hookspath_ok_precommit_missing expect_hookspath_ok_precommit_missing

# B6. フックは「実行ビットが無ければ git に黙って無視される」（commit は成功し、hint が 1 行出るだけ）。
# -f（存在）しか見ないと、検査が走っていないのに OK を出す＝偽の全快になる（2026-09-20 に macOS 実機で
# 発覚。このリポジトリ自身の .githooks/pre-commit が index も作業ツリーも 100644 で、pre-commit が
# 一度も走っていなかった）。ハーネスの根幹（「check が完了の客観条件」）に関わるので実行可否まで見る。
# 重大度は FAIL（決定 0007。T02 では WARN に据え置いていたが、検査の門番が不在の状態は劣化ではなく
# FAIL 相当と判断し直した）。
setup_hook_not_executable() {
  setup_init || return 1
  chmod -x "$PROJ/.githooks/pre-commit"
}
expect_hook_not_executable() {
  # 作業ツリーの実行ビットを落とせない環境（Windows の Git など）では、この表明自体が意味を持たない。
  # 落とせたときだけ表明する（下の「filemode=false」シナリオがその環境側の期待を受け持つ）。
  if [ -x "$PROJ/.githooks/pre-commit" ]; then
    echo "      （この環境では chmod -x が効かないためスキップ）"
    return 0
  fi
  run_doctor
  expect_code 1
  expect_out '^FAIL .*pre-commit'
  expect_out '実行ビット'
  expect_out 'chmod \+x \.githooks/pre-commit'
  apply_fix "chmod +x .githooks/pre-commit"
  run_doctor
  expect_code 0
  expect_out '^OK .*git hooks'
  expect_not_out '^FAIL .*pre-commit'
  expect_not_out '^WARN .*pre-commit'
}
scenario "B6: pre-commit に実行ビットが無ければ FAIL（決定 0007。chmod +x で直る）" \
  setup_hook_not_executable expect_hook_not_executable

# B6. git index 上の mode（100644 か 100755 か）も見る。作業ツリーだけ chmod +x しても、index が
# 100644 のままだと **clone した先で実行ビットが付かず**、そちらでフックが黙って無視される。
# index の mode は core.filemode の設定に関係なく git が記録するので、どの OS でも同じに見える。
# 重大度は FAIL（決定 0007。受け入れ条件 3(a)）。
setup_hook_index_mode_644() {
  setup_init || return 1
  # 追跡対象になったフックを普通に stage し、index 上の実行ビットだけを落とす。
  ( cd "$PROJ" && git add .githooks/pre-commit && git update-index --chmod=-x .githooks/pre-commit ) >/dev/null 2>&1 ||
    { errors+=("setup: index の mode を 100644 にできなかった"); return 1; }
}
expect_hook_index_mode_644() {
  run_doctor
  expect_code 1
  expect_out '^FAIL .*pre-commit'
  expect_out '100644'
  expect_out 'git update-index --chmod=\+x \.githooks/pre-commit'
  apply_fix "chmod +x .githooks/pre-commit && git update-index --chmod=+x .githooks/pre-commit"
  run_doctor
  expect_code 0
  expect_out '^OK .*git hooks'
  expect_not_out '^FAIL .*pre-commit'
  expect_not_out '^WARN .*git hooks'
  expect_not_out '^WARN .*配布物がまだ git に追跡されている'
}
scenario "B6: pre-commit の index mode が 100644 なら FAIL（決定 0007。clone 先で実行ビットが付かない）" \
  setup_hook_index_mode_644 expect_hook_index_mode_644

# B6. Windows の Git は core.filemode=false が既定で、作業ツリーの実行ビットに意味が無い
# （chmod しても git は記録せず、フックは別の経路で実行される）。そこで filemode=false のときは
# 作業ツリー側の -x を見ない。ここを見ると **Windows で全員に偽の FAIL**が出る（診断の信用が落ち、
# 本物の FAIL が読み飛ばされる）ので、macOS からその状況を再現して「出ないこと」を表明する
# （受け入れ条件 3(b)）。
setup_hook_filemode_false() {
  setup_init || return 1
  ( cd "$PROJ" && git config core.filemode false ) >/dev/null 2>&1 || return 1
  chmod -x "$PROJ/.githooks/pre-commit"
}
expect_hook_filemode_false() {
  run_doctor
  expect_code 0
  expect_out '^OK .*git hooks'
  expect_not_out '^FAIL .*pre-commit'
  expect_not_out '^WARN .*pre-commit'
}
scenario "B6: core.filemode=false なら作業ツリーの実行ビットで警告しない（Windows で偽の FAIL/WARN を出さない）" \
  setup_hook_filemode_false expect_hook_filemode_false

# B12(managed). tech-debt #14: #13 の case 衝突検出（B12）は ownership=seed だけが対象で、
# managed（.githooks/pre-commit を含む）は対象外だった。既存に case 違いの無関係なファイル
# （.githooks/Pre-commit）があると、init はそれを seed 分岐の CASE-CONFLICT ではなく汎用の
# CONFLICT として .harness/conflicts/ へ逃がすだけで、doctor の B6 は実行ビット等しか見ないため
# 「OK git hooks（... 実行可能）」と恒久的に緑を返し続けていた（onboarding-polish 最終レビューの
# 反証役が実機確認）。
#
# 実 FS の case 区別に依存させず決定的に再現する: seed_case_collision() 自体は find -name/-iname
# の文字列比較で実 FS 非依存だが、doctor がそれを呼ぶかどうかを決める fs_case_insensitive() は
# 実ホストの FS を見る。ここでは doctor が source する .harness/scripts/seed-case.sh の
# fs_case_insensitive() を「常に区別しない」へ差し替えて、ホストの実 FS に関わらず再現する
# （tests/seed-case.sh の X1 と同じ考え方: 判定ロジックそのものはホスト非依存に保ちつつ、
# 「この環境は case を区別しないか」だけを外から固定する）。
setup_managed_case_collision() {
  setup_init || return 1
  {
    cat "$PROJ/.harness/scripts/seed-case.sh"
    echo
    echo 'fs_case_insensitive() { return 0; }  # test override: 常に case を区別しないことにする'
  } >"$PROJ/.harness/scripts/seed-case.sh.new" &&
    mv "$PROJ/.harness/scripts/seed-case.sh.new" "$PROJ/.harness/scripts/seed-case.sh" ||
    { errors+=("setup: seed-case.sh の上書きに失敗した"); return 1; }
  rm -f "$PROJ/.githooks/pre-commit"
  # フィクスチャは pre-commit を index に載せている（2.0.0 から seed）。既存の Pre-commit だけがある形にする
  git -C "$PROJ" rm -q --cached .githooks/pre-commit >/dev/null 2>&1 ||
    { errors+=("setup: pre-commit を index から外せなかった"); return 1; }
  cat >"$PROJ/.githooks/Pre-commit" <<'HOOK'
#!/usr/bin/env bash
echo "unrelated script, not the harness hook"
HOOK
  chmod +x "$PROJ/.githooks/Pre-commit"
  # case を区別しない FS では .gitignore の /.githooks/pre-commit が Pre-commit にも当たるので -f で足す
  ( cd "$PROJ" && git add -f --chmod=+x .githooks/Pre-commit ) >/dev/null 2>&1 ||
    { errors+=("setup: .githooks/Pre-commit の git add に失敗した"); return 1; }
}
expect_managed_case_collision() {
  run_doctor
  expect_code 1
  expect_out '^FAIL .*seed.*\.githooks/pre-commit.*既存の \.githooks/Pre-commit.*case 違いで衝突している'
  expect_out 'git mv \.githooks/Pre-commit \.githooks/pre-commit'
  # #13（seed）と同じ語彙・同じ直し方であること（利用者から見て 2 つの別物にしない。B4）
  expect_out 'case 違いで衝突している'
  apply_fix "git mv .githooks/Pre-commit .githooks/pre-commit"
  run_doctor
  expect_code 0
  expect_not_out '既存の \.githooks/Pre-commit と case 違いで衝突している'
  expect_out '^OK .*managed.*衝突は無い'
}
scenario "B12(hook): .githooks/pre-commit の case 衝突は FAIL（tech-debt #14。#13 と同じ検出・同じ直し方）" \
  setup_managed_case_collision expect_managed_case_collision

# B12(generated). no-silent-failures 最終レビュー指摘 S2: B12 の走査は ownership=seed|managed
# だけが対象で、generated（.claude/agents/*.md 等。apply_plan は managed と全く同じ
# case 非依存の `[ -f ]` 経路を通る）は対象外だった。大文字違いの無関係な既存ファイルを混入させて
# init すると、既存ファイルの内容がそのまま使われるのに、B8 の「.claude/agents/*.md は manifest
# どおりに揃っている」は存在確認しかしていないため恒久的に OK を返す（#14 と同型の偽の緑）。
# B12(managed) と同じ決定的な再現方法（fs_case_insensitive を差し替える）を使う。
setup_generated_case_collision() {
  setup_init || return 1
  {
    cat "$PROJ/.harness/scripts/seed-case.sh"
    echo
    echo 'fs_case_insensitive() { return 0; }  # test override: 常に case を区別しないことにする'
  } >"$PROJ/.harness/scripts/seed-case.sh.new" &&
    mv "$PROJ/.harness/scripts/seed-case.sh.new" "$PROJ/.harness/scripts/seed-case.sh" ||
    { errors+=("setup: seed-case.sh の上書きに失敗した"); return 1; }
  rm -f "$PROJ/.claude/agents/implementer.md"
  mkdir -p "$PROJ/.claude/agents"
  echo "unrelated content, not the harness role file" >"$PROJ/.claude/agents/Implementer.md"
  # case を区別しない FS では .gitignore の /.claude/agents/implementer.md が Implementer.md にも当たるので -f で足す
  ( cd "$PROJ" && git add -f .claude/agents/Implementer.md ) >/dev/null 2>&1 ||
    { errors+=("setup: .claude/agents/Implementer.md の git add に失敗した"); return 1; }
}
expect_generated_case_collision() {
  run_doctor
  # B8（Claude アダプタ）は存在確認しかしていないため OK のまま。B12 が WARN として拾う
  # （.githooks/pre-commit のような検査の門番そのものではないので FAIL ではなく WARN）。
  expect_code 0
  expect_out '^OK .*\.claude/agents/\*\.md は manifest どおりに揃っている'
  expect_out '^WARN .*generated.*\.claude/agents/implementer\.md.*既存の \.claude/agents/Implementer\.md.*case 違いで衝突している'
  expect_out 'git mv \.claude/agents/Implementer\.md \.claude/agents/implementer\.md'
  # #13（seed）/ #14（managed）と同じ語彙であること（利用者から見て別物にしない。B4）
  expect_out 'case 違いで衝突している'
  apply_fix "git mv .claude/agents/Implementer.md .claude/agents/implementer.md"
  run_doctor
  expect_code 0
  expect_not_out '既存の \.claude/agents/Implementer\.md と case 違いで衝突している'
  expect_out '^OK .*managed / generated.*衝突は無い'
}
scenario "B12(generated): .claude/agents/*.md の case 衝突は WARN（no-silent-failures S2。#13/#14 と同じ検出・同じ直し方）" \
  setup_generated_case_collision expect_generated_case_collision

# B7. AGENTS.md のマーカーの v= を manifest と食い違わせると WARN（harness update を案内）。
setup_agents_version_mismatch() {
  setup_init || return 1
  sed_i 's/<!-- harness:begin v=[^ ]* -->/<!-- harness:begin v=0.0.0-mismatch -->/' "$PROJ/AGENTS.md"
}
expect_agents_version_mismatch() {
  run_doctor
  expect_code 0
  expect_out '^WARN .*AGENTS\.md'
  expect_out 'harness update'
  apply_fix "bash .harness/bin/harness update"
  run_doctor
  expect_code 0
  expect_not_out '^WARN .*AGENTS\.md'
  expect_out '^OK .*AGENTS\.md'
}
scenario "B7: AGENTS.md マーカーの版が manifest と食い違えば WARN（update で直る）" setup_agents_version_mismatch expect_agents_version_mismatch

# B7. AGENTS.md からマーカーを消すと FAIL。
setup_agents_marker_missing() {
  setup_init || return 1
  grep -v 'harness:begin\|harness:end' "$PROJ/AGENTS.md" > "$PROJ/AGENTS.md.tmp" &&
    mv "$PROJ/AGENTS.md.tmp" "$PROJ/AGENTS.md"
}
expect_agents_marker_missing() {
  run_doctor
  expect_code 1
  expect_out '^FAIL .*AGENTS\.md'
  apply_fix "bash .harness/bin/harness update"
  run_doctor
  expect_code 0
  expect_not_out '^FAIL .*AGENTS\.md'
}
scenario "B7: AGENTS.md のマーカーが無ければ FAIL（update で直る）" setup_agents_marker_missing expect_agents_marker_missing

# B7. AGENTS.md のマーカーを 2 組にすると FAIL。
setup_agents_marker_duplicated() {
  setup_init || return 1
  {
    echo '<!-- harness:begin v=0.3.0 -->'
    echo '<!-- harness:end -->'
  } >> "$PROJ/AGENTS.md"
}
expect_agents_marker_duplicated() {
  run_doctor
  expect_code 1
  expect_out '^FAIL .*AGENTS\.md'
  # update は begin/end が複数あっても 1 対に畳む（決定 0002。実測済み）。
  apply_fix "bash .harness/bin/harness update"
  run_doctor
  expect_code 0
  expect_not_out '^FAIL .*AGENTS\.md'
}
scenario "B7: AGENTS.md のマーカーが 2 組あれば FAIL（update で直る）" setup_agents_marker_duplicated expect_agents_marker_duplicated

# B11. .gitignore から .harness/state/ .harness/backup/ .harness/conflicts/ を消すと WARN。
# 束ね: 上の B4/B5/B6 と同じ ensure_warn_bundle のキャッシュを読む。
setup_missing_gitignore_state() { ensure_warn_bundle && PROJ="$WARN_BUNDLE_DIR"; }
expect_missing_gitignore_state() {
  OUT="$WARN_BUNDLE_OUT_BEFORE"; CODE="$WARN_BUNDLE_CODE_BEFORE"
  expect_code 0
  expect_out '^WARN .*gitignore'
  expect_out '\.harness/state/'
  expect_out '\.harness/backup/'
  expect_out '\.harness/conflicts/'
  OUT="$WARN_BUNDLE_OUT_AFTER"; CODE="$WARN_BUNDLE_CODE_AFTER"
  expect_code 0
  expect_not_out '^WARN .*gitignore'
  expect_out '^OK .*gitignore'
}
scenario "B11: .gitignore に state|backup|conflicts/ が無ければ WARN（update で直る）" setup_missing_gitignore_state expect_missing_gitignore_state

# B8. CLAUDE.md から @AGENTS.md の import を消すと FAIL。
setup_claude_md_no_import() {
  setup_init || return 1
  grep -v '^@AGENTS\.md' "$PROJ/CLAUDE.md" > "$PROJ/CLAUDE.md.tmp" &&
    mv "$PROJ/CLAUDE.md.tmp" "$PROJ/CLAUDE.md"
}
expect_claude_md_no_import() {
  run_doctor
  expect_code 1
  expect_out '^FAIL .*CLAUDE\.md'
}
scenario "B8: CLAUDE.md に @AGENTS.md の import が無ければ FAIL" setup_claude_md_no_import expect_claude_md_no_import

# B8. .claude/skills/<name>/SKILL.md を書き換えて .agents/skills 側とずらすと WARN（harness update 案内付き）。
setup_claude_skill_drift() {
  setup_init || return 1
  echo "drift" >> "$PROJ/.claude/skills/harness/SKILL.md"
}
expect_claude_skill_drift() {
  run_doctor
  expect_code 0
  expect_out '^WARN .*\.claude/skills/harness'
  expect_out 'harness update'
}
scenario "B8: .claude/skills が .agents/skills とずれれば WARN" setup_claude_skill_drift expect_claude_skill_drift

# B8. .claude/skills が CRLF 化されていれば内容のずれとして WARN。
# git hash-object は .gitattributes の text eol=lf フィルタを通すため、CRLF 化しただけの
# ファイルを「一致」と誤診していた（生バイトは違うのにハッシュが同じになる）。
setup_claude_skill_crlf() {
  setup_init || return 1
  local f="$PROJ/.claude/skills/harness/SKILL.md"
  awk '{ printf "%s\r\n", $0 }' "$f" > "$f.tmp" && mv "$f.tmp" "$f"
}
expect_claude_skill_crlf() {
  run_doctor
  # 同じファイルは B5（CR の検出）でも FAIL する。ここで見るのは B8 の一致判定のほう。
  expect_code 1
  expect_out '^WARN .*\.claude/skills/harness'
  expect_not_out '^OK +\.claude/skills/\* は'
}
scenario "B8: CRLF 化した .claude/skills を内容のずれとして検出する" setup_claude_skill_crlf expect_claude_skill_crlf

# B8. git が使えない環境でも .claude/skills のずれを検出する（git 頼みの比較は両辺が空になって常に真だった）。
setup_claude_skill_drift_nogit() {
  setup_init || return 1
  echo "drift" >> "$PROJ/.claude/skills/harness/SKILL.md"
  mkdir -p "$WORK/nogit" &&
    printf '#!/usr/bin/env bash\nexit 127\n' > "$WORK/nogit/git" &&
    chmod +x "$WORK/nogit/git"
}
expect_claude_skill_drift_nogit() {
  run_doctor_with_broken_git
  expect_out '^WARN .*\.claude/skills/harness'
  expect_not_out '^OK +\.claude/skills/\* は'
  # ずれていないスキルまで巻き添えで WARN にしない
  expect_not_out '^WARN .*\.claude/skills/harness-maintain'
}
scenario "B8: git が使えなくても .claude/skills のずれを検出する" setup_claude_skill_drift_nogit expect_claude_skill_drift_nogit

# B8. .claude/agents/implementer.md を消すと FAIL。
# 束ね: 上の B4（managed ファイル欠落）/ 下の B9（role-reviewer 欠落）と同じ ensure_fail_bundle を読む。
setup_claude_agent_missing() { ensure_fail_bundle && PROJ="$FAIL_BUNDLE_DIR"; }
expect_claude_agent_missing() {
  OUT="$FAIL_BUNDLE_OUT_BEFORE"; CODE="$FAIL_BUNDLE_CODE_BEFORE"
  expect_code 1
  expect_out '^FAIL .*implementer\.md'
  # low 指摘: 欠落時に B8 自身も報告する（従来は B4 の汎用行任せで、B8 の項目が消えて見えた）。
  expect_out '^FAIL .*Claude アダプタの役割ファイルが足りない'
  OUT="$FAIL_BUNDLE_OUT_AFTER"; CODE="$FAIL_BUNDLE_CODE_AFTER"
  expect_code 0
  expect_not_out '^FAIL .*implementer\.md'
  expect_not_out 'Claude アダプタの役割ファイルが足りない'
  # T10 #12: 「FAIL が消えた」だけでなく、generated 所有ファイルの中身が実際に再生成されている
  # ところまで確認する（生成元コメントが無ければ、空ファイルや退避コピーで消えたのかもしれない）。
  if [ ! -f "$FAIL_BUNDLE_DIR/.claude/agents/implementer.md" ]; then
    errors+=(".claude/agents/implementer.md が harness update で復元されなかった")
  elif ! grep -q 'generated by agent-harness' "$FAIL_BUNDLE_DIR/.claude/agents/implementer.md"; then
    errors+=("復元された .claude/agents/implementer.md に生成元コメントが無い（中身が正しく再生成されていない）")
  fi
}
scenario "B8: .claude/agents/implementer.md が無ければ FAIL（B8 自身も報告し、update で中身ごと直る）" setup_claude_agent_missing expect_claude_agent_missing

# B8. manifest の agents に claude を含まないとき（--agents codex で init）は CLAUDE.md 系の診断をしない。
setup_init_codex_only() {
  PROJ="$WORK/p"; mkdir -p "$PROJ"
  (
    cd "$PROJ" &&
    git init -q . &&
    git -c user.email=t@t -c user.name=t commit -q --allow-empty -m init &&
    bash "$REPO/bin/harness" init --source "$REPO" --agents codex
  ) >/dev/null 2>&1 || { errors+=("setup: harness init --agents codex に失敗した"); return 1; }
}
expect_no_claude_adapter_check() {
  run_doctor
  expect_code 0
  expect_out '^harness doctor: OK=[0-9]+ WARN=[0-9]+ FAIL=0 INFO=[0-9]+$'
  expect_not_out 'CLAUDE\.md'
  expect_not_out '\.claude/skills'
  expect_not_out '\.claude/agents'
}
scenario "B8: agents に claude が無ければ Claude アダプタの診断をしない" setup_init_codex_only expect_no_claude_adapter_check

# B9. .agents/skills/role-reviewer を消すと FAIL。
# 束ね: 上の B4/B8 と同じ ensure_fail_bundle を読む。
setup_role_reviewer_missing() { ensure_fail_bundle && PROJ="$FAIL_BUNDLE_DIR"; }
expect_role_reviewer_missing() {
  OUT="$FAIL_BUNDLE_OUT_BEFORE"; CODE="$FAIL_BUNDLE_CODE_BEFORE"
  expect_code 1
  expect_out '^FAIL .*role-reviewer'
  OUT="$FAIL_BUNDLE_OUT_AFTER"; CODE="$FAIL_BUNDLE_CODE_AFTER"
  expect_code 0
  expect_not_out '^FAIL .*role-reviewer'
}
scenario "B9: .agents/skills/role-reviewer が無ければ FAIL（update で直る）" setup_role_reviewer_missing expect_role_reviewer_missing

# B10. source（ローカル）の VERSION を上げていると INFO で新版ありと出る。
setup_source_version_bump() {
  local src="$WORK/src"
  mkdir -p "$src" &&
    cp -r "$REPO/harness" "$src/harness" &&
    cp -r "$REPO/bin" "$src/bin" &&
    cp "$REPO/VERSION" "$src/VERSION" || { errors+=("setup: source コピーに失敗した"); return 1; }
  PROJ="$WORK/p"; mkdir -p "$PROJ"
  (
    cd "$PROJ" &&
    git init -q . &&
    git -c user.email=t@t -c user.name=t commit -q --allow-empty -m init &&
    bash "$src/bin/harness" init --source "$src"
  ) >/dev/null 2>&1 || { errors+=("setup: harness init に失敗した"); return 1; }
  echo "9.9.9" > "$src/VERSION"
}
expect_source_version_bump() {
  run_doctor
  expect_code 0
  expect_out '^INFO .*9\.9\.9'
  # INFO 行もヘッダ契約どおり「INFO  項目  →  直し方」の形（直し方が付く）。
  expect_out '^INFO .*→'
  # 回帰: 導入先に存在しない「bash bin/harness」を案内していないこと（この行が過去の実バグ）。
  expect_not_out 'bash bin/harness'
  expect_out 'bash \.harness/bin/harness update'
  apply_fix "bash .harness/bin/harness update"
  run_doctor
  expect_code 0
  expect_not_out '^INFO .*9\.9\.9'
  expect_out '^OK .*source の版は'
}
scenario "B10: source（ローカル）に新版があれば INFO（直し方どおりに update すると追従して消える）" setup_source_version_bump expect_source_version_bump

# low 指摘: $mf_source/VERSION は書式検証・長さ制限をせずに出力へ載せると、無関係な内容や
# 長文がそのまま診断ログに出る。版番号の形式でなければ WARN に倒し、内容は出力に丸ごと出さない。
setup_source_version_malformed() {
  local src="$WORK/src"
  mkdir -p "$src" &&
    cp -r "$REPO/harness" "$src/harness" &&
    cp -r "$REPO/bin" "$src/bin" &&
    cp "$REPO/VERSION" "$src/VERSION" || { errors+=("setup: source コピーに失敗した"); return 1; }
  PROJ="$WORK/p"; mkdir -p "$PROJ"
  (
    cd "$PROJ" &&
    git init -q . &&
    git -c user.email=t@t -c user.name=t commit -q --allow-empty -m init &&
    bash "$src/bin/harness" init --source "$src"
  ) >/dev/null 2>&1 || { errors+=("setup: harness init に失敗した"); return 1; }
  # 版番号らしくない・長い内容（誤って別ファイルの中身が VERSION に入った場合を模す）
  local i=0
  { while [ "$i" -lt 50 ]; do
      echo "this is not a version string, it is a long unrelated line of text"
      i=$((i + 1))
    done
  } > "$src/VERSION"
}
expect_source_version_malformed() {
  run_doctor
  expect_code 0
  expect_out '^WARN .*VERSION'
  expect_out '版番号の形式ではない'
  expect_not_out 'this is not a version string, it is a long unrelated line of text'
  # 出力のどの行も極端に長くならない（内容を丸ごと 1 行に潰して出していないか）
  local maxlen
  maxlen="$(printf '%s\n' "$OUT" | awk '{ print length }' | sort -rn | head -1)"
  [ "$maxlen" -le 500 ] || errors+=("doctor の出力に長さ ${maxlen} の行がある（VERSION の内容が検証なしで出力に載っている）")
  return 0
}
scenario "B10: source の VERSION が版番号の形式でなければ WARN（内容は出力に丸ごと出さない）" setup_source_version_malformed expect_source_version_malformed

# B10. source が URL のときはネットワークに触らない（manifest の source を到達不能な URL に差し替えて確認）。
setup_source_is_url() {
  setup_init || return 1
  rm -f "$PROJ/.harness/source.local"   # 機械ローカルの上書きを外し、manifest の URL だけが残る状態にする
  sed_i 's#"source": "[^"]*"#"source": "https://example.invalid/agent-harness.git"#' "$PROJ/.harness/manifest.json"
}
expect_source_is_url() {
  run_doctor
  expect_code 0
  expect_not_out 'Could not resolve|clone に失敗|fetch に失敗'
}
scenario "B10: source が URL ならネットワークに触らず完走する" setup_source_is_url expect_source_is_url

# B10. source が辿れないとき（manifest の共有値だけで、この PC に上書きが無い）は OK と言い切らず WARN。
# 直し方どおりに .harness/source.local を置くと WARN が消える。ネットワークには触らない。
setup_source_not_reachable() {
  setup_init || return 1
  rm -f "$PROJ/.harness/source.local"
}
expect_source_not_reachable() {
  run_doctor
  expect_code 0
  expect_out '^WARN .*source'
  expect_out 'source\.local'
  expect_not_out 'Could not resolve|clone に失敗|fetch に失敗'
  apply_fix "printf '%s\n' \"$REPO\" > .harness/source.local"
  run_doctor
  expect_code 0
  expect_not_out '^WARN .*source'
  expect_out '^OK .*source の版は'
  return 0
}
scenario "B10: source が辿れなければ WARN（.harness/source.local を置くと消える）" setup_source_not_reachable expect_source_not_reachable

# B10. manifest に機械依存の絶対パスが残っている（この形式より前に導入した）プロジェクトは WARN。
# harness update が manifest を共有値へ直し、そのパスを .harness/source.local へ移す。
setup_manifest_source_is_local_path() {
  setup_init || return 1
  rm -f "$PROJ/.harness/source.local"
  sed "s#^  \"source\": \"[^\"]*\",#  \"source\": \"$REPO\",#" \
    "$PROJ/.harness/manifest.json" > "$PROJ/.harness/manifest.tmp" &&
    mv "$PROJ/.harness/manifest.tmp" "$PROJ/.harness/manifest.json" ||
    { errors+=("setup: manifest の source 書き換えに失敗した"); return 1; }
}
expect_manifest_source_is_local_path() {
  run_doctor
  expect_code 0
  expect_out '^WARN .*manifest.*絶対パス'
  apply_fix "bash .harness/bin/harness update"
  run_doctor
  expect_code 0
  expect_not_out '^WARN .*manifest.*絶対パス'
  grep -qxF "$REPO" "$PROJ/.harness/source.local" 2>/dev/null ||
    errors+=("update が manifest のローカルパスを .harness/source.local へ移していない")
  return 0
}
scenario "B10: manifest の source が機械依存の絶対パスなら WARN（update で共有値へ移る）" setup_manifest_source_is_local_path expect_manifest_source_is_local_path

# 絶対に壊してはいけないこと: 上書きが無く manifest が URL でも、status / doctor はネットワークに触らない
# （CI や clone 直後がこの状態）。resolve_source の clone キャッシュが作られないことで確認する。
expect_no_network_without_override() {
  local home="$WORK/home"; mkdir -p "$home"
  OUT="$(cd "$PROJ" && HOME="$home" GIT_ALLOW_PROTOCOL=none bash .harness/bin/harness status 2>&1)"; CODE=$?
  expect_code 0
  expect_out 'source=(https?|git|ssh)://|source=git@'
  if [ -e "$home/.cache/agent-harness" ]; then
    errors+=("status が clone キャッシュ（~/.cache/agent-harness）を作った＝ネットワークに触っている")
  fi
  OUT="$(cd "$PROJ" && HOME="$home" GIT_ALLOW_PROTOCOL=none bash .harness/bin/harness doctor 2>&1)"; CODE=$?
  expect_code 0
  if [ -e "$home/.cache/agent-harness" ]; then
    errors+=("doctor が clone キャッシュ（~/.cache/agent-harness）を作った＝ネットワークに触っている")
  fi
  return 0
}
scenario "T09: 上書きが無く manifest が URL でも status / doctor はネットワークに触らない" setup_source_not_reachable expect_no_network_without_override

# 回帰: spec C1（直し方はそのまま実行できるコマンド）/ A1（導入先の CLI は .harness/bin/harness）。
# ソース（harness/scripts/doctor.sh。正本。導入コピーの .harness/scripts/doctor.sh ではない）に、
# 導入先に存在しない「bash bin/harness」（.harness/ を欠いた CLI パス）が二度と紛れ込まないことを
# 個別のシナリオに頼らず機械的に保証する。使い捨てプロジェクトは要らない。
setup_repo_source() { PROJ="$WORK"; }
expect_no_bare_bin_harness_path() {
  CODE=0
  local hits
  hits="$(grep -n 'bash bin/harness' "$REPO/harness/scripts/doctor.sh" 2>/dev/null || true)"
  OUT="$hits"
  if [ -n "$hits" ]; then
    errors+=("harness/scripts/doctor.sh に、導入先に存在しない「bash bin/harness」が残っている（.harness/bin/harness に統一する）: $hits")
  fi
}
scenario "回帰: doctor.sh の直し方に「bash bin/harness」(存在しないパス) が残っていない" setup_repo_source expect_no_bare_bin_harness_path

# B15（1.13.0）: 追跡中のファイルに残っている claude.ai のリンク。push の関門は push していないコミット
# しか見ないので、ルールより前にコミット・push したリンクは誰にも言われずに残っていた（導入先のプロジェクト）。
# このファイル自体にリンクの文字列を書かない（このリポジトリの doctor と push の関門で引っかかるので、組み立てる）。
LINK_HOST="claude.ai"
commit_all() { # <メッセージ>。フィクスチャの pre-commit（harness check）は回さない
  git -C "$PROJ" add -A && git -C "$PROJ" -c user.email=t@t -c user.name=t commit -q --no-verify -m "$1"
}
setup_tracked_claude_links() {
  setup_init || return 1
  mkdir -p "$PROJ/docs/notes" "$PROJ/src" || return 1
  { echo "# notes"
    echo "result: https://$LINK_HOST/code/artifact/AbC-123_x"
    echo "see https://$LINK_HOST/artifact/Zz9"
    echo "placeholder: $LINK_HOST/artifact/{id}"   # 置き場の書き方は拾わない
  } >"$PROJ/docs/notes/a.md"
  printf '// from https://%s/share/q1w2e3\nexport const x = 1\n' "$LINK_HOST" >"$PROJ/src/x.ts"
  commit_all "docs: add notes" || return 1
  # 追跡していないファイルは見ない（コミットされていないので履歴に残らない）
  printf 'https://%s/chat/untracked1\n' "$LINK_HOST" >"$PROJ/scratch.txt"
}
expect_tracked_claude_links() {
  run_doctor
  expect_code 0
  expect_out '^WARN .*claude\.ai のリンクが 3 行'
  expect_out 'docs/notes/a\.md:2'
  expect_out 'src/x\.ts:1'
  expect_not_out 'scratch\.txt'
  expect_out '^WARN .*claude\.ai のリンク.*→.*新しいコミット'
  expect_out '^WARN .*claude\.ai のリンク.*→.*書き換えない'
  # 直し方どおり: ファイルからリンクを外して新しいコミットにする
  sed_i '/artifact\/[A-Za-z0-9]/d' "$PROJ/docs/notes/a.md"
  sed_i '/share\//d' "$PROJ/src/x.ts"
  # scratch.txt（追跡していない）は入れない
  git -C "$PROJ" -c user.email=t@t -c user.name=t commit -q --no-verify -am "docs: remove links" ||
    errors+=("リンクを外すコミットに失敗した")
  run_doctor
  expect_code 0
  expect_not_out '^WARN .*claude\.ai のリンク'
  expect_out '^OK .*claude\.ai のリンク'
}
scenario "B15: 追跡中のファイルに claude.ai のリンクがあれば WARN（外して新しいコミットにすると消える）" \
  setup_tracked_claude_links expect_tracked_claude_links

setup_many_tracked_claude_links() {
  setup_init || return 1
  mkdir -p "$PROJ/docs/many" || return 1
  local i
  for i in 01 02 03 04 05 06 07 08 09 10 11 12; do
    printf 'https://%s/code/session_0%s\n' "$LINK_HOST" "$i" >"$PROJ/docs/many/f$i.md"
  done
  commit_all "docs: many" || return 1
}
expect_many_tracked_claude_links() {
  run_doctor
  expect_code 0
  expect_out '^WARN .*claude\.ai のリンクが 12 行（12 ファイル）'
  expect_out 'docs/many/f10\.md:1'
  expect_not_out 'docs/many/f11\.md'
  expect_out 'ほか 2 ファイル'
}
scenario "B15: リンクのあるファイルが 10 を超えたら 10 件だけ挙げ、残りの数を言う" \
  setup_many_tracked_claude_links expect_many_tracked_claude_links

# B15 の正規表現は push の関門（harness/adapters/claude/push-gate.sh）の CLAUDE_LINK_RE と同じでなければならない
# （片方だけ直すと、push は止めるが doctor は黙る、またはその逆になる）。配布物そのもの（push-gate.sh など。
# 1.0.0 より前に導入したプロジェクトでは追跡されている）が正規表現の定義でリンクと誤検知されないことも見る。
expect_claude_link_re_in_sync() {
  CODE=0
  local a b re hits
  a="$(grep -m1 "^CLAUDE_LINK_RE=" "$REPO/harness/scripts/doctor.sh")"
  b="$(grep -m1 "^CLAUDE_LINK_RE=" "$REPO/harness/adapters/claude/push-gate.sh")"
  OUT="doctor:    $a
push-gate: $b"
  [ -n "$a" ] || errors+=("harness/scripts/doctor.sh に CLAUDE_LINK_RE= の行が無い")
  [ "$a" = "$b" ] || errors+=("CLAUDE_LINK_RE が doctor.sh と push-gate.sh で違う（両方を揃える）")
  re="$(sed -n "s/^CLAUDE_LINK_RE='\(.*\)'\$/\1/p" "$REPO/harness/adapters/claude/push-gate.sh" | head -1)"
  [ -n "$re" ] || { errors+=("push-gate.sh から CLAUDE_LINK_RE を読み出せなかった"); return 0; }
  hits="$(cd "$REPO" && git grep --no-index -I -l -E "$re" -- harness bin 2>/dev/null || true)"
  [ -z "$hits" ] || errors+=("配布物が claude.ai のリンクとして検出される（導入先の doctor が WARN を出す）: $hits")
}
scenario "B15: doctor と push の関門の CLAUDE_LINK_RE が同じで、配布物自体はリンクと検出されない" \
  setup_repo_source expect_claude_link_re_in_sync

# 回帰（最終レビュー medium 指摘）: manifest 由来のパス（空白・シェルメタ文字を含みうる外部入力）が、
# 直し方（→ の右側。コピペ実行を想定する箇所）にクオートなしでそのまま埋め込まれると、コピペ実行で
# 壊れる／危険になる（過去の実例: CRLF の直し方にあった `git checkout -- $f_path`）。T14 で CRLF の
# 直し方が固定文字列の `bash .harness/bin/harness update` に変わり実害は無くなっているが、退行を
# 機械的に検知できるよう、manifest の path に注入した文字列が直し方に生で出ないことを表明する。
setup_manifest_path_injection() {
  setup_init || return 1
  local inj='docs/my file *.md; touch CANARY-injected'
  sed "s#\"path\":\"\.harness/scripts/gc\.sh\"#\"path\":\"$inj\"#" "$PROJ/.harness/manifest.json" \
    > "$PROJ/.harness/manifest.json.tmp" &&
    mv "$PROJ/.harness/manifest.json.tmp" "$PROJ/.harness/manifest.json"
}
expect_manifest_path_injection() {
  run_doctor
  expect_code 1
  # ラベル側（→ の左）に生で出るのは許容する（実際そこに出る。診断対象を特定するため）。
  # 直し方（→ の右）にさえ出なければコピペ実行で壊れないので、右側だけを取り出して見る。
  local after_arrow
  after_arrow="$(printf '%s\n' "$OUT" | grep -F '→' | sed -E 's/.*→//')"
  if printf '%s' "$after_arrow" | grep -qF 'CANARY'; then
    errors+=("manifest 由来のパスが直し方（→ の右側）にクオートなしで埋め込まれている")
  fi
  [ -f "$PROJ/CANARY-injected" ] && errors+=("doctor が manifest 由来の文字列をコマンドとして実行してしまった")
  return 0
}
scenario "認可回帰: manifest 由来のパスは直し方にクオートなしで埋め込まれない" setup_manifest_path_injection expect_manifest_path_injection

# P1. push の前の --full の設定を INFO で見せる（2.8.0。判定には数えない）。
expect_push_full_check_info() {
  run_doctor
  expect_code 0
  expect_out '^INFO  push の前の harness check --full: 求めない（既定'
  printf '%s\n' 'PUSH_FULL_CHECK=always' >>"$PROJ/.harness/checks.sh"
  run_doctor
  expect_out '^INFO  push の前の harness check --full: 求める（.harness/checks.sh の PUSH_FULL_CHECK=always）'
  printf '%s\n' 'PUSH_FULL_CHECK=base' >>"$PROJ/.harness/checks.sh"
  run_doctor
  expect_out '^INFO  push の前の harness check --full: 基点のブランチへの push だけ求める'
  git -C "$PROJ" config harness.pushRequiresCheck false
  run_doctor
  expect_out '^INFO  push の前の harness check --full: 求めない（git config harness.pushRequiresCheck false'
}
scenario "P1: push の前の --full の設定（既定 / checks.sh / git config）を INFO で見せる" setup_init expect_push_full_check_info

# P2. related だけで全体を回す検査が無ければ WARN（2.8.1）。
expect_related_without_full() {
  local c="$PROJ/.harness/checks.sh" base
  base="$(cat "$c")"
  printf '%s\n%s\n' "$base" 'check on "src/" related "npx vitest related --run" "unit" "npx vitest run"' >"$c"
  run_doctor
  expect_out '^WARN  related で関係するテストだけを選ぶ検査があるが'
  expect_out 'RELATED_FULL_CHECK=none'
  printf '%s\n%s\n%s\n' "$base" 'check on "src/" related "npx vitest related --run" "unit" "npx vitest run"' 'check on "package.json" "unit (full)" "npx vitest run"' >"$c"
  run_doctor
  expect_not_out 'related で関係するテストだけを選ぶ'
  printf '%s\n%s\n%s\n' 'RELATED_FULL_CHECK=none' "$base" 'check on "src/" related "npx vitest related --run" "unit" "npx vitest run"' >"$c"
  run_doctor
  expect_not_out 'related で関係するテストだけを選ぶ'
  # 表示名・コマンドの中の related / on は見ない
  printf '%s\n%s\n' "$base" 'check "related on stuff" "echo on related x"' >"$c"
  run_doctor
  expect_not_out 'related で関係するテストだけを選ぶ'
}
scenario "P2: related の検査だけで、全体を回す on だけの検査が無ければ WARN（足すか RELATED_FULL_CHECK=none で消える）" setup_init expect_related_without_full

# B6p. 公開リポジトリへの push の関門（決定 0028）。無い・実行ビットが無い・自前のフックが関門を呼ばない・コミットしていない
expect_prepush_states() {
  local h="$PROJ/.githooks/pre-push" orig
  orig="$(cat "$h")"
  run_doctor; expect_out '^OK .*push の関門'
  git -C "$PROJ" rm -q --cached .githooks/pre-push
  run_doctor; expect_out '^WARN .*push の関門: \.githooks/pre-push がコミットされていない'
  printf '#!/bin/sh\necho own\n' >"$h"
  run_doctor; expect_out '^WARN .*push の関門: .*自前のフック'
  # 直し方どおり関門を先に呼ぶ形なら、自前の処理が残っていてもよい
  printf '#!/usr/bin/env bash\nrefs="$(cat)"\nprintf "%%s\\n" "$refs" | bash "$(git rev-parse --show-toplevel)/.harness/scripts/pre-push.sh" "$@" || exit 1\necho own\n' >"$h"
  git -C "$PROJ" add --chmod=+x .githooks/pre-push
  run_doctor; expect_out '^OK .*push の関門'
  git -C "$PROJ" update-index --chmod=-x .githooks/pre-push
  run_doctor; expect_code 1; expect_out '^FAIL .*push の関門: .*実行ビットが無い'
  rm -f "$h"
  run_doctor; expect_out '^WARN .*push の関門: \.githooks/pre-push が無い'
  printf '%s\n' "$orig" >"$h"
}
scenario "B6p: push の関門が動かない状態（未コミット・自前のフック・実行ビット無し・欠落）を言う" setup_init expect_prepush_states

# ================================================================ 集計
rm -rf "$SHARED" 2>/dev/null
echo
echo "tests/doctor.sh: pass=$passed fail=$failed${DOCTOR_SHARD:+（分割 ${DOCTOR_SHARD}。全 ${SCENARIO_NO} 件のうち）}"
if [ -n "${DOCTOR_SHARD:-}" ] && [ -z "$FILTER" ] && [ $((passed + failed)) -eq 0 ]; then
  echo "  分割 ${DOCTOR_SHARD} に当たるシナリオが無かった（n がシナリオ数より大きい）。.harness/checks.sh の分割数を減らす。"
  exit 1
fi
if [ -n "$FILTER" ] && [ $((passed + failed)) -eq 0 ]; then
  echo "  フィルタ「${FILTER}」に一致するシナリオが無かった。"
  exit 1
fi
if [ "$failed" -gt 0 ]; then
  printf '  失敗: %s\n' "${failed_names[@]}"
  echo "  doctor の出力（上の「直近の出力」）と harness/scripts/doctor.sh を突き合わせて直す。"
  echo "  導入コピー（.harness/scripts/doctor.sh）ではなく harness/scripts/doctor.sh を直し、bash bin/harness update で同期する。"
  exit 1
fi
