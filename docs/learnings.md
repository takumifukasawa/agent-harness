# learnings — 踏んだ罠と対処

<!-- 書くのは「コードや git log から導出できないこと」だけ。
     形式は「症状 → 原因 → 対処（再発したらまず X を見る）」。日付は絶対日付。
     プロジェクト非依存のものには [harness候補] を付ける。 -->

## 2026-12-20 Codex の PreToolUse hook が `"ask"` を返すと、確認は出ずにコマンドが走る [harness候補]
- 症状: hook が `permissionDecision: "ask"` を返したのに、Codex は「PreToolUse hook returned unsupported permissionDecision:ask」と出し、確認なしにそのコマンドを実行した（CLI 0.178.0）。
- 原因: Codex の PreToolUse hook は `deny` しか受けず、知らない値は hook の失敗として扱って fail-open する。確認が出る場面はあるが、それはモデルが自分で `sandbox_permissions: "require_escalated"` を付けたときかサンドボックスに止められたときで、hook とは関係がない。
- 対処 / 再発したら: Codex の hook では `deny` だけを返す（決定 0027）。Claude 側を `ask` に変えても、`harness/adapters/codex/deny.sh` は揃えて緩めない。確認が出たかを調べるときは、その確認が hook から来たのか、モデルが頼んだ権限の引き上げなのかを、Codex の session の記録（`~/.codex/sessions/…/rollout-*.jsonl` の `sandbox_permissions`）で見分ける。

## 2026-12-28 linked worktree で `update` を回すと、導入コピーが公開済みの版に戻る

- 症状: worktree で `VERSION` を上げて `bash bin/harness update` を回すと、`AGENTS.md` と `.harness/manifest.json` が、GitHub にある前の版の内容になった。差し込んだルールが消えるが、`check --full` は通る（導入コピーどうしは揃っているため）。
- 対処: 版を上げた後の `update` は、取り込んだ後に本体の作業ツリーで回す。commit の前に `head -1 AGENTS.md` と manifest の `harness_version` が `VERSION` と同じかを見る。

## 2026-12-19 main に merge した後に `bash bin/harness update` を回すと、"installed copies in sync" が落ちて push できない
- 症状: feature ブランチを main に merge した後に `update` を回すと、`.harness/manifest.json` の `source_commit` が書き換わる。`harness status` は MODIFIED を出し、`check --full` の "installed copies in sync" が落ちる。未コミットの manifest で `--full` を回しても、push の関門はその記録を受け付けない。
- 原因: このリポジトリは source が自分自身の作業ツリーなので、`update` は今の HEAD を固定先として manifest に書く。導入コピーが manifest の固定先と食い違う。
- 対処 / 再発したら: feature の commit の前に `bash bin/harness update` を回し、manifest も一緒に commit してから merge する。merge 後に `harness status` が MODIFIED を出したら、`update` を回して「chore: 導入コピーの固定を <commit> に揃える」を commit し、そのうえで `--full` → `push-gate.sh --stamp` → push の順に進める。

## 2026-12-20 Codex の `/hooks` が「No hooks installed」なのは、未信頼ではなく読み込みの失敗のことがある [harness候補]
- 症状: Codex の `/hooks` → PreToolUse が「No hooks installed for this event.」。プロジェクトを信頼しても hook を信頼する操作が出ない。`harness doctor` は「hook 定義が信頼されていない」の WARN を出していた。
- 原因: Codex はトップレベルに `description` と `hooks` 以外のキーがある `hooks.json` を丸ごと捨てる（CLI 0.179.0）。配布用の `hooks.json` に説明用の `_harness` を置いていた。未信頼のときと画面の見え方が似ていて、doctor も区別していなかった。
- 対処 / 再発したら: まず app-server の `hooks/list` の `warnings` を見る（手順は `harness/adapters/codex/README.md` の「`hooks.json` に置けるキー」）。説明やメタ情報は `description` に入れ、独自のキーを足さない。

## 2026-12-10 素の PowerShell / cmd の `bash` は WSL のことがある [harness候補]
- 症状: `harness.cmd` を PowerShell から呼ぶと `/bin/bash: D:\…\harness: No such file or directory`。Git Bash の中から `cmd //c` で試すと動くので気づきにくい。
- 原因: Git のインストーラが PATH に足すのは `Git\cmd`（`git.exe` だけ）。`bash` は `C:\Windows\System32\bash.exe`（WSL）に解決される。Git Bash から起動した cmd は Git Bash の PATH を引き継ぐので再現しない。
- 対処 / 再発したら: `.cmd` から bash を呼ぶときは Git Bash の `bash.exe` を自分で探す（`bin/harness` の `write_cmd_shim`）。試すときは PATH を `System32` と `Git\cmd` だけにして `cmd //c` で呼ぶ（素の PATH はレジストリの `HKLM\…\Session Manager\Environment` と `HKCU\Environment` の `Path`）。

## 2026-12-10 Windows の絶対パスは `/` で始まらない（`case … in /*)` が相対と誤る） [harness候補]
- 症状: linked worktree で `harness check` が「別の harness check が走っている」と言って永久に待つ。push の関門が `cd C:/…` の後の push を「辿れない」で止める。
- 原因: `git rev-parse --git-path`（linked worktree）や Claude Code が渡すパスは `D:/…` の形。`case "$p" in /*)` で絶対パスを判定すると相対とみなし、前に別のパスを繋いで存在しない場所になる。
- 対処 / 再発したら: 絶対パスの判定は `/*|[A-Za-z]:/*)` にする。`grep -n 'in /\*)' bin harness -r` で同じ形が残っていないかを見る。

