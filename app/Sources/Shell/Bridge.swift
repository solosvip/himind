import AppKit
import Shared

// 网页和后台之间的桥（docs/adr/0007）：网页要的东西经这里转给后台、结果送回网页；后台在不在、有新东西、
// 窗口在不在前台，也从这里告诉网页。消息的样子在 BridgeMessage。只认 WindowAPI.forwarded 里的路，
// 网页里就算混进了别的脚本，也碰不到插件的收件。
@MainActor
final class Bridge {
    let client: AgentClient
    private let send: @MainActor ([String: Any]) -> Void
    let reveal: @MainActor (URL) -> Void
    let open: @MainActor (URL) -> Void
    private let chrome: @MainActor (URL) async -> String?
    /// 放好浏览器插件再给出它的固定文件夹（PluginHome.prepared；检查版放进临时的家目录）
    private let plugin: @MainActor () throws -> URL
    private let copy: @MainActor (String) -> Void
    private let saver: ImageSaver
    private let pick: @MainActor (BridgeMessage.Pick) async -> URL?
    private let pickExport: @MainActor (BridgeMessage.Place.Purpose, URL) async -> URL?
    /// 这次开着时外框存过的图：「在访达中显示」只认这些，网页给不了别的路径
    private var saved: Set<String> = []
    /// 这次开着时 place 给过网页的导出文件夹（设置里定的、面板里选的、退回的「下载」）：
    /// 存图只往这些里面存，导出好的在访达里显示只认这里面的（媒体下载第 04 张、下载与导出「导出放哪」）
    private var exportFolders: Set<String> = []
    private var ready = false
    private var online: Bool?
    /// 后台没开是因为要用户在系统设置里允许（待定 07）
    private var approval = false
    /// 后台卡住了、正在叫它重来（AgentPulse，待定 33）：这期间连不上也说「正在重启」，不说「后台没开」
    private var restarting = false
    private var active = false
    /// 网页重新加载一次加一：旧网页的请求回来时网页已经换了，就不交（新网页的编号又从 1 排起，会对错号）
    private var generation = 0
    /// 第一次打开、资料库还没定放哪（第 1 段第 36 张）：网页说 ready 时先叫它出第一屏；不是第一次打开是 nil
    var setup: LibrarySetup?
    /// 拖进来的文件收着的那一批（网页点「取消添加」叫停它）
    var importer: LocalImport?
    /// 插件「在 himind 里看」要打开的那一条：网页还没准备好（刚打开 himind、正在重新加载）先记着，网页说 ready 以后再说
    private var unshown: ShowLink?

    /// send：把一条消息交给网页（WebController.send；检查里收进一个数组）。
    /// reveal：在访达里选中这个文件夹、文件；open：用浏览器打开网上的地址；chrome：用 Chrome 打开，打开了回 nil、打不开回为什么；
    /// copy：放进剪贴板（这四样检查里都换成记下来，不真的开、不动剪贴板）；plugin：放好浏览器插件、给出它的固定文件夹；
    /// saver：导出的东西默认放进哪个文件夹（平时是「下载」，检查里是临时文件夹）；
    /// pick：弹面板让用户选一个文件夹或文件，点了取消回 nil（检查里换成直接回一个临时文件夹，或者当点了取消）；
    /// pickExport：弹面板选导出到哪个文件夹，从第二个参数那个文件夹打开（检查里同 pick）
    init(client: AgentClient, reveal: @escaping @MainActor (URL) -> Void = { NSWorkspace.shared.activateFileViewerSelecting([$0]) },
         open: @escaping @MainActor (URL) -> Void = { NSWorkspace.shared.open($0) },
         chrome: @escaping @MainActor (URL) async -> String? = { await ChromeOpener.open($0) },
         plugin: @escaping @MainActor () throws -> URL = { try PluginHome.prepared(home: FileManager.default.homeDirectoryForCurrentUser) },
         copy: @escaping @MainActor (String) -> Void = Bridge.pasteboard,
         saver: ImageSaver = ImageSaver(folder: ImageSaver.downloads),
         pick: @escaping @MainActor (BridgeMessage.Pick) async -> URL? = { await FilePicker.pick($0, over: nil) },
         pickExport: @escaping @MainActor (BridgeMessage.Place.Purpose, URL) async -> URL? = { await FilePicker.pickExport($0, from: $1, over: nil) },
         send: @escaping @MainActor ([String: Any]) -> Void) {
        self.client = client
        self.reveal = reveal
        self.open = open
        self.chrome = chrome
        self.plugin = plugin
        self.copy = copy
        self.saver = saver
        self.pick = pick
        self.pickExport = pickExport
        self.send = send
    }

