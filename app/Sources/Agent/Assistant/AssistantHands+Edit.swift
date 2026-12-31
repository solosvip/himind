import Foundation
import Shared

// 单子里改东西的那几样（助手第 07、08 张）：叫资料库改（Library+EditOrders、+KnowledgeOrders、+PromptOrders），改了哪几处写成字交回去。写错了名字、编号的，说哪里不对让它再写。
extension AssistantHands {
    /// 头一回就交给它的。带着标注的：那几条各讲什么、有哪些分类；没写别的话的不用先找一遍
    func look(for line: AssistantRecords.Line, most: Int) async -> (text: String, did: [Did]) {
        guard !line.notes.isEmpty else { return await look(for: line.said, at: line.place, most: most) }
        let found = line.said.isEmpty ? nil : await look(for: line.said, most: most)
        do {
            let text = Self.wrapped([try await library.notesForReader(line.notes)] + (await proofs(line.notes))), did = Did(kind: .read, what: "标注")
            return ([text, found?.text].compactMap(\.self).joined(separator: "\n\n"), [did] + (found?.did ?? []))
        } catch {
            AgentLog.write("助手：标注的几条没读出来：\(error)")
            return found ?? ("", [])
        }
    }

    func edit(_ step: Step, by: Library.EditBy?) async -> (String, Did) {
        do {
            switch step {
            case .list(let filter):
                let (text, ids) = try await library.listed(filter)
                let keys = try await library.lookup(ids).compactMap { item in item.sourceId.map { "\(item.source)/\($0)" } }
                return (text, .init(kind: .search, what: "收藏", seen: await seen(keys)))
            case .categories: return (try await library.listedCategories() + "\n\n" + library.listedPromptCategories(), .init(kind: .search, what: "分类"))
            case .undo(let one): return (try await library.edit(one, by: by), .init(kind: .change, what: "b\(one.batch)", seen: await seen(["b\(one.batch)"])))
            case .change(let one): return try await changed(by) { try await library.edit(one, by: $0) }
            case .category(let one): return try await changed(by) { try await library.edit(one, by: $0) }
            case .claims(let one): return try await changed(by) { try await library.edit(one, by: $0) }
            case .page(let one): return try await changed(by) { try await library.edit(one, by: $0) }
            case .prompts(let one): return try await changed(by) { try await library.edit(one, by: $0) }
            case .search, .web, .read, .tree, .how, .act, .back, .go: return ("", .init(kind: .think))
            }
        } catch let rejection as Rejection { return ("没有改成：" + rejection.message, .init(kind: .change)) } catch {
            AgentLog.write("助手：照单子改的时候出错：\(error)")
            return ("没有改成：himind 出错了，详细信息已记录在后台日志中", .init(kind: .change))
        }
    }

    private func changed(_ by: Library.EditBy?, _ change: (Library.EditBy) async throws -> String) async throws -> (String, Did) {
        guard let by else { throw Rejection.badRequest("这时候不能改") }
        let text = try await change(by), batch = try await library.edits(by: by.line)
        return (text, .init(kind: .change, what: batch?.title, seen: await seen(batch.map { ["b\($0.id)"] } ?? [])))
    }
}
