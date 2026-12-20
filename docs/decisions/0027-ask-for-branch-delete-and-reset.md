# 0027: Claude の settings 断片で `git branch -D` と `git reset --hard` を deny から ask へ移す（Codex は deny のまま）

- 日付: 2026-12-20
- 状態: 採用
- 発端: [issue #27](https://github.com/takumifukasawa/agent-harness/issues/27)（導入先の要望）

## 背景

Claude の settings 断片（`harness/adapters/claude/settings.fragment.json`）は `permissions.deny` に `git push --force*` / `git push -f*` / `git reset --hard*` / `git branch -D*` / `gh repo delete*` を入れていた。導入先で次が起きた（2026-12-20）。

- 統括がマージ済みのバックアップブランチを消す前にユーザーへ確認し、ユーザーが承認したが、`git branch -D` は deny で止まり、ユーザーが `!` で手で打った。
- タスクの worktree で push していないコミットを `git reset --hard` で捨てられず、revert のコミットで代えた（履歴に残る）。
- deny はどの settings ファイルの allow / ask よりも強いので、プロジェクトが `settings.local.json` で緩められない。`.claude/settings.json` を直しても次の `harness update` が戻す。

## 採用案

1. **Claude: `git reset --hard*` と `git branch -D*` を `permissions.ask` に移す。** 毎回ダイアログでユーザーの承認が要るので黙っては走らないが、承認した操作に手作業の回避が要らなくなる。断片の `_retired.permissions.deny` に 2 つを載せ、既存プロジェクトの deny から `harness update` で消す（1.3.0 の仕組み）。
2. **force push と `gh repo delete` は deny のまま。** 押し出した履歴やリポジトリを消すもので、ask の 1 クリックで開ける操作にしない。
3. **AGENTS.md の「破壊的な git 操作を指示なしに行わない」は変えない。** ask は「指示を受けた後に実行できる」ようにするだけ。
4. **Codex は deny のまま（`harness/adapters/codex/deny.sh`）。** 2026-12-20 に Codex CLI 0.178.0 で確かめた（`harness/adapters/codex/README.md`）:
   - PreToolUse hook の `permissionDecision: "ask"` は非対応。返すと hook の失敗扱いでコマンドが素通りする。
   - 確認が出るのはモデルが自分で権限の引き上げを頼んだときとサンドボックスに止められたときだけで、設定しだいで出ない。
   - rules の `decision="prompt"` はプロジェクトに置いて効くか見分けられず、効いても先頭一致で `git -C . reset --hard` を拾えない。

## 落選案と落選理由

- **現状どおり deny**: ユーザーが承認した操作まで人間が手で打つことになり、revert で代えると履歴が汚れる。プロジェクト側で緩める手段が無い。
- **プロジェクトが選べる設定にする（deny / ask の切り替え）**: 配布物と manifest に設定が 1 つ増える。プロジェクトは `settings.local.json` に deny を書けば締め直せる（deny が勝つ）ので、既定を ask にすれば足りる。
- **force push も ask にする**: 押し出した履歴を壊し、他の clone に波及する。ask の承認 1 回で開けるには重い。
- **Codex も hook で ask を返す**: 非対応で素通りになる（実測）。止めていたものが止まらなくなる。
- **Codex は rules の `decision="prompt"` で ask にする**: 効くか確かめられず、先頭一致で書き方を変えると拾えない。deny.sh は正規化して拾っている（決定 0009 の追記）。

## 影響・やり直す条件

- `bypassPermissions` モードでは ask は確認なしで通る。これまでの deny はこのモードでも止まっていた。このモードで使うプロジェクトで止めたいなら、`.claude/settings.local.json` の `permissions.deny` に 2 つを書く。
- プロジェクトが自分で同じ文字列の deny を書いていた場合も `_retired` で消える（区別できない）。CHANGELOG の作業に書き戻し方を書く。
- **やり直す条件**: (a) Codex の PreToolUse hook が `ask` に対応したら、`deny.sh` の 2 つを ask に揃える。(b) ask でも事故が起きたら（承認の流れ作業など）deny に戻す。