    /// 网页发来的（红绿灯、拖窗口的那几样外框自己接，不经这里）
    func receive(_ message: BridgeMessage.Incoming) {
        switch message {
        case .ready:
            // 网页刚开好（或重新加载过）：把现在的样子说一遍
            ready = true
            // 第一次打开先说 setup、再说窗口在不在前台：网页听到其中一句才决定出第一屏还是主界面，主界面不先闪一下
            if let setup, !setup.done { send(BridgeMessage.setup(setup.current())) }
            send(BridgeMessage.active(active))
            if restarting { send(BridgeMessage.agent(online: false, restarting: true)) } else if let online { send(BridgeMessage.agent(online: online, approval: approval)) }
            if let link = unshown {
                unshown = nil
                send(BridgeMessage.show(link))
            }
        case .request(let id, let method, let path, let body):
            let asked = generation
            Task {
                let reply = await forward(id: id, method: method, path: path, body: body)
                if asked == generation { send(reply) }
            }
        case .reveal(let id, let what):
            let asked = generation
            Task {
                let reply = await show(id: id, what)
                if asked == generation { send(reply) }
            }
        case .save(let id, let image, let format, let name, let folder):
            guard let saver = exportSaver(folder) else { return send(BridgeMessage.response(id: id, status: 400, body: Self.error(Self.unknownFolder))) }
            let asked = generation
            Task {
                let reply = await save(id: id, image: image, format: format, name: name, into: saver)
                if asked == generation { send(reply) }
            }
        case .saveOriginal(let id, let src, let format, let name, let folder):
            guard let saver = exportSaver(folder) else { return send(BridgeMessage.response(id: id, status: 400, body: Self.error(Self.unknownFolder))) }
            let asked = generation
            Task {
                let reply = await saveOriginal(id: id, src: src, format: format, name: name, into: saver)
                if asked == generation { send(reply) }
            }
        case .saveDragged(let id, let item, let name, let folder):
            guard let saver = exportSaver(folder) else { return send(BridgeMessage.response(id: id, status: 400, body: Self.error(Self.unknownFolder))) }
            let asked = generation
            Task {
                let reply = await saveDragged(id: id, item: item, name: name, into: saver)
                if asked == generation { send(reply) }
            }
        case .refused(let id, let reason):
            send(BridgeMessage.response(id: id, status: 400, body: Self.error(reason)))
        case .open(let url):
            open(url)
        case .chrome(let id, let url):
            let asked = generation
            Task {
                let problem = await chrome(url)
                let reply = problem.map { BridgeMessage.response(id: id, status: 409, body: Self.error($0)) }
                    ?? BridgeMessage.response(id: id, status: 200, body: Data("{}".utf8))
                if asked == generation { send(reply) }
            }
        case .copy(let text):
            copy(text)
        case .cancelAdding:
            importer?.cancel()
        case .pick(let id, let what):
            let asked = generation
            Task {
                let picked = await pick(what).map { what.isFolder ? Self.folderPath($0) : $0.path }
                let chosen: Any = picked ?? NSNull()
                let body = (try? JSONSerialization.data(withJSONObject: ["path": chosen])) ?? Data()
                if asked == generation { send(BridgeMessage.response(id: id, status: 200, body: body)) }
            }
        case .place(let id, let how):
            let asked = generation
            Task {
                let reply = await place(id: id, how)
                if asked == generation { send(reply) }
            }
        case .library(let id, let action):
            let asked = generation
            Task {
                let reply = await library(id: id, action)
                if asked == generation { send(reply) }
            }
        case .controls, .traffic, .menu:
            break
        }
    }

    /// 网页重新加载了：等它再说 ready
    func reset() {
        ready = false
        generation += 1
    }

    /// 插件提示里点了「在 himind 里看」（ShowLink）：叫网页到那个来源、打开这一条；网页还没准备好先记着（只记最后一回点的）
    func showItem(_ link: ShowLink) {
        guard ready else {
            unshown = link
            return
        }
        send(BridgeMessage.show(link))
    }

