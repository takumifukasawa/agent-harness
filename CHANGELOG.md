# Changelog

各版に「プロジェクト側で必要な作業」を必ず書く。`harness update` はこの節を表示する。
semver: managed ファイルの移動・マーカー形式変更は major、ルール/スキルの追加は minor、文言修正は patch。

## [Unreleased]

- 変更（push の関門）: **公開リポジトリへの push は、誰も確認していない名前の候補が push する範囲にあれば止める**（[決定 0045](docs/decisions/0045-check-unknown-names-at-push.md)）。語ごとに、`pre-push.sh --common <語>`（一般語・技術用語。AI が判定してよい）か `--approved <語>`（利用者が公開してよいと答えた語）で記録する。コミットに付ける `--reviewed` は廃止した。uv が要る。
- 変更（push の関門）: 検査の範囲から除くのを、push 先の全ブランチから基点のブランチだけに変えた。基点は `.harness/checks.sh` の `PUSH_BASES` で登録する（push 先の既定ブランチにある値を使う。無ければ既定ブランチ）。
- 追加（push の関門）: push せずに検査する `pre-push.sh --check <commit> --url <push 先>` と `--check-text <ファイル>`。結果を、ほかの道具が読める 1 行（`[harness-gate] v=1 PASS|SKIP|STOP …`）で出す。
- 追加: **クラウドの会話（`claude --cloud`）の準備。** SessionStart hook が、配布物、leak-audit、gitleaks、uv、辞書を入れる。失敗したら push を止める。クラウドでは自動 update をしない。
- 追加: `CLOUD_NO_PROMPTS=always`（クラウドで質問の画面と承認の要求を断る。既定は断らない）と、`PUSH_FULL_CHECK=base`（基点のブランチへの push のときだけフルの検査の記録を求める）。
- 変更（スキル）: `harness` と `task-orchestrate` の description から `<…>` を除いた（公式の書式の決まり）。`threads.md` に目次を足した。
- **プロジェクト側で必要な作業**:
  1. 公開リポジトリへ push する PC では、agent-skills を更新し（leak-audit の `find_candidates.py` に `--range` があるバージョン）、uv を入れる。無いと公開の push が止まる。
  2. `bash .harness/bin/harness update`（自動で上がる）。`.claude/settings.json` の変更も commit する。クラウドの準備はこのファイルから始まる。
  3. 既定ブランチのほかにも確認済みのブランチがあれば、`.harness/checks.sh` の先頭に `PUSH_BASES="main stage4"` のように書き、既定ブランチに入れる。

## [2.46.1] - 2027-01-01

- 変更（共通ルール）: 呼び名は、spec や決定の定義、画面の文言、docs とコードで使われている語の順に採る。用語表を作る案内はやめた。語の一覧は手で保守することになり、定義や画面の文言と二重になるため。
- **プロジェクト側で必要な作業**: `bash .harness/bin/harness update` だけ。2.46.0 の案内で用語表を作っていたら、消してよい。

## [2.46.0] - 2027-01-01

- 追加（共通ルール）: **画面・機能・状態は、画面の文言と用語表にある呼び名で書く。** 会話の返答でも、言い換えや新しい呼び名を作らない。導入先で、AI が画面に無い呼び名を作って返答したため。
- **プロジェクト側で必要な作業**:
  1. `bash .harness/bin/harness update`（2.7.0 以降なら session の開始時に自動で上がる）。
  2. 画面のあるプロジェクトで呼び名がぶれていれば、`docs/spec/glossary.md` に取り違えやすい語だけを「呼び名・指すもの・使わない言い方」の表で書き、`docs/README.md` と `docs/spec/README.md` の索引に行を足す。無くてもルールは効く。

## [2.45.0] - 2026-12-30

- 変更（`task-orchestrate`）: アプリに渡すタスクの完了条件の書き方を足した。担当の AI だけで満たせることだけを書き、人の OK を待つことは含めない。利用者の判断が要る疑問が出たら、質問と推奨案を報告に書いた時点で完了とする（[決定 0030](docs/decisions/0030-stop-gate.md) の追補）。
- **プロジェクト側で必要な作業**: `bash .harness/bin/harness update` だけ。

## [2.44.0] - 2026-12-29

共通ルールと実装役への指示を短くしたバージョン。

- 変更（共通ルール）: `AGENTS.md` の管理ブロックを約 5,800 字から約 4,200 字に減らした（[決定 0043](docs/decisions/0043-fewer-words-one-place.md)）。残したのは、優先順位、人に聞く条件、機械で止まらない危険、ツールの事実。
- 追加（`task-orchestrate`）: 実装役の共通の決まりを `implementer-rules.md` にまとめた。指示のひな形には、タスクごとに変わる値だけを書く。managed なので、以後の変更は `update` で届く。
- 変更（雛形）: `docs/roles/implementer.md` を、`implementer-rules.md` を指すだけの短い文にした。
- 変更（`task-orchestrate`・共通ルール）: **「スレッド」を、ユーザーが開いて直接話せる独立したセッションに限る**（[決定 0031](docs/decisions/0031-threads-from-main-session.md) の 17）。アプリも CLI も使えないときに窓口の subagent が実装する動きは「代行」と呼び、始める前にユーザーへ伝える。スレッドは、ユーザーから直接受けた依頼と決定を報告に書く。
- **プロジェクト側で必要な作業**: `bash .harness/bin/harness update`（2.7.0 以降なら session の開始時に自動で上がる）。`docs/roles/implementer.md` は seed なので変わらず、古いままでも動く。新しい決まりとの重複や食い違いを無くすには、`harness/docs-template/roles/implementer.md` の内容に置き換え、プロジェクトで書き足した決まりだけを下に残す。その後もう一度 `update` すると、`.claude/agents/implementer.md` に反映される。

## [2.43.0] - 2026-12-29

- 変更（共通ルール）: **20,000 字を超える doc は全体を読まず、見出しを `grep` して要る節だけ読む**（[決定 0042](docs/decisions/0042-find-and-compact-large-docs.md) の追補）。
- 変更（共通ルール）: **20,000 字を超える spec・設計・規律の doc に新しい節を足すときは、別ファイルに書いて索引の 1 行だけを足す。** 今ある節の変更は、今までどおりその場で直す。
- 追加（スキル `docs-compact`）: 大きい spec・設計・規律を、文を変えずに分ける手順。
- **プロジェクト側で必要な作業**:
  1. `bash .harness/bin/harness update`（2.7.0 以降なら session の開始時に自動で上がる）。
  2. すでに大きい spec や設計があれば、進行中の作業が少ないときに「docs-compact で `<doc>` を分けて」と 1 回頼む。
  3. プロジェクトの `AGENTS.md` やスキルに、大きい doc を「全体を読む」と書いてあれば、要る節だけを読む形に直す。

## [2.42.0] - 2026-12-29

- 変更（`SessionStart` の案内・スキル `docs-compact`）: **大きくなった `docs/handoff.md`（8,000 字超）と `docs/learnings.md`（20,000 字超）は、聞かずに縮める**（[決定 0042](docs/decisions/0042-find-and-compact-large-docs.md) の追補）。既定ブランチの上で変更を頼まれた session が、頼まれた作業を commit した後に、別の commit で行う。作業ブランチの上と、質問に答えるだけの session では行わない。ほかの docs は、今までどおり頼まれたときに縮める。
- **プロジェクト側で必要な作業**: `bash .harness/bin/harness update`（2.7.0 以降なら session の開始時に自動で上がる）。

## [2.41.0] - 2026-12-29

- 変更（`task-orchestrate`・統括）: **検査に 2 回落ちたら、3 回目の前に原因を分ける。上位モデルに替えるのは「難しい」のときだけにする**（[決定 0039](docs/decisions/0039-always-name-the-model.md) の追補）。spec・検査・タスクの大きさが原因なら、先にそれを直す。落ちるたびに、回数と原因を計画の進捗ログに 1 行残す。
- 変更（共通ルール・`session-catchup`・`session-handoff`）: **handoff は残すものが変わったときだけ書き、catchup は現状を聞かれたときだけ使う**（[決定 0040](docs/decisions/0040-handoff-only-when-something-remains.md)）。`docs/handoff.md` が 5 つの導入先で 9,000 字を超え、読むのも直すのも重くなっていたため。handoff は変わった項目だけを上書きし、4,000 字を超えていたらその回で減らす。
- 変更（共通ルール・決定の雛形）: **決定は、後で蒸し返されそうなものだけを書き、2,000 字を目安に、冒頭へ今有効な「結論」を置く**（[決定 0041](docs/decisions/0041-keep-decisions-small.md)）。決定を読む量が handoff の約 3 倍になっていた導入先があったため。
- 追加（スキル `docs-compact`、`harness gc` の項目 14、`SessionStart` の案内）: **大きくなった docs を見つけて縮める**（[決定 0042](docs/decisions/0042-find-and-compact-large-docs.md)）。`gc` は 8,000 字を超える `docs/handoff.md` と、20,000 字を超える docs を報告する。`handoff.md` が大きければ session の開始時に 1 行出す。スキルは、測り方、文書の種類ごとの縮め方、事実を失っていないかの確かめ方を持つ。
- **プロジェクト側で必要な作業**:
  1. `docs/roles/orchestrator.md` の再試行の行は自動では変わらないので、雛形から写す。
  2. `docs/handoff.md` が 4,000 字を超えていれば、次に `session-handoff` を使うときに減る。数万字あるなら、「docs-compact で docs を縮めて」と 1 回頼む。
  3. `docs/decisions/README.md` は自動では変わらないので、書き方の 4 行とテンプレートの「結論」を雛形から写す。既存の決定は書き直さず、よく開く長いものにだけ「結論」を足す。
  4. `bash .harness/bin/harness update`（2.7.0 以降なら session の開始時に自動で上がる）。

## [2.40.0] - 2026-12-29

- 変更（`task-orchestrate`・統括・レビュアー）: **タスクごとの `model` を必ず書き、起動時にも渡す。`inherit` は使わない**（[決定 0039](docs/decisions/0039-always-name-the-model.md)）。データモデル・状態遷移・並行処理を設計するタスクと、原因の分からない不具合・競合状態やタイミングの問題・作ってみないと決められない描画や性能を扱うタスクは上位、それ以外とレビューは下位。指定が無いと、利用者の `CLAUDE_CODE_SUBAGENT_MODEL` しだいで全部が上位か下位に寄っていたため。
- 変更（同）: **下位モデルで検査に 2 回落ちたら、3 回目は上位モデルの新しい 1 体でやり直す。** 3 回で人に戻す点は変わらない。
- **プロジェクト側で必要な作業**:
  1. `bash .harness/bin/harness update`（2.7.0 以降なら session の開始時に自動で上がる）。
  2. `docs/roles/orchestrator.md`（モデルの行と再試行の行）と `docs/roles/reviewer.md`（モデルの文）は自動では変わらないので、雛形から写す。
  3. 進行中の `.harness/state/stages.json` に `"model": "inherit"` が残っていれば、始める前に決めて書き換える。

## [2.39.0] - 2026-12-29

- 変更（共通ルール・統括・`task-orchestrate`）: **見た目が変わるものは、はみ出しやズレの小さな修正も含めてすべて、base に取り込む前に比較を見せて OK を受ける**（[決定 0031](docs/decisions/0031-threads-from-main-session.md) の 16）。`look_first` も同じ基準にする。見た目の小さい直しは、見た目どうしで 1 つのタスクにまとめて 1 回で見せる。音の基準、方向を決めるものを作る前に見せること、「見ずに取り込んで」と言われたら待たないことは変わらない。
- **プロジェクト側で必要な作業**:
  1. `bash .harness/bin/harness update`（2.7.0 以降なら session の開始時に自動で上がる）。
  2. `docs/roles/orchestrator.md` は自動では変わらないので、`look_first` の説明を「見た目が変わるタスクと、音の好みが分かれるタスク」に直す。
  3. 取り込みをアプリが行うプロジェクトは、見た目が変わるタスクを取り込む前に止めるよう、アプリの側も揃える。

## [2.38.0] - 2026-12-28

- 修正（自動 update）: **更新が hook の時間切れなどで途中で止められても、次の session が続けて終える**（[決定 0021](docs/decisions/0021-auto-update-at-session-start.md) の追補）。PC の負荷が高いと、`AGENTS.md` と一部の配布物だけが新しくなり、manifest が古いまま残ることがあった。`SessionStart` hook の時間制限も 90 秒から 180 秒にした。
- **プロジェクト側で必要な作業**: `bash .harness/bin/harness update`（2.7.0 以降なら session の開始時に自動で上がる）。`.claude/settings.json` の時間制限が変わるので、一緒に commit する。

## [2.37.0] - 2026-12-28

- 変更（Stop hook の関門）: **検査が通った後に既定ブランチを取り込んだだけなら、もう一度は検査を求めない**（[決定 0038](docs/decisions/0038-gate-does-not-ask-again-after-a-merge.md)）。並行で進めると、検査中に既定ブランチが進むたびに検査がくり返されていた。取り込んだ後に自分で変えたファイルと、競合を解いて中身が変わったファイルがあれば、今までどおり求める。
- **プロジェクト側で必要な作業**: `bash .harness/bin/harness update`（2.7.0 以降なら session の開始時に自動で上がる）。

## [2.36.0] - 2026-12-28

- 変更（共通ルール、実装役の役割文）: **テストは確かめられるいちばん軽い層に足し、件数と、目で見て決める値を固定しない**（[決定 0037](docs/decisions/0037-pin-less-in-tests.md)）。変更のたびに書き換えるだけになり、並行する作業が同じ行で競合していたため。
- **プロジェクト側で必要な作業**: `bash .harness/bin/harness update`（2.7.0 以降なら session の開始時に自動で上がる）。`docs/roles/implementer.md` は自動では変わらないので、「やらないこと」に足した 1 行を写す。

## [2.35.0] - 2026-12-28

- 変更（`task-orchestrate` のスレッド）: **小さい直しは、触る場所が違っても 3〜5 件を 1 つのタスクにまとめる**（[決定 0031](docs/decisions/0031-threads-from-main-session.md) の 15）。同じ画面の見た目を変えるものも 1 つにする。取り込みの前の検査が、タスクの件数だけ順番に回るため。直し 1 件ごとに commit を分け、つまずいた 1 件だけを外して残りを先に取り込む。
- **プロジェクト側で必要な作業**: `bash .harness/bin/harness update`（2.7.0 以降なら session の開始時に自動で上がる）。アプリが会話に渡す道具の説明文に分け方の基準があるプロジェクトは、同じ基準に揃える。

## [2.34.0] - 2026-12-28

- 追加（共通ルール・実装役・`task-orchestrate`）: **main が進んだだけでは、作業ブランチに取り込まない**（[決定 0036](docs/decisions/0036-sync-once-at-take-in.md)）。main と合わせて検査するのは、取り込む直前の 1 回にする。取り込みをアプリや統括が行うときは、担当は合わせず、取り込み前だけの検査も回さない。作業に要る変更が main に入ったときと、競合を解くよう頼まれたときは除く。
- **プロジェクト側で必要な作業**:
  1. `bash .harness/bin/harness update`（2.7.0 以降なら session の開始時に自動で上がる）。
  2. `docs/roles/implementer.md` は上書きされないので、「やらないこと」の行を雛形から写す。
  3. 取り込みをアプリが行うプロジェクトは、`AGENTS.md` の取り込み前の検査の説明に「アプリが取り込むタスクでは、担当は回さない」と書く。差し戻しの文が、競合や失敗のないときに main の取り込みを促していないかを見る。

## [2.33.0] - 2026-12-28

- 変更（`harness check`）: **消したファイルが検査の `on` のパスの外だけなら、`related` のまま回す**（[決定 0033](docs/decisions/0033-related-on-delete.md) の追補）。文書を 1 つ消しただけのタスクが、途中の検査のたびに単体テストの全件を回していた。`on` の無い検査と、`on` のパスの中で消したときの動きは変わらない。
- 変更（指針）: `related-on-delete` は、全体の型検査が毎回一緒に回るなら、`vitest related` のように import をたどるコマンドにも付けてよいことにした。
- **プロジェクト側で必要な作業**: `bash .harness/bin/harness update`（2.7.0 以降なら session の開始時に自動で上がる）。`tsc --noEmit` などを毎回回していて、単体テストの全件が重いプロジェクトは、その検査に `related-on-delete` を足す（2.30.0 以降に上げてから）。

## [2.32.0] - 2026-12-28

- 変更（Stop hook の関門）: **既定ブランチの取り込みで来ただけのファイルを、変えたファイルに数えない**（[決定 0035](docs/decisions/0035-gate-skips-what-came-with-main.md)）。作業ブランチで既定ブランチを取り込むたびに、ほかのタスクの変更まで検査していないとして差し戻し、検査をもう 1 周させていた。来た後に変えたファイルと、競合を解いて中身が変わったファイルは、今までどおり数える。
- **プロジェクト側で必要な作業**: `bash .harness/bin/harness update`（2.7.0 以降なら session の開始時に自動で上がる）。この差し戻しを避けるために `git config harness.stopRequiresCheck false` にしていた clone は、`git config --unset harness.stopRequiresCheck` で戻す。

## [2.31.0] - 2026-12-28

- 追加（共通ルール・実装役）: **タスクの担当は、頼まれた変更で終える**（[決定 0034](docs/decisions/0034-a-task-ends-at-its-change.md)）。バージョンの引き上げ、リリース、使用中のアプリの入れ替えは、頼まれない限り行わず、確認の質問にもしない。要ると気付いたら報告に 1 行書く。
- 追加（共通ルール）: **検査が遅い、PC の負荷が高い、main が進んだ、を理由に止まって返事を待たない**。自分で待つかやり直して続ける。
- **プロジェクト側で必要な作業**:
  1. `bash .harness/bin/harness update`（2.7.0 以降なら session の開始時に自動で上がる）。
  2. `docs/roles/implementer.md` は上書きされないので、「やらないこと」の行を雛形から写す。
  3. リリースのコマンドがあるプロジェクトは、どの会話が扱うかを `AGENTS.md` の管理ブロックの外に書く。

## [2.30.0] - 2026-12-28

- 追加（`harness check`）: **`checks.sh` の検査に `related-on-delete` を付けられる**（[決定 0033](docs/decisions/0033-related-on-delete.md)）。`related` を書いた検査は、ファイルを 1 つでも消した差分では本来のコマンド（全件）に戻る。これを付けた検査は `related` のまま回る。消したファイルは `HARNESS_CHECK_DELETED_FILES`（1 行 1 つ）で検査に渡る。付けない検査の動きは変わらない。
- **プロジェクト側で必要な作業**: `bash .harness/bin/harness update`（2.7.0 以降なら session の開始時に自動で上がる）。対象を import に頼らず自分で選ぶ重い検査（e2e など）があれば、2.30.0 に上げた後で `related "<コマンド>" related-on-delete "<表示名>" "<コマンド>"` と書く。古いバージョンの `check.sh` はこの語を表示名と読み違えて検査を落とすので、先に書かない。

## [2.29.0] - 2026-12-28

- 追加（共通ルール・`task-orchestrate`）: **始める前に聞くかどうかの基準**（[決定 0031](docs/decisions/0031-threads-from-main-session.md) の 14）。作るものが 1 つに決まるならすぐ始める。解釈によって使い方が変わるなら、推奨案付きの質問を 3 つまで 1 回で聞き、決まっている部分は先に始める。「相談から」「おまかせで」と書けば、利用者が選べる。
- **プロジェクト側で必要な作業**: `bash .harness/bin/harness update`（2.7.0 以降なら session の開始時に自動で上がる）。アプリが会話に渡す道具の説明文に始め方の基準があるプロジェクトは、同じ基準に揃える。

## [2.28.0] - 2026-12-28

- 追加（共通ルール・`task-orchestrate`）: **見た目や音の変更は、種類で利用者が見る時点を分ける**（[決定 0031](docs/decisions/0031-threads-from-main-session.md) の 13）。方向を決めるものは作る前に案を、好みが分かれるものは取り込む前に変更前後の比較を見せ、正解が決まっているものは取り込んだ後にまとめて見せる。スレッドの手順では、取り込む前に見せるタスクに `look_first` の印を付け、検査と差分レビューの後に止める。待つ間もほかのタスクは進める。直しは新しいタスクにせず、同じ実装役に続けさせる。
- 変更（実装役）: 「前」のキャプチャは、コードを変える前に撮る。
- **プロジェクト側で必要な作業**:
  1. `bash .harness/bin/harness update`（2.7.0 以降なら session の開始時に自動で上がる）。
  2. `docs/roles/implementer.md`（手順の 0）と `docs/roles/orchestrator.md`（目視の行）は上書きされないので、雛形から写す。
  3. 見ずに取り込んでよいプロジェクトは、`AGENTS.md` の管理ブロックの外にそう書く。
  4. 取り込みをアプリが行うプロジェクトでは、この変更だけでは止まらない。止めるにはアプリ側の対応が要る。

## [2.27.0] - 2026-12-28

- 変更（`task-orchestrate` の機能レーン）: **準備で聞くのは原則 1 回までにする**（[決定 0029](docs/decisions/0029-feature-lanes.md) の追記）。曖昧な点のうち後から小さく直せるものは推奨案で決め、直せないものだけを推奨案付きの一覧で聞く。分解案は見せて、返事を待たずに始める。了承を待つ条件はスレッドの手順と同じ。最終レビューの後の承認は変えない。
- **プロジェクト側で必要な作業**:
  1. `bash .harness/bin/harness update`（2.7.0 以降なら session の開始時に自動で上がる）。
  2. `docs/roles/orchestrator.md` と `docs/spec/README.md` は上書きされないので、「1 件ずつ」と「合意」の行を雛形に合わせて直す。
  3. 始める前に必ず聞いてほしいプロジェクトは、`AGENTS.md` の管理ブロックの外にそう書く。

## [2.26.0] - 2026-12-27

- 変更（`task-orchestrate`。試用中のスレッドの手順）: **分解案を書くための調査は、裏の subagent に任せる**（[決定 0031](docs/decisions/0031-threads-from-main-session.md) の 12）。統括は受けたことをすぐ返し、報告が届いたら分解案を出す。調査は同時に 3 体までで、実装役の上限には数えない。
- **プロジェクト側で必要な作業**: `bash .harness/bin/harness update`（2.7.0 以降なら session の開始時に自動で上がる）。

## [2.25.0] - 2026-12-27

- 変更（`task-orchestrate`。試用中のスレッドの手順）: **統括は、ユーザーの次の指示をすぐ受けられる状態でいる**（[決定 0031](docs/decisions/0031-threads-from-main-session.md) の 11）。準備の調べものは分解案を書ける範囲までにし、再現や原因の特定はタスクに回す。数分かかる検査は裏で回す。
- 追加（同）: アプリに渡したタスクの取り込みが止まったときの手順。統括は自分でマージせず、アプリのやり直しか、元のタスクの会話に戻す。
- **プロジェクト側で必要な作業**: `bash .harness/bin/harness update`（2.7.0 以降なら session の開始時に自動で上がる）。開いている会話には、開き直すまで効かないことがある。

## [2.24.0] - 2026-12-27

- 変更（`task-orchestrate`。試用中のスレッドの手順）: **作業を頼まれたら、分解案を見せて、返事を待たずに始める**（[決定 0031](docs/decisions/0031-threads-from-main-session.md) の 10）。了承を待つのは、分解や起票だけを頼まれたとき、後から小さく直せない点が決まっていないとき、承認モードが手動のとき、始める前に聞く決まりがあるときだけ。機能レーンの手順は変えない。
- 追加（同）: 「止めて」と言われたときの手順。
- **プロジェクト側で必要な作業**: `bash .harness/bin/harness update`（2.7.0 以降なら session の開始時に自動で上がる）。始める前に必ず聞いてほしいプロジェクトは、`AGENTS.md` の管理ブロックの外にそう書く。

## [2.23.0] - 2026-12-27

- 追加（公開の push の関門）: **自分の非公開リポジトリの名前が、push する範囲にあれば止める**（[決定 0032](docs/decisions/0032-stop-own-private-repo-names.md)）。名前は `gh` で 1 日 1 回集めるので、登録は要らない。一覧は `.git/harness-private-names` に置き、コミットしない。`gh` が使えなければ前回の一覧を使い、それも無ければ注意だけ出す。
- **プロジェクト側で必要な作業**:
  1. `bash .harness/bin/harness update`（2.7.0 以降なら session の開始時に自動で上がる）。
  2. 公開してよい名前や、一般的な単語と同じ名前で止まったら、その名前を `.public-check.known` に足す。
  3. leak-audit スキル（agent-skills）も最新にする。小文字だけ・大文字だけの名前も候補に出るようになった。

## [2.22.0] - 2026-12-27

- 変更（共通ルール・`task-orchestrate`・`pre-push.sh` の案内）: **利用者が push を先に承認していれば、関門を通ったものは聞かずに push して報告する。** 秘密情報や、外に出してよいか迷う名前が見つかったら push せず、場所と直し方の案を示して聞く。承認が無いときは、今までどおり 1 回聞く。
- **プロジェクト側で必要な作業**: `bash .harness/bin/harness update`（2.7.0 以降なら session の開始時に自動で上がる）。聞かずに push してほしいなら、自分の指示ファイル（`~/.claude/CLAUDE.md` など）か、`AGENTS.md` の管理ブロックの外に、承認する範囲を書く。

## [2.21.0] - 2026-12-27

- 変更（共通ルール）: **自分のセッションで作り、取り込みまで終えた worktree とブランチは、聞かずに片付けて報告する。** 使うのは `git worktree remove` と `git branch -d` だけで、断られたら強制せずに残す。取り込んでいないブランチ、未コミットの変更がある worktree、リモートのブランチの削除は、今までどおり指示が要る。
- 変更（`task-orchestrate`）: スレッドの手順で、最後の確認の前に片付けを済ませる。消してよいかは聞かない。機能レーンも、統括が worktree の外にいれば片付ける。
- 修正（`task-orchestrate`）: 取り込むときに、report と一緒にキャプチャも main checkout に写す（worktree を消すと失われる）。
- 変更（共通ルール・実装役）: **自分が裏で起動したもの（開発サーバー、監視など）は、報告する前に PID を指定して止める。** 残ると、終わったタスクが実行中のままに見え、次が始まらないことがあった。
- 修正（自動更新）: 上げた変更が commit されずに残っていたら、**次の session の開始時にもう一度伝える**（手で回した `update` の残りも拾う）。上げたときの文も、ほかの作業より先に commit するよう直した。hook が commit しないのは今までどおり。
- 変更（Codex の deny）: `git branch -D` を止めたときのエラー文で、`git branch -d` を案内する。
- **プロジェクト側で必要な作業**: `bash .harness/bin/harness update`（2.7.0 以降なら session の開始時に自動で上がる）。`docs/roles/implementer.md` は上書きされないので、雛形の「やらないこと」に増えた 1 行を写す。片付けの前に聞いてほしいプロジェクトは、`AGENTS.md` の管理ブロックの外にそう書く。

## [2.20.0] - 2026-12-27

- 追加（`task-orchestrate`。試用中のスレッドの手順）: **並行できるように分ける決まり。** 複数の要望は全部を並べて分け直し、同じ箇所を触るものは 1 つのタスクにまとめ、独立したものは分ける。1 つの要望でも、またがる取り決め（名前、データの形、触るファイル）を統括が先に決めて両方の指示に同じ文で貼れば、分けて並行させる。
- 変更（同）: 途中で来た依頼が動いているタスクと同じ箇所を触るなら、待ちのタスクより先に、その実装役に足す。取り込みに入っていれば新しいタスクにして、待ちの先頭に置く。
- 同時に始める数の既定は 3 のまま（ユーザーが指定すればその数）。
- **プロジェクト側で必要な作業**: `bash .harness/bin/harness update`（2.7.0 以降なら session の開始時に自動で上がる）。進行中のタスクは分け直さなくてよい。

## [2.19.2] - 2026-12-27

- 変更（共通ルール・`task-orchestrate` のスレッドの手順）: **push してよいかは、検査・レビュー・固有名詞の候補出しを済ませてから 1 回で聞く。** 先に聞くと、了承の後に push の関門が止めて、もう一度返事が要った。
- 変更（共通ルール）: 続けて `--full` を回すときは `--since auto` を省き、`--full` が通った後に中身を変えていなければ回し直さない。
- 修正（スレッドの手順）: 承認の後に文書をコミットする順番だったので、検査とレビューがやり直しになった。文書のコミットを先にした。push するのは、聞いたときのコミットだけにする。
- 変更（`pre-push.sh`）: 固有名詞の候補を絞る方法（`--top`、`.public-check.known`）をエラー文に足した。
- **プロジェクト側で必要な作業**: `bash .harness/bin/harness update`（2.7.0 以降なら session の開始時に自動で上がる）。

## [2.19.1] - 2026-12-27

