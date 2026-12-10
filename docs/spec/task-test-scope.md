# task-test-scope — タスクが変える範囲を宣言し、タスクの検査に渡す

- 状態: 進行中（最初の段を 2.6.0 で出荷。残りは [計画](../plans/active/task-test-scope.md)）
- 関連: GitHub issue #17、[決定 0020](../decisions/0020-task-scope-file-in-worktree.md)

## 目的

`harness check --since` は実際の差分だけから回す検査を選ぶ。プロジェクトの「差分 → テスト」の対応が、対応の無いファイルで「全部」に倒れると、ほとんどのタスクの検査が全部になる（ある導入先で、11 月下旬からの 206 タスクのうち 82 % が全 e2e を選んでいた）。差分だけでは「このタスクはモジュール X を変えるつもりだった」と「Y に漏れた」を見分けられない。タスクの定義なら分かる。

タスクに意図した範囲（`test_scope`）を書かせ、タスクの検査に渡し、範囲の外の変更を言う。範囲は検査を絞るためだけでなく、選択の当たり外れを数える基準にもなる。

## ファイルの約束

### stages.json のタスクの `test_scope`（任意）

```json
"test_scope": {"paths": ["src/api/**", "spec/api/"], "tests": ["spec/api/x.spec.ts", "unit tests"], "note": "…"}
```

- `paths`（必須。文字列の配列か文字列 1 つ）: このタスクが変える範囲のグロブ。照らし方は `checks.sh` の `on` と同じで、`*` は `/` もまたぐ。末尾 `/` はその下全部。ディレクトリ名だけならその下も合う。どちらもグロブを含んでいてよい（`src/**/dir` は `src/a/dir/f.ts` に合う）。`**/` は 0 段のディレクトリにも合う（`src/**/x.ts` は `src/x.ts` にも合う）。先頭の `./` は落とす。
- `tests`（任意）: その範囲を確かめるテストのパスか `checks.sh` の表示名。harness 自身は読まない。プロジェクトの選択の hook が読む。
- `note`（任意）: 範囲の理由など。
- 他のキーを足してもよい（そのまま写す）。

`files_scope`（触ってよい範囲。統括と実装役の約束）とは別に持つ。`test_scope` は「何を確かめれば足りるか」の宣言で、検査が読む。

### 作業ツリーの `.harness/state/task-scope.json`（gitignore）

`test_scope` の中身に `"task": "<id>"` を足したもの。

- `harness task start <id> [--worktree <dir>]` が書く。`<dir>` の既定はコマンドを叩いた作業ツリー。`stages.json` は叩いた作業ツリーのものを読む。
- `test_scope` が無い・`null`・`paths` が空のタスクの start は、書かずに前のタスクのファイルを消す。
- `paths` が無い、オブジェクトでない、`stages.json` が JSON として閉じていない → 時刻は記録したうえで exit 1 と直し方。
- `harness task done <id> [--worktree <dir>]` は、そのタスクのファイル（`task` が一致）だけを消す。
- 範囲が広がったら実装役がこのファイルの `paths` を直し、report に理由を書く。

### `harness check --since`

作業ツリーに `.harness/state/task-scope.json` があるとき:

- 検査に `HARNESS_TASK_SCOPE=<そのファイルの絶対パス>` を渡す（`checks.sh` を変えて全部回るときは渡さない）。プロジェクトの「変わったファイル → 回すテスト」の hook が、差分から選んだテストと宣言した範囲のテストの和を取るため。harness 自身は検査の選び方を変えない。
- 変わったファイルのうち `paths` に合わないものを、検査の前に `WARN out of scope: <file>` で 1 行ずつ言う。終了コードは変えない。範囲の外があっても検査を全部に広げない。
- 要約に「タスクの範囲（<id>）: 範囲の外の変更 N 件」を出す。
- ファイルが読めなければ WARN と直し方を出し、渡さず判定もしない。`paths` が空なら判定しないと言う。
- `--full` / `--fast` / 既定の検査では読まず、外から来た `HARNESS_TASK_SCOPE` も消す（`--full` を範囲で絞らせない）。

## 受け入れ条件

- [x] start が test_scope を作業ツリーに写す。`--worktree` で別の作業ツリーに写す。test_scope の無いタスクで前のファイルを消す（`tests/task-scope.sh` S1〜S15）
- [x] check --since が HARNESS_TASK_SCOPE を渡し、範囲の外を WARN で言い、落とさず広げない。ファイルが無ければ何も言わない。--full では渡さない。グロブの端のケース（C1〜C12。グロブを含むディレクトリ指定と on の同じ照らし方を含む）
- [x] jq / node が無くても動く（awk で読む）。bash 3.2 で動く

## 範囲外（この段ではやらない。計画の後の段）

- 範囲の外を FAIL にする設定
- プロジェクトの対応表が覆わないファイルの既定（全部 / smoke と近く / 言うだけ）を選ぶ設定
- `--full` が落ちたときに、どのタスクのせいかを挙げる手伝い
- マージの記録を作る手伝い（今は統括が手で 1 行書く）
- 選択の hook が守る規則の文書