    func agent(_ signal: AgentWatch.Signal) {
        switch signal {
        case .online(let on):
            // 重开好了、推送连上：先当好了（还卡着的话 AgentPulse 下一回再说）；断开的那几秒照旧说正在重启
            if on { restarting = false }
            online = on
            approval = false
            if ready { send(BridgeMessage.agent(online: on && !restarting, restarting: restarting)) }
        case .approval:
            online = false
            approval = true
            restarting = false
            if ready { send(BridgeMessage.agent(online: false, approval: true)) }
        case .changed(let ids):
            if ready { send(BridgeMessage.changed(ids)) }
        case .categories:
            if ready { send(BridgeMessage.categories) }
        case .knowledge(let pages):
            if ready { send(BridgeMessage.knowledge(pages)) }
        case .prompts(let ids):
            if ready { send(BridgeMessage.prompts(ids)) }
        case .assistant:
            if ready { send(BridgeMessage.assistant) }
        }
    }

    /// 后台卡住不回话（真）、不再这么说（假）：AgentPulse 说的。online 只记推送那条连没连上，这里不改它：
    /// 假的时候照它说——连着就告诉网页连上了（全部重取），断着就是「后台没开」
    func stalled(_ on: Bool) {
        restarting = on
        guard ready else { return }
        send(on ? BridgeMessage.agent(online: false, restarting: true) : BridgeMessage.agent(online: online ?? false, approval: approval))
    }

    func setActive(_ on: Bool) {
        active = on
        if ready { send(BridgeMessage.active(on)) }
    }

    func forward(id: Int, method: String, path: String, body: String?) async -> [String: Any] {
        // 只认「/v1/…」这样的路：写成整个网址（http://别处/v1/items）的不转，外框不替网页去连别的地方
        guard path.hasPrefix("/"), let parts = URLComponents(string: path), parts.scheme == nil, parts.host == nil,
              WindowAPI.forwarded.contains(parts.path) else {
            return BridgeMessage.response(id: id, status: 403, body: Self.error("外框不转这条路：\(path)"))
        }
        do {
            let reply = try await client.send(method, path, body: body.map { Data($0.utf8) })
            return BridgeMessage.response(id: id, status: reply.status, body: reply.body)
        } catch {
            return BridgeMessage.response(id: id, status: 0, body: Self.error("无法连接后台"))
        }
    }

    /// 在访达里显示：资料库在哪问后台（资料库能被挪走，外框不自己记），文件夹在才开访达
    func show(id: Int, _ what: BridgeMessage.Reveal) async -> [String: Any] {
        switch what {
        case .library:
            guard let reply = try? await client.send("GET", SettingsAPI.library) else {
                return BridgeMessage.response(id: id, status: 0, body: Self.error("无法连接后台"))
            }
            guard reply.status == 200, let library = try? WindowAPI.decoder.decode(SettingsAPI.Library.self, from: reply.body) else {
                return BridgeMessage.response(id: id, status: reply.status == 200 ? 500 : reply.status, body: Self.error("未能获取资料库的位置"))
            }
            var isFolder: ObjCBool = false
            guard FileManager.default.fileExists(atPath: library.path, isDirectory: &isFolder), isFolder.boolValue else {
                return BridgeMessage.response(id: id, status: 404, body: Self.error("资料库文件夹不存在：\(library.path)"))
            }
            reveal(URL(filePath: library.path, directoryHint: .isDirectory))
            return BridgeMessage.response(id: id, status: 200, body: reply.body)
        case .plugin:
            // 浏览器插件的固定文件夹：外框自己放好（第一次打开时后台可能还没起来），后台没开也行
            do {
                let folder = try plugin()
                reveal(folder)
                return BridgeMessage.response(id: id, status: 200, body: Self.path(folder.path))
            } catch {
                let reason = (error as? CustomStringConvertible)?.description ?? error.localizedDescription
                return BridgeMessage.response(id: id, status: 500, body: Self.error("插件文件夹没准备好：\(reason)"))
            }
        case .item(let item):
            return await showItem(id: id, item)
        case .prompt(let prompt):
            return await showPlace(id: id, PromptAPI.place, prompt, "这条提示词")
        case .report(let report):
            return await showPlace(id: id, ReportAPI.place, report, "这份报告")
        case .original(let item):
            return await openOriginal(id: id, item)
        case .saved(let path):
            guard saved.contains(path), FileManager.default.fileExists(atPath: path) else {
                return BridgeMessage.response(id: id, status: 404, body: Self.error("此文件不存在，可能已被移动或删除"))
            }
            reveal(URL(filePath: path))
            return BridgeMessage.response(id: id, status: 200, body: Self.path(path))
        case .exported(let path):
            // 只认选过的导出文件夹里面的，不认「..」绕出去的；面板给的和后台回的写法不一样（符号链接、/private/tmp）也认得
            let real = Self.realPath(path)
            var folders = exportFolders
            // 外框重开过就没记着那次选的：后台在导、刚导完的那批导到哪也认（防：导着的时候重开 himind，点「打开文件夹」说不在了）
            if !Self.inside(real, folders), let reply = try? await client.send("GET", ExportAPI.state), reply.status == 200,
               let folder = (try? WindowAPI.decoder.decode(ExportAPI.State.self, from: reply.body))?.folder {
                folders.insert(Self.realPath(folder))
            }
            guard Self.inside(real, folders), !path.split(separator: "/").contains(".."), FileManager.default.fileExists(atPath: path) else {
                return BridgeMessage.response(id: id, status: 404, body: Self.error("导出的文件夹不存在，可能已被移动或删除"))
            }
            reveal(URL(filePath: path))
            return BridgeMessage.response(id: id, status: 200, body: Self.path(path))
        }
    }

