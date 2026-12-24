import Foundation
import Shared

// 备份用的 restic（第 1 段第 27 张工单；施工地图「restic 和 rclone 怎么装进 himind」）：随应用带着（Contents/MacOS/restic，工具/取外部程序.sh 下的、
// 和 himind 一起签名），当子进程跑，加 --json 一行一行读它说的进度和结果。
// 密码只经环境变量交给它（RESTIC_PASSWORD）：不写进任何文件，也不出现在命令行里（别的程序看得到命令行）。
// 它自己的缓存放资料库的 缓存/restic（能重建，不备份）。退出码分得清：3 有些文件读不到、10 那里没有备份、11 被别的程序锁着、12 密码不对、130 被取消。
// 服务器、对象存储（第 28 张）：钥匙、服务器密码也只走环境变量（Target）。连不上、钥匙不对时 restic 不退出，隔一会儿再试、越隔越久（能拖十几分钟）；
// 测试连接、添加时用 quick：看到第一句「…returned error, retrying after …: 原话」就叫它停下，把原话交回来，再久也不超过 limit 秒。
struct Restic: Sendable {
    /// restic 程序在哪
    let program: URL
    /// restic 的缓存放哪
    let cache: URL

    /// 应用里带的那个：和后台放在同一个文件夹（Contents/MacOS/）
    static var bundled: URL? {
        Bundle.main.executableURL?.deletingLastPathComponent().appending(path: "restic")
    }

    enum Code {
        static let partial: Int32 = 3
        static let noRepository: Int32 = 10
        static let locked: Int32 = 11
        static let wrongPassword: Int32 = 12
        static let cancelled: Int32 = 130
    }

    /// restic 一行 JSON 里用得上的几样（status 进度、summary 结果、error 某个文件读不到、exit_error 出错退出）；
    /// check 的 summary 写着抽查出几处坏了（numErrors，恢复演练用，第 30 张）
    struct Line: Decodable, Sendable {
        struct Said: Decodable, Sendable {
            var message: String?
        }

        var messageType: String
        var percentDone: Double?
        var secondsRemaining: Int?
        var filesNew: Int?
        var filesChanged: Int?
        var dataAdded: Int64?
        var dataAddedPacked: Int64?
        var snapshotId: String?
        var item: String?
        var error: Said?
        var message: String?
        var numErrors: Int?
    }

    /// 一个备份目的地交给 restic 的样子：仓库地址、要加的 -o 设置、要加的环境变量（对象存储的钥匙、服务器的密码只走这里）
    struct Target: Sendable, Equatable {
        var repository: String
        var options: [String] = []
        var environment: [String: String] = [:]
    }

    struct Finished: Sendable {
        var code: Int32
        /// summary 那一行（备份、还原做完了才有）
        var summary: Line?
        /// 读不到的那几个（备份时 restic 跳过了）
        var unreadable: [String]
        /// 出错时 restic 最后说的那句
        var said: String
        /// keep 写了 true 时，它印出来的别的行（ls、snapshots 的结果）
        var output: [String]
        /// 它在 stderr 说的每一句（服务器连不上时 ssh 说的那句在前面，最后一句只说 sftp 没开成）
        var complaints: [String] = []
        /// quick 时：restic 说要隔一会儿再试的那句原话（连不上、钥匙不对……），说了就叫它停下了
        var retried: String? = nil
        /// quick 时：过了 limit 秒还没完，叫它停下了
        var timedOut = false
    }

    struct Missing: Error, CustomStringConvertible {
        let program: URL
        var description: String { "himind 中缺少备份程序 restic（\(program.path)）" }
    }

    /// 本机文件夹那种只有路径的
    func run(_ arguments: [String], repository: String, password: String, in folder: URL? = nil, keep: Bool = false,
             progress: (@Sendable (Line) -> Void)? = nil) async throws -> Finished {
        try await run(arguments, target: Target(repository: repository), password: password, in: folder, keep: keep, progress: progress)
    }

