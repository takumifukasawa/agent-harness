#!/usr/bin/env bash
# tests/autoupdate.sh — harness autoupdate のシナリオテスト（このリポジトリ専用。ペイロードではない）
#
# 使い方:  bash tests/autoupdate.sh
# 終了コード: 全シナリオ pass で 0、1 つでも落ちれば 1。
#
# 表明すること（2.7.0。決定 0021、docs/plans/active/auto-update.md）:
#   A1: 新版が無ければ何も言わない・何も変えない
#   A2: check --notify は新版を初めて見つけたときだけ 1 行言う
#   A3: 作業ツリーに commit していない変更があれば上げず、そう言う
#   A4: clean なら session-start が上げる。manifest・installed・配布物が新版になり、reloadSkills と
#       変わったファイル・「プロジェクト側で必要な作業」を agent に渡す
#   A5: source がこの PC の clone でも、その作業ツリーの未 commit は配らない（origin の push 済みの版を取る）
#   A6: 止める設定（.harness/autoupdate.off / HARNESS_AUTOUPDATE=0）と linked worktree では何もしない
#   A7: 確認は間引く（間隔の内なら fetch しない）
#   A9: 上げた変更が commit されずに残っていれば、新版が無くても次の session でもう一度伝える。commit すれば黙る
#   A8: 別の update が走っている（lock）なら上げない
#   A10: 更新が途中で止められたら（hook の時間切れなど）、次の session が同じ版への更新を続けて終える
#   A11: 止まった後に手で別の版へ上げていれば、続けない（下げない）
set -u

REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
WORK="$(mktemp -d)" || { echo "tests/autoupdate.sh: mktemp -d に失敗した"; exit 2; }
trap 'rm -rf "$WORK"' EXIT INT TERM
export HOME="$WORK/home"; mkdir -p "$HOME"
unset HARNESS_SOURCE HARNESS_AUTOUPDATE HARNESS_AUTOUPDATE_INTERVAL

passed=0; failed=0
failed_names=()
errors=()
OUT=""

g() { git -c user.email=t@t -c user.name=t "$@"; }
ok_or_fail() { # <名前>
  if [ "${#errors[@]}" -eq 0 ]; then passed=$((passed + 1)); echo "PASS  $1"
  else
    failed=$((failed + 1)); failed_names+=("$1"); echo "FAIL  $1"
    printf '      %s\n' "${errors[@]}"
    printf '%s\n' "$OUT" | tail -15 | sed 's/^/      | /'
  fi
  errors=()
}

# source: 作業ツリーの harness/ を v1 として commit し、bare に push する（push 済みの版の置き場）
SRC="$WORK/src"; BARE="$WORK/src.git"
mkdir -p "$SRC" && cp -R "$REPO/harness" "$REPO/bin" "$REPO/VERSION" "$REPO/CHANGELOG.md" "$SRC/" &&
  g -C "$SRC" init -q -b main . && g -C "$SRC" add -A && g -C "$SRC" commit -q -m v1 &&
  git clone -q --bare "$SRC" "$BARE" && g -C "$SRC" remote add origin "$BARE" && g -C "$SRC" fetch -q origin &&
  g -C "$SRC" branch -q -u origin/main main ||
  { echo "tests/autoupdate.sh: source の準備に失敗した"; exit 2; }
V1="$(git -C "$SRC" rev-parse HEAD)"
URL="file://$BARE"

# v2 を作って push する: VERSION・CHANGELOG の節（プロジェクト側で必要な作業つき）・スキルの 1 行
push_version() { # <version> <marker>
  printf '%s\n' "$1" >"$SRC/VERSION"
  { sed -n '1,4p' "$REPO/CHANGELOG.md"
    printf '## [%s] - 2099-01-01\n\n- 変更: %s\n- **プロジェクト側で必要な作業**:\n  1. 作業 %s をする。\n\n' "$1" "$2" "$2"
    sed -n '5,$p' "$SRC/CHANGELOG.md"; } >"$WORK/cl" && mv "$WORK/cl" "$SRC/CHANGELOG.md"
  printf '\n<!-- %s -->\n' "$2" >>"$SRC/harness/skills/harness/SKILL.md"
  g -C "$SRC" commit -q -am "v$1" && g -C "$SRC" push -q origin main
}

