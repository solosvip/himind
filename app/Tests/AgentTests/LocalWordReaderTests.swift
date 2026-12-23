import Foundation
import Testing
@testable import Agent

private typealias D = TestDocx

/// 一份 docx 读出来的正文（Markdown）
private func body(_ body: String, styles: String? = nil, numbering: String? = nil, footnotes: String? = nil,
                  links: [String: String] = [:]) async throws -> String {
    let data = TestZip.make(D.items(body: body, styles: styles, numbering: numbering, footnotes: footnotes, links: links))
    let reading = try await WordFileReader().read(try D.write(data))
    return reading.sections.first?.text ?? ""
}

private func trouble(_ data: Data) async throws -> String? {
    let reading = try await WordFileReader().read(try D.write(data))
    #expect(reading.sections.isEmpty)
    return reading.trouble
}

@Suite struct LocalWordReaderTests {
    @Test("标题：认样式名（中文版 Word 的样式编号是 1、2）、认大纲级别；「标题」样式当一级；正文大纲级别不算标题") func headings() async throws {
        let styles = D.style("1", "heading 1") + D.style("2", "heading 2") + D.style("a3", "Title")
            + D.style("mine", "我的小节", "<w:pPr><w:outlineLvl w:val=\"2\"/></w:pPr>") + D.style("child", "接着的", "<w:basedOn w:val=\"2\"/>")
            + D.style("plain", "正文大纲", "<w:pPr><w:outlineLvl w:val=\"9\"/></w:pPr>")
        let out = try await body(D.p("书名", style: "a3") + D.p("第一节", style: "1") + D.p("小一节", style: "2") + D.p("我的", style: "mine")
            + D.p("跟着二级的", style: "child") + D.p("就是正文", style: "plain"), styles: styles)
        #expect(out == "## 书名\n\n## 第一节\n\n### 小一节\n\n#### 我的\n\n### 跟着二级的\n\n就是正文")
    }

    @Test("加粗、斜体、删除线：被拆开的几段并起来；两头的标点空格挪到记号外面；隐藏字不要；标题里不另外加粗") func styled() async throws {
        let out = try await body(D.paragraph(D.run("重", "<w:b/>") + D.run("点：", "<w:b/>") + D.run("正文，") + D.run("斜的", "<w:i/>")
            + D.run(" ") + D.run("划掉", "<w:strike/>") + D.run("看不见", "<w:vanish/>") + D.run("又粗又斜", "<w:b/><w:i/>")
            + D.run("关掉的", "<w:b w:val=\"0\"/>")) + D.paragraph(D.run("粗标题", "<w:b/>"), style: "1"), styles: D.style("1", "heading 1"))
        #expect(out == "**重点**：正文，*斜的* ~~划掉~~***又粗又斜***关掉的\n\n## 粗标题")
    }

    @Test("样式带的加粗也认") func styleBold() async throws {
        let styles = "<w:style w:type=\"character\" w:styleId=\"strong\"><w:name w:val=\"Strong\"/><w:rPr><w:b/></w:rPr></w:style>"
        let out = try await body(D.paragraph(D.run("一般 ") + D.run("着重", "<w:rStyle w:val=\"strong\"/>")), styles: styles)
        #expect(out == "一般 **着重**")
    }

    @Test("链接：关系表里的、域代码写的；网页邮件以外的不当链接；页内跳转是普通字") func links() async throws {
        let field = "<w:r><w:fldChar w:fldCharType=\"begin\"/></w:r>"
            + "<w:r><w:instrText xml:space=\"preserve\"> HYPERLINK \"https://example.com/f x\" </w:instrText></w:r>"
            + "<w:r><w:fldChar w:fldCharType=\"separate\"/></w:r>" + D.run("域链接") + "<w:r><w:fldChar w:fldCharType=\"end\"/></w:r>"
        let inner = D.run("看") + "<w:hyperlink r:id=\"rId8\">" + D.run("这里") + "</w:hyperlink>" + D.run("和") + field
            + "<w:hyperlink r:id=\"rId9\">" + D.run("坏的") + "</w:hyperlink><w:hyperlink w:anchor=\"x\">" + D.run("本页") + "</w:hyperlink>"
        let out = try await body(D.paragraph(inner), links: ["rId8": "https://example.com/a(1)", "rId9": "javascript:alert(1)"])
        #expect(out == "看[这里](https://example.com/a%281%29)和[域链接](https://example.com/f%20x)坏的本页")
    }

