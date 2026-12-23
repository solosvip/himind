import AppKit
import Foundation
import Shared

// 安装命令在替换应用前停旧后台、替换后启动新版；不打开窗口，不绕过系统的用户授权。
if CommandLine.arguments.dropFirst().first == "--agent-service" {
    let command = Array(CommandLine.arguments.dropFirst(2))
    Task {
        do {
            guard command.count == 1 else { throw ShellOptions.BadArgument(description: "--agent-service 后面要写 start 或 stop") }
            switch command[0] {
            case "start": try BackgroundService.start()
            case "stop": try await BackgroundService.stop()
            default: throw ShellOptions.BadArgument(description: "--agent-service 只认 start 或 stop")
            }
            exit(0)
        } catch let error as BackgroundService.ApprovalRequired {
            FileHandle.standardError.write(Data("\(error)\n".utf8))
            exit(3)
        } catch {
            FileHandle.standardError.write(Data("himind 后台管理：\(error)\n".utf8))
            exit(2)
        }
    }
    dispatchMain()
}

// 外框的入口（docs/adr/0009：Swift 只做薄外框）：开窗口、铺网页、接上网页和后台之间的桥。
let options: ShellOptions
do {
    options = try ShellOptions(arguments: Array(CommandLine.arguments.dropFirst()))
} catch {
    FileHandle.standardError.write(Data("himind 外框：\(error)\n".utf8))
    exit(2)
}
// 检查版的口子：别的 himind（用户在用的、没装进应用的外框）不认，免得被本机别的程序遥控
if options.checkControl != nil, !CheckControl.allowed(bundleID: Bundle.main.bundleIdentifier) {
    FileHandle.standardError.write(Data("himind 外框：只有检查版 himind 认 --check-control\n".utf8))
    exit(2)
}
// 检查版不连用户在用的后台
do { try CheckBuild.guardAgainstUserData(port: options.agentPort) } catch {
    FileHandle.standardError.write(Data("himind 外框：\(error)\n".utf8))
    exit(2)
}
let app = NSApplication.shared
let delegate = AppDelegate(options: options)
app.delegate = delegate
app.setActivationPolicy(options.background ? .accessory : .regular)
app.run()
