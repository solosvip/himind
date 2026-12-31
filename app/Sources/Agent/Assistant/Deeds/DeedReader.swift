import Foundation
import Shared

/// 把单子上写的认成窗口那条路要的：名字、「x/123」换成内部编号。认不出来的说清楚差在哪、有哪几个能写。
struct DeedReader: Sendable {
    let library: Library, door: DeedDoor

    /// 单子上不归要收的几样管的键：哪一样操作、只看带哪几个字的、为什么
    static let own: Set<String> = ["act", "has", "why"]

    func fill(_ deed: Deed, _ one: JSONValue) async throws -> DeedFilled {
        guard case .object(let fields) = one else { throw Rejection.badRequest("要写成一个 JSON") }
        let known = Set(deed.needs.map(\.word)).union(Self.own)
        if let odd = fields.keys.filter({ !known.contains($0) }).min() {
            // 多半是挑错了一样：写「收藏原因」要加一个，该用的是「新建收藏原因」
            let beside = Deeds.beside(deed, taking: odd)
            throw Rejection.badRequest("「\(deed.name)」没有 \(odd) 这一格" + (beside.isEmpty ? "" : "。有这一格的是：\n\(beside.joined(separator: "\n"))\n别的格子都不收"))
        }
        var filled = DeedFilled()
        for need in deed.needs {
            let value = fields[need.word] ?? .null
            guard value != .null else {
                guard need.isMust else { continue }
                throw Rejection.badRequest("\(need.word) 要写\(need.note)")
            }
            let (found, said) = try await read(value, need, filled)
            filled.values[need.word] = found
            if case .array(let list) = found { filled.count = max(filled.count, list.count) }
            if let said, !said.isEmpty { filled.said.append(said) }
        }
        return filled
    }

    private func read(_ value: JSONValue, _ need: Deed.Need, _ filled: DeedFilled) async throws -> (JSONValue, said: String?) {
        func words() throws -> [String] {
            let names = AssistantOrder.names(value)
            guard !names.isEmpty else { throw Rejection.badRequest("\(need.word) 要写\(need.note)") }
            return names
        }
        switch need.kind {
        case .text:
            guard let text = AssistantOrder.text(value) else { throw Rejection.badRequest("\(need.word) 要写\(need.note)") }
            return (.string(text), "「\(text.count > 30 ? text.prefix(30) + "……" : text)」")
        case .number(let range):
            guard let number = value.int ?? value.string.flatMap({ Int64($0) }), range.contains(Int(clamping: number)) else {
                throw Rejection.badRequest("\(need.word) 要写 \(range.lowerBound)～\(range.upperBound) 的整数：\(need.note)")
            }
            return (.int(number), "\(number)")
        case .flag(let on, let off):
            guard let flag = AssistantOrder.bool(value) else { throw Rejection.badRequest("\(need.word) 要写 true 或 false：\(need.note)") }
            return (.bool(flag), flag ? on : off)
        case .one(let choices):
            let name = try words()[0]
            guard let one = choices.first(where: { $0.name.lowercased() == name.lowercased() || $0.value.string == name }) else {
                throw Rejection.badRequest("\(need.word) 只能写：\(choices.map(\.name).joined(separator: "、"))")
            }
            return (one.value, one.name)
        case .items(let keys, let trashed): return try await items(value, need, keys: keys, trashed: trashed)
        case .item:
            guard try words().count == 1 else { throw Rejection.badRequest("\(need.word) 一回只写一条") }
            let (found, said) = try await items(value, need, keys: false, trashed: false)
            return (found.array?.first ?? .null, said)
        case .source, .sources:
            var sources: [Source] = []
            for name in try words() { sources.append(try await library.asked(source: name)) }
            let ids = sources.map { JSONValue.string($0.id) }, said = sources.map(\.folder).joined(separator: "、")
            if case .source = need.kind { return (ids[0], said) }
            return (.array(ids), said)
        case .category, .categories:
            let found = try await library.deedCategories(try words()), ids = found.map { JSONValue.int($0.id) }, said = found.map { "「\($0.name)」" }.joined()
            if case .category = need.kind { return (ids[0], said) }
            return (.array(ids), said)
        case .prompt(let trashed), .prompts(let trashed):
            let found = try await library.deedPrompts(try words(), trashed: trashed), ids = found.map { JSONValue.int($0.id) }
            let said = found.count > 1 ? "\(found.count) 条提示词" : "「\(found[0].title)」"
            if case .prompt = need.kind { return (ids[0], said) }
            return (.array(ids), said)
        case .shelf:
            let shelf = try await library.promptShelf(try words()[0], beside: "")
            return (.int(shelf.id), "「\(shelf.path)」")
        case .listed(let listed): return try await self.listed(try words()[0], listed, need, filled)
        }
    }

