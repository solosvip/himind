import Foundation
import Shared

// 删评论的接口（Shared 的 CommentAPI，第 1 段第 11 张工单）：网页经外框转过来，外框是本机程序、不带 Origin。
// 和列表那几条一样，带 Origin 的一律不收：插件只收件、查蓝勾，删不了评论。写错了回 400，原话写清楚哪里不对。
struct CommentRoutes: Sendable {
    let library: Library

    func handle(_ request: Request) async -> Response {
        guard request.origin == nil else { return .rejected("这个接口只给 himind 窗口用", status: 403) }
        do {
            switch (request.method, request.path) {
            case ("POST", CommentAPI.delete): return .encoded(try await library.deleteComments(try Self.delete(request.body)))
            case (_, let path) where CommentAPI.paths.contains(path): return .rejected("\(path) 不收 \(request.method)", status: 405)
            default: return .rejected("没有这个接口：\(request.path)", status: 404)
            }
        } catch let rejection as Rejection {
            return .rejected(rejection.message, status: rejection.status)
        } catch {
            AgentLog.write("\(request.method) \(request.path) 出错：\(error)")
            return .rejected("删除评论时出错，详细信息已记录在后台日志中", status: 500)
        }
    }

    /// 正文：id 是收藏的编号；comments（1～maxComments 条评论的编号）和 keep（只能是 author）写一样。多写了别的、类型不对都拒收
    private static func delete(_ body: Data) throws(Rejection) -> CommentAPI.Delete {
        guard let value = try? JSONValue.parse(body), case .object(let fields) = value else { throw .badRequest("要删的不是合法的 JSON") }
        let known: Set<String> = ["id", "comments", "keep"]
        if let unknown = fields.keys.sorted().first(where: { !known.contains($0) }) { throw .badRequest("不认识的字段：\(unknown)") }
        guard let id = fields["id"]?.int, id > 0 else { throw .badRequest("id 要写收藏的编号") }
        switch (fields["comments"], fields["keep"]) {
        case (.array(let list)?, nil):
            let message = "comments 要 1～\(CommentAPI.maxComments) 条评论的编号"
            guard (1...CommentAPI.maxComments).contains(list.count) else { throw .badRequest(message) }
            var ids: [String] = []
            for one in list {
                guard let text = one.string, !text.isEmpty else { throw .badRequest(message) }
                ids.append(text)
            }
            return CommentAPI.Delete(id: id, comments: ids)
        case (nil, .string(let keep)?):
            guard let keep = CommentAPI.Keep(rawValue: keep) else { throw .badRequest("keep 只能写 author（仅保留作者本人的）") }
            return CommentAPI.Delete(id: id, keep: keep)
        case (nil, nil): throw .badRequest("comments、keep 要写一样")
        case (_?, _?): throw .badRequest("comments、keep 只能写一样")
        default: throw .badRequest("comments 要写评论编号的数组，keep 要写 author")
        }
    }
}
