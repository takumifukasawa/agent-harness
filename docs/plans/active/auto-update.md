# auto-update — 導入先のハーネスを、session の区切りで自動で新版に上げる

- 開始: 2026-12-10
- 状態: 進行中
- 関連: [決定 0021](../../decisions/0021-auto-update-at-session-start.md)、決定 0004（source の作業ツリーの未 commit を配った事故）、決定 0016（自動 install を落とした理由）、決定 0019（bootstrap）

## 目的（何ができれば完了か）

導入先のプロジェクトで、利用者が `harness update` を覚えていなくても、agent-harness に push された新版が入る。チャットの途中で push された版も、その session のうちに気づき、次の session の開始時（`/clear` を含む）に入る。作業中のツリーは書き換えない。

## 受け入れ条件

- [x] session の開始時に、確認済みの新版があり、作業ツリーが clean で、main worktree なら、自動で update し、スキルを再読み込みさせる（`reloadSkills`）
- [x] 取りどころは push 済みの ref だけ（source が URL ならそのキャッシュ、この PC の clone ならその `origin` の URL）。作業ツリーの未 commit を配らない
- [x] 新版の確認は裏で（`async` hook）、間引いて（既定 15 分）行う。チャットを待たせない
- [x] チャットの途中で新版に気づいたら 1 回だけ知らせる（上げるのは次の session の開始時）
- [x] 上げたら、変わった commit 対象のファイルを単独の commit にするよう agent に伝える。CHANGELOG の「プロジェクト側で必要な作業」も渡す
- [x] dirty・merge / rebase の途中・linked worktree・別の update が走っている（lock）・このリポジトリ自身・止める設定、のときは上げない
- [x] テスト（mac）。Windows の実機確認は別途（タスク 5）

## タスク分解（依存順）

| # | タスク | 状態 | 備考 |
|---|---|---|---|
| 1 | Claude Code の hook の仕様を確かめる | 済（2026-12-10） | 公式 docs（hooks / memory、2026-12-10 取得）。UserPromptSubmit は prompt の処理前に走り stdout が文脈に入る（既定の時間制限 30 秒）。`async: true` で裏で走り、出力は次のターンに届く。`reloadSkills` は SessionStart だけ。Windows の command hook は Git Bash で動く。CLAUDE.md を途中で読み直すかは docs に無い |
| 2 | `harness autoupdate session-start / check [--notify]` | 済（2.7.0） | CLI（ペイロード。Claude 固有の語を入れない）。session-start は hook の JSON を出す（bootstrap と同じ形） |
| 3 | Claude の hook（SessionStart で session-start（同期、間引いた確認を含む）、UserPromptSubmit で async の check --notify） | 済（2.7.0） | `harness/adapters/claude/settings.fragment.json` |
| 4 | テスト・CHANGELOG・決定 0021 | 済（2.7.0） | `tests/autoupdate.sh` A1〜A8。mac で反映に約 1 秒 |
| 5 | Windows の実機確認 | 済（2026-12-10、2.7.1） | Windows 11・Git Bash 5.2。`tests/autoupdate.sh` A1〜A8 は通る。hook と同じ呼び方で、`check --notify` は約 1 秒、`session-start` の update は約 19 秒（時間制限 90 秒に収まる。mac は約 1 秒）。上書きは成功した（session-start の時点では配布物を使っているプロセスが無い）。確認の途中で Windows の不具合 6 件を見つけて直した（CHANGELOG 2.7.1）。実際の Claude Code（`claude -p` の新しい session）で SessionStart hook が 2.7.1 → 2.7.2 へ自動で上げることも確かめた（起動は更新込みで約 31 秒）。**未確認**: 素の PowerShell からの `harness.cmd`（cmd で素の PATH を真似て確かめた。PowerShell の起動はこのセッションの権限で止められた）、UserPromptSubmit の async の check を Claude Code が起動したとき（`check --notify` 単体と `tests/autoupdate.sh` A2 では確認済み） |
| 6 | Codex の同等の仕組み | 未 | `.codex/hooks.json` は gitignore（決定 0019 の「影響」）。必要が出てから |

## 決定ログ（日付・決めたこと・理由・落選案）

- 2026-12-10: 上げるのは session の開始時だけ。チャットの途中は知らせるだけ。理由: `reloadSkills` は SessionStart にしか無く、途中で上げるとスキルと `AGENTS.md` が古いままスクリプトだけ新しくなる（2.2.0 の issue #8 と同じ食い違い）。落選: clean なら途中でも上げる。
- 2026-12-10: 取りどころは push 済みの ref だけ。理由: `resolve_source` はディレクトリの source の作業ツリーをそのまま使うので、この PC の clone から自動で上げると作りかけの変更を全プロジェクトに配る（決定 0004 の事故の形）。
- 2026-12-10: commit は hook ではなく agent にさせる。理由: hook が作業中のブランチに commit を積むと、利用者の知らないところで履歴が変わる。
- 2026-12-27（2.21.0）: 上げた変更が commit されずに残っていたら、次の session の開始時にもう一度伝える。理由: 伝えた会話が commit しないまま終わり、導入先の main checkout に残って、ほかのブランチの取り込みが止まった。落選: hook が commit する（上の 2026-12-10 の理由が今も当てはまる）。
- 2026-12-10: 既定で有効。止めるのは `.harness/autoupdate.off`（ファイルがあれば止める。commit するかはプロジェクトが決める）か `HARNESS_AUTOUPDATE=0`。理由: 利用者の目的が「覚えていなくても上がる」なので。

## 進捗ログ（セッションごとに 1〜3 行）

- 2026-12-10: 計画を作成。タスク 1（仕様の確認）済み。
- 2026-12-10: タスク 2〜4 を実装（2.7.0）。残りは Windows の実機確認（5）と Codex（6）。
- 2026-12-10: タスク 5 を Windows 実機で確認。自動更新は動く。ついでに見つけた Windows の不具合 6 件（PowerShell のシムが WSL の bash を呼ぶ / linked worktree で check が終わらない / 関門が `cd C:/…` を辿れない / manifest の並びがロケール依存 / pre-commit が 100644 でコミットされる / gc が読めない日付を見逃す）を 2.7.1 で直した。残りは Codex（6）。

## 未確定事項（人間の判断待ち）

1. 確認の間隔（既定 15 分）。`HARNESS_AUTOUPDATE_INTERVAL`（分）で変えられるようにする。
2. チームで使うプロジェクトで、各人の session がそれぞれ版を上げて manifest が衝突しうる。衝突が出たら、止める設定を commit する運用を案内するか、上げる人を決める仕組みを足すか。
