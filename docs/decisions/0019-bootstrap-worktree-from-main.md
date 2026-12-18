# 0019: 配布物の無い linked worktree は、SessionStart hook が main worktree から写す

- 日付: 2026-12-07
- 状態: 採用（2.5.0）。写せないときの扱いは [0022](0022-bootstrap-installs-pinned-version.md) で改訂（2.9.0。固定バージョンを install する）
- 関係: 決定 0013（lockfile 方式）の「やり直す条件」、0016（pre-commit の入口）、0017（worktree の install の注意）

## 背景

導入先（2.3.1）で、外部の worktree 管理ツールが linked worktree を作り、すぐに Claude Code を起動した。配布物はすべて gitignore されているので、スキル・CLI・push の関門（`push-gate.sh`）が無いまま session が始まった（2026-12-06〜07、worktree 3 本）。

- SessionStart hook の「配布物が入っていない。harness install を回す」という案内は、3 本とも出ていて、model の文脈にも入っていた。
- それでも使われなかった。利用者の最初の指示が動作確認（`echo` など）だけで、model はその指示だけをこなしたため。hook の stdout は model の文脈に入るだけで、利用者の画面にはほぼ出ない。利用者が気付いたのは、`/` の候補に `session-catchup` が無いことからだった。
- push の関門も黙って効いていなかった。`settings.json` の PreToolUse は「`push-gate.sh` があれば実行、無ければ `exit 0`」なので。

**文章の案内は、model がそれを読む流れに入らなければ効かない。** 0013 の「やり直す条件」のうち、「案内で防げない」は文章の案内については満たした。事故は 1 件目なので、「繰り返し」はまだ満たしていない。

## 採用案

**SessionStart hook（コミットされた `.claude/settings.json`）が、配布物が無ければ main worktree の CLI で `harness bootstrap` を呼ぶ。bootstrap は main worktree に入っている配布物を写す。**

- hook の処理は、`settings.json` のコマンドに直に書く。配布物が無い worktree には `.harness/scripts/` も CLI も無いので、そこに置けないため。hook は git の共通ディレクトリから main worktree を見つけ、その CLI を呼ぶだけにする。
- bootstrap が写すのは、2 つが揃うときだけ。(1) main に入っている版（`.harness/installed`）が、この worktree の manifest の `source_commit` と同じ (2) manifest の managed / generated がすべて、main 側でハッシュどおり。版の違う物や、main 側で手直しした物を持ち込まないため。
- source には触らない。ネットワークに出ず、数秒で終わる。版が同じことを条件にしているので、動くのは固定した版の CLI そのもの。
- 出力は SessionStart hook の JSON にする。`systemMessage` は利用者に見え、`additionalContext` は model の文脈に入る。写したときは `reloadSkills: true` を付け、写したスキルをその session で拾わせる。
- 写せないとき（版違い・手直し・main に CLI が無い・main worktree 自身・bare リポジトリ）は、`systemMessage` で利用者にも見える形で直し方を出す。

確認したこと（2026-12-07）:

- docs（hooks）: SessionStart の `systemMessage` は "Warning message shown to the user"。`reloadSkills` と `additionalContext` は `hookSpecificOutput` の中に書く。JSON を出すと、文脈には `additionalContext` 経由で入る。
- 実機（`claude -p`、2.1.337）: SessionStart hook がその場で置いたスキルを、同じ session が一覧に出した。`reloadSkills` を出したときも出さないときも同じだった。

## 落選案と落選理由

- **配布物を全部コミットに戻す（0013 を覆す）**: 0.8.0 で導入先の名前が managed のコメントに入って配られた実例があり、「制御の仕組みだから固有名は入らない」は成り立たない。事故は 1 件目で、ほかの手が残っている。
- **CLI 本体だけコミットする**: 一番大きく、コメントが一番多いファイル（2,200 行）。固有情報が混ざったとき、一番残りやすい。
- **hook が main worktree の CLI で `install` を回す**: source が URL だと毎回 `git fetch` が走る（`resolve_source`）。写す方が速く、ネットワークにも出ない。
- **hook が curl で取った CLI を自動で実行する**: session を開くたびに、ネットワーク越しのスクリプトを無言で実行することになる（利用者が却下）。clone 直後の main worktree にも効くが、案内に留める。
- **文章の案内を強くするだけ**: 今回、案内は出ていたのに読まれなかった。

## 影響・やり直す条件

- 効くのは、main worktree に同じ版が入っている linked worktree だけ。clone 直後の main worktree・古い分岐点の worktree・bare リポジトリの構成では、利用者に見える案内に留まる。
- `.claude/settings.json` は merge 方式なので、新しい hook は node のある導入先にしか自動で届かない。node が無ければ、断片（`.harness/adapters/claude.settings.fragment.json`）を手で反映する。
- **Codex は範囲外**（2.10.0 で [0023](0023-codex-entry-in-user-hooks.md) が個人の hook で対応した）。`.codex/hooks.json` 自体が gitignore されていて、配布物の無い worktree には hook が 1 つも無い。直すには `.codex/hooks.json` をコミットする側へ移す必要があり、0013 の一部改訂になる（0016 と同じ形）。今回は決めていない。
- **やり直す条件**: (a) 同じ事故が、ここで直らない経路（clone 直後・古い分岐点・bare）で繰り返されたら、0013 の「コミットする範囲」を見直す（候補: 0016 と同じ数行の入口をコミットする）。(b) Codex で同じ事故が起きたら、`.codex/hooks.json` のコミットを決める。
