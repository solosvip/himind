import Foundation
import Shared

// 分类的接口（Shared 的 CategoryAPI，第 1 段第 13 张工单）：网页经外框转过来，外框是本机程序、不带 Origin。
// 和列表、标记一样，带 Origin 的一律不收：插件只收件、查蓝勾，改不了分类。
// 正文写错了回 400；名字重了、排顺序时分类刚变过回 409；没有这个分类了回 404，原话写清楚。
struct CategoryRoutes: Sendable {
    let library: Library

    func handle(_ request: Request) async -> Response {
        guard request.origin == nil else { return .rejected("这个接口只给 himind 窗口用", status: 403) }
        do {
            switch (request.method, request.path) {
            case ("GET", CategoryAPI.categories): return .encoded(try await library.categories())
            case ("POST", CategoryAPI.categories):
                let fields = try RequestBody.fields(request.body, known: ["name", "parent", "source"])
                let parent = try fields["parent"].map { value throws(Rejection) in try Self.id(value, "parent 要上一层分类的编号") }
                let source = try fields["source"].map { value throws(Rejection) in
                    guard let source = value.string else { throw .badRequest("source 要来源的编号") }
                    return source
                }
                return .encoded(try await library.createCategory(try Self.name(fields), under: parent, for: source))
            case ("POST", CategoryAPI.rename):
                let fields = try RequestBody.fields(request.body, known: ["id", "name"])
                return .encoded(try await library.renameCategory(try Self.id(fields["id"], "id 要分类的编号"), to: try Self.name(fields)))
            case ("POST", CategoryAPI.icon):
                let fields = try RequestBody.fields(request.body, known: ["id", "icon"])
                return .encoded(try await library.setCategoryIcon(try Self.id(fields["id"], "id 要分类的编号"), to: try Self.icon(fields)))
            case ("POST", CategoryAPI.note):
                let fields = try RequestBody.fields(request.body, known: ["id", "note"])
                return .encoded(try await library.setCategoryNote(try Self.id(fields["id"], "id 要分类的编号"), to: try Self.note(fields)))
            case ("POST", CategoryAPI.remove):
                let fields = try RequestBody.fields(request.body, known: ["id", "children"])
                return .encoded(try await library.removeCategory(try Self.id(fields["id"], "id 要分类的编号"), children: try Self.children(fields)))
            case ("POST", CategoryAPI.shelve):
                let fields = try RequestBody.fields(request.body, known: ["id", "to"])
                let to = try fields["to"].map { value throws(Rejection) in try Self.id(value, "to 要搬到哪个分类的编号") }
                return .encoded(try await library.shelveCategory(try Self.id(fields["id"], "id 要分类的编号"), to: to))
            case ("GET", CategoryAPI.shelf): return .encoded(try await library.shelvedCategories())
            case ("POST", CategoryAPI.shelf):
                let fields = try RequestBody.fields(request.body, known: ["id"])
                return .encoded(try await library.unshelveCategory(try Self.id(fields["id"], "id 要停用着的编号")))
            case ("POST", CategoryAPI.order):
                let fields = try RequestBody.fields(request.body, known: ["ids"])
                return .encoded(try await library.orderCategories(try Self.ids(fields["ids"], max: nil, "ids 要全部分类的编号，照新的顺序")))
            case ("POST", CategoryAPI.move):
                let fields = try RequestBody.fields(request.body, known: ["id", "parent"])
                return .encoded(try await library.moveCategory(try Self.id(fields["id"], "id 要分类的编号"), under: try Self.parent(fields)))
            case ("POST", CategoryAPI.file): return .encoded(try await library.file(try Self.filing(request.body)))
            case (_, let path) where CategoryAPI.paths.contains(path): return .rejected("\(path) 不收 \(request.method)", status: 405)
            default: return .rejected("没有这个接口：\(request.path)", status: 404)
            }
        } catch let rejection as Rejection {
            return .rejected(rejection.message, status: rejection.status)
        } catch let problem as ItemCategories.Problem {
            return .rejected(problem.message, status: problem.status)
        } catch {
            AgentLog.write("\(request.method) \(request.path) 出错：\(error)")
            return .rejected("修改分类时出错，详细信息已记录在后台日志中", status: 500)
        }
    }

