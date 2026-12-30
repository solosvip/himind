import Foundation
import Shared

// 窗口用的接口（Shared 的 WindowAPI）：网页经外框转过来，外框是本机程序、不带 Origin。
// 带 Origin 的一律不收，浏览器插件也不行：插件只该收件、查蓝勾，读不到用户存过什么。
// 参数写错了回 400，原话写清楚哪里不对（网页把它当成「列表没要到」的原因）。
struct WindowRoutes: Sendable {
    static let defaultLimit = 50

    let library: Library
    /// 推送最多等多久再回一个空的；检查里调短
    var hold: Duration = .seconds(WindowAPI.holdSeconds)
    /// 从备份还原期间点开还没下到的一条：先单独下它（Restorer.hurry；回 true 是还原还在下、等了一会儿它还没下来）
    var hurry: (@Sendable (Int64) async -> Bool)? = nil
    /// 点开了一个 GitHub 项目：还没有说明书的先取它的（GitHubCollector.open）
    var opened: (@Sendable (Int64) async -> Void)? = nil
    /// 按意思搜（SemanticAPI，搜索第 05 张）；检查里不接的时候回 404
    var semantic: SemanticSearch? = nil
    /// 相近的项目（RelatedAPI）；检查里不接的时候回 404
    var related: RelatedProjects? = nil
    /// 后台自己在哪个端口：视频详情里嵌着放的地址（YouTube 的中转页，YouTubeEmbed）照它补全；不知道时不给那个地址，窗口放封面
    var port: BoundPort? = nil

    /// 参数写错了：原话给用户看
    private struct BadQuery: Error {
        let message: String
    }

    func handle(_ request: Request) async -> Response {
        guard request.origin == nil else { return .rejected("这个接口只给 himind 窗口用", status: 403) }
        guard request.method == "GET" else { return .rejected("这个接口只收 GET", status: 405) }
        do {
            switch request.path {
            case WindowAPI.items: return try await items(request.query)
            case WindowAPI.lookup: return try await lookup(request.query)
            case WindowAPI.counts: return try await counts(request.query)
            case WindowAPI.events: return try await events(request.query)
            case ItemDetail.path: return try await detail(request.query)
            case ContentPaths.path: return .encoded(ContentPaths.Paths(paths: try await library.contentPaths(try Self.ids(request.query))))
            case SavedArticle.path:
                let id = try Self.id(request.query, "id")
                guard let saved = try await library.savedArticle(id) else { return .rejected("没有这一条", status: 404) }
                if let readme = saved.project?.readme, readme.problem == nil { await opened?(id) }
                return .encoded(saved)
            case NoteAPI.path:
                guard let note = try await library.note(try Self.id(request.query, "id")) else { return .rejected("没有这一条图文", status: 404) }
                return .encoded(note)
            case MediaDetail.path:
                let id = try Self.id(request.query, "id")
                if let document = try await library.document(id) { return .encoded(document) }
                let part = try request.query["part"].map { _ in Int(try Self.id(request.query, "part")) }
                guard var video = try await library.media(id, part: part) else { return .rejected("没有这一条视频或文件", status: 404) }
                video.embed = video.embed.flatMap { path in port?.value.map { "http://127.0.0.1:\($0)" + path } }
                return .encoded(video)
            case SemanticAPI.path: return try await meaning(request.query)
            case SemanticAPI.mediaPath: return try await mediaCounts(request.query)
            case RelatedAPI.path:
                guard let related else { return .rejected("没有这个接口：\(RelatedAPI.path)", status: 404) }
                return .encoded(WindowAPI.Items(items: try await related.find(try Self.id(request.query, "id"))), using: WindowAPI.listEncoder)
            default: return .rejected("没有这个接口：\(request.path)", status: 404)
            }
        } catch let bad as BadQuery {
            return .rejected(bad.message, status: 400)
        } catch {
            AgentLog.write("\(request.path) 出错：\(error)")
            return .rejected("读取列表时出错，详细信息已记录在后台日志中", status: 500)
        }
    }