    @Test("列表：套着的、编号接着数；重开的编号从头数") func lists() async throws {
        let numbering = D.numbering([D.level(0, "bullet", "•") + D.level(1, "bullet", "o"), D.level(0, "decimal", "%1.") + D.level(1, "decimal", "%2.")],
                                    [(1, 0, ""), (2, 1, ""), (3, 1, "<w:lvlOverride w:ilvl=\"0\"><w:startOverride w:val=\"1\"/></w:lvlOverride>")])
        let out = try await body(D.p("圆一", num: 1) + D.p("圆一的子项", num: 1, level: 1) + D.p("圆二", num: 1) + D.p("中间一段")
            + D.p("壹", num: 2) + D.p("贰", num: 2) + D.p("贰的子项", num: 2, level: 1) + D.p("叁", num: 2) + D.p("隔一段")
            + D.p("接着", num: 2) + D.p("重开", num: 3), numbering: numbering)
        #expect(out == "- 圆一\n  - 圆一的子项\n- 圆二\n\n中间一段\n\n1. 壹\n2. 贰\n   1. 贰的子项\n3. 叁\n\n隔一段\n\n4. 接着\n1. 重开")
    }

    @Test("Markdown 写不出来的编号（第几条、（1）、甲乙丙、一二三）照 Word 里看到的写在字前面；标题的编号也留着") func labels() async throws {
        let numbering = D.numbering([D.level(0, "chineseCountingThousand", "第%1条"), D.level(0, "decimal", "（%1）"), D.level(0, "lowerLetter", "%1)"),
                                     D.level(0, "chineseCounting", "%1、") + D.level(1, "decimal", "%1.%2", extra: "<w:isLgl/>")],
                                    [(1, 0, ""), (2, 1, ""), (3, 2, ""), (4, 3, "")])
        let out = try await body(D.p("甲方义务", num: 1) + D.p("乙方义务", num: 1) + D.p("细项", num: 2) + D.p("字母", num: 3)
            + D.p("背景", style: "1", num: 4) + D.p("来历", style: "1", num: 4, level: 1), styles: D.style("1", "heading 1"), numbering: numbering)
        #expect(out == "第一条 甲方义务\n\n第二条 乙方义务\n\n（1）细项\n\na) 字母\n\n## 一、背景\n\n## 1.1 来历")
    }

    @Test("样式里带的编号（List Bullet 这些）也认") func styleNumbering() async throws {
        let styles = D.style("lb", "List Bullet", "<w:pPr><w:numPr><w:numId w:val=\"1\"/></w:numPr></w:pPr>")
        let out = try await body(D.p("样式列表", style: "lb"), styles: styles, numbering: D.numbering([D.level(0, "bullet", "•")], [(1, 0, "")]))
        #expect(out == "- 样式列表")
    }

    @Test("表格：横着合并的补空格子、竖着合并的下面留空、竖线转义、格子里几段并成一行；只有一列的当正文") func tables() async throws {
        let table = D.table(
            D.row(D.cell("甲"), D.cell("乙"), D.cell("丙")),
            D.row(D.cell("横着占两格", "<w:gridSpan w:val=\"2\"/>"), D.cell("竖|线", "<w:vMerge w:val=\"restart\"/>")),
            D.row(D.cell("一"), "<w:tc><w:tcPr/>\(D.p("两"))\(D.p("段"))</w:tc>", D.cell("", "<w:vMerge/>")))
        let layout = D.table(D.row(D.cell("只有一列")), D.row(D.cell("第二行")))
        let out = try await body(table + D.p("后面") + layout)
        #expect(out == "| 甲 | 乙 | 丙 |\n| --- | --- | --- |\n| 横着占两格 |  | 竖\\|线 |\n| 一 | 两 段 |  |\n\n后面\n\n只有一列\n\n第二行")
    }

