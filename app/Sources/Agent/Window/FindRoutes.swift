import Foundation
import Shared

// 新建分类以后在「尚未归类」里找一遍（Shared 的 FindAPI，快速决策和技能第 15 张）：那几行是什么样、开始找、停下、点 ×。
// 网页经外框转过来；带 Origin 的一律不收。
struct FindRoutes: Sendable {
    let library: Library

    func handle(_ request: Request) async -> Response {
        guard request.origin == nil else { return .rejected("这个接口只给 himind 窗口用", status: 403) }
        do {
            switch (request.method, request.path) {
            case ("GET", FindAPI.finds): return .encoded(try await library.finds())
            case ("POST", FindAPI.start):
                let fields = try RequestBody.fields(request.body, known: ["categories", "again"])
                guard let categories = Self.categories(fields) else { return Self.noCategories }
                var again: Bool?
                switch fields["again"] {
                case nil, .null?: again = nil
                case .bool(let value)?: again = value
                default: return .rejected("again 要 true 或 false", status: 400)
                }
                return .encoded(try await library.startFind(.init(categories: categories, again: again)))
            case ("POST", FindAPI.stop), ("POST", FindAPI.close):
                let fields = try RequestBody.fields(request.body, known: ["categories"])
                guard let categories = Self.categories(fields) else { return Self.noCategories }
                let pick = FindAPI.Pick(categories: categories)
                return .encoded(try await request.path == FindAPI.stop ? library.stopFind(pick) : library.closeFind(pick))
            case (_, let path) where FindAPI.paths.contains(path): return .rejected("\(path) 不收 \(request.method)", status: 405)
            default: return .rejected("没有这个接口：\(request.path)", status: 404)
            }
        } catch let rejection as Rejection {
            return .rejected(rejection.message, status: rejection.status)
        } catch {
            AgentLog.write("\(request.method) \(request.path) 出错：\(error)")
            return .rejected("读取查找的进度时出错，详细信息已记录在后台日志中", status: 500)
        }
    }

    private static let noCategories = Response.rejected("categories 要一串分类的编号", status: 400)

    private static func categories(_ fields: [String: JSONValue]) -> [Int64]? {
        guard case .array(let values)? = fields["categories"], !values.isEmpty else { return nil }
        let ids = values.compactMap(\.int)
        return ids.count == values.count && ids.allSatisfy { $0 > 0 } ? ids : nil
    }
}
