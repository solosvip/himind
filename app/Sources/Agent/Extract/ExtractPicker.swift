import Foundation

// 没说照哪个方向拆时替他挑（知识库第 02 张，别的 AI 把收藏拆进知识库时用）：开着的方向各问快速决策一道是非题，材料是全文开头一段。
// 没开快速决策、一回选了五条以上的，照默认勾。问的结果记着，同一批收藏再来不重问。
actor ExtractPicker {
    /// 做成一处开关：收藏的文字不该为这件事发出去时关掉它，勾方向就照默认勾
    static let asksModel = true
    static let most = 5
    private static let look = 4000

    /// checked 是 nil：没问出什么，照默认勾
    struct Answer: Sendable {
        var checked: [String]?
        var why: String?
    }

    struct Pick: Sendable {
        var answer: Answer?
        /// 还没想好
        var thinking = false
    }

    private let library: Library
    private let models: AIModelBook
    private var asked: Set<String> = []
    private var answers: [String: Answer] = [:]

    init(library: Library, models: AIModelBook) {
        self.library = library
        self.models = models
    }

    func pick(_ items: [Int64], _ directions: [Knowledge.Direction], wait: Bool) async -> Pick {
        guard Self.asksModel, items.count <= Self.most, !directions.isEmpty, let decider = try? await models.decider() else { return Pick() }
        let key = items.map(String.init).joined(separator: ",") + "|" + directions.map { $0.id + $0.when + ($0.whenNot ?? "") }.joined()
        if asked.insert(key).inserted {
            // 上回没问通的重问：把那份默认勾拿掉，这回等新的回话
            answers[key] = nil
            Task { await self.ask(key, items, directions, decider) }
        }
        if wait {
            for _ in 0..<200 where answers[key] == nil { try? await Task.sleep(for: .milliseconds(100)) }
        }
        guard let answer = answers[key] else { return Pick(thinking: true) }
        return Pick(answer: answer)
    }

    /// 几条一起的：哪一条说有，就勾上
    private func ask(_ key: String, _ items: [Int64], _ directions: [Knowledge.Direction], _ decider: any DecisionAsker) async {
        let questions = directions.map { direction in
            "这条内容里有这样的东西可以拆出来：\(direction.when)" + (direction.whenNot.map { "（这样的不算：\($0)）" } ?? "")
        }
        var chances = Array(repeating: 0.0, count: directions.count)
        for item in items {
            guard let source = try? await library.extractSource(item) else { continue }
            let start = String((source.head + "\n\n" + source.body).prefix(Self.look))
            guard case .success(let said) = await decider.decide(questions, about: start) else {
                // 没问通：这回照默认勾，下回打开再问
                answers[key] = Answer()
                asked.remove(key)
                return
            }
            for (at, chance) in said.enumerated() where at < chances.count { chances[at] = max(chances[at], chance ?? 0) }
        }
        let checked = zip(directions, chances).filter { $1 > 0.5 }.map(\.0)
        answers[key] = checked.isEmpty ? Answer() : Answer(checked: checked.map(\.id), why: checked.first?.when)
    }
}
