# 0023: Codex の入口は個人の hook（`~/.codex/hooks.json`）に置く

- 日付: 2026-12-18
- 状態: 採用（2.10.0）
- 関係: 決定 0019（bootstrap。Codex を範囲外にした）、0022（固定バージョンを install する）、0009（Codex の deny）、0013（lockfile 方式）

## 背景

0019 で、配布物の無い linked worktree は Claude Code の SessionStart hook が配布物を入れるようにした。Codex は範囲外にしていた。`.codex/hooks.json` は gitignore された配布物で、配布物の無い worktree には hook が 1 つも無いためである。

Codex CLI 0.178.0 の実機で、次のことを確かめた（2026-12-18。一時的な `CODEX_HOME`、app-server の `hooks/list`、`codex exec`）。

- hook は、個人の hook（`$CODEX_HOME/hooks.json`）も含めて、信頼するまで実行されない。
- 信頼は `config.toml` の `[hooks.state."<キー>"] trusted_hash` に記録される。キーは `<hooks.json のパス>:<event>:<i>:<j>`。
- **個人の hook のキーにはプロジェクトのパスが入らない。** 一度信頼すれば、信頼の後に作った別のパスの worktree でも、そのプロジェクトを trusted にしていなくても実行された。
- プロジェクトの hook のキーには `<worktree>/.codex/hooks.json` が入るので、worktree ごとに信頼し直しが要る（キーの形からの推測。実行は試していない）。`.codex/hooks.json` を commit しても、新しい worktree では動かない。
- SessionStart hook の `additionalContext` は model に届く（developer メッセージとして入る）。
- SessionStart hook がコピーしたスキルは、その session では一覧に出ず、次の session から出る。Claude Code の `reloadSkills` にあたるものは見つからなかった。

## 採用案

**`harness self-install` が、Codex の個人の `hooks.json` に `harness user-hook` を呼ぶ hook を 2 つ置く。利用者は Codex の `/hooks` で一度だけ信頼する。**

- `user-hook session-start`: `.harness/manifest.json` があって配布物が無ければ、固定バージョンを `install` する。worktree でも clone でも動く。その session ではスキルが一覧に出ないので、`.agents/skills/<name>/SKILL.md` を直接読むよう model に伝える。配布物があれば `session-start.sh` の現在地を文脈に渡す（これまで Codex には SessionStart の現在地が渡っていなかった）。ハーネスの無いリポジトリでは何も出さない。
- `user-hook pre-tool-use`: プロジェクトの `.harness/scripts/codex-deny.sh` に判定を任せる。worktree ごとに信頼し直さなくても、標準 deny が効く。
- hook の command は「self-install した CLI のパスで user-hook を呼ぶ」だけの固定の 1 行にする。hook の定義が変わると信頼し直しになるので、処理の中身は CLI の側で変える。
- 置き先は `--codex-home <dir>`（複数可）。無ければ `$CODEX_HOME` か `~/.codex` があるときだけ置く。既にある `hooks.json` は node で合わせ、ほかの hook は残す。node が無く、既に中身がある `hooks.json` には足せないので、足す 2 行を案内する。
- 信頼（`hooks.state`）は self-install が書かない。Codex が hook の中身を利用者に確かめさせる仕組みを飛ばすことになるため。

確かめたこと（2026-12-18、Codex CLI 0.178.0）: 配布物の無い clone で `codex exec` を動かすと、個人の SessionStart hook が固定バージョンを install し、その旨が model の文脈に入った。続けて model が `git push --force` を実行しようとすると、個人の PreToolUse hook が `codex-deny.sh` で止めた。

## 落選案と落選理由

- **`.codex/hooks.json` を commit する（0016 と同じ形）**: 信頼のキーに worktree のパスが入るので、新しい worktree ごとに信頼し直しが要る。worktree 管理ツールで作るたびに `/hooks` を開くことになる。
- **self-install が `hooks.state` に信頼まで書く**: Codex の hook の確認を利用者の目を通さずに済ませることになる。一度の `/hooks` で済むので、手間に見合わない。
- **Claude Code の個人設定にも同じ入口を置く**: Claude Code はプロジェクトの hook（commit された `.claude/settings.json`）が信頼なしで動くので、二重に走らない工夫が要る。今回は入れない。分岐元が 2.5.0 より前で hook の無い worktree を救いたくなったら検討する。

## 影響・やり直す条件

- Codex の利用者は、各 PC で一度 `harness self-install` を回し、`/hooks` で 2 つを信頼する。`self-install` をやり直しても command が同じなら信頼はそのまま。CLI を置く場所（`--dir`）を変えると信頼し直しになる。
- 個人の PreToolUse とプロジェクトの PreToolUse（`.codex/hooks.json`）が両方信頼されていれば、deny の判定が 2 回走る。どちらも同じスクリプトで、結果は同じ。
- `systemMessage` が Codex の画面に出るかは確かめていない（`codex exec` には画面が無い）。
- **やり直す条件**: Codex が個人の hook の信頼をプロジェクトごとにするようになったら、入口を見直す。
