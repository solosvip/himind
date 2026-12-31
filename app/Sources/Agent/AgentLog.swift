import Foundation

// 后台日志：一行一件，写到标准错误；正式跑起来的（main.swift 开了资料库以后）另写一份到资料库的 缓存/日志，事后查得到接口的原话（待定第 300 张）。
// 给人看的出错原因另外记在核心库里，这里留原话
enum AgentLog {
    private static let file = LogFile()

    static func write(_ message: String) {
        FileHandle.standardError.write(Data("himind 后台：\(message)\n".utf8))
        file.add(message, at: Date())
    }

    /// 从现在起也写到这个文件夹里。检查里不开，几个后台一起跑不会写到一处
    static func keep(in folder: URL) { file.open(folder) }
}

/// 写成文件的日志：一天一份，留最近几天，密钥打码，一天最多几 MB。缓存不跟着备份走，不出这台电脑
final class LogFile: @unchecked Sendable {
    static let days = 7
    private let most: Int
    private let lock = NSLock()
    private var folder: URL?

    init(most: Int = 5_000_000) { self.most = most }

    func open(_ folder: URL) { lock.withLock { self.folder = folder } }

    func add(_ message: String, at date: Date) {
        lock.withLock {
            guard let folder else { return }
            let stamp = Self.stamp(date), file = folder.appending(path: "\(stamp.prefix(10)).log"), files = FileManager.default
            if !files.fileExists(atPath: file.path) {
                try? files.createDirectory(at: folder, withIntermediateDirectories: true)
                files.createFile(atPath: file.path, contents: nil, attributes: [.posixPermissions: 0o600])
                prune(folder)
            }
            guard let handle = try? FileHandle(forWritingTo: file) else { return }
            defer { try? handle.close() }
            guard let size = try? handle.seekToEnd(), size < most else { return }
            let line = Self.masked(message).split(whereSeparator: \.isNewline).joined(separator: " ")
            try? handle.write(contentsOf: Data("\(stamp.dropFirst(11)) \(line)\n".utf8))
        }
    }

    /// 只留最近几天（文件名是日子，排序就是先后）
    private func prune(_ folder: URL) {
        guard let names = try? FileManager.default.contentsOfDirectory(atPath: folder.path) else { return }
        for name in names.filter({ $0.hasSuffix(".log") }).sorted().dropLast(Self.days) {
            try? FileManager.default.removeItem(at: folder.appending(path: name))
        }
    }

    /// 接口的原话、网址里可能带着密钥
    static func masked(_ message: String) -> String {
        message.replacing(#/(?i)\b(bearer|sk|rk|ak)([\s_-]+)[a-z0-9._-]{8,}/#) { "\($0.1)\($0.2)***" }
            .replacing(#/AIza[0-9A-Za-z_-]{16,}/#, with: "AIza***")
            .replacing(#/bot\d{6,}:[0-9A-Za-z_-]{16,}/#, with: "bot***")
            .replacing(#/(?i)([?&](?:key|api_?key|token|access_token|sig|signature|x-amz-signature)=)[^&\s]+/#) { "\($0.1)***" }
    }

    private static func stamp(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd HH:mm:ss"
        return formatter.string(from: date)
    }
}