    @Test("拿一列表格排版的：里面的自动编号只数一遍，表格后面接着数") func layoutTableCountsOnce() async throws {
        let numbering = D.numbering([D.level(0, "decimal", "%1.")], [(1, 0, "")])
        func row(_ text: String) -> String { D.row("<w:tc>\(D.p(text, num: 1))</w:tc>") }
        let out = try await body(D.table(row("一"), row("二"), row("三")) + D.p("四", num: 1), numbering: numbering)
        #expect(out == "1. 一\n2. 二\n3. 三\n4. 四")
    }

    @Test("改动记录里删掉的、挪走的字不要，插进来的、挪进来的要") func revisions() async throws {
        let inner = D.run("留下") + "<w:del><w:r><w:delText>删掉的</w:delText></w:r></w:del><w:ins>" + D.run("插进来") + "</w:ins>"
            + "<w:moveFrom>" + D.run("挪走的") + "</w:moveFrom><w:moveTo>" + D.run("挪进来") + "</w:moveTo>"
        let row = D.table(D.row(D.cell("甲"), D.cell("乙")), "<w:tr><w:trPr><w:del/></w:trPr>\(D.cell("删了的行"))\(D.cell("删"))</w:tr>")
        #expect(try await body(D.paragraph(inner) + row) == "留下插进来挪进来\n\n| 甲 | 乙 |\n| --- | --- |")
    }

    @Test("图片写占位；文字框的字要、只要一份；换行、制表、不换行连字符") func drawings() async throws {
        let picture = "<w:r><w:drawing><wp:inline><a:graphic><a:blip r:embed=\"x\"/></a:graphic></wp:inline></w:drawing></w:r>"
        let inside = "<w:txbxContent>\(D.p("框里的字"))</w:txbxContent>"
        let box = "<w:r><mc:AlternateContent><mc:Choice Requires=\"wps\"><w:drawing><wps:txbx>\(inside)</wps:txbx></w:drawing></mc:Choice>"
            + "<mc:Fallback><w:pict><v:textbox>\(inside)</v:textbox></w:pict></mc:Fallback></mc:AlternateContent></w:r>"
        let out = try await body(D.paragraph(D.run("看图") + picture) + D.paragraph(D.run("框外") + box)
            + "<w:p><w:r><w:t>上行</w:t><w:br/><w:t>下行</w:t><w:tab/><w:t>后</w:t><w:noBreakHyphen/><w:t>半</w:t></w:r></w:p>")
        #expect(out == "看图［图］\n\n框外\n\n框里的字\n\n上行\n下行 后-半")
    }

    @Test("带拼音的字留字、不要拼音；只放了一张图的标题不当标题") func rubyAndPictureHeading() async throws {
        let ruby = "<w:r><w:ruby><w:rubyPr/><w:rt>\(D.run("hàn"))</w:rt><w:rubyBase>\(D.run("汉"))</w:rubyBase></w:ruby></w:r>"
        let picture = "<w:r><w:drawing><wp:inline><a:graphic><a:blip r:embed=\"x\"/></a:graphic></wp:inline></w:drawing></w:r>"
        let out = try await body(D.paragraph(D.run("认") + ruby + D.run("字")) + D.paragraph(picture, style: "1"), styles: D.style("1", "heading 1"))
        #expect(out == "认汉字\n\n［图］")
    }

    @Test("脚注：正文里标号，内容列在最后") func footnotes() async throws {
        let notes = "<w:footnote w:type=\"separator\" w:id=\"-1\"><w:p/></w:footnote>"
            + "<w:footnote w:id=\"2\">\(D.p("出处在这"))</w:footnote>"
        let inner = D.run("正文") + "<w:r><w:footnoteReference w:id=\"2\"/></w:r>"
        #expect(try await body(D.paragraph(inner), footnotes: notes) == "正文〔1〕\n\n---\n\n〔1〕出处在这")
    }