new_project() { # <dir> <source>  init して全部 commit する（clean な状態）
  mkdir -p "$1" && g -C "$1" init -q -b main . && g -C "$1" commit -q --allow-empty -m init &&
    (cd "$1" && bash "$SRC/bin/harness" init --source "$2") >"$WORK/init.out" 2>&1 &&
    g -C "$1" add -A && g -C "$1" commit -q --no-verify -m harness ||
    { echo "tests/autoupdate.sh: init に失敗した"; cat "$WORK/init.out"; exit 2; }
}
au() { # <dir> <args…>
  local d="$1"; shift
  OUT="$(cd "$d" && bash .harness/bin/harness autoupdate "$@" 2>&1)"
}
pin_of() { sed -n 's/^  "source_commit": *"\(.*\)",\{0,1\}$/\1/p' "$1/.harness/manifest.json" | head -1; }

P="$WORK/p"; new_project "$P" "$URL"

# A1
au "$P" session-start --force
[ -z "$OUT" ] || errors+=("新版が無いのに何か出した")
[ "$(pin_of "$P")" = "$V1" ] || errors+=("manifest の固定が変わった")
[ -z "$(git -C "$P" status --porcelain)" ] || errors+=("作業ツリーが変わった")
ok_or_fail "A1: 新版が無ければ何も言わない・何も変えない"

push_version 9.9.0 marker-v990
V2="$(git -C "$SRC" rev-parse HEAD)"

# A2
au "$P" check --notify --force
printf '%s' "$OUT" | grep -q '新版 9.9.0' || errors+=("新版を言わなかった")
printf '%s' "$OUT" | grep -q '次の session の開始時' || errors+=("いつ上がるかを言わなかった")
au "$P" check --notify --force
[ -z "$OUT" ] || errors+=("同じ新版を 2 回言った")
[ "$(pin_of "$P")" = "$V1" ] || errors+=("check が版を上げた（上げるのは session の開始時だけ）")
ok_or_fail "A2: check --notify は新版を初めて見つけたときだけ 1 行言い、上げない"

# A3
printf 'x\n' >>"$P/docs/README.md"
au "$P" session-start --force
printf '%s' "$OUT" | grep -q 'commit していない変更がある' || errors+=("dirty なのに理由を言わなかった")
[ "$(pin_of "$P")" = "$V1" ] || errors+=("dirty なのに上げた")
g -C "$P" checkout -q -- docs/README.md
ok_or_fail "A3: commit していない変更があれば上げず、そう言う"

# A4
T0=$(date +%s); au "$P" session-start --force; T1=$(date +%s)
[ -n "${SHOW:-}" ] && { echo "A4 took $((T1-T0))s"; printf '%s\n' "$OUT"; }
printf '%s' "$OUT" | grep -q '9.9.0 へ自動で上げた' || errors+=("上げたと言わなかった")
printf '%s' "$OUT" | grep -q '"reloadSkills": true' || errors+=("reloadSkills が無い")
printf '%s' "$OUT" | grep -q '.harness/manifest.json' || errors+=("変わったファイルに manifest が無い")
printf '%s' "$OUT" | grep -q '1 つの commit にする' || errors+=("単独の commit にするよう言わなかった")
printf '%s' "$OUT" | grep -q '作業 marker-v990 をする' || errors+=("プロジェクト側で必要な作業を渡さなかった")
printf '%s' "$OUT" | python3 -c 'import json,sys; json.load(sys.stdin)' 2>/dev/null || errors+=("出力が JSON として読めない")
[ "$(pin_of "$P")" = "$V2" ] || errors+=("manifest の固定が $V2 ではない: $(pin_of "$P")")
[ "$(cat "$P/.harness/installed" 2>/dev/null)" = "$V2" ] || errors+=(".harness/installed が $V2 ではない")
grep -q 'marker-v990' "$P/.agents/skills/harness/SKILL.md" || errors+=("配布物が新版になっていない")
ok_or_fail "A4: clean なら session-start が上げ、reloadSkills・変わったファイル・必要な作業を渡す"

