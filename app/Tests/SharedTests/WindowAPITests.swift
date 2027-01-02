import Foundation
import Shared
import Testing

// 窗口用的接口的格式（第 1 段第 05 张工单）：后台照它写、外框照它读、网页照它读。字段名、时间写法一变，三边就对不上
@Suite struct WindowAPITests {
    @Test("列表一条写成这样：下划线的字段名、ISO 时间") func itemWireFormat() throws {
        let item = WindowAPI.Item(id: 7, source: "x", url: "https://x.com/a/status/1", authorHandle: "a", lead: "正文",
                                  savedAt: Date(timeIntervalSince1970: 1_794_272_400), publishedAt: Date(timeIntervalSince1970: 1_792_656_000))
        let text = String(decoding: try WindowAPI.encoder.encode(WindowAPI.Items(items: [item])), as: UTF8.self)
        #expect(text == #"{"items":[{"author_handle":"a","author_id":"","author_name":"a","avatar":null,"categories":[],"id":7,"lead":"正文","media":[],"needs_completion":false,"published_at":"2026-10-22T08:00:00Z","read":false,"saved_at":"2026-11-10T01:00:00Z","source":"x","starred":false,"stats":null,"url":"https:\/\/x.com\/a\/status\/1"}]}"#)
        #expect(try WindowAPI.decoder.decode(WindowAPI.Items.self, from: Data(text.utf8)).items == [item])
        #expect(try WindowAPI.listEncoder.encode(WindowAPI.Items(items: [item])) == Data(text.utf8), "列表加速的编码器发出的格式和原来的完全一致")
    }

