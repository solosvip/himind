import Foundation
@testable import Agent

/// 假的模型（圈提示词的检查，提示词第 01 张）：检查告诉它要圈哪几段字，它照真模型那样在编了号的原文里找到它们在第几行，
/// 只回行号和头尾几个字，一个整段都不回。也可以答成别的、说不通、一直不答。
final class PromptModel: AIAsker, @unchecked Sendable {
    /// 要圈的一条。parts 照原文写，几行的写几行、断成几截的写几截；没写的照合格的填，more 换掉其中几样
    struct Pick: Sendable {
        var parts: [String]
        var kind = "image"
        var category = "其他"
        var title = "编的一条"
        var more: [String: JSONValue] = [:]

        init(_ parts: String..., kind: String = "image", category: String = "其他", title: String = "编的一条", more: [String: JSONValue] = [:]) {
            (self.parts, self.kind, self.category, self.title, self.more) = (parts, kind, category, title, more)
        }
    }

    enum Turn: Sendable {
        /// 圈这几条；这一问给它看的原文里没有的那几条不报
        case picks([Pick])
        /// 一条都没有，为什么
        case none(String)
        case says(String), fails(AIClient.Failure), hangs
        /// 等检查放开（holding）了再圈
        case waits([Pick])
    }

    struct Asked: Sendable {
        let rules: String
        /// 来源、作者、分类表、编了号的原文
        let question: String
        /// 再问那一回：说它哪里不对
        let complaint: String?

        /// 编了号的原文
        var text: String { question.components(separatedBy: "\n# 原文").last ?? "" }
    }

    let name: String
    private let lock = NSLock()
    private var questions: [Asked] = []
    private var turn: @Sendable (Asked, Int) -> Turn
    private var held = false
    var holding: Bool {
        get { lock.withLock { held } }
        set { lock.withLock { held = newValue } }
    }

    /// turn 拿到的是哪一问、第几问
    init(name: String = "假的模型", _ turn: @escaping @Sendable (Asked, Int) -> Turn) {
        self.name = name
        self.turn = turn
    }

    convenience init(name: String = "假的模型", _ picks: Pick...) { self.init(name: name) { _, _ in .picks(picks) } }

    var asked: [Asked] { lock.withLock { questions } }
    func now(_ turn: @escaping @Sendable (Asked, Int) -> Turn) { lock.withLock { self.turn = turn } }
    func now(_ picks: Pick...) { now { _, _ in .picks(picks) } }

    func ask(_ messages: [AIClient.Message]) async -> Result<String, AIClient.Failure> {
        guard messages.count >= 2 else { return .success("看不懂这一问") }
        let one = Asked(rules: messages[0].content, question: messages[1].content, complaint: messages.count > 2 ? messages[2].content : nil)
        let turn = lock.withLock {
            questions.append(one)
            return self.turn(one, questions.count)
        }
        switch turn {
        case .picks(let picks): return .success(Self.answer(picks, in: one.text))
        case .none(let why): return .success(Self.json(["prompts": .array([]), "none": .string(why)]))
        case .says(let text): return .success(text)
        case .fails(let failure): return .failure(failure)
        case .waits(let picks):
            while holding, !Task.isCancelled { try? await Task.sleep(for: .milliseconds(20)) }
            return .success(Self.answer(picks, in: one.text))
        case .hangs:
            try? await Task.sleep(for: .seconds(600))
            return .failure(AIClient.Failure(message: "停下了"))
        }
    }

    // MARK: - 照真模型那样报

    static func answer(_ picks: [Pick], in text: String) -> String {
        let lines = numbered(text)
        let found = picks.compactMap { pick -> JSONValue? in
            let parts = pick.parts.compactMap { place($0, in: lines) }
            guard parts.count == pick.parts.count else { return nil }
            let plain: [String: JSONValue] = [
                "kind": .string(pick.kind), "category": .string(pick.category), "title": .string(pick.title),
                "line": .string(["text": "替你做编出来的那件事。", "web": "编出来的一样东西。"][pick.kind] ?? ""), "parts": .array(parts), "other": .array([]),
                "model": .string(""), "said": .string(""), "images": .array([]), "videos": .array([]), "references": .array([]), "refs": .int(0),
                "slots": .array([]), "uses": .array([]), "segments": pick.kind == "video" ? beats(pick.parts) : .array([]),
            ]
            return .object(plain.merging(pick.more) { $1 })
        }
        return json(["prompts": .array(found), "none": .string("")])
    }

    /// 「12｜这一行的字」读成行号和字
    static func numbered(_ text: String) -> [(number: Int, text: String)] {
        text.components(separatedBy: "\n").compactMap { line in
            guard let match = line.prefixMatch(of: /(\d+)｜/), let number = Int(match.output.1) else { return nil }
            return (number, String(line[match.range.upperBound...]))
        }
    }

    /// 这一截在第几行到第几行：开头那行里有它的头一行，往后数到有它末一行的那行，中间空着的行不看。
    /// 这一块里只露出前半截的，照要求圈到最后一行；只露出后半截的，从头一行圈起
    static func place(_ part: String, in lines: [(number: Int, text: String)]) -> JSONValue? {
        let wanted = part.components(separatedBy: "\n").filter { !$0.isEmpty }
        guard let first = wanted.first, let last = wanted.last, let top = lines.first, let bottom = lines.last else { return nil }
        let start = lines.firstIndex { $0.text.contains(first) }, end = lines[(start ?? 0)...].firstIndex { $0.text.contains(last) }
        guard start != nil || end != nil else { return nil }
        let head = start.map { (lines[$0].number, String(first.prefix(12))) } ?? (top.number, String(top.text.prefix(12)))
        let tail = end.map { (lines[$0].number, String(last.suffix(12))) } ?? (bottom.number, String(bottom.text.suffix(12)))
        return mark(head.0, head.1, tail.0, tail.1)
    }

    static func mark(_ from: Int, _ start: String, _ to: Int, _ end: String) -> JSONValue {
        .object(["from": .int(Int64(from)), "start": .string(start), "to": .int(Int64(to)), "end": .string(end)])
    }

    static func json(_ fields: [String: JSONValue]) -> String { String(decoding: (try? JSONValue.object(fields).encoded()) ?? Data(), as: UTF8.self) }
    static func numbers(_ numbers: Int...) -> JSONValue { .array(numbers.map { .int(Int64($0)) }) }
    static func words(_ words: String...) -> JSONValue { .array(words.map(JSONValue.string)) }
    /// 字里写着一段接一段的，照真模型那样一段段标出来
    static func beats(_ parts: [String]) -> JSONValue {
        let text = parts.joined(separator: "\n\n"), scalars = Array(text.unicodeScalars)
        return .array(PromptBeats.read(text).enumerated().map { index, beat in
            var head = String.UnicodeScalarView()
            head.append(contentsOf: scalars[beat.at...].prefix { $0 != "\n" }.prefix(12))
            return beatOf(beat.from, beat.to, String(head), index)
        })
    }

    private static func beatOf(_ from: Double, _ to: Double, _ start: String, _ index: Int) -> JSONValue {
        .object(["from": .double(from), "to": .double(to), "start": .string(start), "line": .string("编的第 \(index + 1) 段")])
    }

    /// 时间段：几秒到几秒、开头几个字；在演什么写「编的第几段」
    static func segments(_ list: (Double, Double, String)...) -> JSONValue {
        .array(list.enumerated().map { beatOf($1.0, $1.1, $1.2, $0) })
    }
}