# A9（A4 で上げた変更が残っている状態を使う。--force を付けず、確認を間引く間隔の内でも言うことを見る）
printf 'x\n' >>"$P/docs/README.md"
au "$P" session-start
printf '%s' "$OUT" | grep -q 'commit されずに残っている' || errors+=("残っていることを言わなかった")
printf '%s' "$OUT" | grep -q '9.9.0 へ上げた' || errors+=("どの版の更新かを言わなかった")
printf '%s' "$OUT" | grep -q '.harness/manifest.json' || errors+=("残っているファイルを言わなかった")
printf '%s' "$OUT" | python3 -c 'import json,sys; json.load(sys.stdin)' 2>/dev/null || errors+=("出力が JSON として読めない")
g -C "$P" checkout -q -- docs/README.md
g -C "$P" add -A && g -C "$P" commit -q --no-verify -m "chore: harness 9.9.0"
au "$P" session-start --force
[ -z "$OUT" ] || errors+=("commit した後も何か出した")
ok_or_fail "A9: 上げた変更が残っていれば次の session でもう一度伝え、commit すれば黙る"

# A5: source がこの PC の clone（origin は bare）。作業ツリーに未 commit の変更を置く
Q="$WORK/q"; new_project "$Q" "$SRC"
printf '%s\n' "$SRC" >"$Q/.harness/source.local"
push_version 9.9.1 marker-v991
V3="$(git -C "$SRC" rev-parse HEAD)"
printf '\n<!-- UNCOMMITTED-IN-SOURCE -->\n' >>"$SRC/harness/skills/harness/SKILL.md"
au "$Q" session-start --force
grep -q 'UNCOMMITTED-IN-SOURCE' "$Q/.agents/skills/harness/SKILL.md" && errors+=("source の作業ツリーの未 commit を配った")
grep -q 'marker-v991' "$Q/.agents/skills/harness/SKILL.md" || errors+=("push 済みの新版を配っていない")
[ "$(pin_of "$Q")" = "$V3" ] || errors+=("manifest の固定が push 済みの $V3 ではない: $(pin_of "$Q")")
g -C "$SRC" checkout -q -- harness/skills/harness/SKILL.md
ok_or_fail "A5: source がこの PC の clone でも、作業ツリーの未 commit は配らず push 済みの版を取る"

push_version 9.9.2 marker-v992

# A6
touch "$P/.harness/autoupdate.off"
au "$P" session-start --force
[ -z "$OUT" ] || errors+=("autoupdate.off があるのに何か出した")
[ "$(pin_of "$P")" = "$V2" ] || errors+=("autoupdate.off があるのに上げた")
rm -f "$P/.harness/autoupdate.off"
OUT="$(cd "$P" && HARNESS_AUTOUPDATE=0 bash .harness/bin/harness autoupdate session-start --force 2>&1)"
[ "$(pin_of "$P")" = "$V2" ] || errors+=("HARNESS_AUTOUPDATE=0 なのに上げた")
g -C "$P" worktree add -q "$WORK/p-wt" -b wt >/dev/null 2>&1
mkdir -p "$WORK/p-wt/.harness/bin" && cp "$P/.harness/bin/harness" "$WORK/p-wt/.harness/bin/harness"
au "$WORK/p-wt" session-start --force
[ -z "$OUT" ] || errors+=("linked worktree で何か出した: $OUT")
[ "$(pin_of "$WORK/p-wt")" = "$V2" ] || errors+=("linked worktree で上げた")
ok_or_fail "A6: 止める設定と linked worktree では何もしない"