## 2026-12-10 Git Bash の `ln -s` はコピーになり、写した exe は DLL が無くて黙って動かない [harness候補]
- 症状: PATH を「必要なコマンドだけをリンクした置き場」に絞るテスト（`tests/push-gate.sh` の jq 無し）が Windows でだけ落ちる。エラーは出ず、コマンドが何も出力しない。
- 原因: MSYS の既定（`winsymlinks` 無し）では `ln -s` がファイルをコピーする。コピーした `sed.exe` などは `msys-2.0.dll` を隣にも PATH にも見つけられない。
- 対処 / 再発したら: 写した先が `-L` でなければ、`ldd` で依存する DLL（`/c/windows/` 以外）も同じ置き場へ写す。

## 2026-09-22 統括が 1 セッションで全タスクを通すと、ハーネスが解こうとした問題をそのまま再現する [harness候補]
- 症状: `task-orchestrate` で 2 題材（12 タスク + レビュー 8 観点 + 反証 2 体）を**ひとつの統括セッションで通した**。後半、`DESIGN.md` を読まずに「このハーネスは手順を守らせる道具ではない」と総括して外し、ユーザーに指摘されて訂正した。統括の書き戻し漏れも計 5 件レビューに拾われた。
- 原因: `task-orchestrate` §2.3 は「統括のセッションは**再試行の間は切らない**が、**タスクが完了したら切る**（次のタスクに文脈を持ち越さないため）」と書いている。これを守らず通した結果、**`DESIGN.md` §1 が挙げる症状「1 機能が 1 つのコンテキストに収まらず、後半ほど仕様やコードを読む余地が減る」を、ハーネス自身の開発で再現**した。役割定義が禁じる「spec 本文とレビュー全文を文脈に載せない」も破っていた。
- 2026-12-24 追記: 「タスクごとに畳む」は 3 回続けて守れなかったので、区切り（分解の合意後・依存の合流点・最終レビューの前・context の要約が起きた後）で畳む形に変えた（[決定 0029](decisions/0029-feature-lanes.md)）。下は当時の対処。
- 対処 / 再発したら: **タスクが done になったら、統括のセッションも畳む**（`session-handoff` → `/clear` → 次のセッションで `session-catchup`）。`.harness/state/` は「切っても続きから拾える」ための土台で、**切らずに済ませるためのものではない**。切らないのは再試行の間と準備フェーズだけ。「まだ入るから続けられる」は理由にならない（入ることと、精度が保たれることは別）。

## 2026-09-21 `harness update` はタスクの files_scope を超えて全体を同期する（並列タスクの事故） [harness候補]
- 症状: 実装役 2 体を「触るファイルが重ならないから」と判断して並列に走らせたところ、片方が `bash bin/harness update` を回した瞬間に、**もう片方の未コミットの `bin/harness` を導入コピー（`.harness/bin/harness` と `manifest.json`）へ巻き込んだ**。巻き込まれた側が `git checkout` と manifest の手で修復するはめになった。
- 原因: `update` は正本（`harness/` と `bin/harness`）**全体**を見て導入コピーを同期する。**タスクの `files_scope` は実装役の編集範囲を縛るだけで、`update` が同期する範囲には効かない。** 同じ作業ツリーを共有している以上、片方の未コミット変更も「正本の現在の内容」として同期対象になる。
- 対処 / 再発したら: **`bash bin/harness update` を回すタスクは並列にしない。** どうしても並列にするなら `git worktree` で作業ツリーを分ける。統括が並列可否を判断するときは「触るファイルが重なるか」ではなく「**リポジトリ全体を同期するコマンド（`update`）を含むか**」で見る。`files_scope` が分かれていても安全とは限らない。

## 2026-09-21 `bin/harness` を変えた直後の `harness update` は 1 回では効かない [harness候補]
- 症状: `plan()` に配布エントリを 2 行足して `bash bin/harness update`（正本から実行）を回したのに `new=0` で何も配られなかった。同じコマンドをもう一度回したら `new=2` で配られた。
- 原因: `maybe_delegate` は「同梱コピーと内容が違えば同梱コピーへ委譲する」ので、**正本から起動しても実際に走るのは古い `.harness/bin/harness`**。その update が CLI 自身を新しい内容へ入れ替えるため、**新しい `plan()` が効くのは次回の update から**。
- 対処 / 再発したら: **版 0.7.1 で直した**（source を解決した後、その `bin/harness` が実行中のものと違えばそちらで実行し直す。回帰は `tests/update.sh` の U14）。**ただし同梱コピーが 0.7.0 以前のプロジェクトでは、上げる最初の 1 回だけ 2 回回す必要がある**（1 回目で CLI 自身が入れ替わる）。`harness check` の "installed copies in sync" は 1 回目で緑になるので、それだけ見ていると「配られたつもり」で進んでしまう。

## 2026-09-21 エージェントに「読めていますか」と聞いても確認にならない（canary を仕込む） [harness候補]
- 症状: Codex が `<subdir>/AGENTS.md` の連鎖をどこまで読むかを実機確認するため、`sub/` を cwd にして「ルートの AGENTS.md に書かれているコマンドは何ですか。無ければ『無い』」と聞いたら **2 回とも「無い」**と答えた。`--skip-git-repo-check` の有無も変えて再現したので「ルートは読まれない（公式 docs と食い違う）」と結論しかけた。実際は**読めていた**。
- 原因: LLM は「その内容がコンテキストのどこに由来するか」を正しく申告できない。質問が指す対象（「agent-harness が管理しているブロックの、実装後に回すコマンド」）を特定できなければ、**読めていても「無い」と答える**。否定の回答は「読めていない」の証拠にならない。
- 対処 / 再発したら: **一意な canary 文字列を対象ファイルに仕込んで、それが返るかで判定する**（`ROOT-CANARY-5513` を追記して聞き直したら一発で返ってきた）。hook のように出力が混ざる対象は、**hook 自身にファイルを書かせて副作用で証拠を残す**（`date > .codex/ran-<event>.txt`）。ラベル（`hook: PreToolUse`）だけでは、個人設定の hook が走ったのかプロジェクトの hook が走ったのか区別できない。

