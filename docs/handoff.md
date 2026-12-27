# handoff — 現在地

最終更新: 2026-12-28（push 済みの範囲は `git status -sb`）

## いま何をしているか（1〜3 行）

導入先（render-riff）の session からの要望を受けて、実装役の token を減らす変更を続けて出した（決定 0024〜0027）。各リリースの後に render-riff の session（`timeline-extrapolation-default-decision`）へ通知している。2.14.0 では issue #27 を閉じた。**決定 0027 の Codex 側は実測で deny のままにした**（hook の `ask` は非対応で素通りする。`harness/adapters/codex/README.md`）。

2026-12-23 に 2 つ出した。2.14.2 は、スキルと役割文に残っていた導入先に無い文書への参照と、手順どうしの食い違いを直した。2.15.0 は、push 先が公開リポジトリか確認できないときに、秘密情報・登録済みの語・未確認の固有名詞の候補があれば push を止める（決定 0028）。

2026-12-24: 目的と goal を渡して AI に自律的に進めさせる方向へ、順に足すことにした（ユーザーが同意）。(1) Stop hook の関門と force push の穴（2.17.0。決定 0030。済み）、(2) CI と PR ごとの自動レビュー、(3) 管理用セッション（決定 0029 の見直し）。後の段は前の段の検査に頼るので、順番は変えない。2.17.1 では、`push-gate.sh --stamp` がレビューしていない別のブランチにも印を付けていたのを直した（決定 0014 の追補）。

2026-12-26: 複数の導入先で指示のやりとりが細かい、という相談に答えた。直近 2 週間の指示 638 件のうち 34% が「ok」などの承認だけだった。対象の 5 つとも handoff に NEXT があり、詰まっていたのはタスクの不足ではなく、取り込みと push のたびに確認する決まりと、たまった目視だった（どちらが何件の承認を生んだかは数えていない）。個人用の共通指示（このリポジトリの外）に事前承認の範囲を書き、導入先 2 つの「毎回確認」を書き換えた。ハーネス側の変更はまだ無い。NEXT の 1。

2026-12-27: 多数のタスクを一気に進めるときの流れを、ユーザーと決めた。(1) 会話をまたぐ調整（起動、待ち行列、同時に動かす数の上限、取り込みの順番）は導入先のアプリ、会話の中の決まり（分け方、完了条件、検査、レビュー）はハーネスが持つ。(2) 目視の前に既定ブランチへ取り込んでよい。その前に検査と AI の差分レビューを 1 回通し、「完了」にするのは人だけ。(3) 2.18.0 で、起動の要否によるタスクの分け方と `human_check` を足した。(1) と (2) は導入先のアプリで実装中で、同じ日に、統括をメインセッションにする手順を `task-orchestrate` に足した（2.19.0。決定 0031。試用中）。NEXT の 10。

2026-12-27 夜〜28: 目標をユーザーと決めた。**メインの会話は、チャットのように、追いかけの指示をなるべく即時に処理する。** 統括が自分でマージしない決まり（2.25.0）と、調査を裏の subagent に任せる決まり（2.26.0）を足した。どちらも push していない。待ち時間を無くす仕組みは導入先のアプリの仕事で、そちらで実装中。ハーネスに残る作業は、アプリに入った後の通しだけ。NEXT の 10。

## 状態

| 項目 | 状態 | 出典 |
|---|---|---|
| ブランチ | `main`（2.27.0）。origin との差は出典のコマンドで確かめる | `git status -sb` |
| VERSION | 2.27.0 | `VERSION`, `CHANGELOG.md` |
| 検査 | 全件 pass が期待値。リリース前は `--full` | `bash .harness/bin/harness check --full` |
| `harness doctor` | FAIL 0 が期待値 | `bash .harness/bin/harness doctor` |
| 導入コピーの drift | なし | `bash .harness/bin/harness status` |
| 決定 | 0001〜**0032** | `docs/decisions/README.md` |
| 計画 | `docs/plans/active/` に 5 件（auto-update / check-speed-2 / payload-containment / push-review-project-criteria / task-test-scope）。このセッションでは触っていない | `ls docs/plans/active/` |
| 技術負債 | 未着手は表の「未着手」の行 | `docs/tech-debt.md` |

