import Foundation
@testable import Agent

/// 假的模型（AI 写 GitHub 项目介绍的检查）：照提示词要的样子写一份合格的，写哪个项目、放哪个分类看这一问的材料；
/// 检查可以换掉哪几样、答成别的、说不通、一直不答。
final class IntroModel: AIAsker, @unchecked Sendable {
    enum Turn: Sendable {
        case usual
        /// 换掉这几样（写成 null 就是不写）
        case with([String: JSONValue])
        case says(String), fails(AIClient.Failure), hangs
        /// 等检查放开（holding）了再照常答
        case waits
        /// 等检查放开了再说不通
        case waitsToFail(AIClient.Failure)
    }

    struct Asked: Sendable {
        /// 「作者/名字」
        let project: String
        let rules: String
        let repository: JSONValue
        let categories: [JSONValue]
        let complaint: String?
    }

    let name: String
    private let lock = NSLock()
    private var questions: [Asked] = []
    private var turn: @Sendable (Asked, Int) -> Turn
    /// 放进名字叫这个的分类；nil 是拿不准
    private let into: String?
    var holding: Bool {
        get { lock.withLock { held } }
        set { lock.withLock { held = newValue } }
    }
    private var held = false

    /// turn 拿到的是哪一问、第几问
    init(name: String = "假的模型", into: String? = "AI 与智能工具", _ turn: @escaping @Sendable (Asked, Int) -> Turn = { _, _ in .usual }) {
        self.name = name
        self.into = into
        self.turn = turn
    }

    var asked: [Asked] { lock.withLock { questions } }
    /// 问过哪几个项目，照先后（只写名字）
    var projects: [String] { asked.map { $0.project.split(separator: "/").last.map(String.init) ?? "" } }
    func now(_ turn: @escaping @Sendable (Asked, Int) -> Turn) { lock.withLock { self.turn = turn } }

    func ask(_ messages: [AIClient.Message]) async -> Result<String, AIClient.Failure> {
        guard messages.count >= 2, let input = try? JSONValue.parse(Data(messages[1].content.utf8)) else { return .success("看不懂这一问") }
        let one = Asked(project: input["repository"]["fullName"].string ?? "", rules: messages[0].content, repository: input["repository"],
                        categories: input["categories"].array ?? [], complaint: messages.count > 2 ? messages[2].content : nil)
        let turn = lock.withLock {
            questions.append(one)
            return self.turn(one, questions.count)
        }
        switch turn {
        case .usual: return .success(answer(one))
        case .with(let changes): return .success(answer(one, changes))
        case .says(let text): return .success(text)
        case .fails(let failure): return .failure(failure)
        case .waits:
            while holding, !Task.isCancelled { try? await Task.sleep(for: .milliseconds(20)) }
            return .success(answer(one))
        case .waitsToFail(let failure):
            while holding, !Task.isCancelled { try? await Task.sleep(for: .milliseconds(20)) }
            return .failure(failure)
        case .hangs:
            try? await Task.sleep(for: .seconds(600))
            return .failure(AIClient.Failure(message: "停下了"))
        }
    }

    private func answer(_ one: Asked, _ changes: [String: JSONValue] = [:]) -> String {
        let place = one.categories.first { $0["path"].string == into }?["id"] ?? .null
        return String(decoding: (try? Self.whole.merging(["categoryId": place]) { $1 }.merging(changes) { $1 }.encoded()) ?? Data(), as: UTF8.self)
    }

    /// 一份合格的
    static let whole: [String: JSONValue] = [
        "oneLine": .string("一句命令开关桌上那盏编出来的台灯"),
        "detailedSummary": .string("装好以后在终端里打一句命令，台灯就亮了。它还能把几盏灯编成一组，离开桌子时一起关掉。"),
        "capabilities": list(["一句命令开灯", "几盏灯编成一组"]), "scenarios": list(["半夜写代码，不想起身", "离开桌子时一起关掉"]),
        "usage": .object(["forms": list(["命令行"]), "selfHost": .bool(false), "needsKey": .bool(true)]),
        "aliases": list(["台灯遥控器", "关灯用的"]), "usageTags": list(["生活兴趣", "开发工具"]), "techTags": list(["Swift"]),
    ]

    static func list(_ texts: [String]) -> JSONValue { .array(texts.map(JSONValue.string)) }
}

private extension [String: JSONValue] {
    func encoded() throws -> Data { try JSONValue.object(self).encoded() }
}