## 2026-09-21 「何回呼ばれるか」を grep で数えると外す（ヘルパー経由の呼び出しが見えない） [harness候補]
- 症状: `tests/doctor.sh` が `harness doctor` を何回呼ぶかを grep で数えて 13 回とし、「`doctor` を速くしても効かない」と結論した（`docs/spec/check-speed.md` の B1b）。実測すると **45 回**で、`doctor` はそのテストの最大の項目だった。`init` は逆に 15 回のはずが 5 回（フィクスチャ共有が効いていた）。
- 原因: テストは `run_doctor` / `run_doctor_in` などの**ヘルパー関数**経由で呼ぶので、`harness doctor` という文字列がソースに出てこない。さらに `update` は `reexec_if_vendored` で 1 呼び出しが 2 プロセスになるため、数えた値の意味もずれる。
- 対処 / 再発したら: 回数は**実行時に数える**。`bin/harness` と `harness/scripts/doctor.sh` の先頭に `[ -n "${HARNESS_COUNT_FILE:-}" ] && echo "harness ${1:-}" >> "$HARNESS_COUNT_FILE"` を 1 行足し、環境変数を立ててテストを 1 回回してから `git checkout` で戻す（所要 1 分、オーバーヘッドはほぼ 0）。最適化の対象を決める前に必ずこれをやる。

## 2026-09-21 外部プロセスを数える PATH スタブは exec 先を絶対パスで書く [harness候補]
- 症状: `cp` / `find` などのラッパーを PATH の先頭に置いて起動回数を数えようとしたら、`init` が返ってこなくなり `find` が **13087 回**起動していた。
- 原因: スタブ生成時に `real=$(command -v find)` の結果をそのまま埋めたが、zsh ではこれが**フルパスではなく `find` という名前だけ**を返すことがある。`exec find "$@"` は PATH 先頭のスタブ自身を呼ぶので無限再帰になる。
- 対処 / 再発したら: スタブは `PATH=/usr/bin:/bin:/usr/sbin:/sbin type -P <cmd>` で**絶対パスを解決してから**書く（生成したスタブの `exec` 行を 1 つ目視する）。なお `bin/harness` のハッシュ常駐サーバ（fifo）は子プロセスに fd 3/4 を渡すので、スタブで bash を 1 段挟むと fifo の相手が閉じずデッドロックすることがある。計測目的なら `mkfifo` を失敗させて 1 件ずつの経路に落とすと避けられる。

## 2026-09-21 `harness update` に `--source` を渡すと即 die する（計測の単価を誤る） [harness候補]
- 症状: `update` 1 回の所要を「224ms」と測ってしまった。実際は **829ms**。
- 原因: `--source` は `init` のオプションで、`cmd_update` は `--ref` 以外を `die "unknown option"` で弾く。計測スクリプトが出力を `>/dev/null 2>&1` に捨てていたので、失敗経路の時間を単価として持ち帰っていた。
- 対処 / 再発したら: 単価を測るループでも**終了コードを見る**（`|| echo "FAILED"` を足す）。「妙に速い」と感じたら、まず出力を捨てるのをやめて 1 回手で実行する。

## 2026-09-17 update が同梱 CLI 自身を上書きすると bash が構文エラーで落ちる
- 症状: `bash .harness/bin/harness update` の処理は完了するのに、直後に `syntax error near unexpected token` で exit 2。
- 原因: bash は実行中のスクリプトを逐次読むので、`cp` で同じ inode を書き換えると残りを新内容で読む。
- 対処 / 再発したら: `reexec_if_vendored` が一時コピーから `exec` し直しているか、`HARNESS_REEXEC` が渡っているかを見る。

## 2026-09-17 Windows で「同じファイルか」の判定が全部すり抜ける [harness候補]
- 症状: 上の再実行ガードを入れても効かない。PATH の `harness` からの委譲も抑止されない。
- 原因: `git rev-parse --show-toplevel` は `C:/...`、`realpath` は `/tmp/...` や `/c/...` を返し、文字列比較は一致しない。`[ a -ef b ]` も `C:/` 形式で偽を返した。
- 対処 / 再発したら: パスで判定せず `same_script`（内容ハッシュ）で判定する。`project_root` は `cygpath -u` で正規化する。Windows で「一致するはずなのに一致しない」ときは、まずパス形式の混在を疑う。

## 2026-09-17 相対パスの --source は別ディレクトリからの update で壊れる
- 症状: サブディレクトリから `update` すると `clone に失敗: ../up stream`。
- 原因: manifest に相対パスのまま保存していた。
- 対処 / 再発したら: `cmd_init` で `[ -d "$source" ] && source="$(cd "$source" && pwd)"`。

## 2026-09-17 Windows の autocrlf で managed ファイルが全部 MODIFIED になる [harness候補]
- 症状: 別 PC で clone すると `harness status` が全件 MODIFIED、bash スクリプトも動かない。
- 原因: checkout 時に CRLF へ変換され、ハッシュも実行も壊れる。
- 対処 / 再発したら: init が `.gitattributes` に `.harness/** text eol=lf` 等を書く。ハッシュ比較の対象（managed / generated とその生成元）はすべて LF 固定にする。`*.cmd` だけ CRLF。

## 2026-09-17 Codex のサブディレクトリ AGENTS.md は cwd 基準 [harness候補]
- 症状: パス限定の規律を置いても Codex で効かない。
- 原因: Codex はルートから cwd までの連鎖しか読まない（公式 docs）。Claude Code はファイル基準で読む。
- 対処 / 再発したら: 統括が規律ファイルの全文を実装役に貼る（`task-orchestrate` §2.1）。確実に効かせたい規律は検査に落とす。

## 2026-09-17 heredoc がツール経由の bash で失敗する
- 症状: `cat > file <<'EOF'` を含む長いコマンドが `unexpected EOF while looking for matching quote` で落ちる。
- 原因: ツールのコマンド受け渡しで引用が崩れる（詳細は未特定）。
- 対処 / 再発したら: 長いファイルは Write ツールで書く。bash の heredoc は短いものに限る。