    /// 点名的几条，或者照条件挑的
    private func items(_ value: JSONValue, _ need: Deed.Need, keys: Bool, trashed: Bool) async throws -> (JSONValue, said: String?) {
        var ids: [Int64]
        if value.isObject {
            var filter: AssistantOrder.Filter
            do throws(AssistantOrder.Unfit) { filter = try AssistantOrder.filter(value, need.word) } catch { throw Rejection.badRequest(error.why) }
            filter.trashed = trashed
            guard !filter.isEmpty else { throw Rejection.badRequest("\(need.word) 里要写照什么条件挑") }
            ids = try await library.picked(filter)
            guard !ids.isEmpty else { throw Rejection.badRequest("照这个条件一条都没有") }
        } else {
            let names = AssistantOrder.names(value)
            guard !names.isEmpty else { throw Rejection.badRequest("\(need.word) 要写\(need.note)：收藏的编号，像 x/123，或者照条件挑") }
            let missing: [String]
            (ids, missing) = try await library.named(names, trashed: trashed)
            guard missing.isEmpty else { throw Rejection.badRequest("没有这几条：\(missing.joined(separator: "、"))。\(Library.findFirst)") }
        }
        let first = try await library.lookup([ids[0]]).first
        let said = ids.count > 1 ? "\(ids.count) 条收藏" : first.map { "《\(KnowledgeStore.title($0.lead))》" }
        guard keys else { return (.array(ids.map(JSONValue.int)), said) }
        let named = try await library.deedKeys(ids)
        return (.array(named.map(JSONValue.string)), said)
    }

    private func listed(_ name: String, _ listed: Deed.Listed, _ need: Deed.Need, _ filled: DeedFilled) async throws -> (JSONValue, said: String?) {
        let reply = try await door.ask(.init(listed.road, query: listed.query(filled), listed.road.method == "POST" ? [:] : nil))
        let rows = reply[listed.list].array ?? [], asked = Self.plain(name)
        func called(_ row: JSONValue) -> [String] { listed.names.compactMap { row[$0].string ?? row[$0].int.map(String.init) } }
        func numbered(_ row: JSONValue) -> Bool { row[listed.value].string == name || row[listed.value].int.map { "\(listed.mark)\($0)" } == name }
        let same = rows.filter { row in called(row).contains { Self.plain($0) == asked } || numbered(row) }
        let hits = same.isEmpty ? rows.filter { row in called(row).contains { Self.plain($0).contains(asked) } } : same
        guard hits.count == 1, let value = Optional(hits[0][listed.value]), value != .null else {
            let shown = (hits.isEmpty ? rows : hits).prefix(30).compactMap { called($0).first }
            throw Rejection.badRequest(hits.isEmpty ? "没有「\(name)」。" + (shown.isEmpty ? "一个都没有" : "现有的：\(shown.joined(separator: "、"))")
                : "「\(name)」对得上好几个：\(shown.joined(separator: "、"))")
        }
        return (value, called(hits[0]).first.map { "「\($0)」" })
    }

    private static func plain(_ name: String) -> String { name.lowercased().filter { !$0.isWhitespace && !"@「」\"".contains($0) } }
}

extension Library {
    /// 照名字认分类：各套里都找，图片、GitHub 单独的也算
    func deedCategories(_ names: [String]) throws -> [CategoryAPI.Category] {
        let all = CategoryNames(try database.categories.all())
        return try names.map { name in
            let ids = ([nil] + CategoryAPI.own).compactMap { all.find(name, in: $0) }
            guard let id = ids.first, let one = all.all.first(where: { $0.id == id }) else { throw unknown(name, all) }
            guard ids.count == 1 else { throw Rejection.badRequest("「\(name)」有好几个，写全：\(ids.map(all.path).joined(separator: "、"))") }
            return one
        }
    }

    func deedPrompts(_ names: [String], trashed: Bool) throws -> [(id: Int64, title: String)] {
        let (ids, missing) = try promptsNamed(names, trashed: trashed)
        guard missing.isEmpty else { throw Rejection.badRequest(missing.joined(separator: "\n")) }
        return try ids.map { ($0, try promptNow($0)?.title ?? "") }
    }

    /// 编号换成「来源/编号」；没有平台编号的不在里面
    func deedKeys(_ ids: [Int64]) throws -> [String] {
        try lookup(ids).compactMap { item in item.sourceId.map { "\(item.source)/\($0)" } }
    }
}
