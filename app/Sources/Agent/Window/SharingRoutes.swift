import Foundation
import Shared

// 设置「给其他 AI 用」里「本地模型」那一块的接口（Shared 的 ModelSharingAPI，docs/adr/0018）：网页经外框转过来，带 Origin 的一律不收。
// 看现在什么样；打开关掉、添一个程序（回话里带上新钥匙）、删一个程序；再要一回某个程序的钥匙。
struct SharingRoutes: Sendable {
    let sharing: ModelSharing
    /// 别的程序填的地址
    let address: String
    let models: [any SharedModel]
    /// 那个服务没开起来的原因（端口被占）；开着是 nil
    let error: String?
    /// 同一页上面那一组「收藏、知识库和提示词」
    let reading: ReadingRoutes

    /// port 是给别的程序用的那个服务开在哪个端口：两组的地址都照它写
    init(library: Library, sharing: ModelSharing, readers: ModelSharing, port: UInt16, models: [any SharedModel], error: String?) {
        self.sharing = sharing
        self.models = models
        self.error = error
        address = LocalEndpoint.sharingAddress(port: port)
        reading = ReadingRoutes(library: library, readers: readers, address: LocalEndpoint.readerAddress(port: port), error: error)
    }

    static let paths = ModelSharingAPI.paths.union(ReadingAPI.paths)

    func handle(_ request: Request) async -> Response {
        if ReadingAPI.paths.contains(request.path) { return await reading.handle(request) }
        guard request.origin == nil else { return .rejected("这个接口只给 himind 窗口用", status: 403) }
        do {
            switch (request.method, request.path) {
            case ("GET", ModelSharingAPI.state): return .encoded(try await state())
            case ("POST", ModelSharingAPI.change):
                guard let change = try? JSONDecoder().decode(ModelSharingAPI.Change.self, from: request.body),
                      [change.on != nil, change.add != nil, change.remove != nil].filter({ $0 }).count == 1 else {
                    throw Rejection.badRequest("正文要写 {\"on\": true}、{\"add\": \"程序的名字\"}、{\"remove\": \"程序的编号\"} 里的一样")
                }
                var added: ModelSharingAPI.Key?
                do {
                    if let on = change.on { try await sharing.turn(on) }
                    if let name = change.add { added = try await sharing.add(name: name) }
                    if let id = change.remove { try await sharing.remove(id) }
                } catch let failure as ModelSharing.Failure {
                    throw Rejection.badRequest(failure.description)
                }
                var changed = try await state()
                changed.added = added
                return .encoded(changed)
            case ("POST", ModelSharingAPI.key):
                guard let asked = try? JSONDecoder().decode(ModelSharingAPI.KeyRequest.self, from: request.body) else {
                    throw Rejection.badRequest("正文要写 {\"id\": \"程序的编号\"}")
                }
                guard let key = try await sharing.key(of: asked.id) else { throw Rejection(status: 404, message: "没有这个程序，可能已经删掉了") }
                return .encoded(ModelSharingAPI.Key(id: asked.id, key: key))
            case (_, let path) where ModelSharingAPI.paths.contains(path):
                return .rejected("\(path) 不收 \(request.method)", status: 405)
            default: return .rejected("没有这个接口：\(request.path)", status: 404)
            }
        } catch let rejection as Rejection {
            return .rejected(rejection.message, status: rejection.status)
        } catch {
            AgentLog.write("\(request.method) \(request.path) 出错：\(error)")
            return .rejected("处理「给其他 AI 用」时出错，详细信息已记录在后台日志中", status: 500)
        }
    }

    private func state() async throws -> ModelSharingAPI.State {
        var ready: [ModelSharingAPI.Model] = []
        for model in models where await model.availability() == .ready { ready.append(.init(name: model.id, kind: model.kind)) }
        return try await sharing.state(address: address, models: ready, error: error)
    }
}
