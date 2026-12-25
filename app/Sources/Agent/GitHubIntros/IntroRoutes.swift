import Foundation
import Shared

// AI 写项目介绍的接口（Shared 的 ProjectIntroAPI，GitHub这条线第 08 张）：网页经外框转过来，外框是本机程序、不带 Origin。带 Origin 的一律不收。
struct IntroRoutes: Sendable {
    typealias API = ProjectIntroAPI
    let writer: IntroWriter
    let library: Library

    func handle(_ request: Request) async -> Response {
        guard request.origin == nil else { return .rejected("这个接口只给 himind 窗口用", status: 403) }
        do {
            switch (request.method, request.path) {
            case ("GET", API.intros): return .encoded(try await writer.state())
            case ("POST", API.intros):
                let action = try RequestBody.fields(request.body, known: ["action"])["action"]?.string.flatMap(API.Act.Action.init(rawValue:))
                guard let action else { throw Rejection.badRequest("action 要写 fill、stop、retry 里的一个") }
                return .encoded(try await writer.act(action))
            case ("POST", API.write):
                guard let id = try RequestBody.fields(request.body, known: ["id"])["id"]?.int else { throw Rejection.badRequest("id 要写项目的编号") }
                return .encoded(try await writer.write(id))
            case ("POST", API.edit):
                let edit: API.Edit = try Self.read(request.body, "id、line、about、abilities、scenes、tags、tech 都要写")
                try await library.editIntro(edit)
                return .encoded(["ok": true])
            case ("POST", API.draft):
                let decide: API.Decide = try Self.read(request.body, "id 要写项目的编号，action 要写 accept、discard 里的一个")
                try await library.decideDraft(decide.id, decide.action)
                return .encoded(["ok": true])
            case (_, let path) where API.paths.contains(path): return .rejected("\(path) 不收 \(request.method)", status: 405)
            default: return .rejected("没有这个接口：\(request.path)", status: 404)
            }
        } catch let rejection as Rejection {
            return .rejected(rejection.message, status: rejection.status)
        } catch {
            AgentLog.write("\(request.method) \(request.path) 出错：\(error)")
            return .rejected("生成项目介绍时出错，详细信息已记录在后台日志中", status: 500)
        }
    }
    private static func read<Body: Decodable>(_ body: Data, _ wanted: String) throws(Rejection) -> Body {
        do { return try WindowAPI.decoder.decode(Body.self, from: body) } catch { throw .badRequest(wanted) }
    }
}