    /// 第一次打开时资料库放哪：换一个位置、就放这里；不是第一次打开、已经定好了的不照办
    func library(id: Int, _ action: BridgeMessage.LibraryAction) async -> [String: Any] {
        guard let setup else { return BridgeMessage.response(id: id, status: 409, body: Self.error("资料库的位置已设置")) }
        do {
            switch action {
            case .pick:
                let offer: Any = try await setup.choose()?.json ?? NSNull()
                return BridgeMessage.response(id: id, status: 200, body: (try? JSONSerialization.data(withJSONObject: offer, options: .fragmentsAllowed)) ?? Data())
            case .use(let path):
                try setup.use(path)
                return BridgeMessage.response(id: id, status: 200, body: Self.path(path))
            }
        } catch {
            return BridgeMessage.response(id: id, status: error.status, body: Self.error(error.message))
        }
    }

    /// 导出放哪（下载与导出「导出放哪」）：不问的照设置里的文件夹，找不到了（移动硬盘拔了、换了电脑）退回「下载」；
    /// 每次询问的、设置里点「其他文件夹」的弹面板，从设置里的文件夹打开。给出去的记进 exportFolders：之后存图、在访达里显示只认这些
    func place(id: Int, _ how: BridgeMessage.Place) async -> [String: Any] {
        let home = saver.folder
        let last = how.folder.isEmpty ? nil : URL(filePath: how.folder, directoryHint: .isDirectory)
        let found = last.flatMap { Self.isFolder($0) ? $0 : nil }
        let chosen: URL
        if how.ask || how.purpose == .setting {
            if found == nil { try? FileManager.default.createDirectory(at: home, withIntermediateDirectories: true) }
            guard let picked = await pickExport(how.purpose, found ?? home) else {
                return BridgeMessage.response(id: id, status: 200, body: (try? JSONSerialization.data(withJSONObject: ["path": NSNull()])) ?? Data())
            }
            chosen = picked
        } else if let found {
            chosen = found
        } else {
            // 「下载」（检查版的临时文件夹）没有就建上：整条导出时后台往里写
            try? FileManager.default.createDirectory(at: home, withIntermediateDirectories: true)
            chosen = home
        }
        let path = Self.folderPath(chosen)
        exportFolders.insert(Self.realPath(path))
        // 「下载」网页写成「下载」、设置里记成空字（换了电脑照样指着「下载」）；别处恰好也叫「下载」的文件夹不算
        let answer: [String: Any] = ["path": path, "downloads": Self.realPath(path) == Self.realPath(Self.folderPath(home)),
                                     "fell_back": !how.ask && how.purpose != .setting && last != nil && found == nil]
        return BridgeMessage.response(id: id, status: 200, body: (try? JSONSerialization.data(withJSONObject: answer)) ?? Data())
    }

    /// 导出到 folder（place 给过的）的 ImageSaver；不写是「下载」；没给过的不认（网页给不了任意路径让外框往里写）
    private func exportSaver(_ folder: String?) -> ImageSaver? {
        guard let folder else { return self.saver }
        guard exportFolders.contains(Self.realPath(folder)) else { return nil }
        return ImageSaver(folder: URL(filePath: folder, directoryHint: .isDirectory))
    }

    private static let unknownFolder = "无法导出到此文件夹，请重新选择"

    private static func isFolder(_ url: URL) -> Bool {
        var folder: ObjCBool = false
        return FileManager.default.fileExists(atPath: url.path(percentEncoded: false), isDirectory: &folder) && folder.boolValue
    }

