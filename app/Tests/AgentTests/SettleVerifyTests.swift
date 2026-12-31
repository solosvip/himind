import Foundation
import Testing
@testable import Agent

// 沉淀第二步「查证」：给 AI 的材料长什么样、交回来的怎么认、记号和凭据配不配、网页上真有没有那句话、不对的只退那几句。内容、网址全是编的。
@Suite struct SettleVerifyTests {
    static let today = "2026-12-23"

    static func source(_ item: String, _ author: String, _ text: String, stake: String? = nil, local: Bool = false) -> SettleSource {
        .init(item: item, title: "\(author)的冲煮笔记", author: author, day: "2026-11-02", text: text, quotes: [text], from: .lived,
              url: "https://example.org/notes/\(item.dropFirst(2))", stake: stake, local: local, said: "c\(item.dropFirst(2))")
    }

    static let claims: [VerifyQuestion.Claim] = [
        .init(key: .fresh(0), text: "水温从 88 度提到 92 度，酸味会轻", kind: .method,
              supports: [source("x/1", "小林", "88 度全酸，92 度就不酸了"), source("x/2", "阿木", "水温拉到 92，酸味一下就下去了")]),
        .init(key: .fresh(1), text: "这款滤杯卖 129 元", kind: .data, supports: [source("x/3", "小满", "滤杯 129 元", stake: "滤杯是自己店里卖的")]),
        .init(key: .old("s9"), text: "闷蒸要够一分钟", kind: .fact, supports: [source("x/4", "老周", "闷蒸一分钟再倒")],
              against: [source("x/5", "小林", "闷蒸三十秒就够")]),
    ]
    static let mine = VerifyQuestion.Claim(key: .fresh(3), text: "磨豆机调到第 14 格", kind: .method,
                                           supports: [source("file/9", "", "这包豆子磨到第 14 格", local: true)])
    static let question = VerifyQuestion(claims, online: true, today: today)

    /// 说明书末尾那样的一份好的
    static let answer = """
        S1
        记号：已证实
        为什么：两个互不相干的人都试出来了
        S2
        记号：已证实
        为什么：官网的价目页就是这个价
        查过：出处｜滤杯官网｜https://example.org/shop｜「滤杯（一只）129 元」
        S3
        记号：有误
        为什么：说明书写的是三十到四十秒
        查过：出处｜冲煮说明书｜https://example.org/manual｜「Bloom for 30 to 40 seconds」｜闷蒸三十到四十秒
        原来那句：C4 有误｜说要一分钟，说明书写的是三四十秒
        改成：闷蒸三十到四十秒就够
        """
    static let shop = VerifyAnswer.Page(url: "https://example.org/shop", quote: "滤杯（一只）129 元", role: .origin, name: "滤杯官网")
    static let manual = VerifyAnswer.Page(url: "https://example.org/manual", quote: "Bloom for 30 to 40 seconds", says: "闷蒸三十到四十秒", role: .origin,
                                          name: "冲煮说明书")

    private static func read(_ answer: String, _ found: [VerifyAnswer.Page: VerifyReader.Found] = [shop: .there, manual: .there]) -> VerifyReader {
        .init(.read(answer), for: question, codes: question.codes, found: found, today: today)
    }

    // MARK: - 材料

