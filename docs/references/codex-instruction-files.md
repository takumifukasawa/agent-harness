# Codex が読む指示ファイル（2027-01-01 確認）

共通ルールを `AGENTS.md` から別ファイルに分けられるかの調査。Codex CLI 0.180.0 / macOS。公式は <https://learn.chatgpt.com/docs/agent-configuration/agents-md>、<https://learn.chatgpt.com/docs/hooks>、<https://learn.chatgpt.com/docs/config-file/config-reference>。

実機の確認は、使い捨てのリポジトリと `CODEX_HOME` に目印の文字列を置き、`codex debug prompt-input`（モデルに渡る文面を出す。モデルは呼ばない）で見た。

| 方法 | 結果 |
|---|---|
| `AGENTS.md` に `@ファイル` やリンクを書く | 中身は入らない（実機）。公式にも取り込みの記述は無い |
| `project_doc_fallback_filenames` | `AGENTS.md` が無いときの代わり。両方は読まない（公式、実機） |
| `AGENTS.override.md` | `AGENTS.md` の代わりに読まれ、両方は読まない（公式、実機） |
| プロジェクトの `.codex/config.toml` の `developer_instructions` | `AGENTS.md` と両方入る（実機）。プロジェクトを信頼していないと、警告なしで入らない（実機）。文は TOML に直接書く |
| `SessionStart` hook の `additionalContext` | 届く（2026-12-18 に実機で確認。`harness/adapters/codex/README.md`）。プロジェクトの信頼に加えて hook の信頼も要る。既定では 2,500 token を超えると一部だけになる（公式） |

- 手元の導入先 17 のうち、`~/.codex/config.toml` に本体のパスで信頼の記録があるのは 5。
- 未確認: 「別ファイルを読め」と `AGENTS.md` に書いたとき、Codex が実際に読む割合。圧縮の後に `AGENTS.md` と `developer_instructions` が残るか。