## 2026-09-17 Git for Windows の grep で CR（`\r`）がマッチしない [harness候補]
- 症状: ファイルに CR バイトが実在する（`od -c` / `cat -A` で見える）のに、`grep -q $'\r' file` や CR だけのパターンファイルを使った `grep -f` が一貫して不一致になる。
- 原因: 未特定（Git for Windows 同梱 grep 3.0 で再現。`harness doctor` の B5 実装時に遭遇）。2026-09-18 に原因判明、下の学びを参照。
- 対処 / 再発したら: grep で CR を探さない。`tr -d '\r'` の前後でバイト数（`wc -c`）を比べて CR の有無を判定する（`harness/scripts/doctor.sh` の B5 がその形）。

## 2026-09-18 Git Bash の grep はテキストモードで CR を落とすため CRLF 検出に使えない [harness候補]
- 症状: 上の 2026-09-17 の学びの原因調査。CRLF 化されたファイル（`cmp` や `od -c` では CR が見える）に対し、どんな書き方で `grep` に CR（`\r`）を探させても一致しない。
- 原因: Git Bash（MSYS2）同梱の grep はテキストモードでファイル・パイプを読み、CR を改行の一部として落としてから照合する。渡す前のバイト列に CR が実在しても grep 自身が消費前に捨てるので、パターンの書き方では回避できない。
- 対処 / 再発したら: CRLF・CR の有無を判定するのに grep を使わない。`cmp -s a b` で2ファイルの一致を見るか、`od -c file` の出力（`\r` が文字列として現れる）を見る。バイト数比較でもよい（`tr -d '\r' < f | wc -c` と `wc -c < f` の差）。

## 2026-09-18 `git hash-object` はリポジトリの外・素で呼んでも core.autocrlf を適用する [harness候補]
- 症状: `--no-filters` を付けずに `git hash-object` で 2 ファイルの内容一致を判定すると、CRLF 化されただけの LF 管理ファイルが「一致（未変更）」と誤判定される。`status` の MODIFIED 判定・`update` の上書き/復元判断・検査 "installed copies in sync" の 3 経路が同時にこれで壊れていた（`docs/decisions/0002-update-repairs-managed-files.md`）。
- 原因: 素の `git hash-object` は `.gitattributes` の `text eol=lf` と環境の `core.autocrlf` によるフィルタを通してから hash を取る。CRLF 化されたファイルもフィルタで LF に正規化されてから hash されるため、ハッシュだけ比べると「同じ」に見える。
- 対処 / 再発したら: 2 つのファイルの内容が同じかを判定する処理はすべて `git hash-object --no-filters` を使う（素の `git hash-object` を使っている箇所が無いか grep する）。`harness/scripts/doctor.sh` の `content_eq` と `bin/harness` の `hash_of()` がその形。

## 2026-09-18 worktree 内の `harness update` が main tree の未コミット変更を取り込む [harness候補]
- 症状: 複数の実装役を git worktree で並列に動かし、各自が `harness/` を直して `bash bin/harness update` で同期する運用にしたところ、worktree 側の update が **main tree で別の実装役が編集中だった未コミットの `harness/skills/harness/SKILL.md`** を `.agents/skills/` 等に取り込みかけた。
- 原因: `.harness/manifest.json` の `source` に **main tree の絶対パス**が入っており、`cmd_update` はそれしか見ない（`--source` 上書きが無い）。worktree はコミット済みの manifest をそのまま持つので、自分ではなく main tree を指す。
- 対処 / 再発したら: **worktree の中で update / diff / upstream を回すときは `HARNESS_SOURCE=$(pwd)` を付ける**（`HARNESS_SOURCE=$(pwd) bash bin/harness update`）。manifest を書き換えて戻す手順は要らない。T09（決定 0004）で解決順が 環境変数 `HARNESS_SOURCE` > `.harness/source.local` > `manifest.source` になり、manifest には機械依存の絶対パスを書かなくなった。どこを見ているかは `bash .harness/bin/harness status` の見出し行（`source=... [由来]`）で確認できる。`harness doctor` の B10 も辿れなければ WARN を出す。

## 2026-09-18 worktree は古い分岐点で払い出されることがある [harness候補]
- 症状: サブエージェント用に払い出した worktree が、main の最新ではなく**かなり古いコミット**（このときは 14 コミット前）で止まっていた。spec も実装も無い状態で作業を始めかけた。
- 原因: worktree の作成元が最新の main とは限らない。払い出し側（エージェント基盤）の都合で決まる。
- 対処 / 再発したら: **worktree で着手する前にまず `git merge-base --is-ancestor <branch> main` を見る**（`main` がこの worktree の祖先か = 追いついているか）。追いついていなければ、独自コミットが無いうちに `git merge --ff-only main` で追いつく。spec や前提のタスクの成果物が「無い」ように見えたら、ファイルを探す前にこれを疑う。統括は払い出し直後に一度確認する。 → 2.4.0 で `harness install` が linked worktree で遅れを言うようにした（決定 0017）。

## 2026-09-18 レビュアーを全部上位モデルで並列起動するとセッションのレート上限に当たる [harness候補]
- 症状: `task-orchestrate` §3 の最終レビューで観点別レビュアー 4 体を全部 opus で同時起動したところ、3 体が起動直後に 429（session limit）で停止。レポートは 1 件も書かれなかった。
- 原因: 1 体あたり 10〜18 万トークン読む役を 4 体同時に走らせると、5 時間枠の残量を一度に食い潰す。
- 対処 / 再発したら: **レビュアーと反証役は既定で下位モデル**にする（根拠を「コードの該当行かテストの出力」に縛ってあるので足りる）。統括だけ上位を保つ。停止した体は破棄せず、上限リセット後に同じエージェントへ「中断地点から再開」を送れば文脈を保ったまま続きから書かせられる。
- → **harness v0.5.0 へ昇格**（`harness/skills/task-orchestrate/SKILL.md` §3.2 と `harness/docs-template/roles/reviewer.md`）。

