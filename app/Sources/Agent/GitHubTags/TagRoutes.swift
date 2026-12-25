import Foundation
import Shared

// 标签表的接口（Shared 的 ProjectTagsAPI，GitHub这条线第 15 张）。几个项目用着哪个标签是首页那一份数的（ProjectHomeDesk），改完接着用它算。
// 带 Origin 的一律不收。
struct TagRoutes: Sendable {
    typealias API = ProjectTagsAPI
    let desk: ProjectHomeDesk
    let library: Library

    func handle(_ request: Request) async -> Response {
        guard request.origin == nil else { return .rejected("这个接口只给 himind 窗口用", status: 403) }
        do {
            switch (request.method, request.path) {
            case ("GET", API.list): return .encoded(try await desk.tags())
            case ("POST", API.change):
                guard let change = try? WindowAPI.decoder.decode(API.Change.self, from: request.body) else {
                    throw Rejection.badRequest("action 要写 add、edit、merge、delete、accept、fold、ignore 里的一个")
                }
                let done = try await library.changeTags(change)
                let changed = API.Changed(tags: try await desk.tags(), projects: done.projects, full: done.full > 0 ? done.full : nil)
                return .encoded(Undoable(changed, undo: done.undo))
            case (_, let path) where API.paths.contains(path): return .rejected("\(path) 不收 \(request.method)", status: 405)
            default: return .rejected("没有这个接口：\(request.path)", status: 404)
            }
        } catch let rejection as Rejection {
            return .rejected(rejection.message, status: rejection.status)
        } catch let problem as TagRecords.Problem {
            return .rejected(problem.message, status: problem.status)
        } catch let problem as ItemCategories.Problem {
            return .rejected(problem.message, status: problem.status)
        } catch {
            AgentLog.write("\(request.method) \(request.path) 出错：\(error)")
            return .rejected("更改标签时出错，详细信息已记录在后台日志中", status: 500)
        }
    }
}
