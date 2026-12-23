import Foundation
import Shared

// 设置「排版样式」用的接口（公众号这条线第 10 张，Shared 的 TypesetStyleAPI）：网页经外框转过来，外框是本机程序、不带 Origin。
// 带 Origin 的一律不收：插件、网页都不能往资料库里写文件、叫编辑器打开文件。
// 正文多写了别的、类型不对都拒收（免得写错了名字以为改上了），原话写清楚哪里不对。
struct TypesetStyleRoutes: Sendable {
    typealias API = TypesetStyleAPI
    let styles: TypesetStyles

    func handle(_ request: Request) async -> Response {
        guard request.origin == nil else { return .rejected("这个接口只给 himind 窗口用", status: 403) }
        do {
            switch (request.method, request.path) {
            case ("GET", API.styles): return .encoded(try await styles.list())
            case ("POST", API.styles): return .encoded(try await styles.create(try Self.name(request.body)))
            case ("POST", API.importing):
                let fields = try RequestBody.fields(request.body, known: ["path"])
                return .encoded(try await styles.importFile(try RequestBody.text(fields, "path")))
            case ("POST", API.open): return .encoded(try await styles.open(try Self.name(request.body)))
            case ("POST", API.rename):
                let fields = try RequestBody.fields(request.body, known: ["name", "to"])
                return .encoded(try await styles.rename(try RequestBody.text(fields, "name"), to: try RequestBody.text(fields, "to")))
            case ("POST", API.remove): return .encoded(try await styles.remove(try Self.name(request.body)))
            case ("POST", API.makeDefault):
                let fields = try RequestBody.fields(request.body, known: ["name"])
                return .encoded(try await styles.setDefault(try RequestBody.optionalText(fields, "name")))
            case (_, let path) where API.paths.contains(path): return .rejected("\(path) 不收 \(request.method)", status: 405)
            default: return .rejected("没有这个接口：\(request.path)", status: 404)
            }
        } catch let rejection as Rejection {
            return .rejected(rejection.message, status: rejection.status)
        } catch {
            AgentLog.write("\(request.method) \(request.path) 出错：\(error)")
            return .rejected("读写排版样式时出错，详细信息已记录在后台日志中", status: 500)
        }
    }

    /// 只写一个 name 的正文
    private static func name(_ body: Data) throws(Rejection) -> String {
        try RequestBody.text(try RequestBody.fields(body, known: ["name"]), "name")
    }
}
