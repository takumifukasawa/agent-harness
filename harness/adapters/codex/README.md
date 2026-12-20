# Codex CLI アダプタ

確認日: **2026-09-21（Codex CLI 0.154.0 / macOS 15.6.1 / model gpt-6-astra で実機確認）**。
それ以前の記述は公式 docs のみが出典だった（2026-09-17）。**実機で確かめた行には「実機」と書く。書いていない行はまだ推定である。**

| 正本 | Codex 側 | 方法 |
|---|---|---|
| `AGENTS.md`（トップ） | **そのまま読む（実機）** | アダプタ不要。`AGENTS.override.md` があればそちらが優先 |
| `<subdir>/AGENTS.md` | **ルートから cwd までの連鎖を読む（実機）**。合計 32 KiB 上限（`project_doc_max_bytes`） | アダプタ不要。cwd をサブディレクトリにして起動しても、**ルートの `AGENTS.md` は一緒に読まれる**（公式 docs: learn.chatgpt.com/docs/agent-configuration/agents-md） |
| `.agents/skills/<name>/SKILL.md` | **`$CWD/.agents/skills` から `$REPO_ROOT/.agents/skills` まで探索（実機）**。個人は `$HOME/.agents/skills` | アダプタ不要。**`$skill-name` での明示呼び出しも実機で動く**（`$role-implementer` を呼び、SKILL.md の戻り値 6 フィールドと禁止事項を正しく再現した） |
| `.harness/scripts/*.sh` | **hook は実在する（実機）**。`<repo>/.codex/hooks.json`（または `<repo>/.codex/config.toml` の `[hooks]`）／個人は `$CODEX_HOME/hooks.json` | イベントは `SessionStart` / `UserPromptSubmit` / `PreToolUse` / `PermissionRequest` / `PostToolUse` / `SubagentStart` / `SubagentStop` / `Stop` など。形式は Claude Code に近い（`{"hooks":{"<Event>":[{"hooks":[{"type":"command","command":"...","timeout":5}]}]}}`）。**hook は stdin に JSON を受ける**（`session_id` / `turn_id` / `transcript_path` / `cwd` / `hook_event_name` / `model`、PreToolUse は加えて `tool_name` / `tool_use_id` / `tool_input`） |
| 標準 deny | **`PreToolUse` hook で拒否できる（実機）** | hook が `{"hookSpecificOutput":{"hookEventName":"PreToolUse","permissionDecision":"deny","permissionDecisionReason":"..."}}` を返すと、コマンドは実行されず `hook: PreToolUse Blocked` になり、モデルにも拒否理由が伝わる（exit 2 + stderr でも可）。**採否と配り方は [決定 0009](../../../docs/decisions/0009-codex-deny-via-pretooluse-hook.md)** |
| `docs/roles/<role>.md` | `.agents/skills/role-<role>/SKILL.md` | `harness init/update` が生成（generated）。**`$role-implementer` のように明示呼び出しできることを実機で確認**。統括は `task-orchestrate` の手順で新しいスレッドから呼ぶ |
| 役割ごとのモデル | `codex exec --model <MODEL>`（`-c model="..."` でも可） | **タスク単位で指定できる（2026-09-23、codex-cli 0.154.0 の `codex exec --help` で確認）**。Claude のサブエージェント単位の指定と同じ粒度なので、`stages.json` の `model` を両方のアダプタで同じように使える。以前ここは「Codex は指定できないので `inherit`」と書いていたが誤りだった |

## `hooks.json` に置けるキー（2026-12-20、Codex CLI 0.179.0 / macOS で実機確認）

- **トップレベルに置けるのは `description` と `hooks` だけ（実機）。** ほかのキーがあると Codex はファイル全体を捨て、hook が 1 つも登録されない。`/hooks` には「No hooks installed for this event.」と出て、信頼する操作もできない。2.14.0 までの `_harness` がこれに当たった。
- 読み込みエラーは app-server の `hooks/list`（params `{"cwds": ["<プロジェクトの絶対パス>"]}`）の結果の `warnings` に出る（例: 「unknown field `_harness`, expected `description` or `hooks` at line 2 column 12」）。
- トップレベルより下は緩い（実機）。`hooks` の中の未知のイベント名、matcher グループやハンドラの未知のキーは、警告なしで無視される。イベント名を打ち間違えると、その hook は黙って走らない。
- `tests/codex.sh` が、正本・導入コピー・`self-install` の個人の `hooks.json` のトップレベルのキーとイベント名を見る。`harness doctor` はトップレベルのキーで読み込みの失敗を FAIL にし、未信頼の WARN と分ける。

