import Foundation
import LocalAPI

// 验证用的常驻后台：只听本机，现在只管「开启语义搜索」。
// 用法：HiMindBackend --library <资料库文件夹> --service <向量服务/服务.py> --content <向量服务/测试内容.json> [--port 17861]
//
// GET  /status                 后台还活着没有、进程号、语义搜索的进度
// POST /semantic/enable        开始准备语义搜索（已经在准备或已经好了就只回进度）
// GET  /semantic/progress      进度：第几步、下载了多少、每步用时、最近的日志
// POST /semantic/search        {"text": "一句模糊的回忆"} → 前 5 条
// POST /semantic/check         跑一遍测试题，看每句应该搜到的那条排第几
// POST /semantic/stop-service  停掉向量服务（看下次搜索要多久把模型重新加载起来）

@main
struct BackendMain {
    static func main() async throws {
        let args = CommandLine.arguments
        func value(_ name: String) -> String? {
            guard let i = args.firstIndex(of: name), args.indices.contains(i + 1) else { return nil }
            return args[i + 1]
        }
        guard let library = value("--library"), let script = value("--service"), let content = value("--content") else {
            FileHandle.standardError.write(Data("用法：HiMindBackend --library <资料库> --service <服务.py> --content <测试内容.json> [--port 17861]\n".utf8))
            exit(2)
        }
        let port = UInt16(value("--port") ?? "") ?? 17861
        let semantic = SemanticSearch(library: URL(fileURLWithPath: library, isDirectory: true),
                                      serviceScript: URL(fileURLWithPath: script),
                                      testContent: URL(fileURLWithPath: content))
        let server = try LocalServer(port: port)

        struct Status: Encodable { let ok: Bool; let pid: Int32; let semantic: SemanticSearch.Progress }
        server.route("GET", "/status") { _ in .json(Status(ok: true, pid: getpid(), semantic: await semantic.snapshot())) }
        server.route("POST", "/semantic/enable") { _ in .json(await semantic.enable(), status: 202) }
        server.route("GET", "/semantic/progress") { _ in .json(await semantic.snapshot()) }
        server.route("POST", "/semantic/search") { request in
            struct Body: Decodable { let text: String }
            guard let body = try? JSONDecoder().decode(Body.self, from: request.body) else { return .error("要 {\"text\": \"…\"}", status: 400) }
            do { return .json(try await semantic.search(body.text)) } catch { return .error("\(error)", status: 409) }
        }
        server.route("POST", "/semantic/check") { _ in
            do { return .json(try await semantic.check()) } catch { return .error("\(error)", status: 409) }
        }
        server.route("POST", "/semantic/stop-service") { _ in
            await semantic.stopService()
            return .json(["ok": true])
        }
        server.start()
        print("本地接口在 http://127.0.0.1:\(port)，进程 \(getpid())")
        while true { try await Task.sleep(for: .seconds(3600)) }
    }
}
