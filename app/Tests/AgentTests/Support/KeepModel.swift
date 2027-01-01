import Foundation
import Shared
import Synchronization
@testable import Agent

/// 一起整理时的假模型和编的几条收藏（知识库第 42 张）：认得出 himind 问的是哪一步，照写好的回，没写的照下面这一份。
/// 讲的是在阳台上种番茄：头一条是点开的那条，第二条和它说法相反，第三条是英文，第四条不相干。
enum KeepModel {
    /// 问的是哪一步：替他想、看找到的、补进旧页、写一页、没对上的重写、分清他另写的话；平常说话是 talk
    enum Step: Hashable, Sendable { case think, relate, add, write, redo, note, talk }

    static func step(_ asked: String) -> Step? {
        let marks: [(String, Step)] = [
            ("himind 拿原文核对过", .redo), ("在底下另写了一段话", .note), ("他以后可能做的几件事：", .relate), ("他的知识树上有这一页，要把下面几条收藏补进去", .add),
            ("写知识库里的一页，给他以后做这件事的时候用", .write), ("往知识库里已经有的一页里补东西", .write), ("他点了「存到知识库」。先读", .think),
        ]
        return asked.hasPrefix("刚才交的不能用") ? nil : marks.first { asked.contains($0.0) }?.1 ?? .talk
    }

    /// 一步一步照着回：写了几份的一份一份用，最后一份一直用；叫它重新交的，算上一步再来一回
    static func plays(_ model: AssistantDesk.Listener, _ answers: [Step: [String]] = [:]) {
        let left = Mutex((answers: answers, last: Step.talk))
        model.answer = { asked in
            .success(left.withLock { left in
                let step = step(asked) ?? left.last
                left.last = step
                guard let own = left.answers[step], let first = own.first else { return usual(step, asked) }
                if own.count > 1 { left.answers[step] = Array(own.dropFirst()) }
                return first
            })
        }
    }

    static let tweets = [
        ("9901", "ahe", "阿禾", "阳台种番茄，花盆口径三十厘米起，小了根伸不开。苗长到三十厘米就打掉侧枝，只留一根主秆。土面干了再浇，一次浇透。"),
        ("9902", "laozhou", "老周", "番茄侧枝不用急着打。留两根主秆，结的果子多一半，就是个头小一点。"),
        ("9903", "mina", "Mina", "Water tomatoes in the morning, never at night. Wet leaves overnight invite blight."),
        ("9904", "xiaotang", "小唐", "搬家时书装小箱，衣服装大箱，箱子外面写清是哪间屋的。"),
    ]

    /// 收好这几条、建两个分类（种菜 1、吃的 2），头一条 AI 放在了「吃的」里、标着「写作参考」
    static func desk(_ model: AssistantDesk.Listener, _ answers: [Step: [String]] = [:]) async throws -> AssistantDesk {
        plays(model, answers)
        let desk = try await AssistantDesk.start(model), library = desk.agent.agent.library
        for (id, handle, name, text) in tweets {
            _ = try await library.collect(try FakeTweets.capture(FakeTweets.collect(root: id, [FakeTweets.tweet(id, handle: handle, name: name, text: text)])))
            desk.clock.advance(seconds: 60)
        }
        for name in ["种菜", "吃的"] { _ = try await library.createCategory(name) }
        try desk.agent.sql("INSERT INTO item_categories (category_id, item_id, added_at) VALUES (2, 1, '2026-11-10T01:00:00.000Z')")
        try desk.agent.sql("INSERT INTO ai_filings (category_id, item_id, model, filed_at) VALUES (2, 1, '甲', '2026-11-10T01:00:00.000Z')")
        try desk.agent.sql("INSERT INTO item_reasons (reason_id, item_id, added_at) SELECT id, 1, '2026-11-10T01:00:00.000Z' FROM reasons WHERE name = '写作参考'")
        return desk
    }

    // MARK: - 平常怎么回

    static func usual(_ step: Step, _ asked: String) -> String {
        switch step {
        case .think: think
        case .relate: asked.contains("- own「") ? other : relate
        case .add: add
        case .write: asked.contains("往知识库里已经有的一页里补东西") ? more : asked.contains("这一页叫「讲种菜」") ? teach : write
        case .redo: #"{"改":[]}"#
        case .note: #"{"想法":"","吩咐":""}"#
        case .talk: "好。"
        }
    }

