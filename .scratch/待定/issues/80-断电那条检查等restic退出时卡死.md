# 80 — 「断电、强行杀掉」那条检查，等它自己开的 restic 退出时卡死

Status: resolved（v0.4.274：等它退出改成每 10 毫秒看一眼还在不在跑）
来源：2026-12-02 本机跑整理备份相关检查时碰到（第 07 张，分支 feat/tidy-whole），和第 07 张的改动无关

## 现象
- 后台检查 TidyEraseTroubleTests 的 crashed（「断电、强行杀掉：锁着的先放掉……」）跑了 40 多分钟不动，CPU 0%。
- 取调用栈：停在检查自己写的 `killed.waitUntilExit()`（拷锁那一段，等它开的 `restic prune` 退出）。那时 restic 早就退出了，系统里一个 restic 进程都没有。
- 本机同时跑 6 条检查（`SWT_EXPERIMENTAL_MAXIMUM_PARALLELIZATION_WIDTH=6`）。#269 在 CI 里跑过没碰到。

## 原因（看调用栈得出，没在 CI 里复现）
`Process.waitUntilExit()` 在自己这条线程的 run loop 上等「进程退出了」的消息。在 Swift 的 async 函数里调用时，跑在共用的线程上，退出的消息不一定叫得醒它，就一直等下去（Foundation 的老问题）。这条检查前面一句 `while held.isEmpty, killed.isRunning` 已经在轮询，拷到锁以后才调 waitUntilExit。

## 怎么改的
`killed.waitUntilExit()` 换成 `while killed.isRunning { try await Task.sleep(for: .milliseconds(10)) }`。
搜过别处的 `waitUntilExit()`：都是开起来紧接着就等、中间没有 await（同一条线程），不会碰到这个问题，没改（检查里几处、外框叫系统重开后台那处）。

## 关键词
TidyEraseTroubleTests、crashed、waitUntilExit、restic prune、拷锁
