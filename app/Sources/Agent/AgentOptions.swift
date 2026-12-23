import Foundation
import Shared

// 后台启动时读的参数：--library <资料库文件夹>、--port <端口>。不写就是用户的正式资料库和 17861：
// 资料库在第一次打开 himind 时选的地方（LibraryLocation 记着，第 1 段第 36 张），没记过的是「文稿」里那个（这一版以前装的）；
// 检查都会写上临时资料库和空着的端口，再加 --offline（下载图片时不上网，只连本机）。
// 全链路检查另写 --telegram <地址>，让 Telegram 机器人连本机的假 Telegram；只许和 --library 一起写（用户的 himind 只连真的 Telegram）。
// 还有 --sftp-command <命令>：备份到服务器时不开 ssh，用这条命令当 SFTP 服务器（本机的 /usr/libexec/sftp-server）；同样只许和 --library 一起写。
// --memory <GB>：假装这台 Mac 一个本地模型都没装着时可用内存只有这么多（本机真跑看内存统筹排队，本地模型统一管理第 03 张）；同样只许和 --library 一起写。
// --stall-limit <秒>：主线程或资料库多久没回话算卡住（平时 60 秒，待定 33；检查调短）；--stall-switch：多一条让资料库卡住的接口（StatusRoutes）。都只许和 --library 一起写。
// --sample-limit <秒>：卡住退出前采「各条线停在哪」最多等多久（平时 10 秒，RestartLog）。检查调长：一台机器上几路一起跑时
// 10 秒会采不完（待定 130），等久一点只是检查慢一点；用户那边不变。同样只许和 --library 一起写。
// --sharing-port <端口>：共享给本机其他程序的那个服务听哪个端口（docs/adr/0018）。用户的正式资料库固定 17862、不许写；
// 写了 --library 没写它时由系统挑一个空的（检查、检查版绝不开 17862）。
struct AgentOptions {
    struct BadArgument: Error, CustomStringConvertible {
        let description: String
    }

    /// 记着的资料库外面那个文件夹不在了（外接硬盘没接）：不是参数写错，后台照样退出，等系统再开
    struct LibraryMissing: Error, CustomStringConvertible {
        let description: String
    }

    private enum Flag: String, CaseIterable {
        case library = "--library"
        case port = "--port"
        case telegram = "--telegram"
        case sftpCommand = "--sftp-command"
        case memory = "--memory"
        case stallLimit = "--stall-limit"
        case sampleLimit = "--sample-limit"
        case sharingPort = "--sharing-port"
    }

    var library: URL
    var port: UInt16
    /// 共享给本机其他程序的那个服务的端口：正式的 17862，检查写的或者 0（系统挑）
    var sharingPort: UInt16
    var offline = false
    /// 没写 --library，用的是用户的正式资料库（检查版里不许，见 Shared 的 CheckBuild）
    var usesUserLibrary: Bool
    /// 用户的正式资料库、还没记过放哪（这一版以前装的）：开好以后补记一笔位置，外框下回就知道不用再问
    var savesLocation: Bool
    /// 手机发来的放在哪：用户的正式资料库是 nil，看提醒事项里的「himind」列表；
    /// 写了 --library 的（检查、试验）是资料库旁边的一个文件夹，一个小文件当一条，碰不到用户的提醒事项，全链路检查往里放
    var phoneFolder: URL?
    /// 提醒事项没说有变动时，隔多久也看一眼：用户的 10 秒；检查的 1 秒，不用干等
    var phoneEvery: Duration
    /// Telegram 机器人接口的地址
    var telegram: URL
    /// 检查用的假 SFTP 服务器
    var sftpCommand: String?
    /// 内存统筹看的可用内存：这台 Mac 的，或者 --memory 假装的
    var memory: MemoryGate.Reading = .system(SystemMemory.available)
    /// 主线程或资料库多久没回话算卡住（StallWatch）
    var stallLimit: TimeInterval = 60
    /// 卡住退出前采「各条线停在哪」最多等多久
    var sampleLimit: TimeInterval = RestartLog.sampleLimit
    /// 检查用：开一条让资料库卡住的接口
    var stallSwitch = false