    static func cite(_ id: String, _ quote: String, _ sense: String = "") -> String { #"[{"编号":"x/\#(id)","原话":"\#(quote)","意思":"\#(sense)"}]"# }
    static func row(_ name: String, _ text: String, _ cites: String, kind: String = "做法", derived: Bool = false) -> String {
        #"{"名":"\#(name)","句":"\#(text)","类":"\#(kind)","出处":\#(cites),"联想":\#(derived)}"#
    }

    /// 想到两件事，推荐头一件；分类从「吃的」换到「种菜」，原因换成「照着做」
    static let think = """
        {"内容":"一份在阳台上种番茄的做法，讲花盆、打侧枝和浇水。","原因":["照着做"],"换原因":"讲的是怎么种","猜":"","凭据":[],"凭据讲的":"",\
        "分类":["种菜"],"换分类":"讲种，不讲吃","用处":[\
        {"事":"在阳台上种番茄","写成":"做法","写什么":"花盆多大、侧枝怎么打、怎么浇水","推荐":true,"找":["番茄","tomatoes"]},\
        {"事":"教新手种菜","写成":"例子","写什么":"一条讲清一件事","推荐":false,"找":["种菜"]}],"不用写":""}
        """

    static let relate = """
        {"用处":[{"号":"u1","收藏":[{"编号":"x/9902","关系":"相反","说":"留两根主秆"},{"编号":"x/9903","关系":"补充","说":"早上浇，晚上不浇"}],\
        "还缺":["番茄要不要授粉"],"页名":"阳台种番茄","接到":"","放在":"种菜"},\
        {"号":"u2","收藏":[{"编号":"x/9903","关系":"不大","说":"没讲怎么教人"}],"还缺":[],"页名":"讲种菜","接到":"","放在":"编出来的主干"}]}
        """

    /// 他另说的一件事：在收藏里又找了一回
    static let other = """
        {"用处":[{"号":"own","收藏":[{"编号":"x/9902","关系":"补充","说":"果子多、个头小"}],"还缺":[],"页名":"番茄留几根主秆","接到":"","放在":"种菜"}]}
        """

    static let add = """
        {"内容":"多讲了什么时候浇水。","收藏":[{"编号":"x/9903","关系":"补充","说":"早上浇，晚上不浇"},{"编号":"x/9902","关系":"相反","说":"侧枝不打"}],\
        "还缺":["番茄要不要授粉"],"不用写":""}
        """

    static let pot = row("花盆", "口径 30 厘米起", cite("9901", "花盆口径三十厘米起"))
    static let water = row("什么时候浇", "早上浇，晚上不浇", cite("9903", "Water tomatoes in the morning, never at night", "早上给番茄浇水，晚上绝不浇"))
    static let clash = """
        {"哪件事":"侧枝打不打","两边":[{"说":"早打","谁":"阿禾","句":"苗长到 30 厘米就打掉，只留一根主秆","出处":\(cite("9901", "苗长到三十厘米就打掉侧枝，只留一根主秆"))},\
        {"说":"留两根","谁":"老周","句":"留两根主秆，果子多、个头小","出处":\(cite("9902", "留两根主秆，结的果子多一半"))}],"怎么选":"要果子多留两根，要个头大留一根"}
        """
    static let write = page(rows: [pot, water], clash: clash, handy: #"{"题目":"每天看一眼","说明":"照着勾","正文":"〔今天〕土面干了没有"}"#)
    static let teach = page("从一样菜讲起。", rows: [row("只讲番茄", "不讲别的菜，只讲番茄怎么种", cite("9901", "阳台种番茄，花盆口径三十厘米起"), kind: "观点")])

    static func page(_ line: String = "盆要大，侧枝早打，土干了再浇透。", rows: [String], clash: String = "", table: String = "", handy: String = "{}",
                     shots: String = "", left: String = "", olds: String = "") -> String {
        let sections = rows.enumerated().map { #"{"节":"第\#($0.offset + 1)步","行":[\#($0.element)]}"# }.joined(separator: ",")
        return #"{"一句":"\#(line)","节":[\#(sections)],"相反":[\#(clash)],"表":[\#(table)],"拿去用":\#(handy),"原图":[\#(shots)],"没写进来":[\#(left)],"旧的":[\#(olds)]}"#
    }

    /// 补进旧页：只添一句新的
    static let more = page("", rows: [water])

    // MARK: - 窗口那一头

    /// 一屏刚摆出来的样子：胶囊照标着的，收藏照勾着的，要做的事一件都没点
    static func start(_ form: AssistantFormAPI.Form) -> [String: [String]] {
        form.blocks.reduce(into: [:]) { picks, block in
            switch block.kind {
            case .labels: picks[block.id] = ((block.labels ?? []) + (block.others ?? [])).filter(\.on).map(\.id)
            case .items: picks[block.id] = (block.items ?? []).filter(\.on).map(\.id)
            case .choices: picks[block.id] = []
            case .gaps, .pages: break
            }
        }
    }
}

extension AssistantDesk {
    /// 点「存到知识库」，等它摆出一屏
    func keep(_ items: [Int64], into topic: String? = nil) async throws -> API.Line {
        var body: [String: JSONValue] = ["items": .array(items.map { .int($0) })]
        body["topic"] = topic.map(JSONValue.string)
        return try await finished(try await post(AssistantFormAPI.keep, body))
    }

    /// 交出去，等它写完。change 改几块点了哪几样，改了的都算他自己动过的
    func fill(_ form: AssistantFormAPI.Form, _ change: [String: [String]] = [:], text: String = "") async throws -> API.Line {
        try await finished(try await handed(form, change, text: text))
    }

    func handed(_ form: AssistantFormAPI.Form, _ change: [String: [String]] = [:], text: String = "") async throws -> TestAgent.Reply {
        let picks = KeepModel.start(form).merging(change) { _, mine in mine }
        let touched = change.flatMap { block, ids in (ids.isEmpty ? [""] : ids).map { "\(block)/\($0)" } }
        return try await post(AssistantFormAPI.fill, [
            "id": .int(form.id), "picks": .object(picks.mapValues { .array($0.map(JSONValue.string)) }), "touched": .array(touched.map(JSONValue.string)),
            "text": .string(text),
        ])
    }

    private func finished(_ reply: TestAgent.Reply) async throws -> API.Line {
        let line: API.Line = try Self.read(reply)
        await agent.agent.assistant.idle()
        return try await self.line(line.id)
    }
}
