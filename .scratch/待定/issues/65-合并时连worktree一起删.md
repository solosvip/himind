# 65 — 合并 PR 时，占着那条分支的 worktree 会被 gh 一起删掉

Status: resolved（v0.4.244）
来源：2026-11-30 合 #236 时碰到

- 现象：`python3 工具/合并打标签.py 236` 跑完，`himind-wt-queue` 整个文件夹没了，后面的命令落进了主目录（切了分支、rebase）。这回没丢东西（合并前都提交了），但要是还有没提交的，或者有只在那个文件夹里的忽略文件（编译缓存、结果），就跟着没了。
- 原因：gh 2.103 的 `pr merge --delete-branch` 删本地分支时，分支被哪个 worktree 占着就先 `git worktree remove` 它（程序里有「Removed worktree」这一句）。
- 改法（AI 建议）：远端分支本来就由仓库设置合并后自动删，`合并打标签.py` 去掉 `--delete-branch`，合并确认成功以后自己删本地分支；分支被 worktree 占着就只说一句、不删。补一条小测试。改之前，合并前先在 worktree 里 `git switch --detach`。
- 关键词：`合并打标签.py`、`--delete-branch`、worktree。
