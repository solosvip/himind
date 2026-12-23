import AppKit
import Foundation
import Shared

// 打开 himind：找到应用里带的网页，开窗口，连上后台（AgentClient），一直等后台的推送（AgentWatch）。
@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private let options: ShellOptions
    private var window: MainWindow?
    private var watch: AgentWatch?
    private var pulse: AgentPulse?
    private var control: CheckControl?
    private var bridge: Bridge?
    private var importer: LocalImport?
    /// 打开 himind 的就是「在 himind 里看」时，链接比窗口、桥先到（ShowLink）：先记着，桥有了交给它
    private var unshown: ShowLink?
    private let commands = WindowCommands()

    init(options: ShellOptions) {
        self.options = options
    }

    /// 网页在哪：--web 指的，或者应用里带的 Contents/Resources/web
    var webRoot: URL? {
        let root = options.web ?? Bundle.main.resourceURL?.appending(path: "web", directoryHint: .isDirectory)
        guard let root, FileManager.default.fileExists(atPath: root.appending(path: "index.html").path) else { return nil }
        return root
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        guard let root = webRoot else {
            FileHandle.standardError.write(Data("himind 外框：没找到网页（应用里没带，也没给 --web <文件夹>）\n".utf8))
            exit(2)
        }
        NSApp.mainMenu = MainMenu.build(commands: commands)
        let client = AgentClient(port: options.agentPort)
        let web = WebController(root: root, client: client, forChecks: options.background, inspectable: options.web != nil || options.background)
        let fixedFolder = options.pickFolder, quiet = options.background || CheckBuild.isRunning
        let checkHome = FileManager.default.temporaryDirectory.appending(path: "himind-检查版家目录", directoryHint: .isDirectory)
        let bridge = Bridge(client: client, chrome: { url in
            quiet ? nil : await ChromeOpener.open(url)  // 检查版当作开好了、不真的开：不碰用户的 Chrome
        }, plugin: {
            // 浏览器插件的固定文件夹：检查版放进临时的家目录，不碰用户的
            try PluginHome.prepared(home: quiet ? checkHome : FileManager.default.homeDirectoryForCurrentUser)
        }, saver: ImageSaver(folder: options.saveFolder()), pick: { [weak self] what in
            if what.isFolder, let fixedFolder { return fixedFolder }  // 选备份的文件夹
            return quiet ? nil : await FilePicker.pick(what, over: self?.window)  // 检查绝不弹面板等人点
        }, pickExport: { [weak self] purpose, from in
            if let fixedFolder { return fixedFolder }  // 导出到哪：检查给的临时文件夹
            return quiet ? nil : await FilePicker.pickExport(purpose, from: from, over: self?.window)
        }) { [weak web] message in web?.send(message) }
        let window = MainWindow(web: web, remembersFrame: !options.background)
        let importer = LocalImport(client: client) { [weak web] message in web?.send(message) }
        bridge.importer = importer
        self.importer = importer
        web.webView.onFiles = { [weak importer] files in importer?.add(files) }
        commands.addFiles = { [weak self, weak importer] in
            if quiet { return }  // 检查绝不弹面板等人点
            Task { @MainActor in importer?.add(await FilePicker.pickFiles(over: self?.window)) }
        }
        web.onMessage = { bridge.receive($0) }
        web.onReload = { bridge.reset() }
        web.onTraffic = { [weak window] point in window?.placeTrafficLights(at: point) }
        web.onMenu = { [commands] state in commands.state = state }
        commands.send = { [weak web] message in web?.send(message) }
        window.onActive = { bridge.setActive($0) }
        let lifecycle = AgentLifecycle(probe: { try await client.buildState() }, start: { try BackgroundService.start() },
                                       restart: { try await BackgroundService.restart() })
        // 开发端口、检查版都不管理登录项，照旧由检查自己启动后台。
        let managed = AppBuild.isInstalled && options.agentPort == LocalEndpoint.defaultPort
        let prepare: (@MainActor () async throws -> Void)?
        if managed { prepare = { try await lifecycle.ensureReady() } } else { prepare = nil }
        // 后台进程还在、却卡住不回话（待定 33）：隔一会儿问一回，答不上来告诉网页「正在重启」、叫它重来
        let patience = options.pulse
        let ask: @MainActor @Sendable () async -> AgentPulse.Answer = { await client.pulse(patience: patience) }
        // 屏幕关着时没等到回话不算数（待定 74）；检查版不看这个：半夜屏幕关着也要跑得了「卡住」那一段
        let pulse = AgentPulse(every: .seconds(patience), dark: { managed && CGDisplayIsAsleep(CGMainDisplayID()) != 0 }, ask: ask,
                               rescue: { pid in await AgentRescue.run(pid: pid, managed: managed, wait: .seconds(patience * 2), ask: ask) }) { bridge.stalled($0) }
        let watch = AgentWatch(client: client, prepare: prepare, met: { pulse.met(pid: $0) }) { bridge.agent($0) }
        // 第一次打开（第 1 段第 36 张）：先在网页里问资料库放哪，定了才登记后台、连上；这一版以前装的后台登记过，不问
        let home = FileManager.default.homeDirectoryForCurrentUser
        if LibrarySetup.needed(managed: managed, home: home) {
            bridge.setup = LibrarySetup(home: home, pick: { [weak self] in await FilePicker.pickLibrary(over: self?.window) }, chosen: {
                watch.start()
                pulse.start()
            })
        } else {
            watch.start()
            pulse.start()
        }
        self.window = window
        self.bridge = bridge
        if let link = unshown {
            unshown = nil
            bridge.showItem(link)
        }
        self.watch = watch
        self.pulse = pulse
        if let port = options.checkControl {
            let control = CheckControl(port: port, killWeb: { [weak web] in web?.killContentProcess() },
                                       addFiles: { [weak importer] files in importer?.add(files) }) { [weak web] expression in
                try await web?.evaluate(expression)
            }
            control.start()
            self.control = control
        }
        if options.background {
            window.orderBack(nil)  // 检查用：放在别的窗口后面，不挡人；被挡住也照常画
        } else if NSApp.isActive {
            window.makeKeyAndOrderFront(nil)
        } else {
            window.orderBack(nil)  // open -g 时尊重不抢前台的要求。
        }
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }

    func applicationWillTerminate(_ notification: Notification) { importer?.quit() }

    /// 插件里点「打开 himind」（himind://open，待定 33）：窗口开着就拿到最前面；没开着的，系统先把 himind 开起来再交到这里。
    /// 点的是「在 himind 里看」（himind://open?source=…&item=…，ShowLink）的，再叫网页打开那一条
    func application(_ application: NSApplication, open urls: [URL]) {
        guard urls.contains(where: { $0.scheme == AppAddress.scheme }) else { return }
        NSApp.activate()
        window?.makeKeyAndOrderFront(nil)
        guard let link = urls.compactMap(ShowLink.init).last else { return }
        if let bridge { bridge.showItem(link) } else { unshown = link }
    }
}
