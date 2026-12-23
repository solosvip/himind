import Foundation
import Testing
@testable import Agent

/// 从后台开窗口时认哪个是外框（第 1 段 v0.4.104）：himind.app 里还有后台、restic，只有外框开着才算窗口开着
@Suite struct WindowLauncherTests {
    @Test("外框算窗口；后台、restic、没有路径的不算") func recognisesShell() {
        let folder = URL(filePath: "/Applications/himind.app/Contents/MacOS")
        #expect(WindowLauncher.isShell(folder.appending(path: "Shell")))
        #expect(!WindowLauncher.isShell(folder.appending(path: "Agent")))
        #expect(!WindowLauncher.isShell(folder.appending(path: "restic")))
        #expect(!WindowLauncher.isShell(nil))
    }
}
