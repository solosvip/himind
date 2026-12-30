import Foundation
import Shared

// 报告的接口（Shared 的 ReportAPI）：只给 himind 窗口用，谁来的由 AssistantRoutes 先查过。
struct ReportRoutes: Sendable {
    let assistant: Assistant

    func handle(_ request: Request) async throws -> Response {
        switch (request.method, request.path) {
        case ("GET", ReportAPI.list): return .encoded(try await assistant.reports())
        case ("GET", ReportAPI.one):
            guard let id = request.query["id"].flatMap(Int64.init) else { throw Rejection.badRequest("id 要写那份报告的编号") }
            guard let report = try await assistant.report(id) else { throw Rejection(status: 404, message: "找不到这份报告，可能已被删除") }
            return .encoded(report)
        case ("GET", ReportAPI.place):
            guard let id = request.query["id"].flatMap(Int64.init) else { throw Rejection.badRequest("id 要写那份报告的编号") }
            return .encoded(try await assistant.library.reportPlace(id))
        case ("POST", ReportAPI.undo):
            try await assistant.undoReport(try Self.change(request))
            return .encoded(try await assistant.reports())
        case ("POST", ReportAPI.remove):
            try await assistant.removeReport(try Self.change(request))
            return .encoded(try await assistant.reports())
        case ("POST", ReportAPI.restore):
            try await assistant.restoreReport(try Self.change(request))
            return .encoded(try await assistant.reports())
        default: return .rejected("\(request.path) 不收 \(request.method)", status: 405)
        }
    }

    private static func change(_ request: Request) throws -> Int64 {
        _ = try RequestBody.fields(request.body, known: ["id"])
        guard let asked = try? WindowAPI.decoder.decode(ReportAPI.Change.self, from: request.body) else { throw Rejection.badRequest("id 要写那份报告的编号") }
        return asked.id
    }
}
