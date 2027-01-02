# agent-harness

AI コーディングエージェント（Claude Code / Codex CLI / その他）に**プロジェクトをどう進めさせるか**のワークフローを、このリポジトリで管理し、各プロジェクトに配って更新する。

- **主役はワークフロー**: 1 機能 1 統括・実装役 1 体 1 タスク、統括 / 実装 / レビュー / 機械検査の役割分離、状態の外部化、spec と規律の分離、合意の書き戻し（SmartHR 型）。AGENTS.md は目次で、`docs/` が正本。
- **エージェント非依存**: 正本は `AGENTS.md`・`SKILL.md`・Markdown・シェル・git hooks。エージェント固有部分は薄いアダプタに閉じ込める。
- **配管は最小限**: `harness init` で入れ、`harness update` で版を上げ、`harness upstream` で直したものを戻す。手変更は manifest のハッシュで検出し、壊さない。

設計の全体は [DESIGN.md](DESIGN.md)。版履歴は [CHANGELOG.md](CHANGELOG.md)。依存は **git と bash** だけ（Windows は Git for Windows 同梱の Git Bash）。

## 使い方

### プロジェクトに入れる（初回）

```bash
# このリポジトリを clone してあるなら
bash /path/to/agent-harness/bin/harness init

# clone していない PC でも、URL から直接
curl -fsSL https://raw.githubusercontent.com/takumifukasawa/agent-harness/main/bin/harness \
  | bash -s -- init --source https://github.com/takumifukasawa/agent-harness.git
```

入るもの: `AGENTS.md` の管理ブロック、`CLAUDE.md`（`@AGENTS.md`）、`.agents/skills/`（Codex）と `.claude/skills/`（Claude）、`docs/` の雛形、`.harness/`（manifest、検査ランナー、CLI 自身のコピー）、`.githooks/pre-commit` と `.githooks/pre-push`。既存の `AGENTS.md` / `CLAUDE.md` は壊さず先頭に足すだけ。

**コミットするもの / しないもの（lockfile 方式。1.0.0。[決定 0013](docs/decisions/0013-contain-payload-leaks.md)）**: npm の `package-lock.json` と `node_modules` と同じ関係にしている。

| | 扱い |
|---|---|
| `.harness/manifest.json`（版と、入れた source のコミット `source_commit`） | コミットする（lockfile） |
| `docs/` の雛形、`.harness/checks.sh`（seed。プロジェクトの持ち物） | コミットする |
| `AGENTS.md`、`CLAUDE.md`、`.claude/settings.json`、`.gitignore` | コミットする |
| `.githooks/pre-commit`（検査の入口。数行で、`check.sh --fast` に渡すだけ。2.0.0 から） | 実行ビット付きでコミットする。`update` は書き換えない |
| `.githooks/pre-push`（公開リポジトリへの push の関門の入口。`.harness/scripts/pre-push.sh` に渡すだけ。2.15.0 から） | 同上 |
| それ以外の配布物（CLI、スクリプト、スキル、役割ファイル、`.codex/hooks.json`） | **コミットしない**。`init` が `.gitignore` の管理ブロックに載せる。clone した先では `harness install` で入れる |

`.githooks/pre-commit` だけコミットするのは、`git worktree add` で作った作業ツリーでも検査を飛ばさないため（[決定 0016](docs/decisions/0016-commit-the-pre-commit-entry.md)）。`core.hooksPath`（`.githooks`）は相対パスで、設定は作業ツリー間で共有されるので、新しい作業ツリーではその作業ツリーの `.githooks` が使われる。そこで検査ランナーがまだ無ければ（install 前）、フックは黙って通さずにコミットを止め、そのまま回せる直し方（`cd <作業ツリー> && bash <main の作業ツリー>/.harness/bin/harness install`）を出す。Claude Code で開いたときは、SessionStart hook が main の作業ツリーから同じ版の配布物を写す（[決定 0019](docs/decisions/0019-bootstrap-worktree-from-main.md)。main に同じ版が入っているときだけ。写せなければ画面に直し方を出す）。

