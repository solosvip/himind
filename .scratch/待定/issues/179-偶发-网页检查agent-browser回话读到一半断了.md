# 179 — 偶发：网页检查 agent-browser「回话读到一半断了」（EOF while parsing），单独再跑一回过了

Status: 待分诊
来源：2026-12-18 PR #609 的 CI（run 50251015816），网页「partsPage、partsFloat、partsFeedback」那一串（第 3 个浏览器）第一回没过，单独从头再跑一回过了。和改动无关：#609 没碰设计规范页和按钮。

## 现象
- 过了四步（设计规范页打开、主要 / 次要 / 危险按钮的悬停按下），下一句 ab 回
  `✗ Invalid response: EOF while parsing a value at line 1 column 0 (the command reached the daemon but no response came back; …)`。
- 没过时的页面是 blank：浏览器那一页已经没了，像是那个浏览器（或它的 daemon）在那一刻挂了。
- 和第 83 张（插件连真后台跨标签页那步 os error 35）同一类：agent-browser 的 daemon 没回话；那张观察期满结掉了。

## 要做的
- 看 agent-browser 有没有自己的日志能留下（daemon 为什么断）；再碰到时把同一时刻虚拟机的 CPU、内存一起看。
- 观察一阵：一直不碰到照别的偶发单子那样观察期满结掉。
- 2026-12-25 PR #114 的「网页规模」又碰到一回，只重跑那一份过了。
- 2026-12-29 PR #152（只改后台）的「网页规模」又一回，run 52392622570，开跑 17 秒就断了。