    @Test("原文里像排版记号的字按原样显示") func literal() async throws {
        let out = try await body(D.p("# 不是标题") + D.p("- 不是列表") + D.p("1. 不是编号") + D.p("[[a]] **b** ==c== <d>"))
        #expect(out == "\\# 不是标题\n\n\\- 不是列表\n\n1\\. 不是编号\n\n\\[\\[a\\]\\] \\*\\*b\\*\\* \\=\\=c\\=\\= \\<d>")
    }

    @Test("里面一个字都没有（只有图）：照收，说清楚") func noWords() async throws {
        let data = TestZip.make(D.items(body: D.p("")))
        let reading = try await WordFileReader().read(try D.write(data))
        #expect(reading.sections.isEmpty)
        #expect(reading.trouble == "文件中没有文字。")
    }

    @Test("太长的只留前面，说清楚") func long() async throws {
        let line = String(repeating: "长", count: 1000)
        let data = TestZip.make(D.items(body: String(repeating: D.p(line), count: 2100)))
        let reading = try await WordFileReader().read(try D.write(data))
        #expect(try #require(reading.sections.first?.text).count <= LocalText.maxCharacters)
        #expect(reading.trouble == LocalText.tooLong)
    }

    @Test("坏文件、半截的、不是 docx 的压缩包：照收，说清楚") func broken() async throws {
        let whole = TestZip.make(D.items(body: D.p("好的")))
        let broken = "文件已损坏，其内容无法读取。"
        #expect(try await trouble(Data("这不是压缩包".utf8)) == broken)
        #expect(try await trouble(whole.prefix(whole.count / 2)) == broken)
        #expect(try await trouble(TestZip.make([.init(name: "别的.txt", data: Data("x".utf8))])) == broken)
        #expect(try await trouble(TestZip.make(D.items(body: "<w:p><没闭合"))) == broken)
    }

    @Test("加了密码的和老的 doc：分开说清楚") func encryptedAndOld() async throws {
        let magic: [UInt8] = [0xD0, 0xCF, 0x11, 0xE0, 0xA1, 0xB1, 0x1A, 0xE1]
        let locked = Data(magic) + Data(repeating: 0, count: 512) + Data("EncryptedPackage".utf16.flatMap { [UInt8($0 & 255), UInt8($0 >> 8)] })
        #expect(try await trouble(locked) == "文件已加密，其内容无法搜索。")
        #expect(try await trouble(Data(magic) + Data(repeating: 0, count: 512)) == "此文件为旧版 .doc 格式，其内容无法读取。请用 Word 另存为 .docx 后重新添加。")
        var flagged = D.items(body: D.p("x"))
        flagged = flagged.map { var item = $0; item.flags = 1; return item }
        #expect(try await trouble(TestZip.make(flagged)) == "文件已加密，其内容无法搜索。")
    }

    @Test("解压大小撒谎（说很小、其实很大）和说很大的：不照单全收") func bombs() async throws {
        let huge = Data(("<w:document \(D.namespaces)><w:body>" + String(repeating: " ", count: 20_000_000) + "</w:body></w:document>").utf8)
        var items = D.items(body: D.p("x"))
        items[1] = .init(name: "word/document.xml", data: huge, declaredSize: 100)
        #expect(try await trouble(TestZip.make(items)) == "文件已损坏，其内容无法读取。")
        items[1] = .init(name: "word/document.xml", data: huge, declaredSize: 2_000_000_000)
        #expect(try await trouble(TestZip.make(items)) == "文件内容过大，无法读取。")
    }