- clone した直後は `core.hooksPath` がまだ設定されていない（ローカルの設定なので clone では来ない）。最初に `harness install` を回す。
- **公開リポジトリへの push には条件がある**（2.15.0。[決定 0028](docs/decisions/0028-public-push-gate-in-git-pre-push.md)）。push 先が公開か、公開かどうかを確認できないとき、秘密情報・登録済みの語か、誰も確認していない名前の候補が push する範囲にあれば、`.githooks/pre-push` が止めて直し方を出す（[決定 0045](docs/decisions/0045-check-unknown-names-at-push.md)）。範囲は、push 先の既定ブランチの `.harness/checks.sh` に書いた `PUSH_BASES`（無ければ既定ブランチ）にまだ無いコミット。leak-audit スキル、Python 3.8 以上、gitleaks、uv が要る。ターミナルからの push にも効くが、`--no-verify` では迂回できる（うっかりを防ぐもので、境界ではない）。
- **クラウドの会話（`claude --cloud`）では、SessionStart hook が配布物と検査の道具を入れる。** 失敗すると push できない。導入先の `.harness/checks.sh` の先頭に `CLOUD_NO_PROMPTS=always` を書くと、質問の画面と承認の要求を断り、質問を文章で書いて返答を終えさせる（別のアプリからクラウドの会話を操作するとき向け）。
- 2.0.0 より前のコミット（フックがコミットされていない）を checkout した作業ツリーでは、相変わらずフックが無く検査は飛ぶ。古い分岐点から作業ツリーを作るときは、先に main を取り込む。

配った物に何か混入していても、導入先の履歴に残るのは manifest のコミットハッシュだけで、次の `install` / `update` で消える。

### 入れた後にやること（init は足場を置くだけ）

`init` 直後の `check` は seed の 2 件しか回らない。仕組みが働き始めるのはここから。

1. **`.harness/checks.sh` に検査を登録する。** これが「完了の客観条件」（`AGENTS.md`）。テスト・lint・型検査・ビルドなど、**そのプロジェクトで緑なら完了と言えるもの**を並べる。速いものには `fast` を付けると pre-commit でも回る。
2. **`docs/spec/` に何を作るかを書く。** 受け入れ条件はここが唯一の正で、会話ではなくここに書き戻す。
3. **`bash .harness/bin/harness doctor`** で FAIL 0 を確認する。
4. Codex を使うなら、`codex` を起動して **`/hooks` で標準 deny の hook を信頼する**（0.7.0 以降。各 PC で 1 回。`doctor` が状態を報告する）。

**既存の `docs/` があるプロジェクトに入れるとき**は、先に `ls docs/` を見て、雛形の名前（`README.md` / `handoff.md` / `architecture.md` / `learnings.md` / `tech-debt.md`）と**大文字違いで被るもの**がないか確認する（入れる前に気づけるほうが早い）。case を区別しないファイルシステム（macOS / Windows）では、既存の `HANDOFF.md` があると雛形の `handoff.md` は配られないのに manifest には載る（`docs/tech-debt.md` #13）。**0.7.1 以降は自動でも検出される**: `init` / `update` はこの衝突を `CASE-CONFLICT` として報告し、`doctor` も B12 として同じ状態を報告する（自動でのリネームはしない）。被っていたら `git mv` で雛形側の名前に寄せるのが手っ取り早い。

### 以後（どの PC でも）

**clone した直後は配布物が無い**（コミットしないため）ので、一度だけ `harness install` を回す（`npm ci` に当たる）。manifest に固定された版がそのまま入り、manifest は変わらない。他の人が版を上げた manifest を pull した後も同じ（SessionStart と `doctor` がずれを知らせる）。

