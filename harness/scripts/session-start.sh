#!/usr/bin/env bash
# harness session-start — セッション開始時に現在地の見出しだけを出す（補助。無くても運用は成立する）。
# Claude Code では SessionStart hook から呼ぶ（adapters/claude/settings.fragment.json）。
# 出力は短く保つ。全文は session-catchup スキルが必要な分だけ読む。
set -u
ROOT="$(git rev-parse --show-toplevel 2>/dev/null || pwd)"
HANDOFF="$ROOT/docs/handoff.md"

if [ -f "$HANDOFF" ]; then
  # 最終更新の行は日付まで。後ろの要約は catchup が読む。
  updated="$(grep -m1 -E '^最終更新:' "$HANDOFF" | sed -E 's/^(最終更新: *[0-9-]*).*/\1/' || true)"
  echo "[harness] docs/handoff.md ${updated:-（最終更新の行が無い）}"
  # NEXT は、字下げの無い項目（`1.` / `-` / `*`）を先頭 5 件、見出しだけ出す。この出力は SessionStart の
  # たびに（/clear・compact・resume でも）model の文脈に入るので、1 項目が長い段落でも短く保つ。
  # 見出しは最初の `**…**`。無ければ最初の「。」まで。無ければ行全体。
  # 字数では切らない（macOS の awk は byte で数えるので、マルチバイト文字の途中で切れて UTF-8 が壊れる）。
  awk -v max=5 '
    /^## NEXT/ { f = 1; next }
    /^## /     { f = 0 }
    f && /^([0-9]+\.|[-*])[ \t]/ {
      n++
      if (n > max) next
      line = $0
      sp = index(line, " "); if (sp == 0) sp = index(line, "\t")
      mark = substr(line, 1, sp); body = substr(line, sp + 1)
      b = index(body, "**")
      if (b > 0) {
        rest = substr(body, b + 2); e = index(rest, "**")
        if (e > 1) { print mark substr(rest, 1, e - 1); next }
      }
      p = index(body, "。")
      if (p > 0) body = substr(body, 1, p + length("。") - 1)
      print mark body
    }
    END { if (n > max) print "ほか " (n - max) " 件" }
  ' "$HANDOFF" | sed 's/^/[harness]   /'
  # 大きいときだけ 1 行足す（決定 0042）。字数は UTF-8 の継続バイトを除いて数える。
  # 縮めさせるのは既定ブランチの上だけ。作業ブランチごとに縮めると、同じファイルで競合する。
  doc_chars() { [ -f "$1" ] && LC_ALL=C tr -d '\200-\277' <"$1" | wc -c | tr -d ' ' || echo 0; }
  big=""
  chars="$(doc_chars "$HANDOFF")"; [ "$chars" -gt 8000 ] && big="docs/handoff.md（${chars} 字）"
  chars="$(doc_chars "$ROOT/docs/learnings.md")"; [ "$chars" -gt 20000 ] && big="${big:+$big と }docs/learnings.md（${chars} 字）"
  if [ -n "$big" ]; then
    branch="$(git -C "$ROOT" symbolic-ref --quiet --short HEAD 2>/dev/null || true)"
    base="$(git -C "$ROOT" symbolic-ref --quiet --short refs/remotes/origin/HEAD 2>/dev/null || true)"; base="${base#origin/}"
    case "$branch" in
      "${base:-main}"|"${base:-master}")
        echo "[harness] ${big} が大きい。全体を読まない。変更を頼まれた session なら、頼まれた作業を commit した後に、聞かずに docs-compact スキルの「自動で縮めるとき」の手順で縮める。" ;;
      *) echo "[harness] ${big} が大きい。全体を読まない。縮めるのは既定ブランチの session に任せる。" ;;
    esac
  fi
else
  echo "[harness] docs/handoff.md が無い。session-catchup の前に docs/README.md を確認。"
fi

# lockfile 方式（決定 0013）: 他の人が版を上げた manifest を pull すると、manifest の source_commit と
# この作業ツリーに入っている版（.harness/installed）がずれる。配布物はコミットしないので、install で揃える。
pin="$(sed -n 's/^  "source_commit": *"\(.*\)",\{0,1\}$/\1/p' "$ROOT/.harness/manifest.json" 2>/dev/null | head -1)"
here="$(tr -d '\r\n' 2>/dev/null <"$ROOT/.harness/installed" || true)"
if [ -n "$pin" ] && [ "$here" != "$pin" ]; then
  echo "[harness] 入っている版（${here:-不明}）が manifest の固定（${pin}）と違う。harness install で揃える。"
fi

if [ -d "$ROOT/.harness/state" ] && ls "$ROOT/.harness/state"/*.json >/dev/null 2>&1; then
  echo "[harness] .harness/state/ に進行中の状態あり。progress.json を読む。"
fi
echo "[harness] 現状を聞かれたら: session-catchup / 残すことがあるとき: session-handoff"
