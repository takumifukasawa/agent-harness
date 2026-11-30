#!/usr/bin/env bash
# Install on the initial checkout of a linked worktree when a local source is available.
[ "${3:-}" = 1 ] || exit 0
case "${1:-}" in
  ''|*[!0]*) exit 0 ;;
esac
root="$(git rev-parse --show-toplevel)" || exit 0
[ -f "$root/.harness/manifest.json" ] || exit 0
IFS= read -r first < <(git worktree list --porcelain)
case "$first" in
  'worktree '*) main="${first#worktree }" ;;
  *) exit 0 ;;
esac
[ "$main" != "$root" ] && [ -f "$main/.harness/bin/harness" ] || exit 0
source="${HARNESS_SOURCE:-}"
if [ -z "$source" ] && [ -f "$main/.harness/source.local" ]; then
  source="$(awk 'NF && $1 !~ /^#/ { sub(/\r$/, ""); print; exit }' "$main/.harness/source.local")"
fi
# A fresh clone or an unavailable local source is handled by the explicit install procedure.
case "$source" in
  /*|[A-Za-z]:/*) [ -d "$source" ] || exit 0 ;;
  *) exit 0 ;;
esac
if ! (
  cd "$root" || exit 1
  # Git sets GIT_DIR when creating a worktree. The installer also opens the source repo.
  for name in $(git rev-parse --local-env-vars); do unset "$name"; done
  HARNESS_SOURCE="$source" bash "$main/.harness/bin/harness" install
); then
  printf '%s\n' 'agent-harness: 自動セットアップに失敗しました。コミットする前に固定版を install してください。' >&2
fi
