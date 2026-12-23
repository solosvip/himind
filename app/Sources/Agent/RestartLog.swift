import Foundation

// 后台卡住、自己退出等系统再开的记录（待定 33）：自动重启会把毛病盖住，记下来才能回头修根上的问题。
// - 每回一行记进 数据库/后台自动重启.jsonl：什么时候、卡在哪一块、多久没回话、各条线停在哪的那份叫什么。跟着备份走；
//   统计页数「最近自动重启过几次」（第 34 张）。
// - 各条线停在哪：退出前用系统自带的 sample 采一秒，放 缓存/后台卡住/，只留最近 5 份（反复卡住也塞不满资料库）。
// 卡住的时候资料库那条线可能正占着，所以这里直接写文件，不经资料库。
// 先记那一行、再采样：采样要几秒，窗口那边等不及会叫系统强制重开，采到一半被杀也留下了这一笔。
// 那一行里先写上采样文件的名字，没采成的改回不写；读的时候文件不在（被杀了、旧的删了）就当没有。
struct RestartLog: Sendable {
    struct Entry: Codable, Equatable, Sendable {
        let at: Date
        let part: String
        let seconds: Int
        /// 各条线停在哪的那份（缓存/后台卡住/ 里的文件名）；没采成是空的
        let sample: String?
    }

    static let keptSamples = 5
    let records: URL
    let samples: URL

    /// root 是资料库最外层
    init(root: URL) {
        records = root.appending(path: Library.Area.database.rawValue).appending(path: "后台自动重启.jsonl")
        samples = root.appending(path: Library.Area.cache.rawValue).appending(path: "后台卡住", directoryHint: .isDirectory)
    }

    /// 记一笔。sample 把各条线停在哪写进给它的文件，写成了回真
    @discardableResult
    func write(_ stall: StallWatch.Stall, at date: Date, sample: (URL) -> Bool) -> Entry {
        let fileManager = FileManager.default
        let file = samples.appending(path: "\(Self.stamp(date)).txt")
        let line = append(Entry(at: date, part: stall.part, seconds: stall.seconds, sample: file.lastPathComponent))
        var taken = false
        if (try? fileManager.createDirectory(at: samples, withIntermediateDirectories: true)) != nil {
            taken = sample(file) && fileManager.fileExists(atPath: file.path)
            if !taken { try? fileManager.removeItem(at: file) }
            prune()
        }
        let entry = Entry(at: date, part: stall.part, seconds: stall.seconds, sample: taken ? file.lastPathComponent : nil)
        if !taken, let line, let data = try? Data(contentsOf: records), data.count >= line.count, data.suffix(line.count) == line,
           let right = try? Self.encoder.encode(entry) {
            try? (data.dropLast(line.count) + right + Data([0x0A])).write(to: records, options: .atomic)
        }
        return entry
    }

    /// 回写进去的那一行
    private func append(_ entry: Entry) -> Data? {
        let fileManager = FileManager.default
        if var line = try? Self.encoder.encode(entry) {
            line.append(0x0A)
            try? fileManager.createDirectory(at: records.deletingLastPathComponent(), withIntermediateDirectories: true)
            if let handle = try? FileHandle(forWritingTo: records) {
                _ = try? handle.seekToEnd()
                try? handle.write(contentsOf: line)
                try? handle.close()
            } else {
                try? line.write(to: records)
            }
            return line
        }
        return nil
    }

    /// 记过的，照记的先后；读不懂的行（退出时写断了的）跳过；采样文件不在的，sample 是空的
    func entries() -> [Entry] {
        guard let text = try? String(contentsOf: records, encoding: .utf8) else { return [] }
        return text.split(separator: "\n").compactMap { try? Self.decoder.decode(Entry.self, from: Data($0.utf8)) }.map { entry in
            guard let name = entry.sample, FileManager.default.fileExists(atPath: samples.appending(path: name).path) else {
                return Entry(at: entry.at, part: entry.part, seconds: entry.seconds, sample: nil)
            }
            return entry
        }
    }

    /// 从 date 起自动重启过几次
    func count(since date: Date) -> Int { entries().filter { $0.at >= date }.count }

    /// 最多等采样多久：窗口那边发信号后等 20 秒就强制重开，后台自己先查 5 秒（StallWatch 的 confirm），要赶在那之前
    static let sampleLimit: TimeInterval = 10

    /// 系统自带的 sample 采这个进程一秒，各条线停在哪写进 file；最多等 limit。
    /// 睡着的那段不算（待定 74）：采到一半电脑睡了 12 秒，醒来当成超时，把快采好的删了。
    /// 没采成时把为什么写进 say（待定第 130 张：CI 里偶发没采到，只知道没采到，不知道是起不来、超时还是 sample 报了错）
    /// tool：检查换成一个会报错的小脚本，看报错时说的对不对
    static func sampleSelf(into file: URL, limit: TimeInterval = RestartLog.sampleLimit, now: () -> TimeInterval = StallWatch.awakeSeconds,
                           say: (String) -> Void = AgentLog.write, tool: URL = URL(filePath: "/usr/bin/sample")) -> Bool {
        let process = Process()
        process.executableURL = tool
        process.arguments = [String(ProcessInfo.processInfo.processIdentifier), "1", "-mayDie", "-file", file.path]
        process.standardOutput = FileHandle.nullDevice
        // sample 报错只有一两行，管子装得下，等它退出再读
        let errors = Pipe()
        process.standardError = errors
        do { try process.run() } catch {
            say("各条线停在哪没采到：sample 起不来（\(error.localizedDescription)）")
            return false
        }
        let deadline = now() + limit
        while process.isRunning, now() < deadline { Thread.sleep(forTimeInterval: 0.1) }
        if process.isRunning {
            process.terminate()
            say("各条线停在哪没采到：sample \(Int(limit)) 秒还没采完，停掉了")
            return false
        }
        guard process.terminationStatus == 0 else {
            let said = String(decoding: errors.fileHandleForReading.availableData, as: UTF8.self)
            let last = said.split(separator: "\n").last.map(String.init) ?? "没说为什么"
            say("各条线停在哪没采到：sample 退出码 \(process.terminationStatus)，\(last)")
            return false
        }
        return true
    }

    /// 只留最近几份（文件名是时间，排序就是先后）
    private func prune() {
        guard let names = try? FileManager.default.contentsOfDirectory(atPath: samples.path) else { return }
        for name in names.filter({ $0.hasSuffix(".txt") }).sorted().dropLast(Self.keptSamples) {
            try? FileManager.default.removeItem(at: samples.appending(path: name))
        }
    }

    private static func stamp(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd-HH-mm-ss"
        return formatter.string(from: date)
    }

    private static let encoder: JSONEncoder = {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = .sortedKeys
        return encoder
    }()

    private static let decoder: JSONDecoder = {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return decoder
    }()
}
