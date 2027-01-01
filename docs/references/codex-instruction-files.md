# Codex が読む指示ファイル（2027-01-01 確認）

共通ルールを `AGENTS.md` から別ファイルに分けられるかの調査。Codex CLI 0.180.0 / macOS。公式は <https://learn.chatgpt.com/docs/agent-configuration/agents-md>、<https://learn.chatgpt.com/docs/hooks>、<https://learn.chatgpt.com/docs/config-file/config-reference>。

実機の確認は、使い捨てのリポジトリと `CODEX_HOME` に目印の文字列を置き、`codex debug prompt-input`（モデルに渡る文面を出す。モデルは呼ばない）で見た。

| 方法 | 結果 |
|---|---|
| `AGENTS.md` に `@ファイル` やリンクを書く | 中身は入らない（実機）。公式にも取り込みの記述は無い |
| `project_doc_fallback_filenames` | `AGENTS.md` が無いときの代わり。両方は読まない（公式、実機） |
| `AGENTS.override.md` | `AGENTS.md` の代わりに読まれ、両方は読まない（公式、実機） |
| プロジェクトの `.codex/config.toml` の `developer_instructions` | `AGENTS.md` と両方入る（実機）。プロジェクトを信頼していないと、警告なしで入らない（実機）。文は TOML に直接書く |
| 個人の `$CODEX_HOME/config.toml` の `developer_instructions` | 入る。プロジェクト側にもあると、個人側は消える（実機） |
| `$CODEX_HOME/AGENTS.md` | プロジェクトの `AGENTS.md` と両方入り、信頼は要らない（実機）。ハーネスの無いプロジェクトにも効く |
| プロジェクトの `SessionStart` hook の `additionalContext` | プロジェクトの信頼と hook の信頼の両方が要る（公式） |
| 個人の `SessionStart` hook の `additionalContext` | PC ごとに 1 回 hook を信頼すれば、信頼していないプロジェクトでも hook が動く（0.178.0 の実機。`harness/adapters/codex/README.md`。決定 0023）。クラウドと未設定の PC では届かない |

hook の `additionalContext` は、既定では約 2,500 token を超えると一部だけになる。`additionalContextLimit` で変えられる（公式）。

- 結論は[決定 0044](../decisions/0044-keep-common-rules-in-agents-md.md)（分けない）。
- 手元の導入先 16（このリポジトリを除く）のうち、`~/.codex/config.toml` に信頼の記録があり有効なのは 4。フォルダの旧名の symlink で信頼した記録は、実際のパスには効かない（実機）。
- 未確認: 0.180.0 で、個人の hook の文面が信頼していないプロジェクトにも届くか。「別ファイルを読め」と `AGENTS.md` に書いたとき、Codex が実際に読む割合。圧縮の後に `AGENTS.md` と `developer_instructions` が残るか。