    /// 跑一次 restic：arguments 是命令和它的参数（--repo、--cache-dir、--json、-o 这里加）；folder 是在哪个文件夹里跑（备份「.」就是它）。
    /// progress 收到进度那一行时叫；被取消时先叫 restic 停下（它会把锁放掉），等它退出再回。
    /// quick 写了秒数：restic 一说要隔一会儿再试就停下（Finished.retried），到点还没完也停下（Finished.timedOut）。
    /// input 写了：经 stdin 交给它（换备份密码时的新密码，配 --new-password-file /dev/stdin；和 RESTIC_PASSWORD 一样不落进文件、不出现在命令行里）。
    /// each 写了：它印出来的每一行（stdout）一到就交给 each，不留着（第 44 张：整份备份的文件清单有几百万行，不能全放进内存）；
    /// each 在读输出的那个线程上一行一行叫，叫完才读下一段，restic 印得再快也等着它（管道满了 restic 就停下来等）
    func run(_ arguments: [String], target: Target, password: String, in folder: URL? = nil, keep: Bool = false, quick limit: Double? = nil,
             input: String? = nil, progress: (@Sendable (Line) -> Void)? = nil, each: (@Sendable (String) -> Void)? = nil) async throws -> Finished {
        guard FileManager.default.isExecutableFile(atPath: program.path) else { throw Missing(program: program) }
        let process = Process()
        process.executableURL = program
        process.arguments = arguments + ["--repo", target.repository, "--cache-dir", cache.path, "--json"] + target.options.flatMap { ["-o", Self.option($0)] }
        var environment = [
            "HOME": FileManager.default.homeDirectoryForCurrentUser.path,
            "PATH": "/usr/bin:/bin:/usr/sbin:/sbin",
            "TMPDIR": FileManager.default.temporaryDirectory.path,
            "RESTIC_PASSWORD": password,
            "RESTIC_PROGRESS_FPS": "2",  // 不在终端里跑时 restic 默认不报进度
        ]
        // 服务器用这台 Mac 的 SSH 钥匙登录时，ssh 找钥匙串里的钥匙要它
        if let agent = ProcessInfo.processInfo.environment["SSH_AUTH_SOCK"] { environment["SSH_AUTH_SOCK"] = agent }
        process.environment = environment.merging(target.environment) { _, given in given }
        if let folder { process.currentDirectoryURL = folder }
        let out = Pipe(), err = Pipe()
        process.standardOutput = out
        process.standardError = err
        if let input {
            // 几十个字放得进管道的缓冲：先写好、关上这头，restic 读到头就是这一句
            let given = Pipe()
            try given.fileHandleForWriting.write(contentsOf: Data(input.utf8))
            try given.fileHandleForWriting.close()
            process.standardInput = given
        } else {
            process.standardInput = FileHandle.nullDevice
        }
        let running = Running(process)
        var watch: (@Sendable (String) -> Void)?
        if limit != nil {
            watch = { text in
                if let said = Self.retrying(text), running.note(said) { running.interrupt() }
            }
        }

        async let lines = Self.read(out.fileHandleForReading, keep: keep, progress: progress, each: each)
        async let errors = Self.read(err.fileHandleForReading, keep: true, progress: nil, watch: watch)
        var clock: Task<Void, Never>?
        if let limit {
            clock = Task {
                try? await Task.sleep(for: .seconds(limit))
                if !Task.isCancelled, running.expire() { running.interrupt() }
            }
        }
        defer { clock?.cancel() }
        let code: Int32
        do {
            code = try await withTaskCancellationHandler {
                try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Int32, Error>) in
                    process.terminationHandler = { continuation.resume(returning: $0.terminationStatus) }
                    do {
                        try process.run()
                    } catch {
                        process.terminationHandler = nil
                        try? out.fileHandleForWriting.close()  // 读的那两个等到这头关了才停
                        try? err.fileHandleForWriting.close()
                        return continuation.resume(throwing: error)
                    }
                    // 正好在它起来、还没标成「在跑」的那一下叫停的，下面那句落了空：起来以后补一眼（待定第 247 张；ProgramRun 也是这样）
                    if Task.isCancelled { running.interrupt() }
                }
            } onCancel: {
                running.interrupt()
            }
        } catch {
            _ = await (lines, errors)
            throw error
        }
        let (seen, complaints) = await (lines, errors)
        // restic 出错退出时在 stderr 写一行 exit_error（JSON），老一点的写法是一句「Fatal: …」
        let said = complaints.output.reversed().lazy.compactMap { line -> String? in
            if let parsed = Self.decode(line), parsed.messageType == "exit_error" { return parsed.message }
            return line.trimmingCharacters(in: .whitespaces).isEmpty ? nil : line
        }.first ?? ""
        return Finished(code: code, summary: seen.summary, unreadable: seen.unreadable + complaints.unreadable, said: said, output: seen.output,
                        complaints: complaints.output.filter { !$0.trimmingCharacters(in: .whitespaces).isEmpty }, retried: running.retried, timedOut: running.expired)
    }

    /// 备份位置里的一份（restic snapshots --json 的一项）
    struct Snapshot: Decodable, Sendable {
        struct Summary: Decodable, Sendable {
            var totalFilesProcessed: Int?
            var totalBytesProcessed: Int64?
        }

        var time: String
        var shortId: String?
        var id: String
        var tags: [String]?
        var summary: Summary?
        /// 改写过（从备份删除、打标签）的：照哪一份改的
        var original: String? = nil

        /// 给人看的历史版本；时间读不出来是 nil
        var version: BackupAPI.Version? {
            Restic.time(time).map {
                BackupAPI.Version(id: shortId ?? String(id.prefix(8)), time: $0, files: summary?.totalFilesProcessed, bytes: summary?.totalBytesProcessed)
            }
        }
    }

    /// restic snapshots --json 印出来的那一行（一个数组）；读不出来回 nil
    static func snapshots(_ output: [String]) -> [Snapshot]? {
        guard let line = output.first(where: { $0.hasPrefix("[") }) else { return nil }
        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        return try? decoder.decode([Snapshot].self, from: Data(line.utf8))
    }

    /// restic 写的时间：「2026-11-19T22:12:00.123456789+08:00」，秒后面最多 9 位（只留 3 位，多的截掉）。
    /// 比差异、从备份删除时，几万处都要和某一份的时间比，一处读一两回：读一回要几微秒。不用 ISO8601DateFormatter，
    /// 它每造一个要 0.3 毫秒，几万处就是十几秒（ResticTimeTests 守着）
    static func time(_ text: String) -> Date? {
        var trimmed = text
        if let dot = text.firstIndex(of: "."), let zone = text[dot...].firstIndex(where: { $0 == "+" || $0 == "-" || $0 == "Z" }) {
            let digits = text[text.index(after: dot)..<zone]
            trimmed = String(text[..<dot]) + "." + String(digits.prefix(3)).padding(toLength: 3, withPad: "0", startingAt: 0) + String(text[zone...])
        }
        guard let date = (try? fraction.parse(trimmed)) ?? (try? whole.parse(text)) else { return nil }
        // 取整到毫秒：系统这种读法的尾数差千万分之一秒，别处要拿它和核心库里记的时刻比
        return Date(timeIntervalSince1970: (date.timeIntervalSince1970 * 1000).rounded() / 1000)
    }
    private static let fraction = Date.ISO8601FormatStyle(includingFractionalSeconds: true), whole = Date.ISO8601FormatStyle()

    /// restic 的 -o 是按 CSV 拆的：带逗号、引号的整个包在双引号里，里面的双引号写两遍
    static func option(_ text: String) -> String {
        guard text.contains(where: { ",\"\n".contains($0) }) || text.first == " " || text.last == " " else { return text }
        return "\"" + text.replacingOccurrences(of: "\"", with: "\"\"") + "\""
    }

    /// 「Stat(<config/>) returned error, retrying after 781ms: Stat: 原话」里的原话；不是这种句子回 nil
    static func retrying(_ text: String) -> String? {
        guard let mark = text.range(of: "returned error, retrying after "), let colon = text[mark.upperBound...].range(of: ": ") else { return nil }
        var said = String(text[colon.upperBound...])
        for prefix in ["Stat: ", "Load: ", "List: ", "Save: "] where said.hasPrefix(prefix) { said.removeFirst(prefix.count) }
        return said.trimmingCharacters(in: .whitespaces)
    }

    private struct Seen: Sendable {
        var summary: Line?
        var unreadable: [String] = []
        var output: [String] = []
    }

    private static func read(_ handle: FileHandle, keep: Bool, progress: (@Sendable (Line) -> Void)?, watch: (@Sendable (String) -> Void)? = nil,
                             each: (@Sendable (String) -> Void)? = nil) async -> Seen {
        var seen = Seen()
        for await text in lines(handle, each: each) {
            watch?(text)
            guard let line = decode(text) else {
                if keep { seen.output.append(text) }
                continue
            }
            switch line.messageType {
            case "status": progress?(line)
            case "summary": seen.summary = line
            case "error": seen.unreadable.append(line.item ?? line.error?.message ?? "")
            default: if keep { seen.output.append(text) }
            }
        }
        return seen
    }

    /// 一行一行读：用 readabilityHandler（有字就叫，各管各的）。不用 FileHandle.bytes：两个一起读时（stdout、stderr），
    /// 等不到字的那个会把另一个也堵住，restic 在 stderr 说的要等它退出才读得到（测试连接就停不下来，见 BackupRemoteTests 的 quick）
    /// each 写了：每一行当场交给它、不进 AsyncStream（AsyncStream 不限长，读得比用得快时会越攒越多）；流里什么都不来，读完就结束
    private static func lines(_ handle: FileHandle, each: (@Sendable (String) -> Void)? = nil) -> AsyncStream<String> {
        AsyncStream { continuation in
            let pending = Pending()
            handle.readabilityHandler = { handle in
                let data = handle.availableData
                if data.isEmpty {
                    handle.readabilityHandler = nil
                    if let last = pending.rest() { if let each { each(last) } else { continuation.yield(last) } }
                    continuation.finish()
                } else {
                    for line in pending.add(data) { if let each { each(line) } else { continuation.yield(line) } }
                }
            }
        }
    }

    /// 还没凑成一行的字（只在那个 FileHandle 的 readabilityHandler 里碰，一次只有一个在叫）
    private final class Pending: @unchecked Sendable {
        private var buffer = Data()

        func add(_ data: Data) -> [String] {
            buffer += data
            var found: [String] = []
            // 一段里的行都切完再一起删掉（第 44 张）：切一行删一回，后面剩下的字节每回都要往前挪，几百万行时慢好几倍
            var start = buffer.startIndex
            while let end = buffer[start...].firstIndex(of: 0x0A) {
                found.append(Self.text(buffer[start..<end]))
                start = end + 1
            }
            buffer.removeSubrange(buffer.startIndex..<start)
            return found
        }

        func rest() -> String? {
            defer { buffer.removeAll() }
            return buffer.isEmpty ? nil : Self.text(buffer)
        }

        private static func text(_ bytes: Data) -> String {
            var line = String(decoding: bytes, as: UTF8.self)
            if line.hasSuffix("\r") { line.removeLast() }
            return line
        }
    }

    /// restic 出错退出时写的那一行 exit_error（JSON）里的那句话；不是这一行的回 nil
    static func exitMessage(_ text: String) -> String? {
        guard let line = decode(text), line.messageType == "exit_error" else { return nil }
        return line.message
    }

    private static func decode(_ text: String) -> Line? {
        guard text.hasPrefix("{") else { return nil }
        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        return try? decoder.decode(Line.self, from: Data(text.utf8))
    }

    /// 被取消时叫 restic 停下：和在终端里按 Ctrl-C 一样（它会把仓库的锁放掉再退出）。quick 时记下为什么叫它停（只记第一回）
    private final class Running: @unchecked Sendable {
        private let process: Process
        private let lock = NSLock()
        private(set) var retried: String?
        private(set) var expired = false
        init(_ process: Process) { self.process = process }
        func interrupt() { if process.isRunning { process.interrupt() } }

        /// 记下 restic 第一回说要再试的原话；回 true 是这回记下的（该叫它停）
        func note(_ said: String) -> Bool {
            lock.withLock {
                guard retried == nil, !expired else { return false }
                retried = said
                return true
            }
        }

        func expire() -> Bool {
            lock.withLock {
                guard retried == nil, !expired else { return false }
                expired = true
                return true
            }
        }
    }
}
