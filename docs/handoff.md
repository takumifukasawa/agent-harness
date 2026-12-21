# handoff — 現在地

最終更新: 2026-12-21（2.11.0〜2.14.0 を出した。実装役の検査を `harness check --task` 1 つにし、検査を最速・token 最安に見直すスキル `check-tuning` を配り、既知の失敗を spec 単位で書けるようにし、Claude の `git branch -D` / `git reset --hard` を deny から ask に移した。**別の session が 2.14.1 を main に積んだが、まだ push されていない**）

## いま何をしているか（1〜3 行）

導入先（render-riff）の session からの要望を受けて、実装役の token を減らす変更を続けて出した（決定 0024〜0027）。各リリースの後に render-riff の session（`timeline-extrapolation-default-decision`）へ通知している。2.14.0 では issue #27 を閉じた。**決定 0027 の Codex 側は実測で deny のままにした**（hook の `ask` は非対応で素通りする。`harness/adapters/codex/README.md`）。

## 状態

| 項目 | 状態 | 出典 |
|---|---|---|
| ブランチ | **`main`。origin より 2 commit 先**（`4ac90f9` と merge の `31b3e16` = 2.14.1。別の session の作業。push するかはその session かユーザーが決める） | `git status -sb` |
| VERSION | 2.14.1（push 済みは 2.14.0、`a4f6fca`） | `VERSION`, `CHANGELOG.md` |
| 検査 | 全件 pass が期待値。リリース前は `--full` | `bash .harness/bin/harness check --full` |
| `harness doctor` | FAIL 0 が期待値 | `bash .harness/bin/harness doctor` |
| 導入コピーの drift | なし | `bash .harness/bin/harness status` |
| 決定 | 0001〜**0027** | `docs/decisions/README.md` |
| 計画 | `docs/plans/active/` に 5 件（auto-update / check-speed-2 / payload-containment / push-review-project-criteria / task-test-scope）。このセッションでは触っていない | `ls docs/plans/active/` |
| 技術負債 | 未着手は表の「未着手」の行 | `docs/tech-debt.md` |

## NEXT（依存順。順序制約があれば明記）

1. **2.14.1 の push** 別の session が main に積んだ 2 commit が未 push。その session の作業なので、ユーザーに確かめてから push する（`--full` → `push-gate.sh --stamp` → push）。
2. **render-riff からの返事を待つ** 2.13.0（spec 単位の既知の失敗、`HARNESS_CHECK_RELATED_FILES`）と 2.14.0（ask）を通知済み。向こうが `harness update` して試した結果、手直しの要望が来たら対応する。
3. **Codex の ask を見直す条件を見張る** Codex の PreToolUse hook が `permissionDecision: "ask"` に対応したら、`harness/adapters/codex/deny.sh` の `reset --hard` と `branch -D` を ask に揃える（決定 0027 のやり直す条件 a）。
4. **2026-10-07 時点からの持ち越し（未確認）** 0.10.1 の実機確認（implementer が `CLAUDE_CODE_SUBAGENT_MODEL` で走るか）、統括の既定モデル方針の書き戻し、dogfood で見つかった 2 つの想定外（`DESIGN.md` §11）。その後のリリースで片付いたかは確かめていない。着手前に決定 0011・`DESIGN.md` §11 と照らす。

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
- **2.14.1（別の session の 2 commit）を push するか。** NEXT の 1。

## このセッションで触らなかったが確認したもの

- **`docs/plans/active/` の 5 件**: 中身は見ていない。このセッションの変更（2.11.0〜2.14.0）はどの計画にも属さない単発の要望対応。
- **`harness/AGENTS.core.md`**: 60 行で上限ちょうど。2.11.0〜2.14.0 では足していない。次にルールを足すときは既存の行を削る。
- **`docs/tech-debt.md`**: 負債の増減なし（2.13.0 で既知の失敗の書式のコメントだけ雛形 `harness/docs-template/tech-debt.md` に足した）。
