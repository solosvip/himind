import Foundation
import Shared

/// 窗口里点得到的一件事，助手替他点（docs/adr/0031）：叫什么、收什么、走窗口的哪条路。
/// 事情怎么做只写在窗口那条路上，这里只把他说的话拼成一样的请求。
struct Deed: Sendable {
    /// 动手以前先看一眼：拼请求、问问现在是什么样
    typealias Calls = @Sendable (DeedFilled, DeedDoor) async throws -> [DeedCall]

    let name: String
    /// 做什么、什么时候用，写给模型看的一句
    let about: String
    let road: Road
    var needs: [Need] = []
    /// 还会走的路：先看一眼、接着要的
    var also: [Road] = []
    /// 每回都一样的几格
    var fixed: [String: JSONValue] = [:]
    var weight = Weight.act
    /// 有的时候才要他点头：回为什么，不用的回 nil
    var asks: (@Sendable (DeedFilled, DeedDoor) async throws -> String?)?
    /// 请求怎么拼；不写就是把收的几样照各自的键写进去
    var calls: Calls?
    /// 怎么退回去：动手以前算好。回话里带着撤销编号的不用写
    var back: Calls?
    /// 回话里本来会去掉、这一样要留下的；列出来的每一项只留哪几格
    var keeps: Set<String> = [], only: Set<String> = []
    /// 这一格是网址：只认他写过、给模型看过的，也能写网页的编号（AssistantWeb.link）
    var link: String?
    /// 一回收得下几条；多的分几回叫。整份一起交的写 nil
    var most: Int? = MarkAPI.maxIds

    enum Weight: Equatable, Sendable {
        /// 只看，什么都不动
        case look
        /// 说了就做：撤得回去，或者再说一句就改回来
        case act
        /// 先备好，他点了才做：写着为什么要他点
        case ask(String)
    }

    struct Road: Hashable, Sendable {
        let method: String, path: String
        static func get(_ path: String) -> Road { .init(method: "GET", path: path) }
        static func post(_ path: String) -> Road { .init(method: "POST", path: path) }
        static func put(_ path: String) -> Road { .init(method: "PUT", path: path) }
    }

    /// 要收的一样
    struct Need: Sendable {
        let word: String, kind: Kind
        let note: String
        var isMust = true
        /// 交过去叫什么；不写和 word 一样
        var field: String?
        /// 一条一回地叫：那条路一次只收一条
        var isEach = false

        var maybe: Need { with { $0.isMust = false } }
        var each: Need { with { $0.isEach = true } }
        func named(_ field: String) -> Need { with { $0.field = field } }
        private func with(_ change: (inout Need) -> Void) -> Need {
            var one = self
            change(&one)
            return one
        }
    }

    enum Kind: Sendable {
        case text
        case number(ClosedRange<Int>)
        /// 开的时候、关的时候标题里各写什么；空的不写
        case flag(on: String, off: String)
        /// 几样里挑一样：怎么说 → 交过去写什么
        case one([Choice])
        /// 收藏：交过去是编号；keys 是写成「来源/编号」的。trashed 是只认废纸篓里的
        case items(keys: Bool = false, trashed: Bool = false)
        case item
        case source, sources
        case category, categories
        /// 提示词；trashed 是连废纸篓里的
        case prompt(trashed: Bool = false), prompts(trashed: Bool = false)
        /// 提示词的分类「图片 › 风景」
        case shelf
        /// 从窗口也在看的一份名单里照名字认
        case listed(Listed)
    }

    struct Choice: Sendable {
        let name: String, value: JSONValue
        init(_ name: String, _ value: JSONValue) { (self.name, self.value) = (name, value) }
        init(_ name: String, _ value: String) { self.init(name, .string(value)) }
    }

    /// 名单在哪条路的回话里、哪几格是名字、交过去写哪一格
    struct Listed: Sendable {
        let road: Road, list: String
        var names = ["name"], value = "id"
        /// 他也会写成编号的：r12 的 r
        var mark = ""
        /// 问名单时要带的：从已经认好的几样里拿
        var query: @Sendable (DeedFilled) -> [String: String] = { _ in [:] }
    }
}