    // MARK: - 读正文（多写了别的、类型不对都拒收，免得写错了名字以为改上了）

    private static func name(_ fields: [String: JSONValue]) throws(Rejection) -> String {
        guard case .string(let name)? = fields["name"] else { throw .badRequest("name 要分类名称") }
        return name
    }

    /// 说明：最多 CategoryAPI.maxNote 个字，头尾的空白去掉；null 和空的是删掉说明。不写 note 不收（免得写错了键名以为删掉了）
    private static func note(_ fields: [String: JSONValue]) throws(Rejection) -> String? {
        switch fields["note"] {
        case .null?: return nil
        case .string(let raw)?:
            let note = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            guard note.count <= CategoryAPI.maxNote else { throw .badRequest("分类说明最多 \(CategoryAPI.maxNote) 个字") }
            return note.isEmpty ? nil : note
        default: throw .badRequest("note 要说明的文字，或 null 删掉说明")
        }
    }

    /// 图标名：英文字母、数字，最多 CategoryAPI.maxIcon 个字；null 是改回自动配。不写 icon 不收（免得写错了键名以为改回了自动配）
    private static func icon(_ fields: [String: JSONValue]) throws(Rejection) -> String? {
        let message = "icon 要图标名（英文字母、数字，最多 \(CategoryAPI.maxIcon) 个字），或 null 改回自动配"
        switch fields["icon"] {
        case .null?: return nil
        case .string(let icon)? where (1...CategoryAPI.maxIcon).contains(icon.count) && icon.allSatisfy({ $0.isASCII && ($0.isLetter || $0.isNumber) }):
            return icon
        default: throw .badRequest(message)
        }
    }

    /// 挪到谁下面；null 是最上层。不写不收（免得写错了键名以为挪回了最上层）
    private static func parent(_ fields: [String: JSONValue]) throws(Rejection) -> Int64? {
        if case .null? = fields["parent"] { return nil }
        return try id(fields["parent"], "parent 要上一层分类的编号，或 null 挪到最上层")
    }

    /// 连子分类一起删；不写是不一起删
    private static func children(_ fields: [String: JSONValue]) throws(Rejection) -> Bool {
        guard let value = fields["children"] else { return false }
        guard case .bool(let children) = value else { throw .badRequest("children 要写 true（连子分类一起删）或 false") }
        return children
    }

    private static func id(_ value: JSONValue?, _ message: String) throws(Rejection) -> Int64 {
        guard let number = value?.int, number > 0 else { throw .badRequest(message) }
        return number
    }

    /// 1 个以上的编号（max：最多几个；nil 不限）
    private static func ids(_ value: JSONValue?, max: Int?, _ message: String) throws(Rejection) -> [Int64] {
        guard case .array(let list)? = value, !list.isEmpty, list.count <= (max ?? .max) else { throw .badRequest(message) }
        var ids: [Int64] = []
        for one in list { ids.append(try id(one, message)) }
        return ids
    }

    private static func filing(_ body: Data) throws(Rejection) -> CategoryAPI.Filing {
        let fields = try RequestBody.fields(body, known: ["ids", "category", "add"])
        let ids = try ids(fields["ids"], max: MarkAPI.maxIds, "ids 要 1～\(MarkAPI.maxIds) 个收藏的编号")
        let category = try id(fields["category"], "category 要分类的编号")
        guard case .bool(let add)? = fields["add"] else { throw .badRequest("add 要写 true（放进去）或 false（移出来）") }
        return CategoryAPI.Filing(ids: ids, category: category, add: add)
    }
}
