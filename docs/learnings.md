# learnings — 踏んだ罠と対処

<!-- 書くのは「コードや git log から導出できないこと」だけ。分野の下に「**症状**（日付）: 原因。→ 再発したらまず見る所」を 4 行以内で足す。
     経緯と実測の詳細は書かない。日付は絶対日付で残す（ほかの docs とコードが日付で参照している）。
     プロジェクト非依存のものには [harness候補] を付ける。 -->

全体を読まず、触る分野の節か日付を `grep` で探す。2026-12-29 に縮める前の全文は `git show 9e52660:docs/learnings.md`。

## `harness update` と導入コピー（このリポジトリ）

- **linked worktree で `update` を回すと、導入コピーが公開済みの版に戻る**（2026-12-28）: 導入コピーどうしは揃うので `check --full` は通る。→ 版を上げた後の `update` は、本体の作業ツリーで回す。commit の前に `head -1 AGENTS.md` と manifest の `harness_version` が `VERSION` と同じかを見る。
- **merge の後に `update` を回すと "installed copies in sync" が落ちて push できない**（2026-12-19）: source が自分自身なので、`update` が今の HEAD を固定先に書く。→ feature の commit の前に `update` を回し、manifest も commit する。merge 後に MODIFIED が出たら、`update` →「導入コピーの固定を揃える」commit → `--full` → `push-gate.sh --stamp` → push の順。
- **並列のタスクの片方が `update` を回すと、もう片方の未コミットの変更を巻き込む**（2026-09-21）[harness候補]: `update` は `files_scope` に関係なく正本全体を同期する。→ `update` を含むタスクは並列にしない。並列にするなら worktree を分ける。
- **worktree の `update` が main tree の未コミットの変更を取り込む**（2026-09-18）[harness候補]: manifest の `source` が main tree を指していた（決定 0004）。→ worktree では `HARNESS_SOURCE=$(pwd)` を付ける。どこを見ているかは `harness status` の `source=… [由来]`。
- **`bin/harness` を変えた直後の `update` が 1 回では効かない**（2026-09-21）[harness候補]: 0.7.1 で直した（`tests/update.sh` U14）。→ 同梱が 0.7.0 以前のプロジェクトは、上げる最初だけ 2 回回す。1 回目でも検査は緑になる。
- **`update` の直後に `syntax error near unexpected token`**（2026-09-17）: bash は実行中のスクリプトを逐次読むので、自分を上書きすると壊れる。→ `reexec_if_vendored` が一時コピーから `exec` しているか、`HARNESS_REEXEC` が渡っているかを見る。
- **相対パスの `--source` が、別のディレクトリからの `update` で壊れる**（2026-09-17）: → `cmd_init` で絶対パスに直しているかを見る。
- **source の履歴を作り直すと、URL の source のキャッシュが古い版を黙って配る**（2026-10-16）: 0.11.2 で直した（`tests/source-cache.sh`）。それより前の CLI は直さない。→ `git -C ~/.cache/agent-harness/<ハッシュ> log --oneline -1` を source の最新と比べ、違えば `~/.cache/agent-harness` を各 PC で消す。

## Windows（Git Bash）

- **PowerShell / cmd の `bash` が WSL になる**（2026-12-10）[harness候補]: Git が PATH に足すのは `Git\cmd` だけ。Git Bash から起動した cmd では再現しない。→ Git Bash の `bash.exe` を自分で探す（`bin/harness` の `write_cmd_shim`）。試すときは PATH を `System32` と `Git\cmd` だけにする。
- **絶対パスが相対と誤られる**（2026-12-10）[harness候補]: `D:/…` は `/` で始まらない。`harness check` が永久に待つ、push の関門が `cd C:/…` を辿れない、という形で出る。→ 判定は `/*|[A-Za-z]:/*)`。`grep -n 'in /\*)' bin harness -r` で残りを探す。
- **「同じファイルか」の判定がすり抜ける**（2026-09-17）[harness候補]: `C:/`・`/c/`・`/tmp` が混在し、`-ef` も偽を返す。→ 内容ハッシュで比べる（`same_script`）。`project_root` は `cygpath -u` で直す。
- **`ln -s` がコピーになり、写した exe が黙って動かない**（2026-12-10）[harness候補]: `msys-2.0.dll` が見つからない。→ 写した先が `-L` でなければ、`ldd` の DLL（`/c/windows/` 以外）も写す。
- **clone すると managed が全部 MODIFIED、スクリプトも動かない**（2026-09-17）[harness候補]: autocrlf。→ `.gitattributes` の `eol=lf` を見る。`*.cmd` だけ CRLF。
- **`grep` で CR が見つからない**（2026-09-17・18）[harness候補]: Git Bash の grep は CR を落としてから照合する。→ `cmp`、`od -c`、`tr -d '\r'` の前後の `wc -c` で見る。

