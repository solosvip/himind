import Foundation
import Shared

/// GitHub 首页一次要全部项目的介绍、话题、原简介（GitHub这条线第 11 张）：它们在各自的文件夹里（.介绍.json、.原始数据.json），
/// 说明书也在原始数据里，几百个一起读要一两秒。读过的记在内存里，文件没动过就不再读；读文件不占着资料库，别的事照常走。
actor ProjectHomeDesk {
    private struct Known {
        let stamp: [Date?]
        let description: String?
        let topics: [String]
        let license: String?
        let intro: ProjectIntro?
    }

    private let library: Library
    private var known: [Int64: Known] = [:]
    /// 真去读过几个（检查用：没动过的不重读）
    private(set) var reads = 0

    init(library: Library) { self.library = library }

    func projects(only: Set<Int64>? = nil) async throws -> ProjectHomeAPI.Reply {
        let list = try await library.homeProjects(only: only)
        let chosen = try await library.writesIntros(), stopped = try await library.introsStopped()
        var projects: [ProjectHomeAPI.Project] = []
        for one in list {
            let facts = read(one)
            let state = await library.homeIntroState(queued: one.queued, written: facts.intro != nil, chosen: chosen, stopped: stopped)
            projects.append(.init(id: one.id, description: facts.description, topics: facts.topics, license: facts.license, intro: facts.intro,
                                  state: state, fresh: one.fresh))
        }
        if only == nil {
            let here = Set(list.map(\.id))
            known = known.filter { here.contains($0.key) }
        }
        return .init(projects: projects)
    }

    private func read(_ project: Library.HomeProject) -> Known {
        let files = [Library.rawDataFile, GitHubIntro.file].map { project.folder.appending(path: $0) }
        let stamp = files.map { (try? FileManager.default.attributesOfItem(atPath: $0.path))?[.modificationDate] as? Date }
        if let last = known[project.id], last.stamp == stamp { return last }
        reads += 1
        // 原始数据读不懂的（手改坏了）照样列着，只是没有这几样
        let page = (try? Data(contentsOf: files[0])).flatMap { try? JSONValue.parse($0) }.flatMap { try? GitHubProject($0["raw"]) }
        let facts = Known(stamp: stamp, description: page.flatMap { $0.description.isEmpty ? nil : $0.description }, topics: page?.topics ?? [],
                          license: page?.license, intro: GitHubIntro.read(in: project.folder))
        known[project.id] = facts
        return facts
    }
}

// 带 Origin 的一律不收：插件、网页都看不到用户收了哪些项目。
struct ProjectHomeRoutes: Sendable {
    typealias API = ProjectHomeAPI
    let desk: ProjectHomeDesk
    let library: Library

    func handle(_ request: Request) async -> Response {
        guard request.origin == nil else { return .rejected("这个接口只给 himind 窗口用", status: 403) }
        do {
            switch (request.method, request.path) {
            case ("GET", API.projects): return .encoded(try await desk.projects(only: try Self.ids(request.query["ids"])))
            case ("POST", API.shelve):
                _ = try RequestBody.fieldsOrEmpty(request.body, known: [])
                try await library.shelveProjects()
                return .encoded(["ok": true])
            case (_, let path) where API.paths.contains(path): return .rejected("\(path) 不收 \(request.method)", status: 405)
            default: return .rejected("没有这个接口：\(request.path)", status: 404)
            }
        } catch let rejection as Rejection {
            return .rejected(rejection.message, status: rejection.status)
        } catch {
            AgentLog.write("\(request.method) \(request.path) 出错：\(error)")
            return .rejected("读取 GitHub 项目时出错，详细信息已记录在后台日志中", status: 500)
        }
    }

    private static func ids(_ typed: String?) throws(Rejection) -> Set<Int64>? {
        guard let typed else { return nil }
        let parts = typed.split(separator: ",", omittingEmptySubsequences: false).map { Int64($0) }
        guard !parts.contains(nil) else { throw .badRequest("ids 要写项目的编号，用逗号隔开") }
        return Set(parts.compactMap { $0 })
    }
}