    @Test("XML 里引用外部东西、定义实体的一律不读") func externalEntity() async throws {
        let secret = TestTemp.root.appending(path: "himind-secret-\(UUID().uuidString).txt")
        try Data("不该读到".utf8).write(to: secret)
        var items = D.items(body: D.p("x"))
        let doctype = "<?xml version=\"1.0\"?><!DOCTYPE w:document [<!ENTITY x SYSTEM \"\(secret.absoluteString)\">]>"
        let body = "<w:document \(D.namespaces)><w:body><w:p><w:r><w:t>&x;</w:t></w:r></w:p></w:body></w:document>"
        items[1] = .init(name: "word/document.xml", data: Data((doctype + body).utf8))
        #expect(try await trouble(TestZip.make(items)) == "文件已损坏，其内容无法读取。")
    }

    @Test("路径跳出去的关系一律找不到，不碰盘上的东西") func pathTraversal() async throws {
        var items = D.items(body: D.p("x"))
        items[0] = .init(name: "_rels/.rels", data: Data(("<Relationships xmlns=\"http://schemas.openxmlformats.org/package/2006/relationships\">"
            + "<Relationship Id=\"rId1\" Type=\"a/officeDocument\" Target=\"../../../../etc/hosts\"/></Relationships>").utf8))
        #expect(try await trouble(TestZip.make(items)) == "文件已损坏，其内容无法读取。")
    }

    @Test("不压缩存着的也读得出") func stored() async throws {
        let data = TestZip.make(D.items(body: D.p("不压缩")).map { var item = $0; item.deflate = false; return item })
        let reading = try await WordFileReader().read(try D.write(data))
        #expect(reading.sections == [.init(text: "不压缩")])
    }

    @Test("刁钻的数字不会让后台崩掉：编号从天大的数起、合并格数是负的、标题级别天大") func absurdNumbers() async throws {
        let styles = D.style("h", "heading 9223372036854775807")
        let numbering = D.numbering([D.level(0, "decimal", "%1.", start: .max), D.level(0, "decimal", "%1.", start: .min),
                                     D.level(.max, "decimal", "%1.")], [(1, 0, ""), (2, 1, ""), (3, 2, "")])
        let table = D.table(D.row(D.cell("甲", "<w:gridSpan w:val=\"\(Int.min)\"/>"), D.cell("乙", "<w:gridSpan w:val=\"\(Int.max)\"/>")))
        let out = try await body(D.p("标题", style: "h") + D.p("一", num: 1) + D.p("二", num: 1) + D.p("三", num: 2) + D.p("深", num: 3, level: .max) + table,
                                 styles: styles, numbering: numbering)
        #expect(out.hasPrefix("###### 标题\n\n"))
        #expect(out.contains("| 甲 | 乙 |"))
    }

    @Test("脚注自己引自己、样式互相当底、几万个不收尾的域：读得完") func loops() async throws {
        let notes = "<w:footnote w:id=\"2\">\(D.paragraph(D.run("自己引自己") + "<w:r><w:footnoteReference w:id=\"2\"/></w:r>"))</w:footnote>"
        let styles = D.style("a", "甲", "<w:basedOn w:val=\"b\"/>") + D.style("b", "乙", "<w:basedOn w:val=\"a\"/>")
        let fields = String(repeating: "<w:r><w:fldChar w:fldCharType=\"begin\"/></w:r>", count: 50_000) + String(repeating: D.run("字"), count: 5_000)
        let reference = "<w:r><w:footnoteReference w:id=\"2\"/></w:r>"
        let out = try await body(D.paragraph(D.run("正文") + reference + reference, style: "a") + D.paragraph(fields), styles: styles, footnotes: notes)
        #expect(out.hasPrefix("正文〔1〕〔1〕\n\n字字"))
        #expect(out.hasSuffix("---\n\n〔1〕自己引自己"))
    }

    @Test("层数深得不像话的：当坏文件") func tooDeep() async throws {
        let deep = String(repeating: "<w:sdt><w:sdtContent>", count: 2000) + D.p("底下") + String(repeating: "</w:sdtContent></w:sdt>", count: 2000)
        #expect(try await trouble(TestZip.make(D.items(body: deep))) == "文件已损坏，其内容无法读取。")
    }
}
