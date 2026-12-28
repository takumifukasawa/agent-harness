---
name: check-tuning
description: ハーネス導入済みプロジェクトで、検査とテストを「品質の下限は保ったまま、最速・エージェントの token 最安」に見直す。測る → 指針に照らす → 下限を確かめる → .harness/checks.sh と AGENTS.md に書く、の順に進める。発火例 - "検査を見直して", "テストを速くして", "テストの token を減らしたい", "checks.sh を最適化して", "実装役のコストを下げたい", "check-tuning", 導入直後に検査を登録するとき、harness check が「落ちた検査の出力が N 行」の NOTE を出したとき、CHANGELOG の作業に「check-tuning を回す」とあるとき。
---

# check-tuning — 検査を最速・token 最安にする（品質の下限は保つ）

ハーネスは土台（`harness check` の `fast` / `on` / `related` / `rerun` / `--task`）だけを配る。どのテストをどの層で、どのコマンドと reporter で回すかは、プロジェクトごとに決めて `.harness/checks.sh` と `AGENTS.md` に書く。このスキルはその手順。
CLI は `bash .harness/bin/harness <cmd>`（以下 `harness`）。

## コストの形（何を削ると効くか）

- エージェントのコストは、ほぼ「turn 数 × その時点の context の大きさ」。大きな出力は context に残り、以降の全 turn で送り直される。turn 数の 2 乗に近い形で増える（導入先の実測: 110〜125 turn の実装役で context が 46k → 210k〜307k）。
- 待ち時間は token を使わない。効くのは、(1) 出力の大きさ、(2) 結果を grep・再実行・切り分けする turn の数、(3) 実装役が自分で回すテストの回数と出力。
- 通った検査の出力は `harness check` が既に出していない（2.8.0）。`--task` は落ちた出力もログへ逃がす（2.11.0）。残るのは、**落ちたときの出力の大きさ**と、**実装役が `harness check` の外で自分で回すテスト**。

## 守ること（品質の下限）

1. **検査を減らさない。回す場所を移すだけにする。** 遅い検査は `on`（関係するファイルが変わったときだけ）か `--full`（最終レビューの前・リリースの前）へ移す。消さない。
2. **テストを弱めない。** 件数の下限・アサーション・対象を減らして速くしない（共通ルール）。
3. **e2e を unit に置き換えるときも、画面や境界をまたぐ流れの e2e は残す。** unit で確かめられない配線（ルーティング、DI、設定の読み込み）はそこでしか落ちない。
4. 重い検査を `on` / `--full` へ移したら、`--full` が必ず回る経路があるかを確かめる（手順 3）。

## 手順

### 1. 測る（推測で決めない）

- `harness check --full` の最後の「遅い順（上位 5 件）」で、検査ごとの秒数を見る。
- テストのコマンドを 1 回、出力をファイルに書いて回し、行数を見る: `<テストのコマンド> >"$TMPDIR/t.log" 2>&1; echo "rc=$?"; wc -l <"$TMPDIR/t.log"`。わざと 1 件落としたときの行数も見る（落ちたときの出力が token に効く）。
- 実装役が自分で回すテストのコマンドを確かめる（`package.json` の scripts、Makefile、`AGENTS.md` の記述）。書いていなければ、実装役は毎回ランナーを探し、全出力のコマンドを回す。

### 2. 指針に照らす

