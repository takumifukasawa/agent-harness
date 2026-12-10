# 0020: タスクの範囲は、harness task start が作業ツリーに書く gitignore のファイルで渡す

- 日付: 2026-12-10
- 状態: 採用
- 関係: GitHub issue #17、[spec task-test-scope](../spec/task-test-scope.md)、task-orchestrate §1.6 / §2.1 / §2.3

## 背景
タスクの検査（`harness check --since`）に、そのタスクが意図した範囲（`stages.json` の `test_scope`）を渡したい。ところが `stages.json` は gitignore なので、実装役を走らせる worktree には無い。

## 採用案
- `harness task start <id> [--worktree <dir>]` が、タスクを走らせる作業ツリーに `.harness/state/task-scope.json`（gitignore）を書く。中身は `test_scope` に `task` を足したもの。
- 範囲が広がったら実装役がこのファイルを直し、report に理由を書く。`harness task done` がそのタスクのファイルを消す。統括は消す前に宣言と実際の差分を突き合わせ、最終の範囲をマージのコミットに 1 行で残す。
- `harness check --since` は、検査に `HARNESS_TASK_SCOPE=<パス>` を渡し、範囲の外の変更を WARN で言う。選び方はプロジェクトの hook のまま（harness は和を取る材料を渡すだけ）。
- 書く場所を各プロジェクトの worktree スクリプトに任せず、harness の `task start` に置く。統括はもともと実装役を起こす前に `task start` を叩くので、手順が増えない。

## 落選案
- コミットの trailer（`Test-Scope: ...`）で渡す: ある導入先の独立レビューで穴が 4 つ見つかった。競合の解消で他のタスクの trailer が混ざる、最初のコミットの前に回す検査では読めない、範囲を狭める・直すきれいな方法が無い、trailer を書き忘れる。
- 各プロジェクトの worktree スクリプトに書かせる: 導入先ごとに同じものを書くことになり、`task start` を叩く統括の手順と二重になる。
- `stages.json` を worktree に写す: 他のタスクの状態まで写り、実装役が統括の状態を読み書きできる形になる。

## 影響・やり直す条件
- worktree を作るのが外部のツールで、統括が `task start` より後に worktree を作る運用だと、`--worktree` に渡す先がまだ無い。その運用が出たら、worktree を作る側から `task start` を呼ぶ手順を足す。
- 範囲の外を FAIL にしたい導入先が出たら、設定を足す（今は WARN だけ）。
