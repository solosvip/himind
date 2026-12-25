import Foundation
import Shared

// 废纸篓和撤销的接口（Shared 的 TrashAPI，第 1 段第 15 张工单）：网页经外框转过来，外框是本机程序、不带 Origin。
// 带 Origin 的一律不收：插件只收件、查蓝勾，删不了东西、撤不了。
// 正文写错了回 400；这一步撤过了、太早记不住了回 410；撤的时候分类名字被占了回 409；原话都写清楚。
struct TrashRoutes: Sendable {
    let library: Library
    let downloads: Downloads
    let slow: SlowDownloads

    func handle(_ request: Request) async -> Response {
        guard request.origin == nil else { return .rejected("这个接口只给 himind 窗口用", status: 403) }
        do {
            switch (request.method, request.path) {
            case ("POST", TrashAPI.trash): return .encoded(try await library.trash(try Self.trash(request.body)))
            case ("POST", TrashAPI.archive): return .encoded(try await library.archive(try Self.archive(request.body)))
            case ("POST", TrashAPI.purge): return .encoded(try await library.purge(try Self.purge(request.body)))
            case ("POST", TrashAPI.undo):
                let fields = try RequestBody.fields(request.body, known: ["undo"])
                guard let undo = fields["undo"]?.int, undo > 0 else { throw Rejection.badRequest("undo 要撤销编号") }
                let undone = try await library.undo(TrashAPI.Undo(undo: undo))
                // 撤的是单独删除（下载与导出第 02 张）：缩略图要重做，原来排着的接着下
                await downloads.kick()
                await slow.kick()
                return .encoded(undone)
            case (_, let path) where TrashAPI.paths.contains(path): return .rejected("\(path) 不收 \(request.method)", status: 405)
            default: return .rejected("没有这个接口：\(request.path)", status: 404)
            }
        } catch let rejection as Rejection {
            return .rejected(rejection.message, status: rejection.status)
        } catch let problem as TagRecords.Problem {
            return .rejected(problem.message, status: problem.status)
        } catch let problem as ItemCategories.Problem {
            return .rejected(problem.message, status: problem.status)
        } catch {
            AgentLog.write("\(request.method) \(request.path) 出错：\(error)")
            return .rejected("删除或撤销时出错，详细信息已记录在后台日志中", status: 500)
        }
    }

    // MARK: - 读正文（多写了别的、类型不对都拒收，免得写错了名字以为删上了）

    private static func ids(_ value: JSONValue?) throws(Rejection) -> [Int64] {
        let message = "ids 要 1～\(TrashAPI.maxIds) 个收藏的编号"
        guard case .array(let list)? = value, (1...TrashAPI.maxIds).contains(list.count) else { throw .badRequest(message) }
        var ids: [Int64] = []
        for one in list {
            guard let number = one.int, number > 0 else { throw .badRequest(message) }
            ids.append(number)
        }
        return ids
    }

    private static func trash(_ body: Data) throws(Rejection) -> TrashAPI.Trash {
        let fields = try RequestBody.fields(body, known: ["ids", "trashed"])
        let ids = try ids(fields["ids"])
        guard case .bool(let trashed)? = fields["trashed"] else { throw .badRequest("trashed 要写 true（放进废纸篓）或 false（放回）") }
        return TrashAPI.Trash(ids: ids, trashed: trashed)
    }

    private static func archive(_ body: Data) throws(Rejection) -> TrashAPI.Archive {
        let fields = try RequestBody.fields(body, known: ["ids", "archived"])
        let ids = try ids(fields["ids"])
        guard case .bool(let archived)? = fields["archived"] else { throw .badRequest("archived 要写 true（归档）或 false（恢复）") }
        return TrashAPI.Archive(ids: ids, archived: archived)
    }

    /// ids、source 只能写一样：防着写错了一个字段名，把整个废纸篓清空
    private static func purge(_ body: Data) throws(Rejection) -> TrashAPI.Purge {
        let fields = try RequestBody.fields(body, known: ["ids", "source"])
        switch (fields["ids"], fields["source"]) {
        case (let list?, nil): return TrashAPI.Purge(ids: try ids(list))
        case (nil, .string(let source)?) where !source.isEmpty: return TrashAPI.Purge(source: source)
        case (nil, _?): throw .badRequest("source 要来源的编号，例如 x")
        case (_?, _?): throw .badRequest("ids、source 只能写一样")
        case (nil, nil): throw .badRequest("ids、source 要写一样")
        }
    }
}
