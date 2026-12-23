import Shared
import Testing

@Suite struct BackgroundServiceTests {
    @Test("裸可执行文件和检查不会登记系统登录项")
    func notAnInstalledApp() async {
        #expect(throws: BackgroundService.Unavailable.self) { try BackgroundService.start() }
        await #expect(throws: BackgroundService.Unavailable.self) { try await BackgroundService.stop() }
    }
}
