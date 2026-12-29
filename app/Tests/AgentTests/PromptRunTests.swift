import Foundation
import Shared
import Synchronization
import Testing
@testable import Agent

/// 把一条收藏从头问到尾（提示词第 01 张，PromptRun）：长的分几回、正好断在一条中间、比一块还长、回话写不下、对不上再问一回、停了接着问。内容全是编的。
@Suite struct PromptRunTests {
    typealias Model = PromptModel
    typealias Pick = PromptModel.Pick

    /// 一篇长文：count 条，每条三行、大约 size 个字，前面各有一行说明
    static func long(_ count: Int, size: Int = 900) throws -> (text: PromptText, prompts: [String]) {
        let prompts = (1...count).map { n in ["第\(n)条的开头，", "第\(n)条的中间" + String(repeating: "纸船漂过木桌，", count: size / 7), "第\(n)条的结尾。"].joined(separator: "\n") }
        let body = prompts.enumerated().map { "说明 \($0 + 1)：下面这条拿去用\n\n" + $1 }.joined(separator: "\n\n")
        return (try PromptTextTests.file("一百条.md", body + "\n\n讲完了"), prompts)
    }

    /// 从头问到尾；回结果，和一路上记下的几回
    static func run(_ text: PromptText, _ model: Model, from saved: PromptRun.Progress? = nil) async throws
        -> (outcome: PromptRun.Outcome, kept: [PromptRun.Progress]) {
        let kept = Mutex<[PromptRun.Progress]>([])
        let outcome = try await PromptRun(text: text, head: "来源：编的", categories: PromptAnswerTests.categories).go(model, from: saved) { progress in
            kept.withLock { $0.append(progress) }
        }
        return (outcome, kept.withLock { $0 })
    }

    static func done(_ outcome: PromptRun.Outcome) -> PromptRun.Progress? { if case .done(let progress) = outcome { progress } else { nil } }
    static func unfit(_ outcome: PromptRun.Outcome) -> String? { if case .unfit(let why) = outcome { why } else { nil } }

    @Test("三万多字的分几回问：正好断在一条中间的，下一回从它的头上接着问；一条不少、一条不重，先后照原文") func blocks() async throws {
        let (text, prompts) = try Self.long(40)
        let model = Model { _, _ in .picks(prompts.map { Pick($0) }) }
        let result = try await Self.run(text, model)
        #expect(Self.done(result.outcome)?.found.map(\.text) == prompts)
        #expect((3...4).contains(model.asked.count) && result.kept.count == model.asked.count, "问了 \(model.asked.count) 回")
        #expect(model.asked[0].question.contains("太长，先给前面一块") && model.asked.last!.question.contains("这是最后一块"))
        #expect(model.asked.allSatisfy { $0.text.count < 20_000 })
        // 后面几块一条都没有：前面圈出来了，就不留「没有」的话
        let half = Model { _, nth in nth == 1 ? .picks(prompts.map { Pick($0) }) : .none("这一块只讲了思路") }
        let some = Self.done(try await Self.run(text, half).outcome)
        #expect(some?.found.isEmpty == false && some?.none == nil)
    }

    @Test("先画图、隔了两三万字才写怎么拿去做片子的：后一块认得前面圈过的画图提示词，合成一套；说成没有的那一条不算") func across() async throws {
        let ship = "一只纸船停在窗台上，水彩，暖色调", lamp = "一盏灯立在木桌上，水彩，暖色调"
        let film = "镜头从窗台推向木桌，纸船慢慢漂过去，灯亮起来", talk = (1...60).map { "第 \($0) 天：" + String(repeating: "今天又改了一遍，", count: 60) }
        let text = try PromptTextTests.file("怎么做一支片子.md", (["先画两张图", ship, lamp] + talk + ["再拿它们做成片子", film]).joined(separator: "\n\n"))
        let model = Model { asked, _ in
            // 照给它看的那张单子答：灯写在第几，就回第几；多报一个单子上没有的
            let listed = asked.question.components(separatedBy: "\n").filter { $0.hasPrefix("前") && $0.contains("｜") }
            let used = listed.first { $0.contains("桌上的灯") }?.components(separatedBy: "｜")[0]
            return .picks([Pick(ship, title: "窗台上的纸船"), Pick(lamp, title: "桌上的灯"),
                           Pick(film, kind: "video", title: "纸船漂向灯", more: ["uses": .array([used ?? "", "前9"].map(JSONValue.string))])])
        }
        let found = Self.done(try await Self.run(text, model).outcome)?.found ?? []
        #expect(model.asked.count > 1 && found.map(\.text) == [ship, lamp, film], "问了 \(model.asked.count) 回")
        #expect(!model.asked[0].question.contains("前面已经圈出来的") && model.asked.last!.question.contains("前1｜窗台上的纸船\n前2｜桌上的灯"))
        #expect(PromptFinding.steps(found) == [[], [], [1]])
    }