    /// 导出一张图：原图从后台要（和窗口里画的是同一张），交给 ImageSaver 存（PNG 在后台线程转，不卡窗口）
    func save(id: Int, image: ListImage, format: ImageSaver.Format, name: String, into saver: ImageSaver? = nil) async -> [String: Any] {
        guard let reply = try? await client.send("GET", image.requestPath) else {
            return BridgeMessage.response(id: id, status: 0, body: Self.error("无法连接后台"))
        }
        guard reply.status == 200 else {
            return BridgeMessage.response(id: id, status: 404, body: Self.error("资料库中找不到此图片"))
        }
        return await store(id: id, data: reply.body, format: format, name: name, into: saver ?? self.saver)
    }

    /// 存只记了原地址的图或动图（待定第 42 张）：叫后台核对地址、从原网站下原尺寸那份（OriginalAPI），下回来照存本地的那样存；
    /// 后台说没有这张、原图已无法访问，原话交给网页
    func saveOriginal(id: Int, src: String, format: ImageSaver.Format, name: String, into saver: ImageSaver? = nil) async -> [String: Any] {
        let body = (try? JSONEncoder().encode(OriginalAPI.Request(src: src))) ?? Data()
        guard let reply = try? await client.send("POST", OriginalAPI.path, body: body) else {
            return BridgeMessage.response(id: id, status: 0, body: Self.error("无法连接后台"))
        }
        guard reply.status == 200 else { return BridgeMessage.response(id: id, status: reply.status, body: reply.body) }
        return await store(id: id, data: reply.body, format: format, name: name, into: saver ?? self.saver)
    }

    /// 把一条电脑上的图片的原件照原样拷进导出到的文件夹
    func saveDragged(id: Int, item: Int64, name: String, into saver: ImageSaver) async -> [String: Any] {
        switch await originalFile(id: id, item) {
        case .failed(let reply): return reply
        case .at(let original): return await store(id: id) { try saver.keep(original, name: name) }
        }
    }

    /// 交给 ImageSaver 存进导出到的文件夹，记下存了哪个（之后只给在访达里显示这些）
    private func store(id: Int, data: Data, format: ImageSaver.Format, name: String, into saver: ImageSaver) async -> [String: Any] {
        await store(id: id) { try saver.save(data, as: format, name: name) }
    }

    /// 在后台线程写一个文件，记下存到哪、回给网页
    private func store(id: Int, _ write: @escaping @Sendable () throws -> URL) async -> [String: Any] {
        do {
            let file = try await Task.detached { try write() }.value
            let path = file.path(percentEncoded: false)
            saved.insert(path)
            return BridgeMessage.response(id: id, status: 200, body: Self.path(path))
        } catch let failure as ImageSaver.Failure {
            return BridgeMessage.response(id: id, status: 500, body: Self.error(failure.description))
        } catch {
            return BridgeMessage.response(id: id, status: 500, body: Self.error("无法写入：\(error)"))
        }
    }

    /// 认出真正指着哪再比（符号链接、/private 开头的写法都换成同一种）
    static func realPath(_ path: String) -> String {
        folderPath(URL(filePath: path).resolvingSymlinksInPath())
    }

    private static func inside(_ path: String, _ folders: Set<String>) -> Bool {
        folders.contains { path == $0 || path.hasPrefix($0 == "/" ? "/" : $0 + "/") }
    }

    /// 文件夹的完整路径，不带最后那个 /（后台、网页都照这样比）
    static func folderPath(_ url: URL) -> String {
        let path = url.path(percentEncoded: false)
        return path.count > 1 && path.hasSuffix("/") ? String(path.dropLast()) : path
    }

    static func path(_ path: String) -> Data {
        (try? JSONSerialization.data(withJSONObject: ["path": path])) ?? Data()
    }

    /// 放进系统剪贴板，换掉原来的（和访达的「拷贝」一样只留这一份）。
    /// 检查版放进一块自己的剪贴板（名字是它的应用编号，全链路检查从那里读），跑检查时不冲掉用户剪贴板里的东西
    static func pasteboard(_ text: String) {
        let board = CheckBuild.isRunning ? NSPasteboard(name: NSPasteboard.Name(CheckBuild.bundleID)) : .general
        board.clearContents()
        board.setString(text, forType: .string)
    }

    static func error(_ message: String) -> Data {
        (try? JSONSerialization.data(withJSONObject: ["error": message])) ?? Data()
    }
}
