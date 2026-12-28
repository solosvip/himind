import Foundation
import Shared

// 提示词的接口（Shared 的 PromptAPI，提示词第 01 张）：网页经外框转过来，外框是本机程序、不带 Origin。带 Origin 的一律不收。
struct PromptRoutes: Sendable {
    let gatherer: PromptGatherer
    let trial: PromptTrial
    let library: Library

    func handle(_ request: Request) async -> Response {
        guard request.origin == nil else { return .rejected("这个接口只给 himind 窗口用", status: 403) }
        // 试跑什么都不存，没放出来的时候也能用
        guard library.showsPrompts || request.path == PromptAPI.trial else { return .rejected("没有这个接口：\(request.path)", status: 404) }
        do {
            switch (request.method, request.path) {
            case ("GET", PromptAPI.prompts): return .encoded(try await gatherer.list(try request.query["ids"].map(Self.ids)))
            case ("POST", PromptAPI.star):
                guard let ask = try? JSONDecoder().decode(PromptAPI.Starring.self, from: request.body) else {
                    throw Rejection.badRequest("id 要写提示词的编号，starred 要写 true 或 false")
                }
                return .encoded(try await library.starPrompt(ask))
            case ("POST", PromptAPI.retry): return .encoded(try await gatherer.retry())
            case ("POST", PromptAPI.gather):
                guard let id = try RequestBody.fields(request.body, known: ["id"])["id"]?.int else { throw Rejection.badRequest("id 要写收藏的编号") }
                return .encoded(try await gatherer.gather(id))
            case ("GET", PromptAPI.gathering):
                guard let id = request.query["id"].flatMap(Int64.init) else { throw Rejection.badRequest("id 要写收藏的编号") }
                guard let one = try await gatherer.gathering(of: id) else { throw Rejection(status: 404, message: "这条收藏没有整理过提示词") }
                return .encoded(one)
            case ("POST", PromptAPI.trial):
                guard let ask = try? JSONDecoder().decode(PromptTrial.Ask.self, from: request.body) else {
                    throw Rejection.badRequest("id 要写收藏的编号，feature、effort 要写认得的名字，questions 要写几句问话")
                }
                if let questions = ask.questions { return .encoded(try await trial.spot(ask.id, questions)) }
                return .encoded(try await trial.run(ask))
            default: return .rejected("\(request.path) 不收 \(request.method)", status: 405)
            }
        } catch let rejection as Rejection {
            return .rejected(rejection.message, status: rejection.status)
        } catch {
            AgentLog.write("\(request.method) \(request.path) 出错：\(error)")
            return .rejected("处理提示词时出错，详细信息已记录在后台日志中", status: 500)
        }
    }

    /// 「1,2」；空着是一条都不要
    private static func ids(_ text: String) throws -> [Int64] {
        try text.split(separator: ",").map { one in
            guard let id = Int64(one) else { throw Rejection.badRequest("ids 要写提示词的编号，用逗号隔开") }
            return id
        }
    }
}