## bash と git の仕様

- **`"$var日本語"` が unbound variable になる**（2026-09-20）[harness候補]: macOS の bash 3.2。→ `${var}` と括る。`bash tests/lint-bash-compat.sh nonascii-var` を回す（`harness/adapters/` は対象外）。
- **`$( )` の中の関数で増やしたカウンタが初期値のまま**（2026-09-20）[harness候補]: サブシェルなので親に戻らない。→ 一時ファイルに追記して `wc -l` で数える。
- **TSV を `read` すると値が 1 つずれる**（2026-09-25）: IFS のタブは、続くと 1 つにまとめられる。→ 空の値を `-` で表す（`timings_extract` / `timings_upsert_tsv`）。
- **`checks.sh` に足した検査で `harness check` が無限に再帰する**（2026-09-18）[harness候補]: 二重引用符の中の `$` をエスケープしないと、読み込んだ時に展開される。→ `grep -n '[^\]$' .harness/checks.sh`。止めるには自分が起動したプロセスグループを `kill`。数行を超える検査は `tests/<name>.sh` に書く。
- **`git hash-object` が CRLF 化を見逃す**（2026-09-18）[harness候補]: filter を通してからハッシュを取る（決定 0002）。→ `--no-filters` を付ける。
- **`.git/index` を `cp` で写すと、同じサイズの変更を見逃す**（2026-12-24）[harness候補]: 写した index の更新時刻が新しくなり、中身の読み直しが省かれる。→ `cp -p`（`tests/stop-gate.sh` S23）。
- **hook が走らない**（2026-09-20）[harness候補]: index の mode が 100644 だと、git は `hint:` を 1 行出すだけで無視する。Windows では表に出ない。→ `git ls-files -s .githooks/pre-commit`。直すのは `chmod +x` と `git update-index --chmod=+x`。検査を壊して commit し、拒否されるところまで見る。

## テストと計測

- **検査が緑なのに実運用で壊れる**（2026-09-27）: 想定した形しか試していない。→ 対になる処理（読み取りと書き込み）の両方で同じケースを通す。判定を丸ごと無効にしても通るテストが無いかを見る。件数だけでなく値を見る。フィクスチャを、ほかの道具が書き換えた後の形でも作る。
- **PATH からディレクトリを外すテストが macOS でだけ落ちる**（2026-09-20）[harness候補]: macOS 15 以降は `jq` が `/usr/bin` にある。→ 実行ファイル単位で、`exit 127` のスタブで覆う。
- **実 `$PATH` を丸ごと写すテストが `exit 137`**（2026-09-21）[harness候補]: symlink が作れないと GB 単位のコピーになる。→ 小さなディレクトリで関数を直接試す。失敗にするのは 1 件も作れなかったときだけ。
- **外部プロセスを数えるスタブが無限に自分を呼ぶ**（2026-09-21）[harness候補]: zsh の `command -v` は名前だけを返すことがある。→ `PATH=/usr/bin:/bin:/usr/sbin:/sbin type -P <cmd>` で絶対パスにする。ハッシュの常駐サーバ（fifo）が固まるなら、`mkfifo` を失敗させて 1 件ずつの経路で測る。
- **呼び出し回数を grep で数えて外す**（2026-09-21）[harness候補]: ヘルパー経由と再実行が見えない（13 回と数えて実際は 45 回）。→ 対象の先頭でファイルに 1 行追記させ、実行して数える。
- **計測の単価が速すぎる**（2026-09-21）[harness候補]: 失敗の経路を測っていた（`update` は `--source` を受けない）。→ 計測でも終了コードを見る。
- **自分の記録だけを数えて「要らない」と決めた**（2026-12-28）[harness候補]: アプリの外からの取り込みが、記録に無かった。→ その記録を誰が書くかを確かめ、書かない経路（手での操作、ほかの会話、CI）を挙げる（決定 0038 の追補）。

## Claude Code

