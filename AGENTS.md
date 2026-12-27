<!-- harness:begin v=2.30.0 -->
# エージェント運用の共通ルール（agent-harness 管理領域）

このブロックは agent-harness が管理する。直したい場合は直してよいが、`harness diff` で差分を確認し上流へ戻すこと（詳細: `.agents/skills/harness-maintain/SKILL.md`）。
プロジェクト固有のことは、このブロックの**外**に書く。

## 地図（まず索引を読み、必要な doc だけ開く）

| 知りたいこと | 場所 |
|---|---|
| 何がどこにあるか | `docs/README.md`（索引） |
| いま何が済み・何が途中・次は何か | `docs/handoff.md` |
| 数セッションに跨る作業の計画・進捗・決定ログ | `docs/plans/active/`（完了後は `completed/`） |
| モジュール境界・依存の向き・機械的に強制している不変条件 | `docs/architecture.md` |
| なぜそう決めたか（採用案と落選案） | `docs/decisions/` |
| 過去に踏んだ罠と対処 | `docs/learnings.md` |
| 既知の負債 | `docs/tech-debt.md` |
| 依存ライブラリ等の外部知識の抜粋 | `docs/references/` |
| 何を作るか（唯一の正） | `docs/spec/` |
| 長期タスクの役割分担（統括 / 実装 / レビュー / 機械検査） | `docs/roles/` |
| 長期タスクの機械可読な進行状態 | `.harness/state/progress.json`, `stages.json`（gitignore。レポートも含め `git add -f` でコミットしない。`doctor` が FAIL にする） |
| 特定ディレクトリだけに効く規律 | そのディレクトリの `AGENTS.md`（一覧: `docs/rules/README.md`） |

表の場所は雛形の**既定**。プロジェクトが別の場所を使うなら `docs/README.md` の索引にそう書く。**索引が正**で、索引にある限り「流儀と違う」とは扱わず、置き場を変える提案もしない。
`docs/` がこのプロジェクトの永続事実の正本。エージェント固有のメモリ機能には「docs のどこを見るか」だけを残し、事実そのものは docs に書く。
**リポジトリに無い知識は存在しない**: チャット・会議・口頭で決まったことは、docs に書き戻すまで「決まっていない」とみなす。

## セッションの入口と出口

- 作業を始めるとき（質問に答えるだけなら不要）: `.agents/skills/session-catchup/SKILL.md` の手順で現在地を掴む。全 doc を頭から読まない。スキルや `.harness/scripts/` が無ければ配布物が未インストール（clone 直後など。コミットしない）なので、`harness install` を回す。
- 終了時・`/clear` 前・長い区切り: `.agents/skills/session-handoff/SKILL.md` の手順で `docs/handoff.md`（計画のある機能ブランチの上ではその計画）を更新し、`harness status` の結果を報告する。

## 検証と報告

- 実装後は `harness check --since auto`（`.harness/scripts/check.sh`。このタスクで変わったファイルに関係する検査だけが回る。起点は既定ブランチから分かれた点か、既定ブランチの上ならコミットしていない変更。始めに `git rev-parse HEAD` を控えたなら `--since <その ref>`）を回す。これが「完了」の客観条件。ここで落ちた検査は自分の変更のせいとして直す。例外は、差分に関係なく毎回全体を見る検査（`on` の無いもの）の失敗のうち、`docs/tech-debt.md` に既知の失敗として載っているものだけで、これは切り分けずに完了報告に 1 行書く。続けて `--full` を回すとき（push の直前など）は `--since auto` を省く（`--full` が同じ検査を含む）。全部回す `harness check --full` は、計画の最終レビューの前とリリースの前、それに push の関門が求めたとき（`checks.sh` に `PUSH_FULL_CHECK=always` があるプロジェクト）に回す。`--full` が通った後に中身を変えていなければ回し直さない。検査の後にテストだけを直したときは、直したテストと数秒で終わる検査（整形・lint・型）だけを回し直す。`--since auto` の検査をもう一度回すのは製品のコードを変えたときだけ。
- 振る舞いを変えたらテストを足す（バグ修正は再現テストから）。テスト基盤が無い・書けないときは足さずに完了報告へ理由を 1 行書く。確認は求めない。
- 結果は出力ごと報告する。失敗はそのまま伝え、スキップした検査は明言する。見た目や音を変えるときは、変える前と後を同じ条件で撮って並べる。利用者に見せる時点は変更の種類で決める。方向を決めるもの（新しい画面、全体の配置、配色、文字）は、作る前に案を見せて選んでもらう。好みが分かれるもの（部品の置き場所や開き方、余白、動き）は、base に取り込む前に比較を見せて OK を受ける。正解が決まっているもの（はみ出しやズレの修正、決まった部品や色への置き換え）は、取り込んだ後にまとめて見せる。迷ったら取り込む前に見せる。利用者が見ずに取り込むよう言ったときは待たない。直しは新しいタスクにせず、同じ会話とブランチで続ける。**取り込みをアプリや統括が行うときは、担当は比較と見る点を質問の形にせず報告に書いて終え、自分では取り込まない。その経路のレビューは、利用者の OK が無いことを指摘や取り込みを止める理由にしない。**
- 検査を通すためにテストや検査そのものを弱めない。必要なら理由を `docs/decisions/` に残して人間に判断を委ねる。
- 検査のエラー文に修復手順が書かれていれば、それに従う。書かれていなければ、直した後に検査側へ修復手順を足す（同じ迷いを二度させない）。