- 修正（`task-orchestrate`。試用中のスレッドの手順）: 手順を `threads.md` に分け、機能レーンの決まりが混ざらないようにした。了承の直後や要約のたびに止まる、仕様のあいまいな点を 1 件ずつ聞く、並行の subagent が main checkout を書き換えうる、worktree を作ると同時に実装役が始まる CLI で順番が成り立たない、という 4 点を直した。
- 修正: 実装役の役割文が、指示の `--since auto` と食い違っていた。
- 変更: スレッドのやり直しは、同じ実装役に続けさせる（同じ理由で 2 回落ちたら替える）。
- **プロジェクト側で必要な作業**:
  1. `bash .harness/bin/harness update`（2.7.0 以降なら session の開始時に自動で上がる）。`.gitignore` の管理ブロックに `threads.md` の行が増えるので、一緒にコミットする。
  2. スレッドで進めるなら、`docs/roles/` の `orchestrator.md`・`reviewer.md`・`implementer.md` に、このバージョンの雛形の差を写す。

## [2.19.0] - 2026-12-27

- 追加（`task-orchestrate`。試用中）: **統括をメインセッションにし、タスクごとの worktree（スレッド）を並行で進める手順**を足した（[決定 0031](docs/decisions/0031-threads-from-main-session.md)）。ユーザーは統括とだけ話す。了承は分解案に 1 回で、検査と差分レビューを通ったタスクから 1 件ずつ既定ブランチに取り込み、目視・質問・後片付けは最後にまとめて頼む。worktree と会話を管理するアプリがあれば、起動と上限はそちらに任せる。
- 変更: 決定 0029 の「常駐の親は置かない」を、機能レーンの統括を束ねる親だけに狭めた。途中の状態を既定ブランチに入れられない機能は、今までどおり機能レーンで進める。
- 追加（`stages.json` の雛形）: スレッドで進めるときだけ使う `thread`・`retry_count`・`result.status`。`progress.json` の雛形に進め方を表す `mode`（無ければ機能レーンとして扱う）。
- **プロジェクト側で必要な作業**:
  1. `bash .harness/bin/harness update`（2.7.0 以降なら session の開始時に自動で上がる）。
  2. `docs/roles/orchestrator.md` と `docs/roles/reviewer.md` は seed なので上書きされない。スレッドで進めるなら、このバージョンの雛形（`harness/docs-template/roles/`）の差を写す。
  3. 進行中の機能は、今までの手順（機能レーン）のまま続けてよい。

## [2.18.0] - 2026-12-27

- 追加（`task-orchestrate`・`stages.json` の雛形）: タスクに任意の項目 **`human_check`（人が見て決める点）** を足した。目視は受け入れ条件に書かないと決めていたが（2.17.2）、代わりに書く場所が無かった。最後の目視の依頼は、これを全タスクから集めて作る。
- 変更（`task-orchestrate`）: タスク分解で、**アプリを起動しなくてもテストで確かめられる部分を先のタスクに、起動しないと確かめられない部分を後のタスクに分ける**と明記した。分けると動かない中間の状態ができるなら、分けない。
- **プロジェクト側で必要な作業**:
  1. `bash .harness/bin/harness update`（2.7.0 以降なら session の開始時に自動で上がる）。
  2. 進行中の `stages.json` は直さなくてよい（`human_check` が無ければ、今までどおりに進む）。

## [2.17.2] - 2026-12-26

- 変更（`task-orchestrate`・計画のひな形）: **受け入れ条件に、人の確認や返事を待つ条件を書かない**と明記した。完了条件を満たすまで続ける仕組み（Claude Code の `/goal`）に渡すと、満たせない条件で打ち切りまで空回りする（2026-12-26 に実測）。
- **プロジェクト側で必要な作業**:
  1. `bash .harness/bin/harness update`（2.7.0 以降なら session の開始時に自動で上がる）。
  2. `docs/plans/README.md` は seed なので上書きされない。使うなら「受け入れ条件」の下のコメントを、このバージョンの雛形（`harness/docs-template/plans/README.md`）から写す。

## [2.17.1] - 2026-12-24

- 修正（Claude Code の push の関門）: **`push-gate.sh --stamp` が、レビューしていない別のブランチにもレビュー済みの印を付けていた。** 印を付けるのを今のブランチだけにした。別のブランチやタグを push するときは `--stamp <名前>...`、`git push --all` / `--tags` などのときは `--stamp --all` と書く。関門が push を止めたときの文は、push しようとしたものに合わせたコマンドを出す。
- 回帰: `tests/push-gate.sh` P66〜P71。
- **プロジェクト側で必要な作業**:
  1. `bash .harness/bin/harness update`（2.7.0 以降なら session の開始時に自動で上がる）。
  2. 以前のバージョンで付いた印は残る。気になるなら `.git/harness-push-reviewed` を消す（まだ push していないものは、もう一度レビューして印を付ける）。

## [2.17.0] - 2026-12-24

- 追加（Claude Code）: **検査を通さないまま終わろうとしたら差し戻す Stop hook**（`.harness/scripts/stop-gate.sh`。[決定 0030](docs/decisions/0030-stop-gate.md)）。既定は無効で、`.harness/checks.sh` の先頭に `STOP_CHECK=always` を書いたプロジェクトだけで働く。hook は検査を回さず、今の中身で `harness check` が通った記録があるかだけを見る。質問だけの turn、`docs/` だけの変更、subagent や検査が裏で動いている間は差し戻さない。3 回差し戻しても通らなければ、利用者に伝えて通す。
- 追加: `harness check`（`--fast` と `--only` を除く）が、`STOP_CHECK=always` のプロジェクトで、検査した中身と結果を `.git/harness-check-runs` に記録する。
- 修正（Claude Code の push の関門）: **force push を書く位置を問わず止める。** settings の deny（`git push --force*`）は前方一致なので、`git push origin main --force` や `git push origin +main` に一致しなかった。Codex の `deny.sh` も `--force-w` などの省略形を拾い、`-o` の値を force と見なさないようにした。
- 追加: `harness doctor` が `STOP_CHECK` の設定を INFO で表示する。
- 回帰: `tests/stop-gate.sh`、`tests/push-gate.sh` P61・P62、`tests/lockfile.sh` L1。
- **プロジェクト側で必要な作業**:
  1. `bash .harness/bin/harness update`（2.7.0 以降なら session の開始時に自動で上がる）。コミットに出るのは `.harness/manifest.json`、`AGENTS.md`、`.gitignore`、`.claude/settings.json`。
  2. 使うなら `.harness/checks.sh` の先頭に `STOP_CHECK=always` を書く。先に、プロダクトの検査が登録されていて、普段の `harness check --since auto` が数分以内に終わることを確かめる。検査が作るファイルと大きい生成物は `.gitignore` に入れる（中身の比較に入り、記録が残らない・遅くなる原因になる）。この clone だけで試すなら `git config harness.stopRequiresCheck true`。

## [2.16.0] - 2026-12-24

- 追加（`task-orchestrate`）: **レーンの決まり。** 1 機能 = 1 ブランチ = 1 checkout = 統括 1 つ。レーンを監視する常駐の親は置かない。1 つの PR に収まらない要望は、main レーンの計画セッションで先に機能に分ける。共有する API・データの形は機能レーンの中で変えない。
- 変更（`task-orchestrate`）: 統括のセッションを切るのを「タスクが終わるたび」から「区切り」（分解の合意後・依存の合流点・最終レビューの前・context の要約が起きた後）にした。
- 変更（`task-orchestrate`）: 実装役は順番に 1 体ずつを既定にし、worktree での並列は条件付きの例外にした。並列の後は、合わせた結果に検査を 1 回回す。
- 変更（`task-orchestrate`）: 最終レビューの前に既定ブランチを取り込む。レビューの差分は `git diff <既定ブランチ>...HEAD`、再開時の突き合わせは `git log --first-parent` で見る（取り込んだ他の機能のコミットが混ざるため）。目視は最後の承認にまとめる。
- 変更（`session-handoff` / `session-catchup` / 共通ルール）: 計画のある機能ブランチの上では、`docs/handoff.md` ではなく機能の計画に進捗を書き、そこから読む。
- 変更（`harness gc`）: 既定ブランチ以外の上では、handoff の遅れ（日数・コミット数と、計画との前後）を言わない。既定ブランチは `HARNESS_BASE_BRANCH` → `origin/HEAD` → `main` → `master` の順に探し、分からなければ今までどおり言う。
- 回帰: `tests/gc.sh` G40〜G44。
- **プロジェクト側で必要な作業**:
  1. `bash .harness/bin/harness update`（2.7.0 以降なら session の開始時に自動で上がる）。
  2. `docs/roles/orchestrator.md` は seed なので上書きされない。`task-orchestrate` を使うプロジェクトは、このバージョンの雛形（`harness/docs-template/roles/orchestrator.md`）との差分を手で写す。
  3. worktree で機能を進めるプロジェクトは、worktree の準備（依存のインストール、gitignore された設定の複製、ポートの分け方）を `AGENTS.md` に書く。
  4. `main` / `master` 以外（`develop` など）で普段作業し、そこで handoff を直しているプロジェクトは、`HARNESS_BASE_BRANCH=<そのブランチ>` を環境変数で渡す（シェルか、エージェントの設定の env）。渡さないと、そのブランチの上で `harness gc` が handoff の遅れを言わない。

## [2.15.0] - 2026-12-23

- 追加: **公開リポジトリへの push を git の pre-push hook で止める関門**（[決定 0028](docs/decisions/0028-public-push-gate-in-git-pre-push.md)）。`.githooks/pre-push`（コミットする数行の入口）が `.harness/scripts/pre-push.sh` に渡す。git が呼ぶので、ターミナルや Claude Code の `!` からの push でも動く。push 先が公開か、公開かどうかを確認できないとき、次のどちらかで止め、直し方を出す。
  - push する範囲（内容・コミットメッセージ・ファイル名・ref 名・注釈付きタグの文）に、秘密情報か登録済みの語（`.public-check.local`）がある。leak-audit・Python 3.8 以上・gitleaks のどれかが無いときも止める。
  - 未登録の固有名詞の候補を人が確認した記録が、push する先端に無い。候補は leak-audit の `find_candidates.py --history` で出し、記録は `bash .harness/scripts/pre-push.sh --reviewed` で付ける。
  - 非公開のリポジトリとローカルのパスへの push は止めない。`--no-verify` で迂回できるので、うっかりを防ぐもので境界ではない。
- 変更（共通ルール）: 関門が止めた push を `--no-verify` で通したり、`!` やターミナルで打つよう利用者に案内したりしない。Claude Code の push の関門（`push-gate.sh`）のエラー文からも `! git push` の案内を外した（決定 0014 の追補）。
- 追加: `.gitignore` に `.public-check.local` と `.public-check.known` を足す（公開しない名前の一覧をコミットしないため）。
- 追加: `harness doctor` が、pre-push の関門が動かない状態（無い・実行ビットが無い・自前のフックが関門を呼んでいない・コミットされていない）を言う。
- 回帰: `tests/pre-push.sh`、`tests/doctor.sh` B6p、`tests/lockfile.sh` L23。
- **プロジェクト側で必要な作業**:
  1. `bash .harness/bin/harness update`（2.7.0 以降なら session の開始時に自動で上がる）。コミットに出るのは `.harness/manifest.json`、`AGENTS.md`、`.gitignore`、`.githooks/pre-push`（新規。`git add --chmod=+x .githooks/pre-push` で実行ビットを付ける）。
  2. 自前の `.githooks/pre-push` があるなら上書きされず、関門は動かない。`harness doctor` が出す 2 行を先頭に足す。leak-audit の `hook.py pre-push` を呼ぶだけのフックなら、消してから `harness install` で入口を作り直す。
  3. 公開リポジトリへ push する PC には、leak-audit スキル（agent-skills の `install.sh`）、Python 3.8 以上、gitleaks を入れる。最初の push の前に候補を 1 回確認し、記録を付ける。
  4. 既に公開しているリポジトリは、leak-audit で全履歴を検査する（この関門が見るのは、これから push する範囲だけ）。

## [2.14.2] - 2026-12-23

- 修正（スキル・共通ルール）: **導入先に配られない文書への参照を外した。** `task-orchestrate` / `harness` / `check-tuning` が「決定 0018」や `docs/spec/task-test-scope.md` などこのリポジトリにしか無いものを指しており、導入先に自分の決定 0018 があると無関係な決定を読んでいた。過去の出来事の記録も外し、規則と理由だけにした。
- 変更: `progress.json` を読み直すのを「毎ターン」から「セッションの開始時・再開時（context の要約後も含む）」にした（`task-orchestrate`、役割文 `orchestrator.md`）。
- 変更: 共通ルールの `session-catchup` を「作業を始めるとき（質問に答えるだけなら不要）」に絞った。
- 修正（役割文 `orchestrator.md`）: 統括の完了判定を `task-orchestrate` §2.3 に合わせた。「`harness check` を自分で 1 回叩く」が残り、実装役と同じ検査を丸ごと回し直さない、という今の手順と食い違っていた。
- 修正（`harness-maintain`）: 更新の手順を `harness` スキルの `update` に一本化した。source が手元の clone のとき、先に最新にする手順が抜けていて、古いまま「更新した」ことになりえた。「ハーネスを更新して」で発火するのは `harness` スキルだけになる。
- **プロジェクト側で必要な作業**:
  1. `bash .harness/bin/harness update`（2.7.0 以降なら session の開始時に自動で上がる）。コミットに出るのは `.harness/manifest.json` と `AGENTS.md`。
  2. task-orchestrate を使うなら、`docs/roles/orchestrator.md` に今回の変更を写す（seed なので update では変わらない。責務の 2 つ目と 4 つ目の項目、「反復フェーズの 1 セッション」の手順 3）。

## [2.14.1] - 2026-12-20

- 修正: **Codex がプロジェクトの `.codex/hooks.json` を読めず、標準 deny の hook が 1 つも登録されていなかった。** 配布用 `harness/adapters/codex/hooks.json` のトップレベルの説明キー `_harness` を `description` に変えた（値と hook の中身は同じ）。Codex CLI 0.179.0 はトップレベルに `description` と `hooks` 以外のキーがあるとファイル全体を捨てる（app-server の `hooks/list` が 「unknown field `_harness`, expected `description` or `hooks`」を warnings に出す。実機）。このため `/hooks` の PreToolUse は「No hooks installed for this event.」になり、信頼する操作もできなかった。Codex 向けにハーネスが置く設定はほかに `harness self-install` が書く個人の `hooks.json` があるが、こちらは `_harness` を持たない。Claude の `settings.fragment.json` の `_harness` は `.claude/settings.json` へマージされないので影響しない。
- 追加: **`harness doctor` は、Codex が `.codex/hooks.json` を読めない状態を FAIL で言い、未信頼の WARN と分ける。** JSON の括弧・引用符が閉じていない、トップレベルに `description` と `hooks` 以外のキーがある、`hooks` が無い、のどれかで FAIL にし、そのときは信頼の診断を出さない。bash と awk だけで見る（jq があれば JSON の構文も見る）。
- 回帰: `tests/codex.sh`（正本・導入コピー・個人の `hooks.json` のトップレベルのキーとイベント名、doctor の読み込み失敗）、`tests/lockfile.sh` L22（2.14.0 の導入先が update で直り、手で同じ修正を当てた導入先も `modified=0` に戻る）。
- **プロジェクト側で必要な作業**:
  1. `bash .harness/bin/harness update`（2.7.0 以降なら session の開始時に自動で上がる）。コミットに出るのは `.harness/manifest.json` と `AGENTS.md`。`.codex/hooks.json` は ignore 済みなのでコミットには出ない。手で `description` に直していた導入先も、update の後は `harness status` が `modified=0` に戻る。
  2. Codex を使う PC では、update の後に Codex で `/hooks` を開き、PreToolUse の hook を信頼する（これまで読めていなかったので、まだ信頼されていない）。`harness doctor` の Codex の行が OK になれば済み。

## [2.14.0] - 2026-12-20