extension Deed.Need {
    static func text(_ word: String, _ note: String) -> Self { .init(word: word, kind: .text, note: note) }
    static func number(_ word: String, _ range: ClosedRange<Int>, _ note: String) -> Self { .init(word: word, kind: .number(range), note: note) }
    static func flag(_ word: String, _ note: String, on: String = "打开", off: String = "关闭") -> Self {
        .init(word: word, kind: .flag(on: on, off: off), note: note)
    }
    static func one(_ word: String, _ note: String, _ choices: [Deed.Choice]) -> Self { .init(word: word, kind: .one(choices), note: note) }
    static func items(_ note: String) -> Self { .init(word: "ids", kind: .items(), note: note) }
    static func keys(_ note: String) -> Self { .init(word: "ids", kind: .items(keys: true), note: note, field: "keys") }
    static func binned(_ note: String) -> Self { .init(word: "ids", kind: .items(trashed: true), note: note) }
    static func item(_ note: String) -> Self { .init(word: "id", kind: .item, note: note) }
    static func source(_ note: String) -> Self { .init(word: "source", kind: .source, note: note) }
    static func sources(_ word: String, _ note: String) -> Self { .init(word: word, kind: .sources, note: note) }
    static func category(_ word: String, _ note: String) -> Self { .init(word: word, kind: .category, note: note) }
    static func prompt(_ note: String) -> Self { .init(word: "id", kind: .prompt(), note: note) }
    static func listed(_ word: String, _ note: String, _ listed: Deed.Listed) -> Self { .init(word: word, kind: .listed(listed), note: note) }
}

/// 走一条路要写的：拼好了存得下来，等他点了再叫
struct DeedCall: Codable, Equatable, Sendable {
    var method: String, path: String
    var query: [String: String] = [:]
    var body: JSONValue?

    init(_ road: Deed.Road, query: [String: String] = [:], _ body: [String: JSONValue]? = nil) {
        (method, path, self.query, self.body) = (road.method, road.path, query, body.map(JSONValue.object))
    }
}

/// 照他说的认好了的几样
struct DeedFilled: Sendable {
    /// 照 Need.word
    var values: [String: JSONValue] = [:]
    /// 写进标题里的，照先后
    var said: [String] = []
    /// 点名了几条
    var count = 0

    subscript(word: String) -> JSONValue { values[word] ?? .null }
    func text(_ word: String) -> String? { self[word].string }
    func on(_ word: String) -> Bool { self[word] == .bool(true) }
    func ids(_ word: String = "ids") -> [Int64] { (self[word].array ?? [self[word]]).compactMap(\.int) }

    func title(_ name: String) -> String { said.isEmpty ? name : "\(name)：\(said.joined(separator: "、"))" }

    /// 照登记的那几样拼：GET 写在问号后面，别的写进正文；一条一回的各拼一份
    func calls(_ deed: Deed) -> [DeedCall] {
        var fields = deed.fixed, each: (field: String, values: [JSONValue])?
        for need in deed.needs {
            guard let value = values[need.word], value != .null else { continue }
            let field = need.field ?? need.word
            if need.isEach, let list = value.array { each = (field, list) } else { fields[field] = value }
        }
        guard deed.road.method != "GET" else {
            return [.init(deed.road, query: fields.compactMapValues { $0.string ?? $0.int.map(String.init) })]
        }
        guard let each else {
            guard let most = deed.most, let long = deed.needs.first(where: { (values[$0.word]?.array?.count ?? 0) > most }),
                let all = values[long.word]?.array else {
                return [.init(deed.road, fields)]
            }
            return stride(from: 0, to: all.count, by: most).map { from in
                .init(deed.road, fields.merging([long.field ?? long.word: .array(Array(all[from..<min(from + most, all.count)]))]) { $1 })
            }
        }
        return each.values.map { one in .init(deed.road, fields.merging([each.field: one]) { $1 }) }
    }
}
