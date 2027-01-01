import Foundation
import Shared

// 助手的接口（Shared 的 AssistantAPI）：网页经外框转过来，外框是本机程序、不带 Origin。带 Origin 的一律不收。
struct AssistantRoutes: Sendable {
    let assistant: Assistant

    func handle(_ request: Request) async -> Response {
        guard request.origin == nil else { return .rejected("这个接口只给 himind 窗口用", status: 403) }
        do {
            if ReportAPI.paths.contains(request.path) { return try await ReportRoutes(assistant: assistant).handle(request) }
            if EditAPI.paths.contains(request.path) { return try await EditRoutes(library: assistant.library).handle(request) }
            if CheckAPI.paths.contains(request.path) { return try await CheckRoutes(daily: assistant.daily, library: assistant.library).handle(request) }
            switch (request.method, request.path) {
            case ("GET", AssistantAPI.talk): return .encoded(try await assistant.talk())
            case ("GET", AssistantAPI.line):
                guard let id = request.query["id"].flatMap(Int64.init) else { throw Rejection.badRequest("id 要写那一句的编号") }
                guard let line = try await assistant.line(id) else { throw Rejection(status: 404, message: "没有这一句") }
                return .encoded(line)
            case ("POST", AssistantAPI.say):
                _ = try RequestBody.fields(request.body, known: ["text", "place", "notes"])
                guard var saying = try? WindowAPI.decoder.decode(AssistantAPI.Saying.self, from: request.body) else {
                    throw Rejection.badRequest("text 要写说的话，place 要写正看着什么，notes 要写标注了哪几处")
                }
                saying.text = saying.text.trimmingCharacters(in: .whitespacesAndNewlines)
                guard !saying.text.isEmpty || saying.notes?.isEmpty == false else { throw Rejection.badRequest("text 不能是空的") }
                guard saying.text.count <= AssistantAPI.longest else { throw Rejection.badRequest("一次最多 \(AssistantAPI.longest) 字，请分几次说") }
                return .encoded(try await assistant.say(saying))
            case ("POST", AssistantFormAPI.keep): return .encoded(try await assistant.keep(try Self.keep(request)))
            case ("POST", AssistantFormAPI.fill): return .encoded(try await assistant.fill(try Self.fill(request)))
            case ("POST", AssistantAPI.stop): return .encoded(try await assistant.halt())
            case ("POST", AssistantAPI.fresh): return .encoded(try await assistant.fresh())
            case ("GET", AssistantAPI.past): return .encoded(try await assistant.past())
            case ("POST", AssistantAPI.reopen): return .encoded(try await assistant.reopen(try Self.one(request, "那一段的编号")))
            case ("POST", AssistantAPI.undo): return .encoded(try await assistant.undo(try Self.one(request, "那一句的编号")))
            case ("POST", AssistantAPI.deed):
                _ = try RequestBody.fields(request.body, known: ["id", "choice"])
                guard let pick = try? WindowAPI.decoder.decode(AssistantAPI.Pick.self, from: request.body) else {
                    throw Rejection.badRequest("id 要写是哪一样，choice 只能是 run、cancel、stop、undo")
                }
                return .encoded(try await assistant.pick(pick))
            default: return .rejected("\(request.path) 不收 \(request.method)", status: 405)
            }
        } catch let rejection as Rejection {
            return .rejected(rejection.message, status: rejection.status)
        } catch {
            AgentLog.write("\(request.method) \(request.path) 出错：\(error)")
            return .rejected("助手出错，详细信息已记录在后台日志中", status: 500)
        }
    }

    private static func keep(_ request: Request) throws -> AssistantFormAPI.Keep {
        _ = try RequestBody.fields(request.body, known: ["items", "topic"])
        guard var asked = try? WindowAPI.decoder.decode(AssistantFormAPI.Keep.self, from: request.body) else {
            throw Rejection.badRequest("items 要写哪几条收藏的编号，topic 要写补进哪一页")
        }
        var had: Set<Int64> = []
        asked.items = asked.items.filter { had.insert($0).inserted }
        guard !asked.items.isEmpty else { throw Rejection.badRequest("items 不能是空的") }
        guard asked.items.count <= AssistantFormAPI.mostItems else { throw Rejection.badRequest("一次最多整理 \(AssistantFormAPI.mostItems) 条，请分几次") }
        guard asked.topic.map({ KnowledgeID.isValid($0, .node) }) ?? true else { throw Rejection.badRequest("topic 要写知识库一页的编号") }
        return asked
    }

    private static func fill(_ request: Request) throws -> AssistantFormAPI.Fill {
        _ = try RequestBody.fields(request.body, known: ["id", "picks", "touched", "text"])
        guard var filled = try? WindowAPI.decoder.decode(AssistantFormAPI.Fill.self, from: request.body) else {
            throw Rejection.badRequest("id 要写是哪一屏，picks 要写每一块点着哪几样")
        }
        filled.text = filled.text?.trimmingCharacters(in: .whitespacesAndNewlines)
        guard filled.text?.count ?? 0 <= AssistantFormAPI.longest else { throw Rejection.badRequest("一次最多 \(AssistantFormAPI.longest) 字，请写短一点") }
        return filled
    }

    private static func one(_ request: Request, _ what: String) throws -> Int64 {
        _ = try RequestBody.fields(request.body, known: ["id"])
        guard let asked = try? WindowAPI.decoder.decode(AssistantAPI.One.self, from: request.body) else { throw Rejection.badRequest("id 要写\(what)") }
        return asked.id
    }
}
