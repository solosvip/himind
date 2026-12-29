import Foundation
import Shared

// 提示词的接口（Shared 的 PromptAPI，提示词第 01 张）：网页经外框转过来，外框是本机程序、不带 Origin。带 Origin 的一律不收。
struct PromptRoutes: Sendable {
    let gatherer: PromptGatherer
    let translator: PromptTranslator
    let trial: PromptTrial
    let library: Library

    func handle(_ request: Request) async -> Response {
        guard request.origin == nil else { return .rejected("这个接口只给 himind 窗口用", status: 403) }
        do {
            switch (request.method, request.path) {
            case ("GET", PromptAPI.prompts): return .encoded(try await gatherer.list(try request.query["ids"].map(Self.ids)))
            case ("POST", PromptAPI.star):
                let fields = try RequestBody.fields(request.body, known: ["id", "starred"])
                return .encoded(try await library.starPrompt(.init(id: try Self.id(fields), starred: try Self.flag(fields, "starred"))))
            case ("POST", PromptAPI.edit): return .encoded(try await library.editPrompt(try Self.edit(request.body)))
            case ("GET", PromptAPI.pictures): return .encoded(try await library.pictureChoices(try Self.asked(request, "id 要写提示词的编号")))
            case ("POST", PromptAPI.pictures): return .encoded(try await library.swapPicture(try Self.swap(request.body)))
            case ("POST", PromptAPI.trash):
                let fields = try RequestBody.fields(request.body, known: ["ids", "trashed"])
                return .encoded(try await library.trashPrompts(.init(ids: try Self.ids(fields["ids"]), trashed: try Self.flag(fields, "trashed"))))
            case ("POST", PromptAPI.purge): return .encoded(try await library.purgePrompts(try Self.purge(request.body)))
            case ("GET", PromptAPI.place): return .encoded(try await library.promptPlace(try Self.asked(request, "id 要写提示词的编号")))
            case ("POST", PromptAPI.addCategory):
                let fields = try RequestBody.fields(request.body, known: ["kind", "name"])
                guard let kind = fields["kind"]?.string.flatMap(PromptAPI.Kind.init) else { throw Rejection.badRequest("kind 要写 image、video 或 text") }
                return .encoded(try await library.addPromptCategory(.init(kind: kind, name: try Self.name(fields))))
            case ("POST", PromptAPI.renameCategory):
                let fields = try RequestBody.fields(request.body, known: ["id", "name"])
                return .encoded(try await library.renamePromptCategory(.init(id: try Self.id(fields), name: try Self.name(fields))))
            case ("POST", PromptAPI.removeCategory):
                return .encoded(try await library.removePromptCategory(try Self.id(RequestBody.fields(request.body, known: ["id"]))))
            case ("POST", PromptAPI.translate):
                return .encoded(try await translator.translate(try Self.id(RequestBody.fields(request.body, known: ["id"]))))
            case ("GET", PromptAPI.translate):
                guard let one = await translator.progress(of: try Self.asked(request, "id 要写提示词的编号")) else {
                    throw Rejection(status: 404, message: "这条提示词没有在翻译")
                }
                return .encoded(one)
            case ("POST", PromptAPI.retry): return .encoded(try await gatherer.retry())
            case ("POST", PromptAPI.gather):
                let fields = try RequestBody.fields(request.body, known: ["id", "back"])
                return .encoded(try await gatherer.gather(try Self.id(fields), back: fields["back"] == nil ? false : try Self.flag(fields, "back")))
            case ("GET", PromptAPI.gathering):
                guard let one = try await gatherer.gathering(of: try Self.asked(request, "id 要写收藏的编号")) else {
                    throw Rejection(status: 404, message: "这条收藏没有整理过提示词")
                }
                return .encoded(one)
            case ("POST", PromptAPI.trial):
                guard let ask = try? JSONDecoder().decode(PromptTrial.Ask.self, from: request.body) else {
                    throw Rejection.badRequest("id 要写收藏的编号，feature、effort 要写认得的名字，questions 要写几句问话，translate 要写 text")
                }
                if let questions = ask.questions { return .encoded(try await trial.spot(ask.id, questions)) }
                if let foreign = ask.translate { return .encoded(try await trial.translate(foreign, ask)) }
                return .encoded(try await trial.run(ask))
            default: return .rejected("\(request.path) 不收 \(request.method)", status: 405)
            }
        } catch let rejection as Rejection {
            return .rejected(rejection.message, status: rejection.status)
        } catch let problem as ItemCategories.Problem {
            return .rejected(problem.message, status: problem.status)
        } catch {
            AgentLog.write("\(request.method) \(request.path) 出错：\(error)")
            return .rejected("处理提示词时出错，详细信息已记录在后台日志中", status: 500)
        }
    }

