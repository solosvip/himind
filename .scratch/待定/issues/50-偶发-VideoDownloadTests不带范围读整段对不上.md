# 50 — 偶发：VideoDownloadTests「窗口按段读存好的视频」不带范围读回来的和原文件对不上

Status: done（v0.4.208：猜对了一半——是系统共用网络会话的缓存。后台回的视频带「存一年」，测试时钟停住、地址里的版本号各条一样，端口偶尔撞上同一个，就读到别的测试那一份；带范围的不进缓存。测试一律换成不带缓存的 TestHTTP.session，提交前检查第八条拦住 app/Tests/ 里再用 URLSession.shared）

- 哪条检查：`app/Tests/AgentTests/VideoDownloadTests.swift` 的「窗口按段读存好的视频：只回要的那一段（206）……」，最后一句「不带范围读：200、读回来的就是整个文件」。
- 哪次：2026-11-27 做待定第 25 张（和视频无关）时在本机整套 `swift test --no-parallel` 撞到一回；单独跑这一组连跑三遍都过。不是 CI 上撞到的。
- 现象：回的是 200，但读回来的内容和原文件不一样（`all == whole` 是 false）；前面几回带范围的读（206、416）都对。
- 猜测（没查）：同一个地址前面刚按范围读过，系统的网址缓存把前面那段 206 的内容当成了这回的；或者读到一半连接被复用。和窗口放视频的正经逻辑未必有关。
- 关键词：`VideoDownloadTests`、`fetch(src`、`range: nil`、`Content-Range`。
