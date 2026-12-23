import Foundation
import Testing
import Shared
@testable import Agent

// 后台启动时读的几个参数：资料库在哪、听哪个端口
@Suite struct AgentOptionsTests {
    @Test("默认资料库在文稿里") func defaultLibraryIsInDocuments() throws {
        let options = try AgentOptions(arguments: [], home: URL(filePath: "/Users/someone"))
        #expect(options.library.path == "/Users/someone/Documents/himind资料库")
        #expect(options.port == 17861)
        #expect(options.usesUserLibrary)
    }

    @Test("第一次打开时选的地方（第 1 段第 36 张）：照记着的开，不再补记；没记过的开「文稿」里那个、开好以后补记；检查写了 --library 的不看记着的") func savedLibrary() throws {
        let home = TestTemp.root.appending(path: "himind-options-\(UUID().uuidString)", directoryHint: .isDirectory)
        defer { try? FileManager.default.removeItem(at: home) }
        try FileManager.default.createDirectory(at: home.appending(path: "资料"), withIntermediateDirectories: true)
        let fresh = try AgentOptions(arguments: [], home: home)
        #expect(fresh.library.path == home.appending(path: "Documents/himind资料库").path)
        #expect(fresh.savesLocation)

        try LibraryLocation.save(home.appending(path: "资料/himind资料库"), home: home)
        let chosen = try AgentOptions(arguments: [], home: home)
        #expect(chosen.library.path == home.appending(path: "资料/himind资料库").path)
        #expect(chosen.usesUserLibrary && !chosen.savesLocation)

        let check = try AgentOptions(arguments: ["--library", "/tmp/试"], home: home)
        #expect(check.library.path == "/tmp/试" && !check.savesLocation)  // 防：检查把用户记着的位置改掉

        // 记着的在外接硬盘上、硬盘没接：不在系统盘上另建一个空的
        try LibraryLocation.save(URL(filePath: "/Volumes/himind-没接上-\(UUID().uuidString)/himind资料库"), home: home)
        #expect(throws: AgentOptions.LibraryMissing.self) { try AgentOptions(arguments: [], home: home) }
    }

    @Test("选现成的资料库时认的文件，就是资料库里核心库在的地方（防：核心库挪了位置，重选旧资料库时又在里面套一个新的）") func marker() {
        #expect(LibraryLocation.marker == "\(Library.Area.database.rawValue)/\(CoreDatabase.fileName)")
    }

    @Test("检查能指定临时资料库和端口") func checksCanPickLibraryAndPort() throws {
        // 防：检查只能用用户真的资料库
        let options = try AgentOptions(arguments: ["--library", "/tmp/试", "--port", "18123"], home: URL(filePath: "/Users/someone"))
        #expect(options.library.path == "/tmp/试")
        #expect(options.port == 18123)
        #expect(!options.offline)
        #expect(!options.usesUserLibrary)
    }

    @Test("共享给本机其他程序的端口（docs/adr/0018）：正式资料库固定 17862；检查不写是 0（系统挑空的），写了照写的；只许和 --library 一起写")
    func sharingPort() throws {
        #expect(try AgentOptions(arguments: [], home: URL(filePath: "/Users/someone")).sharingPort == 17862)
        #expect(try AgentOptions(arguments: ["--library", "/tmp/试"], home: URL(filePath: "/Users/someone")).sharingPort == 0)
        let picked = try AgentOptions(arguments: ["--library", "/tmp/试", "--sharing-port", "18124"], home: URL(filePath: "/Users/someone"))
        #expect(picked.sharingPort == 18124)
        // 防：正式的 himind 被改去听别的端口，别的程序填好的地址连不上
        #expect(throws: AgentOptions.BadArgument.self) { try AgentOptions(arguments: ["--sharing-port", "18124"], home: URL(filePath: "/Users/someone")) }
    }

    @Test("检查能让后台不上网") func checksCanStayOffline() throws {
        // 防：插件检查对着真后台跑时，编的图片地址真去网上下
        let options = try AgentOptions(arguments: ["--library", "/tmp/试", "--offline", "--port", "18123"], home: URL(filePath: "/Users/someone"))
        #expect(options.offline)
        #expect(options.port == 18123)
        let network = Downloads.offlineNetwork
        #expect(network.protocolClasses?.first == LocalOnlyNetwork.self)
    }

    @Test("手机发来的：只有用户的正式资料库才看提醒事项；检查、试验的看资料库旁边的一个文件夹（防：检查版去读用户的提醒事项、弹窗问权限）")
    func phoneFolder() throws {
        let user = try AgentOptions(arguments: [], home: URL(filePath: "/Users/someone"))
        #expect(user.phoneFolder == nil && user.phoneEvery == .seconds(10))
        let check = try AgentOptions(arguments: ["--library", "/tmp/himind-e2e-check.1/资料库", "--port", "18123"], home: URL(filePath: "/Users/someone"))
        #expect(check.phoneFolder?.path == "/tmp/himind-e2e-check.1/手机发来的" && check.phoneEvery == .seconds(1))
    }

