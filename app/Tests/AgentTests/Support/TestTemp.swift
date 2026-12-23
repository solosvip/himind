import Foundation

// 检查里建的临时文件一律放在这里面（待定第 68 张）：系统临时文件夹里一个「himind-tests-进程号」，跑完（过了、没过都算）整个删掉；
// 跑到一半崩了、被杀掉来不及删的，下回一用到就清（只清进程已经没有了的，别的检查正在跑的不碰）。各条检查自己删不删都不会留下东西。
// 想留着看现场：HIMIND_KEEP_TESTS=1 swift test …，跑完印出在哪。
enum TestTemp {
    private static let prefix = "himind-tests-"
    private static let keep = ProcessInfo.processInfo.environment["HIMIND_KEEP_TESTS"] == "1"

    static let root: URL = {
        let temporary = FileManager.default.temporaryDirectory
        for name in (try? FileManager.default.contentsOfDirectory(atPath: temporary.path)) ?? [] {
            guard name.hasPrefix(prefix), let process = pid_t(name.dropFirst(prefix.count)), process > 0,
                  kill(process, 0) != 0, errno == ESRCH else { continue }
            try? FileManager.default.removeItem(at: temporary.appending(path: name))
        }
        let root = temporary.appending(path: "\(prefix)\(ProcessInfo.processInfo.processIdentifier)", directoryHint: .isDirectory)
        try? FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        atexit {
            if TestTemp.keep { print("检查的临时文件留在 \(TestTemp.root.path)") } else { try? FileManager.default.removeItem(at: TestTemp.root) }
        }
        return root
    }()
}
