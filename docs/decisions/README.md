# decisions — 決定記録

1 決定 = 1 ファイル。`NNNN-kebab-title.md`。書き換えず、覆す時は新しい決定を足して旧決定に「superseded by NNNN」を書く。

- 書くのは、落選案があって後で蒸し返されそうなものだけ。小さな仕様は spec か commit message に書く。
- 1 本 2,000 字を目安にする。実測の詳細と経過は計画に書く。追記が続いて長くなったら、新しい決定に分ける。
- 「結論」だけは、追記のたびに今有効な内容へ直す。読む人は、まずそこだけ読む。
- 索引のタイトルは 60 字程度。全体を読まず `grep` で探す。

| # | タイトル | 状態 | 日付 |
|---|---|---|---|
| [0001](0001-workflow-is-the-main-subject.md) | このリポジトリの主役はワークフロー、配管は最小限 | 採用 | 2026-09-17 |
| [0002](0002-update-repairs-managed-files.md) | update は変更済みの managed / merge を「退避」ではなく「復元」する | 採用 | 2026-09-17 |
| [0003](0003-doctor-guidance-matches-update-behavior.md) | doctor の「直し方」を実測に合わせる（manifest 復旧経路 / CRLF・版ずれ・マーカー重複の一本化 / 非 git ディレクトリの根本原因） | 採用 | 2026-09-18 |
| [0004](0004-source-lives-in-machine-local-override.md) | manifest の source は共有値に固定し、機械ローカルのパスは gitignore 対象の上書きへ逃がす | 採用 | 2026-09-18 |
| [0005](0005-seed-checks-include-doctor.md) | seed の `checks.sh` に `doctor: FAIL 0` を最初から入れる | 採用 | 2026-09-18 |
| [0006](0006-support-bash-3-2.md) | bash 3.2 を切らない（macOS 既定の bash で動く形に落とす） | 採用 | 2026-09-20 |
| [0007](0007-hook-not-executable-is-fail.md) | フックが実行不可なら doctor は FAIL にする（WARN ではない） | 採用 | 2026-09-20 |
| [0008](0008-stop-optimizing-check-at-50s.md) | `harness check` の最適化は 50 秒で打ち切る（B の 3 件目はやらない） | 採用 | 2026-09-21 |
| [0009](0009-codex-deny-via-pretooluse-hook.md) | Codex の標準 deny は `PreToolUse` hook で効かせる（git hooks との二重で） | 採用 | 2026-09-21 |
| [0010](0010-stop-building-plumbing.md) | ②配管（`gc`）の作り込みを打ち止めにして、①ワークフローに戻る | 2026-09-23 |
| [0011](0011-generated-agents-do-not-pin-model.md) | 生成する `.claude/agents/<role>.md` にモデルを書かない（`model: inherit` はサブエージェント既定を素通りする） | 採用 | 2026-09-29 |
| [0012](0012-tests-for-every-change-without-asking.md) | 規模に関わらずテストを書かせ（確認は求めない）、プロダクトの検査が 0 件の `check` には NOTE を出す | 採用 | 2026-10-07 |
| [0013](0013-contain-payload-leaks.md) | ペイロードの混入を「形で分かるものの検査」と「導入先にコミットさせない（lockfile 方式、`install` で版を再現）」の二重で封じる | 採用 | 2026-10-16 |
| [0014](0014-push-gate-checks-security-review.md) | push の前に 1 回だけレビューし、レビュー済みの印が無い push を PreToolUse hook で止める（`permissions.ask` は実機で確認が出なかった） | 採用 | 2026-10-16 |
| [0015](0015-revisit-check-speed.md) | 検査を減らさず緩めず、回し方（並列・フルを回す場面・二重起動の防止）を変える | 採用 | 2026-11-25 |
| [0016](0016-commit-the-pre-commit-entry.md) | `.githooks/pre-commit` だけはコミットする（数行の入口。linked worktree で検査が黙って飛ぶのを止める。0013 の一部改訂） | 採用 | 2026-12-01 |
| [0017](0017-install-reports-stale-worktree.md) | linked worktree の `install` が、古い分岐点（main worktree のブランチより遅れ）と残った差分を言う | 採用 | 2026-12-05 |
| [0018](0018-orchestrator-light-recheck.md) | 統括は実装役の検査を同じコミットで丸ごと回し直さない（同じコミットなら `--fast` だけ。push の前の `--full` は今までどおり） | 採用 | 2026-12-05 |
| [0019](0019-bootstrap-worktree-from-main.md) | 配布物の無い linked worktree は、SessionStart hook が main worktree の CLI（`harness bootstrap`）で、同じ版の配布物を写す（ネットワークに出ない。写せなければ利用者に見える案内） | 採用 | 2026-12-07 |
| [0020](0020-task-scope-file-in-worktree.md) | タスクの範囲（`test_scope`）は、`harness task start` が作業ツリーに書く gitignore の `.harness/state/task-scope.json` で渡す（コミットの trailer は 4 つの穴で落選） | 採用 | 2026-12-10 |
| [0021](0021-auto-update-at-session-start.md) | 導入先のハーネスは、session の開始時に push 済みの新版へ自動で上げる（途中は知らせるだけ。source の作業ツリーは読まない） | 採用 | 2026-12-10 |
| [0022](0022-bootstrap-installs-pinned-version.md) | bootstrap は、main worktree から写せなければ worktree の固定バージョン（分岐元のもの）を install する（source のキャッシュに固定 commit があれば fetch しない） | 採用 | 2026-12-18 |
| [0023](0023-codex-entry-in-user-hooks.md) | Codex の入口は個人の hook（`~/.codex/hooks.json`）に置く。`self-install` が `harness user-hook` を呼ぶ hook を置き、利用者が `/hooks` で一度信頼する（worktree・clone でも install と deny が効く） | 採用 | 2026-12-18 |
| [0024](0024-implementer-check-summary.md) | 実装役の検査は `harness check --task <ID>` 1 つにする。出力はログのファイルに書き、標準出力は 5 行以内の要約だけ。落ちた検査は 1 回だけ単独で回し直し、既知の失敗 / 単独で通った / このタスクのせい に機械で分類する | 採用 | 2026-12-19 |
| [0025](0025-check-tuning-skill.md) | 検査を最速・token 最安にする見直しは managed のスキル `check-tuning` で配り、プロジェクトが `checks.sh` と `AGENTS.md` に補強を書く。品質の下限（減らさず移す・`--full` の経路）を手順に入れる。落ちた検査の出力が 200 行を超えたら reporter の案内を出す | 採用 | 2026-12-19 |
| [0026](0026-known-failure-units.md) | 既知の失敗を「既知の失敗: `<表示名>` `<spec>`」と spec 単位で書けるようにし、切り分けは rerun が終了コード 3 で返す。rerun に related で渡したファイルを `HARNESS_CHECK_RELATED_FILES` で渡す | 採用 | 2026-12-19 |
| [0027](0027-ask-for-branch-delete-and-reset.md) | Claude の settings 断片で `git branch -D` と `git reset --hard` を deny から ask へ移す（force push と `gh repo delete` は deny のまま）。Codex は PreToolUse hook が ask 非対応（実測）なので deny のまま | 採用 | 2026-12-20 |
| [0028](0028-public-push-gate-in-git-pre-push.md) | 公開リポジトリへの push は、git の pre-push hook で止める（2.15.0） | 採用 | 2026-12-23 |
| [0029](0029-feature-lanes.md) | 1 機能 = 1 ブランチ = 統括 1 つ、中の実装役は順番に。常駐の親は置かず、大きな要望は計画セッションで機能に分ける。セッションはタスクごとではなく区切りで切る（2.16.0） | 採用 | 2026-12-24 |
| [0030](0030-stop-gate.md) | 検査を通さないまま終わろうとしたら、Stop hook で差し戻す（プロジェクトごとに有効にする）。force push は hook で止める | 採用 | 2026-12-24 |
| [0031](0031-threads-from-main-session.md) | 統括をメインセッション（窓口）にし、タスクごとのスレッド（worktree を持つ独立したセッション）を並行で進めて 1 件ずつ既定ブランチに取り込む。起動と上限はアプリがあれば任せる（2.19.0） | 試用中 | 2026-12-27 |
| [0032](0032-stop-own-private-repo-names.md) | 自分の非公開リポジトリの名前は、登録しなくても公開の push で止める。`gh` で 1 日 1 回集める（2.23.0） | 採用 | 2026-12-27 |