## 2026-09-18 下位モデルに落としても壁時計時間は短くならない [harness候補]
- 症状: コスト削減のため実装役を opus → sonnet に下げたが、所要時間が縮まらなかった。
- 原因: 実測 — T06(opus) 39 分 / 40 ツール往復 / 116k トークン、T07(sonnet) 45 分 / **344 ツール往復** / **462k トークン**。下位モデルは試行回数で補うのでツール往復が桁で増える。単価差でコストは下がるが、往復ぶん時間は延びる。
- 対処 / 再発したら: モデルを下げるのは**コスト**のため。ETA を縮めたいならモデルではなく、検査の実行時間・タスクの並列化・スコープで削る。

## 2026-09-18 実装役は CHANGELOG に書かないので版切りで取りこぼす [harness候補]
- 症状: 版を切る段になって、利用者に影響する変更（`doctor` の頑健性修正、検査 2 件の追加）が `CHANGELOG.md` の `[Unreleased]` にまったく無いことが発覚した。版切り担当は「`[Unreleased]` を版見出しへ移す」指示しか持っていないので、**空のまま移してしまう**。
- 原因: 実装役への指示テンプレ（`task-orchestrate` §2.1）に CHANGELOG が入っていない。受け入れ条件に明示したタスク（T05・T08）は書いたが、明示しなかったタスク（T10）は書かなかった。**指示に無いことはやらない**のが実装役の正しい振る舞いなので、これは実装役の落ち度ではなく手順の穴。
- 対処 / 再発したら: 版が合わない・移行手順が足りないと気づいたら、まず **`git log <前の版>..HEAD` と `CHANGELOG` の差**を突き合わせる。恒久対策は §2.1 の指示テンプレに「利用者に影響する変更なら `CHANGELOG.md` の `[Unreleased]` に書く（挙動変更とプロジェクト側で必要な作業）」を足すこと。
- → **harness v0.5.0 へ昇格**（`harness/skills/task-orchestrate/SKILL.md` §2.1 の指示テンプレ）。

## 2026-09-18 統括はレビューの「単独報告かつ修正コスト高」を自分で見積もる必要がある [harness候補]
- 症状: `task-orchestrate` §3.4 は「報告者が 1 体だけ **かつ** 修正コストが高い指摘だけ反証に回す」と決めているが、**統括はレビュー本文を開かない**規律なので、要約に修正コストが書かれていないと判定できない。
- 原因: レビュアーへの指示で「報告 1 件ごとに修正コスト（高/低）」を report 本文に書かせていたが、**統括が受け取る要約の項目に入れていなかった**。
- 対処 / 再発したら: レビュアーに返させる要約の形式に **重大度・場所・見出しに加えて「修正コスト（高/低）」**を必ず入れる。入っていなければ、本文を開かずに当人へ聞き返す（1 往復で済む）。
- → **harness v0.5.0 へ昇格**（`harness/skills/task-orchestrate/SKILL.md` §3.2 と `harness/docs-template/roles/reviewer.md` の「報告の形式」）。

## 2026-09-17 実装役が検査を裏プロセスで回して自分の完了待ちで止まる [harness候補]
- 症状: 実装役に「終わったら検査を回して出力を report に貼れ」と指示すると、検査をバックグラウンドで起動してからその完了を待つ形になり、**待ちのまま進まなくなる**。統括が「前面で回して報告せよ」と催促して初めて動いた。
- 原因: 指示が「回す」としか書いておらず、前面／裏を決めていなかった。検査は数分かかるので、裏に回したくなる動機がある。
- 対処 / 再発したら: 実装役が黙り込んだら、まず**検査を裏で回していないか**を疑う（report が空のまま時間だけ経っているのが徴候）。指示テンプレに「前面（フォアグラウンド）で回す」と明記する。
- → **harness v0.5.0 へ昇格**（`harness/skills/task-orchestrate/SKILL.md` §2.1 の指示テンプレ）。

## 2026-09-18 checks.sh に inline で `$(...)` を書くと harness check が無限再帰する [harness候補]
- 症状: `.harness/checks.sh` に検査を 1 行足したら、`harness check` が終わらなくなった。5 時間で **bash プロセスが 1833 個**に増え、14 秒おきに 1 段ずつ親子関係が伸びていた（全部同じ PGID）。使い捨てディレクトリも増え続ける。
- 原因: `checks.sh` は check.sh に **source される**シェルファイルで、`check "名前" "コマンド"` の第 2 引数は二重引用符の文字列。ここに `$(...)` や `$VAR` を**エスケープせずに**書くと、**checks.sh を読み込んだ瞬間に展開される**（検査が実行される時ではない）。展開された中身が `harness check` だったため、checks.sh のロード → harness check → checks.sh のロード → … と再帰した。`\"` は正しくエスケープできていたのに `$` だけ落としていた、という 1 文字の取りこぼしで起きる。
- 対処 / 再発したら: **`harness check` が返ってこない / プロセスが増え続けるときは、まず `checks.sh` の各行で `$` がエスケープされているかを見る**（`grep -n '[^\]$' .harness/checks.sh`）。暴走を止めるには `ps -W | awk '$3==<PGID>'` で群を特定して `kill -9 -<PGID>`。
- **予防（これが本質）**: 数行を超える検査、特に**使い捨てプロジェクトを作る・`harness` 自身を呼ぶ**検査は、inline で書かず `tests/<name>.sh` に逃がして `check "名前" "bash tests/<name>.sh"` で登録する。エスケープの問題が構造的に消え、`trap` で後片付けも書ける。既存の `doctor scenarios` / `update scenarios` / `seed checks are green` がその形。

