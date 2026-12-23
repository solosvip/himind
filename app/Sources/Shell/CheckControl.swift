import Foundation
import Shared

// 检查版 himind 才有的口子（第 1 段第 05 张工单，全链路检查用）：检查脚本在本机开一个小服务（工具/全链路检查/检查口.py），
// 外框连过去领一个式子、在窗口的网页里算、把结果交回去，检查就看得到窗口里列了什么。
// 外框自己不听任何端口，只连本机；应用编号不是检查版的（用户在用的 himind、没装进应用的外框）不认 --check-control，一启动就退出。
// 交来的式子正好是 killWeb 那一句时不在网页里算：杀掉网页进程（待定第 144 张：看网页被系统关掉、外框重开以后回不回得到原来那一页）。
// addFiles 开头的后面是一串文件路径（JSON），当作松手拖进了窗口（真的拖要动鼠标，检查不占用户的键鼠；电脑上的文件第 01 张）。
@MainActor
final class CheckControl {
    nonisolated static func allowed(bundleID: String?) -> Bool { bundleID == CheckBuild.bundleID }
    /// 检查脚本交这一句：杀掉网页进程（WebController.killContentProcess），交回 true
    static let killWeb = "himind:kill-web"
    /// 这一句开头、后面跟着路径的 JSON 数组：当作拖进了这几个文件，交回 true
    static let addFiles = "himind:add-files:"

    /// 检查脚本交来的一个式子（可以是 Promise）
    struct Job: Decodable {
        let id: Int
        let expression: String
    }

    private let base: URL
    private let session: URLSession
    private let evaluate: @MainActor (String) async throws -> String?
    private let killWeb: @MainActor () -> Void
    private let addFiles: @MainActor ([URL]) -> Void
    private var task: Task<Void, Never>?

    /// evaluate：在网页里算式子，结果写成 JSON（WebController.evaluate）；killWeb：杀掉网页进程；configuration 给检查换成假的小服务
    init(port: UInt16, configuration: URLSessionConfiguration = .ephemeral, killWeb: @escaping @MainActor () -> Void = {},
         addFiles: @escaping @MainActor ([URL]) -> Void = { _ in },
         evaluate: @escaping @MainActor (String) async throws -> String?) {
        base = LocalEndpoint.url(port: port)
        session = URLSession(configuration: configuration)
        self.killWeb = killWeb
        self.addFiles = addFiles
        self.evaluate = evaluate
    }

    func start() {
        guard task == nil else { return }
        task = Task { [weak self] in
            while !Task.isCancelled {
                guard let self else { return }
                await self.serveOne()
            }
        }
    }

    func stop() {
        task?.cancel()
        task = nil
    }

    /// 领一件、算完、交回去。小服务那边一阵没活回 204，接着领；小服务还没开、已经关了，歇一下再来
    func serveOne() async {
        do {
            let (data, response) = try await session.data(from: base.appending(path: "next"))
            guard (response as? HTTPURLResponse)?.statusCode == 200 else { return }
            let job = try JSONDecoder().decode(Job.self, from: data)
            var answer: [String: Any] = ["id": job.id]
            if job.expression == Self.killWeb {
                killWeb()
                answer["json"] = "true"
            } else if job.expression.hasPrefix(Self.addFiles),
                      let paths = try? JSONDecoder().decode([String].self, from: Data(job.expression.dropFirst(Self.addFiles.count).utf8)) {
                addFiles(paths.map { URL(filePath: $0) })
                answer["json"] = "true"
            } else {
                do { answer["json"] = try await evaluate(job.expression) ?? NSNull() } catch { answer["error"] = String(describing: error) }
            }
            var request = URLRequest(url: base.appending(path: "result"))
            request.httpMethod = "POST"
            request.httpBody = try JSONSerialization.data(withJSONObject: answer)
            _ = try await session.data(for: request)
        } catch {
            try? await Task.sleep(for: .milliseconds(200))
        }
    }
}
