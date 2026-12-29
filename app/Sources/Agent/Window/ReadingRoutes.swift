import Foundation
import Shared

// 设置「给其他 AI 用」里「收藏、知识库和提示词」那一块的接口（Shared 的 ReadingAPI，知识库第 07 张）：网页经外框转过来，带 Origin 的一律不收
// （防：插件、网页自己打开、自己要密钥）。
struct ReadingRoutes: Sendable {
    let library: Library
    let readers: ModelSharing
    /// 其他 AI 填的地址
    let address: String
    /// 那个服务没开起来的原因（端口被占）；开着是 nil
    let error: String?

    func handle(_ request: Request) async -> Response {
        guard request.origin == nil else { return .rejected("这个接口只给 himind 窗口用", status: 403) }
        do {
            switch (request.method, request.path) {
            case ("GET", ReadingAPI.state): return .encoded(try await state())
            case ("POST", ReadingAPI.change):
                guard let change = try? JSONDecoder().decode(ReadingAPI.Change.self, from: request.body), (change.on == nil) != (change.saving == nil) else {
                    throw Rejection.badRequest("正文要写 {\"on\": true}、{\"saving\": true} 里的一样")
                }
                if let on = change.on { try await readers.turn(on) }
                if let saving = change.saving { try await library.setReadersMaySave(saving) }
                return .encoded(try await state())
            case ("POST", ReadingAPI.guide):
                guard try await readers.on else { throw Rejection(status: 409, message: "尚未允许其他 AI 查阅") }
                let key = try await readers.onlyKey(name: "其他 AI")
                return .encoded(ReadingAPI.Guide(text: ReaderGuide.text(address: address, key: key, saving: try await library.readersMaySave())))
            case (_, let path) where ReadingAPI.paths.contains(path): return .rejected("\(path) 不收 \(request.method)", status: 405)
            default: return .rejected("没有这个接口：\(request.path)", status: 404)
            }
        } catch let rejection as Rejection {
            return .rejected(rejection.message, status: rejection.status)
        } catch {
            AgentLog.write("\(request.method) \(request.path) 出错：\(error)")
            return .rejected("处理「收藏、知识库和提示词」时出错，详细信息已记录在后台日志中", status: 500)
        }
    }

    private func state() async throws -> ReadingAPI.State { .init(on: try await readers.on, saving: try await library.readersMaySave(), error: error) }
}
