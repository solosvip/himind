import Foundation
import Shared

// 阅读状态和标星的接口（Shared 的 MarkAPI，第 1 段第 12 张工单）：网页经外框转过来，外框是本机程序、不带 Origin。
// 和列表那几条一样，带 Origin 的一律不收：插件只收件、查蓝勾，改不了读过、星标。
// 写错了回 400，原话写清楚哪里不对。
struct MarkRoutes: Sendable {
    let library: Library

    func handle(_ request: Request) async -> Response {
        guard request.origin == nil else { return .rejected("这个接口只给 himind 窗口用", status: 403) }
        do {
            switch (request.method, request.path) {
            case ("POST", MarkAPI.mark): return .encoded(try await library.mark(try Self.mark(request.body)))
            case ("GET", MarkAPI.tallies): return .encoded(try await library.tallies())
            case (_, let path) where MarkAPI.paths.contains(path): return .rejected("\(path) 不收 \(request.method)", status: 405)
            default: return .rejected("没有这个接口：\(request.path)", status: 404)
            }
        } catch let rejection as Rejection {
            return .rejected(rejection.message, status: rejection.status)
        } catch {
            AgentLog.write("\(request.method) \(request.path) 出错：\(error)")
            return .rejected("标记时出错，详细信息已记录在后台日志中", status: 500)
        }
    }

    /// 正文：ids 是 1～maxIds 个收藏的编号，read、starred、withheld 至少写一样，quiet 可写（不记撤销）；多写了别的、类型不对都拒收（免得写错了名字以为标上了）
    private static func mark(_ body: Data) throws(Rejection) -> MarkAPI.Mark {
        guard let value = try? JSONValue.parse(body), case .object(let fields) = value else { throw .badRequest("要标的不是合法的 JSON") }
        let known: Set<String> = ["ids", "read", "starred", "withheld", "quiet"]
        if let unknown = fields.keys.sorted().first(where: { !known.contains($0) }) { throw .badRequest("不认识的标记：\(unknown)") }
        let message = "ids 要 1～\(MarkAPI.maxIds) 个收藏的编号"
        guard case .array(let list)? = fields["ids"], (1...MarkAPI.maxIds).contains(list.count) else { throw .badRequest(message) }
        var ids: [Int64] = []
        for one in list {
            guard let number = one.int, number > 0 else { throw .badRequest(message) }
            ids.append(number)
        }
        func flag(_ name: String) throws(Rejection) -> Bool? {
            guard let field = fields[name] else { return nil }
            guard case .bool(let value) = field else { throw .badRequest("\(name) 要写 true 或 false") }
            return value
        }
        let mark = MarkAPI.Mark(ids: ids, read: try flag("read"), starred: try flag("starred"), withheld: try flag("withheld"),
                                quiet: try flag("quiet"))
        guard mark.read != nil || mark.starred != nil || mark.withheld != nil else { throw .badRequest("read、starred、withheld 至少写一样") }
        return mark
    }
}