```bash
harness install       # PATH に置いた harness があれば
curl -fsSL https://raw.githubusercontent.com/takumifukasawa/agent-harness/main/bin/harness | bash -s -- install   # 無ければ
```

版を上げるのは `harness update`（`npm update` に当たる）。manifest の `source_commit` が書き換わるので、それをコミットする。

install した後は CLI がプロジェクトに入っているので、呼び方は 3 つ。

**エージェントのセッション内から（推奨）** — Claude Code は `/harness ...`、Codex は `$harness ...`。CLI を実行し、結果を読んで次の行動まで案内する。

```
/harness status
/harness update
/harness diff
/harness check
```

**PATH に置いて短く** — 一度だけ `self-install` する。Windows では `harness.cmd` も置かれ、PowerShell / cmd から `harness status` と打てる（中身は Git Bash に委譲）。プロジェクト内では同梱コピーへ委譲するので、版はプロジェクトに固定される。

```bash
bash .harness/bin/harness self-install      # ~/.local/bin（Windows は ~/bin）へ。PATH の案内が出る。~/.codex があれば Codex の個人の hook も置く（決定 0023）
harness status
```

**同梱コピーを直接** — `bash .harness/bin/harness status`（Windows の PowerShell / cmd は `.harness\bin\harness.cmd status`）。

| サブコマンド | やること |
|---|---|
| `status` | 導入版、手で直したファイル（MODIFIED）の一覧 |
| `update [--ref <tag>]` | 新版を取り込み、manifest の `source_commit` を書き換える（版を上げる）。CHANGELOG を表示し、手変更は保持して `.harness/conflicts/` に新版を置く |
| `install` | manifest に固定された版をそのまま入れる。manifest は変えない（clone 直後、他の人が上げた版を pull した後） |
| `bootstrap` | 配布物の無い linked worktree に、同じバージョンが入った main worktree から配布物を写す（ネットワークに出ない）。写せなければ worktree の固定バージョンを install する（[決定 0022](docs/decisions/0022-bootstrap-installs-pinned-version.md)）。SessionStart hook が main worktree の CLI で呼ぶので、手で回すことはふつう無い（[決定 0019](docs/decisions/0019-bootstrap-worktree-from-main.md)） |
| `user-hook session-start` / `user-hook pre-tool-use` | 個人の hook（Codex の `~/.codex/hooks.json`。`self-install` が置く）から呼ばれる。配布物が無ければ固定バージョンを install し、deny はプロジェクトの `codex-deny.sh` に任せる。手で回すことはふつう無い（[決定 0023](docs/decisions/0023-codex-entry-in-user-hooks.md)） |
| `diff` | 手で直した管理ファイルの差分（上流に戻す候補） |
| `upstream <path>...` | このリポジトリへ書き戻す（source がローカル clone のとき） |
| `check [--fast]` | `.harness/checks.sh` に登録した検査を回す（`--fast` は pre-commit 用） |
| `gc [--days N] [--strict]` | docs の腐敗検知（handoff の鮮度、索引やリンクの切れ、放置された計画・負債・state、管理ファイルの drift） |
| `doctor` | 環境と導入状態の診断（ツール確認、manifest、改行、アダプタ、source の新版など）。OK/WARN/FAIL の一覧と集計を表示 |
| `task start <id>` / `task done <id>` | タスクやレビューの所要時間を記録する（`.harness/state/stages.json` の `timings`）。id はタスク（`T01`）でもレビュー（`review`）でもよい。**`task-orchestrate` を使っていない単発の作業でも単独で使える**（`.harness/state/` が無ければ最小限のものを作り、作ったことを言う） |
| `eta [--json]` | 進捗と残りの推定を出す。完了数 / 全体数、経過、幅のある推定、推定完了時刻。実績が足りなければ「不明」と言う。**`tasks` が空でも `timings` の実績があれば所要時間と実行中の経過を出す** |

### ハーネスの中身を更新する

