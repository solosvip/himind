import Foundation
import Shared

// 视频转文字的接口（视频转文字第 01 张，Shared 的 TranscribeAPI）：网页经外框转过来，外框是本机程序、不带 Origin；带 Origin 的一律不收
// （插件、网页都读不到服务地址，更动不了密钥）。正文多写了别的、类型不对都拒收，原话写清楚哪里不对。
struct TranscribeRoutes: Sendable {
    let settings: SpeechSettings
    let transcriber: Transcriber

    func handle(_ request: Request) async -> Response {
        guard request.origin == nil else { return .rejected("这个接口只给 himind 窗口用", status: 403) }
        do {
            switch (request.method, request.path) {
            case ("GET", TranscribeAPI.settings): return .encoded(try await settings.settings())
            case ("POST", TranscribeAPI.settings):
                let saved = try await settings.save(try Self.draft(request.body))
                await transcriber.wake()
                return .encoded(saved)
            case ("POST", TranscribeAPI.test): return .encoded(await settings.test(try Self.trial(request.body)))
            case ("POST", TranscribeAPI.start): return .encoded(try await transcriber.start(try Self.start(request.body)))
            case ("POST", TranscribeAPI.startMany):
                let asked = try Self.many(request.body)
                return .encoded(try await transcriber.startMany(asked.ids, tools: asked.tools))
            case ("POST", TranscribeAPI.tidy): return .encoded(try await transcriber.startTidy(try Self.video(request.body)))
            case (_, let path) where TranscribeAPI.paths.contains(path): return .rejected("\(path) 不收 \(request.method)", status: 405)
            default: return .rejected("没有这个接口：\(request.path)", status: 404)
            }
        } catch let rejection as Rejection {
            return .rejected(rejection.message, status: rejection.status)
        } catch {
            AgentLog.write("\(request.method) \(request.path) 出错：\(error)")
            return .rejected("转写时出错，详细信息已记录在后台日志中", status: 500)
        }
    }

    // MARK: - 读正文

    private static func draft(_ body: Data) throws(Rejection) -> TranscribeAPI.Draft {
        let fields = try RequestBody.fields(body, known: ["engine", "url", "model", "key", "when", "tidy", "translate"])
        return TranscribeAPI.Draft(engine: try choice(fields, "engine"), url: try RequestBody.text(fields, "url"), model: try RequestBody.text(fields, "model"),
                                   key: try RequestBody.optionalText(fields, "key"), when: try choice(fields, "when"),
                                   tidy: try onOff(fields, "tidy", "自动校对"), translate: try onOff(fields, "translate", "外文的转完翻成中文"))
    }

    /// 开关：可以不写、写 null，写了只能是 true 或 false
    private static func onOff(_ fields: [String: JSONValue], _ name: String, _ meaning: String) throws(Rejection) -> Bool? {
        switch fields[name] {
        case nil, .null?: return nil
        case .bool(let on)?: return on
        default: throw .badRequest("\(name) 要写 true（\(meaning)）或 false，或者不写")
        }
    }

    /// 可以不写、写 null，写了只能是那几样之一（用什么转、什么时候转）
    private static func choice<Choice: RawRepresentable & CaseIterable>(_ fields: [String: JSONValue], _ name: String) throws(Rejection) -> Choice?
    where Choice.RawValue == String {
        switch fields[name] {
        case nil, .null?: return nil
        case .string(let raw)?:
            guard let known = Choice(rawValue: raw) else { break }
            return known
        default: break
        }
        throw .badRequest("\(name) 只能写 \(Choice.allCases.map(\.rawValue).joined(separator: " 或 "))")
    }

    private static func trial(_ body: Data) throws(Rejection) -> TranscribeAPI.Trial {
        let fields = try RequestBody.fields(body, known: ["url", "model", "key"])
        return TranscribeAPI.Trial(url: try RequestBody.text(fields, "url"), model: try RequestBody.text(fields, "model"), key: try RequestBody.optionalText(fields, "key"))
    }

    private static func many(_ body: Data) throws(Rejection) -> (ids: [Int64], tools: Bool) {
        let fields = try RequestBody.fields(body, known: ["ids", "tools"])
        guard case .array(let values)? = fields["ids"], !values.isEmpty, values.count <= TranscribeAPI.maxIds else {
            throw .badRequest("ids 要写 1 到 \(TranscribeAPI.maxIds) 个收藏的编号")
        }
        let ids = values.compactMap(\.int)
        guard ids.count == values.count, ids.allSatisfy({ $0 > 0 }) else { throw .badRequest("ids 里每一个都要是收藏的编号") }
        return (ids, try onOff(fields, "tools", "答应先下 YouTube 工具") == true)
    }

    /// 哪条收藏的哪个视频（转文字、整理、翻译文字稿都是这个正文）
    static func video(_ body: Data) throws(Rejection) -> TranscribeAPI.Request {
        try video(try RequestBody.fields(body, known: ["id", "file"]))
    }

    /// 点「转写」：多一项 tools（声音要临时下的，用户答应了先下 YouTube 工具；YouTube这条线第 08 张、哔哩哔哩这条线第 08 张）
    private static func start(_ body: Data) throws(Rejection) -> TranscribeAPI.Request {
        let fields = try RequestBody.fields(body, known: ["id", "file", "tools"])
        var request = try video(fields)
        request.tools = try onOff(fields, "tools", "答应先下 YouTube 工具")
        return request
    }

    private static func video(_ fields: [String: JSONValue]) throws(Rejection) -> TranscribeAPI.Request {
        guard let id = fields["id"]?.int, id > 0 else { throw .badRequest("id 要写收藏的编号") }
        guard case .string(let file)? = fields["file"], !file.isEmpty, !file.contains("/") else { throw .badRequest("file 要写视频的文件名") }
        return TranscribeAPI.Request(id: id, file: file)
    }
}
