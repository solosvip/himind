import Foundation

// 后台用完就删的临时文件（截的画面、下到一半的视频、切的声音）都放在系统临时文件夹，名字一律「himind-后台-进程号-做什么-编号」。
// 每一处用完自己删；后台被强行结束（断电、系统杀掉、装新版）来不及删的，下回启动时删（待定第 67 张）：
// 只删那个进程已经没有了的，别的后台（检查版）正用着的不碰；系统把进程号给了别的程序时先留着，等它也没了再删。
enum Scratch {
    private static let prefix = "himind-后台-"

    /// 一个还没有的位置，叫的地方自己建、用完自己删；name 写是做什么的，好认
    static func path(_ name: String, ending: String = "") -> URL {
        FileManager.default.temporaryDirectory.appending(path: "\(prefix)\(ProcessInfo.processInfo.processIdentifier)-\(name)-\(UUID().uuidString)\(ending)")
    }

    /// 启动时、还没用过之前叫：删掉上回没来得及删的（进程号又轮到自己的那份也是上回的）
    static func sweep(in folder: URL = FileManager.default.temporaryDirectory) {
        for name in (try? FileManager.default.contentsOfDirectory(atPath: folder.path)) ?? [] {
            guard name.hasPrefix(prefix), let process = pid_t(name.dropFirst(prefix.count).prefix { $0 != "-" }), process > 0 else { continue }
            let mine = process == ProcessInfo.processInfo.processIdentifier
            guard mine || (kill(process, 0) != 0 && errno == ESRCH) else { continue }
            try? FileManager.default.removeItem(at: folder.appending(path: name))
        }
    }
}