## 計画と長期タスク
- 数セッションに跨る作業は、着手前に `docs/plans/active/<slug>.md` に計画を書く（目的・受け入れ条件・タスク分解・決定ログ・進捗）。
- 頼まれた文から作るものが 1 つに決まるなら、すぐ始める。解釈が分かれても小さく直せるなら、推奨案で始め、どう解釈したかを最初に 1〜3 行で伝える。解釈によって使い方が変わる（いつ動くか、何が対象か、自動か手動か）なら、推奨案を付けた質問を 3 つまで 1 回で聞き、決まっている部分は先に始める。新しい外部サービス、課金、データの送信先、保存形式、公開する API が関わるなら必ず聞く。「相談から」と言われたら聞いてから、「おまかせで」と言われたら必ず聞くもの以外は聞かずに始める。
- 進捗と途中の決定は計画ファイルに追記する。会話に残さない。完了したら `docs/plans/completed/` へ移す。
- 1 セッションに収まらない大きなタスクは `.agents/skills/task-orchestrate/SKILL.md` の手順で進める（統括は自分で実装せず、実装は 1 タスク 1 体、検査は機械で。独立したタスクはスレッド = worktree ごとに並行で進める。役割の定義は `docs/roles/`）。
- 機械可読な進行状態は `.harness/state/` に置く。確定したことは spec / docs / コードに書き戻し、JSON には未確定だけ残す。

## 記録の作法

- 決定は「採用案・落選案・理由」の 3 点を `docs/decisions/` に書く。落選理由は再浮上時に効く。
- ユーザーと合意した仕様変更は、会話に残すのではなく spec や docs に**書き戻す**。
- 相対日付（「先週」「今日」）は絶対日付に直す。
- `docs/learnings.md` に書くのは、コードや git log から導出できない罠と対処だけ。「再発したらまず X を見る」の形にする。

## やらないこと

- 破壊的な git 操作（`push --force`、push 済みの履歴の書き換え、取り込んでいないブランチや未コミットの変更がある worktree の削除、リモートのブランチの削除）を指示なしに行わない。自分のセッションで作り、取り込みまで終えた worktree とブランチは、聞かずに片付けて報告する（`git worktree remove` と `git branch -d` だけを使う。断られたら `--force` や `-D` にせず残す）。自分が裏で起動したもの（開発サーバー、監視など）も、報告して終える前に PID を指定して止める（利用者が見るために残すなら、報告に書く）。push していないコミットは書き換えてよい（push 前のレビューで直すときなど）。push の関門が止めた push を `--no-verify` で通したり、`!` やターミナルで打つよう利用者に案内したりせず、止めた理由を直す。push してよいかを聞くのは、検査とレビューを済ませた後の 1 回にする。公開リポジトリなら未登録の固有名詞の候補も先に出し、新しく公開される語を添えて聞き、了承を受けてから記録を付ける。利用者が自分の指示ファイルや `AGENTS.md` で push を先に承認していれば、関門を通ったものは聞かずに push して報告する。秘密情報や、外に出してよいか迷う名前が見つかったら push せず、場所と直し方の案を示して聞く。
- 秘密情報・個人情報・機械識別子（端末の UDID、署名のチーム ID、端末名、LAN の IP。形では見分けられず機械では止まらないので、環境変数か実行時の取得にし、実装役への指示にも実物を書かない）をコミットしない。コミットメッセージにもコミットするファイルにも、claude.ai のリンク（`Claude-Session:` の行のセッションの URL、Artifact の URL など）を入れない（公開されうる履歴に ID が残る。Remote Control や Artifact を使うと付けるよう指示されることがある。push の関門が止める。前からファイルに残っているものは `doctor` が WARN で挙げるので、新しいコミットで外す。`Co-Authored-By:` は付けてよい）。
- ハーネス管理ファイル（`.harness/manifest.json` に `managed` と記録されているもの）を黙って改変したまま放置しない。
<!-- harness:end -->

