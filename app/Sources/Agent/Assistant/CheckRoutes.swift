import Foundation
import Shared

// 每日检查的接口（Shared 的 CheckAPI）：现在这张单子、立即检查、这几处不改。改和撤走 EditRoutes。Origin 由 AssistantRoutes 拦。
struct CheckRoutes: Sendable {
    let daily: DailyCheck, library: Library

    func handle(_ request: Request) async throws -> Response {
        switch (request.method, request.path) {
        case ("GET", CheckAPI.sheet): return .encoded(try await daily.sheet())
        case ("POST", CheckAPI.run): return .encoded(try await daily.run())
        case ("POST", CheckAPI.decline):
            _ = try RequestBody.fields(request.body, known: ["batch", "rows", "on"])
            guard let asked = try? WindowAPI.decoder.decode(CheckAPI.Declining.self, from: request.body) else {
                throw Rejection.badRequest("batch 要写哪一张，rows 要写哪几处，on 要写不改还是放回单子")
            }
            return .encoded(try await library.decline(asked))
        default: return .rejected("\(request.path) 不收 \(request.method)", status: 405)
        }
    }
}