## NEXT（依存順。順序制約があれば明記）

1. **指示のやりとりを減らす手順を導入先 1 つで試す** 答えや目視を待つタスクを飛ばして、待ちに左右されないタスクを先に進める手順。承認だけの返事の割合が減ったら `task-orchestrate` に入れる。「1 件ずつユーザーに確認する。まとめて聞かない」は、結果を待たずに 2.27.0 で外した（決定 0029 の追記）。残る「承認待ちのレーンがあるうちは次の機能を始めない」との食い違いは、そのとき決める。結果しだいで 6〜8 の順番も見直す。 続ける仕組みは自作せず、Claude Code の `/goal`（<https://code.claude.com/docs/en/goal.md>、2026-12-26 確認）を使う。タスクごとに `/goal` を付けて送るのは導入先のアプリの仕事で、導入先 1 つに入った（2026-12-26。設定は既定オフ）。ハーネスが持つのは、検査できる完了条件の書き方と検査だけ。
   - 実測（2026-12-26、Claude Code 2.1.358、使い捨てリポジトリ）: `claude -p` の stream-json 入力でも `/goal` は続き、Stop hook の関門（決定 0030）とも一緒に動いた。`/goal` の続行では差し戻しの回数が数え直されないので、検査を回さないまま 3 回差し戻すと 1 回は通し、次の変更からまた差し戻す。通した時点で終わると未検査のまま残りうるので、完了条件に「`harness check` が通った出力を示す」と書く。`/goal` の判定は会話しか見ない。
   - 決めたこと（2026-12-26）: 完了条件の書き方は `task-orchestrate` と計画のひな形に書いた（2.17.2）。関門の数え方は直さない（決定 0030 の追補）。同じ導入先で `STOP_CHECK=always` を有効にした。次は、承認だけの返事の割合と、差し戻しが見つけた抜けの数を 1〜2 週間後に数える。
