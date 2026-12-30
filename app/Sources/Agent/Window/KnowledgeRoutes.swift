import Foundation
import Shared

// 知识库的接口（Shared 的 KnowledgeAPI）：网页经外框转过来，外框是本机程序、不带 Origin；带 Origin 的一律不收。
// 读的几条是 GET，改只有 POST change 一个门。回什么照 app/Tests/Samples/knowledge/ 里同名的样例。
struct KnowledgeRoutes: Sendable {
    let library: Library
    let finder: KnowledgeFinder

    /// 一页没说要几个时给多少、最多给多少
    private static let page = 50, most = 200
    /// 主干、分支那一页，下一层每一处先给几个主题
    private static let rows = 6
    private static let changeFields: Set<String> = ["op", "id", "ids", "to", "page", "into", "field", "text", "on", "kind", "name", "takes",
                                                    "excludes", "when", "use", "state", "url", "turn"]

    func handle(_ request: Request) async -> Response {
        guard request.origin == nil else { return .rejected("这个接口只给 himind 窗口用", status: 403) }
        do {
            switch (request.method, request.path) {
            case ("GET", KnowledgeAPI.study): return .json(.object(["on": .bool(try await library.studySince() != nil)]))
            case ("POST", KnowledgeAPI.study):
                guard case .bool(let on)? = try RequestBody.fields(request.body, known: ["on"])["on"] else {
                    throw Rejection(status: 400, message: "要带上 on")
                }
                try await library.setStudies(on)
                return .json(.object(["on": .bool(on)]))
            case ("GET", _): return try await read(request)
            case ("POST", KnowledgeAPI.change):
                _ = try RequestBody.fields(request.body, known: Self.changeFields)
                guard let change = try? WindowAPI.decoder.decode(Knowledge.Change.self, from: request.body) else {
                    throw Rejection(status: 400, message: "读不懂要改什么")
                }
                let now = library.now
                return .encoded(try await library.withKnowledge { try $0.change(change, at: now()).reply })
            default: return .rejected("\(request.path) 不收 \(request.method)", status: 405)
            }
        } catch let rejection as Rejection {
            return .rejected(rejection.message, status: rejection.status)
        } catch {
            AgentLog.write("\(request.method) \(request.path) 出错：\(error)")
            return .rejected("知识库出错了，详细信息已记录在后台日志中", status: 500)
        }
    }

    private func read(_ request: Request) async throws -> Response {
        let query = request.query
        func text(_ name: String) throws -> String {
            guard let value = query[name], !value.isEmpty else { throw Rejection(status: 400, message: "要带上 \(name)") }
            return value
        }
        func number(_ name: String, _ usual: Int, in range: ClosedRange<Int>) throws -> Int {
            guard let value = query[name] else { return usual }
            guard let number = Int(value), range.contains(number) else { throw Rejection(status: 400, message: "\(name) 要 \(range) 之间的整数") }
            return number
        }
        /// 哪条收藏：来源、平台编号
        func key() throws -> (String, String) {
            let parts = try text("key").split(separator: "/", maxSplits: 1).map(String.init)
            guard parts.count == 2 else { throw Rejection(status: 400, message: "key 要写成 来源/平台编号") }
            return (parts[0], parts[1])
        }
        let offset = try number("offset", 0, in: 0...Int(Int32.max)), limit = try number("limit", Self.page, in: 1...Self.most)

        switch request.path {
        case KnowledgeAPI.directions: return .encoded(try await library.knowledgeDirections())
        case KnowledgeAPI.tree:
            let zone = library.timeZone, now = library.now
            return .encoded(try await library.withKnowledge { try $0.tree(zone, now: now()) })
        case KnowledgeAPI.branch:
            let id = try text("id"), rows = try number("rows", Self.rows, in: 0...Self.most)
            return .encoded(try await library.withKnowledge { try $0.branch(id, rows: rows) })
        case KnowledgeAPI.topics:
            let id = try text("id"), heads = query["heads"] == "1"
            return .encoded(try await library.withKnowledge { try $0.topics(under: id, heads: heads, offset: offset, limit: limit) })
        case KnowledgeAPI.topic: return .encoded(try await finder.topic(try text("id")))
        case KnowledgeAPI.entries:
            let direction = try text("direction"), group = query["group"], state = query["state"].flatMap(Knowledge.Idea.State.init(rawValue:))
            guard state != nil || query["state"] == nil else { throw Rejection(status: 400, message: "没有「\(query["state"] ?? "")」这个状态") }
            return .encoded(try await library.withKnowledge {
                try $0.entries(direction: direction, group: group, state: state, offset: offset, limit: limit)
            })
        case KnowledgeAPI.entry: return .encoded(try await library.knowledgeEntry(try text("id")))
        case KnowledgeAPI.item:
            let (source, sourceId) = try key()
            return .encoded(try await library.withKnowledge { try $0.grown(source: source, sourceId: sourceId) })
        case KnowledgeAPI.original:
            let (source, sourceId) = try key()
            return .encoded(try await library.knowledgeOriginal(source: source, sourceId: sourceId))
        case KnowledgeAPI.waiting: return .encoded(try await finder.waiting(offset: offset, limit: limit))
        case KnowledgeAPI.recent: return .encoded(try await library.withKnowledge { try $0.recent(offset: offset, limit: limit) })
        default: return .rejected("\(request.path) 不收 \(request.method)", status: 405)
        }
    }
}
