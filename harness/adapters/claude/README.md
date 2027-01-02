# Claude Code アダプタ

確認日: 2026-09-17（公式 docs code.claude.com/docs/en/{memory,skills,sub-agents,hooks,permissions}.md で確認）

確認済みの事実: hook は「現在のディレクトリ」で実行され、`${CLAUDE_PROJECT_DIR}` にセッション開始時のプロジェクトルートが入る（hooks.md）。断片ではこれでスクリプトを参照する。`@path` import は CLAUDE.md の位置基準で解決する。サブディレクトリの CLAUDE.md はそのディレクトリのファイルを読んだ時点で載る。Claude Code は `AGENTS.md` を直接読まず、`.agents/skills/` も探索しない（だからこのアダプタが要る）。`SessionStart` は有効な hook イベント。deny の `*` は前方一致。

| 正本 | Claude Code 側 | 方法 |
|---|---|---|
| `AGENTS.md` | `CLAUDE.md` | `CLAUDE.md.template` を置く。中身は `@AGENTS.md` の import のみ |
| `<subdir>/AGENTS.md` | `<subdir>/CLAUDE.md` | 同じ template を隣に置く（`harness update` が走査して生成） |
| `.harness/scripts/*.sh` | `.claude/settings.json` の hooks | `settings.fragment.json` を参考に手で反映（v0）。SessionStart で handoff の要約を出す等は**補助**。無くても運用は成立する |
| 自動 update（2.7.0。[決定 0021](../../../docs/decisions/0021-auto-update-at-session-start.md)） | `.claude/settings.json` の `hooks.SessionStart`（同期、`timeout` 180 秒）と `hooks.UserPromptSubmit`（`async: true`）→ `harness autoupdate` | SessionStart で、確認済みの新版へ上げてよい状態なら上げ、`reloadSkills` を返す。UserPromptSubmit は裏で新版を確かめ、初めて見つけたときだけ 1 行伝える（上げない）。仕様の確認日: 2026-12-10（code.claude.com/docs/en/hooks。UserPromptSubmit は prompt の処理前に走り stdout が文脈に入る、`async` の出力は次のターンに届く、`reloadSkills` は SessionStart だけ、Windows の command hook は Git Bash） |
| 標準 deny | `.claude/settings.json` の `permissions.deny` | `settings.fragment.json` 参照。v0 は差分表示のみ、手で反映 |
| push 前の関門（1.2.0。[決定 0014](../../../docs/decisions/0014-push-gate-checks-security-review.md)） | `.claude/settings.json` の `hooks.PreToolUse`（matcher `Bash`）→ `.harness/scripts/push-gate.sh` | push していない範囲を push の前に 1 回レビューし、`push-gate.sh --stamp` で印を付けてから push する（印は今のブランチだけに付く。別のものは `--stamp <ref>...`、手元の全部は `--stamp --all`。2.17.1）。hook は印の無い push を deny する。**1.1.0 の `permissions.ask: Bash(git push *)` は、2026-10-16 の実機（auto モード、規則は `/permissions` に表示されていた）で確認が出なかった**ので外した。docs（code.claude.com/docs/en/permissions, permission-modes。2026-10-16 確認）は「auto モードでも ask は確認を出す」と書いているが、実機と食い違った。hook の deny は同じ日に実機で効くことを確かめた |
| クラウドの会話（[決定 0045](../../../docs/decisions/0045-check-unknown-names-at-push.md)） | `hooks.SessionStart` → `.harness/scripts/cloud-setup.sh`（準備）、`hooks.PreToolUse`（目印 `harness-cloud-guard`。準備が済むまで push を止め、`--no-verify` を断る）、`hooks.PreToolUse`（`AskUserQuestion`）と `hooks.PermissionRequest`（目印 `harness-cloud-no-prompts`。`CLOUD_NO_PROMPTS=always` のときだけ断る） | 環境変数 `CLAUDE_CODE_REMOTE=true` のときだけ働く。hook が働くことは 2027-01-03 に Claude Code 2.1.358 の `claude --cloud` で確かめた（導入先の試験。同じ形の簡易版で） |
| 終わる前の関門（2.17.0。[決定 0030](../../../docs/decisions/0030-stop-gate.md)） | `.claude/settings.json` の `hooks.Stop` → `.harness/scripts/stop-gate.sh`、開始時の中身の控えは `hooks.SessionStart` | `STOP_CHECK=always` のプロジェクトだけで働く。検査は回さず、`harness check` が残した記録を見る。仕様の確認日: 2026-12-24（code.claude.com/docs/en/hooks。`background_tasks` に裏のタスクが載る、`decision: "block"` で続行。Claude Code 側にも連続 8 回の打ち切りがあるが、tool を呼ぶたびに数え直すので、打ち切りは stop-gate の 3 回で決まる） |
| `docs/roles/<role>.md` | `.claude/agents/<role>.md` | 役割文を本文にし、frontmatter に `name` / `description` を付けて生成。**`model` は書かない**（[決定 0011](../../../docs/decisions/0011-generated-agents-do-not-pin-model.md)）: frontmatter の `model` はユーザーのサブエージェント既定（`CLAUDE_CODE_SUBAGENT_MODEL`）より優先され、`inherit` でも親（統括）のモデルで走る（2026-09-29 実機確認: `model: inherit` の implementer は親と同じ Fable 5.1、無指定の汎用エージェントは既定の Opus 5.5 で起動）。モデルは統括が `stages.json` の `model` を起動時に渡す（設計判断あり → 上位モデル、定型実装 → 下位モデル） |
| `.agents/skills/<name>` | `.claude/skills/<name>` | **コピー**（symlink は Windows で開発者モードが要るため不採用。`update` で再コピー） |

Claude Code の auto-memory（`~/.claude/projects/<slug>/memory/`）はリポジトリ外にあるため、正本にしない。`AGENTS.core.md` のルール通り「docs への参照」だけを書く。