2. **render-riff からの返事を待つ** 2.13.0（spec 単位の既知の失敗、`HARNESS_CHECK_RELATED_FILES`）と 2.14.0（ask）を通知済み。向こうが `harness update` して試した結果、手直しの要望が来たら対応する。
3. **Codex の ask を見直す条件を見張る** Codex の PreToolUse hook が `permissionDecision: "ask"` に対応したら、`harness/adapters/codex/deny.sh` の `reset --hard` と `branch -D` を ask に揃える（決定 0027 のやり直す条件 a）。
4. **2026-10-07 時点からの持ち越し（未確認）** 0.10.1 の実機確認（implementer が `CLAUDE_CODE_SUBAGENT_MODEL` で走るか）、統括の既定モデル方針の書き戻し、dogfood で見つかった 2 つの想定外（`DESIGN.md` §11）。その後のリリースで片付いたかは確かめていない。着手前に決定 0011・`DESIGN.md` §11 と照らす。
5. **2.15.0 を導入先で確かめる** `docs/roles/orchestrator.md` は seed なので、task-orchestrate を使う導入先には 2.14.2 の変更を手で写す。自前の `.githooks/pre-push` がある導入先では関門が動かないので、`harness doctor` の案内に従う。
6. **2.16.0 の流れを実際の 1 機能で試す** どれか 1 機能を決定 0029 の流れで通し、統括の書き戻し漏れ・取り込み後に落ちた検査・目視の後の手戻り・レーンを移る手間を数える。擬似的な検証で確かめていない範囲は決定 0029 に書いた。
7. **このリポジトリで Stop hook の関門（2.17.0）を使ってみる** 差し戻しが本当の抜けを見つけた回数と、待ちが増えただけの回数を数える。抜けを見つけたら導入先に勧める。
8. **CI と PR ごとの自動レビュー** 7 の後。どの検査を CI で回すか（全検査は手元で約 3 分）、レビューの観点の置き場（`push-review-project-criteria` の未確定事項 1。候補に `REVIEW.md` を足す）をユーザーと決める。
9. **破棄系（`git restore` / `git clean` / `git checkout -- .` / `git stash drop`）の扱い** 決定 0030 で保留にした。`ask` は auto モードの `claude -p` で効くことを確かめてある。
10. **スレッドで進める手順（`threads.md`。2.26.0。試用中。決定 0031）を、実際の要望 1 つで通す** 統括をメインセッションにし、タスクごとの worktree を並行で進める。worktree を管理する CLI のある環境で小さな要望を 1 つ通し、返事が要った回数（操作の承認と文章を分ける）、取り込み後の手戻り、統括の context の要約の回数を数える。導入先のアプリでも同じ数え方で 1 つ通す予定。結果で、採用か見直しかを決める（条件は決定 0031）。
   - 2026-12-27 に別の AI が通し読みし、指摘を受けて `threads.md` に書き直した（2.19.1）。使い捨てのプロジェクトで subagent の手段を 1 回通した。通していない範囲は決定 0031。
   - 2.20.0 で分け方の決まりを足した（まだ通していない）。通すときは、同時に動いた数、検査の時間切れ、取り込み待ちの時間も控え、既定の上限 3 を変えるかを決める。
   - 2.25.0 で、統括が自分でマージをしない決まりを、2.26.0 で、調査を裏の subagent に任せる決まりを足した（まだ通していない）。通すときは、統括の 1 回の応答の長さと、指示が待たされた時間も控える。
   - アプリ側の状態（2026-12-28 00:28 に向こうの会話の記録で確認）: CLI の実測は済み。裏の処理だけが残っている間は 0.5〜1.0 秒で返事が始まり、ツールの実行中に送った指示はそのツールの直後に読まれる。「次の指示をすぐ届ける」と「終わったタスクをメインの会話に報告する」が実装中。その後に、会話の道具と、道具の説明文に役割を書くタスクが続く。案を待たずに始める動きは入っている（画面では未確認）。
   - 通すのは上の 4 つがアプリに入ってから。完了条件は「裏で調査か検査が動いている間に指示を送ると、10 秒以内に最初の返事が出る」（10 秒は仮の値）。調査の上限 3 が妥当かも見る。
   - 導入先のアプリで返事が多かった主な原因は手順ではなく、承認モードが手動で始まる不具合だった（21 タスクで承認 76 回。自動のモードでは 0 回）。数えるときはモードを先に確かめる。
11. **「base に取り込む前だけ回す検査」を `checks.sh` で指定できるようにする** 導入先のアプリの session からの要望（2026-12-28。急ぎではない）。印の付いた検査は途中の `--since` では飛ばし、件数と回し方を出す。取り込み前の実行は `harness check` の引数で選ぶ。ファイルを消した変更では `related` を使わず本来のコマンドが回る点も、印があれば避けられる。きっかけの実測: 全部で約 6 分のうち 203 秒が画面の通し試験で、実装役が 1〜2 回、取り込み前にアプリがもう 1 回、同じ検査を回していた。向こうは自前の環境変数でしのいでいて、入ったらこちらに合わせる。

## 別の PC で再開するとき

**スキルには 2 系統あり、配られ方が違う。**

| 系統 | 置き場 | 別 PC へは |
|---|---|---|
| ハーネスのスキル（`session-catchup` / `session-handoff` / `task-orchestrate` / `harness` / `harness-maintain`） | **各プロジェクトの `.claude/skills/`**（コミット対象） | **clone で付いてくる。作業不要** |
| 汎用スキル（`context-catchup` / `task-eta` / `orchestrator-model-split` / `skill-creator` / `blog-review` / `game-*` など） | **マシン全体の `~/.claude/skills/`** | **`agent-skills` を clone して installer を回す** |

### git に乗らないもの（再作成が要る）

