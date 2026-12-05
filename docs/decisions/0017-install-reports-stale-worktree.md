# 0017: linked worktree の install が、古い分岐点と残った差分を言う

- 日付: 2026-12-05
- 状態: 採用（2.4.0）

## 背景

`task-orchestrate` §2.1c は、実装役を worktree で並列に回すとき、実装役に次の 3 つを手でやらせていた: (1) `install` を回す (2) `git status --porcelain` が空か見る (3) 統括のブランチに追いついているか `git merge-base --is-ancestor` で見る。(2)(3) は判断の要らない確認なのに、スキルの文章でしか守らせていなかった。

実際に、払い出された worktree が古い分岐点にあった件を **2 回**踏んでいる（14 コミット遅れ・25 コミット遅れ。`docs/learnings.md` 2026-09-18、`docs/plans/completed/harness-doctor.md`）。1 回目は spec の無い状態で作業を始めかけた。決定 0010 の再開条件（同じ失敗を 2 回）を満たす。

## 採用案

**`harness install` が、linked worktree に入れたときだけ、最後に 2 つを確かめて `注意:` の行で言う。**

- main worktree の HEAD がこの worktree の祖先でなければ、何コミット遅れているかと直し方を言う。自分のコミットがまだ無ければ `git merge --ff-only <ブランチ>`、あれば件数を言って統括に確かめさせる
- install の後に `git status --porcelain` が空でなければ、その中身（最大 10 行）を言う

終了コードは変えない（install 自体は成功している）。比べる相手は main worktree のブランチとする。統括はふつう main worktree で動くため。違うときだけ手で merge-base を見る、とスキルに残す。

worktree の実装役が最初に必ず回すのが install なので、確認の入口を増やさずに済む。bash と git だけで動くので、Claude と Codex のどちらでも効く。

## 落選案と落選理由

- **新しいサブコマンド（`harness worktree-check` など）を作る**: 実装役が叩く手順が 1 つ増えるだけで、「叩き忘れ」は文章で守らせている今と変わらない。
- **遅れていたら install を失敗させる**: 自分のコミットを積んだ後の worktree で install し直すたびに失敗する。どう取り込むかは統括の判断なので、止めずに言うだけにする。
- **Claude Code の hook（WorktreeCreate やサブエージェントの開始時）で確かめる**: Claude 専用になり、Codex 側に同等の物が要る。install に入れれば両方に効く。
- **自動で `git merge --ff-only` する**: 統括のブランチが main worktree のブランチと違う場合があり、ブランチを勝手に動かすことになる。

## 影響・やり直す条件

- 新しい表示は、manifest が 2.4.0 以降を固定しているときだけ出る。install は固定した版の CLI で配るため。
- **やり直す条件**: 統括が main worktree 以外で動く運用が普通になったら、比べる相手を `progress.json` の `branch` にする。`注意:` が出ても実装役が読み飛ばす事例が出たら、終了コードを変えることを考え直す。
