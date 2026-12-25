import Foundation
import Shared
import Testing
@testable import Agent

// 公众号的小绿书单独成一类（公众号这条线第 19 张）：存进自己的来源 wxnote、文件夹 收藏/小绿书/；插件照旧说 wechat。
// 以前存在公众号里的，后台打开时挪过来（Library+WechatNotes）。
// 防：小绿书还混在公众号列表里；插件问「存过没有」说没存过、又存一份；挪的时候文件夹、头像丢了；普通文章也被挪走；
// 下载设置里小绿书没跟着公众号勾上；手机发来的链接存成小绿书以后还挂在收件箱里。
@Suite struct WechatNoteSourceTests {
    typealias W = FakeWechat
    static let article = W.article(mid: "2247480002")
    static let articleId = W.id(mid: "2247480002")
    /// W.pictures() 那一篇的文章编号
    static let noteId = W.id(mid: "2247480200")

    @Test("存进自己的来源：小绿书在 收藏/小绿书/、普通文章还在 收藏/公众号/；公众号列表里没有小绿书；插件照公众号问存过没有答存过，再存一回答已存过")
    func ownSource() async throws {
        let agent = try await TestAgent.start()
        defer { agent.stop() }
        #expect(try await agent.post("/v1/collect", W.collect(raw: W.pictures())).body["status"].string == "accepted")
        #expect(try await agent.post("/v1/collect", W.collect(raw: Self.article)).body["status"].string == "accepted")
        let rows = try agent.rows("SELECT source, folder FROM items ORDER BY id").map { ($0[0].text ?? "", $0[1].text ?? "") }
        #expect(rows.count == 2 && rows[0] == ("wxnote", WechatPictureTests.folder))
        #expect(rows[1].0 == "wechat" && rows[1].1.hasPrefix("收藏/公众号/@虚构公众号/"), "\(rows)")

        let list = { (source: String) in
            try WindowAPI.decoder.decode(WindowAPI.Page.self, from: try await agent.get("/v1/items?source=\(source)&limit=10").data).items.map(\.lead)
        }
        let (wechat, notes) = (try await list("wechat"), try await list("wxnote"))
        #expect(wechat == ["虚构的公众号文章"] && notes == ["周末"])

        let asked = try await agent.post(PluginProtocol.Path.collected, W.query([Self.noteId, Self.articleId, W.id(mid: "2247489999")]))
        #expect(asked.body["collected_ids"] == .array([.string(Self.noteId), .string(Self.articleId)]), "防：插件说没存过、又自动存一份")
        #expect(try await agent.post("/v1/collect", W.collect(raw: W.pictures())).body["status"].string == "already_collected")
        #expect(try agent.items().count == 2)
    }

