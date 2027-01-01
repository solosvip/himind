import Foundation
import Shared

// 「拆」的接口（Shared 的 KnowledgeAPI.extracts，样例 app/Tests/Samples/knowledge/extract.json）。带 Origin 的一律不收。
struct ExtractRoutes: Sendable {
    let desk: ExtractDesk
    let trials: ExtractTrials

    private struct Text: Encodable { let text: String }
    private struct Started: Encodable { let id: String }

    func handle(_ request: Request) async -> Response {
        guard request.origin == nil else { return .rejected("这个接口只给 himind 窗口用", status: 403) }
        do {
            switch (request.method, request.path) {
            case ("GET", KnowledgeAPI.extract): return .encoded(try await desk.jobs(request.query["key"]))
            case ("POST", KnowledgeAPI.extract):
                let fields = try RequestBody.fields(request.body, known: ["keys", "directions"])
                return .encoded(try await desk.start(try Self.strings(fields, "keys"), directions: try Self.strings(fields, "directions")))
            case ("POST", KnowledgeAPI.extractPlan):
                let fields = try RequestBody.fields(request.body, known: ["keys", "wait", "only"])
                return .encoded(try await desk.plan(try Self.strings(fields, "keys"), wait: fields["wait"] == .bool(true), only: fields["only"]?.string))
            case ("POST", KnowledgeAPI.extractCancel), ("POST", KnowledgeAPI.extractRetry):
                let id = try Self.string(try RequestBody.fields(request.body, known: ["id"]), "id")
                if id.hasPrefix("t") { await trials.cancel(id) } else if request.path == KnowledgeAPI.extractCancel {
                    try await desk.cancel(id)
                } else {
                    try await desk.retry(id)
                }
                return .encoded(Started(id: id))
            case ("GET", KnowledgeAPI.extractHeard):
                return .encoded(Text(text: try await desk.heard(try Self.asked(request, "id"), direction: try Self.asked(request, "direction"))))
            case ("POST", KnowledgeAPI.extractTry):
                let fields = try RequestBody.fields(request.body, known: ["key", "body", "direction", "settles"])
                let settles: Bool? = fields["settles"] == .bool(true) ? true : fields["settles"] == .bool(false) ? false : nil
                let id = try await trials.start(try Self.string(fields, "key"), body: try Self.string(fields, "body"),
                                                direction: fields["direction"]?.string, settles: settles)
                return .encoded(Started(id: id))
            case ("GET", KnowledgeAPI.extractTry):
                return .encoded(try await trials.look(try Self.asked(request, "id"), wait: request.query["wait"] == "1"))
            default: return .rejected("\(request.path) 不收 \(request.method)", status: 405)
            }
        } catch let rejection as Rejection {
            return .rejected(rejection.message, status: rejection.status)
        } catch {
            AgentLog.write("\(request.method) \(request.path) 出错：\(error)")
            return .rejected("知识库出错了，详细信息已记录在后台日志中", status: 500)
        }
    }

    private static func string(_ fields: [String: JSONValue], _ name: String) throws -> String {
        guard let value = fields[name]?.string, !value.isEmpty else { throw Rejection(status: 400, message: "要带上 \(name)") }
        return value
    }

    private static func strings(_ fields: [String: JSONValue], _ name: String) throws -> [String] {
        let values = fields[name]?.array?.compactMap(\.string) ?? []
        guard !values.isEmpty, values.count == fields[name]?.array?.count else { throw Rejection(status: 400, message: "要带上 \(name)") }
        return values
    }

    private static func asked(_ request: Request, _ name: String) throws -> String {
        guard let value = request.query[name], !value.isEmpty else { throw Rejection(status: 400, message: "要带上 \(name)") }
        return value
    }
}
