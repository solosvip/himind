# CI 虚拟机里「ssh 连本机没开的端口」偶发说成对方断开，不是端口没开

Status: done（v0.4.161：查清修好。restic 偶尔转不出 ssh 说的那句，himind 自己敲一下端口再说原因）
来源：2026-11-25，PR #152（本地模型下载抽成公用的，没动备份）的 CI，运行 45648475528（GitHub Actions 故障恢复后重跑的那一回）；本机跑整套应用检查这一条是过的
什么时候做：一批活做完以后，和别的偶发不过的一起查

## 现象
- `BackupRemoteTests`「服务器连不上：用真的 ssh 连本机一个没开的端口，说是端口的事」：期望说「这台服务器的端口 9 上没有开 SSH：看看端口」，实际回的是 restic 的「unable to start the sftp session … server unexpectedly closed connection: unexpected EOF」。
- 像是 CI 虚拟机里 9 号端口上有东西接了连接又马上断开（或者 ssh 走了虚拟机里的什么转发），不是「连不上」。
- 不影响用户用：用户填错端口时多半是连不上；只会让检查偶尔红。

## 查的时候
- 在虚拟机里看 9 号端口有没有在听（`lsof -iTCP:9`）、ssh 配置有没有代理或转发。
- 检查里换一个随机挑的、确实没人听的端口，比写死 9 号稳。

## 查的结果（2026-11-26，v0.4.161）
- 原话（CI 日志）：restic 只写了一行 exit_error「unable to start the sftp session … server unexpectedly closed connection: unexpected EOF」，前面没有 ssh 那句「subprocess /usr/bin/ssh: … Connection refused」。
- 虚拟机里 9 号端口没有东西在听，连五回 ssh 都说 Connection refused。可见不是端口的事：是 ssh 说的那句丢了。
- restic 0.19 读 ssh 的输出和等 ssh 退出，是两个各跑各的小任务，后者一关管道，前者没读到的就丢了。核少、忙的机器上偶尔撞上。本机并排连跑 400 回没复现。
- 这不只是检查的事：用户填错端口时，偶尔看到的是 restic 的一整段 JSON 原文，不是「端口上没有开 SSH」。
- 修：
  - 测试连接时，restic 说 sftp 没开成、却没有 ssh 那句，himind 自己连一下 host:port（PortProbe）：被拒说是端口的事，连不上说连不上这台服务器，连得上照 restic 说的。
  - 兜底的那句不再给一整段 JSON，只给里面那句话。
  - 加了一条检查：用假 restic 照 CI 那样只说 sftp 没开成。
- 关键词：`PortProbe`、`BackupRemote.knock`、`Restic.exitMessage`。