    private func items(_ query: [String: String]) async throws -> Response {
        let limit = try Self.number(query, "limit", default: Self.defaultLimit, in: 1...WindowAPI.maxLimit,
                                    "limit 要 1～\(WindowAPI.maxLimit) 的整数")
        let positions = ["before", "after", "around", "until"].filter { query[$0] != nil }
        guard positions.count <= 1 else { throw BadQuery(message: "before、after、around、until 只能写一个") }
        let position: ItemPages.Position
        switch positions.first {
        case "before": position = .before(try Self.id(query, "before"))
        case "after": position = .after(try Self.id(query, "after"))
        case "around": position = .around(try Self.id(query, "around"))
        case "until": position = .until(try Self.moment(query["until"], "until"))
        default: position = .newest
        }
        guard let page = try await library.page(try Self.scope(query), at: position, limit: limit) else {
            return .rejected("此收藏不存在，可能已被删除", status: 404)
        }
        return .encoded(page, using: WindowAPI.listEncoder)
    }

    private func lookup(_ query: [String: String]) async throws -> Response {
        .encoded(WindowAPI.Items(items: try await library.lookup(try Self.ids(query))), using: WindowAPI.listEncoder)
    }

    private func counts(_ query: [String: String]) async throws -> Response {
        let message = "edges 要从早到晚的时间（毫秒），用逗号隔开，最多 \(WindowAPI.maxSegments + 1) 个"
        let edges = try (query["edges"].map { $0.split(separator: ",", omittingEmptySubsequences: false) } ?? []).map {
            try Self.moment(String($0), "edges", message: message)
        }
        guard edges.count <= WindowAPI.maxSegments + 1, zip(edges, edges.dropFirst()).allSatisfy({ $0 < $1 }) else {
            throw BadQuery(message: message)
        }
        return .encoded(try await library.counts(try Self.scope(query), edges: edges))
    }