    // MARK: - 读正文（多写了别的、类型不对都拒收，免得写错了名字以为改上了）

    private static func id(_ fields: [String: JSONValue], _ key: String = "id") throws(Rejection) -> Int64 {
        guard let id = fields[key]?.int, id > 0 else { throw .badRequest("\(key) 要写编号") }
        return id
    }

    private static func ids(_ value: JSONValue?) throws(Rejection) -> [Int64] {
        guard let list = value?.array, (1...TrashAPI.maxIds).contains(list.count) else { throw .badRequest("ids 要写 1～\(TrashAPI.maxIds) 条提示词的编号") }
        var ids: [Int64] = []
        for one in list { ids.append(try id(["ids": one], "ids")) }
        return ids
    }

    private static func flag(_ fields: [String: JSONValue], _ key: String) throws(Rejection) -> Bool {
        guard case .bool(let on)? = fields[key] else { throw .badRequest("\(key) 要写 true 或 false") }
        return on
    }

    private static func name(_ fields: [String: JSONValue]) throws(Rejection) -> String {
        guard let name = fields["name"]?.string else { throw .badRequest("name 要写分类名称") }
        return name
    }

    /// title、category 写一样：一次只改一样，撤销也只撤一样
    private static func edit(_ body: Data) throws(Rejection) -> PromptAPI.Edit {
        let fields = try RequestBody.fields(body, known: ["id", "title", "category"]), id = try id(fields)
        switch (fields["title"], fields["category"]) {
        case (.string(let title)?, nil): return .init(id: id, title: title)
        case (nil, _?): return .init(id: id, category: try Self.id(fields, "category"))
        default: throw .badRequest("title、category 要写一样")
        }
    }

    private static func swap(_ body: Data) throws(Rejection) -> PromptAPI.Swap {
        _ = try RequestBody.fields(body, known: ["id", "url", "tile"])
        guard let ask = try? JSONDecoder().decode(PromptAPI.Swap.self, from: body), ask.id > 0 else {
            throw .badRequest("id 要写提示词的编号，url、tile 照名单里的写")
        }
        return ask
    }

    /// 要删哪几条；整个废纸篓是 nil。两样只能写一样：防着写错了一个字段名，把整个废纸篓清空
    private static func purge(_ body: Data) throws(Rejection) -> [Int64]? {
        let fields = try RequestBody.fields(body, known: ["ids", "all"])
        switch (fields["ids"], fields["all"]) {
        case (let list?, nil): return try ids(list)
        case (nil, .bool(true)?): return nil
        default: throw .badRequest("ids、all 要写一样，all 只能写 true")
        }
    }

    // MARK: - 读地址里的

    private static func asked(_ request: Request, _ message: String) throws(Rejection) -> Int64 {
        guard let id = request.query["id"].flatMap(Int64.init), id > 0 else { throw .badRequest(message) }
        return id
    }

    /// 「1,2」；空着是一条都不要
    private static func ids(_ text: String) throws -> [Int64] {
        try text.split(separator: ",").map { one in
            guard let id = Int64(one) else { throw Rejection.badRequest("ids 要写提示词的编号，用逗号隔开") }
            return id
        }
    }
}