## `permissionDecision: "ask"` は使えない（2026-12-20、Codex CLI 0.178.0 / macOS で実機確認。[決定 0027](../../../docs/decisions/0027-ask-for-branch-delete-and-reset.md)）

- **PreToolUse hook が `"ask"` を返すと、Codex は「PreToolUse hook returned unsupported permissionDecision:ask」と出して hook の失敗扱いにし、コマンドはそのまま走る（実機）。** 確認を出させる用途には使えず、`deny` を `ask` に変えると素通りになる。
- `workspace-write` + `on-request` では `.git` を書き換える git 操作に確認が出るが、これはモデルが自分で `sandbox_permissions: "require_escalated"` を付けて頼むか、サンドボックスに止められた後に頼むもので、モデルとサンドボックスの設定しだい（`danger-full-access` や `approval_policy=never` では出ない）。
- rules の `prefix_rule(..., decision="prompt")` をプロジェクトの `.codex/rules/` に置いた場合に効くかは見分けられなかった（モデルが先に権限の引き上げを頼んだため）。効いても先頭一致なので `git -C . reset --hard` は拾えない。

## 個人の hook の入口（2026-12-18、Codex CLI 0.178.0 / macOS 15.6.1 で実機確認。[決定 0023](../../../docs/decisions/0023-codex-entry-in-user-hooks.md)）

- **信頼は `config.toml` の `[hooks.state."<キー>"] trusted_hash` に記録される（実機）。** キーは `<hooks.json のパス>:<event>:<i>:<j>`（例: `~/.codex/hooks.json:session_start:0:0`）。キーとハッシュは app-server の `hooks/list` で取れる。
- **個人の hook（`$CODEX_HOME/hooks.json`）は、一度信頼すれば別のパスの worktree でも動く（実機）。** キーにプロジェクトのパスが入らないため。そのプロジェクトが trusted でなくても動いた。プロジェクトの hook はキーに worktree のパスが入るので、worktree ごとに信頼し直しになる（キーの形からの推測）。
- **SessionStart hook の `additionalContext` は model に届く（実機）。** developer メッセージとして入る。
- **SessionStart hook が置いたスキルは、その session では一覧に出ない（実機）。** 次の session から出る。`reloadSkills` にあたるものは見つからなかった。
- `harness self-install` が個人の `hooks.json` に `harness user-hook session-start` / `pre-tool-use` を置く。利用者は `/hooks` で一度だけ信頼する。

## 実機で分かった落とし穴（2026-09-21）

- **プロジェクトの `.codex/hooks.json` は、置いただけでは走らない。** 2 段階の信頼が要る:
  1. プロジェクトが trusted であること（`~/.codex/config.toml` の `[projects."<絶対パス>"] trust_level = "trusted"`）。**untrusted なら `.codex/` 層そのものが無視される**（hook もルールも config も）
  2. **さらに hook 定義ごとの信頼**。1 だけでは走らない（実機で確認: trusted のまま hook が 1 つも発火しなかった）。`codex` の `/hooks` で hook を信頼するか、`--dangerously-bypass-hook-trust` を付ける。信頼は hook 定義のハッシュで `config.toml` の `[hooks.state]` に記録される
  - つまり **hook は「git に乗らないもの」の仲間**（`core.hooksPath` や `.harness/source.local` と同じで、clone しただけでは効かない。各マシンで 1 回の操作が要る）
- **`PreToolUse` の deny は `apply_patch` には効かない**（既知の不具合。openai/codex#27833: 「hook fires, write proceeds」）。**ファイル書き込み系を hook で止められると当てにしない。**
- `~/.agents/skills`（個人スキル）はこの機に存在せず未検証。**スキル一覧には Codex 側の組み込み/プラグイン由来のもの（`imagegen` / `skill-creator` など）も混ざる**ので、「列挙に出た＝ハーネスが配ったもの」とは限らない。
- `codex exec` は**引数でプロンプトを渡しても stdin を読もうとする**。非対話で回すときは `< /dev/null` を付ける（付けないと `Reading additional input from stdin...` で止まる）。

## 確認に使った方法（再現手順）

**LLM に「読めていますか」と聞くだけでは確認にならない**（`docs/learnings.md` 2026-09-21）。実機確認は次の形で行った:

1. 対象ファイルに一意な canary 文字列を仕込む（例: `ROOT-CANARY-5513`）
2. `codex exec --sandbox read-only "... いま与えられているコンテキストだけで答えて ..." < /dev/null` で聞く
3. canary がそのまま返れば「読めている」、返らなければ「読めていない」

hook の確認は、hook 自身にファイルを書かせて（`date > .codex/ran-<event>.txt`）**副作用で証拠を残す**。出力ラベル（`hook: PreToolUse`）だけでは、個人 hook が走ったのかプロジェクト hook が走ったのか区別できない。