- **subagent がユーザーの既定と違うモデルで走る**（2026-09-29）[harness候補]: 優先順は、起動時の `model` > 定義の frontmatter > `CLAUDE_CODE_SUBAGENT_MODEL` > メイン。`model: inherit` は環境変数より優先される（決定 0011）。→ 空の agent に、自分の system prompt にあるモデル名を報告させる。`.claude/agents/` の変更は新しい session で確かめる。手で直しても `update` で戻るので、`render_agent` か `docs/roles/` を直す。
- **`permissions.ask` が auto モードで確認を出さない**（2026-10-16）: 原因は不明で、公式 docs と食い違う。→ 関門は `deny` か PreToolUse hook の deny で作る（決定 0014）。`ask` は無害な形で試してから頼る。
- **commit のレビューの結果が push の後に届く**（2026-10-16）: security-guidance プラグインは 1 分前後かかり、指摘が無ければ通知しない。→ 結果は `.git/sg-reviewed-shas` と `~/.claude/security/log.txt` の `Commit review:`。今は push の前に 1 回だけレビューする（決定 0014）。
- **push の語を書いただけのコマンドが関門に止まる**（2026-10-16）: ヒアドキュメントの中身は外して見る（1.2.0）。それでも止まるなら、文章を Write で一時ファイルに書く。止めすぎの側に倒しているのは意図どおり。
- **長い heredoc が `unexpected EOF` で落ちる**（2026-09-17）: 原因は未特定。→ 長いファイルは Write で書く。
- **会話の最初の応答まで約 30 秒かかる**（2026-12-27）[harness候補]: MCP サーバーの 1 つがツールの一覧を返さず、時間切れを待つ。→ `~/Library/Caches/claude-cli-nodejs/<プロジェクト>/mcp-logs-*/` で `Failed to fetch tools: Request timed out` を探し、`/mcp` で無効にする。
- **スキルの手順を直しても効かない**（2026-12-27）[harness候補]: その会話がスキルを開いていない。→ 会話の記録（`.jsonl`）の `tool_use` にスキルのパスがあるかを見る。無ければ、毎回読まれる場所（道具の説明文、`AGENTS.md`）に要点を書く。

## Codex

- **hook が `"ask"` を返すと、確認なしにコマンドが走る**（2026-12-20、CLI 0.178.0）[harness候補]: `deny` しか受けず、ほかは hook の失敗として通す（決定 0027）。→ `harness/adapters/codex/deny.sh` は `deny` だけを返す。出た確認が hook のものかは、`~/.codex/sessions/…/rollout-*.jsonl` の `sandbox_permissions` で見分ける。
- **`/hooks` が「No hooks installed」**（2026-12-20、CLI 0.179.0）[harness候補]: 未信頼のほか、`hooks.json` の最上位に `description` と `hooks` 以外のキーがあると丸ごと捨てられる。→ app-server の `hooks/list` の `warnings` を見る（`harness/adapters/codex/README.md`）。
- **サブディレクトリの `AGENTS.md` が効かない**（2026-09-17）[harness候補]: ルートから cwd までしか読まない（Claude Code はファイル基準）。→ 統括が規律の全文を実装役に貼る。確実に効かせるものは検査にする。
- **「読めていますか」と聞くと、読めていても「無い」と答える**（2026-09-21）[harness候補]: → 一意な文字列を対象に仕込み、それが返るかで判定する。hook は、hook 自身にファイルを書かせて確かめる。

## 統括と並列の作業

- **統括が 1 セッションで全タスクを通すと、後半に精度が落ちる**（2026-09-22）[harness候補]: タスクごとに畳む決まりは守れなかったので、区切り（分解の合意後、依存の合流点、最終レビューの前、context の要約の後）で畳む（決定 0029）。→ 「まだ入る」は続ける理由にならない。
- **実装役が走っている間の `git add -A` が、編集中のファイルを巻き込む**（2026-09-28）: → 触ったファイルだけを指定する。commit の前に `git status --porcelain` を見る。待てるなら commit しない。
- **worktree が古い commit で払い出される**（2026-09-18）[harness候補]: 2.4.0 から `harness install` が遅れを言う（決定 0017）。→ `git merge-base --is-ancestor main HEAD` で確かめ、独自の commit が無いうちに `git merge --ff-only main`。
- **レビュアーを上位モデルで並列に起動すると、レート上限に当たる**（2026-09-18）[harness候補]: 1 体で 10〜18 万トークン読む。→ レビュアーは下位モデル（0.5.0 で反映）。止まった体は捨てず、上限が戻ってから「中断地点から再開」を送る。
- **下位モデルに替えても、所要時間は短くならない**（2026-09-18）[harness候補]: ツールの往復で補う（opus 40 往復・39 分、sonnet 344 往復・45 分）。→ 時間は、検査の速さ、並列、スコープで縮める。
- **版を上げるときに CHANGELOG の取りこぼしが見つかる**（2026-09-18）[harness候補]: 実装役は指示に無いことを書かない（0.5.0 で指示に足した）。→ `git log <前の版>..HEAD` と突き合わせる。
- **統括が、反証に回す指摘を決められない**（2026-09-18）[harness候補]: 本文を開かない決まりなので、要約に修正コストが要る（0.5.0 で反映）。→ 無ければ、その担当に聞き返す。
- **実装役が検査を裏で回し、完了待ちのまま止まる**（2026-09-17）[harness候補]: 0.5.0 で「前面で回す」と指示に書いた。→ report が空のまま時間が経っていたら、まずこれを疑う。