    /// 按意思搜：q 要写；范围和搜索结果页一样；what 搜什么（不写是字）；comments=1 含评论、wait=1 等向量服务起来
    private func meaning(_ query: [String: String]) async throws -> Response {
        guard let semantic else { return .rejected("没有这个接口：\(SemanticAPI.path)", status: 404) }
        let q = (query["q"] ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty else { throw BadQuery(message: "q 要写搜什么") }
        guard query["filter"] == nil, query["trash"] == nil, query["archived"] == nil else { throw BadQuery(message: "按意思搜不分未读、标星，也不搜废纸篓") }
        for flag in ["comments", "wait"] where query[flag] != nil && query[flag] != "1" { throw BadQuery(message: "\(flag) 只能写 1") }
        let what = try query["what"].map { text in
            guard let what = SemanticAPI.What(rawValue: text) else { throw BadQuery(message: "what 只能写 text、image、video、all") }
            return what
        } ?? .text
        let results = try await semantic.search(q, scope: try Self.scope(query), what: what, comments: query["comments"] == "1",
                                                patience: query["wait"] == "1" ? .hold : .later)
        return .encoded(results, using: WindowAPI.listEncoder)
    }

    /// 有几条收藏的图片、视频画面能搜（搜索面板要的数）：范围、含评论和按意思搜一样
    private func mediaCounts(_ query: [String: String]) async throws -> Response {
        guard semantic != nil else { return .rejected("没有这个接口：\(SemanticAPI.mediaPath)", status: 404) }
        guard query["filter"] == nil, query["trash"] == nil, query["archived"] == nil else { throw BadQuery(message: "按意思搜不分未读、标星，也不搜废纸篓") }
        if let flag = query["comments"], flag != "1" { throw BadQuery(message: "comments 只能写 1") }
        return .encoded(try await library.semanticMediaCounts(in: try Self.scope(query), comments: query["comments"] == "1"))
    }

    private func detail(_ query: [String: String]) async throws -> Response {
        let id = try Self.id(query, "id")
        let waiting = await hurry?(id) ?? false
        guard let detail = try await library.detail(id) else {
            if waiting { return .rejected("正在从备份下载此收藏，请稍后再打开", status: 503) }
            return .rejected("此收藏没有详情，可能已被删除，或仅保存了链接、尚未补全", status: 404)
        }
        return .encoded(detail)
    }

    private func events(_ query: [String: String]) async throws -> Response {
        let after = try Self.number(query, "after", default: 0, in: 0...Int.max, "after 要不小于 0 的整数")
        var fresh = await library.changes.next(after: after, instance: query["instance"], hold: hold)
        fresh.pid = ProcessInfo.processInfo.processIdentifier
        return .encoded(fresh)
    }

    // MARK: - 读参数

    /// 没写用 fallback；写了不是范围里的整数就报 message
    private static func number(_ query: [String: String], _ name: String, default fallback: Int, in range: ClosedRange<Int>,
                               _ message: String) throws -> Int {
        guard let text = query[name] else { return fallback }
        guard let value = Int(text), range.contains(value) else { throw BadQuery(message: message) }
        return value
    }

    /// ?ids=7,9：1～maxLimit 个收藏的编号
    private static func ids(_ query: [String: String]) throws -> [Int64] {
        let message = "ids 要 1～\(WindowAPI.maxLimit) 个收藏的编号，用逗号隔开"
        let ids = try (query["ids"] ?? "").split(separator: ",", omittingEmptySubsequences: false).map { text in
            guard let id = Int64(text), id > 0 else { throw BadQuery(message: message) }
            return id
        }
        guard (1...WindowAPI.maxLimit).contains(ids.count) else { throw BadQuery(message: message) }
        return ids
    }

    private static func id(_ query: [String: String], _ name: String) throws -> Int64 {
        guard let value = query[name].flatMap({ Int64($0) }), value > 0 else { throw BadQuery(message: "\(name) 要收藏的编号") }
        return value
    }

    /// 时间：毫秒（从 1970 年起）
    private static func moment(_ text: String?, _ name: String, message: String? = nil) throws -> Int64 {
        guard let value = text.flatMap({ Int64($0) }), value >= 0 else { throw BadQuery(message: message ?? "\(name) 要时间（毫秒）") }
        return value
    }

    /// 哪个来源、只要哪一类、只要哪个分类里的、只要哪个作者的：?source=x、?filter=unread|starred、?category=<编号>、
    /// ?author=<作者编号>（要和 source 一起写：作者编号是平台上的，不同来源可能撞上；都不写是全部）、?trash=1（只要废纸篓里的，不写是不在废纸篓里的）、?archived=1（只要归档的）、
    /// 搜索的 ?q=、?from=、?to=（search）
    private static func scope(_ query: [String: String]) throws -> ItemPages.Scope {
        var source: String?
        if let text = query["source"] {
            guard !text.isEmpty else { throw BadQuery(message: "source 要来源的编号，例如 x") }
            source = text
        }
        var filter: WindowAPI.Filter?
        if let text = query["filter"] {
            guard let value = WindowAPI.Filter(rawValue: text) else {
                throw BadQuery(message: "filter 只能是 \(WindowAPI.Filter.allCases.map(\.rawValue).joined(separator: "、"))")
            }
            filter = value
        }
        var category: Int64?
        var unsorted = false
        if let text = query["category"] {
            // none 是尚未归类：一个分类都没进的（待定第 31 张）
            if text == "none" { unsorted = true } else {
                guard let value = Int64(text), value > 0 else { throw BadQuery(message: "category 要分类的编号，尚未归类写 none") }
                category = value
            }
        }
        var author: String?
        if let text = query["author"] {
            guard !text.isEmpty else { throw BadQuery(message: "author 要作者编号") }
            guard source != nil else { throw BadQuery(message: "author 要和 source 一起写") }
            author = text
        }
        var trash = false
        if let text = query["trash"] {
            guard text == "1" else { throw BadQuery(message: "trash 只能写 1（只要废纸篓里的）") }
            trash = true
        }
        var archived = false
        if let text = query["archived"] {
            guard text == "1", !trash else { throw BadQuery(message: "archived 只能写 1（只要归档的），不和 trash 一起写") }
            archived = true
        }
        if let text = query["order"], text != "name" { throw BadQuery(message: "order 只能写 name（按文件名排）") }
        return ItemPages.Scope(source: source, filter: filter, category: category, unsorted: unsorted, author: author, trash: trash, archived: archived,
                               search: try search(query),
                               byName: query["order"] == "name")
    }

    /// 搜索：?q=<词>（空格隔开，都要有；只有空格算没写）、?from=<毫秒>&to=<毫秒>（收藏时间，from 含、to 不含）；都没写是不搜
    private static func search(_ query: [String: String]) throws -> ItemPages.Search? {
        let words = ItemSearch.words(query["q"] ?? "")
        let from = try query["from"].map { try moment($0, "from") }
        let to = try query["to"].map { try moment($0, "to") }
        if let from, let to, from >= to { throw BadQuery(message: "from 要早于 to") }
        guard !words.isEmpty || from != nil || to != nil else { return nil }
        return ItemPages.Search(words: words, from: from, to: to)
    }
}