## 2026-09-20 macOS の既定 bash 3.2 + UTF-8 では `"$var日本語"` が unbound variable になる [harness候補]
- 症状: macOS で `harness doctor` が途中の行で `doctor.sh: line 421: eff_source?: unbound variable` と言って異常終了する。その変数は数行上で普通に代入されている。FAIL 行は出るのに総括行まで届かない。
- 原因: bash 3.2 はマルチバイト文字を変数名の境界として扱わず、`"$eff_source。"` の「。」の先頭バイトを変数名に食い込ませる。`set -u` があるので未定義として落ちる。Apple は GPLv3 を避けて bash を 3.2.57 のまま置いているので、**この環境は今後も無くならない**。
- 対処 / 再発したら: 変数展開を `${var}` と波括弧で括る。`bash tests/lint-bash-compat.sh nonascii-var` が `bin/harness`・`harness/scripts/*.sh`・`tests/*.sh` を機械的に締め出しているので、**まずこの検査を回す**。対象外（`harness/adapters/` 等）に書く時は自分で気をつける。日本語でメッセージを書くプロジェクトは必ず踏む。

## 2026-09-20 PATH からディレクトリを丸ごと外すテストは macOS 15+ で誤検知する [harness候補]
- 症状: 「node / jq が無くても全項目が実行できる」テスト（`tests/doctor.sh` の C3）が macOS でだけ落ちる。`jq` を消したいだけなのに、テストが見ている別の項目まで壊れる。
- 原因: macOS 15 以降は `jq` が Apple 提供で `/usr/bin/jq` に居る。`git`・`sed`・`grep` と**同じディレクトリ**なので、`jq` のあるディレクトリを PATH から外すとそれらも巻き添えで消える。Linux / Windows では `jq` が `/usr/local/bin` などに単独で居るため表に出ない。
- 対処 / 再発したら: ディレクトリ単位で PATH を削らず、**実行ファイル単位でスタブ化する**（空のディレクトリを PATH 先頭に置き、消したいコマンド名だけ `exit 127` のスクリプトで覆う）。「任意依存が無い環境」を作るテストが特定の OS でだけ落ちたら、まずそのコマンドが標準ディレクトリに同居していないか `command -v` で見る。

## 2026-09-20 フックが走っていない気がしたら git index の mode を見る [harness候補]
- 症状: `core.hooksPath` は設定済みで `.githooks/pre-commit` も作業ツリーに存在するのに、コミット時に検査が動かない。`doctor` は `OK git hooks` と報告する。
- 原因: git が index に記録するのは**実行ビットの有無だけ**。index 上の mode が 100644 だと clone したツリーに実行ビットが付かず、git はフックを `hint:` 1 行だけ出して無視する（`hint: the '.githooks/pre-commit' hook was ignored because it's not set as executable`）。`harness init` の `chmod +x` は init したツリーにしか効かない。Windows の Git は `core.filemode=false` が既定なので、この差が開発機では表に出ない。
- 対処 / 再発したら: **まず `git ls-files -s .githooks/pre-commit` を見る**。100644 なら `chmod +x` に加えて `git update-index --chmod=+x` で index を 100755 にする。作業ツリーの `-x` を見る検査は `core.filemode != false` のときだけ有効にしないと Windows で偽警告になる。検査は `tests/githooks.sh`。フックが「走っているか」を確かめるには、検査をわざと壊して commit し、**拒否されて HEAD が動かない**ことまで見る（存在確認では門番になっていない）。

## 2026-09-20 `$( )` の中で呼ぶシェル関数はグローバル変数を書けない [harness候補]
- 症状: 集計用のカウンタを関数の中で増やしているのに、呼び出し元では常に初期値のまま。
- 原因: コマンド置換 `$( )` は**サブシェル**なので、その中で走る関数の代入は親プロセスに戻らない。出力を受け取る形で関数を呼ぶと、副作用だけが静かに消える。
- 対処 / 再発したら: 集計値が「なぜか初期値のまま」なら、その関数を `$( )` の中で呼んでいないか見る。集計は一時ファイルへの追記と `wc -l` に逃がすか、関数の結果を標準出力で返して呼び出し元で加算する。

## 2026-09-21 実 `$PATH` 全体を対象にしたスタブ化テストはタイムアウトする [harness候補]
- 症状: 「あるコマンドだけ無い環境」を作るテストで、`$PATH` 上の実行ファイルを丸ごとスタブディレクトリへ複製する経路を通すと、テストが `exit 137`（強制終了）で落ちる。
- 原因: 実 `$PATH` には**数千のファイルと GB 級のバイナリ**がある。`ln -s` なら一瞬だが、symlink が作れずコピーにフォールバックすると実体を複製しにいく。さらに `/usr/bin/sudo` のような setuid・所有者以外読み取り不可のファイルでは `cp` が Permission denied になる。
- 対処 / 再発したら: スタブ化のロジックを関数（`build_exe_stub(<src>,<dest>)` 等）に切り出し、**テストは小さな使い捨てディレクトリに対して直接その関数を呼ぶ**。実 `$PATH` を丸ごと壊す形のテストは書かない。個別ファイルの複製失敗で全体を落とすのも過検知になる（`sudo` のような無関係なファイルで落ちる）ので、**1 件も作れなかったときだけ失敗**させる。

## 2026-09-25: TSV の空フィールドが `IFS=$'\t' read` で畳まれる

**症状**: bash で TSV を組み立てて `IFS=$'\t' read -r a b c` で読み戻すと、**値が 1 つずれる**。`started_at` と `done_at` が入れ替わるという形で表に出た。

**原因**: bash は **IFS に空白類（タブを含む）を指定した場合、連続する区切りを 1 つにまとめる**。空フィールドが 2 つ並ぶと、そこが 1 つの区切りとして扱われ、後続のフィールドが手前にずれる。

**再発したらまず**: `IFS` にタブや空白を使って `read` している箇所を疑う。**値なしを空文字で表さず、`-` のような非空のプレースホルダに置き換える**（`bin/harness` の `timings_extract` / `timings_upsert_tsv` がこの規約で書かれている）。区切りを空白類以外（`|` など）にする手もあるが、値に含まれうる文字を避ける必要がある。

