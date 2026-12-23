import Foundation
import Shared

// 找一遍本机 AI 工具（本机 AI 工具第 03 张，规格「找」「能不能用」）：名单上的每一家找出程序（ToolLocator），逐个核对（LocalToolCheck），
// 同一家找到几个时挑最好的——能用的先于用不了的，同样的挑版本最新的。上次用的那个下回先放进来一起核对，但不当成可信的。
// 叫它找时先回上次的结果，在后台找（正在找就不再起一回；快找没完又叫深找的，快找完了接着深找），找完记进资料库，关掉再开也先有上次的。
actor LocalToolSearch {
    private let library: Library
    private let catalog: [LocalToolSpec]
    /// 这一回找用的：临时文件夹 → 找的人、核对的人（检查里换成假的）
    typealias Tools = @Sendable (URL) -> (ToolLocator, LocalToolCheck)
    private let tools: Tools
    private var running: Task<Void, Never>?
    /// 正在找的是不是深找
    private var runningDeep = false
    /// 快找还没完时点了「重新找」：这一回完了接着深找一回（不能扔掉，用户点了没反应）
    private var deepNext = false
    private var last: Library.StoredLocalTools?

    /// 真找：用户真的主目录、登录 shell、装的程序
    static let system: Tools = { folder in (ToolLocator.system(in: folder), LocalToolCheck.system(home: FileManager.default.homeDirectoryForCurrentUser)) }

    init(library: Library, catalog: [LocalToolSpec] = LocalToolCatalog.all, tools: @escaping Tools) {
        self.library = library
        self.catalog = catalog
        self.tools = tools
    }

    /// 上次找到的、在不在找、上次找了哪里
    func current() async throws -> (local: [AIModelAPI.LocalTool], searching: Bool, looked: [String]) {
        let stored = try await stored()
        return (stored.tools, running != nil, stored.looked)
    }

    /// 起一回：deep 是点了「重新找」，找得更深。已经在找就不再起；正在快找时叫深找，快找完了接着深找
    func start(deep: Bool) {
        if running != nil {
            if deep && !runningDeep { deepNext = true }
            return
        }
        runningDeep = deep
        running = Task { [self] in
            await search(deep: deep)
            finish()
        }
    }

    /// 等找完（接着的那一回也算，检查用）
    func finished() async {
        while let task = running { await task.value }
    }

    private func finish() {
        running = nil
        if deepNext {
            deepNext = false
            start(deep: true)
        }
    }

    private func stored() async throws -> Library.StoredLocalTools {
        if let last { return last }
        let stored = try await library.storedLocalTools()
        last = stored
        return stored
    }

    private func search(deep: Bool) async {
        let folder = Scratch.path("找本机AI工具")
        defer { try? FileManager.default.removeItem(at: folder) }
        do { try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true) } catch {
            AgentLog.write("找本机 AI 工具：临时文件夹建不了：\(error)")
            return
        }
        let (locator, check) = tools(folder)
        let before = (try? await stored()) ?? Library.StoredLocalTools()
        let places = await locator.places(deep: deep)
        var result = Library.StoredLocalTools(looked: places.looked)
        for spec in catalog {
            var found = await locator.find(spec.program, in: places)
            if let used = before.used[spec.id], ToolLocator.isProgram(URL(filePath: used)) {
                found.add(URL(filePath: used))
                found.looked.append("上次用的：\(used)")
            }
            result.looked += found.looked.map { "\(spec.name) · \($0)" }
            var checked: [AIModelAPI.LocalTool] = []
            for file in found.files {
                let tool = await check.check(spec, file, in: folder)
                result.looked.append("\(spec.name) · 核对 \(file.path)：\(tool.version.map { "\($0)，" } ?? "")\(tool.note)")
                checked.append(tool)
            }
            guard let best = checked.min(by: Self.better) else { continue }
            result.tools.append(best)
            result.used[spec.id] = best.path
        }
        last = result
        do { try await library.saveLocalTools(result) } catch { AgentLog.write("找到的本机 AI 工具没记上：\(error)") }
    }

    /// 能用的先于用不了的（还没登录、版本太旧的比运行不了、不是原版的接近能用），同样的挑版本新的
    static func better(_ one: AIModelAPI.LocalTool, _ other: AIModelAPI.LocalTool) -> Bool {
        let order: [AIModelAPI.LocalToolState] = [.ready, .notLoggedIn, .tooOld, .broken, .notOfficial]
        let (a, b) = (order.firstIndex(of: one.state) ?? order.count, order.firstIndex(of: other.state) ?? order.count)
        if a != b { return a < b }
        return newer(one.version, than: other.version)
    }

    /// 1.5.23 比 1.5.9 新；报不出版本的最旧
    static func newer(_ one: String?, than other: String?) -> Bool {
        let parts = { (text: String?) in text?.split(separator: ".").map { Int($0) ?? 0 } ?? [] }
        let (a, b) = (parts(one), parts(other))
        for index in 0..<max(a.count, b.count) where (index < a.count ? a[index] : 0) != (index < b.count ? b[index] : 0) {
            return (index < a.count ? a[index] : 0) > (index < b.count ? b[index] : 0)
        }
        return a.count > b.count
    }
}
