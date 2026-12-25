import Foundation
import Shared

// 「开始使用」清单的接口（Shared 的 StartAPI，第 1 段第 36 张第二件）：侧栏下面那一行经外框转过来，外框是本机程序、不带 Origin，带 Origin 的一律不收。
// 每一件做没做照资料库里本来就记着的算（见 StartAPI.Key 每一件的说明），用户在设置里做完回来就是勾上的。
struct StartRoutes: Sendable {
    let library: Library
    let ai: AIModelBook
    let importer: OldTweetImporter
    let semantic: SemanticSetup

    func handle(_ request: Request) async -> Response {
        guard request.origin == nil else { return .rejected("这个接口只给 himind 窗口用", status: 403) }
        do {
            switch request.method {
            case "GET": return .encoded(try await state())
            case "PUT":
                guard let change = try? JSONDecoder().decode(StartAPI.Change.self, from: request.body) else {
                    throw Rejection.badRequest("正文要写 {\"hidden\": true}")
                }
                try await library.setStartHidden(change.hidden)
                return .encoded(try await state())
            default: return .rejected("\(request.path) 不收 \(request.method)", status: 405)
            }
        } catch let rejection as Rejection {
            return .rejected(rejection.message, status: rejection.status)
        } catch {
            AgentLog.write("\(request.method) \(request.path) 出错：\(error)")
            return .rejected("读取「开始使用」时出错，详细信息已记录在后台日志中", status: 500)
        }
    }

    func state() async throws -> StartAPI.State {
        var items: [StartAPI.Item] = []
        for key in StartAPI.Key.allCases { items.append(StartAPI.Item(key: key, done: try await done(key))) }
        return StartAPI.State(items: items, hidden: try await library.startHidden())
    }

    /// 一件一个 case：以后加一件，这里不写编译不过（不会悄悄算成没做）
    private func done(_ key: StartAPI.Key) async throws -> Bool {
        switch key {
        case .plugin: try await library.pluginStatus().seenAt != nil
        case .phone:
            if try await library.phoneInboxReceived() { true } else { try await library.telegram()?.userID != nil }
        case .github: try await library.starFollow() != nil
        case .backup: try await !library.backupDestinations().isEmpty
        case .ai: try await ai.configured()
        case .oldTweets: try await importer.state().phase == .done
        case .semantic: await semantic.usable()
        }
    }
}
