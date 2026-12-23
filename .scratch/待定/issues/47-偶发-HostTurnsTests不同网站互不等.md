# 47 — 偶发：HostTurnsTests「不同网站互不等」机器忙时没过

Status: done（v0.4.206：查出来是测试里 a.com 只隔最短的 1 秒，机器忙时第二个过了 1 秒多才排上，已经不用隔、马上下完，取消落空；在那一步插 1.1 秒照样复现。这条测试改成隔、歇都是一小时）

- 哪条检查：`app/Tests/AgentTests/HostTurnsTests.swift` 的「不同网站互不等：一个网站正隔着、歇着，另一个照样马上下」（`otherHosts`）。
- 哪次：2026-11-27 做待定第 33 张时在本机跑整套 `swift test`，两回都是这台 Mac 别的窗口在跑重活、负载 20 多的时候；单独跑这一组照样过。不是 CI 上撞到的。
- 现象：最后那句 `#expect(throws: CancellationError.self) { try await waiting.value }` 说「该报错却没报错」：取消以后排着的那一下没有停，照样下完了。
- 猜测（没查）：`waiting` 那个 Task 还没排进去就被取消、或者排进去时 a.com 那一回已经不用隔了，跟这条测试自己等的先后有关，和下载的正经逻辑未必有关。
- 关键词：`HostTurns`、`BackfillPace`、`otherHosts`。