# A7: 間隔の内なら fetch しない（さっきの check の結果のまま）
au "$P" check --force            # 9.9.2 を見て checked_at を今にする
push_version 9.9.3 marker-v993
au "$P" check
# 版の前後まで固定の文字列で見る（正規表現の 9.9.3 は、出力の中のコミットのハッシュに偶然合うことがある）
printf '%s' "$OUT" | grep -qF '新版 9.9.3（' && errors+=("間隔の内なのに fetch した")
OUT="$(cd "$P" && HARNESS_AUTOUPDATE_INTERVAL=0 bash .harness/bin/harness autoupdate check 2>&1)"
printf '%s' "$OUT" | grep -qF '新版 9.9.3（' || errors+=("間隔を過ぎたのに fetch しなかった: $OUT")
ok_or_fail "A7: 確認は間引く"

# A8
mkdir -p "$P/.harness/state/autoupdate/lock"
au "$P" session-start --force
[ "$(pin_of "$P")" = "$V2" ] || errors+=("lock があるのに上げた")
rmdir "$P/.harness/state/autoupdate/lock"
ok_or_fail "A8: 別の update が走っていれば上げない"

# A10: 配り終えて manifest を書く直前で、autoupdate ごと kill する版を作る
K="$WORK/k"; new_project "$K" "$URL"; old_pin="$(pin_of "$K")"
python3 - "$SRC/bin/harness" <<'PY'
import sys
p = sys.argv[1]; s = open(p, encoding='utf-8').read(); k = '  apply_plan "$agents" update\n'
assert s.count(k) == 1
s = s.replace(k, k + '  [ -n "${T_KILL:-}" ] && { kill -9 "$(cut -f4 "$ROOT/.harness/state/autoupdate/updating")"; kill -9 $$; }\n')
open(p, 'w', encoding='utf-8').write(s)
PY
push_version 9.9.4 marker-v994; V4="$(git -C "$SRC" rev-parse HEAD)"
(cd "$K" && T_KILL=1 bash .harness/bin/harness autoupdate session-start --force) >/dev/null 2>&1; sleep 1
[ "$(pin_of "$K")" = "$old_pin" ] || errors+=("準備: manifest を書く前に止まっていない")
[ -n "$(git -C "$K" status --porcelain)" ] || errors+=("準備: 途中までの変更が残っていない")
cp -R "$K" "$WORK/k2"; cp -R "$K" "$WORK/k3"
push_version 9.9.5 marker-v995; V5="$(git -C "$SRC" rev-parse HEAD)"
au "$K" session-start
[ "$(pin_of "$K")" = "$V4" ] || errors+=("止まった更新を終えていない: $(pin_of "$K")")
[ "$(cat "$K/.harness/installed" 2>/dev/null)" = "$V4" ] || errors+=(".harness/installed が $V4 ではない")
printf '%s' "$OUT" | grep -q '途中で止まっていた' || errors+=("続きだと言わなかった")
[ -z "$(ls -A "$K/.harness/conflicts" 2>/dev/null)" ] || errors+=("途中まで配ったファイルを衝突と扱った")
[ ! -e "$K/.harness/state/autoupdate/updating" ] && [ ! -e "$K/.harness/state/autoupdate/lock" ] || errors+=("印か lock が残った")
echo mine >>"$WORK/k2/docs/README.md"; au "$WORK/k2" session-start
[ "$(pin_of "$WORK/k2")" = "$old_pin" ] || errors+=("ほかの変更が混ざっているのに続けた")
printf '%s' "$OUT" | grep -q 'commit していない変更' || errors+=("続けない理由を言わなかった")
ok_or_fail "A10: 途中で止められた更新は、次の session が同じ版まで終える"

(cd "$WORK/k3" && bash "$SRC/bin/harness" update) >/dev/null 2>&1
[ "$(pin_of "$WORK/k3")" = "$V5" ] || errors+=("準備: 手で $V5 に上がっていない")
au "$WORK/k3" session-start
[ "$(pin_of "$WORK/k3")" = "$V5" ] || errors+=("手で上げた版を下げた: $(pin_of "$WORK/k3")")
ok_or_fail "A11: 止まった後に手で別の版へ上げていれば、続けない"

echo
echo "tests/autoupdate.sh: pass=$passed fail=$failed"
[ "$failed" = 0 ] || { printf '  failed: %s\n' "${failed_names[@]}"; exit 1; }
