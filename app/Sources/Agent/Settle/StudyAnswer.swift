import Foundation

/// 读一份收藏，AI 交回来的那份 JSON（知识库第 15 张；说明书在 StudyGuide）。这里只管读出来，对不对归 StudyCheck。
struct StudyAnswer: Sendable, Equatable {
    /// 新开的一样东西
    struct Thing: Sendable, Equatable {
        var id: String
        var name: String
        var aliases: [String] = []
        var what = ""
        /// 归在哪下面：库里或这次的编号，或者几个字
        var under = ""
        /// 可能就是哪一样、凭什么这么觉得
        var maybe = ""
        var why = ""
    }

    struct More: Sendable, Equatable {
        var id: String
        var aliases: [String]
    }

    struct Join: Sendable, Equatable {
        var keep: String
        var gone: String
        var why = ""
    }

    /// 放在哪一页的哪一节，在那一页上怎么写
    struct Spot: Sendable, Equatable {
        var page: String
        var section = ""
        var label = ""
        var short = ""
        var event = ""
    }

    struct Said: Sendable, Equatable {
        var id: String
        var text: String
        var holds = "", since = "", until = "", who = ""
        /// 是不是个人看法、是不是整份留着的
        var opinion = false, whole = false
        var quote = ""
        var spots: [Spot] = []
    }

    enum How: String, Sendable, CaseIterable {
        case ended = "不算了", changed = "改成", wrong = "说错了", unsure = "说不准", same = "一样"
    }

    struct Turned: Sendable, Equatable {
        var id: String
        /// 「怎样」写的不是那几种的是 nil
        var how: How?
        var text = "", holds = "", from = "", by = "", who = "", quote = "", why = ""
        var spots: [Spot] = []
        /// 「从」写的是「照旧」：一直就是这样，只是话说得更准了，日子跟旧的那句
        var sameDays = false
        /// 跟着改的：旧句里写着它靠什么的那几个字
        var leans = ""
    }

    /// 一页开头那句「是什么」改成
    struct Head: Sendable, Equatable {
        var id: String
        var what: String
    }

    var things: [Thing] = []
    var aliases: [More] = []
    var joins: [Join] = []
    var claims: [Said] = []
    var turned: [Turned] = []
    var heads: [Head] = []

    var isEmpty: Bool { self == StudyAnswer() }

    init() {}

    /// 读不成是 nil：不是 JSON，或者那几样一样都没有
    init?(_ answer: String) {
        guard let from = answer.firstIndex(of: "{"), let to = answer.lastIndex(of: "}"), from < to,
              let json = MendedJSON.parse(String(answer[from...to])),
              ["东西", "补别名", "合并", "说法", "动旧的", "页头"].contains(where: { json[$0].array != nil }) else { return nil }
        func text(_ value: JSONValue) -> String { (value.string ?? value.int.map(String.init) ?? "").trimmingCharacters(in: .whitespacesAndNewlines) }
        func texts(_ value: JSONValue) -> [String] { (value.array ?? []).map(text).filter { !$0.isEmpty } }
        func yes(_ value: JSONValue) -> Bool { value == .bool(true) || value.string == "true" || value.string == "是" }
        func rows(_ name: String) -> [JSONValue] { (json[name].array ?? []).filter(\.isObject) }
        func spots(_ value: JSONValue) -> [Spot] {
            (value.array ?? []).map { one in
                // 只写了编号，没写成一格一格的
                guard one.isObject else { return Spot(page: text(one)) }
                return Spot(page: text(one["页"]), section: text(one["节"]), label: text(one["小名字"]), short: text(one["短句"]), event: text(one["时间线"]))
            }.filter { !$0.page.isEmpty }
        }
        things = rows("东西").map {
            .init(id: text($0["id"]), name: text($0["名"]), aliases: texts($0["别名"]), what: text($0["是什么"]), under: text($0["归在哪下面"]),
                  maybe: text($0["可能就是"]), why: text($0["凭什么"]))
        }
        aliases = rows("补别名").map { .init(id: text($0["id"]), aliases: texts($0["别名"])) }.filter { !$0.id.isEmpty && !$0.aliases.isEmpty }
        joins = rows("合并").map { .init(keep: text($0["留"]), gone: text($0["并进来"]), why: text($0["凭什么"])) }.filter { !$0.keep.isEmpty && !$0.gone.isEmpty }
        claims = rows("说法").map {
            .init(id: text($0["id"]), text: text($0["内容"]), holds: text($0["条件"]), since: text($0["从"]), until: text($0["到"]), who: text($0["谁说的"]),
                  opinion: yes($0["看法"]), whole: yes($0["整份"]), quote: text($0["原话"]), spots: spots($0["放在"]))
        }
        // 没编号的、两条编成一个号的，另编一个：退回去只要其中一条时，说得清是哪一条
        var known: Set<String> = [], next = 0
        let all = Set(claims.map(\.id))
        for index in claims.indices where claims[index].id.isEmpty || !known.insert(claims[index].id).inserted {
            repeat { next += 1 } while all.contains("a\(next)") || known.contains("a\(next)")
            claims[index].id = "a\(next)"
            known.insert(claims[index].id)
        }
        turned = rows("动旧的").map {
            .init(id: text($0["id"]), how: How(rawValue: text($0["怎样"])), text: text($0["内容"]), holds: text($0["条件"]), from: text($0["从"]),
                  by: text($0["凭"]), who: text($0["谁说的"]), quote: text($0["原话"]), why: text($0["为什么"]), spots: spots($0["放在"]),
                  sameDays: text($0["从"]).contains("照旧"), leans: text($0["靠着"]))
        }
        heads = rows("页头").map { .init(id: text($0["id"]), what: text($0["是什么"])) }.filter { !$0.id.isEmpty && !$0.what.isEmpty }
    }
}
