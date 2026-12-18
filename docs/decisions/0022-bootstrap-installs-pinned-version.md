# 0022: bootstrap は、main worktree から写せなければ worktree の固定バージョンを install する

- 日付: 2026-12-18
- 状態: 採用（2.9.0）
- 関係: 決定 0019（bootstrap）の改訂、0013（lockfile 方式）、0021（autoupdate は linked worktree で上げない）

## 背景

worktree 管理ツール（Orca）で作った linked worktree に、配布物が入らないまま session が始まっていた（2026-12-18 に、この PC の Orca の worktree を調べて確認）。agent は SessionStart hook の案内にあった `curl ... | bash` を選び、auto mode の確認に止められていた。

調べると、0019 の前提が成り立っていなかった。

- 0019 の bootstrap は「main worktree に入っているバージョン = これから作る worktree の固定バージョン」を前提にし、違えば何も写さない。
- Orca は、main worktree が今いるブランチではなく `origin/main`・`develop`・特定の commit から worktree を切る。main worktree は作業ブランチ（例: 832 commit 先の `feature/v020`）にいて、そこでハーネスを update している。そのため、バージョンが違うのがふつうだった。
- 分岐元が 2.5.0 より前だと、commit された `.claude/settings.json` に bootstrap を呼ぶ hook 自体が無い。これはハーネス側では直せない。

## 採用案

**worktree に入れるのは、その worktree の manifest に固定されたバージョン（分岐元の commit のもの）。main worktree から写せないときは、main worktree の CLI でそのバージョンを install する。**

- main worktree のバージョンが固定と同じで、手直しも無ければ、これまでどおり写す（速く、ネットワークに出ない）。
- 違うとき・main 側に手直しがあるときは、`harness install` を子プロセスで回す。install は固定 commit の CLI を source から取り出して動かすので、main の CLI のバージョンに左右されない。
- install は、source（URL）のキャッシュに固定 commit がもうあれば fetch しない。固定 commit は動かないので取り直す意味が無い。同じ PC で一度でも入れたバージョンなら、ネットワークに出ずに終わる。
- install にも失敗したら、main の CLI での `install` だけを案内する（curl は勧めない）。
- fetch が要る場合に備え、bootstrap を呼ぶ SessionStart hook の `timeout` を 10 秒から 60 秒にした。

## 落選案と落選理由

- **main worktree のバージョンを、固定と違っても写す**: main worktree がどのブランチにいるかで worktree の中身が変わる。分岐元の `checks.sh` や docs は分岐元のバージョンを前提にしているので、検査の呼び方やスキルの手順が commit とずれうる。
- **source の最新を入れ、manifest も更新する（autoupdate を worktree でも回す）**: worktree ごとに manifest の commit が増え、merge のときに manifest がぶつかる。0021 が linked worktree で上げないのと同じ理由。利用者も「ぶつかることを考えると、分岐元と同じがいい」と判断した（2026-12-18）。
- **source の最新を入れ、manifest は変えない**: 固定と入っているものが食い違ったままになり、doctor が言い続ける。
- **PC 単位で配布物のバージョンごとのキャッシュを別に持つ**: source のキャッシュ（git の clone）に固定 commit があれば、`git archive` で取り出せる。別の置き場を足す理由が無い。

## 影響・やり直す条件

- 直らない経路は残る: 分岐元に bootstrap の hook が無い（2.5.0 より前）、分岐元にハーネスが入っていない、Codex（0019 と同じ）。分岐元のブランチにハーネスの update を merge するしかない。
- install は worktree の commit された `.claude/settings.json` を、固定バージョンの断片でマージし直す。分岐元の commit が手で直した settings を持っていれば、差分が出うる（install を手で回したときと同じ）。
- **やり直す条件**: hook の無い古い分岐元での事故が続くなら、0019 の (a)（入口の数行をコミットする）を検討する。
