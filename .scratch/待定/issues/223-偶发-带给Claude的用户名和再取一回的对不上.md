# 223 — 偶发：带给 Claude Code 的用户名，和随后再取一回的对不上

Status: 已完成（2026-12-23，v0.4.695）
来源：2026-12-23 检查搬到 GitHub 的机器时偶发一回

## 现象
`LocalAskTests.asks()` 第一回没过，单独再跑过了（GitHub 运行 51419228870，「后台 4/7」）。没过的是这一句：带给 Claude Code 的 `USER`
要等于 `NSUserName()`。同一个进程里前后取两回，取出两个值。出在刚开跑 0.1 秒、十条测试同时起来的时候。

## 目前知道的
- 应用里没查出毛病。照 Foundation 的源码，向系统问用户名那一下没问到，会退回环境变量、再退回空字；猜是 GitHub 的 Linux 机器上偶尔问不到，没证实。
- 用户用的是 Mac，没见过。真在 Mac 上出，表现是「Claude Code 未登录」（少了用户名它就这么说）。

## 往哪查
- 测试已改成两个值分开比、都印出来。再碰到时先看是哪一个空了。
- 要是「带过去的」空了：`app/Sources/Agent/LocalTools/` 里取用户名改成开机取一回存着用。

## 查到的
- 是 Foundation 的 Linux 版的毛病：几条线程同时取用户名，偶尔取出别人的名字，或者系统用户表里的半截字（取出过 `tcp`、`mail`、`root:x`）。
  和「没问到、退回空字」那个猜测不是一回事。
- 单独量过（GitHub 运行 51426174160，16 条线程一起取，每种机器 12.8 万次）：两种 Linux 机器各错 116 次、24 次；Mac 一次没错。
- 用户的 Mac 不受影响：除了上面这一量，Mac 的手册也写明这一类取法按线程各存一份。

## 改法（v0.4.695）
- `app/Sources/Agent/OnLinux.swift` 里换一种取法，每回用自己的一块地方，同样取 12.8 万次一次没错。只在 Linux 上编进去，Mac 上照旧用系统的。
- 检查：`UserNameTests`，16 条线程一起取 3.2 万次，取到的都得是自己。

## 关键词
NSUserName、getpwuid_r、OnLinux、UserNameTests、LocalAskTests