## 2026-09-27: 「検査が想定したケースの外は見えない」を 3 回踏んだ

**症状**: 検査は緑なのに、実運用で壊れる。`task-timing` の題材だけで 3 回起きた。

| | 見逃したもの | いつ気づいたか |
|---|---|---|
| 1 | `tests/eta.sh` のフィクスチャが**すべて 1 エントリ 1 行形式**で、統括が `python -c "json.dump(..., indent=2)"` で書き換えて生まれる展開形式を試していなかった | 統括が実運用で踏んで発覚 |
| 2 | 配布テンプレートの**1 行空配列** `"timings": []` に最初の `task start` を叩くケース。読み取り側は直したが**書き込み側に同じ穴が残った** | 最終レビューで発覚（新規プロジェクトが必ず踏む状態だった） |
| 3 | `phase` の 2 値、B6 の異常系 4 分岐、`strip_strings` の防御に**「見逃し方向」のテストが無い**。判定を丸ごと無効化しても 42/42 が pass した | 最終レビューで発覚 |

**再発したらまず**:

- **「片方だけ直していないか」を確認する。** 読み取りと書き込み、抽出と挿入のように**対になる処理**は、片方を直したらもう一方も同じケースを通るか確かめる（実例: `timings_extract` は T02 で直したのに `timings_splice` は T04 まで壊れていた）。
- **無効化して pass するテストは無いか試す。** 「反転」だけでなく**「丸ごと無効化」**を試す。両者は非対称で、`done_before_start` は反転なら落ちるが無効化だと無傷だった。
- **件数だけを見るアサーションを疑う。** 「2 件あること」は**値のすり替えを見逃す**。T05 で実際に、`status` の値が別タスクの `id` にすり替わる無言のデータ破損が件数一致ですり抜けた（`ETA25b`）。壊れ方によっては**具体的な値まで検証する**。
- **フィクスチャが実運用の形を写しているか確認する。** テストが自分で作った理想的な入力しか試していないと、実際に流れてくる形（他のツールが書き換えた後の形）を通らない。

## 2026-09-28: 実装役が走っている間の `git add -A` が編集中のファイルを巻き込む

**症状**: 統括が docs だけをコミットしたつもりが、**実装役が編集中だった実装ファイルが同じコミットに入った**。コミットメッセージは docs の話しかしていないので、**履歴が内容と食い違う**。

**実例（2026-09-28）**: `a3c6aed`「記録する区間の取り方を task-timing の spec に書き戻す」に、T04 の実装役が編集中だった `harness/scripts/gc.sh`（19 行）と `tests/gc.sh`（119 行）が丸ごと入った。**実装役は自分のコミットを作ろうとして、既にコミット済みであることに気づいた。**

**なぜ危ないか**: 今回はたまたま実装役が Green の状態だったので内容は無事だった。**Red の途中だったら壊れたコードがコミットされる。**pre-commit の `check --fast` は走るが、Red の実装 + まだ書いていないテスト、という状態を必ず捕まえるとは限らない。

**再発したらまず**:

- **実装役が走っている間、統括は `git add -A` を使わない。** 触ったファイルを**明示指定**する（`git add docs/spec/x.md docs/learnings.md`）。これは別リポジトリの別セッションだけでなく、**自分のセッション内でも同じ**
- コミット前に `git status --porcelain` を見て、**自分が触っていないファイルが出ていないか**確認する
- 同じ日に実プロジェクトでも**別セッションの未コミット変更と混ざりかけた**（manifest の ownership で切り分けて回避）。**並行作業では「誰がどのファイルを触っているか」を常に意識する**
- そもそも**実装役が走っている間はコミットしない**のが最も安全。待てるなら待つ

## 2026-09-29: サブエージェント定義の `model: inherit` がユーザーのサブエージェント既定を素通りする [harness候補]

**症状**: 統括を Fable 5.1、`~/.claude/settings.json` の `env.CLAUDE_CODE_SUBAGENT_MODEL` を opus にしているのに、`implementer` / `reviewer` が Fable 5.1 で走る。汎用のサブエージェント（`general-purpose`）は opus で走るので、設定が効いていないようには見えない。

**原因**: Claude Code のモデル解決順は「起動時の `model` 指定 > 定義ファイル（`.claude/agents/*.md`）の frontmatter `model` > `CLAUDE_CODE_SUBAGENT_MODEL` > メイン会話のモデル」。ハーネスが生成する定義ファイルが `model: inherit` を書いていたため、frontmatter が env より優先され、`inherit`（= メインと同じ）になっていた。[決定 0011](decisions/0011-generated-agents-do-not-pin-model.md) で `model` 行を書かなくした（0.10.1）。

**再発したらまず**:

- **どのモデルで走っているかは 10 秒で確定できる。** 空のエージェントを起動し「ファイルも読まずコマンドも打たず、自分の system prompt にあるモデル名を 1 行で報告」させる。推測で議論しない
- **起動時の `model` 指定は必ず勝つ**（実機確認）。統括が `stages.json` の `model` を起動時に渡していれば、定義ファイルの既定が何であれ効く。効いていないなら渡し忘れ
- **`.claude/agents/` を変えたら、同じセッションでは確認できない前提で動く。** 公式 docs は「数秒で再読み込みされる」と言うが、2026-09-29 の実機では再生成後に起動した implementer が旧定義のモデルのまま、新規に置いた定義ファイルは `Agent type not found` だった。**新しいセッションで確認する**
- `harness update` は生成物を正本に戻すので、`.claude/agents/<role>.md` を手で直しても次の `update` で消える。直すなら生成器（`bin/harness` の `render_agent`）か生成元（`docs/roles/`）

## 2026-10-16: source の履歴を作り直すと、URL の source のキャッシュが古い版を黙って配る

**症状**: source のリポジトリを 1 コミットに作り直して push した後、URL を source にしたプロジェクトで `harness update` すると、作り直す前の版が入る。エラーは出ない。

