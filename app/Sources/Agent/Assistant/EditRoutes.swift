import Foundation
import Shared

// 助手改过的（Shared 的 EditAPI）：列出来、看一批、撤、再改一次、拿不准的点一下放哪。Origin 由 AssistantRoutes 拦。
struct EditRoutes: Sendable {
    let library: Library

    func handle(_ request: Request) async throws -> Response {
        switch (request.method, request.path) {
        case ("GET", EditAPI.list):
            let most = request.query["limit"].map(Int.init) ?? EditAPI.recent
            guard let most, (1...EditAPI.mostListed).contains(most) else { throw Rejection.badRequest("limit 要写 1 到 \(EditAPI.mostListed) 的整数") }
            return .encoded(try await library.editBatches(most))
        case ("GET", EditAPI.one):
            guard let id = request.query["id"].flatMap(Int64.init) else { throw Rejection.badRequest("id 要写哪一批的编号") }
            return .encoded(try await library.editBatch(id))
        case ("POST", EditAPI.undo): return .encoded(try await library.undoEdits(try Self.read(request, ["batch", "rows"], "batch 要写哪一批，rows 要写哪几处")))
        case ("POST", EditAPI.redo): return .encoded(try await library.redoEdits(try Self.read(request, ["batch", "rows"], "batch 要写哪一批，rows 要写哪几处")))
        case ("POST", EditAPI.pick): return .encoded(try await library.pickEdit(try Self.read(request, ["row", "category"], "row 要写哪一处，category 要写哪一类")))
        default: return .rejected("\(request.path) 不收 \(request.method)", status: 405)
        }
    }

    private static func read<Asked: Decodable>(_ request: Request, _ known: Set<String>, _ help: String) throws -> Asked {
        _ = try RequestBody.fields(request.body, known: known)
        guard let asked = try? WindowAPI.decoder.decode(Asked.self, from: request.body) else { throw Rejection.badRequest(help) }
        return asked
    }
}
