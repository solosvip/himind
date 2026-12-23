import Foundation
import Testing
@testable import Agent

// 后台的临时文件（待定第 67 张，Scratch）：被强行结束时留下的，下回启动删掉
@Suite struct ScratchTests {
    @Test("启动时只删进程已经没有了的那几份；还开着的（检查版）、名字不是这种的不碰") func sweep() throws {
        let alive = getppid()  // 叫起这条测试的进程，一定还在
        let left = try swept(["himind-后台-9999999-画面-1/1.jpg", "himind-后台-9999999-静音-2.f32", "himind-后台-\(alive)-转写-3/视频.mp4",
                              "himind-后台-x-画面/别的", "himind-后台--1-画面/别的", "himind-后台-0-画面/别的", "别的软件-9999999-画面/文件"])
        #expect(left == ["himind-后台-\(alive)-转写-3", "himind-后台-x-画面", "himind-后台--1-画面", "himind-后台-0-画面", "别的软件-9999999-画面"],
                "防：残留没删；两个后台同时开着，新开的把另一个正在转写的删了；删到别的软件的")
    }

    @Test("进程号又轮到自己：上回留下的那份也删（防：留到永远）") func ownLeftover() throws {
        #expect(try swept([Scratch.path("画面").lastPathComponent + "/1.jpg"]).isEmpty)
    }

    @Test("给的位置名字里带进程号和做什么、每回不一样、还没有东西") func path() {
        let one = Scratch.path("视频", ending: ".mp4"), two = Scratch.path("视频", ending: ".mp4")
        #expect(one != two && one.pathExtension == "mp4")
        #expect(one.lastPathComponent.hasPrefix("himind-后台-\(ProcessInfo.processInfo.processIdentifier)-视频-"))
        #expect(!FileManager.default.fileExists(atPath: one.path))
    }

    /// 摆好这几份、清一遍，还剩哪些
    private func swept(_ files: [String]) throws -> Set<String> {
        let folder = TestTemp.root.appending(path: "himind-scratch-test-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: folder) }
        for name in files {
            let file = folder.appending(path: name)
            try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
            try Data("x".utf8).write(to: file)
        }
        Scratch.sweep(in: folder)
        return Set(try FileManager.default.contentsOfDirectory(atPath: folder.path))
    }
}