| 観点 | 指針 | `checks.sh` / 規律での書き方 |
|---|---|---|
| 層 | 1 つの振る舞いは、確かめられる一番安い層で確かめる。純粋なロジックは unit、境界（API・DB・ファイル）は integration、e2e は画面をまたぐ流れと配線だけ | 層の分け方を該当パスの `AGENTS.md` に書く（実装役が受け入れ条件のテストを書く層を決められるように） |
| 速さ | 数秒で終わるものは `fast`（コミットのたび）。数十秒以上は `on "<関係するパス>"`。関係するテストだけを選べるランナーは `related`。`on` のパスの中でファイルを消した差分では全件に戻るので、import に頼らず対象を自分で選ぶコマンドと、全体の型検査が毎回一緒に回る `vitest related` などには `related-on-delete` も付ける（消したファイルは `HARNESS_CHECK_DELETED_FILES`） | `check fast "lint" "…"`、`check on "src/ test/" related "npx vitest related --run --passWithNoTests" "unit" "npx vitest run"` |
| 並列 | 互いに独立なら `CHECK_JOBS=auto`。同じポート・DB を使うものは `serial` | `checks.sh` の先頭に `CHECK_JOBS=auto` |
| 落ちたときの出力 | 失敗したテスト名と先頭のエラーだけを出す reporter にする。通ったテストを 1 行ずつ出す reporter は使わない。**手順 1 で、わざと落としたときの行数を reporter ごとに比べてから変える。** 失敗の詳細（diff・スタック）が大半を占めるランナーでは、reporter を変えても行数はほとんど変わらない（導入先の実測: vitest で失敗 3 件、default 73 行・dot 69 行）。そのときは失敗の詳細を絞る設定（スタックの深さ、最初の失敗で止める）を見るか、`--task` のログと grep に任せて reporter は変えない | 例: vitest `--reporter=dot`、jest `--silent`、pytest `-q --tb=short`、playwright `--reporter=line`（ランナーの版で名前を確かめる） |
| 直し方 | 検査の失敗出力に「どう直すか・どの doc を読むか」を書く（エージェントが最も安く読む指示経路） | 自作の検査は `|| { echo '…直し方…'; exit 1; }` |
| 回し直し | 揺れる重い検査は、落ちた spec だけを回し直す。出力から spec を拾えないとき（ビルドの失敗など）は、`related` で渡したファイル（`HARNESS_CHECK_RELATED_FILES`）で同じ範囲を回し直す | `check rerun "<HARNESS_CHECK_FAILED_LOG から落ちた spec を拾うコマンド>" "e2e" "…"` |
| 既知の失敗 | 直せない既存の失敗は負債として記録し、毎回の切り分けをさせない。1 つの検査に spec が多いなら、検査全体ではなく spec 単位で書く（検査全体にすると、他の spec の失敗まで隠れる） | `docs/tech-debt.md` に「既知の失敗: `<表示名>`」。spec 単位なら「既知の失敗: `<表示名>` `<spec>`」と書き、rerun が `HARNESS_CHECK_KNOWN_UNITS` の対象だけが落ちたと判断したら `exit "$HARNESS_CHECK_KNOWN_EXIT"`（3） |
| 実装役のテスト | 実装役が自分で回す短いコマンドを決める（1 ファイルだけ・短い reporter） | ルートの `AGENTS.md` のプロジェクト領域に「テストを 1 ファイルだけ回すときは `<コマンド> <ファイル>`。出力はファイルに書き grep する」 |

### 3. 下限を確かめる

重い検査を `on` / `--full` へ移した、または `related` で絞ったなら、`--full` が必ず回る経路があるかを確かめる。

- task-orchestrate を使うなら、最終レビューの前に統括が `--full` を回す（スキルの §3）。
- それ以外のセッションでは機械の強制が無い。次のどちらも無ければ、`checks.sh` の先頭に `PUSH_FULL_CHECK=always` を書く（push の関門が `--full` を求める）。
  - リリースの手順（`docs/` の手順書や CI）に `harness check --full` か同じ検査がある。
  - CI が push のたびに同じ検査を全部回している。
- import でつながらない変更（設定・依存・CSS）で全体を回す検査（`on` だけで `related` の無いもの）があるか。無ければ `harness doctor` が WARN を出す。

### 4. 書く

- `.harness/checks.sh`: 手順 2 の結果。
- 該当パスの `AGENTS.md`（無ければルートのプロジェクト領域）: 層の分け方と、実装役が自分で回すテストのコマンド。
- 決めたこと（何をどこへ移したか、下限をどう守るか）は `docs/decisions/` に採用案・落選案・理由で書く。

### 5. 確かめる

- `harness check --full` が全部通る。
- 見直しの前後で、`--full` の秒数と、わざと 1 件落としたときの出力の行数を比べて報告する（何に対しての値かを書く）。

## やらないこと

- 速さのために検査やテストを消す・弱める（守ること 1・2）。
- ランナーの出力を加工する自作のラッパーを増やす。まずランナーの reporter の設定で足りるかを見る。
- 測らずに `on` や `related` を付ける。
