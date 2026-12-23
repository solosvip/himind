import Foundation
import Shared

// 外框启动时读的几个参数。平时都不写：网页用应用里带的那份，后台在 17861。
//   --web <文件夹>       用这个文件夹里打包好的网页（开发时指到 web/dist）
//   --agent-port <端口>  后台在这个端口（检查版 himind 连自己开的后台，绝不连 17861）
//   --background         检查用：不出现在程序坞、不抢前台，窗口被挡住也照常画；不记窗口位置大小、网页数据不落盘，
//                        每次都是 1280×800 的新窗口，检查跑完不留东西
//   --check-control <端口>  只有检查版 himind 认：连这个端口上全链路检查开的小服务，在网页里算它交来的式子（CheckControl）
//   --save-to <文件夹>   看大图里存的图放进这里（全链路检查给临时文件夹）；不写是「下载」，检查版不写是临时文件夹里的一个，绝不放进用户的「下载」
//   --pick-folder <文件夹>  设置「备份」里点「选文件夹」、收藏「导出」选文件夹时不弹面板，直接当选了它（全链路检查给临时文件夹）；检查版不写时当点了取消，绝不弹面板等人
//   --pulse <秒>         隔多久问一回后台还在不在、等多久没回话算卡住（AgentPulse，待定 33）；平时 10 秒，全链路检查调短
struct ShellOptions: Equatable {
    var web: URL?
    var agentPort = LocalEndpoint.defaultPort
    var background = false
    var checkControl: UInt16?
    var saveTo: URL?
    var pickFolder: URL?
    var pulse: TimeInterval = 10

    struct BadArgument: Error, CustomStringConvertible {
        let description: String
    }

    init(arguments: [String]) throws {
        var rest = arguments[...]
        while let name = rest.popFirst() {
            switch name {
            case "--background": background = true
            case "--web":
                guard let path = rest.popFirst() else { throw BadArgument(description: "--web 后面要写网页的文件夹") }
                web = URL(filePath: path, directoryHint: .isDirectory)
            case "--agent-port":
                do { agentPort = try LocalEndpoint.port(from: rest.popFirst() ?? "") } catch { throw BadArgument(description: "--agent-port：\(error)") }
            case "--save-to":
                guard let path = rest.popFirst(), path.hasPrefix("/") else { throw BadArgument(description: "--save-to 后面要写一个文件夹的完整路径") }
                saveTo = URL(filePath: path, directoryHint: .isDirectory)
            case "--pick-folder":
                guard let path = rest.popFirst(), path.hasPrefix("/") else { throw BadArgument(description: "--pick-folder 后面要写一个文件夹的完整路径") }
                pickFolder = URL(filePath: path, directoryHint: .isDirectory)
            case "--pulse":
                guard let text = rest.popFirst(), let seconds = TimeInterval(text), seconds >= 1 else { throw BadArgument(description: "--pulse 后面写几秒（至少 1）") }
                pulse = seconds
            case "--check-control":
                do { checkControl = try LocalEndpoint.port(from: rest.popFirst() ?? "") } catch { throw BadArgument(description: "--check-control：\(error)") }
            default:
                // 系统打开应用时自己会加几个（例如 -NSDocumentRevisionsDebugMode），不是我们的就不管
                if name.hasPrefix("--") { throw BadArgument(description: "不认识的参数：\(name)") }
            }
        }
    }
}

extension ShellOptions {
    /// 看大图里存的图放进哪个文件夹
    func saveFolder(isCheckBuild: Bool = CheckBuild.isRunning) -> URL {
        if let saveTo { return saveTo }
        if isCheckBuild { return FileManager.default.temporaryDirectory.appending(path: "himind-检查版存的图", directoryHint: .isDirectory) }
        return ImageSaver.downloads
    }
}