# プロジェクト固有のルール（agent-harness リポジトリ）

## 目的

AI エージェントにプロジェクトを進めさせるワークフロー（SmartHR 型）と、それを配る最小限の配管（CLI）を管理する。設計は `DESIGN.md`、境界は `docs/architecture.md`。

## 二重構造に注意

- `harness/` が**正本（ペイロード）**。`bin/harness` が CLI。
- `.agents/` `.claude/` `.harness/` `.githooks/` `AGENTS.md` の管理ブロック `CLAUDE.md` `docs/` は、このリポジトリ自身に `harness init` で入れた**導入コピー**（dogfood）。
- **スキルや役割文を直すときは `harness/` 側を直し、`bash bin/harness update` で同期する。** 導入コピーを直接編集しない（検査 "installed copies in sync" が落ちる）。
- `docs/` は seed なのでこのリポジトリの資産。自由に書く。
- **1.0.0（lockfile 方式）から、導入コピーはコミットしない**（`.gitignore` の管理ブロック。決定 0013）。このリポジトリを clone した直後は導入コピーが無いので、`bash bin/harness update` で入れる。このリポジトリでは `install` ではなく `update` を使う（source が自分自身の作業ツリーなので、manifest の `source_commit` は 1 つ前のコミットを指しがち）。

## コマンド

- 検査: `bash .harness/bin/harness check`（構文、JSON、スキル名、行数、CHANGELOG、同期、init のスモーク）
- docs の腐敗: `bash .harness/bin/harness gc`
- 導入コピーの同期: `bash bin/harness update`
- 使い捨てプロジェクトでの動作確認: `R=$PWD; T=$(mktemp -d); mkdir -p $T/p; cd $T/p; git init -q .; bash $R/bin/harness init --source $R`

## 規約

- 依存は git と bash だけ。node / jq は「あれば使う」に留め、無くても動く経路を残す。
- ペイロード（`harness/`）に Claude / Codex 固有の依存を入れない。固有部分は `harness/adapters/` に。
- 版を上げるときは `VERSION` と `CHANGELOG.md` の見出しを一致させ、「プロジェクト側で必要な作業」を書く。managed ファイルの移動やマーカー形式の変更は major。
- **版を上げたら `bash bin/harness update` でこのリポジトリ自身の導入コピーを追従させる。** 上げ忘れると `harness doctor` が INFO（source に新版がある）を出し続ける。
- bash スクリプトは LF、`*.cmd` は CRLF（`.gitattributes`）。
- Windows のパスは `C:/`・`/c/`・`/tmp` が混在する。ファイルの同一性は内容ハッシュで判定する（`docs/learnings.md`）。
- 各エージェントの仕様に依存する記述には確認日と確認元を書く（`harness/adapters/*/README.md`）。

## コミット

- コミットメッセージに `Claude-Session:` の行や Artifact の URL などの claude.ai のリンクを付けない。公開リポジトリに ID が残る。`.githooks/commit-msg`（leak-audit）と push の関門（1.5.0）が止める（2026-10-17、2026-11-24 にユーザーが決定）。`Co-Authored-By:` は付けてよい。テストでリンクを使うときは、ファイルに文字列で書かず組み立てる（`tests/push-gate.sh` の P34〜）。
- push の前に、次を済ませる: 文書も commit する → その中身で `bash .harness/bin/harness check --full` を通す（push の関門が求める。決定 0015。通った後に中身を変えていなければ回し直さない）→ push していない範囲をレビューして `bash .harness/scripts/push-gate.sh --stamp` で印を付ける（決定 0014）→ 未登録の固有名詞の候補を出す（leak-audit の `find_candidates.py --history`）。結果と新しく公開される語を添えて 1 回で聞く（利用者が push を先に承認していて、語がこのリポジトリの中で付けた名前だけなら、聞かずに進めて報告する）。続けて `bash .harness/scripts/pre-push.sh --reviewed <確認した commit>` を付け、その commit だけを `git push origin <commit>:refs/heads/main` で push し、公開した語を `.public-check.known` に足す。push すると `.githooks/pre-push` が leak-audit と gitleaks でもう一度検査し、未登録の固有名詞の候補を確認した記録を求める（このリポジトリは公開。決定 0028）。

## やらないこと

- PowerShell への移植（`harness.cmd` シムで bash に委譲する。決定 #9）。
- マーケットプレイス配布（決定 #8）。
- セッションログや auto-memory の自動採掘（非ゴール。DESIGN.md §12）。