    @Test("材料：先写今天几号；一句一段，下面写着撑着它的、反着说的、别处提到的，带谁、哪天、网址、原话、利害关系") func material() {
        var claims = Self.claims
        claims[1].elsewhere = [.init(item: "web/7", title: "滤杯怎么挑", author: "周末烘豆", day: "2026-10-01", url: "https://example.org/pick", text: "一只\n一百出头"),
                               .init(item: "file/8", title: "进货单", author: "", day: "2026-09-01 存下", url: "", text: "滤杯 60", local: true)]
        #expect(VerifyQuestion(Array(claims.dropFirst()), online: true, today: Self.today).material == """
            今天是 2026-12-23。

            S1 这款滤杯卖 129 元［数据］
            　C1 撑着它的：《小满的冲煮笔记》，小满，2026-11-02，亲历，https://example.org/notes/3：「滤杯 129 元」。利害关系：滤杯是自己店里卖的
            　别处提到的：《滤杯怎么挑》，周末烘豆，2026-10-01，https://example.org/pick：「一只 一百出头」
            S2 闷蒸要够一分钟［事实］
            　C2 撑着它的：《老周的冲煮笔记》，老周，2026-11-02，亲历，https://example.org/notes/4：「闷蒸一分钟再倒」
            　C3 反着说的：《小林的冲煮笔记》，小林，2026-11-02，亲历，https://example.org/notes/5：「闷蒸三十秒就够」
            """)
    }

    @Test("材料：上回查出来原来那句差在哪，跟在那一处后面；要写总评的列在末尾，带着前几问定好的几句") func materialMore() {
        var claim = Self.claims[2]
        (claim.supports[0].fault, claim.supports[0].note) = (.outdated, "现在的说明书改成\n三十秒了")
        var question = VerifyQuestion([claim], online: true, today: Self.today)
        #expect(!question.material.contains("总评"))
        question.review = .init(head: "《老周的冲煮笔记》，老周", settled: ["先冲湿滤纸［已证实］", "水温要 88 度［有误］有误：说反了"])
        #expect(question.material.hasSuffix("""
            　C1 撑着它的：《老周的冲煮笔记》，老周，2026-11-02，亲历，https://example.org/notes/4：「闷蒸一分钟再倒」。上回查证：已过时，现在的说明书改成 三十秒了
            　C2 反着说的：《小林的冲煮笔记》，小林，2026-11-02，亲历，https://example.org/notes/5：「闷蒸三十秒就够」

            # 总评
            要写总评的这条收藏：《老周的冲煮笔记》，老周
            这条收藏里前面定好的几句：
            - 先冲湿滤纸［已证实］
            - 水温要 88 度［有误］有误：说反了
            """), "\(question.material)")
        #expect(question.numbers.spoken("C1 没说清，S1 也是") == "「老周那条」没说清，「闷蒸要够一分钟」也是")
    }

    @Test("用户自己的文件撑着的单独问、不开上网，不写它的网址；能上网的那一问里没有他文件里的字；一问最多六句") func split() {
        let many = Self.claims + [Self.mine] + (0..<5).map { VerifyQuestion.Claim(key: .fresh(10 + $0), text: "编的第 \($0) 句", kind: .fact) }
        let asked = VerifyQuestion.split(many, online: true, today: Self.today)
        #expect(asked.map(\.online) == [true, true, false] && asked.map(\.claims.count) == [6, 2, 1])
        #expect(asked[0].codes == ["S1", "S2", "S3", "S4", "S5", "S6"] && asked[1].claims.first?.text == "编的第 3 句")
        #expect(!asked[0].material.contains("第 14 格") && asked[2].material.contains("第 14 格") && !asked[2].material.contains("https://"))
        let quiet = VerifyQuestion.split(many, online: false, today: Self.today)
        #expect(quiet.allSatisfy { !$0.online } && quiet.map(\.codes) == asked.map(\.codes) && quiet.map(\.material) == asked.map(\.material), "都不上网：分法一样")
    }

    // MARK: - 读回话

    @Test("写得好的那份：三句各是什么记号、为什么、查过哪一处的哪一页哪一句、原来那句差在哪、改成什么") func good() {
        let read = Self.read(Self.answer)
        #expect(read.must.isEmpty && read.lost.isEmpty && read.unchecked.isEmpty, "\(read.must) \(read.lost)")
        #expect(read.better.isEmpty, "\(read.better)")
        #expect(read.verdicts["S1"] == .init(mark: .confirmed, why: "两个互不相干的人都试出来了"))
        #expect(read.verdicts["S2"] == .init(mark: .confirmed, why: "官网的价目页就是这个价", checked: [
            .init(url: "https://example.org/shop", says: "滤杯（一只）129 元", quote: "滤杯（一只）129 元", on: Self.today, role: .origin, name: "滤杯官网")]))
        #expect(read.verdicts["S3"] == .init(mark: .wrong, why: "说明书写的是三十到四十秒", text: "闷蒸三十到四十秒就够", checked: [
            .init(url: "https://example.org/manual", says: "闷蒸三十到四十秒", quote: "Bloom for 30 to 40 seconds", on: Self.today, role: .origin, name: "冲煮说明书"),
        ], remarks: [.init(said: "c4", fault: .wrong, note: "说要一分钟，说明书写的是三四十秒")]))
    }

    @Test("写法松一点也认得：加粗、半角冒号、号后面又抄一遍那句话、几个网址写在一个「查过」下面、MD 链接、网址套着〔〕、原话里自己有引号和竖线") func loose() {
        let read = VerifyAnswer.read("""
            ```
            **S1** 水温从 88 度提到 92 度，酸味会轻
            **记号:** 已证实（两个人都这么说）
            - **为什么：** 〔两个人都试出来了〕
            查过：无
            改成：不用改
            ## S2：
            记号：没查
            为什么：没有上网的工具
            查过：
            - [价目页](https://example.org/shop_(new)) ｜“滤杯（一只）129 元”｜一只卖 129 元
            - <https://example.org/manual?a=1>|"Bloom | 30 to 40 seconds"
            查过：第三方：某某论坛｜https://example.org/faq｜「他说「先别急」，等一会儿」｜先等一会儿
            查过：〔原始出处〕｜〔说明书〕｜〔https://example.org/manual〕｜「先别急着倒水」
            查过：官网上写着 129 元
            原来那句：
            - C3 有遗漏：没说是一只的价
            - 〔C4〕、C5 〔已过时〕｜〔现在 139 元〕
            原来那句：C9 和官网的对得上
            原来那句：写得不清楚
            总评：**〔大体可信〕**｜价钱照官网的算
            ```
            """)
        let one = read.lines["S1"], two = read.lines["S2"]
        #expect(read.lines.count == 2 && one?.mark == .confirmed && one?.why == "两个人都试出来了" && one?.pages == [] && one?.garbled == [] && one?.text == nil)
        #expect(two?.mark == .unchecked && two?.why == "没有上网的工具" && two?.garbled == ["官网上写着 129 元"])
        #expect(two?.pages == [
            .init(url: "https://example.org/shop_(new)", quote: "滤杯（一只）129 元", says: "一只卖 129 元", name: "价目页"),
            .init(url: "https://example.org/manual?a=1", quote: "Bloom | 30 to 40 seconds"),
            .init(url: "https://example.org/faq", quote: "他说「先别急」，等一会儿", says: "先等一会儿", role: .third, name: "某某论坛"),
            .init(url: "https://example.org/manual", quote: "先别急着倒水", role: .origin, name: "说明书"),
        ])
        #expect(two?.remarks == [.init(places: ["C3"], fault: .missing, note: "没说是一只的价"), .init(places: ["C4", "C5"], fault: .outdated, note: "现在 139 元")])
        #expect(two?.blurred == ["写得不清楚"] && read.review == .init(text: "大体可信", why: "价钱照官网的算"))
        #expect(read.raw(["S1"]).hasPrefix("S1\n记号:** 已证实"), "退回去时带着它自己写的那一段")
    }

    @Test("叫什么：套在外面的括号去掉，名字自己带的那一对留着（防：旁边写着「某某文档（测的是旧版」，少半个括号）", arguments: [
        ("出处｜[冲煮手册](", "冲煮手册"), ("第三方｜（冲煮手册）｜", "冲煮手册"), ("出处（冲煮手册）｜", "冲煮手册"),
        ("第三方｜冲煮手册（测的是旧版）｜", "冲煮手册（测的是旧版）"), ("第三方：（小满）冲煮手册 (old)｜", "（小满）冲煮手册 (old)"),
        ("出处｜冲煮手册（旧版（2024 年））｜<", "冲煮手册（旧版（2024 年））"), ("〔出处〕冲煮手册｜", "冲煮手册"),
    ]) func called(_ before: String, _ name: String) {
        let page = VerifyAnswer.Page(before + "https://example.org/manual｜「先润一下」")
        #expect(page?.name == name && page?.role != nil, "\(before)")
    }

    @Test("收不了的说清差在哪", arguments: [
        (answer.swapping("S2\n", ""), "S2", "漏了 S2 这一段"),
        (answer.swapping("记号：有误", "记号：大概不对"), "S3", "「记号」写的是「大概不对」"),
        (answer.swapping("记号：有误\n", ""), "S3", "没写「记号」"),
        (answer.swapping("为什么：说明书写的是三十到四十秒\n", ""), "S3", "没写「为什么」"),
        (answer.swapping("改成：闷蒸三十到四十秒就够", ""), "S3", "要写「改成」"),
        (answer.swapping("查过：出处｜滤杯官网｜https://example.org/shop｜「滤杯（一只）129 元」\n", ""), "S2", "没有核得到的网页"),
        (answer.swapping("查过：出处｜冲煮说明书｜https://example.org/manual｜「Bloom for 30 to 40 seconds」｜闷蒸三十到四十秒\n", ""), "S3", "要有一个写得不一样的原始出处"),
        (answer.swapping("记号：已证实\n为什么：两个", "记号：有争议\n为什么：两个"), "S1", "另一边是谁说的没写"),
        (answer.swapping("记号：已证实\n为什么：官网", "记号：没查\n为什么：官网"), "S2", "写了没查，又给了查过的网页"),
    ] as [(String, String, String)]) func refused(answer: String, code: String, said: String) {
        let read = Self.read(answer)
        #expect(Array(read.must.keys) == [code] && read.must[code]?.contains { $0.contains(said) } == true, "\(read.must)")
        #expect(read.verdicts[code] == nil && read.verdicts.count == 2 && read.again.codes == [code])
    }

    @Test("已证实的凭据：两个互不相干的人、别处的出处、别人试过的都算；自己夸自己不算，光说一句「它就是原始出处」也不算") func evidence() {
        let bare = "S2\n记号：已证实\n为什么："
        #expect(Self.read(Self.answer).must.isEmpty, "S1 两个人都说，S2 查到官网")
        #expect(Self.read(bare + "店家自己的价目，就是原始出处").must["S2"]?.first?.contains("没有核得到的网页") == true)
        #expect(Self.read(bare + "小满自己说的").must["S2"]?.isEmpty == false)
        #expect(Self.read("S3\n记号：有争议\n为什么：两边都有人试过").must["S3"] == nil, "收藏里就有反着说的")
    }

    /// 一句话只有一条收藏撑着，查过的就写它自己那一页
    private static func ownPage(_ item: String, _ elsewhere: [VerifyQuestion.Elsewhere] = [], page: String = "https://example.org/notes/1",
                                role: String = "出处｜小林的发布帖") -> [String]? {
        var said = source("x/1", "小林", "这只壶十秒就能烧开")
        said.item = item
        let claim = VerifyQuestion.Claim(key: .fresh(0), text: "这只壶十秒就能烧开", kind: .data, supports: [said], elsewhere: elsewhere)
        let question = VerifyQuestion([claim], online: true, today: today)
        let answer = VerifyAnswer.read("S1\n记号：已证实\n为什么：他自己量的\n查过：\(role)｜\(page)｜「这只壶十秒就能烧开」")
        let found = Dictionary(uniqueKeysWithValues: answer.lines["S1"]!.pages.map { ($0, VerifyReader.Found.there) })
        return VerifyReader(answer, for: question, codes: ["S1"], found: found, today: today).must["S1"]
    }

    @Test("作者讲自己的东西：拿他自己发的那条作证，标不成已证实，退回去；收藏的就是官网、代码仓库的可以；同一个人的另一条也不算") func ownWord() {
        for post in ["x/1", "xhs/1", "douyin/1", "wechat/1", "reddit/1", "youtube/1", "bili/1", "ins/1"] {
            #expect(Self.ownPage(post)?.first?.contains("只有这么说的人自己发的那条") == true, "\(post)")
        }
        #expect(Self.ownPage("web/1") == nil && Self.ownPage("github/1") == nil)
        #expect(Self.ownPage("x/1", role: "第三方｜小林的发布帖")?.isEmpty == false, "写成第三方也一样")
        func other(_ author: String, _ item: String = "x/2") -> [VerifyQuestion.Elsewhere] {
            [.init(item: item, title: "又说一回", author: author, day: "2026-11-03", url: "https://example.org/notes/2", text: "这只壶十秒就能烧开")]
        }
        #expect(Self.ownPage("x/1", other("小林"), page: "https://example.org/notes/2")?.isEmpty == false)
        #expect(Self.ownPage("x/1", other("阿木"), page: "https://example.org/notes/2", role: "第三方｜阿木试过") == nil)
        #expect(Self.ownPage("x/1", other("小林", "web/2"), page: "https://example.org/notes/2") == nil, "他的官网，也收藏过")
    }

    @Test("原来那句差在哪：写的号不在这一句下面、没照样子写的退一回；标了有误没说是哪处错的，只有一处就是它；上回记着、这回没再说的去掉") func remarks() {
        let line = "原来那句：C4 有误｜说要一分钟，说明书写的是三四十秒"
        #expect(Self.read(Self.answer.swapping(line, "原来那句：C1 有误｜说错了")).lost["S3"] == ["「原来那句」写的 C1 不在这一句下面"])
        #expect(Self.read(Self.answer.swapping(line, "原来那句：说错了")).lost["S3"]?.first?.contains("要照「C1 有遗漏｜差在哪」写") == true)
        let both = Self.read(Self.answer.swapping(line, "原来那句：C4 有误｜说错了\n原来那句：C5 有遗漏｜S3 那句没说是哪种豆子"))
        #expect(both.verdicts["S3"]?.remarks == [.init(said: "c4", fault: .wrong, note: "说错了"),
                                                 .init(said: "c5", fault: .missing, note: "「闷蒸要够一分钟」那句没说是哪种豆子")])
        let silent = Self.read(Self.answer.swapping(line + "\n", ""))
        #expect(silent.verdicts["S3"]?.remarks == [.init(said: "c4", fault: .wrong, note: "说明书写的是三十到四十秒")] && silent.better["S3"]?.isEmpty == false)

        var old = Self.claims[2]
        (old.supports[0].fault, old.supports[0].note) = (.missing, "没说是哪种豆子")
        let question = VerifyQuestion([old], online: true, today: Self.today)
        let read = VerifyReader(.read("S1\n记号：有争议\n为什么：两边都有人试过"), for: question, codes: ["S1"], found: [:], today: Self.today)
        #expect(read.verdicts["S1"]?.remarks == [.init(said: "c4")])
    }

    @Test("一处都没核到的退回去，说清是没有这句话、打不开，还是太短；有一处核到就够；剩下的凭据够的，核不到也收") func lost() {
        let missing = Self.read(Self.answer, [Self.shop: .missing, Self.manual: .there])
        #expect(missing.lost["S2"]?.first?.contains("https://example.org/shop 那一页上没有「滤杯（一只）129 元」") == true && missing.verdicts["S2"] == nil)
        #expect(Self.read(Self.answer, [Self.manual: .there]).lost["S2"]?.first?.contains("打不开") == true)
        #expect(Self.read(Self.answer.swapping("滤杯（一只）129 元」", "129」")).lost["S2"]?.first?.contains("太短") == true)
        let two = Self.answer.replacingOccurrences(of: "查过：出处｜滤杯官网｜https://example.org/shop",
                                                   with: "查过：https://example.org/old｜「旧的价钱 99 元」\n查过：出处｜滤杯官网｜https://example.org/shop")
        let kept = Self.read(two)
        #expect(kept.lost.isEmpty && kept.verdicts["S2"]?.checked.map(\.url) == ["https://example.org/shop"])
        let enough = Self.read(Self.answer.swapping("试出来了\n", "试出来了\n查过：https://example.org/old｜「水温要高一点」\n"))
        #expect(enough.again.codes == ["S1"] && enough.verdicts["S1"]?.mark == .confirmed && enough.verdicts["S1"]?.checked == [])
    }

    @Test("话里露的号换成那一句；「改成」和原来一样的不算改；太长、写了「他」、外文没说意思的，不为它单独退") func wording() {
        let long = "他和 S3 的老周都试过，水温一提上去，酸味马上就轻了，前前后后一共冲了二十来杯，换了三种豆子，换了两个磨豆机，结果都一样，没有一杯是例外的"
        var foreign = Self.manual
        foreign.says = ""
        let read = Self.read(Self.answer.swapping("两个互不相干的人都试出来了", long + "\n改成：水温从88度提到92度，酸味会轻。")
            .swapping("」｜闷蒸三十到四十秒", "」"), [Self.shop: .there, foreign: .there])
        #expect(read.verdicts["S1"]?.why.hasPrefix("他和「闷蒸要够一分钟」的老周都试过") == true && read.verdicts["S1"]?.text == nil)
        #expect(read.again.codes.isEmpty && read.better["S1"]?.count == 3 && read.better["S3"]?.first?.contains("是外文") == true, "\(read.better)")
        let bare = Self.read(Self.answer.swapping("出处｜滤杯官网｜", ""), [.init(url: Self.shop.url, quote: Self.shop.quote): .there, Self.manual: .there])
        #expect(bare.again.codes.isEmpty && bare.better["S2"]?.first?.contains("是「出处」还是「第三方」") == true, "没写是哪种的也收")
    }

    // MARK: - 网页上有没有那句话

    @Test("找原话：标签、空白、标点、看不见的空字、脚注号、实体字都不挡；中间跳过的分开找；3.5 和 35 分得开") func words() {
        let page = PageWords(html: """
            <html><head><style>.a{color:red}</style><script>var a = "藏在脚本里的一句话"</script></head><body><!-- 注释里的不算 -->
            <p>价钱：<b>$35\u{200B}.99</b>/月[1]，<br>caf&eacute; 里 3.5&nbsp;折&#65292;&#x6C34;温九十二度。</p><p>先磨细，再说别的；最后把水倒完。</p></body></html>
            """)
        #expect(page.has(["$35.99/月", "café 里3.5折", "水温九十二度", "先磨细……把水倒完", "**先磨细**，再说[别的](https://example.org/x)", "藏在脚本里的一句话"])
            == [true, true, true, true, true, true])
        #expect(page.has(["35折", "注释里的不算", "把水倒完……先不磨", "……"]) == [false, false, false, false])
        let split = PageWords(html: "<body><span>$35</span><sup>.99</sup> 一个月，<b>v1.</b>2 版起</body>")
        #expect(split.has(["$35.99", "3599", "v1.2 版起"]) == [true, false, true], "价钱拆成两截写的")
        let source = PageWords(html: "每月 3 块，见[价目表](/price)。\n括号没收住的：[一](二，照旧算字。")
        #expect(source.has(["见[价目表](https://example.org/price)", "每月3块，见价目表", "[一](二，照旧算字", "见 /price"]) == [true, true, true, false],
                "网页的原文里写着短网址，抄下来的写全了")
    }

    @Test("正文写在脚本里的（打开了才画）：转义过一层、两层的字，写成实体字的标签，都找得到") func scripted() {
        let once = #""a":"\u6c34\u6e29\u3000\u4e5d\u5341\u4e8c\u5ea6""#, twice = #""b":"{\"c\":\"\\u5148\\u78e8\\u7ec6 \\ud83c\\udf75\"}""#
        let tagged = #""d":"&lt;p&gt;闷蒸<\/b>三十秒&lt;/p&gt;""#
        let page = PageWords(html: #"<html><body><div id="app"></div><script>window.data = {\#(once),\#(twice),\#(tagged)}</script></body></html>"#)
        #expect(page.has(["水温九十二度", "先磨细", "闷蒸三十秒", "闷蒸一分钟"]) == [true, true, true, false])
        #expect(page.blocked, "画出来的字几乎没有：没找到也不能说这一页没有")
    }

    @Test("验证页、登录页认得出，不当成「这一页没有这句」；正常的长文里提到验证码的不算") func walls() {
        #expect(PageWords(html: "<body>\(String(repeating: "请稍等一会儿。", count: 40))Just a moment... Verify you are human</body>").blocked)
        #expect(!PageWords(html: "<body>\(String(repeating: "讲讲验证码（captcha）是怎么来的。", count: 300))</body>").blocked)
        #expect(!PageWords(html: "<body>\(String(repeating: "一篇平常的文章，讲怎么冲咖啡。", count: 30))</body>").blocked)
    }

    @Test("打开网页：跟着跳转走，跳到本机、局域网的不跟；404、图片、验证页算打不开；老编码的读得出；一页只开一回") func opens() async throws {
        let long = String(repeating: "平常的一句话。", count: 60)
        var old = Data(#"<html><head><meta charset="gb2312"></head><body>"#.utf8)
        old.append(contentsOf: [0xCB, 0xAE, 0xCE, 0xC2, 0xBE, 0xC5, 0xCA, 0xAE, 0xB6, 0xFE, 0xB6, 0xC8])
        let site = try FakeWebsite.start([
            "/a": FakeWebsite.jump("/b"), "/b": FakeWebsite.jump("https://www.example.org/c"), "/c": FakeWebsite.html(long + "跳了两回才到"),
            "/home": FakeWebsite.jump("http://127.0.0.1:17861/v1/status"), "/lan": FakeWebsite.jump("http://192.168.1.1/admin"),
            "/loop": FakeWebsite.jump("/loop"), "/old": Response(status: 200, headers: [("Content-Type", "text/html")], body: old),
            "/picture": Response(status: 200, headers: [("Content-Type", "image/png")], body: Data([1, 2, 3])),
            "/wall": FakeWebsite.html(String(repeating: "请稍等。", count: 80) + "完成安全验证后继续"),
        ])
        defer { site.stop() }
        func page(_ path: String, _ quote: String) -> VerifyAnswer.Page { .init(url: "https://example.org\(path)", quote: quote) }
        let pages = [page("/a", "跳了两回才到"), page("/c", "平常的一句话"), page("/c", "没有的一句"), page("/home", "himind"), page("/lan", "路由器"),
                     page("/loop", "转圈"), page("/old", "水温九十二度"), page("/picture", "图里的字"), page("/wall", "要找的话"), page("/none", "没有这一页")]
        let found = await site.web.find(pages)
        #expect(pages.map { found[$0] } == [.there, .there, .missing, .closed, .closed, .closed, .there, .closed, .closed, .closed])
        #expect(site.asked.filter { $0 == "/c" }.count == 2, "/a 跳过去一回，/c 自己一回，两句一起找")
        #expect(!site.asked.contains("/v1/status") && !site.asked.contains("/admin"))
    }

    @Test("只开公开的网站", arguments: [
        ("https://example.org/a", true), ("http://example.org:80/a", true), ("https://example.org:8443/a", false), ("http://localhost/a", false),
        ("http://127.0.0.1:17861/a", false), ("http://192.168.1.1/", false), ("http://10.0.0.8/", false), ("http://nas.local/", false),
        ("https://name:word@example.org/", false), ("ftp://example.org/a", false), ("file:///etc/hosts", false),
    ]) func publicOnly(url: String, open: Bool) throws {
        #expect(WebQuotes.isPublic(try #require(URL(string: url))) == open)
    }

    // MARK: - 一问走完

    /// 照先后回几份编好的，记下每回问了什么
    actor Script {
        private var answers: [SettleAnswer]
        private(set) var asked: [(question: String, online: Bool)] = []

        init(_ answers: [String], opened: [String] = []) {
            self.answers = answers.map { .init(text: $0, model: "编的模型", online: true, searched: ["滤杯 价格"], opened: opened) }
        }

        func next(_ question: String, _ online: Bool) throws -> SettleAnswer {
            asked.append((question, online))
            guard !answers.isEmpty else { throw URLError(.cancelled) }
            return answers.removeFirst()
        }
    }

    static func site() throws -> FakeWebsite {
        let long = String(repeating: "平常的一句话。", count: 60)
        return try FakeWebsite.start(["/shop": FakeWebsite.html(long + "滤杯两只 220 元"), "/manual": FakeWebsite.html(long + "Bloom for 30 to 40 seconds.")])
    }

    private static func verify(_ answers: [String], _ question: VerifyQuestion = question, opened: [String] = []) async throws
        -> (result: Verifier.Result, asked: [(question: String, online: Bool)], opened: [String]) {
        let site = try site(), script = Script(answers, opened: opened)
        defer { site.stop() }
        let verifier = Verifier(ask: { try await script.next($0, $1) }, web: site.web, today: today)
        let result = try await verifier.verify(question)
        return (result, await script.asked, site.asked)
    }

    @Test("那一页上没有的话：只退那一句再问，带着它自己写的那段；别的句子头一回对的照收") func again() async throws {
        let second = "S2\n记号：单一来源\n为什么：只有店家自己写了这个价"
        let (result, asked, _) = try await Self.verify([Self.answer, second])
        #expect(asked.count == 2 && asked.allSatisfy(\.online))
        let again = asked[1].question
        #expect(again.contains("- S2：https://example.org/shop 那一页上没有「滤杯（一只）129 元」这句话") && again.contains("只交这几句：S2。"))
        #expect(again.contains("<上一回>\nS2\n记号：已证实\n") && !again.contains("S3\n记号：有误"))
        #expect(result.verdicts[.fresh(0)]?.mark == .confirmed && result.verdicts[.fresh(1)] == .init(mark: .single, why: "只有店家自己写了这个价"))
        #expect(result.verdicts[.old("s9")]?.text == "闷蒸三十到四十秒就够" && result.model == "编的模型" && result.searched.count == 2)
    }

    @Test("两回都不行：新来的照「仅某某一处来源」放，树上的老句子一个字不动；说没上网查的写明没查") func gaveUp() async throws {
        let (result, asked, _) = try await Self.verify(["S1\n记号：没查\n为什么：没有上网的工具", "S2\n记号：已证实\n为什么：应该没错"])
        #expect(asked.count == 2 && asked[1].question.contains("只交这几句：S2、S3。"))
        #expect(result.verdicts == [.fresh(0): .init(why: "仅小林一处来源，未上网查证"), .fresh(1): .init(why: "仅小满一处来源，未找到可核实的出处")])
    }

    @Test("我们打不开、它真打开过的那一页，信它；材料里就给了的那句原话，不用再去网上找") func trusted() async throws {
        let answer = """
            S1
            记号：已证实
            为什么：说明里写着
            查过：https://example.org/members/1｜「水温九十二度最合适」
            S2
            记号：单一来源
            为什么：只有店家自己写
            查过：出处｜小满那条｜https://www.example.org/notes/3/｜「滤杯 129 元」
            S3
            记号：有争议
            为什么：两边都有人试过
            """
        let (result, asked, opened) = try await Self.verify([answer], opened: ["http://example.org/members/1#top"])
        #expect(asked.count == 1 && opened == ["/members/1"])
        #expect(result.verdicts[.fresh(0)]?.checked.count == 1 && result.verdicts[.fresh(1)]?.checked.count == 1)
        #expect(result.verdicts[.old("s9")]?.mark == .disputed)
    }

    @Test("用户自己的文件：不给它上网，它写的网址也不替它打开") func ownFile() async throws {
        let question = VerifyQuestion([Self.mine], online: false, today: Self.today)
        let guess = "S1\n记号：已证实\n为什么：官网也这么写\n查过：https://example.org/shop?q=第14格｜「滤杯两只 220 元」"
        let (result, asked, opened) = try await Self.verify([guess, "S1\n记号：没查\n为什么：没有上网"], question)
        #expect(asked.map(\.online) == [false, false] && opened.isEmpty)
        #expect(result.verdicts == [.fresh(3): .init(mark: .single, why: "仅一处来源")])
    }

    // MARK: - 从资料库里取

    @Test("哪几句要查：新放上去的（观点不查）、带上来的那一格；老句子有人说得相反的、另一个人也这么说的；同一个人又说一遍的、用户自己定过的不查") func fromLibrary() async throws {
        let library = try await KnowledgeTreeTests.tree()
        let ground = try await library.withKnowledge { try $0.ground() }
        let capture = try FakeTweets.capture(FakeTweets.collect(root: "301", [FakeTweets.tweet("301", handle: "amu", name: "阿木", text: "磨细了反而更酸。水温提两三度味道更厚。")]))
        _ = try await library.collect(capture)
        let direction = try #require(try await library.knowledgeDirections().directions.first(where: \.settles))
        let claims: [Knowledge.Split.Claim] = [
            .init(text: "磨细了更酸", kind: .method, from: .lived, who: nil, quotes: ["磨细了反而更酸"]),
            .init(text: "水温提高一点味道更厚", kind: .method, from: .lived, who: nil, quotes: ["水温提两三度味道更厚"]),
            .init(text: "酸的才好喝", kind: .opinion, from: .lived, who: nil, quotes: ["磨细了反而更酸"]),
            .init(text: "水温差两三度就喝得出来", kind: .fact, from: .lived, who: nil, quotes: ["水温提两三度味道更厚"]),
        ]
        let entry = Knowledge.Split.Entry(title: "阿木试的几杯", summary: "磨细、水温", stake: "豆子是自己店里的", fields: [], body: "", media: nil, quotes: [], claims: claims)
        _ = try await library.storeSplit(.init(item: "x/301", textVersion: try await library.knowledgeText(of: "x/301").version, direction: direction.id,
                                               directionVersion: direction.version, model: "编的模型", entries: [entry], none: nil))
        let pending = try #require(try await library.knowledgePending(limit: 5).first), said = pending.claims
        let topic = ground.topics[0], cell = try #require(ground.cells.first?.said.first)
        let old = ground.claims.filter { claim in topic.facets.contains { $0.id == claim.facet } }
        var owned = ground.claims[3]
        owned.owned = true
        let spot = SettlePlan.Spot(topic: .there(topic.id), facet: topic.facets[0].name, id: topic.facets[0].id)
        var plan = SettlePlan()
        plan.fresh = [.init(said: said[2], entry: pending.entry, spot: spot), .init(said: said[3], entry: pending.entry, spot: spot),
                      .init(said: cell.said, entry: cell.entry, spot: spot)]
        plan.holds = [.init(claim: old[0], said: said[0], relation: .against), .init(claim: old[1], said: said[1], relation: .same),
                      .init(claim: owned, said: said[0], relation: .against)]
        let asked = try await library.claimsToVerify(plan, from: pending, on: ground, online: true)
        #expect(asked.map(\.key) == [.fresh(1), .fresh(2), .old(old[0].id), .old(old[1].id)])
        #expect(asked[0].supports.first?.line == "《磨细了反而更酸。水温提两三度味道更厚。》，阿木，2026-10-22，亲历，https://x.com/amu/status/301：「水温提两三度味道更厚」。利害关系：豆子是自己店里的")
        #expect(asked[1].supports.first?.item != "x/301" && asked[1].supports.first?.stake == nil, "带上来的那句是别的收藏的")
        #expect(asked[2].supports.count == 1 && asked[2].against.map(\.author) == ["阿木"])
        #expect(asked[3].supports.count == 2 && asked[3].against.isEmpty)

        // 不上网：新来的照旧问；老句子只问有人说反了的（标着有争议、有误的分不出更多，不问）、单一来源又来了另一个人的
        #expect(try await library.claimsToVerify(plan, from: pending, on: ground, online: false).map(\.key) == asked.map(\.key))
        for mark in [Knowledge.Mark.single, .confirmed, .disputed, .wrong] {
            for relation in [Knowledge.Relation.same, .adds, .against] {
                var claim = old[1], one = SettlePlan()
                claim.mark = mark
                one.holds = [.init(claim: claim, said: said[1], relation: relation)]
                let quiet = try await library.claimsToVerify(one, from: pending, on: ground, online: false)
                #expect(quiet.isEmpty == !(mark == .single || (mark == .confirmed && relation == .against)), "\(mark) \(relation)")
                #expect(quiet.allSatisfy { $0.mark == mark })
            }
        }

        // 同一个人又说一遍：没添新的来源
        var again = plan
        again.holds = [.init(claim: old[1], said: cell.said, relation: .same)]
        let same = try await library.knowledgeEntry(cell.entry)
        var from = pending
        (from.item, from.stake) = (same.item, nil)
        #expect(try await library.claimsToVerify(again, from: from, on: ground, online: true).allSatisfy { if case .fresh = $0.key { true } else { false } })
    }

    // MARK: - 「放哪」走完一问

    @Test("放哪：不对的退一回，说清错在哪；第二回还不行的整份放着；头一回只是不够好、第二回写坏了的照头一回") func placer() async throws {
        let pending = SettlePlaceTests.pending(SettlePlaceTests.said), good = SettlePlaceTests.answer
        let bad = good.swapping("同一句 S1", "同一句 S8"), poor = good.swapping("为什么：过了周末就没用了", "")
        func place(_ answers: [String]) async throws -> (plan: SettlePlan, asked: [(question: String, online: Bool)]) {
            let script = Script(answers)
            let plan = try await Placer(ask: { try await script.next($0, $1) }).place(pending, on: SettlePlaceTests.ground).plan
            return (plan, await script.asked)
        }
        let once = try await place([good]), twice = try await place([bad, good])
        #expect(once.asked.count == 1 && !once.asked[0].online && once.plan == twice.plan)
        #expect(twice.asked.count == 2 && twice.asked[1].question.contains("- 第 1 句写的 S8，材料里没有这个号"))
        let last = "5. \(SettlePlaceTests.said[4].prefix(8))\n归到："
        #expect(try await place([poor, last + "随便\n为什么：乱写"]).plan.rest.first { $0.op == .skip }?.why == "")
        // 只交要改的那一句就行；没点名的又改了一遍，照原来的
        let few = try await place([poor, bad.components(separatedBy: "\n").prefix(4).joined(separator: "\n") + "\n" + last + "不上树\n为什么：过了周末就没用了"])
        #expect(few.plan == once.plan && few.asked[1].question.contains("只交这几处：第 5 句，"), "\(few.asked[1].question.suffix(200))")
        await #expect(throws: Placer.Failure.self) { try await place([bad, bad]) }
    }
}