**プロジェクト側から**: 管理ファイル（スキル、スクリプト）を直す → `/harness diff` → `/harness upstream <path>`。source が git URL のプロジェクトでは、このリポジトリを clone し、その絶対パスを `.harness/source.local`（gitignore 対象。1 行に書く）に置くか、`HARNESS_SOURCE=<clone した絶対パス>` を付けて一度だけ実行する。manifest の `source` は共有値（コミットされる）なので書き換えない。解決順は 環境変数 `HARNESS_SOURCE` > `.harness/source.local` > manifest の `source`（決定 0004）。

**このリポジトリで**:

1. `harness/` を直す。
2. `CHANGELOG.md` の `[Unreleased]` に変更と「プロジェクト側で必要な作業」を書く。
3. `VERSION` を上げ、CHANGELOG の見出しにする（managed ファイルの移動やマーカー形式の変更は major）。`AGENTS.md` のマーカー版は CLI が自動で埋めるので触らない。
4. commit → push。tag を打てば `harness update --ref vX.Y.Z` で pin できる。
5. 各プロジェクトで `/harness update`。

`docs/learnings.md` に溜まった学びをルール・スキル・検査へ昇格させる手順は、導入先の `.agents/skills/harness-maintain/SKILL.md`。

## 構成

```
bin/harness              # CLI（bash）。init | update | status | diff | upstream | check | self-install | user-hook | version
bin/harness.cmd          # Windows 用シム（PowerShell / cmd → Git Bash）
harness/                 # プロジェクトに入るペイロード
├── AGENTS.core.md       # AGENTS.md の managed ブロック（共通ルール。目次であって百科事典ではない）
├── docs-template/       # docs/ の雛形（索引・handoff・architecture・plans・decisions・learnings・tech-debt・references・spec・roles・rules）
├── skills/              # task-orchestrate（大きなタスクを回す）/ session-catchup / session-handoff / harness（CLI 実行）/ harness-maintain / check-tuning（検査を最速・token 最安に見直す）/ docs-compact（大きくなった docs を縮める）
├── scripts/             # check.sh（検査ランナー、LLM 不使用）、doctor.sh（診断）、gc.sh（docs の腐敗検知）、seed-case.sh（配布先の case 衝突判定。seed（#13）と managed（#14）の両方が対象、doctor.sh と bin/harness が共有）、session-start.sh
├── checks.seed.sh       # プロジェクトが編集する検査一覧の雛形
├── state-template/      # progress.json / stages.json（長期タスクの機械可読な状態）
├── adapters/claude/     # CLAUDE.md 雛形・settings 断片・確認済み事実
├── adapters/codex/      # 確認済み事実
└── manifest.example.json
```

## 隣のリポジトリとの関係

[`agent-skills`](../agent-skills) は個人の汎用スキル集（マシン単位・シンボリックリンク）。こちらはプロジェクト運用の足場（リポジトリ単位・コミットされる）。詳細は DESIGN.md §9。

## 既知の制約

- `.claude/settings.json` の自動マージは `node` がある環境のみ。無ければ `.harness/adapters/claude.settings.fragment.json` を手で反映する（`docs/tech-debt.md` #1）。
- 動作確認は **Windows（Git Bash）と macOS（Darwin 24.6 / arm64 / 素の bash 3.2.57）**。macOS は 2026-09-20〜21 に実機で確認し、`init` / `update` / `doctor` / `check` / `gc` が通る（決定 0006 で bash 3.2 を切らないと決めた）。**Linux は未検証**、**古い macOS（15 未満、`sha256sum` / `jq` が無い）も未検証**。詳細は `docs/tech-debt.md` #3。
- **0.7.0 以前から上げるときだけ、`harness update` を 2 回回す**（1 回目で CLI 自身が入れ替わり、2 回目から新しい配布物が入る。0.7.1 で解消。`docs/tech-debt.md` #12）。