- 変更: **Claude の settings 断片で `git reset --hard*` と `git branch -D*` を deny から ask に移した**（[決定 0027](docs/decisions/0027-ask-for-branch-delete-and-reset.md)、[issue #27](https://github.com/takumifukasawa/agent-harness/issues/27)）。ユーザーが承認した操作まで deny で止まり、人間が手で打つか revert で代えていたため。毎回ダイアログで承認が要るので黙っては走らない。`harness update` が既存の `.claude/settings.json` の deny から 2 つを消し（`_retired`）、ask に足す。`git push --force*` / `git push -f*` / `gh repo delete*` は deny のまま。
- 変更なし（Codex）: `deny.sh` は 2 つとも deny のまま。Codex CLI 0.178.0 の PreToolUse hook は `permissionDecision: "ask"` に対応しておらず、返すと素通りになる（実測。`harness/adapters/codex/README.md`）。
- 回帰: `tests/lockfile.sh` L21。
- **プロジェクト側で必要な作業**:
  1. `bash .harness/bin/harness update`（2.7.0 以降なら session の開始時に自動で上がる）。コミットに出るのは `.harness/manifest.json`、`AGENTS.md`、`.claude/settings.json`（deny から 2 行が消え、ask に 2 行が増える）。
  2. `bypassPermissions` モードで使っている、またはこの 2 つを今までどおり止めたいなら、`.claude/settings.local.json` の `permissions.deny` に `"Bash(git reset --hard*)"` と `"Bash(git branch -D*)"` を書く（deny は ask より強い）。

## [2.13.0] - 2026-12-19

- 追加: **既知の失敗を spec 単位で書ける**（[決定 0026](docs/decisions/0026-known-failure-units.md)）。`docs/tech-debt.md` に「既知の失敗: `<表示名>` `<spec>` `<spec>`」と、表示名の後ろに対象を挙げる。この形の行だけなら検査全体は既知の失敗にせず、対象を `HARNESS_CHECK_KNOWN_UNITS`（1 行 1 つ）で rerun に渡す。rerun が「落ちたのは対象だけ」と判断して `exit "$HARNESS_CHECK_KNOWN_EXIT"`（3）で終われば「既知の失敗」、3 以外で落ちれば「このタスクのせい」に分類する。e2e のように 1 つの検査に spec が多いと、検査全体を既知の失敗にすれば他の spec の失敗まで隠れていたため。rerun の無い検査では 3 を既知の失敗と読まない。対象の無い行（検査全体）は今までどおり。
- 追加: **rerun に、`related` で渡したファイルを `HARNESS_CHECK_RELATED_FILES`（1 行 1 つ）で渡す。** 1 回目の出力から落ちた spec を拾えないとき（ビルドの失敗など）に、同じ範囲を回し直せる。
- 文言（check-tuning）: reporter を変える前に、わざと落としたときの行数を reporter ごとに比べる。失敗の詳細が大半を占めるランナーでは効かない（vitest で失敗 3 件、default 73 行・dot 69 行）。
- 回帰: `tests/check-runner.sh` C74〜C78。
- **プロジェクト側で必要な作業**:
  1. `bash .harness/bin/harness update`（2.7.0 以降なら session の開始時に自動で上がる）。コミットに出るのは `.harness/manifest.json` と `AGENTS.md`。
  2. spec の多い検査で一部だけを既知の失敗にしたいなら、`docs/tech-debt.md` に「既知の失敗: `<表示名>` `<spec>`」と書き、その検査の rerun で `HARNESS_CHECK_KNOWN_UNITS` の対象だけが落ちたときに `exit "$HARNESS_CHECK_KNOWN_EXIT"` で終える。表示名の後ろに、対象でない語を `…` で書かない。
  3. rerun が 1 回目の出力から spec を拾えないとき全体を回し直すか諦めていたなら、`HARNESS_CHECK_RELATED_FILES` で同じ範囲を回し直す形にできる。

## [2.12.0] - 2026-12-19

- 追加: **スキル `check-tuning`**（[決定 0025](docs/decisions/0025-check-tuning-skill.md)）。品質の下限は保ったまま、検査とテストを最速・エージェントの token 最安に見直す手順。測る → 指針に照らす（テストの層、`fast` / `on` / `related`、並列、落ちたときの出力を短くする reporter、失敗出力の直し方、`rerun`、既知の失敗、実装役が自分で回すテストのコマンド）→ 下限を確かめる → `.harness/checks.sh` と `AGENTS.md` に書く → 前後を比べる。検査は減らさず回す場所を移すだけにし、重い検査を移したら `--full` が必ず回る経路（task-orchestrate、リリース手順、CI、`PUSH_FULL_CHECK=always`）を確かめる。
- 追加: **`harness check` は、落ちた検査の出力が 200 行を超えたら、その検査と行数を挙げて reporter を短くする案内（NOTE）を出す。** 落ちた出力はエージェントの context に載り、以降の全 turn で送り直されるため。判定は変えない。閾値は `HARNESS_FAIL_OUTPUT_LINES`。`--task` の要約では「注意」の行に入れる。
- 変更（task-orchestrate）: 実装役への指示の雛形に「受け入れ条件のテストは確かめられる一番安い層に書く」を足した。§1.7（検査を用意する）から `check-tuning` を指す。`checks.seed.sh`・雛形の役割文・`harness` スキルの導入手順からも指す。
- 回帰: `tests/check-runner.sh` C71〜C73。
- **プロジェクト側で必要な作業**:
  1. `bash .harness/bin/harness update`（2.7.0 以降なら session の開始時に自動で上がる）。コミットに出るのは `.harness/manifest.json`、`AGENTS.md`、`.gitignore`（新しいスキルの配布物のパス）。
  2. **一度 `check-tuning` スキルを回す**（「検査を見直して」で発火する）。結果を `.harness/checks.sh`、該当パスの `AGENTS.md`（テストの層の分け方と、実装役が自分で回すテストのコマンド）、`docs/decisions/` に書き、`harness check --full` が通ることを確かめてコミットする。
  3. task-orchestrate を使うなら、`docs/roles/implementer.md` の手順 1 に「確かめられる一番安い層に書く」を写す（seed なので update では変わらない）。

## [2.11.0] - 2026-12-19

- 追加: **`harness check --task <ID>`**（[決定 0024](docs/decisions/0024-implementer-check-summary.md)）。実装役のタスクごとの検査を 1 コマンドにした。`--since`（無ければ `auto`）で差分に関係する検査を回し、出力は `.harness/state/reports/<ID>-check.log` に書き、標準出力には 5 行以内の要約（件数・検査した HEAD・起点・落ちた検査の分類・ログのパス）だけを出す。落ちた検査は 1 回だけ単独で回し直し、「このタスクのせい / 単独で回し直して通った / 既知の失敗」に分類する。既知の失敗は `docs/tech-debt.md` の「既知の失敗」を含む行（返済済を除く）に `` `<表示名>` `` があるもので、回し直さない。終了コードは「このタスクのせい」が 1 つでもあれば 1、無ければ 0。導入先の実測で、実装役のコストは turn 数 × context の大きさで増え、検査の結果を grep・再実行・分類する turn と、大きな出力が context に残ることが効いていたため。
- 追加: `--log <file>`（出力をファイルへ、標準出力は要約だけ）と `--retry`（落ちた検査を 1 回だけ回し直して分類）は `--task` 無しでも使える。
- 追加: `checks.sh` の `check` に `rerun "<コマンド>"`。回し直しにそのコマンドを使い、1 回目の出力のファイルを `HARNESS_CHECK_FAILED_LOG` で渡す（落ちた spec だけを回し直すため）。
- 変更（役割文・task-orchestrate）: 実装役は `harness check --task <ID> --since <start_commit>` を回し、要約の行を report に貼る。ログは全文を読まず、落ちた検査だけを `grep -n -A30 '^── <表示名>'` で読む。自分で回すテストの出力もファイルに書き、終了コードと grep した行だけを読む。統括は 1 タスクを実装役 1 体が 60 turn 前後で終わる大きさに分け（UI と純粋なロジックは分ける）、指示に触る入口（関数名・ファイルと行番号）を書く。
- 回帰: `tests/check-runner.sh` C61〜C70。
- **プロジェクト側で必要な作業**:
  1. `bash .harness/bin/harness update`（2.7.0 以降なら session の開始時に自動で上がる）。コミットに出るのは `.harness/manifest.json` と `AGENTS.md`。`docs/roles/` と `.harness/checks.sh` は seed なので update では変わらない。
  2. task-orchestrate を使うプロジェクトは、`docs/roles/implementer.md` の手順 4 と `docs/roles/orchestrator.md` に今回の変更を写す（agent-harness の `harness/docs-template/roles/` との差分を見る）。実装役への指示を自分で書いているなら（`.harness/state/instructions/` など）、検査の行を `harness check --task <ID> --since <start_commit>` に変える。
  3. 既知の失敗を `docs/tech-debt.md` に書いているなら、「既知の失敗: `<checks.sh の表示名>`」の形にする（この形でないと「このタスクのせい」に分類される）。
  4. 落ちた e2e の spec だけを回し直せるなら、`checks.sh` のその検査に `rerun "<コマンド>"` を足す（`HARNESS_CHECK_FAILED_LOG` から落ちた spec を拾う）。

## [2.10.0] - 2026-12-18

- 追加: **Codex でも、配布物の無い worktree・clone に固定バージョンが入り、標準 deny が効く**（[決定 0023](docs/decisions/0023-codex-entry-in-user-hooks.md)）。`harness self-install` が Codex の個人の `hooks.json`（`--codex-home <dir>`、無ければ `$CODEX_HOME` か `~/.codex`）に、新しいサブコマンド `harness user-hook session-start` / `pre-tool-use` を呼ぶ hook を置く。Codex のプロジェクトの hook（`.codex/hooks.json`）は worktree ごとに信頼し直しが要るが、個人の hook は一度信頼すればどのプロジェクトでも動く（Codex CLI 0.178.0 の実機で確認）。session-start は配布物があれば現在地（`session-start.sh`）を文脈に渡す。Codex はその session で置いたスキルを拾い直さないので、入れた session ではスキルの `SKILL.md` を直接読むよう model に伝える。
- 回帰: `tests/user-hook.sh` U1〜U6。
- **プロジェクト側で必要な作業**:
  1. `bash .harness/bin/harness update`（2.7.0 以降なら session の開始時に自動で上がる）。コミットに出るのは `.harness/manifest.json` と `AGENTS.md`。
  2. **Codex を使う PC だけ**、一度 `bash .harness/bin/harness self-install` を回す（`CODEX_HOME` を分けているなら `--codex-home <dir>` を付ける。複数可）。そのあと Codex で `/hooks` を開き、`user-hook` の 2 つを信頼する。

## [2.9.0] - 2026-12-18

- 変更: **配布物の無い linked worktree で、main worktree のバージョンが worktree の固定と違っても、`harness bootstrap`（SessionStart hook）が配布物を入れる**（[決定 0022](docs/decisions/0022-bootstrap-installs-pinned-version.md)。[0019](docs/decisions/0019-bootstrap-worktree-from-main.md) の改訂）。入れるのは worktree の manifest に固定されたバージョン（分岐元の commit のもの）で、main worktree の CLI で `install` を回す。worktree 管理ツール（Orca など）は main worktree が今いるブランチではなく `origin/main` などから切るので、これまではバージョン違いで何も入らず、agent が案内の curl を選んで auto mode に止められていた。main worktree のバージョンが同じなら、これまでどおり写す。install にも失敗したら main の CLI での `install` だけを案内する（curl は勧めない）。
- 変更: **`harness install` は、source（URL）のキャッシュに固定 commit がもうあれば fetch しない。** 同じ PC で一度入れたバージョンなら、ネットワークに出ずに終わる。
- 変更: bootstrap を呼ぶ SessionStart hook の `timeout` を 10 秒から 60 秒にした（install で fetch が要る場合のため）。
- 回帰: `tests/lockfile.sh` L19・L20。
- **プロジェクト側で必要な作業**:
  1. `bash .harness/bin/harness update`（2.7.0 以降なら session の開始時に自動で上がる）。コミットに出るのは `.harness/manifest.json`、`AGENTS.md`、`.claude/settings.json`（hook の `timeout`）。
  2. **worktree 管理ツールが切る分岐元のブランチ（`origin/main` など）に、この update を merge する。** 新しい worktree に届くのは、分岐元の commit に入った hook と固定バージョンだけ。2.5.0 より前の分岐元から切った worktree には bootstrap を呼ぶ hook が無いので、その worktree で一度だけ `bash <main worktree>/.harness/bin/harness install` を回す。

## [2.8.1] - 2026-12-11

- 修正: **2.8.0 から、`harness check` の中で回る `doctor` の WARN が見えなくなっていた。** 通った検査の出力を出さないようにしたため。通った検査でも、行頭が `WARN` の行だけは出すようにした。
- 追加: **`related` で関係するテストだけを選ぶ検査があり、`related` の無い `on` だけの検査が 1 つも無ければ、`harness doctor` が WARN を出す。** 設定・依存・CSS など import でつながらない変更で壊れても、`--full`（計画の最終レビューの前・リリースの前）まで気付かないため。2.8.0 で push の関門が `--full` を求めなくなり、気付くのがさらに遅れる。要らないと判断したプロジェクトは `.harness/checks.sh` の先頭に `RELATED_FULL_CHECK=none` を書く。検査が 0 件のときの NOTE の案内先に `harness` スキルを足した（既存のプロジェクトの `checks.sh` 冒頭のコメントは update で新しくならないため）。
- 回帰: `tests/check-runner.sh` C59・C60、`tests/doctor.sh` P2。
- **プロジェクト側で必要な作業**:
  1. `bash .harness/bin/harness update`（2.7.0 以降なら session の開始時に自動で上がる）。コミットに出るのは `.harness/manifest.json` と `AGENTS.md`。
  2. `harness check` か `harness doctor` に「related で関係するテストだけを選ぶ検査があるが」の WARN が出たら、→ の直し方に従って `.harness/checks.sh` に検査を足し、コミットする（要らないなら `RELATED_FULL_CHECK=none`）。

## [2.8.0] - 2026-12-11

- 変更: **push の関門は、既定ではフルの検査（`harness check --full`）を求めない**（[決定 0015](docs/decisions/0015-revisit-check-speed.md) の追補）。push のたびに全部の検査を回すと、反復が遅くなりトークンも膨らむため。`--full` は計画の最終レビューの前とリリースの前に回す。push のたびに求めるなら `.harness/checks.sh` の先頭に `PUSH_FULL_CHECK=always` を書く（`on` を書いた検査があるときだけ効く。clone ごとに変えるなら `git config harness.pushRequiresCheck true` / `false`。git config が優先）。レビュー済みの印・リンクの検査・leak-audit は変わらない。`harness doctor` が今の設定を INFO で出す。agent-harness リポジトリ自身は `always` にした（main への push が自動 update で全導入先に配られるため）。
- 変更: **`harness check` は通った検査の出力を出さない。** 見出しと `PASS (Ns)` の行だけを出し、落ちた検査の出力は全部出す。通った検査の出力はトークンを食うだけだったため。`--verbose` か `HARNESS_CHECK_VERBOSE=1` で今までどおり全部を流す（長い検査の途中経過を見たいとき）。
- 文言: 共通ルール・`harness` スキル・task-orchestrate・実装役の役割文・`checks.seed.sh` の例から「push の前に `--full`」を外した。`checks.seed.sh` に、import でつながらない変更（設定・依存・CSS）で全体を回す検査の書き方の例を足した。
- 回帰: `tests/push-gate.sh` P41・P44・P59・P60、`tests/check-runner.sh` C55〜C58、`tests/doctor.sh` P1。
- 修正（テスト）: `tests/update.sh` U17 が mac で必ず落ちていた。ASCII 以外の文字を探す `[^ -~]` が CRLF の `\r` に当たっていた（2.7.1 で入った検査）。
- **プロジェクト側で必要な作業**:
  1. `bash .harness/bin/harness update`（2.7.0 以降なら session の開始時に自動で上がる）。コミットに出るのは `.harness/manifest.json` と `AGENTS.md`。
  2. **push の前の `--full` が要るプロジェクトだけ**、`.harness/checks.sh` の先頭（最初の `check` より前）に `PUSH_FULL_CHECK=always` を書いてコミットする。書かなければ push では求められなくなる（`harness doctor` の INFO 行で今の設定を確かめられる）。
  3. 任意: `related` で関係するテストだけを選ぶ検査があり、設定・依存・CSS の変更でも全体を回したいなら、それらのパスを `on` に書いた `related` の無い検査を足す（例: `check on "package.json *.lock vite.config.ts src/**/*.css" "e2e (full)" "npx playwright test"`）。

## [2.7.1] - 2026-12-10

- 修正: **Windows で見つかった 6 件**（[計画](docs/plans/active/auto-update.md)のタスク 5。2026-12-10 に Windows 11・Git Bash 5.2 の実機で確認）。
  - **PowerShell / cmd から `harness` が動かなかった。** シム（`.harness/bin/harness.cmd`、`self-install` が置く `harness.cmd`）は PATH の `bash` を呼んでいたが、素の PowerShell の PATH では、それが WSL の `C:\Windows\System32\bash.exe` に解決される（Git のインストーラは `Git\cmd` しか PATH に足さない）。WSL の bash には `D:\…\harness` が通らず「No such file or directory」になる。シムが Git Bash を自分で探すようにした（`HARNESS_BASH` > PATH の `git.exe` から辿った `Git\bin\bash.exe` > `%ProgramFiles%\Git\bin\bash.exe` > `bash`）。
  - **linked worktree で `harness check` が終わらなかった。** ロックの置き場（`git rev-parse --git-path`）は linked worktree では絶対パスで、Windows ではそれが `D:/…` の形になる。`/` で始まらないので相対とみなして前に作業ツリーを付け、mkdir が必ず失敗して「別の harness check が走っている」と言いながら待ち続けた。worktree で動く実装役の検査がここで止まる。
  - **push の関門が `cd C:/…` の先を辿れず push を止めた。** Claude Code は scratchpad などをこの形で渡す（止める側の誤り）。
  - **manifest と `.gitignore` に並べ替えだけの差分が出た。** 配るファイルの一覧を `sort` がロケールの順で並べていたため、mac で作った manifest を Windows（en_US.UTF-8）で update すると `harness` と `harness-maintain` の順が入れ替わった（mac の順は大文字小文字を区別せず、`docs/README.md` も `r` の位置にあった）。C ロケールの順に固定した。
  - **Windows で導入したプロジェクトでは、`.githooks/pre-commit` が実行ビット無し（100644）でコミットされた。** Windows の git は `core.filemode=false` なので、新しく add したファイルは 100644 になる。mac / Linux で clone するとフックが実行できず、検査が黙って飛ぶ（`doctor` は FAIL にしていた）。init / update / install が、`core.filemode=false` のとき pre-commit の index 上の mode を 100755 にするようにした（未追跡なら index に載せる）。`doctor` が示す直し方も `git add --chmod=+x .githooks/pre-commit` にした（従来の `git add` は Windows では 100644 で載せ、直したつもりが実行ビットの FAIL に変わるだけだった）。
  - **`harness gc` が読めない日付（`2026/09/01` など）を報告しなかった**（Linux と Git Bash だけ）。GNU の `date -d` は `YYYY-MM-DD` 以外も読むため。形を先に確かめるようにした。
- 確認できたこと（直していない）: 自動更新（2.7.0）は Windows でも動く。async の `check --notify` は約 1 秒、`session-start` の update は約 19 秒（SessionStart hook の時間制限は 90 秒。mac は約 1 秒）。
- 回帰: `tests/update.sh` U16・U17、`tests/check-runner.sh` C55、`tests/push-gate.sh` P58。`tests/push-gate.sh` P22（jq が無いときの判定）が Windows でだけ落ちていたのはテスト側の不備（Git Bash の `ln -s` はコピーになり、写した exe が DLL を見つけられなかった）なので、依存する DLL も写すようにした。Windows でだけ落ちていた `tests/lockfile.sh` L1（実行ビット）・L2w・L19（`C:/…`・`/c/…`・8.3 の短い名前と `/tmp/…` を文字列で比べていた。テスト側を直した）、`tests/doctor.sh` の多く（実行ビットの FAIL が混ざっていた。C3 は Windows の `node.exe` を隠せていなかった）、`tests/gc.sh` G4 も通るようになった。
- **プロジェクト側で必要な作業**:
  1. `bash .harness/bin/harness update`（2.7.0 以降なら session の開始時に自動で上がる）。コミットに出るのは `.harness/manifest.json` と `AGENTS.md`（版の印）。どの環境でも、manifest と `.gitignore` に C の順への並べ替えの差分が 1 回だけ出る（以後はどの PC で上げても揃う）。
  2. `harness self-install` で PATH に `harness.cmd` を置いている PC では、もう一度 `harness self-install` を実行する（PATH 上のシムは update では書き換わらない）。
  3. Windows で上げると、`.githooks/pre-commit` が 100644 でコミットされていたプロジェクトでは mode の変更（100644 → 100755）が index に載る。manifest と一緒にコミットする。

## [2.7.0] - 2026-12-10

- 追加: **導入先のハーネスを、session の開始時に push 済みの新版へ自動で上げる**（[決定 0021](docs/decisions/0021-auto-update-at-session-start.md)、[計画](docs/plans/active/auto-update.md)）。今までは利用者が新版に気づき、プロジェクトごとに `harness update` を回す必要があった。新しいサブコマンド `harness autoupdate`:
  - `session-start`（SessionStart hook、同期）: 間引いて（既定 15 分。`HARNESS_AUTOUPDATE_INTERVAL` で分を変える）新版を確かめ、上げてよい状態なら update する。上げたら `reloadSkills` を付け、変わったファイルを単独の commit にすること、CHANGELOG の「プロジェクト側で必要な作業」を agent に渡す。
  - `check --notify`（UserPromptSubmit hook、`async`）: チャットのたびに裏で確かめ、新版を初めて見つけたときだけ「次の session の開始時（`/clear` を含む）に上げる」と 1 行伝える。チャットの途中では上げない（`reloadSkills` は SessionStart にしか無く、スキルと `AGENTS.md` が古いままになる）。
  - 取りどころは push 済みの ref だけ。source がこの PC の clone でも、その作業ツリーは読まず、`origin` の URL から取る（作りかけの変更を配らない。決定 0004）。
  - 上げないとき: commit していない変更がある・merge / rebase の途中（理由を 1 行伝える）、linked worktree、agent-harness 自身のリポジトリ、別の update が走っている、`.harness/autoupdate.off` か `HARNESS_AUTOUPDATE=0`。
- 回帰: `tests/autoupdate.sh`（A1〜A8）。
- **範囲外**: Codex（同等の hook が配布物に無い）。Windows は実機で未確認（計画のタスク 5）。
- **プロジェクト側で必要な作業**:
  1. `bash .harness/bin/harness update`（コミットに出るのは `.harness/manifest.json`、`AGENTS.md` と `.claude/settings.json`）。**`.claude/settings.json` もコミットする**（新しい hook はここにある）。node が無い PC では自動で書き換わらないので、`.harness/adapters/claude.settings.fragment.json` の `hooks.SessionStart` の 2 つ目と `hooks.UserPromptSubmit` を手で写す。
  2. 以後は session の開始時に自動で上がる。上がったら agent が変わったファイルの commit を提案する。止めるなら `.harness/autoupdate.off` を置く（チームで止めるなら commit する）。

## [2.6.1] - 2026-12-10

- 変更: **「プロダクトの検査が 0 件」の NOTE を、エージェント宛てに登録まで指示する文面にした**（[決定 0012](docs/decisions/0012-tests-for-every-change-without-asking.md) の追補）。今までは登録の方法を示すだけで、誰が登録するかを決めていなかった。NOTE は pass に添えた注記なので、共通ルールの「エラー文の修復手順に従う」に当たらず、エージェントは「pass」とだけ報告して先へ進みうる。人に頼ませる形にすると頼み忘れる。新しい文面: このタスクの完了報告の前に、テスト・lint・型検査のコマンドを `.harness/checks.sh` に登録し、NOTE が消えたことを確かめる。確認は求めない。テスト基盤が無ければ登録も導入もせず、完了報告に 1 行書く。
- 回帰: `tests/seed.sh` が、init 直後の NOTE にエージェントへの指示が入っていることを見る。
- **プロジェクト側で必要な作業**:
  1. `bash .harness/bin/harness update`（コミットに出るのは `.harness/manifest.json`）。
  2. まだ `.harness/checks.sh` にプロダクトの検査が無いプロジェクトでは、次の実装タスクでエージェントが登録する。登録された検査（表示名とコマンド）が妥当かを、そのタスクのレビューで見る。

## [2.6.0] - 2026-12-10

- 追加: **タスクが変える範囲（`stages.json` のタスクの `test_scope`）を宣言し、タスクの検査に渡す**（issue #17 の最初の段。[spec](docs/spec/task-test-scope.md)、[決定 0020](docs/decisions/0020-task-scope-file-in-worktree.md)）。`harness check --since` は差分だけから回す検査を選ぶので、プロジェクトの「差分 → テスト」の対応が対応の無いファイルで「全部」に倒れると、ほとんどのタスクの検査が全部になっていた（ある導入先で 206 タスクの 82 %）。差分だけでは「X を変えるつもりだった」と「Y に漏れた」を見分けられない。
  - `test_scope`: `{"paths": [<グロブ>…], "tests": [<テストのパスか検査の表示名>…], "note": "…"}`（任意。`paths` の照らし方は `on` と同じで、`**/` は 0 段にも合う）。
  - `harness task start <id> [--worktree <dir>]`: タスクに `test_scope` があれば、タスクを走らせる作業ツリーの `.harness/state/task-scope.json`（gitignore）に写す。無いタスクの start は前のタスクのファイルを消す。`harness task done <id>` はそのタスクのファイルを消す。
  - `harness check --since`: `task-scope.json` があれば、検査に `HARNESS_TASK_SCOPE=<その絶対パス>` を渡し（プロジェクトの選択の hook が、差分から選んだテストと宣言した範囲のテストの和を取るため）、`paths` の外の変更を検査の前に `WARN out of scope: <file>` で言う。**落とさない。検査の選び方も広げない。** `--full` / `--fast` / 既定の検査では渡さない。
- 変更（スキル・役割）: `task-orchestrate` §1.6 で統括が `test_scope` を書く、§2.1 で worktree なら `task start --worktree`、§2.3 でマージの前に宣言と実際の差分を突き合わせ、最終の範囲をマージ（または done）のコミットに 1 行で残す。`implementer` は範囲が広がったら `task-scope.json` を直し、report に理由を書く。
- 修正: **`on` の末尾 `/` とディレクトリ名が、グロブを含むとその下に合わなかった**。その下を照らす分岐がパターンをクォートしていたので、`mod/*/view/` や `mod/*/list` の `*` が文字どおりの比較になり、`mod/x/view/v.ts` の変更でその検査が選ばれなかった。クォートを外した。今までそういう `on` を書いていたプロジェクトでは、選ばれる検査が増えうる（本来の意図どおり）。
- 回帰: `tests/task-scope.sh`（S1〜S15、C1〜C12）。
- **範囲外（後の段。[計画](docs/plans/active/task-test-scope.md)）**: 範囲の外を FAIL にする設定、対応表が覆わないファイルの既定の選択、選択の hook の文書と守る規則、マージの記録の手伝い、`--full` が落ちたときのタスクの割り出し。
- **プロジェクト側で必要な作業**:
  1. `bash .harness/bin/harness update`（コミットに出るのは `.harness/manifest.json`）。
  2. 使うなら、タスク分解で `stages.json` のタスクに `test_scope` を書く。書かなければ今までどおり（何も変わらない）。
  3. `docs/roles/implementer.md` は seed なので update では変わらない。使うなら、手順 4 に雛形（`harness/docs-template/roles/implementer.md`）の `task-scope.json` の項を写す（範囲が広がったら直し、report に理由を書く）。写すと `.claude/agents/implementer.md` などは次の update で作り直される。
  4. 選択の hook（`related` のコマンドなど）で範囲を使うなら、`HARNESS_TASK_SCOPE` が指す JSON の `paths` / `tests` を読み、差分から選んだものに足す。範囲だけで絞らない（差分から選んだものは必ず残す）。
## [2.5.2] - 2026-12-10

- 変更: **SessionStart hook が文脈に入れる `docs/handoff.md` の抜粋を、NEXT の見出しだけにした**。今までは NEXT 節の空でない先頭 5 行をそのまま出していたので、1 項目が長い段落だと 5 行でも長くなった（このリポジトリで 1,813 字）。hook は matcher が無く、startup に加えて `/clear`・compact・resume のたびに出るうえ、worktree ごとに session を立てる使い方では本数分かかる。字下げの無い項目（`1.` / `-` / `*`）を先頭 5 件だけ、最初の `**…**`（無ければ最初の「。」まで）を出し、6 件目以降は「ほか N 件」とだけ言う。最終更新の行は日付まで（このリポジトリで 505 字）。字数では切らない（macOS の awk は byte で数えるので、マルチバイト文字の途中で切れる）。全文は今までどおり session-catchup が読む。
- 変更（スキル）: `session-handoff` に、NEXT の各項目を `1. **見出し** 本文` の形で書くことを足した。
- 回帰: `tests/session-start.sh`（S1〜S6）。
- **プロジェクト側で必要な作業**:
  1. `bash .harness/bin/harness update`（コミットに出るのは `.harness/manifest.json`）。
  2. NEXT の各項目を `1. **見出し** 本文` の形で書くと、見出しだけが session の冒頭に出る。

## [2.5.1] - 2026-12-08

- 修正: **main worktree の `CLAUDE.md` が linked worktree の manifest の記録と違うと、`harness bootstrap`（SessionStart hook）が何も写さなかった**。`CLAUDE.md` は managed だがコミットされるファイルで（install も gitignore に載せない）、worktree には checkout で来ている。それを main から写す配布物として数え、main 側のハッシュと比べていたので、main で `CLAUDE.md` を直す（`harness update` が雛形に入れ替える場合を含む）と、それより前に分かれた worktree が全部「main worktree の次のファイルが固定した版と違う: CLAUDE.md」で止まった（導入先、2026-12-08）。bootstrap は `CLAUDE.md` を main と比べない。worktree の `CLAUDE.md` は checkout したものが残る（コミットしていない導入先で worktree に無いときだけ、main のものを写す）。
- 回帰: `tests/lockfile.sh` の L19 に、main の `CLAUDE.md` を直した状態で写せること、worktree の `CLAUDE.md` を上書きしないこと、worktree に無ければ写すことを足した。
- **プロジェクト側で必要な作業**:
  1. `bash .harness/bin/harness update`（コミットに出るのは `.harness/manifest.json`）。
  2. 効くのは、2.5.1 の manifest をコミットした後に作る worktree。それより前に分かれた worktree は、bootstrap の版の確認（main に入っている版と worktree の manifest の固定が同じか）で止まるので、その worktree で一度だけ `bash <main worktree>/.harness/bin/harness install` を回す（SessionStart の案内に出る直し方と同じ）。

## [2.5.0] - 2026-12-07

- 追加: **配布物の無い linked worktree を Claude Code で開くと、SessionStart hook が main worktree から同じ版の配布物を写す**（[決定 0019](docs/decisions/0019-bootstrap-worktree-from-main.md)。新しいサブコマンド `harness bootstrap`）。外部の worktree 管理ツールが worktree を作ってすぐ agent を起動すると、スキル・CLI・push の関門が無いまま始まっていた。SessionStart の案内は model の文脈に入るだけで、最初の指示が別の作業だと読まれなかった（導入先、2026-12-06）。写すのは、main に入っている版がこの worktree の manifest の固定と同じで、main 側のファイルがすべて manifest のハッシュどおりのときだけ。source には触らない（ネットワークに出ない）。写したら `reloadSkills` でその session にスキルを拾わせる。
- 変更: **配布物が無いときの SessionStart の案内を、利用者の画面にも出す**（hook の JSON の `systemMessage`）。今までは model の文脈にしか入らなかった。
- 回帰: `tests/lockfile.sh` の L19。
- **範囲外**: Codex。`.codex/hooks.json` 自体が gitignore されているので、配布物の無い worktree には hook が無い（決定 0019 の「影響」）。
- **プロジェクト側で必要な作業**:
  1. `bash .harness/bin/harness update`（コミットに出るのは `.harness/manifest.json` と `.claude/settings.json`）。**`.claude/settings.json` もコミットする**（新しい SessionStart hook はここにある）。
  2. node が無い PC では `.claude/settings.json` が自動で書き換わらない。`.harness/adapters/claude.settings.fragment.json` の `hooks.SessionStart` を手で写す。
  3. 効くのは、main worktree に同じ版を入れてから作った linked worktree。各 PC の main worktree で一度 `harness install`（または update）を回しておく。

## [2.4.0] - 2026-12-05

- 追加: **linked worktree で `harness install` を回すと、最後に払い出しの事故を 2 つ確かめて `注意:` の行で言う**（[決定 0017](docs/decisions/0017-install-reports-stale-worktree.md)）。(1) main worktree のブランチより遅れている（古い分岐点で払い出された）なら、何コミット遅れているかと直し方を言う。自分のコミットがまだ無ければ `git merge --ff-only <ブランチ>` を出す。(2) install の後に作業ツリーに差分があれば、その中身を言う。今までは `task-orchestrate` §2.1c の文章で、実装役に手で `git status` と `git merge-base` を叩かせていた（古い分岐点は 2 回踏んだ）。終了コードは変えない。
- 変更（スキル）: `task-orchestrate` §2.1c の手順 2・3 を「install の出力の `注意:` に従う」にまとめた。
- 変更（task-orchestrate）: **統括は、実装役が同じコミットで回した検査を丸ごと回し直さない**（[決定 0018](docs/decisions/0018-orchestrator-light-recheck.md)。#13）。HEAD が report の「検査したコミット」と同じで作業ツリーが空なら、統括は `harness check --fast` だけを回し、重い検査は report の要約の行と失敗ごとの分類から判定する。条件を外れたら今までどおり丸ごと回す。push の前と最終レビューの前の `--full` は変わらない。実装役への指示に、report の先頭へ検査したコミット・要約の行・失敗の分類を書くことを足した。
- 回帰: `tests/lockfile.sh` の L18。
- **プロジェクト側で必要な作業**:
  1. `bash .harness/bin/harness update`（コミットに出るのは `.harness/manifest.json`）。
  2. install の新しい表示は、manifest が 2.4.0 以降を固定した後に作った（または install し直した）worktree でだけ出る。

## [2.3.1] - 2026-12-02

- 修正: **既定ブランチの上で、上流と共通の履歴が無いと `--since auto` が止まっていた**（issue #11）。手元の履歴を作り直した後などで `main` と `origin/main` に分かれた点が無いと、実装後の検査が毎回 exit 2 になり、エージェントが ref を手で選ぶ必要があった。上流が無いときと同じく HEAD（コミットしていない変更だけ）を起点にし、範囲の行に `HEAD（上流と共通の履歴が無い）` と出す。既定ブランチ以外のブランチで既定ブランチと共通の履歴が無いときは、今までどおり exit 2（HEAD に倒すとタスクのコミットが黙って外れる）。
- 修正: `.harness/installed` が無い作業ツリーで、`check` / `session-start` / `doctor` が「No such file or directory」を stderr に漏らしていた（2.2.0 の `check` と、前からの `session-start` / `doctor`。リダイレクトの順序の誤り）。
- 回帰: `tests/check-runner.sh` の C49（条件を追加）、C53〜C54。
- **プロジェクト側で必要な作業**:
  1. `bash .harness/bin/harness update`（コミットに出るのは `.harness/manifest.json`）。

## [2.3.0] - 2026-12-02

- 変更: **`harness check --since auto` が、長い検査を始める前に求めた範囲を言う**（[決定 0015 の追補](docs/decisions/0015-revisit-check-speed.md)）。起点のコミット・どの起点か・その後のコミット数・変わったファイル数を 1 行で出す。コミットが 2 件以上あれば、前のタスクのコミットまで範囲に入っているかもしれないので、その件名を（新しい順に最大 5 件）並べ、今のタスクの直前のコミットを `--since <ref>` で渡すよう勧める（起点を控えていないセッションでも、一覧から選べる）。今までは要約の最後にしか出ず、push せずにコミットを重ねたブランチでは、前のタスクのファイルまで「関係あり」になって重い通し試験が回ってから気付いた。検査の結果（exit コード）は変えない。
- 変更（共通ルール）: 「検証と報告」に 1 項目足した。検査の後にテストだけを直したときは、直したテストと数秒で終わる検査だけを回し直す。`--since auto` の検査をもう一度回すのは製品のコードを変えたときだけ（push の前の `--full` は今までどおり）。重い通し試験のあるプロジェクトで、テストを直すたびに全体を回し直して 1 回 10 分以上を使っていた。
- 回帰: `tests/check-runner.sh` の C51〜C52。
- **プロジェクト側で必要な作業**:
  1. `bash .harness/bin/harness update`（コミットに出るのは `.harness/manifest.json` と `AGENTS.md` の管理ブロック）。

## [2.2.0] - 2026-12-01

- 追加: **`harness check` が、作業ツリーに入っている版（`.harness/installed`）と manifest の固定（`source_commit`）の食い違いを言う**（[決定 0016 の追補](docs/decisions/0016-commit-the-pre-commit-entry.md)。issue #8）。長く使う worktree のブランチが新しい版へ進むと（main の取り込みや早送り）、`AGENTS.md` の管理ブロックと manifest は新しい版になるのに、gitignore した配布物は古いまま残る。たとえば 2.1.0 のルールどおり `--since auto` を渡すと、2.0.0 の `check.sh` は `auto` を ref と読んで止まる。冒頭と要約の最後に 1 行ずつ、直し方（`bash .harness/bin/harness install`）を出す。`--since` の ref が解決できないエラーにも添える。検査の結果（exit コード）は変えない。`doctor` の WARN と SessionStart の 1 行は前からある。
- 回帰: `tests/check-runner.sh` の C47〜C50。
- **プロジェクト側で必要な作業**:
  1. `bash .harness/bin/harness update`（コミットに出るのは `.harness/manifest.json` と `AGENTS.md` の管理ブロック）。
  2. **この版の表示は、2.2.0 以降のコピーが入った作業ツリーでしか出ない**（古いコピーは自分では言えない）。worktree を何本も使っているなら、update をコミットした後に各 worktree で一度ずつ install する。例: `main="$(git worktree list --porcelain | sed -n '1s/^worktree //p')"; git worktree list --porcelain | sed -n 's/^worktree //p' | while read -r w; do (cd "$w" && bash "$main/.harness/bin/harness" install); done`（各 worktree のブランチが固定している版が入る）。

## [2.1.0] - 2026-12-01

- 追加: **`harness check --since auto`**（[決定 0015 の追補](docs/decisions/0015-revisit-check-speed.md)）。差分の起点をハーネスが求める。既定ブランチ以外のブランチ（と切り離した HEAD）では既定ブランチから分かれた点、既定ブランチの上では上流との分かれた点（上流が無ければ HEAD、つまりコミットしていない変更だけ）。既定ブランチは `origin/HEAD` → `main` → `master` の順に探し、`HARNESS_BASE_BRANCH` で上書きできる。既定ブランチのローカルと `origin/` の両方があれば、分かれた点の新しい方を使う（ローカルの既定ブランチが古くても、他の人のコミットを差分に入れない）。要約の行に、どの起点を使ったか（`--since auto: main から分かれた点` など）を出す。起点が求められなければ exit 2 で止まる。既定ブランチの外で既定ブランチが分からない（見つからない）ときも、HEAD に倒してタスクのコミットを黙って外すことはせず exit 2 で止まる。
- 変更（共通ルール）: 「実装後の検査」を `harness check --since auto` にした。そこで落ちた検査は自分の変更のせいとして直す。切り分けずに報告だけでよいのは、`on` の無い全体の検査の失敗のうち `docs/tech-debt.md` に既知の失敗として載っているものだけ。task-orchestrate を使わない普通のセッションでも、タスクで変わったファイルに関係する検査（`related` があれば関係するテストだけ）で完了を判定する。今までは既定の `check` で、差分が「push していない範囲」なので、push せずにコミットを重ねたリポジトリではタスクと関係ない検査・既存の失敗まで毎回回り、エージェントがその切り分けに時間を使っていた。フルは今までどおり最終レビューの前と push の前。
- 回帰: `tests/check-runner.sh` の C38〜C46（コミットが無い、ブランチ、切り離した HEAD、上流の無い既定ブランチ、コミットしていない変更、既定ブランチが分からない、`HARNESS_BASE_BRANCH`、存在しない `HARNESS_BASE_BRANCH`、古いローカルの既定ブランチ）。
- **プロジェクト側で必要な作業**:
  1. `bash .harness/bin/harness update`（コミットに出るのは `.harness/manifest.json` と `AGENTS.md` の管理ブロック）。
  2. `.harness/checks.sh` の重い検査（単体試験・e2e など）に、変わったファイルを受け取って対象を絞るコマンドがあれば `related "<コマンド>"` を付ける（例: `vitest related --run --passWithNoTests`）。付けていない検査は、`on` のパスに当たれば本来のコマンドで回る。
  3. 差分に関係なく毎回リポジトリ全体を見る検査（`on` も `related` も無いもの）に既存の失敗があると、実装後の検査が毎回落ちる。直すか、`docs/tech-debt.md` に既知の失敗として書く。
  4. 既定ブランチが `main` / `master` でなく、`origin/HEAD` も無いなら、`HARNESS_BASE_BRANCH` をエージェントの環境に設定する（設定しないと、既定ブランチの外では `--since auto` が exit 2 で止まる）。

## [2.0.0] - 2026-12-01

- **変更（major）: `.githooks/pre-commit` をコミットするファイル（seed）にした**（[決定 0016](docs/decisions/0016-commit-the-pre-commit-entry.md)。決定 0013 の一部改訂）。`core.hooksPath`（`.githooks`）は相対パスなので、`git worktree add` で作った作業ツリーではその作業ツリーの `.githooks` が使われる。1.x はフックを gitignore していたので、新しい作業ツリーにはフックが無く、**そこでのコミットは検査なしで黙って通っていた**（`task-orchestrate` で実装役を worktree で並列に回すときに起きる）。
  - 中身は数行の入口だけ: `.harness/scripts/check.sh` があれば `--fast` で回し、無ければ（install 前の作業ツリー）コミットを止めて、そのままコピペで回せる直し方（`cd <作業ツリー> && bash <main の作業ツリー>/.harness/bin/harness install`）を出す。版は比べない。
  - seed なので、以後の `update` は入口を書き換えない。1.x からの `update` は、手を入れていない pre-commit を入口に差し替えて `.gitignore` の管理ブロックから外す（`track .githooks/pre-commit`）。手を入れたものは残す（`keep`）。
  - `doctor` の B6: manifest で seed なのに `.githooks/pre-commit` がコミットされていなければ WARN。
  - 2.0.0 より前のコミットを checkout した作業ツリーにはフックが無いので、相変わらず検査は飛ぶ（README に記載）。
- 回帰: `tests/lockfile.sh` に L2w（作業ツリーでは install までコミットを止め、直し方のコマンドで直る）・L16（1.x からの update。手を入れたフックは残す）・L17（git でない source から導入してもコミットが止まらない）。`tests/doctor.sh` に B6 の 2 シナリオ（コミットしていなければ WARN、1.x の manifest では言わない）。
- **プロジェクト側で必要な作業**（各プロジェクトで 1 回）:
  1. `bash .harness/bin/harness update`。`track .githooks/pre-commit` と出たら入口に差し替わっている。`keep  .githooks/pre-commit` と出たら手を入れたフックが残っているので、中身を確かめる（入口と同じく「検査ランナーが無ければ止める」になっているか）。
  2. `git add .githooks/pre-commit .gitignore .harness/manifest.json`（とほかの update の差分）をコミットする。Windows（`core.filemode=false`）では、コミットの前に `git update-index --add --chmod=+x .githooks/pre-commit` で実行ビットを付ける。
  3. 他の clone は pull の後に `harness install`（版がずれたことは今までどおり案内される）。
  4. 作業ツリーを使っているなら、2.0.0 より前の分岐点のブランチには main を取り込む。

## [1.13.0] - 2026-11-30

- 追加: **`doctor` が、追跡中のファイルに残っている claude.ai のリンク（セッション・Artifact・チャット・共有）を WARN で挙げる**（B15）。push の関門は push していないコミットのメッセージと追加行しか見ないので、ルール（1.5.0）より前にコミット・push したリンクは今のファイルに残り続け、何も言われなかった（導入先のプロジェクトで、docs やコードのコメントに残っていた）。`git grep` で追跡中のファイルの作業ツリーの中身を見て、`パス:行数` を 10 件まで・合計の行数とファイル数を出す。追跡していないファイルは見ない。push は止めない（FAIL にしない。`harness check` の `doctor: FAIL 0` も落ちない）。直し方は「ファイルからリンクを外して新しいコミットにする。push 済みの履歴は書き換えない」。git のリポジトリでなければ飛ばす。
- 変更: 正規表現は push の関門の `CLAUDE_LINK_RE` と同じものを `doctor.sh` にも置いた（両方にもう片方を指すコメント）。揃っていることと、配布物（`push-gate.sh` など。正規表現の定義は ID の文字が続かないのでリンクにならない）がリンクと検出されないことを `tests/doctor.sh` が見る。
- 変更（共通ルール）: claude.ai のリンクの項に「前からファイルに残っているものは `doctor` が WARN で挙げるので、新しいコミットで外す」を足した。
- 回帰: `tests/doctor.sh` の B15（3 シナリオ。リンクの文字列はファイルに書かず組み立てる）。
- **プロジェクト側で必要な作業**: `bash .harness/bin/harness update`（コミットに出るのは `.harness/manifest.json` と `AGENTS.md` の管理ブロック）。そのあと `harness doctor` を回し、`追跡中のファイルに claude.ai のリンクが … ある` の WARN が出たら、挙がったファイル（行は直し方の `git grep -n -E '…'` で出る）からリンクを消すか、リンクでない書き方に置き換えて、新しいコミットにする（エージェントが行ってよい。人の確認は要らない）。push 済みの履歴は書き換えない（`push --force` や rebase はしない）。リンクの先の中身を見られて困る場合は、Artifact を非公開にする・消すなど、リンクの先の側で対処する（人が判断する）。

## [1.12.0] - 2026-11-26

導入先で `harness check` と pre-commit が遅い件（GitHub issue #3）。

- 変更: **`doctor` と `install` / `update` の、大文字小文字違いの衝突の判定がプロセスを起動しなくなった**（GitHub issue #3）。manifest の各エントリについてパスの段ごとに `find -name` / `find -iname` と `head` / `sort` を起動し、呼び出しごとに `$(...)` のサブシェルも作っていた。manifest 45 件で数百回の起動になり、プロセスの起動が不定期に 1 秒近く止まる PC（エンドポイントセキュリティ製品）では `doctor` 1 回が 44〜54 秒かかっていた。ディレクトリの中身を bash の glob で読み、名前も bash で比べる形にした（このリポジトリで 45 件の走査が 31.8 秒 → 0.6 秒）。判定の結果は変わらない。case を区別する FS（Linux）ではもともとこの判定は走らない。
- 追加: **`fast` と `related` を両方書いた検査は、pre-commit（`--fast`）ではステージしたファイルだけを渡して回す。** 例: `check fast related "npx prettier --check --ignore-unknown" "format" "npx prettier --check ."`。ステージしたファイル（追加・変更。名前の変更は追加として）が無ければ飛ばし、ステージした削除があれば本来のコマンドを回す（`--since` と同じ規則）。既定と `--full` では今までどおり本来のコマンドを回す。導入先では `prettier --check .` が負荷の高い PC でコミットごとに 70 秒かかっていた。
- 変更（seed）: `checks.sh` の説明に上の書き方と、`doctor: FAIL 0` に `on` を付ける選択肢と副作用（push の前に `--full` が要るようになる。作業ツリーの外の問題に気付くのが遅れる）を書いた。seed の検査そのものは変えない。
- 見送り: `doctor` の結果を前回から変わっていなければ使い回す案。`doctor` は git の設定やフックの実行ビットなど作業ツリーの外も見るので印が古くなりうるうえ、上の修正の後では得るものが小さい。
- 回帰: `tests/seed-case.sh` に、`PATH` を空にしても同じ結果になること、呼び出し側の `nocasematch` を変えないことを足した。`tests/check-runner.sh` の C34〜C37。
- **プロジェクト側で必要な作業**: `bash .harness/bin/harness update`（コミットに出るのは `.harness/manifest.json` と `AGENTS.md` の版の行）。`checks.sh` は seed なので `update` では届かない。pre-commit でリポジトリ全体を見る `fast` の検査（`prettier --check .`、`eslint .` など）があれば、ファイルを受け取れる形を `related "<コマンド>"` として付ける（エージェントが行ってよい。人の確認は要らない）。付けたら、ファイルを 1 つステージして `harness check --fast` を回し、その検査が `(related: 1 files)` と出て通ることを確かめる。

## [1.11.1] - 2026-11-26

- 変更: **`doctor` が node の版を出さなくなった**（「node（任意）」とだけ言う）。nodenv などの shim を通ると `node --version` 1 回で約 1 秒かかり、`harness check` のたびの `doctor` と、`doctor` を約 55 回呼ぶこのリポジトリのシナリオテストにそのまま乗っていた。node の有無の診断は変わらない。
- **プロジェクト側で必要な作業**: `bash .harness/bin/harness update`（コミットに出るのは `.harness/manifest.json` と `AGENTS.md` の版の行）。他に作業は無い。

## [1.11.0] - 2026-11-26

タスクごとの検査を軽くする（GitHub issue #2）。アプリのリポジトリではどのタスクも `src/` を触るので `on` では絞れず、push しないまま何十タスクも進めると差分の起点（push していない範囲）が run 全体に広がり、タスクごとに unit・build・e2e が全部回っていた（導入先で 1 タスク 12〜25 分）。

- 追加: **`harness check --since <ref>`。** 差分の起点を `<ref>`（タスクを始めたコミット）にする。remote が無くても使える。フルの検査の記録は残さない。`--full` / `--fast` とは併用できない。
- 追加: **`checks.sh` の `related "<コマンド>"`。** `--since` のとき、本来のコマンドの代わりに `<コマンド> <変わったファイル…>` を回す（`vitest related --run --passWithNoTests`、`jest --findRelatedTests` など、関係するテストだけを選ぶコマンド）。今あるファイルだけを渡す。消した（名前を変えた）ファイルがあるときは選び損ねうるので本来のコマンドを回す。`--since` の無いとき（既定・`--full`）は使わない。
- 変更（スキル・役割文）: `task-orchestrate` は、タスクを始めたときの `git rev-parse HEAD` を `stages.json` の `start_commit` に書き（再試行では変えない）、実装役と統括のタスクごとの判定を `harness check --since <start_commit>` にした。**§3 の最終レビューの前に `harness check --full` を 1 回回し、落ちた検査を修正タスクにする。** push の前の `--full`（関門）と §2.5 の区切りの確認は変えない。
- 回帰: `tests/check-runner.sh` の C26〜C33。並列の C9 / C11 は、秒数ではなく「3 件が同時に走っていたか」（各検査が印を置き、3 つ揃うのを待つ）で判定するようにした（秒数だと負荷の高い PC で揺れて落ちた。直列なら今までどおり落ちることを確かめた）。
- **プロジェクト側で必要な作業**: `bash .harness/bin/harness update`（コミットに出るのは `.harness/manifest.json` と `AGENTS.md` の管理ブロック）。`docs/roles/implementer.md` と `checks.sh` は seed なので `update` では届かない。task-orchestrate を使うプロジェクトは一度だけ、(1) `docs/roles/implementer.md` の手順 4 を「`harness check --since <start_commit>` を回す」に直す（ハーネスの `harness/docs-template/roles/implementer.md` と同じ文）、(2) テストのコマンドが関係するテストだけを選べるなら（vitest / jest など）、`.harness/checks.sh` のその検査に `related "<コマンド>"` を付ける（例: `check on "src/" related "npx vitest related --run --passWithNoTests" "unit" "npx vitest run"`）。どちらもエージェントが行ってよい。人の確認は要らない。`related` を付けたら、`harness check --since HEAD~1` を一度回して、その検査が `(related: N files)` と出て通ることを確かめる。

## [1.10.0] - 2026-11-26

導入先の task-orchestrate の実行（worktree で実装役を並列に回した）で見つかった穴を塞ぐ（GitHub issue #1）。

- 修正: **`install` / `update` が `.gitignore` の管理ブロックを末尾へ移さなくなった。** 元の位置で差し替える。今までは、ブロックより後ろにプロジェクトの行があると、clone や worktree で `install` するたびに `.gitignore` が並び替わって差分が出ていた（実装役が毎回手で戻していた）。ブロックが無ければ今までどおり末尾に足す。末尾に改行の無い `.gitignore` に足すと最後の行とつながっていた（`dist/.harness/state/`）のも直した。
- 追加: **linked worktree（`git worktree add` で作ったもの）では、main worktree の `.harness/source.local` を source に使う**（解決順: `HARNESS_SOURCE` > 自分の `source.local` > main worktree の `source.local` > manifest）。新しい worktree で `HARNESS_SOURCE` を付けずに `install` できる。main worktree 自身を指す `source.local`（source が自分の作業ツリーのとき）は借りない。
- 追加: **`doctor` が、`.harness/state/` のファイルが git に追跡されていれば FAIL にする**（B14）。実装役がレポートを `git add -f` でコミットに入れ、統括が何度も外していた。直し方（`git rm -r -q --cached -- .harness/state`）を出す。seed の `doctor: FAIL 0` の検査で `harness check` が落ちる。
- 追加（共通ルール・スキル・役割文）: 機械識別子（端末の UDID / CoreDevice の ID、署名のチーム ID、端末名、LAN の IP）をコードの既定値・コミット・実装役への指示に書かない（環境変数か実行時の取得にする）。`.harness/state/` を `git add -f` しない。形では見分けられないので機械では止めない（決定 0013 の追補）。
- 追加（スキル）: `task-orchestrate` §0 に「自分も実装役も作っていない変更が作業ツリーにあれば、動かす前にユーザーに聞く。退けるなら説明付きの `git stash push -m` で、すぐ伝える」。§2.1c に worktree で並列に回すときの手順（最初に main worktree の CLI で `install`、install 後に差分が無いこと、分岐点の確認、検査の一時パス）。
- 変更（seed）: `checks.sh` の説明に「一時ファイルは固定のパスに書かず、`mktemp` か作業ツリーの下に置く」を足した。
- 回帰: `tests/lockfile.sh` の L13〜L15。
- **プロジェクト側で必要な作業**: `bash .harness/bin/harness update`（コミットに出るのは `.harness/manifest.json` と `AGENTS.md` の管理ブロック）。`.harness/state/` の下をコミットしてしまっているプロジェクトでは、`doctor` の FAIL の案内どおり `git rm -r -q --cached -- .harness/state` で外してコミットする。`checks.sh` の説明は seed なので `update` では届かない。git worktree で並列に作業するプロジェクトは、一度だけ `.harness/checks.sh` の検査が固定の一時パス（`/tmp/...`）に書いていないかを見て、書いていれば `mktemp` に直す（エージェントが行ってよい）。

## [1.9.1] - 2026-11-25

- 修正: **push の関門（`push-gate.sh`）が、push するものだけを見るようにした。** 今までは手元の全部のブランチの、push していないコミットを見ていた。そのため、push するブランチに問題が無くても、無関係なブランチに印が無い・claude.ai のリンクがあると止まっていた。worktree を共有するリポジトリでは、別の作業場のブランチも手元のブランチとして並ぶので、エージェントからは push できず、人が `! git push` で通すしかなかった（2026-11-25 に導入先で実際に起きた）。push される ref は push の引数から決める（refspec が無ければ今のブランチ、`src:dst` の src、`tag <名前>`）。`--all` / `--mirror` / `--tags`、`push.default=matching`、`remote.*.push`、glob や解決できない refspec のときは今までどおり手元の全部を見る。印の付いた先端の祖先を push する（`HEAD~1:main` など）のも通す。
- 修正: **`--stamp` は先端ごとに判定する。** リンクのあるブランチがあっても、リンクの無い先端には印を付ける（付けなかった先端とリンクを挙げ、終了コード 1）。
- 修正: **`--stamp` と push が同じコマンドに入っていて止めたときは、そう言う。** hook はコマンドの実行前に走るので、同じコマンドの中で付ける印は間に合わない。エージェントが `push-gate.sh --stamp && git push` を打っては止められていた。レビューを求めるエラー文にも「push は別のコマンドで」と足した。
- 修正: `2>&1` などのリダイレクトを push の引数と見ないようにした。
- 回帰: `tests/push-gate.sh` の P46〜P57（58 シナリオ）。
- **プロジェクト側で必要な作業**: `bash .harness/bin/harness update`（コミットに出るのは `.harness/manifest.json` と `AGENTS.md` の版の行）。他に作業は無い。

## [1.9.0] - 2026-11-25

- 変更: **push の関門が `harness check --full` の記録を求めるのを、`.harness/checks.sh` に `on` を付けた検査があるプロジェクトだけにした**（決定 0015）。`on` が無ければ普段の `check` が毎回全部回るので、push の前にもう一度全部回しても push が遅くなるだけだった。`on` を付けて普段の `check` を軽くしたプロジェクトは、その代わりに push の前に一度全部回す。
- 追加: **`harness` スキルの検査の登録手順に「時間のかかる検査には `on` を付ける」を足した**（seed の `checks.sh` の説明にも）。パスは広めに取り、迷うなら付けない。
- **プロジェクト側で必要な作業**: `bash .harness/bin/harness update`（コミットに出るのは `.harness/manifest.json` と `AGENTS.md` の管理ブロック）。そのあと**一度だけ** `.harness/checks.sh` を見直し、時間のかかる検査（目安: 数十秒以上）に、関係するパスを広めに取った `on "<パス…>"` を付ける（seed なので `update` では届かない。エージェントが行ってよい。人の確認は要らない）。テストが 1 本のコマンドにまとまっていて関係するパスを絞れない検査（`npm test` だけ、など）には付けない。付けたら `harness check --full` を一度回し、全部通ることを確かめる（これ以後、push の前に `--full` が求められる）。

## [1.8.0] - 2026-11-25

- 変更: **`harness check` の既定を「差分に関係する検査だけ」にした**（決定 0015）。`.harness/checks.sh` で `check on "<パス…>" "<表示名>" "<コマンド>"` と書いた検査は、push していないコミット・コミットしていない変更・追跡していない新しいファイルがそのパスに当たるときだけ回る（末尾 `/` はその下全部、`*.md` のようなグロブも可）。**`on` の無い検査は今までどおり毎回回る**ので、`on` を書くまでは挙動は変わらない。`.harness/checks.sh` 自体が変われば全部回す。上流（remote）が無いなど差分を求められないときも全部回す。全部回すのは `harness check --full`。
- 追加: **push の関門が、push する先端で `harness check --full` が通った記録を求める。** 普段の `check` で飛ばした検査が、上流に乗る前に必ず一度は回るようにするため。`--full`（または、結果として全部回った `check`）が全部通ると、検査した中身（追跡しているファイルのツリー）のハッシュを `.git/harness-check-passed` に記録する（git の中なのでコミットされない）。関門は push する先端のツリーと照らすので、検査の後に中身を変えずにコミットしても、コミットメッセージだけを直しても効く。中身を変えると効かなくなる。追跡していない新しいファイルがあるときは記録しない。フルの検査が長すぎるプロジェクトは `git config harness.pushRequiresCheck false` で外せる。
- 変更: 管理ブロック・`task-orchestrate` スキル・`docs/roles/implementer.md` の雛形の検査の指示を、`harness check`（差分）と push 前の `harness check --full` に揃えた（1.6.0 の `--fast` + `--only` の指示を置き換えた。`--only` はそのまま使える）。
- 回帰: `tests/check-runner.sh`（25 シナリオ）、`tests/push-gate.sh`（44 シナリオ）。このリポジトリの `checks.sh` には検査ごとの `on` を書いた（docs だけの変更なら CLI のシナリオは回らない）。
- **プロジェクト側で必要な作業**: `bash .harness/bin/harness update`（コミットに出るのは `.harness/manifest.json` と `AGENTS.md` の管理ブロック）。**これ以後の push の前に `bash .harness/bin/harness check --full` が要る**（通らないと push の関門が止める）。速くしたいプロジェクトは、重い検査に `on "<関係するパス>"` を書く（seed なので `update` では届かない。迷うパスは広めに書く。狭すぎると普段の check で飛ばすが、push 前の `--full` では必ず回る）。`docs/roles/implementer.md` を雛形のままにしているなら、手順 4 を雛形に合わせる。

## [1.7.0] - 2026-11-25

- 追加: **`harness check` が検査を並列に回せる**（決定 0015）。並列数は `--jobs N`（`auto` で CPU 数）、環境変数 `HARNESS_CHECK_JOBS`、`.harness/checks.sh` の先頭に書く `CHECK_JOBS=N` の順で決まる。**既定は 1（直列。今までどおり）。** 並列でも、各検査の出力はファイルに分けて受け、登録順にその見出しの下へ出すので、どれがなぜ落ちたかは直列と同じに読める。他の検査と同時に走らせられない検査（同じポートや固定のファイルを使うなど）は `check serial "<表示名>" "<コマンド>"` で登録すると、単独で走る。
- 追加: **同じ作業ツリーでフルの `check` が 2 つ同時に走らないようにした。** 後から来た方は、先の `check` が終わるまで待つ（取り合うと両方遅くなる。2026-11-24 に実際に起きた）。`--fast`（pre-commit）は待たない。持ち主のプロセスがもう無いロックは引き継ぐ。待たずに回すなら `HARNESS_CHECK_NO_LOCK=1`。
- 変更（このリポジトリ）: `tests/doctor.sh` を `DOCTOR_SHARD=i/n` で分割できるようにし、6 つに分けて並列に回す。回帰は `tests/check-runner.sh`（17 シナリオ）。
- **プロジェクト側で必要な作業**: `bash .harness/bin/harness update`（コミットに出るのは `.harness/manifest.json` と `AGENTS.md` の版の行）。並列にしたいプロジェクトは、検査が互いに干渉しない（同じポート・固定の一時ファイル・同じ DB を使わない）ことを確かめてから、`.harness/checks.sh` の先頭に `CHECK_JOBS=auto` を書く。干渉する検査は `check serial` にする（seed なので `update` では届かない）。

## [1.6.0] - 2026-11-25

- 追加: **`harness check --only '<表示名の一部>'`。** 表示名が拡張正規表現に合う検査だけを回す。作業の途中で、変更に関係する検査だけを確かめるため。`--fast` と併用すると両方に合うものだけ。
- 変更: **フルの `check` を回す場面を絞った**（決定 0015）。実装役は `--fast` と関係する検査（`--only`）だけを回し、フルは統括が判定で 1 回回す（`task-orchestrate` スキルの実装役への指示、`docs/roles/implementer.md` の雛形）。管理ブロックの「検証と報告」にも、途中は `--fast` / `--only`、フルは完了時に 1 回、と足した。検査の件数は減らない。2026-11-25 にこのリポジトリのフルの `check` が 29 分かかっていて、1 タスクでフルが数回走ると検査待ちだけで 1〜2 時間になっていた。
- 追加: **`--fast`（pre-commit）で 5 秒を超えた fast の検査を最後に NOTE で挙げる**（落とさない）。重い検査に `fast` が付くと、コミットのたびに待たされる（このリポジトリでは 1 秒 → 約 4.6 分になっていた。シナリオテスト一式から `fast` を外し、11 秒に戻した）。閾値は環境変数 `HARNESS_FAST_WARN_SEC` で変えられる。回帰は `tests/check-runner.sh`（7 シナリオ）。
- **プロジェクト側で必要な作業**: `bash .harness/bin/harness update`（コミットに出るのは `.harness/manifest.json` と `AGENTS.md` の管理ブロック）。コミット時に NOTE が出たら、挙がった検査の `fast` を `.harness/checks.sh` で外す（seed なので `update` では届かない。検査はフルで今までどおり走る）。`docs/roles/implementer.md` を雛形のままにしているプロジェクトは、手順 4 を雛形（`harness check --fast` と `--only`。フルは orchestrator）に合わせる（seed なので `update` では届かない。`task-orchestrate` スキルの指示は `update` で届く）。

## [1.5.0] - 2026-11-24

- 追加: **push の関門（`push-gate.sh`）が、claude.ai のリンクを含むコミットを push させない。** push していない範囲のコミットメッセージと差分の追加行に、claude.ai のセッション・Artifact・チャット・共有の URL（ID の文字が続くもの）があれば、`--stamp` は印を付けず、印があっても push を止める。1.4.0 の `Claude-Session:` のルールは文章だけで、導入先では何も止めていなかった。Artifact の公開先の URL もコミットメッセージに乗ることがある（2026-11-24）。`{uuid}` のような置き場の書き方と `Co-Authored-By:` は通す。管理ブロックの「やらないこと」も、セッションの URL だけでなく claude.ai のリンク全般にした。回帰は `tests/push-gate.sh` の P34〜P40（40 シナリオ）。
- **プロジェクト側で必要な作業**: `bash .harness/bin/harness update`（コミットに出るのは `.harness/manifest.json` と `AGENTS.md` の管理ブロック）。push していないコミットにリンクがあれば、関門のエラー文の手順で外す。push 済みのものは書き換えない。

## [1.4.0] - 2026-11-13

- 追加: **`AGENTS.md` の管理ブロックに「コミットメッセージに `Claude-Session:` の行（claude.ai のセッションの URL）を付けない」を足した。** これまではこのリポジトリ自身の `AGENTS.md` の固有欄（2026-10-17）にしか無く、導入先には配られていなかった。Claude Code で Remote Control を有効にすると、コミットの末尾にこの行を付けるよう指示されることがあり、導入先で実際に付いた（2026-11-13）。公開されうる履歴にセッションの ID が残るので、管理ブロックの「やらないこと」に入れて全導入先に効かせる。`Co-Authored-By:` は今までどおり付けてよい。
- **プロジェクト側で必要な作業**: `bash .harness/bin/harness update`（コミットに出るのは `.harness/manifest.json` と `AGENTS.md` の管理ブロック）。push していないコミットに `Claude-Session:` の行が既にあれば、push 前に書き換えて外す（`git rebase -i` で reword、または `git filter-branch --msg-filter "sed '/^Claude-Session:/d'"`）。プロジェクトの固有欄に同じルールを書いていたら、重複なので消してよい。

## [1.3.1] - 2026-10-17

- 修正: **「ハーネスを更新して」と頼まれても、source がこの PC の agent-harness の clone（`.harness/source.local`）だと、その clone が古いまま `update` して版が上がらなかった**（2026-10-17、別の PC で 1.2 のまま変わらなかった）。`harness` スキルの `update` の手順に、「先に source を確かめ、ローカルの clone ならその clone を `git pull --ff-only` してから `update` する」を足した。CLI の `update` 自体は、利用者の別のリポジトリを勝手に pull しない（遅れていれば 1.3.0 から警告を出す）。更新を頼まれたときのスキルなら、最新を取るのが頼んだ人の意図なので pull する。
- **プロジェクト側で必要な作業**: `bash .harness/bin/harness update`（スキルが新しくなる。gitignore 済みなので、コミットに出るのは `.harness/manifest.json` と `AGENTS.md` の版の行）。**source がローカルの clone の PC では、今回だけ先に手でその clone を `git pull` する**（古いスキルは pull しないため）。

## [1.3.0] - 2026-10-17

- 変更: **古い版からでも `harness update` だけで上がるようにした。** これまでは版ごとに追加の作業（配布物を追跡から外す、`settings.json` の古い項目を消す）があり、それをまとめた長い 1 行を使っていた。
  - **配布物の追跡を自動で外す**: 1.0.0 より前に導入してコミットされている配布物を、`update` / `install` が `git rm --cached` で index から外す（作業ツリーのファイルは残す）。外すのは `.gitignore` の管理ブロックに載せたハーネスの配布物だけで、`CLAUDE.md`・`AGENTS.md`・manifest は外さない。1.0.0〜1.2.1 は手順を案内するだけだった。外したことは stage されるので、update の変更と一緒にコミットする。
  - **廃止した settings の項目を消す**: 断片に `_retired`（以前の版で足し、今は配らない項目）を持たせ、マージのときにプロジェクトの `.claude/settings.json` から消す。今は 1.1.0 の `ask: Bash(git push *)` だけ。断片が足していない項目しか載せないので、プロジェクトが自分で書いた項目は消えない。
  - **source の clone が遅れていれば警告する**: source がローカルの clone（`.harness/source.local`）で、上流より遅れていれば `update` が言う（fetch はするが、pull はしない。利用者の別のリポジトリの作業ツリーは動かさない）。
  - 回帰は `tests/lockfile.sh`（L8 を自動で外す形に変え、L11・L12 を足した。12 シナリオ）。`doctor` の B13 の直し方も `harness update` にした。
- **プロジェクト側で必要な作業**: `bash .harness/bin/harness update` を回し、変わったもの（`.harness/manifest.json`・`AGENTS.md`・`.gitignore`・`.claude/settings.json`、1.0.0 より前からなら外した配布物）をコミットする。**0.11.1 以前で source が URL の PC だけ**、先に一度 `rm -rf ~/.cache/agent-harness` を実行する（古い CLI は新しい CLI に渡す前に古いキャッシュを読むので、新しいコードからは直せない。0.11.2 の節）。1.0.0 より前から上げたプロジェクトは、そのコミットを pull した他の clone で `harness install` を回す。

## [1.2.1] - 2026-10-17

- 修正: **push の関門（`push-gate.sh`）が、push ではないコマンドを止めていた。** 「`git` と `push` の文字がどこかにあり、展開（`$( )` など）もある」だけで止めていたので、`echo "未 push の件数: $(git rev-list ...)"` や、フックのファイルを書くコマンドまで止まった。展開で止めるのを、実際に push が見つかったコマンドだけにした。代わりに `git $(echo push)` のように git のサブコマンド自体が展開になっている形は、判定できないとして止める。回帰は `tests/push-gate.sh` の P32・P33（33 シナリオ）。
- **プロジェクト側で必要な作業**: `bash .harness/bin/harness update` で `.harness/scripts/push-gate.sh` が新しくなる（gitignore 済みなので、コミットに出るのは `.harness/manifest.json` と `AGENTS.md` の版の行だけ）。

## [1.2.0] - 2026-10-16

- 変更: **push の前に 1 回だけレビューし、レビュー済みの印が無い push を PreToolUse hook（`.harness/scripts/push-gate.sh`）で止める**（[決定 0014](docs/decisions/0014-push-gate-checks-security-review.md)）。1.1.0 の `permissions.ask: Bash(git push *)` は、2026-10-16 の実機（auto モード）で確認が出なかった（規則は `/permissions` に表示されており、コマンドは `git push --dry-run` だった）ので外した。
  - 流れ: push を頼まれたら、push していない範囲（`git log --branches --not --remotes`）をまとめてセキュリティの観点でレビューする → 問題なしなら `bash .harness/scripts/push-gate.sh --stamp` で印を付けて push する → 問題があれば直し、push していないコミットを書き換えてからレビューし直す。印は `.git/harness-push-reviewed`（コミットされない）に、push していないコミットを持つブランチ・タグの先端を記録する。先端が変われば（コミットを足した、書き換えた）印は効かなくなる。
  - hook が止めるもの: 印の無い先端がある push / コミットを作る・取り込む操作（commit / merge / rebase / pull など）と push が同じコマンド（hook は実行前に走るので、そのコミットを照らせない）/ 展開・`eval`・`xargs`・`sh -c`・`--git-dir`・`GIT_DIR=` を通した push、シェルを通す git の alias。push 先は `cd` / `pushd` / `git -C` を追って決め、HEAD だけでなくローカルのすべてのブランチとタグを見る。すべてが `--dry-run` の push は通す。ヒアドキュメントの中の文字はコマンドとして見ない。止めても人は `! git push` で通せる。
  - `AGENTS.md` の管理ブロックの「やらないこと」を「push 済みの履歴の書き換え」に改め、**push していないコミットは書き換えてよい**とした（push 前のレビューで直すため）。
  - push 前のレビュー（2026-10-16）の指摘を受けて、detached HEAD のコミット、ヒアストリング、閉じの無い `<<EOF`、コメントの `-n`、`git -C` の後ろが空（無限ループで timeout になり素通りする）、`git subtree push`、`git -c alias.*`、`export GIT_DIR`、hook に渡される作業ディレクトリ（`cwd`）も扱うようにした。未 push の判定は `rev-list` 1 回で行う（タグの多いリポジトリで timeout を超えないように）。
  - 回帰は `tests/push-gate.sh`（31 シナリオ。jq が無い経路を含む）。`tests/lockfile.sh` の L1 で、init が hook を配り `.claude/settings.json` の PreToolUse に入ることを確かめる。
  - 断片から `permissions.ask` を外した。
- **プロジェクト側で必要な作業**: `bash .harness/bin/harness update` で `.harness/scripts/push-gate.sh` が入り（gitignore 済み）、`.claude/settings.json` の PreToolUse に hook が足される。その変更と `.harness/manifest.json`・`AGENTS.md` をコミットする。**1.1.0 を入れたプロジェクトは、`.claude/settings.json` の `permissions.ask` に残った `Bash(git push *)` を手で消す**（マージは断片の項目を足すだけで、消さない）。security-guidance プラグインの commit ごとのレビューと二重になるので、止めたい PC では `~/.claude/settings.json` の `env` に `"ENABLE_COMMIT_REVIEW": "0"` を足す（PC ごとの設定。コミットしない）。

## [1.1.0] - 2026-10-16

- **（1.2.0 で置き換えた。この `ask` は 2026-10-16 の実機の auto モードで確認が出なかった。決定 0014）**
- 追加: **`git push` の前に必ず人の確認を挟む。** Claude アダプタの settings 断片に `permissions.ask: ["Bash(git push *)"]` を足し、`init` / `update` / `install` が `.claude/settings.json` にマージする（これまで deny だけを扱っていたマージ処理を ask にも広げた。プロジェクトが書いた ask の項目は残す）。commit 時のセキュリティレビューの結果を見る前に push してしまうのを防ぐ（2026-10-16、commit と push を 1 つのコマンドで続けて実行し、レビューの結果が push の後に届いた）。Claude Code は `&&` などでつないだコマンドも 1 つずつ照合するので、`git commit ... && git push` でも push の手前で止まる。auto モードでも確認が出る（確認日と限界は `harness/adapters/claude/README.md`）。`tests/lockfile.sh` の L1 で、init 後の `.claude/settings.json` に入ることを確かめる。
- **プロジェクト側で必要な作業**: `bash .harness/bin/harness update` で `.claude/settings.json` に ask が足されるので、その変更と `.harness/manifest.json` をコミットする。以後、Claude Code が push するときは毎回確認が出る。`node` が無い環境では自動マージされないので、`.harness/adapters/claude.settings.fragment.json` の `permissions.ask` を手で反映する。Codex には同じ仕組みが無い（Codex の deny hook は push --force などの破壊的な操作だけを止める）。

## [1.0.0] - 2026-10-16

- **変更（major）: lockfile 方式。導入先には配った物をコミットさせない**（[決定 0013](docs/decisions/0013-contain-payload-leaks.md)、計画 `docs/plans/active/payload-containment.md`）。配った物に固有情報が混入すると、導入先でコミットされて配った数だけ他人の履歴に残り、こちらからは消せない（2026-10-16 に実際に起きた）。npm の `package-lock.json` と `node_modules` と同じ関係にする。
  - コミットするのは `.harness/manifest.json`・seed（`docs/`、`.harness/checks.sh`）・`AGENTS.md`・`CLAUDE.md`・`.claude/settings.json`・`.gitignore` だけ。それ以外の配布物（CLI の同梱コピー、スクリプト、スキル、役割ファイル、`.githooks/pre-commit`、`.codex/hooks.json`）は `init` / `update` / `install` が `.gitignore` の管理ブロック（`# >>> agent-harness managed ...` 〜 `# <<< agent-harness managed`）に 1 ファイルずつ載せる。ブロックは毎回作り直すので、配らなくなったファイルの行も消える。ブロックの外は触らない。
  - manifest に `source_commit`（配った source のコミット）を記録する。`update` が書き換える（版を上げる）。
  - 新しいサブコマンド **`harness install`**: manifest の `source_commit` の版を source から取り出し（`git archive`）、その版の CLI で配る。manifest は変えない（`npm ci` に当たる）。source が先に進んでいても固定した版が入る。固定したコミットが source に無い（履歴を作り直したなど）ときは、何も書かずに止まって `update` を案内する。黙って最新を入れない。
  - この作業ツリーに入っている版を `.harness/installed`（gitignore）に記録し、manifest の `source_commit` とずれていれば `status`・SessionStart・`doctor` が `harness install` を案内する（他の人が版を上げた manifest を pull した後など）。
  - clone 直後（配布物が無い）は、`check` / `gc` / `doctor` が「`harness install` を回す」と案内する。コミットされる `.claude/settings.json` の SessionStart フックも、スクリプトが無ければ黙らずに同じ案内を出す（`harness` が PATH に無いときの curl での取り方も出す）。
  - `doctor` に B13 を足した: manifest に `source_commit` が無い（1.0.0 より前の形式）/ `.gitignore` の管理ブロックが無い / この作業ツリーの版が固定とずれている / 配布物がまだ git に追跡されている、をそれぞれ WARN で報告する。managed ファイルの欠落（B4）の直し方は `harness install` にした。
  - `AGENTS.md` の管理ブロックの「開始時」に、スキルや `.harness/scripts/` が無ければ `harness install` を回す、を足した（Codex には SessionStart の案内が無いため）。
  - `.gitignore` の管理ブロックは、行末の CR を外して探す（Windows の `core.autocrlf` で CRLF になってもブロックがダブらない）。
  - 回帰は `tests/lockfile.sh`（10 シナリオ: コミットされる物、clone 直後の install、source が進んでも固定の版、update で版を上げる、pull 後の版ずれ、固定コミットが無い、古い manifest、配布物をコミット済みの導入先の移行、clone 直後の案内、CRLF の `.gitignore`）。`tests/githooks.sh` は、`.githooks/pre-commit` が無視されている形（lockfile 方式）も受け付けるようにした。
- **プロジェクト側で必要な作業**（1 回だけ。source が URL の PC では、0.11.2 の作業＝ `rm -rf ~/.cache/agent-harness` を先に済ませておく）:
  1. `bash .harness/bin/harness update` を回す。manifest に `source_commit` が入り、`.gitignore` に管理ブロックが足される。
  2. 出力に「ハーネスが配った物のうち N 件がまだ git に追跡されている」と出るので、そこに表示される `git rm -q --cached -- ...` を実行する（作業ツリーのファイルは消えない。index から外すだけ）。
  3. `.harness/manifest.json`・`.gitignore`・`AGENTS.md`（管理ブロックの版の行）と、2 で外した分をまとめてコミットする。`bash .harness/bin/harness doctor` で B13 が OK になることを確かめる。
  4. 他の PC・他の人は、pull した後に一度 `harness install` を回す（pull で配布物が作業ツリーから消えるため。`harness` が PATH に無ければ `bash <(curl -fsSL https://raw.githubusercontent.com/takumifukasawa/agent-harness/main/bin/harness) install`）。`self-install` で PATH に置いた `harness` が 1.0.0 より前だと `install` を知らない（`unknown command`）ので、その PC では curl の方を使うか、install 後に `bash .harness/bin/harness self-install` で置き直す。
  - 以後、版を上げるときにコミットに出るのは `.harness/manifest.json` だけになる。Codex を使う PC では、`.codex/hooks.json` の中身は変えていないので hook の信頼はそのまま効く想定（効かなくなっていれば `doctor` が WARN を出すので、`codex` の `/hooks` で信頼し直す）。
  - 過去にコミットされた配布物は、そのリポジトリの履歴には残る（この版で消えるのは今後の分）。

## [0.11.2] - 2026-10-16

- 修正: **source が URL のとき、source のリポジトリの履歴が作り直されると、`init` / `update` が古い版を黙って配っていた。** URL の source は手元のキャッシュ（`~/.cache/agent-harness/`）に clone して使うが、更新を `git pull --ff-only` で取り込み、失敗を `|| true` で握りつぶしていた。履歴を作り直した source とはつながらないので pull が必ず失敗し、キャッシュに残った古いコミットの中身がそのまま配られた（2026-10-16、このリポジトリを 1 コミットに作り直した後に、作り直す前の版が入ることを確認した）。キャッシュはハーネスの持ち物なので、fetch した `origin/<ブランチ>` にローカルのブランチを強制的に合わせる形にした（タグやコミットを `--ref` に指定したときはその版）。合わせられないときは黙らずに止まり、キャッシュを消す直し方を出す。回帰は `tests/source-cache.sh`（fast-forward できる更新・作り直された履歴・`--ref` のブランチとタグ・存在しない ref の 5 シナリオ。旧実装では作り直しの 2 件が落ちることを確認してから直した）。
- **プロジェクト側で必要な作業**: **source が URL のプロジェクトは、`update` の前に各 PC で一度だけ `rm -rf ~/.cache/agent-harness` を実行する。** `update` は最初に手元の古い CLI で source を取りにいくので、古い CLI のままだとこの修正が効く前に古いキャッシュを使ってしまう。そのうえで `bash .harness/bin/harness update` を回し、managed のファイルが新しくなったことを確かめてコミットする。source がローカルのパス（`.harness/source.local`）のプロジェクトは、その clone を `git pull` してから `update` すればよい（キャッシュは使わない）。

## [0.11.1] - 2026-10-15

- 修正（[issue #1](https://github.com/takumifukasawa/agent-harness/issues/1)）: **Codex の標準 deny hook（`.harness/scripts/codex-deny.sh`）が、書き方を変えただけの同じ操作を素通りさせていた。** 判定が `" $cmd "` への文字列の部分一致だったため、空白 2 つ・タブ（`git  push --force`）、区切りの直後（`cd x&&git push --force`、`;git reset --hard`）、`git` の直後のグローバルオプション（`git -c k=v push -f`、`git -C path reset --hard`）、force の別表記（`git push origin +main`、`git push -uf`）、`git branch -d -f` / `--force --delete` が止まらなかった。導入先プロジェクト（harness 0.11.0）の commit / push 時の自動セキュリティレビューで指摘された。
  - 判定の前に正規化する: 行継続を空白に、クォートと `\` を消し、`; & | ( ) { }` とバッククォート・改行をコマンドの区切りに、タブと `< >` を空白にする。そのうえで各コマンドを語に分け、`git` / `gh` の語（先頭に限らない。`sudo git` / `FOO=1 git` / `bash -c 'git ...'` も拾う）の後ろを見る。
  - `git` の直後のグローバルオプションを読み飛ばしてから subcommand を見る（`-c` `-C` `--git-dir` `--work-tree` `--namespace` などは値を 1 語取る）。
  - push の force に `+<refspec>`、短いオプションの連結（`-uf`）、`--force=*` / `--force-if-includes` を加えた。`--force-with-lease` は従来どおり止める。
  - branch は「`-D`、または削除（`-d` / `--delete`）と force（`-f` / `--force`）の組み合わせ」を並び・連結（`-df`）を問わず止める。`git branch -d`（マージ済みの削除）と `git branch -f`（付け替え）だけなら通す。
  - jq が無い経路（sed で抜く）で JSON のエスケープ（`\"` `\\` `\n` `\t` `\uXXXX`）を解いてから判定する。`command` が配列（`["bash","-lc","..."]`）で来ても見る。
  - **取り出せなかったときは従来どおり素通り（fail-open。[決定 0009](docs/decisions/0009-codex-deny-via-pretooluse-hook.md)）だが、`command` を持つ入力なら stderr に 1 行残す**（黙って通さない）。`command` を持たない道具（`apply_patch` など）では何も言わない。
  - クォートの中身もコマンドとして見るので、`git commit -m "... git push -f ..."` のようにメッセージに書いただけでも止まる（止めすぎの側に倒した。以前の部分一致も同じだった）。
  - 回帰は `tests/codex.sh` に、issue の例を含む書き換え 32 通り（jq の有無の両方）、止めすぎていないことの確認 14 通り、JSON エスケープ、配列、取り出し失敗の扱いを足した（19 → 121 件）。旧実装に当てると 62 件が落ちることを確認してから直した。`tests/lint-bash-compat.sh` の対象に `harness/adapters/*/*.sh` を加えた（`codex-deny.sh` の正本が対象外だった）。
- **プロジェクト側で必要な作業**: Codex を使うプロジェクト（`--agents codex`）は `bash .harness/bin/harness update` で `.harness/scripts/codex-deny.sh` が新しくなる。`.codex/hooks.json`（hook 定義）は変えていないので、Codex の hook の信頼（hook 定義のハッシュで記録される。`harness/adapters/codex/README.md`）はそのまま効く想定（実機の Codex では未確認。効かなくなっていれば `harness doctor` が WARN で知らせるので、`codex` の `/hooks` で信頼し直す）。Claude だけのプロジェクトは変化なし。

## [0.11.0] - 2026-10-07

- 追加（[決定 0012](docs/decisions/0012-tests-for-every-change-without-asking.md)）: `task-orchestrate` を使わない小さいタスクでもテストと検証が効くようにした。
  - `AGENTS.md` の管理ブロック「検証と報告」に 1 行: **振る舞いを変えたらテストを足す（バグ修正は再現テストから）。テスト基盤が無い・書けないときは足さずに完了報告へ理由を 1 行書く。確認は求めない。**（`AGENTS.core.md` は 59 → 60 行。検査の上限ちょうど）
  - `harness check` の最後に、seed 以外の検査（プロダクトの検査）が 0 件なら **NOTE: プロダクトの検査が 0 件。この pass は何も保証しない** と登録方法を出す。FAIL にはしない（exit code は変わらない）。`--fast`（pre-commit）では出さない。seed の検査は表示名（`docs index exists` / `doctor: FAIL 0`）で見分ける。
  - `task-orchestrate` の「seed 直後の `checks.sh` は docs の存在確認 1 件しか無い」（決定 0005 以降は 2 件で、既に古かった）を「プロダクトの検査が 0 件（`harness check` が NOTE を出す）」に直した。
- **プロジェクト側で必要な作業**: `bash .harness/bin/harness update` で `AGENTS.md` の管理ブロックと `check.sh` が新しくなる。その後 `harness check` に NOTE が出たら、テスト・lint・型検査など「緑なら完了」と言えるコマンドを `.harness/checks.sh` に登録する（seed なので `update` は触らない）。seed の検査の表示名を書き換えているプロジェクトでは、NOTE の判定がずれる（書き換えた seed の検査をプロダクトの検査と数える）。

## [0.10.2] - 2026-09-29

- 修正: `AGENTS.md` の管理ブロックの「地図」が、表の場所（`docs/spec/` など）を絶対の置き場のように読めていた。既に別の場所に仕様がある既存プロジェクト（例: `docs/GAME.md`）では、エージェントが毎セッション「ハーネスの流儀は `docs/spec/` だが、この repo では…」と両方に義理立てする言い方になり、置き場を変える提案を繰り返していた（2026-09-29 に実プロジェクトで観測）。ハーネスの一番上のルールは「まず `docs/README.md` の索引を読む」なので、表の直後に **「表の場所は雛形の既定。プロジェクトが別の場所を使うなら索引にそう書く。索引が正で、索引にある限り流儀違いとは扱わず、置き場を変える提案もしない」** の 1 行を足した（`AGENTS.core.md` は 58 → 59 行。60 行の検査内）。docs 索引の雛形（`docs-template/README.md`）と spec 索引の雛形（`docs-template/spec/README.md`）にも同じ趣旨を 1 行ずつ足した。
- **プロジェクト側で必要な作業**: `bash .harness/bin/harness update` で `AGENTS.md` の管理ブロックが新しい文言に戻る。**`docs/README.md` と `docs/spec/README.md` は seed（プロジェクトの資産）なので `update` は触らない**。文言が欲しければ雛形から手で写す。既に別の場所に仕様があるプロジェクトは、一回だけ `docs/README.md` にその doc の行を足し、`docs/spec/README.md` の表からもリンクする（例: `../GAME.md`）。移動は不要。

## [0.10.1] - 2026-09-29

- 修正（[決定 0011](docs/decisions/0011-generated-agents-do-not-pin-model.md)）: `.claude/agents/<role>.md` の生成時に frontmatter へ書いていた `model: inherit` を**書かなくした**。Claude Code では frontmatter の `model` がユーザーのサブエージェント既定（`CLAUDE_CODE_SUBAGENT_MODEL`）より優先され、`inherit` は「親（統括）と同じモデル」の意味なので、統括を上位モデルで動かしていると implementer / reviewer も上位で走っていた（2026-09-29 に実機確認: 統括 Fable 5.1・既定 opus の環境で、`model: inherit` の implementer は Fable 5.1、無指定の汎用エージェントは Opus 5.5 で起動）。`docs/roles/reviewer.md` の「モデルは既定で下位で足りる」と `docs/learnings.md`（2026-09-18: 上位モデルのレビュアーを並列起動するとレート上限に当たる）に反する既定だった。`model` を書かなければ Claude Code はサブエージェント既定を使い、統括が `stages.json` の `model` を起動時に渡せばそれが勝つ（公式 docs の Model resolution order: 起動時の指定 > frontmatter > `CLAUDE_CODE_SUBAGENT_MODEL` > メインのモデル。起動時の `model` 指定が勝つことは実機確認済み。**省略時の挙動は同じセッション内で定義の再読み込みが効かず未確認**。新しいセッションで確認する）。あわせて `task-orchestrate` の `model` 欄と `stages.json` 雛形の説明を「`inherit` = 起動時に指定しない（Claude Code ではサブエージェント既定）」に正し、`harness/adapters/claude/README.md` の生成物の行を更新した。
- **プロジェクト側で必要な作業**: `bash .harness/bin/harness update` で `.claude/agents/implementer.md` / `reviewer.md` が再生成される（生成物は正本に戻されるので、手で直していても上書きされる）。**サブエージェントを統括と同じモデルで動かしたいプロジェクトは、`~/.claude/settings.json` の `env.CLAUDE_CODE_SUBAGENT_MODEL` をそのモデルにするか、統括が起動時に `model` を明示する。** 何も設定していなければ Claude Code の既定モデルで走る。Codex 側の挙動は変わらない（`codex exec --model` の指定は従来どおり）。

## [0.10.0] - 2026-09-28

- 追加（T04 / [決定 0010](docs/decisions/0010-stop-building-plumbing.md) 再開の 1 項目）: `harness gc` が新しい項目 13 として、**`docs/spec/*.md` があるのに `docs/spec/README.md`（spec の索引）の表に行が無い**ことを検出するようになった。[決定 0010](docs/decisions/0010-stop-building-plumbing.md) は「`gc` の項目追加は打ち止め、再開は同じ腐りを 2 回踏んだとき」としていたが、2026-09-28 に `task-timing` と `timing-anywhere` の最終レビューで「新しく作った spec の案内を索引に書き戻し忘れる」を 2 回踏んだため、**この 1 項目だけ**再開する（打ち止め自体は継続）。作法は既存の項目 3（`docs/` 直下の `.md` が索引に無い）に揃えた: 索引ファイル自身（`docs/spec/README.md`）は対象外、`grep -qF "($rel"` で行の有無を見る。項目 3 と違うのは、**`docs/spec/README.md` が無い、または表の体をなしていない（区切り行 `|---|` が無い）プロジェクトでは何も言わない**こと（`docs/README.md` は項目 3 で必須の索引として無ければ ERR にしているが、`docs/spec/README.md` は配布先が表形式の索引を持つとは限らない任意の運用なので沈黙を選んだ）。回帰は `tests/gc.sh` の G34〜G39（検出・全件掲載時の非検出・索引自身の除外・表が無い場合の非検出・索引ファイル自体が無い場合の非検出・`docs/spec/` 自体が無い場合の非検出。33→39）。判定を無効化すると G34 が実際に FAIL することを確認した。実機で確認: このリポジトリ自身は 2026-09-28 に索引を手で揃えたばかりで、`update` 後の `gc` に新しい WARN は出ない。
- **プロジェクト側で必要な作業**: `bash .harness/bin/harness update` で `.harness/scripts/gc.sh` が更新される。**`docs/spec/` 配下に `.md` があり、`docs/spec/README.md` が表形式の索引を持つプロジェクトでは、`update` 後の `gc` が「索引に行が無い」spec を新たに WARN として報告するようになる（意図した動作）**。直し方は `docs/spec/README.md` の表に行を足すこと（`gc` 自体は検出のみで自動修正はしない）。`docs/spec/README.md` が無い、または表を持たないプロジェクトでは挙動は変わらない（引き続き何も言わない）。
- 修正（テストのみ / tech-debt #19）: **`tests/eta.sh` の一部シナリオ（ETA6/7/11/24/25/25b 等）が時間依存で稀に落ちる（flaky）のを直した。** `ago_iso()`（「N 秒前」の ISO8601 時刻を組み立てるテスト用ヘルパー）が呼ばれるたびに `date +%s` を叩いており、同じ setup 関数内で 2 回以上呼んで差分（例: 30 分前と 24 分前の差が 6 分になる）を期待値と比べるシナリオで、2 回の呼び出しの間に実時刻の秒が 1 つ進むと実際の差が期待値より 1 秒大きくなり、`--json` の `"min_seconds": 360` のような厳密一致が落ちていた（実測: T05 のコミット時に pre-commit 内で ETA25 が 1 回落ちた）。**期待値に許容（±1 秒等）を持たせるのではなく**、基準時刻（`NOW_EPOCH`）をシナリオごとに 1 回だけ取って共有する方式に変えた（`scenario()` が setup 呼び出しの直前に取り、`ago_iso()` はそれを引くだけにした）。同じシナリオ内の `ago_iso` 呼び出し同士の差は秒境界をまたいでも常に厳密に一致するため、判定は一切弱めていない（むしろ以前より決定的になった）。「現在時刻との差」を見るシナリオ（実行中タスクの経過分など）は、実装側が実際の `date +%s` を都度読んで計算する設計なので影響を受けない。**`tests/task-timing.sh` に同種の時間依存は無い**（時刻の妥当性のみを確認し、date 演算による差分の期待値は元々使っていない）。既存 92 シナリオ（`gc.sh` 33 / `task-timing.sh` 16 / `eta.sh` 43）は意味を変えずに全件 pass のまま。利用者の挙動（`bin/harness` 本体）への影響は無い。回帰は `tests/eta.sh` 自身（`bash tests/eta.sh` を 20 回連続で pass することを確認。詳細は `.harness/state/reports/debt-19.md`）。
- **プロジェクト側で必要な作業**: 無し（テストのみの変更で、配布物 `bin/harness` は変わらない）。
- **仕様変更**（T01 / spec `docs/spec/timing-anywhere.md` A1〜A4）: **`harness task start <id>` / `harness task done <id>` は、`.harness/state/` が無くても記録を始められるようになった。** これまでは `.harness/state/` または `.harness/state/stages.json` が無いと `exit 1` で拒否していた（`require_stages_file`）。`harness task start/done` と `harness eta` を作った翌日、負債 #19（tech-debt #19）を「1 タスクで終わるから」と `task-orchestrate` を始めず `.harness/state/` を作らずに返済したところ、記録が取れず `harness eta` が使えなかった（`docs/spec/timing-anywhere.md` 冒頭の実例）。計画を立てない小さな作業でも記録だけは取れるべき、という判断で、書く側の `harness task` に限って **無ければ最小 state（`tasks: []` / `timings: []`）を自動で作る**ようにした（新関数 `ensure_task_state`）。**作ったことは黙らない**: `.harness/state が無かったので作った` / `stages.json が無かったので作った` と `docs/spec/timing-anywhere.md A1` への参照つきで出力する（`no-silent-failures` の精神は「黙って失敗しない」だけでなく「黙って動作を変えない」にも及ぶという解釈）。**`.harness/state/` 自体が無い場合と、ディレクトリはあるが `stages.json` だけが無い場合を区別しなかった**（どちらも「まだこの題材の記録を始めていない」という同じ状態と見なし、両方とも自動で作る側に倒した。判断理由は `bin/harness` の `ensure_task_state` 直上のコメントと `.harness/state/reports/T01.md` に書いた）。**`stages.json` が存在するのに読めない・想定した形式でない場合（例: 1 行目が `{` で始まらない）は、引き続き `exit 1` で拒否する**（弱めていない。既存の `timings_ensure_block` の検査にそのまま委ねた）。`harness eta`（読む側）は変えていない——記録が無いところを読んでも仕方が無いので、state を自動で作る理由が無い（`eta` が `tasks` の無い記録で何を出すかは別タスクで扱う）。実装の過程で「`timings` を最後のキーとして新規作成すると、次の `harness task start` が timings ブロックを差し替えた瞬間にトレーリングカンマで JSON が壊れる」バグを実機で踏んで直した（`timings_render_block`/`timings_splice` は「`timings` の後ろに必ず他のキーが続く」前提で閉じ `]` の直後に常にコンマを打つため。`timings` を先頭、`tasks` を最後に置く順序で回避）。回帰は `tests/task-timing.sh` の TT4/TT5 を「`exit 1`」から「黙って作って記録を始める」に書き換え（**旧仕様の意図的な変更**である理由をテストのコメントに残した）、TT17（`stages.json` が存在するのに読めない形式なら引き続き `exit 1`）・TT18（`tasks` が空のまま `timings` だけで start/done できる。A3）を追加した（16→18 シナリオ）。**新旧どちらの実装でも壊すと実際に落ちることを確認済み**: 旧 `bin/harness`（`require_stages_file` のみ）に新テストを当てると TT4/TT5/TT18 が期待どおり `FAIL` になり、`timings` のキー順を元（`tasks` を先に）に戻すと TT4/TT5/TT18 が JSON 壊れで `FAIL` になることを確認した（詳細は `.harness/state/reports/T01.md`）。既存の `gc.sh` 33 / `eta.sh` 43 シナリオと `task-timing.sh` の他 14 シナリオは無変更で全件 pass のまま。
- **プロジェクト側で必要な作業**: `bash .harness/bin/harness update` で `.harness/bin/harness` が更新される。**挙動が変わる**: これまで `.harness/state/` や `stages.json` が無いと `harness task start/done` が `exit 1` していたプロジェクトでは、`update` 後は同じ状況で成功するようになる（最小 state が自動生成され、その旨が出力される）。既存の `.harness/state/stages.json` を持つプロジェクトへの影響は無い。`harness eta` の挙動は変えていない（引き続き `.harness/state/stages.json` が無ければ `exit 1`）。
- **機能追加**（T02 / spec `docs/spec/timing-anywhere.md` B1〜B4, C1〜C2）: **`harness eta` が `tasks` の無い記録（`phase: no_tasks`）でも役に立つようになった。** これまでは `tasks` が空だと `harness eta: 不明（stages.json に tasks が無い）` と言うだけで終わり、`timings` 自体に乗っている実績（計画を立てない小さな作業を `harness task start/done` だけで記録した場合。T01/spec 冒頭の実例）を一切見ていなかった。**進捗（N/M）は分母が無いので出せないと正直に言う**のは変えていない（B2。数字を捏造しない）。そのうえで `timings` を直接読み、**完了した記録の件数・最小/最大/平均所要時間**（B1。テキストは `記録 N 件（min〜max 分、平均 avg 分）`、`--json` は新フィールド `records: {known, count, min_seconds, max_seconds, avg_seconds}`）と、**実行中（`done_at` が null）の記録それぞれの経過時間**（B3。テキストは `実行中: <id>（HH:MM 開始、X経過）`、`--json` は新フィールド `running_records: [{id, elapsed_seconds}, ...]`）を出すようにした。両方とも `phase: no_tasks` のときだけ追加される（他の phase では既存の `task_duration` 等が同じ役目を果たすので出さない）。`started_at` が無い・日付として解釈できない・`done_at` が `started_at` より前、といった書式の問題は「記録が無い」ではなく「読めない」ので、既存の `timings_parse_warnings`（B6 と同じ仕組み）に回し、`records`/`running_records` を汚染しない。**判断**: `cmd_eta` の `require_stages_file`（`.harness/state/` や `stages.json` が無ければ `exit 1`）は維持した——「読む側は state を作らない」という T01 からの方針を踏襲し、読んでも実績が無いところに state を新規作成する理由が無いと判断した（詳細・再検討の余地は `.harness/state/reports/T02.md`）。**あわせて `harness/skills/task-orchestrate/SKILL.md`（§5）と `harness/skills/harness/SKILL.md`（サブコマンド表）に「`harness task start/done` は `task-orchestrate` を使っていない単発の作業でも単独で使える」と明記した**（C1/C2）。今回の spec が生まれた原因の一つが「スキルが `task-orchestrate` の文脈でしか `harness task` を説明しておらず、計画を立てない小さな作業では使われなかった」ことだったため。回帰は `tests/eta.sh` に ETA4d・ETA28〜ETA31（各 text/json、計 9 シナリオ）を追加（43→52）。**旧実装（`no_tasks` で「不明」とだけ言う版）に戻すと追加した 9 シナリオが実際に FAIL することを確認**した上で新実装に戻した（詳細は `.harness/state/reports/T02.md`）。既存の `gc.sh` 33 / `task-timing.sh` 18 シナリオと `eta.sh` の他 43 シナリオは無変更で全件 pass のまま。
- **プロジェクト側で必要な作業**: `bash .harness/bin/harness update` で `.harness/bin/harness` と `harness`/`task-orchestrate` スキルが更新される。判定の意味は変えていない（`tasks` が空の `stages.json` に対する `harness eta` の出力が増えるだけで、既存の phase 判定・進捗数・JSON の既存フィールドは変わらない）。
- **修正**（T03 / spec `docs/spec/timing-anywhere.md`。レビュー指摘: `.harness/state/reports/review-effectiveness.md` #1〜#4、`review-spec.md` #3）: **`harness task start <id>` / `harness task done <id>` が、キーが 1 つも無い `stages.json`（`"{\n}\n"`）に対して `exit 0` のままトレーリングカンマ付きの壊れた JSON を書いていたバグを直した。** 「`timings` の後ろには必ず他のキーが続く（＝閉じ `]` の直後には常にカンマが要る）」という前提が、この 3 日で 4 回目の落とし穴になっていた（T02 で読み取り側・書き込み側それぞれが 1 行空配列を誤読/破壊、T01 で最小 state のキー順で破壊、そして今回はキー 0 個の `{}` で破壊）。以前はこの「カンマを打つか」の判断が `timings_ensure_block`（新規挿入時）と `timings_render_block`（レンダリング時）の 2 箇所に分散しており、どちらか片方を直しても対症療法にしかならなかった。**この 2 関数と `timings_splice` を統合した新関数 `timings_write_block` に、判断を 1 箇所へ集約した**: マーカー行を一旦挿入し（既存の timings ブロックがあれば丸ごとマーカーに置き換え、無ければ先頭 `{` の直後に挿入）、マーカーの次の行が（空白を除いて）`}` だけかどうかを実物の stages.json から判定してから `timings_render_block`（もう自分では判断しない。呼び出し元から渡された `,`/`""` をそのまま使うだけ）にブロックを描画させる。この判断はブロックの位置や既存有無に関わらず同じ 1 つのロジックで行われるため、対象を問わず直る。あわせて `ensure_task_state` の最小 state のキー順（旧: `timings` を先・`tasks` を後に固定していた回避策）も、この一般修正で不要になったため自然な順（`tasks` が先）に戻した。**既にこのバグで壊れた `stages.json` を持つプロジェクトへの対処**: 今回の修正は「`timings` ブロックをどこにあっても丸ごと検出して差し替える」ため、壊れた形（`"timings": [...],` の直後が `}` だけ、というトレーリングカンマ）を持つファイルに対して `bash .harness/bin/harness update` を適用したあとに `harness task start <id>` か `harness task done <id>` を（どの id でもよい）1 回実行するだけで、`timings` ブロックが新しいロジックで丸ごと書き直され、この既知の壊れ方は自動的に直る（実機で確認済み。詳細は `.harness/state/reports/T03.md`）。実行後は `node -e 'JSON.parse(require("fs").readFileSync(".harness/state/stages.json","utf8"))'`（または `python3 -c "import json; json.load(open('.harness/state/stages.json'))"`）で妥当性を必ず確認すること。それでも直らない場合（このバグ以外の要因で壊れている場合）は、ファイルを手で開いてトレーリングカンマを取り除くか、`.harness/backup/`（`harness update` が作る）から復元する。**あわせて回帰の穴を 4 件塞いだ**: (1) `harness eta` の `phase: no_tasks` 経路にあった 3 つの防御（`started_at` 欠落・解釈不能・`done_before_start`）は、無効化しても `tests/eta.sh` 52/52 が green のままだった（特に `done_before_start` の無効化は負の所要時間がそのまま `records.min_seconds` 等に混入する。実測: `-3600`）。`tests/eta.sh` に ETA21/22/24（tasks 版）の no_tasks 版として ETA32〜ETA34（各 text/json）を追加し、3 つとも実際に検出することを確認した。(2) `--json` の `records`/`running_records` は一度も `JSON.parse` されておらず、末尾要素にも常にカンマを打つ 1 行の書き換えで実際に無効な JSON を生成しても既存の regex ベースの ETA28b〜31b は検出しなかった。既存 ETA14 の node 検証パターンを `assert_valid_json_if_node` として切り出し、ETA28b〜31b と新規 ETA32b〜35b（ETA35/35b は `running_records` が複数件のケースを初めて追加）に適用し、実際にこの書き換えで検出できることを確認した。(3) `tests/task-timing.sh` の TT4 は正規表現が緩く（`\.harness/state.*が無かったので作った`）、TT5 用メッセージにも部分一致してしまい、2 つの info メッセージ（ディレクトリ用/ファイル用）を入れ替えるバグを TT4 単体では検出できなかった（TT5 は検出するので非対称だった）。正規表現を `\.harness/state が無かったので作った`（間に `/stages.json` を挟まない）へ厳格化し、`expect_not_out 'stages\.json'` も追加。実際に 2 つのメッセージを入れ替えて TT4 が検出することを確認した。(4) `tests/eta.sh` 冒頭の対象仕様コメントに `docs/spec/timing-anywhere.md` が抜けていた（姉妹ファイル `tests/task-timing.sh` は併記済み）ので追記した。**新規追加した TT19（キー 0 個の `stages.json` への回帰）を含め、いずれの修正も実装を戻すと実際に検出できることを確認済み**（詳細・出力は `.harness/state/reports/T03.md`）。既存シナリオは全件 pass のまま（`gc.sh` 33 / `task-timing.sh` 18→19 / `eta.sh` 52→60）。
- **プロジェクト側で必要な作業**: `bash .harness/bin/harness update` で `.harness/bin/harness` が更新される。**挙動が変わる（直る）**: これまでキーが 1 つも無い `stages.json` に対して `harness task start/done` を呼ぶと `exit 0` のまま壊れた JSON を書いていたが、`update` 後は壊れずに書けるようになる。**既に壊れている場合の対処は上記の修正内容を参照**（`harness task start/done` を 1 回実行すれば自動的に直る）。それ以外の既存プロジェクトへの挙動変化は無い。

## [0.9.0] - 2026-09-28

- 追加（T01 / spec `docs/spec/task-timing.md`）: **`harness task start <id>` / `harness task done <id>` を追加した。** 統括が「あとどれくらいで終わるか」を毎回その場の推測で答えていた問題（`task-timing.md` の背景）に対し、まず記録の入口だけを作る。`id` はタスク（`T01` 等）でもレビュー（`review` 等）でもよく、**同じ仕組みで扱う**（`stages.json` の `tasks` 配列を一切見ないので、そこに無い任意の id でも同じように動く。レビューを特別扱いしない）。時刻は ISO 8601 / UTC（`date -u +書式` のみで取り、GNU 専用の `date -d` は使わない。tech-debt #8 の再発防止）。`.harness/state/stages.json` に新しい `"timings"` 配列を持たせ、既存の `"tasks"` 配列には一切触れない（jq を前提にせず、行指向の sed/awk だけで読み書きする。`manifest.json` の書き方に合わせた）。`.harness/state/` や `stages.json` が無い場合、start していない id に done した場合、start/done を 2 回呼んだ場合は、いずれも黙って失敗/黙って上書きせず、何が起きたかを出力する（`docs/spec/no-silent-failures.md` と同じ姿勢）。回帰は `tests/task-timing.sh`（15 シナリオ）に置き、`.harness/checks.sh` の fast 検査に登録した。
- **プロジェクト側で必要な作業**: `bash .harness/bin/harness update` で `.harness/bin/harness` が更新され、`harness task start <id>` / `harness task done <id>` が使えるようになる。既存の `.harness/state/stages.json` に手を加える必要はない（`"timings"` フィールドが無くても壊れず、初回の `start`/`done`呼び出し時に自動で追加される）。
- 追加（T02 / spec `docs/spec/task-timing.md`）: **`harness eta [--json]` を追加した。** `harness task start/done`（T01）が残した記録から、「完了数/全体数・経過時間・残りの推定・推定完了時刻」を出す。**推定は幅（実測の最小〜最大）を残タスク数にそのまま掛ける**（単純平均は使わない。B2）。**記録は UTC だが表示はローカルタイム**（`iso_to_epoch` / `epoch_to_local_hm` で GNU/BSD 両対応の `date` に変換する。B1b）。**レビューはタスクと分けて固定枠**として扱う（`id: "review"` の timings 1 件をそのままレビューの所要時間とし、残数には掛けない。C2）。**レビューの実績がまだ 1 件も無いときは「不明」と言い、spec に書かれた過去の実測値（4観点17分/2観点10分/1観点10分）を既定値として埋め込まない**——このリポジトリで実際に検証したところ、"review" の timings が「実績あり」になるのは決まってレビューが既に終わった後（もう推定が要らなくなった後）で、まさに知りたい「タスク実行中でレビュー未実施」の局面では常に不明になる設計上の制約がある。古い数値を機械に静かに固定するより、「不明」と言い切るほうが**数字を捏造しない**という B3 の趣旨に合うと判断した（詳細は `.harness/state/reports/T02.md`）。**完了/実行中でも `harness task start/done` を呼んでいない・呼び忘れたタスクは、出力自身が「記録が欠けている」として指摘する**（B6。`gc` に検査は足さない。決定 0010）。実績・進行中の題材が無ければ全体を「不明」と言う（B3）。回帰は `tests/eta.sh`（17 シナリオ）に置き、`.harness/checks.sh` の fast 検査に登録した。**あわせて T01 の `timings_extract` のバグを直した**: `harness/state-template/stages.json` が配る初期状態 `"timings": []`（1 行の空配列）を、開き括弧の正規表現にだけマッチして中身有りと誤認し、次の行（`"_timings_doc"` 等）を timings のエントリとして壊れた JSON に書き込んでいた。配布直後の stages.json に初めて `harness task start` を呼ぶと再現する実害のあるバグで、`harness eta` の実装中に見つけて直した（`tests/task-timing.sh` の既存 15 シナリオは変更なしで全件 pass のまま）。
- **プロジェクト側で必要な作業**: `bash .harness/bin/harness update` で `.harness/bin/harness` が更新され、`harness eta` / `harness eta --json` が使えるようになる。既存の `.harness/state/stages.json` に手を加える必要はない。`harness/state-template/stages.json` から始めたプロジェクトで一度も `harness task start` を呼んでいない場合、`update` 後の最初の呼び出しから直った `timings_extract` が使われる（既に壊れた JSON を書き込んでしまっている場合は、`.harness/state/stages.json` を手で直す必要がある）。
- 修正（T03 / spec `docs/spec/task-timing.md` A3・B6。統括が `/double-check` で発見・実機で踏んだ）: **`timings_extract` が「1 エントリ 1 行」しか読めず、統括が `stages.json` を `python -c "json.dump(..., indent=2)"` で書き換えて生まれる展開形式（1 フィールド 1 行）を読めなかった。しかもエラーを出さず「記録が無い」と嘘を言っていた**（`docs/spec/no-silent-failures.md` で潰したはずのパターンの再発）。`tasks_extract`（`"{"`/`"}"` の depth を追う状態機械。圧縮 1 行・展開のどちらも読める）と方式が食い違っていたのが原因で、同じファイル内に読み方が 2 つある状態だった。`timings_extract` を `tasks_extract` と同じ depth 方式に書き直し、**圧縮 1 行形式・展開形式の両方を読めるようにした**（jq/node には頼らず awk のみ）。**それでも解釈できない書式（id を読み取れないエントリ・配列が閉じないまま入力が終わる等）に出会ったら、黙って「記録が無い」と言わず、標準エラー経由で `harness eta` の出力に「※ timings の書式の一部を解釈できなかった（「記録が無い」ではなく書式が想定と違う可能性がある）」という別枠の警告を出す**（`--json` は `timings_parse_warnings` に理由を出す。B6 の `missing_records` とは別フィールド）。**あわせて経過時間の表示を読みやすい単位にした**: 統括が実際に「経過 2732 分」という出力を踏んだ（セッションが 2 日にまたがったため）。60 分以上は `human_duration()` が「45時間32分」のように時・分で出す（60 分未満は従来どおり「NN 分」。中断を考慮しない計算そのものは変えない、表示だけの改善）。`--json` は機械可読なので秒のまま変えていない。回帰は `tests/eta.sh` に新規 4 シナリオ（ETA15: 展開形式でも読める / ETA15b: 同じ状況の `--json` / ETA16: id を読み取れないエントリを「記録が無い」と区別して警告する / ETA16b: 同じ状況の `--json`）を足し、**旧実装（sed 単発方式）に戻すと ETA15/15b/16/16b が実際に落ちることを確認**した上で修正版に戻した（詳細は `.harness/state/reports/T03.md`）。既存の `tests/eta.sh` 17 シナリオ・`tests/task-timing.sh` 15 シナリオは変更なしで全件 pass のまま。
- **プロジェクト側で必要な作業**: `bash .harness/bin/harness update` で `.harness/bin/harness` が更新される。判定の意味は変えていない（展開形式も読めるようになる・記録欠落と書式エラーを区別できるようになる・経過時間の表示が読みやすくなるだけ）。`stages.json` を `python` の `json.dump(indent=2)` 等で書き換える運用をしているプロジェクトでは、`update` 後の `harness eta` が誤って「記録が無い」と言っていたタスクを正しく読めるようになる。
- 修正（T04 / レビュー指摘。実装のバグ 3 件）:
  1. **【最優先】`timings_splice`（書き込み側）が「開き `[` と閉じ `]` が同じ行にある空 `timings` 配列」を展開しようとすると、その行より後ろ（`"_timings_doc"` はもちろん末尾の閉じ `}` すら）を丸ごと消してしまい、`stages.json` が壊れた JSON になっていた。** `harness/state-template/stages.json`（配布テンプレートそのもの）が正にこの形（`"timings": [],` の 1 行）で `"timings"` を持つため、**新規に `task-orchestrate` を始めるプロジェクトが初めて `harness task start <id>` を呼んだ時点で必ず踏む**バグだった。読み取り側の `timings_extract` には T02 でこの形の専用ガードを足していたが、書き込み側の `timings_splice` には対応する対策が漏れていた。同じガードを移植して直した。
  2. **`harness eta` の `phase` 判定が、review の `started_at`/`done_at` を「非空なら有効」という緩い基準で見ており、値が非空だが日付として解釈できない場合（コピペミスで壊れた文字列等）に黙って `all_done`/`review_in_progress` と誤認していた。** `--json` では `phase: "all_done"` なのに `review_duration.known: false` という自己矛盾も出ていた（T03 の CHANGELOG が「潰したはずの」no-silent-failures パターンの再発）。`review_known` と同じ `iso_to_epoch` 検証済みの値だけを phase 判定でも「有効」とみなすように揃え、解釈できない値は `timings_parse_warnings` へ黙らず出すようにした。
  3. **`harness eta --json` は、`tasks` が 1 件も無い（`phase: "no_tasks"`）ときも `eta_tasks_only`/`eta_with_review` を `known: true`（epoch=今）で捏造していた。** 同じ入力のテキスト出力は正しく「不明」と言っており矛盾していた（B3 違反、JSON 経路のみ）。「残りタスク数が 0 件で確定」と「そもそも tasks が無い」を区別するガードを足した。
  回帰は `tests/task-timing.sh` に TT16 を、`tests/eta.sh` に ETA4c・ETA17・ETA17b・ETA18・ETA18b を追加（既存 36 シナリオは変更なしで全件 pass）。各修正は実装を戻すと追加シナリオが実際に落ちることを確認した上で戻した（詳細は `.harness/state/reports/T04.md`）。
- **プロジェクト側で必要な作業**: `bash .harness/bin/harness update` で `.harness/bin/harness` が更新される。**指摘 1 が重大**: `harness/state-template/stages.json` から始めて、まだ一度も `harness task start`/`harness task done` を呼んでいないプロジェクトは、`update` 後は安全に呼べるようになる。**すでに一度でも `harness task start`/`done` を呼んでしまい、`.harness/state/stages.json` の末尾が `}` で終わっていない（壊れた JSON になっている）場合は、`update` だけでは直らない**——壊れた `stages.json` を手で修復するか（`"_timings_doc"` フィールドと末尾の閉じ `}` を復元する）、`harness/state-template/stages.json` を元にタスク定義を書き直す必要がある。判定 2・3 は出力の正確さの修正のみで、`stages.json` 自体への追加対応は不要。
- 修正（T05 / レビュー指摘。**「実装を無効化しても 42/42 が pass する」検査の穴 4 件**。この題材でテストの穴が見つかるのは 3 回目（T02: 1 行形式しか試していないフィクスチャ／T03: 展開形式／今回）で、根は同じ「検査が想定したケースの外は見えない」）:
  1. **`phase: review_in_progress` / `phase: pending` を明示的に検証するシナリオが 0 件だった。** 特に `review_in_progress` は「review が started_at のみで done_at はまだ null」という**このリポジトリが実際に通った正常系**だが、既存の ETA17/18 は「started_at/done_at が解釈できない異常系」のついでにこの分岐へ落ちていただけで、正常系だけの単独シナリオが無かった。ETA19/19b（pending）・ETA20/20b（review_in_progress、警告なし）を追加。
  2. **B6 の異常系検出 6 分岐のうち `missing_started_at`/`unparseable_started_at`/`unparseable_done_at`/`done_before_start` の 4 つに「見逃し方向」（判定を無効化しても検出できない）のシナリオが無かった。** `done_before_start` を無効化して確認したところ、**負の所要時間（`min_seconds: -3600`）がそのまま実績サンプルに混入する**ことを実機で確認した（見た目は動いているが数字が壊れる、最も気づきにくい壊れ方）。ETA21〜24（各 text/json）を追加し、reason コードの区別に加えて実績サンプル（`task_duration`）が汚染されないことも見るようにした。
  3. **`strip_strings`（JSON 文字列中の不釣り合いな中括弧を無害化する防御。`timings_extract`/`tasks_extract` 双方にある）を検証するフィクスチャが無かった。** 無効化すると `tasks_extract` が depth を見失い、**あるタスクの status が別タスクの id にすり替わる**（実機で確認: `{"id": "done", "status": "", "reason": "no_record"}` という、本来存在しない id が missing_records に出る）。単に総件数（`total_tasks`/`done_tasks`）だけを見る素朴なアサーションでは、この壊れ方は件数が偶然一致してすり抜けることを実機で確認したため、`missing_records` の具体的な 1 行と `task_duration` の値まで確認するようにした（開き `{` 単独・閉じ `}` 単独の両方向。ETA25/25b）。
  4. **`all_done` 時の `eta_with_review` の JSON 値そのものを確認するテストが無かった。** `eta_with_review` は `eta_tasks_only` と同じ epoch になるはずの分岐を無効化すると、レビューの所要時間分（実機確認: 480 秒）だけ値がズレることを確認した。ETA26 で `eta_tasks_only`/`eta_with_review` の実測値どうしを比較する形で追加（epoch は実行時刻依存なのでハードコードしない）。
  5. **`tasks_extract` が「1 タスク 1 行」の圧縮形式を無警告で無視し、該当タスクが `total_tasks` から丸ごと消えていた。** T03 の CHANGELOG は「`tasks_extract` は圧縮 1 行・展開の両方を読める」と書いていたが実態と食い違っていた（`timings_extract` が使う非固定位置マッチ `extract_val` と違い、`tasks_extract` の id/status 捕捉は「行頭が `"id":` で始まり、かつ depth==1」という条件付きで、圧縮形式（`{"id": "T01", ...}` のように開き `{` と `id` が同じ行にある）は行頭マッチにも depth==1 にも该当しなかった）。**判断: 「読めるようにする」を選んだ**（「読めないと警告する」ではなく）。理由: (a) 既に CHANGELOG が「読める」と宣言しており、利用者はそれを前提にしている。ここで警告方式に倒すと「前バージョンでは動くと書いてあったのに動かなくなった」という後退になる。(b) `timings_extract` と同じ非固定位置マッチ方式に揃えるだけで実装できる合理的なコストで、`tasks` の実スキーマ（`acceptance`/`spec_refs`/`rules`/`files_scope`/`depends_on` は配列、`result` オブジェクトのフィールドは `commit`/`questions`/`report_path`/`note_for_next`）には `id`/`status` という名前のフィールドがネストして現れないため、誤って途中のネストされた値を拾うリスクは実質無い。`tasks_extract` を `timings_extract` と同じ `extract_val` + `entered` フラグ方式に書き直し、圧縮 1 行形式・展開形式の両方を実際に読めるようにした（ETA27/27b。**現行の `harness/state-template/stages.json` は常に展開形式なので今日のワークフローでは踏まないが、無警告で数件のタスクが消えるのは実害が大きいと判断した**）。
  回帰は `tests/eta.sh` に ETA19〜ETA27（各 text/json ペア、計 17 シナリオ）を追加（既存 42 シナリオは変更なしで全件 pass）。5 件とも実装を戻すと追加シナリオが実際に落ちることを確認した上で戻した（詳細は `.harness/state/reports/T05.md`）。
- **プロジェクト側で必要な作業**: `bash .harness/bin/harness update` で `.harness/bin/harness` が更新される。判定の意味は変えていない（1〜4 はテスト追加のみで実装は現状のまま。5 だけ実装が変わり、`stages.json` の `tasks` を圧縮 1 行形式で書いているプロジェクトでは、`update` 後の `harness eta` がこれまで無警告で無視していたタスクを正しく数えるようになる。展開形式のみを使っているプロジェクトには影響しない）。

## [0.8.1] - 2026-09-23

- 修正: **`task-orchestrate` が「Codex はサブエージェント単位のモデル指定が無いので `inherit`」と書いていたのは誤りだった。** `codex exec` には `-m, --model <MODEL>` があり（`-c model="..."` でも可）、**Claude のサブエージェント単位の指定と同じ粒度でタスクごとにモデルを選べる**（2026-09-23、codex-cli 0.154.0 の `codex exec --help` で確認）。この誤りは `DESIGN.md` §2 の原則 6「エージェント非依存」に反していた——同じ手順が片方のエージェントでだけ機能が落ちる状態を、仕様ではなく思い込みで固定していた。直したのは 3 箇所: 分解時の `model` の説明（§1.6）、実装役の起動手順（§2.1）、`stages.json` の雛形のコメント。あわせて `harness/adapters/codex/README.md` に確認日つきの行を足した（このリポジトリの規約: エージェントの仕様に依存する記述には確認日と確認元を書く）。**分解案をユーザーに提示するとき `model` も一緒に示す**ことも §1.6 に明記した（統括が `stages.json` に書くだけで合意を取らずに進めていたため）。
- **プロジェクト側で必要な作業**: `bash .harness/bin/harness update` で `.claude/skills/task-orchestrate/SKILL.md`（と Codex 側の同名スキル）が更新される。判定・検査の動作は変わらない（手順の記述のみ）。**Codex で `task-orchestrate` を回しているプロジェクトでは、これまで `inherit` 固定だった実装役のモデルを、タスクの性質に応じて選べるようになる。**

## [0.8.0] - 2026-09-23

- 追加（T01 / spec `handoff-writeback.md` / tech-debt #18）: `harness gc` が新しい項目 12 として、**`docs/plans/active/` の計画を進めたのに `docs/handoff.md` の書き戻しを忘れていないか**を検出するようになった。既存の項目 1（handoff の鮮度）は日数・コミット数の**閾値**方式で、実測（`handoff` 更新間隔ごとの非 docs コミット数の中央値 2）に基づく既定値 10 の下に、**同じ日・1 コミットの漏れが日常的に隠れる**（2026-09-22 に `writeback-sensors` の題材自身で実際に再発。計画は `cc5e85f` / `f093250` で更新されたのに `docs/handoff.md` は 1 コミット前の `38cdef5` のまま残ったが、日数ベースもコミット数ベースも発火しなかった）。項目 12 は**頻度ではなく状態の矛盾**として見る（既存の項目 10/11 と同じ方式）: `docs/plans/active/*.md` を最後に更新したコミットと `docs/handoff.md` を最後に更新したコミットの**祖先関係**（`git merge-base --is-ancestor`）だけで判定し、日数・コミット数の閾値は使わない。計画のコミットが handoff のコミットより後（かつ同一コミットではない）なら報告する。`docs/plans/active/` が空なら何も言わない。回帰は `tests/gc.sh` の G29〜G33（検出・A4 の同一コミット除外・正しく書き戻し済みの場合の非検出・空ディレクトリの非検出・handoff 未コミット時にクラッシュしないこと）。実機で確認: このリポジトリ自身は現在 `docs/plans/active/` が空なので `gc` の出力は変わらない。
- **プロジェクト側で必要な作業**: `bash .harness/bin/harness update` で `.harness/scripts/gc.sh` が更新される。`docs/plans/active/` に計画があり、その最終更新コミットより後で `docs/handoff.md` を更新していないプロジェクトでは、`update` 後の `gc` が新たに WARN を報告するようになる（**意図した動作**。直し方は `session-handoff` の手順で `docs/handoff.md` を更新する。`gc` 自体は検出のみで自動修正はしない）。
- 修正（T06 / 統括が最終レビュー後に実際に踏んだ発見）: **`harness gc` が「最終レビュー完了・ユーザー承認待ち」という task-orchestrate 上の正常な途中状態を、計画の書き戻し忘れと誤検知していたのを直した。** `plan_state_is_ongoing()` は「タスク表が全 done なのに状態欄が完了でない」ケースのうち、状態欄の中核語が「レビュー中」で終わる場合だけを継続中扱いしていたが、task-orchestrate §3.6 の「全部片付いたら phase: done、ユーザーの承認を待つ」という**もう 1 つの正常な途中状態**（実物: `docs/plans/active/writeback-sensors.md` の「**レビュー完了・ユーザー承認待ち**（5 タスクすべて done、最終レビューの指摘も処理済み）」）はこれに当てはまらず、題材をクローズするたびに必ず WARN が出ていた。中核語の判定対象に「承認待ち」を追加した（`*レビュー中|*承認待ち`）。表記揺れ（「承認待ち」「ユーザー承認待ち」）はどちらも「承認待ち」で終わるので拾える一方、「承認」という語を含むだけで「承認待ち」で終わらない無関係な状態（例: 「承認フローの実装中」）は引き続き素の書き戻し忘れとして報告する（既存方針「〜中」全般は継続中扱いしない、を維持。`plan_state_core()` の再利用も変えていない）。回帰は `tests/gc.sh` の G27（誤検知しないこと）/ G28（過剰マッチしないこと）。既存 G1〜G26 は変更なし、全件 pass。
- **プロジェクト側で必要な作業**: `bash .harness/bin/harness update` で `.harness/scripts/gc.sh` が更新される。状態欄が「〜承認待ち」で終わる計画を持つプロジェクトでは、`update` 後の `gc` がその計画を書き戻し忘れとして報告しなくなる（警告が減る方向の変化。判定の意味は変えていない）。
- 修正（T04 / 最終レビュー指摘 2 件）: **`harness gc` の spec/計画クロスチェック（節 11）が spec 件数 × plans 総サイズで二乗的に遅くなっていたのを直した。** `spec_plan_file()` が spec 1 件ごとに `grep -rlF "spec/$1" docs/plans` で `docs/plans` を丸ごと毎回スキャンしており、`docs/plans/completed/` が削除されずに積み上がるこの harness 自身の運用では、プロジェクトが育つほど遅くなり「`gc` は 1 秒だから毎回回せる」という設計前提を自ら壊す時限爆弾だった（レビュー実測: spec 300 件・plan 1500 件で 50.15s）。`docs/plans` を 1 回だけ走査して「plan ファイル → 参照している spec のファイル名」の対応表を一時ファイルに作ってから、spec ごとにその対応表（plans 全体よりずっと小さい）を引く方式に変えた（連想配列は使わない。bash 3.2 互換。判定の意味＝「計画ファイル中の `spec/<ファイル名>` 参照で対応を取る」は変えていない）。**実測**（このマシン、bash 3.2.57）: spec 300 件・plan 1500 件（5.9MB）で **52.45s → 9.20s**（出力は前後で完全に同一。`diff` で確認済み）、spec 100 件・plan 100 件（400KB）で 1.91s → 1.59s、このリポジトリ自身（spec 7・plan 6）では 0.46s → 0.49s（誤差の範囲）。**加えて、`git log --name-only` の呼び出し（1b。handoff の鮮度をコミット数で見る節）に `core.quotePath=false` を付けた。** git は既定（`true`）だとパスに ASCII 範囲外のバイトが含まれる行をダブルクォート＋8 進エスケープで囲む（例: `docs/日本語メモ.md` → `"docs/\346\227\245..."`）。行が `"` から始まると `case "$line" in docs/*|"") ;;` の `docs/*` にマッチせず、**非 ASCII ファイル名の doc だけを触ったコミットが「docs 以外を触った」に誤分類され**、spec `writeback-sensors.md` の A3（docs だけを触ったコミットは数えない）が非 ASCII ファイル名では成立していなかった（このプロジェクトは日本語運用が前提）。実機で確認: `-c core.quotePath=false` を外すと `tests/gc.sh` の新規シナリオ G25 が落ち、付けると通ることを確認済み。回帰は `tests/gc.sh` の G25（既存 G1〜G24 は変更なし、全件 pass）。
- **プロジェクト側で必要な作業**: `bash .harness/bin/harness update` で `.harness/scripts/gc.sh` が更新される。判定の出力・意味はどちらも変えていない（速くなる・非 ASCII ファイル名の誤分類が直るだけ）。日本語ファイル名の doc を `docs/` に持つプロジェクトでは、`update` 後の `gc` が実態どおりに「docs だけを触ったコミット」を数えるようになる（誤って「docs 以外」に数えられていた分が減るので、警告が消える方向の変化）。
- 追加（T03 / spec `writeback-sensors.md` C）: `harness gc` が **`docs/spec/*.md` の「状態:」行と、対応する計画（`docs/plans/`）の状態の食い違い**を検出するようになった。対応は計画ファイルの中にある「spec/<ファイル名>」という参照文字列（相対リンク `[spec](../../spec/x.md)` でもバッククォート表記 `docs/spec/x.md` でも可）で取り、**対応が取れない spec は警告しない**（`check-speed.md` のように専用の計画を持たない spec もあるため）。計画側の完了判定は状態欄の文字列ではなく **`active/`・`completed/` の置き場所**で見る（状態欄の文言は畳んだ後も古いまま残ることがある。実例: `docs/plans/completed/harness-doctor.md` の「- 状態: 進行中（T01 から）」）。判定は T04 で作った中核語の仕組み（`plan_state_core()` / `plan_state_is_complete()`）をそのまま再利用し、複製していない。回帰は `tests/gc.sh` の G20〜G24。**実機で確認**: このリポジトリ自身に対して回すと `docs/spec/cross-env-support.md` と `docs/spec/harness-doctor.md` の 2 件（どちらも状態欄が「合意済み」系のままだが対応する計画は `completed/` にある＝書き戻し漏れ）が新たに WARN として出て、他の spec（`check-speed.md` / `no-silent-failures.md` / `onboarding-polish.md` / `writeback-sensors.md`）では誤検知しないことを確認した。
- **プロジェクト側で必要な作業**: `bash .harness/bin/harness update` で `.harness/scripts/gc.sh` が更新される。spec の状態欄と計画の置き場所が食い違っているプロジェクトでは、`update` 後の `gc` が新たに WARN を報告するようになる（**意図した動作**。直し方は spec の状態欄を計画の実態に合わせて書き戻す。`gc` 自体は検出のみで自動修正はしない）。
- 修正（T02 / spec `writeback-sensors.md` B）: **`docs/handoff.md` の雛形と `session-handoff` スキルから、手で書くと腐る数値の記述を外した。** 統括が `handoff` の状態表に「検査 20 件 pass」「doctor OK=17」のような、コマンドを 1 回叩けば分かる数値を手で複製して書いており、次のセッションが読む頃には実測とズレていた（検査は毎回のように件数が増える）。`harness/docs-template/handoff.md`（seed。`init` 時に配布）の状態表に「対象は検査件数・`doctor` の内訳のような数値。書かずに出典列へ叩くコマンドを書く」という注記を足し、`harness/skills/session-handoff/SKILL.md` の手順 2（handoff.md を書き直す）にも同じ方針を明記した。このリポジトリ自身の `docs/handoff.md` も、状態表の検査/`doctor` 行とクイックスタートのコメントから該当する数値を外した。**機械での強制はしない**（`gc` に新しい判定は足していない。過剰な検査は誤検知でノイズになるため。spec B5）。
- **プロジェクト側で必要な作業**: `bash .harness/bin/harness update` で `.agents/skills/session-handoff/SKILL.md` と `.claude/skills/session-handoff/SKILL.md` が更新される（文言追加のみ、判定・動作は変わらない）。`harness/docs-template/handoff.md` は seed なので **既存プロジェクトの `docs/handoff.md` は自動では変わらない**。新規に `harness init` するプロジェクトから新しい雛形になる。既存プロジェクトで同じ方針にしたい場合は、次に `docs/handoff.md` を書き直すときに手で数値を削り、出典列にコマンドを書く。
- 改善（onboarding-polish T01）: `harness` スキル（`harness/skills/harness/SKILL.md`）に「別のプロジェクトへ入れる」節を足した。実プロジェクトへの初導入で、導入先にいるエージェントが「別のプロジェクトへどう入れるか」を答えられない（手順が README にしかなく、配られるのは `AGENTS.md` の管理ブロックと各スキルだけ）ことが分かったため。clone 済み / URL 直の 2 経路の実行コマンドと、`init` 後にやること（`.harness/checks.sh` への検査登録・`docs/spec/` に受け入れ条件を書く・`doctor` で FAIL 0 を確認）を案内する。既存の案内（status / update / diff / check / doctor / upstream、および「`init` はこのスキルから実行しない」という制約）は削っていない。
- **プロジェクト側で必要な作業**: `bash .harness/bin/harness update` で `.agents/skills/harness/SKILL.md` と `.claude/skills/harness/SKILL.md` に新しい節が入る。動作・判定は変わらない（文言追加のみ）。
- 追加（onboarding-polish T02 / tech-debt #13）: **case を区別しないファイルシステム（macOS / Windows）で、seed の配布先と大文字小文字違いの既存ファイルが衝突していることを `harness init` / `update` と `harness doctor` の両方で検出するようにした。** 既存の `docs/HANDOFF.md` があると seed の `docs/handoff.md` の配布は `[ -f ... ]` で「既にある」と判定されてスキップされるが、manifest には `docs/handoff.md` として記録される。case を区別する Linux に持っていくと、その名前のファイルが本当に無いと判定されて `update` が雛形を新たに配り、`HANDOFF.md` と `handoff.md` が併存する（2026-09-21、実プロジェクトへの導入で発見。その場は `git mv` で寄せて解消した）。判定ロジックは新しい managed ファイル `harness/scripts/seed-case.sh`（導入先には `.harness/scripts/seed-case.sh` として配られる。`bin/harness` の `apply_plan` と `harness/scripts/doctor.sh` の両方が source する）に集約し、`find -name` / `-iname`（readdir の生のファイル名どうしの文字列比較。OS の case フォールディングを経由しない）でファイル名を比較することで、**case を区別する環境では誤検知しない**（そこでは別ファイルとして正しく共存する）。`init` / `update` は該当する seed 行に `CASE-CONFLICT` として何が起きているか・直し方（`git mv` で寄せる）を出力し、`harness doctor` は新しい B12 として同じ状態を WARN で報告する（該当しない＝case を区別する環境では何も出さない。Codex アダプタの B9 が `agents` を見て出し分けるのと同じ作法）。**自動でのリネーム・削除はしない**（検出と案内のみ。tech-debt #13 の範囲外）。回帰は `tests/seed-case.sh`（判定関数 `seed_case_collision()` を単体で呼ぶ。衝突あり/衝突なし/case を区別する環境の 3 系統。実 FS の case 区別はテストから切り替えられないため、この判定だけは実 FS 非依存になるよう設計した）が止める。
- **プロジェクト側で必要な作業**: `bash .harness/bin/harness update` で新しい managed ファイル `.harness/scripts/seed-case.sh` が入る。既存の判定・出力は変えていない（`init` / `update` の完了行に `case_conflicts=N` が増える、`doctor` に B12 が増えるだけ）。case 衝突が実際にあるプロジェクトでは、`init` / `update` / `doctor` の出力に従って `git mv <既存ファイル> <seed の配布先>` で手動に寄せる。
- 修正（onboarding-polish T04 / tech-debt #13 の最終レビュー指摘 3 件）: **`fs_case_insensitive()` が `$ROOT` ではなく OS 既定の一時ディレクトリ（`mktemp -d`）の FS を検査していた。** `$ROOT` と一時ディレクトリが別ボリュームだと判定を取り違える（`TMPDIR` を設定しても macOS の `mktemp -d` は `_CS_DARWIN_USER_TEMP_DIR` を優先するので回避できない。man mktemp）。偽陽性（case を区別する `$ROOT` なのに誤検出）は `git mv` を促すのでデータ損失リスクだった。プローブ先を引数で受け取り、呼び出し側（`bin/harness` の `apply_plan`・`harness/scripts/doctor.sh`）が `$ROOT` を渡す形にした。実機の case-sensitive な APFS ディスクイメージで、旧方式（OS 既定の一時ディレクトリ）が誤って「区別しない」と判定するのに対し、修正後は `$ROOT` 側を正しく「区別する」と判定することを確認した。**`seed_case_collision()` が、ディレクトリ名だけ case 違いでファイル名は完全一致するネストケース（例: 既存 `docs/Plans/README.md`、seed 配布先 `docs/plans/README.md`）を検出しなかった。** ファイル名の完全一致だけを見て「衝突ではなく配布済み」と誤判定していたため、`root` から 1 段ずつパスを歩き、完全一致しない段があればそこを衝突として報告する形に直した（実プロジェクトでの実機再現・修正確認済み）。`find ... -iname | head -1` が、case 違いの候補が 3 つ以上あるとき **どれを報告するかが find 実装（BSD/GNU/MSYS）依存で非決定的**だったため、`LC_ALL=C sort` してから先頭を取るようにした。3 件とも `tests/seed-case.sh` に回帰テストを足した（自動でのリネーム・削除はしない。検出と案内のみ）。
- **プロジェクト側で必要な作業**: `bash .harness/bin/harness update` で `.harness/scripts/seed-case.sh` / `.harness/bin/harness` / `.harness/scripts/doctor.sh` が更新される。判定の出力形式（`CASE-CONFLICT` / `doctor` の B12）は変えていないが、**ネストした case 衝突（ディレクトリ名だけの食い違い）も新たに検出するようになる**ので、`update` を回した直後に `case_conflicts` が増えることがある。増えた分は `git mv` で寄せる。
- 修正（T01 / tech-debt #15）: **`hash_server_start` / `hash_server_stop` が、失敗すると `init` / `update` / `status` / `diff` の以後すべての stderr を恒久的に握りつぶしていた。** `exec 3<>"$d/in" 4<>"$d/out" 2>/dev/null` と `exec 3>&- 4>&- 2>/dev/null` は**コマンドを伴わない bare exec**なので、`2>/dev/null` がその 1 行だけでなく**シェル全体に永続適用**される（bash のよくある落とし穴）。この状態で下流の処理（seed の `mkdir -p` 等）が失敗すると、`set -euo pipefail` の下で **エラーメッセージ無しに無言終了**し、`write_manifest` に到達しないため `.harness/manifest.json` が作られず、途中まで配ったファイルの残骸だけが残っても誰も気づけなかった（実機再現: 既存の `docs/decisions` という**ファイル**があるところへ seed の `docs/decisions/` ディレクトリを作ろうとして `mkdir` が失敗するケースで確認）。両方の `exec` を `{ exec ...; } 2>/dev/null` に包み、**fd 2 のリダイレクトをその行の実行中だけに限定**した（fd 3/4 の恒久的な差し替えはブロックの外へも残るので、常駐に失敗したら黙って 1 件ずつの起動へ落ちる既存の設計は変えていない）。回帰は `tests/hash-server-stderr.sh`（`.harness/checks.sh` に `check fast` で登録）が止める。`bin/harness` を `source` されたとき（このテストが使う）は末尾の CLI 分岐を走らせないよう、`(return 0 2>/dev/null)` で「source されているか」を見るガードも足した。ハッシュ常駐サーバの高速化（0.6.0 / CS-B1）は壊れていない（実測 macOS / bash 3.2、5 回平均: `init` 0.94s → 0.93s、`update` 0.81s → 0.77s）。
- **プロジェクト側で必要な作業**: `bash .harness/bin/harness update` で `.harness/bin/harness` が更新される。`init` / `update` が途中で無言終了していた場合（`.harness/manifest.json` が無いのに `.harness` 配下にファイルがある状態）に遭遇していたら、今後は同じ失敗で stderr にエラーが出るようになる。**自動ロールバックはしない**（残骸の削除は手動。消えたエラーメッセージの指す原因を直してから `init` をやり直す）。
- 追加（T03 / spec `no-silent-failures.md` C）: `harness gc` が `docs/plans/active/` の計画で「タスク表と状態欄の矛盾」を検出するようになった: (a) タスク表の行がすべて `done` なのに `- 状態:` 行に「完了」が無い（書き戻し忘れ）、(b) `- 状態:` 行に「完了」があるのに `active/` に置かれたまま（畳み忘れ）。統括自身の書き戻し漏れを機械で見る（2026-09-21 の最終レビューで実際に拾われた 2 件が対象）。判定は `grep`/`sed`/`IFS='|' read -ra` だけで書いてあり bash 3.2 で確認済み。回帰は `tests/gc.sh` の G8/G9（検出）/ G10（進行中/未着手が混在するケースで誤検知しないことのガード）。
- **プロジェクト側で必要な作業**: なし（`gc` は既存どおり `harness gc` を叩くだけで新しい検出も含めて実行される。導入コピーの同期は通常の `harness update` の範囲内）。
- 修正（T02 / tech-debt #14）: **`managed` ファイル（`.githooks/pre-commit` を含む）が case 違いの既存ファイルと衝突している状態を `harness doctor` が検出するようにした。** #13 の case 衝突検出（`doctor` の B12）は `ownership=seed` だけが対象で、既存に case 違いのファイル（例 `.githooks/Pre-commit`）があると、`init` はそれを seed 分岐の `CASE-CONFLICT` ではなく汎用の `CONFLICT` として `.harness/conflicts/` に逃がすだけで、`doctor` は「OK git hooks（... 実行可能）」と**恒久的に緑**を返し続けていた（onboarding-polish 最終レビューの反証役が実機確認）。`seed_case_collision()`（`harness/scripts/seed-case.sh`）は判定そのものが ownership に依存しないため、`doctor` の B12 走査を `managed` にも広げ、同じ判定関数を 1 か所で共有した（複製していない）。説明文・直し方のヘルパーは `seed_case_collision_reason/_fix` から `case_collision_reason/_fix`（第 3 引数 `kind` で seed/managed を出し分け）へ一般化し、`bin/harness` の `apply_plan`（`init`/`update` の `CASE-CONFLICT` 出力）からも同じ関数を呼ぶ（#13 と #14 で語彙・直し方（`git mv`）を揃える）。**重大度は `.githooks/pre-commit` だけ FAIL**（それ以外の `managed` ファイルは WARN、seed は従来どおり WARN）。理由: `harness check` が赤くなる経路は決定 0005 の `doctor: FAIL 0` だけなので、WARN のままでは check が緑のまま＝偽の緑が残る。`.githooks/pre-commit` は決定 0007（フックが実行不可なら FAIL）の対象そのもので、case 衝突は「実行不可」よりさらに悪い「harness が中身を保証できない別ファイルが使われる」状態なので同じ結論（FAIL）が自然に伸びる。実機再現（`mktemp -d`、case を区別しない macOS ボリューム）: 修正前のコードでは `doctor` が `OK=17 WARN=1 FAIL=0` の偽の緑、修正後は `FAIL=1`（`git mv .githooks/Pre-commit .githooks/pre-commit で寄せる` を案内）になり、`git mv` を適用すると `FAIL=0` に戻ることを確認した。回帰は `tests/doctor.sh` の B12(managed) シナリオ（実 FS の case 区別に依存させず、`fs_case_insensitive()` を差し替えて決定的に再現）。**自動でのリネーム・削除はしない**（検出と案内のみ。#13 と同じ方針）。
- **プロジェクト側で必要な作業**: `bash .harness/bin/harness update` で `.harness/bin/harness` / `.harness/scripts/doctor.sh` / `.harness/scripts/seed-case.sh` が更新される。`managed` ファイル（特に `.githooks/pre-commit`）が case 違いの既存ファイルと衝突しているプロジェクトでは、`update` 後の `harness doctor` が新たに FAIL（または WARN）を報告するようになる。**これは意図した動作**（もともと壊れていたものを可視化した。決定 0007 と同じ扱い）。直し方は `doctor` の出力どおり `git mv <既存ファイル> <配布先>` で寄せる（自動では変更しない）。
- 修正（T04 / T03 の最終レビュー指摘 2 件）: **`harness gc` の計画チェック（C1a/C1b）が偽陽性を出していた。** (1) C1b（状態欄が「完了」なのに `active/` のまま）が `grep -q '完了'` の**部分文字列一致**だったため、「未完了」「進行中（T01完了、T02未着手）」のように**実際には未完了の文章**でも `completed/` へ移せと誤案内していた。状態欄から装飾（`**強調**`）と括弧の注記を落とした中核語が「完了」で**始まる**場合だけ拾うようにした（`plan_state_is_complete`）。(2) C1a（タスク表が全 done なのに状態欄が「完了」でない）が、**task-orchestrate の手順で正常に起きる「最終レビュー中」を考慮していなかった**（実機: このリポジトリの `docs/plans/active/no-silent-failures.md` が `**最終レビュー中**（T01〜T03 は全 done。指摘の処理が残っている）` という正しい状態なのに警告し続けていた）。中核語が「レビュー中」で終わる場合だけ継続中とみなして除外する（`plan_state_is_ongoing`）。**「進行中」「ブロック中」等レビュー以外の「〜中」は除外しない**（タスク表が全 done なのに「進行中」のまま、という本来の書き戻し忘れを見逃さないため。`tests/gc.sh` の G8 が回帰を止める）。回帰は `tests/gc.sh` の G11/G12（S4）/ G13（G1。実物と同じ書き方を再現）。C1a/C1b 本来の検出力（G8/G9/G10）は変えていない。
- **プロジェクト側で必要な作業**: `bash .harness/bin/harness update` で `.harness/scripts/gc.sh` が更新される。判定基準が厳密になっただけなので、`gc` が拾っていた本物の指摘は変わらず拾い、上記の偽陽性だけ消える。
- 修正（T05 / spec `no-silent-failures.md` A3。最終レビュー指摘 S1）: **`manifest.json` を書く前に `init` / `update` が失敗した場合、残骸の存在と「導入は完了していない」ことが分かるようにした。** T01（tech-debt #15）で stderr は生き返ったが、`mkdir` 等の生のエラーが出るだけで「`manifest.json` はまだ書いていない/更新していない」という整合性の話には一切触れておらず、`doctor` は `harness/scripts/doctor.sh` 40〜44 行目で `manifest.json` が無いと即 `exit 2` し「導入コピーが無い」とだけ返して残骸には一切触れなかった（実機再現: `docs` をファイルで塞いで `init` を失敗させると 20 件超の残骸が残るが、修正前はそれに気づく手段が無かった）。`bin/harness` は `apply_plan`（ファイルを配る）を呼ぶ直前に `INSTALL_TRAP_MODE` を立て、`write_manifest`（`manifest.json` を書く）が成功したら空に戻す。その区間で非 0 終了したら共通の `EXIT` トラップ（`on_script_exit`。`reexec_if_vendored` の一時ファイル掃除も統合）が「`init`/`update` は失敗した。`manifest.json` はまだ書いていない（update は: 今回の内容に更新していない）」と `doctor` への案内を stderr に追加で出す。`harness/scripts/doctor.sh` は `manifest.json` が無いときに `.harness/bin`・`.harness/scripts`・`.agents/skills` 等の既知の配布先が実在するかを見て、「未導入（何も無い）」と「中途半端（manifest は無いが配布物はある）」を区別して報告する（残骸の一覧・目安件数・直し方まで出す）。**自動ロールバック（配ったファイルの削除）はしない**（spec の範囲外。失敗の種類によっては消してはいけない）。既存の `tests/doctor.sh` の D3 シナリオ（完全に空のディレクトリだけを見る）は変えず、部分配布後の失敗を再現する新シナリオを追加した（反証役の指摘どおり、既存シナリオは残骸を検証していなかった）。回帰は `tests/doctor.sh`（D3/A3）と `tests/update.sh`（U15）。
- 修正（T05 / tech-debt #14 の続き。最終レビュー指摘 S2）: **`harness doctor` の case 衝突検出（B12）が `ownership=generated`（`.claude/agents/*.md` 等の役割ファイル）を素通りしていたのを直した。** `generated` は `apply_plan` の中で `managed` と全く同じ経路（case 非依存の `[ -f ]` 判定）を通り、同じ壊れ方をする。実機確認: 大文字違いの無関係な既存ファイル（`.claude/agents/Implementer.md`）を混入させて `init` すると、`manifest` に無関係ファイルのハッシュがそのまま記録され、`doctor` の B8（Claude アダプタ）は存在確認しかしていないため「OK `.claude/agents/*.md` は manifest どおりに揃っている」を恒久的に返し続けていた（#14 と同型の偽の緑）。`doctor` の B12 走査を `seed | managed` から `seed | managed | generated` に広げ、`seed-case.sh` の `case_collision_reason()` に `generated` 分岐を足した（語彙・直し方（`git mv`）は managed と揃える）。重大度は他の `managed` ファイルと同じ WARN（`.githooks/pre-commit` のような検査の門番そのものではないため FAIL にはしない）。ついでに（S2 の指摘 D3）manifest 破損時の案内文（B4/B5/B8・B9/B10 をスキップした旨。`doctor.sh` 256/262 行目）が「B12（seed の case 衝突）」のまま取り残されていたのを「B12（seed / managed / generated の case 衝突）」に直した。回帰は `tests/doctor.sh` の B12(generated) シナリオ（B12(managed) と同じ decisive な再現方法）。**自動でのリネーム・削除はしない**（#13 / #14 と同じ方針）。
- **プロジェクト側で必要な作業**: `bash .harness/bin/harness update` で `.harness/bin/harness` / `.harness/scripts/doctor.sh` / `.harness/scripts/seed-case.sh` が更新される。`init` / `update` が `manifest.json` を書く前に失敗した状態（残骸だけが残っている）に既に遭遇しているプロジェクトでは、次に `harness doctor` を回すと「導入コピーが無い」ではなく「導入が中途半端」という新しい文言で報告される（原因を直してから同じコマンドをもう一度実行する。配布は冪等）。`.claude/agents/*.md` 等の生成物が case 違いの既存ファイルと衝突しているプロジェクトでは、`update` 後の `harness doctor` が新たに WARN を報告するようになる（**意図した動作**。直し方は出力どおり `git mv` で寄せる。自動では変更しない）。
- 追加（T01 / spec `writeback-sensors.md` A）: `harness gc` の項目 1（handoff の鮮度）が**コミット数でも**判定するようになった。**既存の「N 日より古い」だけでは、同じ日に何コミット進めても handoff を古いと判定できない**（実際に、ある題材で 10 コミット進める間 `docs/handoff.md` を一度も更新していなかったのに `gc` は何も言わず、人間のレビュアーが `git log -1 -- docs/handoff.md` で気づいた）。`docs/handoff.md` を最後に触ったコミットから `HEAD` までを見て、**docs/ 以外を触ったコミットが `--commits`（既定 10）件以上あれば**、日数ベースとは別の行で報告する（A4: どちらの理由で古いのかが読み手に分かるよう、メッセージを分ける）。**docs/ だけを触ったコミットは数えない**（A3。handoff を直すたびに次の警告が積まれるのを防ぐ）。**既定値 10 の根拠**: このリポジトリの `docs/handoff.md` の更新間隔ごとに、間に挟まる「docs 以外を触ったコミット数」を実測すると（直近 30 区間）中央値 2・大半が 5 件以下で、7/9/12/14 件という外れ値がある。10 は通常のセッション幅より明確に高く、かつ実際に見逃した「10 コミット」の実例と一致する。git 呼び出しは `git log --name-only` 1 回に抑え（コミットごとに `diff-tree` を呼ばない）、`gc` の実行時間（1 秒程度）を壊さない。`docs/handoff.md` がまだ一度もコミットされていない、または git リポジトリでない場合は、起点が無いためこの判定を黙ってスキップする（日数ベースの判定は従来どおり効く）。回帰は `tests/gc.sh` の G14〜G19。
- **プロジェクト側で必要な作業**: `bash .harness/bin/harness update` で `.harness/scripts/gc.sh` が更新される。`gc` に新しいオプション `--commits N`（既定 10）が増える。通常の `harness gc` 呼び出しはそのままで、新しい検出も含めて実行される。docs だけ整えて handoff を更新していないコミットが 10 件以上溜まっているプロジェクトでは、`update` 後の `gc` が新たに WARN を報告するようになる（**意図した動作**）。

## [0.7.1] - 2026-09-21

- 修正（tech-debt #12）: **`harness update` が source 側の CLI のロジックで走るようにした。** 「何を配るか」を決める `plan()` は実行している CLI のものが使われるが、`maybe_delegate` が常にプロジェクトの同梱コピー（更新前の古い版）へ委譲していたため、**新しい版で増えた配布エントリが 1 回目の update で丸ごと漏れていた**（実測 2026-09-21: 配布エントリを 2 行足しても 1 回目は `new=0`、CLI 自身が入れ替わった 2 回目でようやく `new=2`。検査 "installed copies in sync" は 1 回目で緑になるので気づけない）。source を解決した後、その `bin/harness` が実行中のものと内容が違えば、そちらで実行し直す（`HARNESS_FROM_SOURCE` で往復を止める）。回帰は `tests/update.sh` の U14 が止める。
- **プロジェクト側で必要な作業**: **この修正が効くのは同梱コピーが 0.7.1 以降になってからです。** 0.7.0 以前から上げるときは、これまでどおり **`harness update` を 2 回**回してください（1 回目で CLI 自身が 0.7.1 に入れ替わり、2 回目以降は 1 回で済みます）。

## [0.7.0] - 2026-09-21

Codex を使うプロジェクトで、**標準 deny（破壊的な git 操作）を Codex 側でも機械的に止められる**ようにした版。Claude 側の `.claude/settings.json` の deny と同じ 5 つを対象にする（エージェントを問わず同じに止まることが目的）。

- 追加（決定 0009 / cross-env B4）: `harness init --agents codex` が **`.codex/hooks.json`（Codex の `PreToolUse` hook）と `.harness/scripts/codex-deny.sh`** を managed で配る。hook が `{"hookSpecificOutput":{...,"permissionDecision":"deny",...}}` を返すとコマンドは実行されず、モデルにも拒否理由が伝わる（Codex CLI 0.154.0 で実機確認）。対象は `git push --force` / `git push -f` / `git reset --hard` / `git branch -D` / `gh repo delete` の 5 つ。コマンドの取り出しは `jq` があれば使い、無ければ `sed` に落ちる（依存は git と bash だけ）。**Codex を使わないプロジェクトには配らない**（`--agents` の指定に従う）。
- 追加（決定 0009）: `harness doctor` の B9 が、**この hook が「効いている」かを見る**。Codex の hook は**置いただけでは効かない**（(1) プロジェクトが `trust_level = "trusted"`、(2) さらに hook 定義ごとの信頼、の 2 段階が要る。実機で (1) だけでは 1 つも発火しないことを確認した）。効いていなければ WARN で直し方（`codex` を起動して `/hooks` で信頼する）を出し、Codex の設定がその PC に無ければ INFO にとどめる。`CODEX_HOME` を尊重する。
- 追加: このリポジトリ自身の検査に `codex adapter (deny hook)`（`tests/codex.sh`、19 件）。**codex CLI には依存しない**（hook が受け取る JSON を自前で作って deny スクリプトに食わせ、診断は `CODEX_HOME` を偽装して確かめる）ので、Codex の入っていない PC / CI でも同じに走る。
- **プロジェクト側で必要な作業**: Codex を使うプロジェクトは `harness update` 後に `.codex/hooks.json` と `.harness/scripts/codex-deny.sh` が入る。**そのままでは hook は効かない。** 各 PC で 1 回、そのディレクトリで `codex` を起動し、プロジェクトの信頼を求められたら信頼したうえで **`/hooks` で hook を信頼する**（`core.hooksPath` と同じで git には乗らない）。効いていない間も `.githooks/` の門番は従来どおり働く。`harness doctor` が状態を報告する。なお **`apply_patch` には deny が効かない**（既知の不具合 openai/codex#27833）ので、ファイル書き込み系を hook で止められると当てにしないこと。

## [0.6.0] - 2026-09-21

- 追加: `harness check` が**検査ごとの所要秒数**と**合計時間**、**遅い順の上位 5 件**を出すようにした。どの検査が重いかを推定でなく実測で掴むため（`$SECONDS` 組み込みを使うので外部プロセスは増えない。macOS の BSD `date` にミリ秒が無いため粒度は秒）。**プロジェクト側で必要な作業: 無し**（判定と終了コードは変わらない。出力に `(3s)` が付くだけ）。
- 改善（CS-B1）: **`harness init` / `update` / `status` / `diff` が速くなった**（実測 macOS / bash 3.2: `init` 1.51s → 0.91s、`update` 1.58s → 0.79s、`status` 0.37s → 0.14s）。内容ハッシュを 1 ファイルにつき `git hash-object` 1 プロセスで取っていたため、**計算ではなくプロセス起動が所要の大半**を占めていた（`init` 1 回で 71 回起動。同じ 82 ファイルを 1 件ずつ取ると 0.92s、まとめて 1 回なら 0.032s）。`git hash-object --no-filters --stdin-paths` を **1 プロセスだけ常駐**させ、fifo でパスを 1 行送ってハッシュを 1 行受け取る形にした（`init` の起動回数は 71 → 2 でファイル数に比例しない）。**`--no-filters` は付けたままなので CRLF の扱いは変わらず**、判定結果も変わらない（同じプロジェクトで変更前後の `manifest.json` が CLI 自身の行を除いてバイト単位で一致することを確認済み）。`--stdin-paths` を解さない git・`mkfifo` の無い環境・改行や `"` を含むパスは、従来どおり 1 件ずつの起動へ自動で落ちる。**プロジェクト側で必要な作業: 無し。**
- 改善（CS-B2）: **`harness doctor` / `update` / `init` がさらに速くなった**（実測 macOS / bash 3.2: `doctor` 337ms → **253ms**、`update` 829ms → **611ms**、`init` 1.08s → **840ms**。このリポジトリのフル `check` は 62s → **50s**）。3 点: (1) `doctor` の B5（改行）が managed / generated ファイル**ごとに** `tr -d '\r' | wc -c` と `wc -c` を起動していた（`doctor` 1 回が起動する外部プロセス 113 のうち 75）。全対象をつないだバイト数どうしを先に比べ、**違ったときだけ** 1 件ずつ特定する形にした（判定の意味論は同じ。`awk` や bash の文字列比較での一括判定は NUL を含むファイルの CR を見逃すため採らない）。(2) `update` 1 回で `maybe_delegate` → `reexec_if_vendored` → 再実行後の `maybe_delegate` と**同じ `same_script` 判定が 3 回**走っていた（`git` 起動 6 回）。判定結果を持ち回り 1 回にした。(3) `apply_plan` が plan の行ごとに `mktemp` + `rm` を起動していた（88 プロセス）。レンダリングはすべて上書きなので一時ファイルを 1 つ使い回す形にした。**プロジェクト側で必要な作業: 無し**（判定・出力・終了コードは変わらない。`init` 直後の `doctor` が OK=16 FAIL=0、`status` の drift 0 を確認済み）。

macOS 既定の bash（3.2）で `harness init` / `update` / `check` / `gc` が動くようにし、pre-commit の門番（git hooks の実行ビット）が機能していないケースを検出できるようにした版。コードの互換性修正とバグ修正のみで、managed ファイルの移動もマーカー形式の変更も無い。

- 修正（決定 0006。T01）: macOS 既定の bash（3.2.57、Apple がアップデートしない見込み）で `harness init` / `update` / `check` が動くようにした。`bin/harness:355` の `declare -A`（連想配列）が bash 3.2 に無く、`harness init` が `declare: -A: invalid option` で即死していた（実測 pass=9 fail=4 のうち 3 件の根本原因）。連想配列は使わず、一時ファイル + `awk` で path ごとに旧 manifest の sha256 / source_sha256 を引く `old_manifest_field()` に置き換えた（挙動は変えていない）。`harness/scripts/doctor.sh` の `mapfile`（外部コマンド全滅時のフォールバック）も `while read` に置き換えた。`"$var日本語"`（変数展開の直後に非 ASCII が続く形）は bash 3.2 + UTF-8 ロケールで `unbound variable` になる罠で、`bin/harness`（6）・`harness/scripts/doctor.sh`（7）・`harness/scripts/gc.sh`（3）・`tests/doctor.sh`（5）・`tests/seed.sh`（2）・`tests/update.sh`（1）の 24 行を `${var}` に括り直した。`doctor` の B1 は「bash 4 未満なら FAIL」だったが、3.2 を切らない方針に合わせて「3.2 未満なら FAIL」に変え、案内文（`brew install bash` 一択だった）も実態に合わせた。
- 修正（T01）: `bin/harness` の `apply_plan` が、`.harness/manifest.json` の `files` が壊れて 0 行になっている状態（B3 が想定する故障）で `set -e` の下、無言で異常終了することがあった。旧コードは `manifest_entries` を `< <(...)`（process substitution）越しに読んでいたため exit 1 の影響を受けなかったが、bash 3.2 対応で直接読む形に変えた際に同じ耐性が失われていた。`manifest_entries >file || true` にして元の耐性へ戻した。
- 修正（T01。macOS 実機で新規発覚）: `tests/doctor.sh` の C3（node/jq が無くても他の診断が動くことの検証）が、macOS 15+ のように `jq` が `/usr/bin` に `git`/`sed`/`tr` 等と同居する環境で、node/jq のディレクトリごと PATH から外すとそれらまで道連れに消えて誤検知していた。ディレクトリ単位ではなく実行ファイル単位でスタブ化する方式に直した。
- 修正（T01。macOS 実機で新規発覚。決定 0006 が「踏んだら直す」としていたブロッカーの 1 つ）: `tests/doctor.sh` / `tests/update.sh` の `sed -i 'expr' file`（GNU sed 構文）が、`-i` の直後に空でもバックアップ拡張子の引数を要求する BSD/macOS の `sed` では引数解釈がずれ、`invalid command code` で壊れていた。両方の `sed` で同じ結果になる tmp+mv の `sed_i()` ヘルパー（各ファイルに 1 つ）に統一した（6 箇所）。
- 追加（決定 0006。T01）: このリポジトリ自身の検査に、bash 3.2 互換を機械で強制する禁止検査 2 件を追加（`tests/lint-bash-compat.sh` が `bin/harness` / `harness/scripts/*.sh` / `tests/*.sh` を走査）。(a) bash 4+ 専用構文（`declare -A` / `local -A` / `declare -n` / `local -n` / `mapfile` / `readarray`）、(b) 変数展開の直後に非 ASCII が来る形（`"$var日本語"`）。どちらも fast（pre-commit でも走る）で、失敗時に直し方を出力する。
- プロジェクト側で必要な作業: `harness update` で `.harness/bin/harness` と `.harness/scripts/doctor.sh` / `gc.sh`（配布ペイロード）が更新され、他プロジェクトも macOS 既定の bash（3.2）でこれらが動くようになる。**禁止検査 2 件と `tests/lint-bash-compat.sh` はこのリポジトリ専用**（`tests/` は配布ペイロードに含まれないので `harness init` / `update` では入らない）。自分のプロジェクトが bash スクリプトを配り bash 3.2 も支えたいなら、同種の走査を自分の `.harness/checks.sh` に書く（`docs/decisions/0006-support-bash-3-2.md` に判断の経緯と直し方の一覧がある）。
- 追加（決定 0005）: `harness init` が配る `.harness/checks.sh`（seed）に `doctor: FAIL 0` を最初から入れる。seed の検査が実質 1 件（docs の索引の存在確認）しか無く、**プロジェクトが自分で書くまで `harness check` がほぼ無条件に pass する**＝統括の完了判定の 1 本が最初から機能しない状態だった（`task-orchestrate` §1.7 が自分で警告している）。`doctor` はプロジェクトのコードではなくハーネスの導入状態を見るので言語やスタックに依存せず、init 直後は必ず FAIL 0 で通る（`tests/doctor.sh` の D1 が保証）。実測 4.7 秒で、`fast` は付けないので pre-commit は従来どおり。
- プロジェクト側で必要な作業: **既存のプロジェクトには自動では入らない**（`.harness/checks.sh` は seed なので `harness update` は触らない。触るとプロジェクトが書いた検査が消えるため）。取り込むなら次の 1 行を自分の `.harness/checks.sh` に足す: `check      "doctor: FAIL 0"    "bash .harness/bin/harness doctor || { echo 'doctor が FAIL を報告した。上の FAIL 行の「→」に従って直す。'; exit 1; }"`
- 修正（T02）: `harness doctor` の B6（git hooks）が、フックの**存在（`-f`）しか見ておらず、実行できない状態でも `OK` を出していた**。git は実行ビットの無いフックを黙って無視する（`hint: ... was ignored because it's not set as executable` が 1 行出るだけで commit は成功する）ため、「pre-commit で速い検査が回っている」つもりのまま一度も回っていない状態に緑が出ていた。これはハーネスの根幹（「`harness check` が完了の客観条件」）の入口が黙って無効化される穴なので、次の 2 つを見るようにした: (a) **git index の mode**（`100755` か。clone した先に配られる値なので OS を問わず意味がある）、(b) **作業ツリーの `-x`**。ただし (b) は `core.filemode=false` のとき（**Windows の Git の既定**）は見ない。そこで見ると Windows で全員に偽の警告が出て、本物の警告が読み飛ばされるため。直し方は追跡状態で出し分ける（未追跡なら `chmod +x` だけ。`git update-index` は未追跡ファイルには使えない）。**重大度は当初 WARN に据え置いたが、下の T04 で FAIL に上げた。**
- 変更（決定 0007。T04）: 上の B6 の重大度を **WARN から FAIL** に上げた。実行できない状態は劣化ではなく**検査の門番が不在**という状態であり、WARN のままでは `doctor` の総括行に `WARN=1` が出るだけで `harness check` は緑のままになる（このリポジトリ自身が数セッション見逃したのと同じ見落とし方を、既存プロジェクトでも許すことになる）。「`core.hooksPath` が未設定、または `.githooks/pre-commit` 自体が無い」ケースは対象外で、従来どおり WARN のまま（判定条件・直し方は T02 のまま変えていない）。配布 seed（`harness/checks.seed.sh`）には実行ビット専用の検査を**足していない**。決定 0005 で seed に既に入っている `doctor: FAIL 0` が、この FAIL を自動的に拾うため（検査を二重に持たない）。判断の経緯は `docs/decisions/0007-hook-not-executable-is-fail.md`。
- 修正（T02。macOS 実機で実証。tech-debt #8）: `harness gc` の日付判定が `date -d`（GNU 専用）だけを試し、失敗を握り潰していたため、**macOS では日付に依存する判定（handoff の鮮度・`plans/active/` の放置日数・state の放置・references の古さ）が全部無言でスキップされ、`gc` が「問題なし」と報告していた**。エラーも警告も出ないので、gc が仕事の半分をしていないことに気づけない出方だった。GNU（`date -d`）と BSD/macOS（`date -j -f`）の両方言に対応し、**それでも読めなかった日付は必ず WARN で報告する**（黙って飛ばすのをやめる）。あわせて `最終更新:` 行は行頭の `YYYY-MM-DD` だけを日付として読む（`最終更新: 2026-09-20（題材 …）` のように後ろへ一言添える書き方が実際にあり、行の残り全部を日付扱いすると新しい WARN が偽陽性になるため）。
- 修正（T02。macOS 実機で新規発覚）: `curl -fsSL <公開 URL>/bin/harness | bash -s -- init`（README が案内する導入経路）で、**標準入力から実行すると `${BASH_SOURCE[0]}` が設定されず** `set -u` のもとで `BASH_SOURCE[0]: unbound variable` を出していた。`self_repo()` では command substitution の subshell が死ぬだけなので**エラーを出しながら処理は続く**という分かりにくい出方をし、`harness self-install` に至っては「標準入力からは self-install できない」と案内する `die` に**到達する前に**落ちていた（案内が一度も読まれない）。5 箇所の参照を `${BASH_SOURCE[0]:-}` にし、標準入力からの `help` は短縮版の usage を出す。
- 追加（T02）: このリポジトリ自身の検査 3 件（`tests/githooks.sh` / `tests/gc.sh` / `tests/stdin.sh`）と `tests/doctor.sh` の B6 シナリオ 3 件、`tests/update.sh` の U13。**`harness gc` にはこれまで実行経路の検査が 1 つも無く**（`harness check` の経路にも `tests/` にも無い）、壊れていても誰も気づかなかった（tech-debt #8 の本体はこの穴）。`tests/gc.sh` がその経路になる。B6 の 3 シナリオは「作業ツリーの実行ビット欠落」「index mode が 100644」「`core.filemode=false` では警告を出さない（Windows の偽警告の回帰）」。
- プロジェクト側で必要な作業: `harness update` で `.harness/bin/harness` と `.harness/scripts/doctor.sh` / `gc.sh` が更新される。**そのうえで自分のリポジトリの `.githooks/pre-commit` が git index で `100755` になっているか確認すること。** `git ls-files -s .githooks/pre-commit` が `100644` なら、そのリポジトリでは pre-commit が（clone した全員のところで）一度も走っていない。直し方は `chmod +x .githooks/pre-commit && git update-index --chmod=+x .githooks/pre-commit` でコミットする。`harness init` / `update` は作業ツリーに `chmod +x` するが、**index の mode は git add 時の `core.filemode` 次第**なので、Windows（既定 `false`）でコミットされたリポジトリは `100644` のまま配られている。更新後の `harness doctor` はこれを **FAIL** で指摘する（決定 0007。T04。当初は WARN の予定だったが本リリースまでに FAIL へ上げた）。**`doctor: FAIL 0` を検査に組み込んでいるプロジェクトでは、この 1 点だけで `harness check` が一度赤くなる。** これは意図した動作（もともと機能していなかった検査の門番を可視化する）で、赤は「壊した」ではなく「もともと壊れていたものを可視化した」。上の直し方でコミットすればすぐ直る。
- 修正（最終レビュー指摘。T05）: `harness doctor` の B6 が、`core.hooksPath` は正しく `.githooks` を指しているのに `.githooks/pre-commit` 自体が無い状態で、「hooksPath が `.githooks` になっていない」という事実と矛盾した前置きと、no-op になる `git config core.hooksPath .githooks`（現在値はもう正しいので実行しても何も変わらない）を直し方として出していた（実機で再現）。hooksPath 未設定のケースと pre-commit 欠落のケースを別の分岐に分け、後者は B4 と同じ「`harness update` で復元する」を出す。他の B6 分岐（未設定 / `.git` 無し / 実行不可 / index mode 100644 / `core.filemode=false`）の判定・文言は変えていない。
- 修正（最終レビュー指摘。T05。このリポジトリ専用）: `tests/doctor.sh` の C3（node/jq が無くても他の診断が動くことの検証）のスタブ化が、`ln -s` の失敗を `2>/dev/null` で握り潰すだけでフォールバックが無かった。Windows の Git Bash（MSYS2）は非特権ユーザー・Developer Mode 無効では symlink 作成に失敗するため、T01 が macOS の PATH 丸ごと除外方式で踏んだのと同型の「node/jq と無関係な理由で診断が総崩れ」が今度は Windows で再発しうる状態だった。`ln -s` が失敗したら `cp` にフォールバックし、1 ファイル単位の失敗（実測: 読み取り制限つき setuid バイナリで cp が Permission denied になるケースがある）では全体を失敗にせず、1 件も stub 化できなかったときだけ失敗を返すようにした。
- 修正（最終レビュー指摘。T05。このリポジトリ専用）: `tests/lint-bash-compat.sh`（bash 3.2 互換の禁止検査）が `harness/checks.seed.sh`（`harness init` が各プロジェクトの `.harness/checks.sh` として配る配布ペイロード）を走査対象から漏らしていた。manifest 上 `ownership: seed` でドリフト検知の対象外でもあり、他のどの検査にも拾われていなかった（`declare -A` を仕込んでも rc=0 のまま通ることを実機で確認）。走査対象に追加した。

## [0.5.0] - 2026-09-18

`harness doctor` を題材にした dogfood で見つかった、**統括の手順の穴 3 件**を `task-orchestrate` と `reviewer` の役割文へ昇格させた版。コードの変更は無い。

- 変更（スキル）: `task-orchestrate` §2.1 の実装役への指示テンプレに 2 行追加。**検査は前面（フォアグラウンド）で回す**（裏プロセスで走らせて自分の完了待ちにすると止まる実例があった）。**利用者に影響する変更を入れたら `CHANGELOG.md` の `[Unreleased]` に書く**（これが無かったため、あるタスクの変更が版を切る段で取りこぼされかけた）。
- 変更（スキル）: `task-orchestrate` §3.2。統括がレビュアーから受け取る要約に **修正コスト（高 / 低）** を必ず含める。§3.4 の反証の条件（「報告者が 1 体だけ」かつ「修正コストが高い」）は、統括が report 本文を開かない規律と組み合わせると、要約に修正コストが無いと判定できなかった。
- 変更（スキル / 役割文）: レビュアーと反証役の**モデルは既定で下位**（統括だけ上位を保つ）。根拠を「コードの該当行かテストの出力」に縛ってあるので下位で足りる。上位モデルを観点ぶん並列に起動するとセッションのレート上限に当たり、実測で 4 体中 3 体が起動直後に停止して報告が 1 件も残らなかった。止まったレビュアーは破棄せず、上限のリセット後に「中断地点から再開」を送れば文脈を保ったまま続けられる、という復旧手順も書いた。
- プロジェクト側で必要な作業: `harness update` で `task-orchestrate` スキルが更新される。`docs/roles/reviewer.md` は seed（プロジェクトの資産）なので **`update` では更新されない**。自分で直すなら `harness diff` で新版との差を見て取り込む（報告の形式に「要約には修正コストを入れる」、冒頭に「モデルは既定で下位」の 2 点）。Claude の `.claude/agents/reviewer.md` は `docs/roles/reviewer.md` から生成されるので、そちらを直してから `update` する。

## [0.4.0] - 2026-09-18

`harness doctor` の追加と、`update` の復元・`source` の機械ローカル化を仕上げた版。

- 追加: `harness doctor`（`scripts/doctor.sh`）。環境とハーネス導入状態を機械的に診断する（bash/git/node/jq、manifest、改行、git hooks、AGENTS.md マーカー、Claude/Codex アダプタ、source の新版、`.gitignore`）。LLM は使わず報告のみ、自動修復はしない。終了コードは 0=問題なし/WARN のみ、1=FAIL あり、2=未導入。`harness init` の最後の案内にも `harness doctor` を促す 1 行を追加。
- 変更（挙動。決定 0002）: `harness update` が、変更済みの managed / generated を `.harness/conflicts/` へ退避するだけで放置せず、**正本の内容に復元する**（変更前は `.harness/backup/<ts>/` へ退避し、`restore <path>` と退避先を出力。集計に `restored=N` を追加）。`AGENTS.md` は managed ブロックだけを現行版に戻し、ブロック外のプロジェクトの記述は触らない。重複した managed ブロックは 1 対に畳む。`CLAUDE.md` は import スタブ扱いで、`@AGENTS.md` の行だけを保証して中身は残す。`seed` と「manifest に無いのに存在するファイル」の扱いは従来どおり（触らない / conflicts）。
- 修正: 内容の比較をフィルタ無し（生バイト）の `git hash-object --no-filters` に統一。素の `git hash-object` は `.gitattributes` の `text eol=lf` と `core.autocrlf` を通すため、CRLF 化しただけの導入コピーを「未変更」と誤判定していた（`harness status` の MODIFIED 判定、`update` の上書き判断、検査 "installed copies in sync" が揃って騙されていた）。
- 修正: `AGENTS.md` の `end` マーカーが失われていると、`update` が begin から末尾までを managed ブロックと見なしてプロジェクトの記述ごと消していた。今は begin の 1 行だけを落とし、残骸はファイルに残して案内する。
- 追加: `tests/update.sh`（このリポジトリ専用の検査 "update scenarios"、12 シナリオ）。所有権の規則の回帰を押さえる。
- 変更（挙動。決定 0004）: `.harness/manifest.json` の `source` は共有値（既定は公開リポジトリの URL）に固定し、機械依存の絶対パスは書かない。その PC / その worktree だけの source は `.harness/source.local`（gitignore 対象）か環境変数 `HARNESS_SOURCE` に置く。解決順は 環境変数 `HARNESS_SOURCE` > `.harness/source.local` > `manifest.json` の `source`。旧形式（`source` に絶対パス）で導入されたプロジェクトは、`harness update` が自動でその値を `.harness/source.local` へ移し、manifest を共有値に直す。`harness doctor` の B10 は解決結果を診断し、source が辿れなければ WARN、manifest に絶対パスが残っていれば別途 WARN。
- 修正: `harness doctor` の頑健性 4 件。B8 は `.claude/agents/*.md` の欠落時に B8 自身の行として FAIL を報告する（従来は B4 の汎用行に譲っていて、B8 を見ても項目が消えて見えた。B9 と同じ形に揃えた）。B10 は source の `VERSION` を使う前に書式検証（版番号らしい形式か）と長さ制限をし、版番号の形式でなければ WARN に倒して無関係な内容や長文を出力に丸ごと出さない。ヘッダ契約に `INFO` を明記し、集計行に `INFO=N` を出す（判定には影響しない参考情報）。doctor はオプションを取らないため、未知の引数（`--fix` / `--json` 等）を黙って無視せず usage を出して環境不備と同じ非 0 で終わる。
- 追加: このリポジトリ自身の検査 2 件。`.harness/checks.sh` に "doctor: FAIL 0"（このリポジトリの `harness doctor` が FAIL 0 で通ることを検査する。従来は使い捨てプロジェクトへの init 直後だけを見る "doctor scenarios" しか無く、自分自身の導入状態は誰も検査していなかった）と、fast 検査 "manifest source is shared value"（決定 0004 の回帰防止。manifest の `source` が機械依存の絶対パスへ戻ったら pre-commit（`harness check --fast`）で止める）を追加。
- プロジェクト側で必要な作業: `harness update` で `doctor.sh` が入る。**次回の `update` は、これまで「未変更」と誤判定されていた CRLF のファイルと、手で直した managed / generated を正本の内容に戻す**（変更前は `.harness/backup/<ts>/` に残る）。残したいローカルの変更があるなら、先に `harness diff` で確認し `harness upstream <path>` で正本へ戻してから `update` する。manifest の `sha256` は自動で書き直されるので手作業は不要。ローカル clone を `source` にしていたプロジェクトは、次回の `update` が自動でその絶対パスを `.harness/source.local` に逃がすので追加の作業は無い。ただし別 PC や worktree などその絶対パスが存在しない環境で `update` するときは、先に `.harness/source.local` に自分の clone の絶対パスを書くか、`HARNESS_SOURCE=<clone した絶対パス>`（worktree で作業するときは `HARNESS_SOURCE=$(pwd)`）を付けて実行する。

## [0.3.0] - 2026-09-17

配管の残りを埋め、このリポジトリ自身に導入した版。

- 追加: `harness gc`（`scripts/gc.sh`）。handoff の鮮度、索引にあるが無い doc / あるが索引に無い doc、docs 内のリンク切れ、放置された `plans/active` と `.harness/state`、未着手の負債、管理ファイルの drift、古い references を一覧にする。`--strict` で CI 用に exit 1。判断と修正はしない。
- 追加: `.claude/settings.json` の自動マージ（node があるとき）。断片の `permissions.deny` と、command に `.harness/` を含む hooks だけを差し込み、プロジェクトの項目は保持。上書き前にバックアップ。無いときは手順を案内。
- 追加: このリポジトリ自身に `harness init` で導入（dogfood）。`.harness/checks.sh` に 8 件の検査（構文、JSON、スキル名、AGENTS.core.md の行数、VERSION と CHANGELOG の整合、導入コピーとペイロードの同期、init のスモークテスト）。`docs/` に architecture / learnings / tech-debt / decisions 0001 / handoff を記入。
- 変更: origin を HTTPS に切替（この PC の運用）。
- プロジェクト側で必要な作業: `harness update` で `gc.sh` が入り、Claude を使うプロジェクトでは `.claude/settings.json` に deny と SessionStart hook が差し込まれる（バックアップは `.harness/backup/`）。不要なら該当項目を削除してよいが、次の update で再度差し込まれる。

## [0.2.0] - 2026-09-17

ワークフローを実際に回せるようにした版。

- 追加: `task-orchestrate` スキル。準備 → 反復（1 セッション = 1 タスク）→ 最終レビュー を `.harness/state/` の JSON で管理する統括の手順。実装役への指示テンプレート、再試行（新しい 1 体に失敗出力を渡す、3 回で人へ）、レビューの重複排除と反証の 3 縛りを含む。
- 追加: Codex 用の役割スキル生成。`docs/roles/{implementer,reviewer}.md` から `.agents/skills/role-<name>/SKILL.md` を生成（generated。生成元が変われば再生成）。
- 変更: `AGENTS.core.md` と `docs/roles/README.md` が `task-orchestrate` を指すように。orchestrator の準備フェーズに「state を雛形からコピー」を明記。
- プロジェクト側で必要な作業: `harness update` で `task-orchestrate` と `role-*` スキルが入る。追加の手作業なし。

## [0.1.0] - 2026-09-17

CLI 実装版。`bin/harness`（bash。依存は git と bash だけ）。

- 追加: `harness init | update | status | diff | upstream | check | version`。所有権 managed / seed / merge / generated を manifest（1 エントリ 1 行の JSON、`src` で逆マッピング）で追跡。
- 追加: CLI 自身を `.harness/bin/harness` としてプロジェクトに同梱。clone した別 PC では `bash .harness/bin/harness update` がそのまま動く。source は ローカルパス か git URL（`~/.cache/agent-harness/` に clone）。
- 追加: init が `.gitignore`（state / backup / conflicts）と `.gitattributes`（`.harness/**` 等を LF 固定。Windows の autocrlf 対策）を書く。サブディレクトリ `AGENTS.md` の隣に `CLAUDE.md` アダプタを自動生成。`docs/roles/{implementer,reviewer}.md` から `.claude/agents/*.md` を生成。`core.hooksPath=.githooks` と pre-commit（`check --fast`）を設定。
- 決定: マーケットプレイス配布は採用しない（Claude 専用でリポジトリに入らないため）。DESIGN.md §10 #8。
- 追加: `harness self-install`（`harness` を PATH に置く。Windows は `harness.cmd` シムも置き、PowerShell / cmd から使える）。PATH 上の `harness` はプロジェクト内では同梱コピーへ委譲する。プロジェクトにも `.harness/bin/harness.cmd` を同梱。
- 追加: `harness` スキル（`/harness status` のようにセッション内から CLI を実行し、結果を解釈して次の行動を案内する）。
- 変更: `AGENTS.md` のマーカー版は CLI が VERSION から埋める（`AGENTS.core.md` の `v=` を手で合わせる必要が無くなった）。
- 設計: DESIGN.md を 2 部構成に書き直し。第 I 部「ワークフロー」（主役。SmartHR 型の遂行手順）、第 II 部「配管」（配布・更新、最小限）。DeNA 型のログ・メモリ採掘は非ゴールに。次の一手は `task-orchestrate` スキルと Codex 用役割スキルの生成（§11）。
- 修正（検算で発見）: 相対パスの `--source` を絶対パスにして保存（別ディレクトリからの update が壊れていた）。同梱 CLI 自身を update で上書きすると実行中の bash が壊れた内容を読む問題を、一時コピーからの再実行で回避。Windows で `C:/`・`/c/`・`/tmp` のパス形式が混在して同一ファイル判定（文字列比較・`-ef`）が失敗していたため、内容ハッシュでの判定に変更し、`git rev-parse` の結果を `cygpath -u` で正規化。
- 未実装: `harness gc`、`.claude/settings.json` の自動マージ（断片を `.harness/adapters/claude.settings.fragment.json` に置き、手で反映）。
- プロジェクト側で必要な作業: なし（初回配布）。

## [0.0.1] - 2026-09-17

設計版。CLI は未実装。

- 追加: `DESIGN.md`（設計）、`harness/AGENTS.core.md`、`harness/docs-template/`（索引・handoff・architecture・plans・decisions・learnings・tech-debt・references・rules）、スキル 3 本（session-catchup / session-handoff / harness-maintain）、`harness/scripts/check.sh` と `checks.seed.sh`、アダプタ README（claude / codex）、`manifest.example.json`。
- 追加（同日、対話で決定）: SmartHR 型ワークフローの取り込み。`docs-template/roles/`（orchestrator / implementer / reviewer）、`docs-template/spec/`、`state-template/`（progress.json / stages.json）。未決事項 7 件を決定ログに変換（DESIGN.md §10）。
- 追加（同日、検算で修正）: `harness/scripts/session-start.sh`（Claude の SessionStart hook から呼ぶ補助）。所有権に `generated`（seed から生成されるアダプタ出力。生成元のハッシュも追跡）を追加。Codex のサブディレクトリ AGENTS.md は cwd 基準で読まれる事実を反映（DESIGN.md §2 の正本の形式表、rules 雛形、Codex アダプタ README）。SmartHR 原文との突合で `roles/`・`state-template/`・`checks.seed.sh` を修正（反証の 3 条件、戻り値の絞り込み、検査は回避手段も塞ぐ）。再試行は「新しい 1 体に失敗出力を渡す。統括のセッションは切らない」で統一。
- プロジェクト側で必要な作業: なし（まだ配布していない）。
