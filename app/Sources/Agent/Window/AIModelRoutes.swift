import Foundation
import Shared

// 设置「模型」用的接口（第 1 段第 22 张工单，Shared 的 AIModelAPI）：网页经外框转过来，外框是本机程序、不带 Origin。
// 带 Origin 的一律不收：插件、网页都读不到用户登记了哪些模型，更动不了密钥。
// 正文多写了别的、类型不对都拒收（免得写错了名字以为改上了），原话写清楚哪里不对。
struct AIModelRoutes: Sendable {
    let book: AIModelBook
    /// 语义搜索选了本机那个模型时，没开着的替他打开
    let semantic: SemanticSetup

    func handle(_ request: Request) async -> Response {
        guard request.origin == nil else { return .rejected("这个接口只给 himind 窗口用", status: 403) }
        do {
            switch (request.method, request.path) {
            case ("GET", AIModelAPI.models): return .encoded(try await book.list())
            case ("POST", AIModelAPI.models): return .encoded(try await book.add(try Self.draft(request.body, withID: false)))
            case ("POST", AIModelAPI.edit): return .encoded(try await book.edit(try Self.draft(request.body, withID: true)))
            case ("POST", AIModelAPI.remove):
                let fields = try RequestBody.fields(request.body, known: ["id"])
                return .encoded(try await book.remove(try Self.id(fields["id"])))
            case ("POST", AIModelAPI.use): return .encoded(try await book.use(try Self.use(request.body)) { [semantic] in try await semantic.turnOn() })
            case ("POST", AIModelAPI.test): return .encoded(try await book.test(try Self.trial(request.body)))
            case ("POST", AIModelAPI.draw):
                return .encoded(try await book.draw(try Self.trial(request.body, known: ["url", "model", "key", "id"]), prompt: CoverPrompt.sample))
            case ("POST", AIModelAPI.findLocal):
                guard case .bool(let deep)? = try RequestBody.fields(request.body, known: ["deep"])["deep"] else {
                    throw Rejection.badRequest("deep 要写 true（找得更深）或 false（快找）")
                }
                return .encoded(try await book.findLocal(deep: deep))
            case (_, let path) where AIModelAPI.paths.contains(path): return .rejected("\(path) 不收 \(request.method)", status: 405)
            default: return .rejected("没有这个接口：\(request.path)", status: 404)
            }
        } catch let rejection as Rejection {
            return .rejected(rejection.message, status: rejection.status)
        } catch {
            AgentLog.write("\(request.method) \(request.path) 出错：\(error)")
            return .rejected("读取或保存 AI 模型设置时出错，详细信息已记录在后台日志中", status: 500)
        }
    }

    // MARK: - 读正文

    private static func id(_ value: JSONValue?) throws(Rejection) -> String {
        guard case .string(let id)? = value, !id.isEmpty else { throw .badRequest("id 要模型的编号") }
        return id
    }

    private static func draft(_ body: Data, withID: Bool) throws(Rejection) -> AIModelAPI.Draft {
        let known: Set<String> = ["name", "url", "model", "key", "key_from", "format", "image", "embedding"]
        let fields = try RequestBody.fields(body, known: withID ? known.union(["id"]) : known)
        return AIModelAPI.Draft(id: withID ? try id(fields["id"]) : nil, name: try RequestBody.optionalText(fields, "name") ?? "", url: try RequestBody.text(fields, "url"),
                                model: try RequestBody.text(fields, "model"), key: try RequestBody.optionalText(fields, "key"),
                                keyFrom: try RequestBody.optionalText(fields, "key_from"), format: try format(fields), image: try image(fields),
                                embedding: try embedding(fields))
    }

    /// 向量模型写 true；别的不写
    private static func embedding(_ fields: [String: JSONValue]) throws(Rejection) -> Bool? {
        guard let value = fields["embedding"], value != .null else { return nil }
        guard value == .bool(true) else { throw .badRequest("embedding 要写 true，或者不写") }
        return true
    }

    /// 画图的模型才写：{} 或 {"price": 0.24, "parallel": 4}，没写的照默认
    private static func image(_ fields: [String: JSONValue]) throws(Rejection) -> AIModelAPI.Drawing? {
        guard let value = fields["image"], value != .null else { return nil }
        guard case .object(let image) = value else { throw .badRequest("image 要写成一个对象，或者不写") }
        try RequestBody.only(image, known: ["price", "parallel"])
        var drawing = AIModelAPI.Drawing()
        if let price = image["price"], price != .null {
            guard let price = price.number else { throw .badRequest("price 要写成数，或者不写") }
            drawing.price = price
        }
        if let parallel = image["parallel"], parallel != .null {
            guard let parallel = parallel.int else { throw .badRequest("parallel 要写成整数，或者不写") }
            drawing.parallel = Int(clamping: parallel)
        }
        return drawing
    }

    /// 决策模型照哪一家的写法问；接口模型不写
    private static func format(_ fields: [String: JSONValue]) throws(Rejection) -> AIModelAPI.DecisionFormat? {
        guard let text = try RequestBody.optionalText(fields, "format") else { return nil }
        guard let format = AIModelAPI.DecisionFormat(rawValue: text) else {
            throw .badRequest("format 要写 \(AIModelAPI.DecisionFormat.allCases.map(\.rawValue).joined(separator: "、")) 里的一个")
        }
        return format
    }

    private static func use(_ body: Data) throws(Rejection) -> AIModelAPI.Use {
        let fields = try RequestBody.fields(body, known: ["feature", "model", "tool_model", "effort", "agree"])
        if let agree = fields["agree"], agree != .bool(true), agree != .bool(false) { throw .badRequest("agree 要写 true 或 false") }
        return AIModelAPI.Use(feature: try RequestBody.text(fields, "feature"), model: try RequestBody.optionalText(fields, "model"),
                              toolModel: try RequestBody.optionalText(fields, "tool_model"), effort: try effort(fields), agree: fields["agree"] == .bool(true))
    }

    /// 思考深度；不写、写空是用默认
    private static func effort(_ fields: [String: JSONValue]) throws(Rejection) -> AIModelAPI.Effort? {
        guard let text = try RequestBody.optionalText(fields, "effort"), !text.isEmpty else { return nil }
        guard let effort = AIModelAPI.Effort(rawValue: text) else {
            throw .badRequest("effort 要写 \(AIModelAPI.Effort.allCases.map(\.rawValue).joined(separator: "、")) 里的一个")
        }
        return effort
    }

    private static func trial(_ body: Data, known: Set<String> = ["url", "model", "key", "id", "format", "embedding"]) throws(Rejection) -> AIModelAPI.Trial {
        let fields = try RequestBody.fields(body, known: known)
        return AIModelAPI.Trial(url: try RequestBody.text(fields, "url"), model: try RequestBody.text(fields, "model"), key: try RequestBody.optionalText(fields, "key"),
                                id: try RequestBody.optionalText(fields, "id"), format: try format(fields), embedding: try embedding(fields))
    }
}
