import Foundation
import Shared
import Testing
@testable import Shell

// 设置「给其他 AI 用」里「本地模型」的消息样例（app/Tests/Samples/WindowMessages.json 的 sharing、sharingAdded、sharingTaken、programKey，本地模型共享第 03 张）：
// 后台写出来的设置页那一块和样例一样；网页发的看一眼、打开、添程序、删程序、再要密钥，外框读得懂、转得过去，后台读得懂正文。
// 和 WindowMessageSamplesTests 同一组，单放一个文件（那个文件快 500 行了）。
extension WindowMessageSamplesTests {
    private static let id = "5f0c2a7e-9b1d-4c3e-8a6f-2d4b7e1c9a30"
    private static let key = "hm-c2FtcGxlLWtleS1mb3ItdGhlLXdpbmRvdy1zYW1wbGVz"
    private static let address = "http://127.0.0.1:17862/v1"
    private static let embedding = ModelSharingAPI.Model(name: "Qwen3-VL-Embedding-2B", kind: .embedding)

    @Test("给本机其他程序用（本地模型共享第 03 张）：后台写出来的和样例一样，没用过的不写 last_used、每个模型写它是干什么的") func sharing() throws {
        let used = ModelSharingAPI.Program(id: Self.id, name: "记忆系统", added: "2026-12-04 21:05", lastUsed: "2026-12-04 21:50",
                                           today: .init(requests: 128, texts: 3412))
        let never = ModelSharingAPI.Program(id: "a81d4f02-6c3b-4e9a-b7d5-0f2e8c6a4b19", name: "Obsidian 插件", added: "2026-12-01 09:30",
                                            lastUsed: nil, today: .init())
        let state = ModelSharingAPI.State(on: true, address: Self.address, programs: [used, never], models: [Self.embedding])
        #expect(try written(state) == json(sample("sharing")))

        let fresh = ModelSharingAPI.Program(id: Self.id, name: "记忆系统", added: "2026-12-04 21:05", lastUsed: nil, today: .init())
        let speech = ModelSharingAPI.Model(name: "Qwen3-ASR-1.7B-8bit", kind: .transcription)
        let added = ModelSharingAPI.State(on: true, address: Self.address, programs: [fresh], models: [Self.embedding, speech],
                                          added: .init(id: Self.id, key: Self.key))
        #expect(try written(added) == json(sample("sharingAdded")))

        let taken = ModelSharingAPI.State(on: true, address: Self.address, programs: [], models: [],
                                          error: "端口 17862 被别的程序占着，别的程序暂时用不了 himind 的本地模型")
        #expect(try written(taken) == json(sample("sharingTaken")))
        #expect(try written(ModelSharingAPI.Key(id: Self.id, key: Self.key)) == json(sample("programKey")))
    }

    @Test("给本机其他程序用：网页发的几条外框放行、后台读得懂正文（一回只改一样）") func sharingRequests() throws {
        let changes: [String: ModelSharingAPI.Change] = ["turnSharingOn": .init(on: true), "addProgram": .init(add: "记忆系统"),
                                                         "removeProgram": .init(remove: Self.id)]
        for name in ["requestSharing", "turnSharingOn", "addProgram", "removeProgram", "requestProgramKey"] {
            let message = try sample("webToShell", name)
            guard case .request(_, _, let path, let body)? = BridgeMessage.parse(message) else { Issue.record("外框读不懂 \(name)"); continue }
            // 防：后台加了路，外框没放行（网页一点就是「外框不转这条路」）
            #expect(WindowAPI.forwarded.contains(path) && ModelSharingAPI.paths.contains(path), "\(name)")
            let data = Data((body ?? "").utf8)
            if let change = changes[name] {
                #expect(try JSONDecoder().decode(ModelSharingAPI.Change.self, from: data) == change, "\(name)")
            } else if name == "requestProgramKey" {
                #expect(try JSONDecoder().decode(ModelSharingAPI.KeyRequest.self, from: data) == .init(id: Self.id))
            }
        }
    }
}
