import Foundation
import Shared
import Testing
@testable import Agent

// 小绿书挪完以后收拾（公众号这条线第 19 张，Library+WechatNotesTidy）：内容.md 开头的「来源: 公众号」改成小绿书，
// 公众号里挪空的作者文件夹删掉。装 v0.4.533 时已经挪过的补一回，这次开后台才挪的挪完也收拾。
// 防：挪过去的那条还写着来源公众号（和新存的对不上）；访达里公众号下面留着空文件夹；把还有别的文章的文件夹删了；正文被改了。
@Suite struct WechatNoteTidyTests {
    typealias W = FakeWechat
    static let oldAuthor = "收藏/公众号/@虚构公众号"
    static let oldFolder = oldAuthor + "/2026-12-02 周末"

    static func core(_ library: URL) throws -> SQLite {
        try SQLite(path: library.appending(path: "数据库").appending(path: CoreDatabase.fileName).path)
    }

    /// 存一条小绿书、停掉，回 资料库、它的内容.md（改之前，来源写着小绿书）
    static func savedNote(article: Bool = false) async throws -> (URL, String) {
        let first = try await TestAgent.start()
        _ = try await first.post("/v1/collect", W.collect(raw: W.pictures()))
        if article { _ = try await first.post("/v1/collect", W.collect(raw: W.article())) }
        let contents = try first.contents(WechatPictureTests.folder)
        first.stop(keepLibrary: true)
        return (first.library, contents)
    }

    static func contents(_ library: URL, _ folder: String) throws -> String {
        try String(contentsOf: library.appending(path: folder).appending(path: Library.contentsFile), encoding: .utf8)
    }

    @Test("装 v0.4.533 时已经挪过的：来源那一行改成小绿书，正文一个字不动；公众号里挪空的作者文件夹（只剩 .DS_Store）删掉")
    func tidiesMoved() async throws {
        let (library, saved) = try await Self.savedNote()
        #expect(saved.contains("\n来源: 小绿书\n"))
        // 摆成 v0.4.533 挪完的样子：来源还写公众号、公众号下面留着空的作者文件夹，还没收拾过
        let file = library.appending(path: WechatPictureTests.folder).appending(path: Library.contentsFile)
        try Data(saved.replacingOccurrences(of: "\n来源: 小绿书\n", with: "\n来源: 公众号\n").utf8).write(to: file)
        try FileManager.default.createDirectory(at: library.appending(path: Self.oldAuthor), withIntermediateDirectories: true)
        try Data().write(to: library.appending(path: Self.oldAuthor).appending(path: ".DS_Store"))
        try Self.core(library).execute("DELETE FROM settings WHERE key = 'wechat_notes_tidied'")

        let agent = try await TestAgent.start(library: library)
        defer { agent.stop() }
        #expect(try Self.contents(library, WechatPictureTests.folder) == saved, "防：来源还写公众号，或者正文跟着被改了")
        #expect(!FileManager.default.fileExists(atPath: library.appending(path: Self.oldAuthor).path), "防：访达里公众号下面留着空文件夹")
        #expect(try agent.rows("SELECT value FROM settings WHERE key = 'wechat_notes_tidied'").map { $0[0].text } == ["yes"])
    }

    @Test("这次开后台才挪的：挪完同样收拾；同一个公众号还有文章的，作者文件夹和文章都留着")
    func tidiesWhileMoving() async throws {
        let (library, saved) = try await Self.savedNote(article: true)
        // 摆成升级前的样子：小绿书在公众号里、来源写公众号，还没挪过
        try FileManager.default.moveItem(at: library.appending(path: WechatPictureTests.folder), to: library.appending(path: Self.oldFolder))
        let file = library.appending(path: Self.oldFolder).appending(path: Library.contentsFile)
        try Data(saved.replacingOccurrences(of: "\n来源: 小绿书\n", with: "\n来源: 公众号\n").utf8).write(to: file)
        let database = try Self.core(library)
        try database.execute("UPDATE items SET source = 'wechat', folder = ? WHERE source = 'wxnote'", [.text(Self.oldFolder)])
        try database.execute("DELETE FROM settings WHERE key IN ('wechat_notes_moved', 'wechat_notes_tidied')")
        let article = try #require(try database.rows("SELECT folder FROM items WHERE folder != ?", [.text(Self.oldFolder)]).first?[0].text)

        let agent = try await TestAgent.start(library: library)
        defer { agent.stop() }
        #expect(try Self.contents(library, WechatPictureTests.folder) == saved)
        #expect(try Self.contents(library, article).contains("\n来源: 公众号\n"), "防：普通文章的来源也被改成小绿书")
        #expect(FileManager.default.fileExists(atPath: library.appending(path: Self.oldAuthor).path), "防：还有文章的作者文件夹被删了")
    }
}