    @Test("--telegram：检查让机器人连本机的假 Telegram；用户的 himind 只连真的（防：正式版被指到别处、口令发给别人）") func telegram() throws {
        let home = URL(filePath: "/Users/someone")
        #expect(try AgentOptions(arguments: [], home: home).telegram == TelegramBot.live)
        let check = try AgentOptions(arguments: ["--library", "/tmp/x", "--telegram", "http://127.0.0.1:18200"], home: home)
        #expect(check.telegram.absoluteString == "http://127.0.0.1:18200")
        #expect(throws: AgentOptions.BadArgument.self) { try AgentOptions(arguments: ["--telegram", "http://127.0.0.1:18200"], home: home) }
        #expect(throws: AgentOptions.BadArgument.self) { try AgentOptions(arguments: ["--library", "/tmp/x", "--telegram", "file:///etc"], home: home) }
    }

    @Test("--sftp-command：检查用本机的假 SFTP 服务器；用户的 himind 只用真的 ssh（防：正式版的备份被转给别的程序）") func sftpCommand() throws {
        let home = URL(filePath: "/Users/someone")
        #expect(try AgentOptions(arguments: [], home: home).sftpCommand == nil)
        let check = try AgentOptions(arguments: ["--library", "/tmp/x", "--sftp-command", "/usr/libexec/sftp-server"], home: home)
        #expect(check.sftpCommand == "/usr/libexec/sftp-server")
        #expect(throws: AgentOptions.BadArgument.self) { try AgentOptions(arguments: ["--sftp-command", "/usr/libexec/sftp-server"], home: home) }
    }

    @Test("--memory：检查版本机真跑假装可用内存少（本地模型统一管理第 03 张）；用户的 himind 只看这台 Mac 真的内存（防：正式版被写成永远排队）") func pretendMemory() throws {
        let home = URL(filePath: "/Users/someone")
        guard case .system = try AgentOptions(arguments: [], home: home).memory else { Issue.record("不写 --memory 要看这台 Mac 的"); return }
        guard case .pretend(let bytes) = try AgentOptions(arguments: ["--library", "/tmp/x", "--memory", "8.5"], home: home).memory else { Issue.record("写了要照它假装"); return }
        #expect(bytes == 8_500_000_000)
        #expect(throws: AgentOptions.BadArgument.self) { try AgentOptions(arguments: ["--memory", "8"], home: home) }
        #expect(throws: AgentOptions.BadArgument.self) { try AgentOptions(arguments: ["--library", "/tmp/x", "--memory", "八"], home: home) }
    }

    @Test("--stall-limit、--stall-switch：检查把卡住的门槛调短、开让资料库卡住的接口（待定 33）；用户的 himind 只用 60 秒、没有那条接口（防：正式版被写成一忙就重启，或者能被弄卡）") func stall() throws {
        let home = URL(filePath: "/Users/someone")
        let plain = try AgentOptions(arguments: [], home: home)
        #expect(plain.stallLimit == 60)
        #expect(!plain.stallSwitch)
        let check = try AgentOptions(arguments: ["--library", "/tmp/x", "--stall-limit", "3", "--stall-switch"], home: home)
        #expect(check.stallLimit == 3)
        #expect(check.stallSwitch)
        #expect(throws: AgentOptions.BadArgument.self) { try AgentOptions(arguments: ["--stall-limit", "3"], home: home) }
        #expect(throws: AgentOptions.BadArgument.self) { try AgentOptions(arguments: ["--stall-switch"], home: home) }
        #expect(throws: AgentOptions.BadArgument.self) { try AgentOptions(arguments: ["--library", "/tmp/x", "--stall-limit", "0"], home: home) }
    }

    @Test("--sample-limit：检查把采「各条线停在哪」最多等多久调长（待定 130）；用户的 himind 只等 10 秒（防：真卡住时没反应的时间被拖长）")
    func sampleLimit() throws {
        let home = URL(filePath: "/Users/someone")
        #expect(try AgentOptions(arguments: [], home: home).sampleLimit == 10)
        #expect(try AgentOptions(arguments: ["--library", "/tmp/x", "--sample-limit", "60"], home: home).sampleLimit == 60)
        #expect(throws: AgentOptions.BadArgument.self) { try AgentOptions(arguments: ["--sample-limit", "60"], home: home) }
        #expect(throws: AgentOptions.BadArgument.self) { try AgentOptions(arguments: ["--library", "/tmp/x", "--sample-limit", "0"], home: home) }
    }

    @Test("不认识的参数报错") func unknownArgumentThrows() {
        #expect(throws: AgentOptions.BadArgument.self) {
            try AgentOptions(arguments: ["--libary", "/tmp/x"], home: URL(filePath: "/Users/someone"))
        }
    }
}