配管・ワークフローの個別の決定（配布方式、Windows 対応、再試行の方式 など 11 件）は `../../DESIGN.md` §10 の決定ログにある。新しい決定はここに 1 ファイルずつ足す。

## テンプレート

```markdown
# NNNN: タイトル

- 日付: YYYY-MM-DD
- 状態: 採用 / 廃止（superseded by NNNN）

## 結論（今有効なこと。5 行以内。追記したらここも直す）
## 背景
## 採用案
## 落選案と落選理由
## 影響・やり直す条件
```
| [0033](0033-related-on-delete.md) | ファイルを消した差分でも `related` を回す指定 `related-on-delete` を、検査ごとに付けられるようにする | 採用 | 2026-12-28 |
| [0034](0034-a-task-ends-at-its-change.md) | タスクの担当は、頼まれた変更で終える。バージョンの引き上げ・リリース・使用中のアプリの入れ替えは、頼まれない限り行わず、聞きもしない | 採用 | 2026-12-28 |
| [0035](0035-gate-skips-what-came-with-main.md) | Stop hook の関門は、既定ブランチの取り込みで来ただけのファイルを、変えたファイルに数えない | 採用 | 2026-12-28 |
| [0036](0036-sync-once-at-take-in.md) | main と合わせて検査するのは、取り込む直前の 1 回にする。main が進んだだけでは作業ブランチに取り込まない | 採用 | 2026-12-28 |
| [0037](0037-pin-less-in-tests.md) | テストで、件数と、目で見て決める値を固定しない | 採用 | 2026-12-28 |
| [0038](0038-gate-does-not-ask-again-after-a-merge.md) | Stop hook の関門は、検査が通った後に既定ブランチを取り込んだだけなら、もう一度は求めない | 採用 | 2026-12-28 |
| [0039](0039-always-name-the-model.md) | タスクごとのモデルを必ず書いて起動時に渡す。2 回落ちたら原因を分け、難しさが原因のときだけ 3 回目を上位にする | 採用 | 2026-12-29 |
| [0040](0040-handoff-only-when-something-remains.md) | handoff は残すものがあるときだけ書き、4,000 字を目安に減らす。catchup は現状を聞かれたときだけ使う | 採用 | 2026-12-29 |
| [0041](0041-keep-decisions-small.md) | 決定は蒸し返されそうなものだけ書き、2,000 字を目安に冒頭へ結論を置く | 採用 | 2026-12-29 |
| [0042](0042-find-and-compact-large-docs.md) | 大きくなった docs を gc で見つけ、docs-compact スキルで縮める | 採用 | 2026-12-29 |
| [0043](0043-fewer-words-one-place.md) | 手順の文章を減らし、実装役の決まりを自動更新で届く 1 ファイルに置く | 採用 | 2026-12-29 |
| [0044](0044-keep-common-rules-in-agents-md.md) | 共通ルールは `AGENTS.md` の管理ブロックに置いたままにし、別ファイルに分けない | 採用 | 2027-01-01 |
| [0045](0045-check-unknown-names-at-push.md) | 公開の push は、誰も確認していない名前が残っていれば止める。クラウドでも同じ関門を動かす | 採用 | 2027-01-03 |
