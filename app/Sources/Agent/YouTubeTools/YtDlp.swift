import Foundation

// 跑一回 yt-dlp（YouTube、哔哩哔哩都走这里）：几样每回都一样的参数、跑 JavaScript 交给 Deno、进度逐行听它报的
// （--progress-template：下了多少字节、一共多少）。起步三分钟（问视频页、解题）没进度、有进度以后两分钟没新进度算卡住，停掉说超时。
enum YtDlp {
    static let patience = ProgramRun.Patience(first: .seconds(180), quiet: .seconds(120))
    /// yt-dlp 每回报进度写一行：himind 下了多少字节 一共多少 估计一共多少（不知道的写 NA）
    static let template = "download:himind %(progress.downloaded_bytes)s %(progress.total_bytes)s %(progress.total_bytes_estimate)s"

    /// choice 是要哪一档、写到哪；heard 收到手上这个文件下到几成
    static func run(_ paths: YouTubeTools.Paths, _ choice: [String], page: String, in folder: URL, heard: @escaping @Sendable (Double) -> Void) async
        -> ProgramRun.Output {
        let arguments = ["--no-config", "--no-playlist", "-q", "--progress", "--newline", "--progress-template", template,
                         "--js-runtimes", "deno:\(paths.deno.path)", "--cache-dir", paths.cache.path, "--fixup", "never"] + choice
        // HOME 要给：借 Chrome 的登录时照它找 Chrome 的资料夹
        let environment = ["PATH": "/usr/bin:/bin", "HOME": NSHomeDirectory(), "LANG": "en_US.UTF-8"]
        return await ProgramRun.run(paths.ytdlp, arguments + ["--", page], environment: environment, in: folder, patience: patience) { line in
            guard let share = share(line) else { return .nothing }
            heard(share)
            return .progress
        }
    }

    /// 一行进度下到几成；不是进度那行、一共多少不知道的回 nil
    static func share(_ line: String) -> Double? {
        let parts = line.split(separator: " ")
        guard parts.count == 4, parts[0] == "himind", let got = Double(parts[1]), let all = Double(parts[2]) ?? Double(parts[3]), all > 0 else { return nil }
        return min(1, max(0, got / all))
    }

    /// 它说的最后那句错，去掉开头的 ERROR
    static func lastError(_ said: String) -> String {
        let lines = said.split(whereSeparator: \.isNewline).map(String.init)
        let last = lines.last { $0.hasPrefix("ERROR:") } ?? lines.last ?? "没有说明"
        return String(last.replacingOccurrences(of: "ERROR: ", with: "").prefix(200))
    }
}
