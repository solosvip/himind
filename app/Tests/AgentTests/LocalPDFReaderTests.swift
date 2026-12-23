import Foundation
import Testing
@testable import Agent

// 一条条跑：几条同时向系统字体服务要字体，在 nice 降过优先级的进程里会一直收不到回话，整套卡死
@Suite(.serialized) struct LocalPDFReaderTests {
    private let reader = PDFFileReader()

    #if os(macOS)
    // 从这里到「三百页的书」只在 Mac 上：造 PDF、读 PDF 都靠系统的 PDF 框架
    private func read(_ pages: [[String]]) async throws -> LocalFileReading {
        try await reader.read(try TestPDF.make(pages))
    }

    @Test("一页一段，页码从 1 起") func sectionPerPage() async throws {
        let reading = try await read([["first page words"], ["第二页的话"]])
        #expect(reading.sections == [.init(page: 1, text: "first page words"), .init(page: 2, text: "第二页的话")])
        #expect(reading.pages == 2)
        #expect(reading.trouble == nil)
    }

    @Test("中间没有字的页跳过，后面的页码不挪") func blankPageSkipped() async throws {
        let reading = try await read([["封面"], [], ["结尾的话"]])
        #expect(reading.sections.map(\.page) == [1, 3])
        #expect(reading.pages == 3)
        #expect(reading.trouble == nil)
    }

    @Test("整份都没有字（扫描件）：照收，说搜不到里面的字") func scanned() async throws {
        let reading = try await read([[], []])
        #expect(reading.sections.isEmpty)
        #expect(reading.pages == 2)
        #expect(reading.trouble == "文件中没有可识别的文字（可能是扫描件），其内容无法搜索。")
    }

    @Test("打开要密码的：照收，说搜不到里面的字") func locked() async throws {
        let file = try TestPDF.make([["secret words"]], userPassword: "open-sesame", ownerPassword: "owner")
        let reading = try await reader.read(file)
        #expect(reading.sections.isEmpty)
        #expect(reading.trouble == "文件已加密，其内容无法搜索。")
    }

    @Test("只限制打印、复制（打开不要密码）的：字照取") func restrictedOnly() async throws {
        let file = try TestPDF.make([["openly readable"]], ownerPassword: "owner")
        let reading = try await reader.read(file)
        #expect(reading.sections == [.init(page: 1, text: "openly readable")])
        #expect(reading.trouble == nil)
    }

    /// 一页的字（只看第一页）
    private func firstPage(_ lines: [String]) async throws -> String {
        try #require(try await read([lines]).sections.first).text
    }

    @Test("中文一句话在行尾断开：接回来，中间不加空格") func chineseWrap() async throws {
        let text = try await firstPage(["人工智能的发展离不开大量的数据和算力，这几年最常见的做法是让机器", "学习自己找规律。"])
        #expect(text == "人工智能的发展离不开大量的数据和算力，这几年最常见的做法是让机器学习自己找规律。")
    }

    @Test("英文在行尾换行：词和词之间补一个空格") func englishWrap() async throws {
        let text = try await firstPage(["the quick brown fox jumps over the lazy dog and keeps running toward", "the river bank."])
        #expect(text == "the quick brown fox jumps over the lazy dog and keeps running toward the river bank.")
    }

    @Test("英文行尾拆开的词（连字符）：拼回一个词") func hyphenated() async throws {
        let text = try await firstPage(["a long paragraph about how search works when a word is cut in the infor-", "mation age."])
        #expect(text == "a long paragraph about how search works when a word is cut in the information age.")
    }

    @Test("短行（目录、名单）照原样一行一行，不接") func shortLines() async throws {
        #expect(try await firstPage(["目录", "第一章 起步", "第二章 进阶"]) == "目录\n第一章 起步\n第二章 进阶")
    }

    @Test("一段的最后一行短：它后面另起一行") func paragraphEnd() async throws {
        let full = "这一段话很长很长，长到排版的时候一行放不下，只好从这里换到下一行接着"
        let next = "另一段话也很长很长，长到排版的时候一行也放不下，同样要换到下一行去接"
        let text = try await firstPage([full, "写完。", next])
        #expect(text == full + "写完。\n" + next)
    }

    @Test("取出来是部首、连字码位的换回常用的字，全角标点不动") func oddCodepoints() async throws {
        // ⽂ ⼈ ⼯ ⻓ ⻔ 是部首码位（中文 PDF 常这样），ﬁ 是一个连字：不换回来就搜不到
        let text = try await firstPage(["⽂件，⼈⼯！⻓⻔ﬁle"])
        #expect(text == "文件，人工！长门file")
    }

    @Test("三百页的书几秒内读完") func manyPages() async throws {
        let page = (1 ... 30).map { "第 \($0) 行：这是一本很厚的书里的一行字，用来量读完要多久。" }
        let file = try TestPDF.make(Array(repeating: page, count: 300))
        let clock = ContinuousClock()
        let started = clock.now
        let reading = try await reader.read(file)
        let took = clock.now - started
        #expect(reading.sections.count == 300)
        #expect(took < .seconds(10), "读三百页用了 \(took)")
        print("读三百页用了 \(took)")
    }
    #endif

    @Test("打不开的（不是 PDF）：抛错，不当成收下了") func broken() async throws {
        let file = TestTemp.root.appending(path: "himind-broken-\(UUID().uuidString).pdf")
        try Data("这不是 PDF".utf8).write(to: file)
        await #expect(throws: (any Error).self) { try await reader.read(file) }
    }

    @Test("取出来混着控制字符（字库坏的 PDF）：丢掉，不让它把后面的字截断") func controlCharacters() {
        #expect(PDFText.clean("前\u{0}半\u{1}句\n后半句") == "前半句\n后半句")
    }
}
