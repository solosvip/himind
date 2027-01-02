import Foundation
import Shared
import Synchronization
@testable import Agent

/// 聊着整理时的假模型和编的几条收藏（知识库第 42 张）：认得出 himind 问的是哪一步，照写好的回，没写的照下面这一份。
/// 讲的是在阳台上种番茄：头一条是点开的那条，第二条和它说法相反，第三条是英文，第四条不相干。
enum KeepModel {
    /// 问的是哪一步：说看法、接他的话、对原话、没对上的再要一回；平常说话是 talk
    enum Step: Hashable, Sendable { case open, follow, prove, again, talk }

    static func step(_ asked: String) -> Step? {
        let marks: [(String, Step)] = [("这几行没有对上：", .again), ("这一页要存进去了。", .prove), ("先看他这句回的是什么。", .follow), ("你读完，跟他说说：", .open)]
        return asked.hasPrefix("刚才交的") ? nil : marks.first { asked.contains($0.0) }?.1 ?? .talk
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
        ("9902", "laozhou", "老周", "番茄侧枝不用急着打。留两根主秆，结的果子多一半，就是个头小一点。盆倒是越大越好，三十厘米打底。"),
        ("9903", "mina", "Mina", "Water tomatoes in the morning, never at night. Wet leaves overnight invite blight."),
        ("9904", "xiaotang", "小唐", "搬家时书装小箱，衣服装大箱，箱子外面写清是哪间屋的。"),
    ]

    /// 收好这几条、建两个分类（种菜 1、吃的 2），头一条在「种菜」里
    static func desk(_ model: AssistantDesk.Listener, _ answers: [Step: [String]] = [:]) async throws -> AssistantDesk {
        plays(model, answers)
        let desk = try await AssistantDesk.start(model), library = desk.agent.agent.library
        for (id, handle, name, text) in tweets {
            _ = try await library.collect(try FakeTweets.capture(FakeTweets.collect(root: id, [FakeTweets.tweet(id, handle: handle, name: name, text: text)])))
            desk.clock.advance(seconds: 60)
        }
        for name in ["种菜", "吃的"] { _ = try await library.createCategory(name) }
        _ = try await library.file(.init(ids: [1], category: 1, add: true))
        return desk
    }

    // MARK: - 平常怎么回

    static let view = "讲阳台上怎么种番茄，要紧的是盆够大[1]。\n\n> 写成一页\n> 盆多大算大"
    static let more = "三十厘米起[1]，再小根伸不开。\n\n> 写成一页"

    private static func usual(_ step: Step, _ asked: String) -> String {
        switch step {
        case .open: view
        case .follow: said(in: asked).contains("写") ? page([pot, water, sun], handy: list) : more
        case .prove: prove(asked)
        case .again: #"{"行":[]}"#
        case .talk: "好。"
        }
    }

    /// 接着聊的那一问里，他这一句说的是什么
    static func said(in asked: String) -> String {
        let last = asked.components(separatedBy: "----- 他回 -----\n").last ?? ""
        return last.components(separatedBy: "\n\n先看他这句").first ?? ""
    }

    static let pot = "花盆：口径 30 厘米起[1]", water = "什么时候浇：早上浇，晚上不浇[2]", sun = "朝哪边：朝南，晒得到太阳[补]"
    static let list = "## 每天看一眼\n\n照着勾：\n\n```\n〔今天〕土面干了没有\n```"

    static func page(_ rows: [String], title: String = "阳台种番茄", line: String = "盆要大，侧枝早点打。", handy: String = "") -> String {
        "# \(title)\n\n\(line)\n\n## 怎么种\n\n" + rows.map { "- " + $0 }.joined(separator: "\n") + "\n\n" + handy
    }

    /// 这几个名字的行，原话是哪一句、中文意思
    private static let quotes = [
        "花盆": ("花盆口径三十厘米起", ""), "什么时候浇": ("Water tomatoes in the morning, never at night", "早上给番茄浇水，晚上绝不浇"), "打侧枝": ("苗长到三十厘米就打掉侧枝", ""),
    ]

    /// 照它列出来的几行抄原话，放在「种菜」下面，换掉的各说一句为什么
    static func prove(_ asked: String) -> String {
        let rows = asked.matches(of: /(?m)^([0-9]+)\. ([^：\n]+)：.*?((?:\[[0-9]+\])+)$/).map { one in
            let (quote, sense) = quotes[String(one.output.2)] ?? ("", "")
            return row(Int(one.output.1) ?? 0, one.output.3.matches(of: /[0-9]+/).map { (Int($0.output) ?? 0, quote, sense) })
        }
        let swaps = (0..<asked.matches(of: /(?m)^[0-9]+\. 原来：/).count).map { #"{"号":\#($0 + 1),"为什么":"早上浇更稳"}"# }
        return proof(rows, swaps: swaps)
    }

    static func row(_ number: Int, _ cites: [(Int, String, String)], more: String = "") -> String {
        let cites = cites.map { #"{"条":\#($0.0),"原话":"\#($0.1)","全":true,"谁":"","意思":"\#($0.2)"}"# }.joined(separator: ",")
        return #"{"号":\#(number),"类":"做法",\#(more)"出处":[\#(cites)]}"#
    }

    static func proof(_ rows: [String], swaps: [String] = []) -> String {
        #"{"行":[\#(rows.joined(separator: ","))],"换掉":[\#(swaps.joined(separator: ","))],"放在":"种菜","图":[]}"#
    }
}

extension AssistantDesk {
    /// 点「存到知识库」，等它说完看法
    func keep(_ items: [Int64], into topic: String? = nil) async throws -> API.Line {
        var body: [String: JSONValue] = ["items": .array(items.map { .int($0) })]
        body["topic"] = topic.map(JSONValue.string)
        let line: API.Line = try Self.read(try await post(AssistantKeepAPI.keep, body))
        await agent.agent.assistant.idle()
        return try await self.line(line.id)
    }
}