    @Test("一条比一块还长的（整份规则文件）：给大的再问，不切成两条") func huge() async throws {
        let rules = "规则从这里开始\n" + (1...30).map { "第 \($0) 条规则：" + String(repeating: "写清楚一点，", count: 160) }.joined(separator: "\n") + "\n规则到这里为止"
        let text = try PromptTextTests.file("规则.md", "这一份是我自己在用的\n\n\(rules)\n\n另外送一条\n\n一只纸船停在窗台上，暖色调")
        let model = Model(Pick(rules, kind: "text", category: "写作"), Pick("一只纸船停在窗台上，暖色调"))
        let result = try await Self.run(text, model)
        #expect(Self.done(result.outcome)?.found.map(\.text) == [rules, "一只纸船停在窗台上，暖色调"])
        #expect(model.asked.count <= 5, "问了 \(model.asked.count) 回")
    }

    @Test("一块里条数太多、回话写不下：给小的再问，一条不少") func shorter() async throws {
        let (text, prompts) = try Self.long(20)
        let model = Model { asked, _ in asked.text.count > 9_000 ? .fails(.init(message: "回复过长", reach: .shorter)) : .picks(prompts.map { Pick($0) }) }
        let result = try await Self.run(text, model)
        #expect(Self.done(result.outcome)?.found.map(\.text) == prompts)
        // 再小也写不下：不没完没了地问
        let never = Model { _, _ in .fails(.init(message: "回复过长", reach: .shorter)) }
        guard case .failed(let failure) = try await Self.run(text, never).outcome else {
            Issue.record("该算没成")
            return
        }
        #expect(failure.reach == .shorter && never.asked.count == 4)
    }

    @Test("对不上的告诉它哪里不对、再问一回：第二回对了就算；还有对不上的，留下好的、写明漏了几条；一条都对不上的不算") func asksAgain() async throws {
        let text = try PromptAnswerTests.text()
        let good = Pick("一只纸船停在窗台上，水彩，暖色调", category: "插画", title: "窗台上的纸船")
        let wrong = Pick("一只纸船停在窗台上，水彩，暖色调", category: "插画", title: "换了字", more: ["parts": .array([Model.mark(2, "一只木船停在", 2, "[颜色]色调")])])
        let fixed = Pick("一只纸船漂在木桌上，水彩，[颜色]色调", category: "插画", title: "换了字")

        let once = Model { asked, _ in .picks([good, asked.complaint == nil ? wrong : fixed]) }
        let first = try await Self.run(text, once)
        #expect(once.asked.map(\.complaint) == [nil, """
            你上一次报的有几处不对：
            - 第 2 条「换了字」：第 2 行里找不到「一只木船停在」，要照抄那一行里的字

            把这几处改对，别的照旧，重新返回完整的对象。
            """])
        #expect(Self.done(first.outcome)?.found.map(\.title) == ["窗台上的纸船", "换了字"] && Self.done(first.outcome)?.missed == 0)

        let never = Model(good, wrong)
        let second = Self.done(try await Self.run(text, never).outcome)
        #expect(never.asked.count == 2 && second?.found.map(\.title) == ["窗台上的纸船"] && second?.missed == 1)

        #expect(Self.unfit(try await Self.run(text, Model(wrong)).outcome) == "找到 1 条，但没能和原文对上")
        #expect(Self.unfit(try await Self.run(text, Model { _, _ in .says("这里面有三条提示词。") }).outcome) == "返回的不是完整的 JSON 对象")
    }

    @Test("问到一半停了：原文没变就从记着的那儿接着问，变了从头来；一个字都没有的不问") func resumes() async throws {
        let (text, prompts) = try Self.long(40)
        let model = Model { _, _ in .picks(prompts.map { Pick($0) }) }
        let kept = try await Self.run(text, model).kept
        let again = Model { _, _ in .picks(prompts.map { Pick($0) }) }
        let rest = try await Self.run(text, again, from: kept[0])
        #expect(Self.done(rest.outcome)?.found.map(\.text) == prompts && again.asked.count == model.asked.count - 1)

        let changed = try PromptTextTests.file("一百条.md", "一只纸船停在窗台上，暖色调")
        let anew = Model(Pick("一只纸船停在窗台上，暖色调"))
        #expect(Self.done(try await Self.run(changed, anew, from: kept[0]).outcome)?.found.map(\.text) == ["一只纸船停在窗台上，暖色调"])

        let empty = Model(Pick("一只纸船"))
        let nothing = try await Self.run(PromptText(rows: [.note("〔图 1〕")], media: []), empty)
        #expect(Self.done(nothing.outcome)?.found.isEmpty == true && empty.asked.isEmpty)
    }

    @Test("第一回圈得都准、只差别的几样，再问那回不通：用第一回的") func keepsFirst() async throws {
        let text = try PromptAnswerTests.text(), pick = Pick("一只纸船停在窗台上，水彩，暖色调", category: "没有的分类")
        let model = Model { _, nth in nth == 1 ? .picks([pick]) : .fails(.init(message: "太频繁了", temporary: .busy)) }
        #expect(Self.done(try await Self.run(text, model).outcome)?.found.map(\.category) == ["其他"])
    }
}
