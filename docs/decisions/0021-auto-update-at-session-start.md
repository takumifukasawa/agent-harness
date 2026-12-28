# 0021: 導入先のハーネスは、session の開始時に push 済みの新版へ自動で上げる

- 日付: 2026-12-10
- 状態: 採用（Windows の実機確認は別途。[計画](../plans/active/auto-update.md) のタスク 5）
- 関係: [計画 auto-update](../plans/active/auto-update.md)、決定 0004（source の作業ツリーの未 commit を配った事故）、決定 0016（自動 install を落とした理由）、決定 0019（bootstrap）

## 背景

導入先で版を上げるには、利用者が新版に気づき、プロジェクトごとに `harness update` を回し、manifest を commit する必要があった。新版を知らせるのは `harness doctor` の INFO だけで、プロジェクトが増えるほど上げ忘れる（利用者の指摘、2026-12-10）。長い session（Orca のように worktree ごとに 1 本）の途中で agent-harness に push された版も拾いたい。

Claude Code の hook の仕様（公式 docs、2026-12-10 取得）: UserPromptSubmit は prompt の処理前に走り、stdout が文脈に入る。`async: true` の command hook は裏で走り、出力は次のターンに届く。`reloadSkills` は SessionStart にしか無い。Windows の command hook は Git Bash で動く。

## 採用案

- `harness autoupdate session-start`（SessionStart hook、同期）: 間引いて（既定 15 分）新版を確かめ、上げてよい状態なら `harness update` を回す。上げたら `reloadSkills` を付け、変わったファイルを単独の commit にすること、CHANGELOG の「プロジェクト側で必要な作業」を agent に渡す。
- `harness autoupdate check --notify`（UserPromptSubmit hook、`async`）: チャットのたびに裏で確かめ（間引く）、新版を初めて見つけたときだけ「次の session の開始時に上げる」と 1 行伝える。
- **上げるのは session の開始時だけ。** チャットの途中で上げると、スキルと `AGENTS.md` は古いまま、スクリプトだけ新しくなる（`reloadSkills` が SessionStart にしか無い）。
- **取りどころは push 済みの ref だけ。** source が URL ならそのキャッシュ、この PC の clone ならその `origin` の URL のキャッシュ。取り出すのは確かめたコミットそのもの（`git clone --shared` + checkout）。キャッシュの作業ツリーは他のプロジェクトの check が並行して動かしうるので使わない。
- 上げないとき: 作業ツリーに commit していない変更がある・merge / rebase などの途中（理由を 1 行伝える）、linked worktree、agent-harness 自身のリポジトリ、別の update が走っている（lock。10 分より古い lock は外す）、`.harness/autoupdate.off` か `HARNESS_AUTOUPDATE=0`。
- commit は hook ではなく agent にさせる。既定で有効。

## 落選案と落選理由

- **チャットの途中でも、clean なら上げる**: 上の「上げるのは session の開始時だけ」の理由。
- **source のディレクトリをそのまま使う**: `resolve_source` はディレクトリの作業ツリーを読むので、この PC の clone で編集中の未 commit を全プロジェクトに配る（決定 0004 の事故の形が、毎回の自動実行で起きる）。
- **hook が commit まで行う**: 作業中のブランチに、利用者の知らない commit が積まれる。
- **update を裏（async）で回す**: agent が動いている間にファイルが変わる。Windows で時間制限が心配なのは確認（fetch）の方なので、確認だけを裏にした。
- **既定で無効（opt-in）**: 利用者の目的が「覚えていなくても上がる」。止めたいプロジェクトは `.harness/autoupdate.off` を置く。
- **post-checkout / pre-commit で自動 install・update**: 決定 0016 で落とした（commit のたびに設定を書き換える、並行した worktree で競合する）。今回は session の区切り・clean・main worktree・lock で、その 2 つを避けている。

## 追補（2026-12-28、2.38.0）: 途中で止められた更新は、次の session が続ける

導入先で PC の負荷が高いとき、更新が hook の時間切れ（90 秒）とみられる形で途中で止まった。`AGENTS.md` と一部の配布物だけが新しくなり、manifest は古いままで、未 commit の変更が取り込みを止めた。

- **採用**: 更新の前に、上げる先のコミットを `.harness/state/autoupdate/updating` に書く。残っていて、書いたプロセスが動いていなければ、次の session が同じコミットへの更新を最後まで行う（最新へは、その次の更新で上げる）。更新が書くファイル以外に未 commit の変更があれば続けず、理由を伝える。止まった後に手で別の版へ上げていれば、印を捨てる。hook の時間制限は 180 秒にした。
- **落選**: 最新の版へ上げ直す（途中まで配ったファイルが manifest の記録と違うので、「手で直したファイル」とみなされて衝突になる）。時間制限を延ばすだけ（負荷しだいでまた止まり、止まると同じ状態が残る）。止まる前の状態へ戻す（戻す処理も、同じ時間切れで途中で止まりうる）。

## 影響・やり直す条件

- Codex には同等の仕組みが無い（`.codex/hooks.json` が gitignore。計画のタスク 6）。
- Windows: update の所要時間（SessionStart の時間制限は 90 秒にした）と、使用中のファイルの上書きは実機で未確認（計画のタスク 5）。そこで問題が出たら、Windows では知らせるだけにする。
- チームで使うプロジェクトでは、各人の session がそれぞれ版を上げて manifest が衝突しうる。衝突が出たら、上げる人を決める仕組みか、`.harness/autoupdate.off` を commit する運用を案内する。
- 版を上げるたびに `AGENTS.md` の管理ブロックのマーカーも変わるので、上げた commit には少なくとも manifest と `AGENTS.md` が出る。