**原因**: URL の source は `~/.cache/agent-harness/<ハッシュ>/` に clone して使い回す。更新の取り込みが `git pull --ff-only` で、失敗を `|| true` で握りつぶしていた。作り直した履歴とはつながらないので pull は必ず失敗し、キャッシュの古いコミットが残る。0.11.2 で origin に強制的に合わせる形に直した（`tests/source-cache.sh`）。

**再発したらまず見る**: `git -C ~/.cache/agent-harness/<ハッシュ> log --oneline -1` が source の最新と一致しているか。違えばキャッシュを消す（`rm -rf ~/.cache/agent-harness`）。**source の履歴を書き換えたら、各 PC のキャッシュも消す**（0.11.2 より前の CLI はキャッシュを直さない）。

## 2026-10-16: `permissions.ask` が auto モードで確認を出さなかった（docs と食い違う）

**症状**: `.claude/settings.json` に `"permissions": {"ask": ["Bash(git push *)"]}` を入れ、`/permissions` にも表示されているのに、auto モードの統括が `git push --dry-run` を実行しても確認が出なかった。同じセッションで `deny`（`gh repo delete`、`git branch -D`）は効いた。

**原因**: 不明。公式 docs（permissions / permission-modes。2026-10-16 確認）は「auto モードでも ask は確認を出す」「設定の変更は実行中のセッションに反映される」と書いている。

**再発したらまず見る**: 関門には `ask` を使わず、`deny` か PreToolUse hook の deny で作る（決定 0014）。`ask` を使うなら、入れた直後に `--dry-run` のような無害な形で、実際に確認が出るかを試してから頼る。**docs の記述だけで「効く」と書かない**。

## 2026-10-16: commit と push を 1 つのコマンドで続けると、commit 時のレビューが間に合わない

**症状**: security-guidance プラグインのコミットのレビュー（1 分前後）の結果が、push の後に届いた。指摘が無いときは何も通知されないので、「待っても来ない通知」を待つことにもなった。

**再発したらまず見る**: プラグインのレビューの結果は `.git/sg-reviewed-shas`（sha・時刻・版・指摘の数）とログ `~/.claude/security/log.txt` の `Commit review:` の行にある。1.2.0 からは commit ごとのレビューをやめ（`ENABLE_COMMIT_REVIEW=0`）、push の前に 1 回だけレビューして印を付ける（push-gate。決定 0014）。

## 2026-10-16: push の語を含む文字列を書いただけのコマンドが、push の関門に止められる

**症状**: python のヒアドキュメントで push-gate.sh を書き換えようとしたら、中に書いた `git push` の文字を関門が push と見て止めた。

**再発したらまず見る**: 1.2.0 の push-gate はヒアドキュメントの中身を外してから見る。それでも止まるなら、文章を Write で一時ファイルに書いてから実行する。止めすぎの側に倒しているのは意図どおり（決定 0014）。

## 2026-12-24: `.git/index` を cp で写すと、同じサイズの変更を git が見逃す [harness候補]

**症状**: 作業ツリーの中身のハッシュを取るために `.git/index` を `cp` で写し、`GIT_INDEX_FILE` に渡して `git add -A` と `git write-tree` をしたら、直前に変えたファイルが古い中身のまま記録された（2.17.0 の stop-gate）。

**原因**: git は、ファイルの更新時刻が index の更新時刻以降なら、サイズが同じでも中身を読み直す。`cp` で写すと index の更新時刻が新しくなり、この読み直しが省かれる。

**再発したらまず見る**: index の写しは `cp -p` で作る。再現テストは `tests/stop-gate.sh` の S23。

## 2026-12-27: 会話を始めるたびに、最初の応答まで約 30 秒かかる [harness候補]

**症状**: アプリが 1 回の指示ごとに Claude Code を起動し直す形で、指示を送ってから AI が読み始めるまで、毎回 28〜30 秒空いた。

**原因**: 利用者全体の設定にある MCP サーバーの 1 つが、接続には成功するのにツールの一覧を返さず、30 秒で時間切れになっていた（Claude Code 2.1.358）。接続の失敗ではないので、すぐには終わらない。

**再発したらまず見る**: `~/Library/Caches/claude-cli-nodejs/<プロジェクト>/mcp-logs-*/` で `Failed to fetch tools: Request timed out` を探す。該当するサーバーを、使わないプロジェクトで `/mcp` から無効にする。

## 2026-12-27: スキルの手順を直しても、その会話が開いていなければ効かない [harness候補]

**症状**: 統括の会話が手順に反して自分でマージを続けた。手順を直そうとしたが、会話の記録を調べると `task-orchestrate` のスキルを一度も開いていなかった。

**原因**: スキルの本文は、呼ばれたときにしか読まれない。アプリから渡された道具だけで用が足りると、呼ばれない。

**再発したらまず見る**: 手順を直す前に、会話の記録（`~/.claude/projects/<プロジェクト>/<ID>.jsonl`。設定フォルダを変えていればそちら）の `tool_use` に、そのスキルのパスがあるかを grep する。無ければ、毎回読まれる場所（道具の説明文、`AGENTS.md`）に要点を書く。

## 2026-12-28: アプリの記録だけを数えて、順番待ちの仕組みは要らないと判断した [harness候補]

**症状**: 「既定ブランチが進んだことによる検査のやり直しは 45 回中 1〜2 回」を根拠に、順番待ちのロックを見送った。同じ日に、アプリの外の会話からの取り込みが、同じ理由で 5 回続けて入れられなかった。

**原因**: 数えた記録は、アプリが自分で行った取り込みだけだった。アプリは 1 件ずつ取り込むので、競合が起きない側だけを見ていた。

**再発したらまず見る**: 回数を根拠に「要らない」と決める前に、その記録を誰が書いているかを確かめ、書かない経路（手での操作、ほかの会話、CI）を挙げる。数えられない経路があれば、結論と一緒にそう書く（決定 0038 の追補）。