| | どうするか |
|---|---|
| **`.harness/source.local`** | `echo '<clone した絶対パス>' > .harness/source.local`。無いと `update` / `diff` / `upstream` が公開 URL を見に行く。`doctor` が WARN で直し方ごと案内する |
| **`core.hooksPath`** | `git config core.hooksPath .githooks`。`.git/config` は clone で引き継がれない |
| ~~`.githooks/pre-commit` の実行ビット~~ | **T02 で不要になった。** index が 100755 になったので clone しただけで実行ビットが付く。`doctor` の B6 も実行可否まで見る（`core.filemode=false` の Windows では偽警告を出さない） |
| `.harness/state/` | **`timing-anywhere`（完了）のものが残っているだけ。** 確定事項はすべて docs に書き戻してあるので**捨ててよい**（次の題材を始めると `state-template` から作り直される） |
| **`~/.claude/settings.json`** | このリポジトリの外。`env.CLAUDE_CODE_SUBAGENT_MODEL`（opus）と `effortLevel`（high）はここ。**implementer / reviewer がどのモデルで走るかはこの設定で決まる**（0.10.1 以降、生成物はモデルを固定しない） |

### macOS の場合

**もう `brew install bash` は要らない**（決定 0006 で bash 3.2 を切らないと決め、T01 で 27 箇所を直した）。素の `/bin/bash`（3.2.57）で `init` / `doctor` / `check` がすべて通る。

再発を止める検査が 2 件入っている。**新しく bash を書くときはこれに従う**:

- `bash tests/lint-bash-compat.sh forbidden-syntax` — `declare -A` / `local -A` / `declare -n` / `local -n` / `mapfile` / `readarray` を締め出す
- `bash tests/lint-bash-compat.sh nonascii-var` — `"$var日本語"` を締め出す（**bash 3.2 + UTF-8 では変数名にマルチバイトの先頭バイトが食い込んで `unbound variable` になる**。`${var}` と括れば通る）

対象は `bin/harness`・`harness/scripts/*.sh`・`tests/*.sh`。**`harness/adapters/` は対象外**なので、そこに書くときは自分で気をつける。

`sha256sum` と `jq` は macOS 15 以降なら Apple 提供のものが `/sbin` / `/usr/bin` にある。**古い macOS（15 未満）は未検証**。

### 手順

```bash
git clone https://github.com/takumifukasawa/agent-harness.git
cd agent-harness
echo "$(pwd)" > .harness/source.local
git config core.hooksPath .githooks
/bin/bash .harness/bin/harness doctor  # FAIL 0 が期待値
/bin/bash .harness/bin/harness check   # 全件 pass が期待値（件数・所要時間はこのコマンドで確認）
# 実行ビットは index に入っているので chmod は要らない（0.6.0 以降）
```

## 未確定事項（人間の判断待ち）

- **統括（メインセッション）の既定モデルを Opus 5.5 にし、Fable 5.1 を「上げる先」にする方針。** 2026-09-29 のチャットで合意寄りだが、`/model` の切り替えはユーザーの手作業で、まだ実施されたか不明。根拠: Anthropic の Opus 5.5 発表（2026-09-22）の 9 項目ベンチはすべて Opus 5.5 が上、ただし発表自身が「ほとんどの仕事で Fable 5.1 と同水準」「実利用での差はスコアが示すより小さい」と注記。公式モデル一覧のレイテンシ区分は Opus 5.5 = Moderate、Fable 5.1 = Slower。**書き戻し先の候補**: `AGENTS.md` のプロジェクト固有節に「`task-orchestrate` の上位 = fable、下位 = opus / sonnet。統括ごと Fable に上げるのは長い自律実行・分解が難しい曖昧な仕様・Opus 5.5 の xhigh でも足りない時」と 1 行。ハーネス本体の文書は「上位・下位」の相対表現なので変更不要。
- **`.harness/state/` の `timing-anywhere` 分を捨てるか。** 確定事項は docs に書き戻し済みなので捨ててよい状態（2026-10-07 時点）。

## このセッションで触らなかったが確認したもの

- **`docs/plans/active/` の 5 件**: 中身は見ていない。このセッションの変更（2.11.0〜2.14.0）はどの計画にも属さない単発の要望対応。
- **`harness/AGENTS.core.md`**: 60 行で上限ちょうど。2.15.0 まで行数は増やしていない。次にルールを足すときは既存の行を削る。
- **`docs/tech-debt.md`**: 負債の増減なし（2.13.0 で既知の失敗の書式のコメントだけ雛形 `harness/docs-template/tech-debt.md` に足した）。