    @Test("待补全在消息里是布尔；老消息没有字段时仍读得懂") func completionFlag() throws {
        let file = URL(filePath: #filePath).deletingLastPathComponent().deletingLastPathComponent().appending(path: "Samples/WindowMessages.json")
        let samples = try JSONSerialization.jsonObject(with: Data(contentsOf: file)) as! [String: Any]
        let pending = try WindowAPI.decoder.decode(WindowAPI.Page.self, from: JSONSerialization.data(withJSONObject: samples["pendingPage"]!))
        #expect(pending.items.first?.needsCompletion == true)
        let written = try JSONSerialization.jsonObject(with: WindowAPI.encoder.encode(pending)) as! NSDictionary
        #expect(written == (samples["pendingPage"] as? NSDictionary))
        let old = #"{"items":[{"author_handle":"a","id":7,"lead":"正文","published_at":"2026-10-22T08:00:00Z","saved_at":"2026-11-10T01:00:00Z","source":"x","url":"https://x.com/a/status/1"}]}"#
        let decoded = try WindowAPI.decoder.decode(WindowAPI.Items.self, from: Data(old.utf8)).items.first
        #expect(decoded?.needsCompletion == false)
        // 第 12 张工单以前的消息没有 read、starred：当没读、没标星；第 13 张以前的没有 categories：当不在哪个分类里
        #expect(decoded?.read == false && decoded?.starred == false)
        #expect(decoded?.categories == [])
        // 第 14 张以前的没有 author_id：当还不知道是谁的（不能点去作者页）
        #expect(decoded?.authorId == "")
    }

    @Test("推送：记不全时 changed 是 null，不是空的") func eventsWireFormat() throws {
        let reset = WindowAPI.Events(instance: "i", seq: 3, changed: nil)
        let text = String(decoding: try WindowAPI.encoder.encode(reset), as: UTF8.self)
        // 防：null 被省掉或写成 []，窗口分不清「没变」和「全部重取」
        #expect(try WindowAPI.decoder.decode(WindowAPI.Events.self, from: Data(text.utf8)) == reset)
        let quiet = try WindowAPI.decoder.decode(WindowAPI.Events.self, from: Data(#"{"instance":"i","seq":3,"changed":[]}"#.utf8))
        #expect(quiet.changed == [])
    }

    @Test("外框只转窗口的路，插件的收件不在里面") func onlyWindowPaths() {
        #expect(WindowAPI.paths == [
            "/v1/items", "/v1/items/lookup", "/v1/items/counts", "/v1/events", "/v1/items/detail", "/v1/items/paths", "/v1/items/article",
            "/v1/items/note", "/v1/items/semantic", "/v1/items/semantic/media", "/v1/items/media",
            "/v1/github/related",
        ])
        // 推送由外框自己等，网页不直接等；详情（第 10 张工单）、内容.md 在哪（第 17 张）、按意思搜（搜索第 05 张）、设置页的几条也转。标记那两条另走 MarkRoutes，不在 paths 里
        // 标记、数条数（第 12 张工单）、分类（第 13 张）、作者（第 14 张）、删评论（第 11 张）、废纸篓和撤销（第 15 张）、AI 模型（第 22 张）、翻译（第 23 张）、手机收集（第 25 张）、Telegram 机器人（第 26 张）、备份（第 27 张）、
        // 从备份还原（第 30 张）、导入旧推文（第 35 张）、补下载和删掉已下载的（媒体下载第 02 张）、视频另下一档（第 03 张）、导出（第 04 张）、视频转文字（视频转文字第 01 张）、几条一起转（第 04 张）、整理（第 05 张）、本地模型（搜索第 04 张）、
        // 「开始使用」清单（第 1 段第 36 张）、按意思搜（搜索第 05 张）和能搜的图片、视频有几条（第 07 张）、本地处理队列和「现在处理」（第 06 张）、排版样式（公众号这条线第 10 张）也转
        // 用 ChatGPT 订阅的登录、退出（本机 AI 工具第 05 张）、单独下载和删除（下载与导出第 03 张）、设置的「统计」（统计页第 01 张）、一篇文章存下了什么（公众号这条线第 18 张）也转
        // 自动分类没成的有几条、再试一次（技能这条线第 12 张）、收藏原因（第 14 张）、图文的详情（公众号这条线第 08 张，小绿书）也转
        // 公众号原版里点了一段视频（公众号这条线第 20 张）、平台视频的详情（抖音这条线第 02 张）也转
        // 视频下载工具下好没有、检查更新（YouTube这条线第 08 张）也转
        // 知识库看和改的几条（知识库第 01 张）也转；跟着 GitHub 星标的几条（GitHub这条线第 07 张）、从 HiGitHub 导入的几条（第 06 张）、AI 写项目介绍的几条（第 08 张）、相近的项目（第 10 张）、GitHub 首页（第 11 张）、自己改介绍（第 13 张）也转
        #expect(WindowAPI.forwarded == Set(["/v1/items", "/v1/items/lookup", "/v1/items/counts", "/v1/items/detail", "/v1/items/paths",
                                                "/v1/items/article", "/v1/items/note", "/v1/items/media", "/v1/items/mark", "/v1/items/tallies",
                                            "/v1/categories", "/v1/categories/rename", "/v1/categories/icon", "/v1/categories/note", "/v1/categories/delete",
                                            "/v1/categories/order", "/v1/categories/move", "/v1/categories/shelve", "/v1/categories/shelf", "/v1/items/file",
                                            "/v1/authors", "/v1/authors/profile", "/v1/authors/pin", "/v1/items/comments/delete",
                                            "/v1/items/trash", "/v1/items/archive", "/v1/items/purge", "/v1/undo"])
            .union(SettingsAPI.paths).union(AIModelAPI.paths).union(TranslateAPI.paths).union(PhoneAPI.paths).union(TelegramAPI.paths).union(BackupAPI.paths)
            .union(["/v1/backup/restore", "/v1/backup/restore/check", "/v1/backup/restore/start", "/v1/backup/restore/pause"])
            .union(["/v1/backup/tidy", "/v1/backup/tidy/decide", "/v1/backup/tidy/erase"])
            .union(["/v1/import/higithub", "/v1/import/higithub/look", "/v1/import/higithub/start", "/v1/import/higithub/readmes"])
            .union(["/v1/github/intros", "/v1/github/intros/write", "/v1/github/related", "/v1/github/projects", "/v1/github/projects/shelve"])
            .union(["/v1/github/intros/edit", "/v1/github/intros/draft", "/v1/github/tags", "/v1/github/tags/change", "/v1/github/rework",
                    "/v1/github/rework/samples"])
            .union(["use", "add", "draw", "batch", "cancel", "dismiss", "redraws", "prompt"].map { "/v1/github/covers/\($0)" })
            .union(["/v1/import/tweets", "/v1/import/tweets/start", "/v1/import/tweets/pause"]).union(BackfillAPI.paths).union(VideoAPI.paths)
            .union(["/v1/items/wechat-video"])
            .union(["/v1/github/stars", "/v1/github/stars/user", "/v1/github/stars/start", "/v1/github/stars/look", "/v1/github/stars/key",
                    "/v1/github/stars/remove", "/v1/github/stars/log"])
            .union(["/v1/media/state", "/v1/media/download", "/v1/media/remove"])
            .union(["/v1/exports", "/v1/exports/start", "/v1/exports/cancel"])
            .union(["/v1/transcribe/settings", "/v1/transcribe/test", "/v1/items/transcribe", "/v1/items/transcribe/many", "/v1/items/transcribe/tidy"])
            .union(["/v1/local", "/v1/local/model"]).union(["/v1/start"]).union(["/v1/items/semantic", "/v1/items/semantic/media"])
            .union(["/v1/local/queue", "/v1/local/process"])
            .union(["/v1/typeset/styles", "/v1/typeset/styles/import", "/v1/typeset/styles/open", "/v1/typeset/styles/rename", "/v1/typeset/styles/delete",
                    "/v1/typeset/styles/default"])
            .union(["/v1/ai/chatgpt", "/v1/ai/chatgpt/sign-in", "/v1/ai/chatgpt/sign-in/cancel", "/v1/ai/chatgpt/sign-out"])
            .union(["/v1/local/sharing", "/v1/local/sharing/change", "/v1/local/sharing/key"])
            .union(["/v1/reading", "/v1/reading/change", "/v1/reading/guide"])
            .union(["/v1/stats"]).union(["/v1/filing/stuck", "/v1/filing/retry", "/v1/filing/refuse",
                                          "/v1/reasons", "/v1/reasons/rename", "/v1/reasons/remove",
                                          "/v1/reasons/order", "/v1/reasons/mark", "/v1/reasons/filling",
                                          "/v1/finds", "/v1/finds/start", "/v1/finds/stop", "/v1/finds/close"])
            .union(["/v1/youtube-tools"]).union(KnowledgeAPI.paths).union(KnowledgeAPI.extracts)
            // 把一条收藏里的提示词整理出来、整理到哪了、整份名单（提示词第 01 张），改题目、换分类、废纸篓、分类表（第 06 张）
            .union([PromptAPI.prompts, PromptAPI.star, PromptAPI.retry, PromptAPI.gather, PromptAPI.gathering])
            .union([PromptAPI.edit, PromptAPI.trash, PromptAPI.purge, PromptAPI.addCategory, PromptAPI.renameCategory, PromptAPI.removeCategory])
            .union([PromptAPI.translate, PromptAPI.pictures])
            // 图里的字：认到哪了、认这几张（图片文字第 01 张）
            .union(["/v1/items/pictures", "/v1/items/pictures/read"])
            // 和助手说话（助手第 02 张）
            .union(["/v1/assistant", "/v1/assistant/line", "/v1/assistant/say", "/v1/assistant/stop", "/v1/assistant/new", "/v1/assistant/past",
                    "/v1/assistant/reopen", "/v1/assistant/reports", "/v1/assistant/report", "/v1/assistant/report/remove", "/v1/assistant/report/restore",
                    "/v1/assistant/report/rename", "/v1/assistant/report/purge", "/v1/assistant/report/undo", "/v1/assistant/undo", "/v1/assistant/edits",
                    "/v1/assistant/edit", "/v1/assistant/edit/undo", "/v1/assistant/edit/redo", "/v1/assistant/edit/pick", "/v1/assistant/check",
                    "/v1/assistant/check/run", "/v1/assistant/check/decline", "/v1/assistant/deed", "/v1/assistant/keep", "/v1/assistant/form"])
            // 拖进窗口时蒙层要知道现在收哪几种（电脑上的文件第 01 张）；收文件那条（add）外框自己叫后台，不转
            .union(["/v1/local-files/kinds"]))
    }

    @Test("网页能要的路，和 Linux 上全链路检查照着放行的那份一样（防：加了一条路，那边还拦着，或者放过了外框不转的）") func forwardedSample() throws {
        let sample = URL(filePath: #filePath).deletingLastPathComponent().deletingLastPathComponent().appending(path: "Samples/ForwardedPaths.json")
        let listed = try JSONDecoder().decode([String].self, from: Data(contentsOf: sample))
        let now = WindowAPI.forwarded.sorted()
        #expect(listed == now, "app/Tests/Samples/ForwardedPaths.json 要改成：\(now)")
    }
}
