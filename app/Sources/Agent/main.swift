import AppKit
import Foundation
import Shared

// 常驻后台的入口：读参数，打开资料库，开始听本地接口，一直开着。
// 先看是不是 ssh 叫起来问服务器密码的（备份到服务器用密码登录时，见 AskPass）：是就答一句马上退出，什么别的都不做。
if let answer = AskPass.answer(environment: ProcessInfo.processInfo.environment, prompt: CommandLine.arguments.dropFirst().first) {
    FileHandle.standardOutput.write(Data((answer + "\n").utf8))
    exit(0)
}
do {
    let options = try AgentOptions(arguments: Array(CommandLine.arguments.dropFirst()), home: FileManager.default.homeDirectoryForCurrentUser)
    try CheckBuild.guardAgainstUserData(port: options.port, sharingPort: options.sharingPort, usesUserLibrary: options.usesUserLibrary)
    // 好久没备份成时发系统通知：只有装好的 himind 开着用户的资料库时发，检查版、裸后台不发
    let notifies = AppBuild.isInstalled && options.usesUserLibrary
    Scratch.sweep()
    let agent = try AgentService.start(library: options.library, port: options.port,
                                       network: options.offline ? Downloads.offlineNetwork : Downloads.network,
                                       phoneList: options.phoneFolder.map(PhoneList.folder) ?? RemindersList.system(), phoneEvery: options.phoneEvery,
                                       telegramBase: options.telegram, sftpCommand: options.sftpCommand,
                                       backupNotifier: notifies ? SystemNotifier() as any BackupNotifier : SilentNotifier(),
                                       // 从备份还原拿回了数据库：退出，系统照开机自启的 KeepAlive 马上再开起来，开的时候换上（检查版没登记自启，全链路检查自己再开）
                                       restart: {
                                           AgentLog.write("从备份还原：退出，等系统再开起来")
                                           exit(0)
                                       },
                                       memory: options.memory, stallSwitch: options.stallSwitch,
                                       // 找本机 AI 工具：和发通知一样只给装好的 himind 开着用户的资料库时（检查版、裸后台不找）
                                       localTools: notifies ? LocalToolSearch.system : nil,
                                       // 共享给本机其他程序的那个服务（docs/adr/0018）：正式的 17862，检查写的或者系统挑的
                                       sharingPort: options.sharingPort,
                                       // 提示词那一页九张工单做完以前，用户正在用的 himind 里不给用（第 09 张删掉这一行）
                                       prompts: !options.usesUserLibrary)
    let sharingPort = agent.sharingServer.map { "，共享端口 \($0.port)" } ?? "，共享端口没开起来"
    FileHandle.standardOutput.write(Data("himind 后台开着：资料库 \(options.library.path)，端口 \(agent.port)\(sharingPort)\n".utf8))
    if options.savesLocation {
        // 这一版以前装的：补记资料库放哪（第 1 段第 36 张），外框下回打开就不当成第一次
        do { try LibraryLocation.save(options.library, home: FileManager.default.homeDirectoryForCurrentUser) } catch { AgentLog.write("资料库放哪没记成：\(error)") }
    }
    // 浏览器插件跟着 himind 走（插件跟着himind走第 01 张）：应用里那份放进 himind 自己的固定文件夹，和它一样就不动、升级了就整份换新；
    // 和发通知一样只给装好的 himind 开着用户的资料库时做，检查版、裸后台不碰用户的文件夹
    if notifies, let bundled = PluginHome.bundled() {
        do {
            if try PluginHome.install(from: bundled, to: PluginHome.folder(home: FileManager.default.homeDirectoryForCurrentUser)) {
                AgentLog.write("浏览器插件放进了固定文件夹：\(PluginHome.version(at: bundled) ?? "版本没读出来")")
            }
        } catch { AgentLog.write("浏览器插件没放进固定文件夹：\(error)") }
    }
    // 卡住了自己重启（待定 33）：主线程或资料库连着 stallLimit 没回话，或者窗口发信号说它不回话，
    // 记下什么时候、卡在哪、各条线停在哪，再退出；系统照 KeepAlive 马上再开起来（检查版没登记自启，检查自己再开）
    let restarts = RestartLog(root: options.library)
    // 隔多久问一回：平时 10 秒；检查把 limit 调短时跟着短（limit 的一半），不然要等到下一回问才看得出
    let watch = StallWatch(probes: [.mainThread, .library(agent.library)], every: min(10, options.stallLimit / 2), limit: options.stallLimit) { stall in
        let entry = restarts.write(stall, at: Date()) { RestartLog.sampleSelf(into: $0, limit: options.sampleLimit) }
        AgentLog.write("\(stall.part)：\(stall.seconds) 秒没有回话，记下了（\(entry.sample ?? "各条线停在哪没采到")），退出等系统再开")
        exit(3)
    }
    watch.start()
    let fromWindow = watch.reportOnSignal(AgentStatus.stallSignal, part: "窗口发现没有响应")
    withExtendedLifetime((agent, watch, fromWindow)) {
        if AppBuild.isInstalled && options.usesUserLibrary {
            // 不出程序坞图标、也不出菜单栏图标；开着 NSApplication 是为了接住系统交来的「打开 himind」（AgentApp）
            let application = NSApplication.shared
            let delegate = AgentApp()
            application.setActivationPolicy(.accessory)
            application.delegate = delegate
            withExtendedLifetime(delegate) { application.run() }
        } else {
            // 裸后台、检查版不登记登录项。
            // 不能用 dispatchMain()：看不见的网页（HiddenPage，拍封面、试放会动的网页）要在跑着 RunLoop 的主线程上开，那样挂着一开就崩
            CFRunLoopRun()
        }
    }
} catch {
    AgentLog.write("\(error)")
    exit(2)
}