    @Test("以前存在公众号里的小绿书：开后台时挪到 收藏/小绿书/，头像跟着搬一份，下载设置跟着公众号勾上；普通文章不动；挪过一回不再挪")
    func movesOldOnes() async throws {
        let first = try await TestAgent.start()
        _ = try await first.post("/v1/collect", W.collect(raw: W.pictures()))
        _ = try await first.post("/v1/collect", W.collect(raw: Self.article))
        let library = first.library
        let article = try #require(try first.rows("SELECT folder FROM items WHERE source = 'wechat'").first?[0].text)
        let author = try #require(try first.rows("SELECT author_id FROM items WHERE source = 'wxnote'").first?[0].text)
        first.stop(keepLibrary: true)

        // 摆成升级前的样子：小绿书在公众号里、头像在公众号的 .头像/ 里，没挪过；下载设置只勾了公众号的图
        let old = "收藏/公众号/@虚构公众号/2026-12-02 周末"
        let fileManager = FileManager.default
        try fileManager.moveItem(at: library.appending(path: WechatPictureTests.folder), to: library.appending(path: old))
        let avatars = library.appending(path: "收藏/公众号/.头像")
        try fileManager.createDirectory(at: avatars, withIntermediateDirectories: true)
        try Data("头像".utf8).write(to: avatars.appending(path: author + ".webp"))
        let database = try SQLite(path: library.appending(path: "数据库").appending(path: CoreDatabase.fileName).path)
        try database.execute("UPDATE items SET source = 'wechat', folder = ? WHERE source = 'wxnote'", [.text(old)])
        try database.execute("DELETE FROM avatars WHERE source = 'wxnote'")
        try database.execute("""
            INSERT OR REPLACE INTO avatars (source, author_id, url, state, updated_at)
            VALUES ('wechat', ?, 'https://mmbiz.qpic.cn/fake/avatar.png', 'done', '2026-12-01T00:00:00Z')
            """, [.text(author)])
        try database.execute("DELETE FROM settings WHERE key IN ('wechat_notes_moved', 'wechat_notes_media')")
        try database.execute("INSERT OR REPLACE INTO settings (key, value) VALUES ('media_download', ?)",
                             [.text(#"{"enabled":true,"sources":["x","wechat"],"images":["x","wechat"],"videos":["x"]}"#)])

        let agent = try await TestAgent.start(library: library)
        defer { agent.stop() }
        let rows = try agent.rows("SELECT source, folder FROM items ORDER BY id").map { ($0[0].text ?? "", $0[1].text ?? "") }
        #expect(rows.count == 2 && rows[0] == ("wxnote", WechatPictureTests.folder) && rows[1] == ("wechat", article), "\(rows)")
        #expect(!fileManager.fileExists(atPath: library.appending(path: old).path), "旧文件夹挪走了，不是复制")
        #expect(try agent.contents(WechatPictureTests.folder).contains("# 周末"), "防：挪的时候文件丢了")
        #expect(try agent.rows("SELECT state FROM avatars WHERE source = 'wxnote'").map { $0[0].text } == ["done"])
        #expect(try Data(contentsOf: library.appending(path: "收藏/小绿书/.头像/\(author).webp")) == Data("头像".utf8))
        #expect(fileManager.fileExists(atPath: avatars.appending(path: author + ".webp").path), "公众号里那份还在：它的文章还用着")
        let media = try #require(try agent.rows("SELECT value FROM settings WHERE key = 'media_download'").first?[0].text)
        #expect(media.contains(#""images":["x","wechat","wxnote","ins","github"]"#), "ins、github 是默认就勾着的（Source.expires、keeps）：\(media)")
        let listed = try WindowAPI.decoder.decode(WindowAPI.Page.self, from: try await agent.get("/v1/items?source=wxnote&limit=10").data)
        #expect(listed.items.map(\.lead) == ["周末"])

        // 挪过一回：以后有人把小绿书放回公众号（不会发生），也不再一条条看
        try database.execute("UPDATE settings SET value = ? WHERE key = 'media_download'",
                             [.text(#"{"enabled":true,"sources":["x","wechat"],"images":["x","wechat"],"videos":["x"]}"#)])
        agent.stop(keepLibrary: true)
        let again = try await TestAgent.start(library: library)
        defer { again.stop() }
        let media2 = try #require(try again.rows("SELECT value FROM settings WHERE key = 'media_download'").first?[0].text)
        #expect(!media2.contains("wxnote"), "防：用户后来不勾小绿书，开一回后台又给勾上")
    }

    @Test("小绿书那儿已经有同名文件夹：换个名字挪")
    func movesAroundTakenNames() async throws {
        let first = try await TestAgent.start()
        _ = try await first.post("/v1/collect", W.collect(raw: W.pictures()))
        let library = first.library
        first.stop(keepLibrary: true)
        let old = "收藏/公众号/@虚构公众号/2026-12-02 周末"
        try FileManager.default.createDirectory(at: library.appending(path: "收藏/公众号/@虚构公众号"), withIntermediateDirectories: true)
        try FileManager.default.moveItem(at: library.appending(path: WechatPictureTests.folder), to: library.appending(path: old))
        try FileManager.default.createDirectory(at: library.appending(path: WechatPictureTests.folder), withIntermediateDirectories: true)
        let database = try SQLite(path: library.appending(path: "数据库").appending(path: CoreDatabase.fileName).path)
        try database.execute("UPDATE items SET source = 'wechat', folder = ? WHERE source = 'wxnote'", [.text(old)])
        try database.execute("DELETE FROM settings WHERE key = 'wechat_notes_moved'")

        let agent = try await TestAgent.start(library: library)
        defer { agent.stop() }
        #expect(try agent.rows("SELECT source, folder FROM items").map { [$0[0].text, $0[1].text] }
                == [["wxnote", WechatPictureTests.folder + " 2"]])
    }

    @Test("读不出原始数据的不挪，下次开后台再看；这一篇再存答已存过，不在小绿书里另存一份")
    func keepsUnreadable() async throws {
        let first = try await TestAgent.start()
        _ = try await first.post("/v1/collect", W.collect(raw: W.pictures()))
        let library = first.library
        first.stop(keepLibrary: true)
        let old = "收藏/公众号/@虚构公众号/2026-12-02 周末"
        try FileManager.default.createDirectory(at: library.appending(path: "收藏/公众号/@虚构公众号"), withIntermediateDirectories: true)
        try FileManager.default.moveItem(at: library.appending(path: WechatPictureTests.folder), to: library.appending(path: old))
        try Data("坏的".utf8).write(to: library.appending(path: old).appending(path: Library.rawDataFile))
        let database = try SQLite(path: library.appending(path: "数据库").appending(path: CoreDatabase.fileName).path)
        try database.execute("UPDATE items SET source = 'wechat', folder = ? WHERE source = 'wxnote'", [.text(old)])
        try database.execute("DELETE FROM settings WHERE key = 'wechat_notes_moved'")

        let agent = try await TestAgent.start(library: library)
        defer { agent.stop() }
        #expect(try agent.rows("SELECT source, folder FROM items").map { [$0[0].text, $0[1].text] } == [["wechat", old]])
        let again = try await agent.post("/v1/collect", W.collect(raw: W.pictures()))
        let id = try #require(try agent.rows("SELECT id FROM items").first?[0].integer)
        #expect(again.body["status"].string == "already_collected" && again.body["item_id"].int == id, "插件提示里「在 himind 里看」照这个编号找：\(again.body)")
        #expect(try agent.items().count == 1, "防：还没挪过来的小绿书又在小绿书里存一份")
        #expect(try agent.rows("SELECT value FROM settings WHERE key = 'wechat_notes_moved'").isEmpty, "全挪过了才记，下次开后台照常看")
    }

    @Test("手机发来的链接存成小绿书：收件箱里划掉")
    func crossesOffInbox() async throws {
        let phone = FakePhoneList()
        let agent = try await TestAgent.start(phoneList: phone.list, phoneEvery: .milliseconds(100))
        defer { agent.stop() }
        _ = try await PhoneInboxTests.turn(agent, true)
        phone.put(W.shortLink)
        try await PhoneInboxTests.waitUntil { try await WechatPendingTests.list(agent).count == 1 }
        #expect(try await agent.post("/v1/collect", W.collect(raw: W.pictures())).body["status"].string == "accepted")
        #expect(try await WechatPendingTests.list(agent).isEmpty, "防：存成了小绿书，收件箱里还挂着")
    }
}
