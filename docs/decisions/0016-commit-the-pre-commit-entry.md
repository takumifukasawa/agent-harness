# 0016: `.githooks/pre-commit` だけはコミットする（数行の入口に絞る）

- 日付: 2026-12-01
- 状態: 採用（2.0.0。決定 0013 の「配布物はコミットしない」を、このファイル 1 つだけ改める）

## 背景

`core.hooksPath` は `.githooks`（相対パス）で、設定は作業ツリー間で共有される。git は相対の `core.hooksPath` を**その作業ツリーの**ルートから解決する。決定 0013（1.0.0、lockfile 方式）から `.githooks/pre-commit` は gitignore する配布物だったので、`git worktree add` で作った作業ツリーにはフックが無く、**そこでのコミットは検査なしで黙って通っていた**（実験で確認。`task-orchestrate` が実装役を worktree で並列に回すときにまさに起きる）。

PR #5 の最初の版は、pre-commit と post-checkout を seed にしてコミットし、pre-commit の中で「検査ランナーが無い」「manifest の `source_commit` と `.harness/installed` が違う」ならコミットを止め、post-checkout で新しい作業ツリーに自動で install する、という形だった。レビュー（Claude と Fable の 2 体）で次が分かった。

- seed は `update` が書き換えない。フックに入れた判定は配った後で直せない。実際に、git でない source（`git archive` で展開したもの）から導入すると `source_commit` が空で `installed` も無く、**全コミットが止まり、案内どおり install しても直らない**バグがあった。
- 版の食い違いで止めると、作業ツリーを作ったときだけでなく、他の人の `update` を pull した後や、古い版のブランチへ切り替えた後にも main の作業ツリーで止まる。元の問題（作業ツリーで検査が飛ぶ）より影響が広い。
- post-checkout の自動 install は source がローカルの絶対パスのときしか動かない。

## 採用案

**コミットするのは `.githooks/pre-commit` の数行の入口だけ。** 中身は「`.harness/scripts/check.sh` があれば `--fast` で渡す。無ければ、コピペで回せる install のコマンド（main の作業ツリーの CLI を使う）を出してコミットを止める」だけ。版は比べない。

- ownership は `seed`。1.x からの `update` は、手を入れていない pre-commit（manifest の hash と一致）を入口に差し替え、`.gitignore` の管理ブロックから外す。手を入れたものは残して、そう言う。
- 入口は `update` で更新されない前提なので、判定を足したくなったら `check.sh`（managed）に書く。
- `doctor` の B6 は、manifest で seed なのにコミットされていなければ WARN（作業ツリーで検査が飛ぶ、と言う）。

版の食い違いでコミットを止めるか、post-checkout で自動 install するかは、この決定の範囲外（別に決める）。版の食い違いは今までどおり `doctor` / `status` / SessionStart が案内する。

## 落選案と落選理由

- **PR #5 の最初の版（判定ごとコミット + post-checkout の自動 install）**: 上の「背景」のとおり。seed に判定を入れると直せない。
- **`install` で `core.hooksPath` を main の作業ツリーの `.githooks` の絶対パスにする（何もコミットしない）**: 作業ツリーでもフックは発火し、決定 0013 にも触れない。しかしリポジトリを移動・改名すると main の作業ツリーでもフックが**黙って**発火しなくなる（実験で確認）。コンテナと手元でマウント先が違う場合や WSL と Git Bash の併用でも同じことが起きうる。塞ぎたい「黙って飛ぶ」を別の形で持ち込む。プロジェクトがコミットしている他のフック（commit-msg など）も、作業ツリーのブランチの版ではなく main の作業ツリーの版で走るようになる。
- **何もしない（`task-orchestrate` の手順に「最初に install」と書くだけ）**: 1.x の状態。手順を飛ばすと黙って通る。機械で止まらない。

## 影響

- 導入先は `update` の後に `.githooks/pre-commit` を実行ビット付きでコミットする（2.0.0 の「プロジェクト側で必要な作業」）。忘れていれば `doctor` が WARN で言う。
- **2.0.0 より前のコミットを checkout した作業ツリーにはフックが無く、相変わらず検査が飛ぶ。** 追跡方式では避けられない。README と `task-orchestrate` に書いた（古い分岐点から作業ツリーを作るなら、先に main を取り込む）。
- 1.x の導入先が 2.0.0 の manifest を pull すると、gitignore していた古い pre-commit は git に黙って上書きされる（ignore されたファイルは checkout で上書きされる）。中身は入口になるので害は無い。

## やり直す条件

- 入口そのものを直す必要が出た（seed なので全導入先に手作業が要る）。そのときは入口を「main の作業ツリーの managed スクリプトに委ねるだけ」にさらに薄くすることを考える。
- 作業ツリーを作るツール側（Claude Code など）が、作成後に install を回す仕組みを持った。

## 追補（2026-12-01、2.2.0）: 版の食い違いは check が言う（止めない・自動で install しない）

- **きっかけ**（issue #8）: 長く使う worktree のブランチが 2.1.0 へ進んだのに、配布物は 2.0.0 のままだった。`AGENTS.md` の新しいルール（`check --since auto`）に従ったエージェントは古い `check.sh` に止められ、古いルールに従ったものは全部の検査を回した。版の食い違いは `doctor` と SessionStart が言うが、セッションの途中でブランチが進むと、エージェントの目に入るのは `check` の出力だけだった。
- **採用**: `check.sh` が `.harness/installed` と manifest の `source_commit` を比べ（`doctor` と同じ比較）、違えば冒頭と要約の最後に 1 行ずつ直し方を出す。`--since` の ref が解決できないエラーにも添える。exit コードは変えない。2026-12-01 にユーザーが合意。
- **落選**: (1) 食い違いで `check` を落とす・止める（この決定の「背景」と同じ。pull の後や古いブランチへの切り替えの後にも止まり、影響が広い。`check --fast` は pre-commit なので、コミットも止まる）。(2) `check` の中で自動で install して実行し直す（`--fast` は pre-commit から呼ばれるので、コミットのたびに配布物や `.claude/` の設定を書き換えうる。install は source に届く必要がある。同じリポジトリの worktree が並行して走ると競合しうる。post-checkout の自動 install を落とした理由と同じ）。(3) 「古いコピーが知らない引数なら exit 2」（判定するのが古いコピー自身なので、これから足す処理は今あるコピーに入らない）。
- **影響**: 表示は 2.2.0 以降のコピーにしか入らない。それより古いコピーの worktree は、各 worktree で一度 install する（CHANGELOG 2.2.0）。

## 追補（2026-12-23、2.15.0）: pre-push も同じ形で配る

- **採用**: コミットする入口に `.githooks/pre-push` を加える（[決定 0028](0028-public-push-gate-in-git-pre-push.md)）。数行の入口だけを seed にし、判定は managed の `pre-push.sh` に書く。理由はこの決定と同じ。
