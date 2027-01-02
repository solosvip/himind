import Foundation
import Shared
import Testing
@testable import Shell

// AI 模型名单的消息样例（app/Tests/Samples/WindowMessages.json 的 aiModels）：接口模型两个、决策模型一个（快速决策和技能第 10 张，它用来快速决策、已经同意过）、
// 图片生成模型一个（GitHub这条线第 09 张，写着一张多少钱）、向量模型一个（待定第 303 张，用以前还要同意）；本机 AI 工具三个（本机 AI 工具第 03 张）：
// 能用的（第 07 张：读到了模型名单，帮助里举的三个再接上文档列的 haiku）、还没登录的（不读名单）、整理视频文字分给了它却找不到了的
// （第 04 张：没有版本，路径是空的；分配时选的模型照样记着，写在 toolModels）。
// 和 WindowMessageSamplesTests 同一组，名单和拿它对的那条检查单放一个文件（那个文件快 500 行了）。
extension WindowMessageSamplesTests {
    static let aiModels = AIModelAPI.Models(
        models: [
            .init(id: "m1a2b3c4d", name: "Gemini 轻量", url: "https://openrouter.ai/api/v1", model: "google/gemini-2.5-flash-lite", hasKey: true),
            .init(id: "m5e6f7a8b", name: "Freetoken 免费", url: "http://127.0.0.1:8317/v1", model: "auto", hasKey: false),
            .init(id: "m9c8d7e6f", name: "谷歌决策", url: "https://generativelanguage.googleapis.com/v1beta", model: "gemini-decision-1", hasKey: true,
                  format: .google),
            .init(id: "m0d1e2f3a", name: "画封面", url: "https://api.openai.com/v1", model: "gpt-image-2.6-flare", hasKey: true,
                  image: .init(price: 0.24, parallel: 6)),
            .init(id: "m4b5c6d7e", name: "按意思找", url: "https://api.openai.com/v1", model: "text-embedding-3-small", hasKey: true, embedding: true),
        ],
        uses: ["translate": "m1a2b3c4d", "tidyTranscript": "codex", "quickDecide": "m9c8d7e6f", "semanticSearch": AIModelAPI.localVectors,
               "readPictures": AIModelAPI.macPictures],
        toolModels: ["tidyTranscript": "gpt-5.5"],
        efforts: ["translate": .medium],
        local: [
            .init(id: "claude", name: "Claude Code", state: .ready, note: "用你的 Claude 订阅", version: "2.1.336",
                  path: "/Users/someone/.local/share/claude/versions/2.1.336",
                  models: [.init(id: "fable", name: "fable"), .init(id: "opus", name: "opus"), .init(id: "sonnet", name: "sonnet"),
                           .init(id: "haiku", name: "haiku")]),
            .init(id: "agy", name: "Antigravity", state: .notLoggedIn, note: "还没登录：在终端里运行 agy 登录", version: "1.5.23",
                  path: "/Users/someone/.local/bin/agy"),
            .init(id: "codex", name: "Codex", state: .missing, note: "找不到了，可能已卸载或移动", version: nil, path: ""),
        ],
        searching: false,
        looked: [
            "程序搜索路径和常见安装目录：/usr/bin、/bin、/usr/sbin、/sbin、/Users/someone/.local/bin、/Users/someone/.bun/bin、"
                + "/Users/someone/.npm-global/bin、/Users/someone/.cargo/bin、/opt/homebrew/bin、/usr/local/bin",
            "Claude Code · 程序搜索路径和常见安装目录里：/Users/someone/.local/share/claude/versions/2.1.336",
            "Claude Code · 核对 /Users/someone/.local/share/claude/versions/2.1.336：2.1.336，用你的 Claude 订阅",
            "Antigravity · 程序搜索路径和常见安装目录里：/Users/someone/.local/bin/agy",
            "Antigravity · 核对 /Users/someone/.local/bin/agy：1.5.23，还没登录：在终端里运行 agy 登录",
        ],
        toAgree: ["m1a2b3c4d", "claude"], toAgreeChecks: ["m1a2b3c4d"], toAgreeVectors: ["m4b5c6d7e"], toAgreePictures: ["claude"],
        toAgreeWords: "m9c8d7e6f", letters: 862_000)

    @Test("AI 模型（第 22 张工单）：后台写出来的名单、测试结果和样例一样；网页发的几条外框读得懂、转得过去") func aiModels() throws {
        #expect(try written(Self.aiModels) == json(sample("aiModels")))
        #expect(try written(AIModelAPI.Tested(ok: true, seconds: 0.8, message: "")) == json(sample("tested")))
        #expect(try written(AIModelAPI.Tested(ok: false, seconds: 0.25, message: "密钥无效（401）。接口返回：Incorrect API key provided"))
                == json(sample("testFailed")))
        #expect(try written(AIModelAPI.Drawn(ok: true, seconds: 23.5, message: "",
                                             picture: .init(src: "data:image/webp;base64,UklGRg==", width: 1536, height: 768))) == json(sample("drawn")))
        for name in ["requestAIModels", "addAIModel", "copyAIModel", "editAIModel", "useAIModel", "useLocalTool", "testAIModel", "removeAIModel",
                     "addDecisionModel", "useQuickDecide", "testDecisionModel",
                     "findLocalAI", "addImageModel", "drawImage", "addVectorModel", "useVectors", "testVectorModel"] {
            let message = try sample("webToShell", name)
            guard case .request(_, _, let path, _)? = BridgeMessage.parse(message) else { Issue.record("外框读不懂 \(name)"); continue }
            // 防：后台加了路，外框没放行（网页一点就是「外框不转这条路」）
            #expect(WindowAPI.forwarded.contains(path), "\(name)")
        }
    }
}