    init(arguments: [String], home: URL) throws {
        var values: [Flag: String] = [:]
        var rest = arguments[...]
        while let name = rest.popFirst() {
            if name == "--offline" { offline = true; continue }  // 不带值
            if name == "--stall-switch" { stallSwitch = true; continue }
            guard let flag = Flag(rawValue: name) else { throw BadArgument(description: "不认识的参数：\(name)") }
            guard let value = rest.popFirst() else { throw BadArgument(description: "\(name) 后面要写值") }
            values[flag] = value
        }
        usesUserLibrary = values[.library] == nil
        let saved = usesUserLibrary ? LibraryLocation.saved(home: home) : nil
        savesLocation = usesUserLibrary && saved == nil
        library = values[.library].map { URL(filePath: $0) } ?? saved ?? LibraryLocation.suggested(home: home)
        // 记着的资料库在外接硬盘上、硬盘没接：不在系统盘上另建一个空的（系统隔几秒再开一次后台，接上以后自己就好了）
        if let outer = saved?.deletingLastPathComponent(), !FileManager.default.fileExists(atPath: outer.path) {
            throw LibraryMissing(description: "资料库所在的文件夹找不到了：\(outer.path(percentEncoded: false))（在外接硬盘上的话，接上以后后台会自己开起来）")
        }
        port = try LocalEndpoint.port(from: values[.port])
        if let text = values[.sharingPort] {
            guard !usesUserLibrary else { throw BadArgument(description: "--sharing-port 只给检查用，要和 --library 一起写") }
            sharingPort = try LocalEndpoint.port(from: text)
        } else {
            sharingPort = usesUserLibrary ? LocalEndpoint.sharingPort : 0
        }
        phoneFolder = usesUserLibrary ? nil : library.deletingLastPathComponent().appending(path: "手机发来的")
        phoneEvery = usesUserLibrary ? .seconds(10) : .seconds(1)
        telegram = TelegramBot.live
        if let other = values[.telegram] {
            guard !usesUserLibrary else { throw BadArgument(description: "--telegram 只给检查用，要和 --library 一起写") }
            guard let url = URL(string: other), ["http", "https"].contains(url.scheme ?? ""), url.host() != nil else {
                throw BadArgument(description: "--telegram 后面要写 http 或 https 的地址：\(other)")
            }
            telegram = url
        }
        if let command = values[.sftpCommand] {
            guard !usesUserLibrary else { throw BadArgument(description: "--sftp-command 只给检查用，要和 --library 一起写") }
            sftpCommand = command
        }
        if let pretend = values[.memory] {
            guard !usesUserLibrary else { throw BadArgument(description: "--memory 只给检查用，要和 --library 一起写") }
            guard let gb = Double(pretend), gb > 0 else { throw BadArgument(description: "--memory 后面写假装有几 GB 可用内存：\(pretend)") }
            memory = .pretend(Int64(gb * 1_000_000_000))
        }
        if let limit = values[.stallLimit] {
            guard !usesUserLibrary else { throw BadArgument(description: "--stall-limit 只给检查用，要和 --library 一起写") }
            guard let seconds = TimeInterval(limit), seconds >= 1 else { throw BadArgument(description: "--stall-limit 后面写几秒（至少 1）：\(limit)") }
            stallLimit = seconds
        }
        if let limit = values[.sampleLimit] {
            guard !usesUserLibrary else { throw BadArgument(description: "--sample-limit 只给检查用，要和 --library 一起写") }
            guard let seconds = TimeInterval(limit), seconds >= 1 else { throw BadArgument(description: "--sample-limit 后面写几秒（至少 1）：\(limit)") }
            sampleLimit = seconds
        }
        if stallSwitch, usesUserLibrary { throw BadArgument(description: "--stall-switch 只给检查用，要和 --library 一起写") }
    }
}
