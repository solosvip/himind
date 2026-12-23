import Testing
@testable import Shared

// 本地接口在哪：插件、外框都按这里连后台（浏览器插件/通用/协议.js 里是同一个端口）
@Suite struct LocalEndpointTests {
    @Test("不写端口就用正式的 17861") func defaultPortIs17861() throws {
        #expect(try LocalEndpoint.port(from: nil) == 17861)
    }

    @Test("检查能换成别的端口") func checksCanUseAnotherPort() throws {
        // 防：检查只能用 17861，和用户开着的 himind 撞上
        #expect(try LocalEndpoint.port(from: "18123") == 18123)
    }

    @Test("写错的端口直接报错") func badPortThrows() {
        // 防：端口写错时悄悄退回 17861，检查的假数据写进用户的真资料库
        for bad in ["0", "70000", "abc", ""] {
            #expect(throws: LocalEndpoint.BadPort.self) { try LocalEndpoint.port(from: bad) }
        }
    }

    @Test("只听本机") func listensOnLoopbackOnly() {
        // 防：有人把地址改成对外开放（0.0.0.0），同一个网络里别的电脑就能往资料库里写东西
        #expect(LocalEndpoint.host == "127.0.0.1")
    }

    @Test("检查版不许连正式的端口、开正式的资料库") func checkBuildStaysAway() throws {
        // 防：直接双击留在 /tmp 里的检查版，它连上用户在用的后台、打开用户的资料库
        #expect(throws: CheckBuild.Refused.self) { try CheckBuild.guardAgainstUserData(port: 17861, isCheckBuild: true) }
        #expect(throws: CheckBuild.Refused.self) { try CheckBuild.guardAgainstUserData(port: 18000, usesUserLibrary: true, isCheckBuild: true) }
        try CheckBuild.guardAgainstUserData(port: 18000, isCheckBuild: true)
        // 防：检查版占了正式的共享端口，用户的 himind 开不起来、别的程序连到检查版的临时资料库（docs/adr/0018）
        #expect(throws: CheckBuild.Refused.self) { try CheckBuild.guardAgainstUserData(port: 18000, sharingPort: 17862, isCheckBuild: true) }
        try CheckBuild.guardAgainstUserData(port: 18000, sharingPort: 0, isCheckBuild: true)
        #expect(LocalEndpoint.sharingAddress(port: 18001) == "http://127.0.0.1:18001/v1")
        try CheckBuild.guardAgainstUserData(port: 17861, usesUserLibrary: true, isCheckBuild: false)  // 正式的 himind 照常
        #expect(LocalEndpoint.url(port: 18000).absoluteString == "http://127.0.0.1:18000")
    }
}
