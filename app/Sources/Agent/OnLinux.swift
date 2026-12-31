// 只在 Linux 上跑检查时有用，Mac 上这个文件是空的：把「Mac 上写 import Foundation 就有、Linux 上要另外引」的几样
// 一次引进来，整个模块都看得见，别的文件不用改。替身在 app/Linux/（说法见 LinuxGaps/CoreTypes.swift）。
#if os(Linux)
@_exported import CoreImageParts
import Foundation
import Glibc
@_exported import FoundationNetworking
@_exported import FoundationXML
@_exported import LinuxGaps

/// StallWatch 里写的是全名 Darwin.signal
enum Darwin {
    static func signal(_ number: Int32, _ handler: @escaping @convention(c) (Int32) -> Void) { _ = Glibc.signal(number, handler) }
}

/// Mac 上系统认 async 写法的跳转回调，Linux 上只认带 completionHandler 的那种，不接一下就悄悄跟着跳了
extension StayHere {
    func urlSession(_ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse, newRequest request: URLRequest,
                    completionHandler: @escaping @Sendable (URLRequest?) -> Void) {
        Task { completionHandler(await urlSession(session, task: task, willPerformHTTPRedirection: response, newRequest: request)) }
    }
}

/// Linux 的 data(for:delegate:) 收了 delegate 却不问它跳不跳，自己就跳过去了；照 bytes(for:) 那份（会问）收完
extension URLSession {
    func data(for request: URLRequest, delegate: StayHere) async throws -> (Data, URLResponse) {
        let (bytes, response) = try await bytes(for: request, delegate: delegate)
        var data = Data()
        for try await byte in bytes { data.append(byte) }
        return (data, response)
    }
}

/// 网页带着默认命名空间时，Linux 的 attribute(forName:) 到那个命名空间里去找，一个都找不到；没写前缀的属性不属于任何命名空间，照名字找
extension XMLElement {
    func attribute(forName name: String) -> XMLNode? { attributes?.first { $0.name == name } }
}

extension XHTML {
    /// Linux 的 XMLDocument 读到写坏的也照收，能读多少算多少；先用会记下错的那个读一遍。
    /// 它读到一半没了（标签没关上）也说读成了，所以还要看 parserError；不给它 delegate 时错连记都不记
    static func check(_ xhtml: String) throws {
        let listener = Listener()
        let parser = XMLParser(data: Data(xhtml.utf8))
        parser.delegate = listener
        guard parser.parse(), parser.parserError == nil else {
            throw Unreadable(description: "正文不是完整的 XHTML：\(parser.parserError?.localizedDescription ?? "读不下去")")
        }
    }

    private final class Listener: NSObject, XMLParserDelegate {}
}

/// Linux 上后台干活的线程都挡着「停下」这类信号，系统的 Process 起程序时不还原，起出来的程序也跟着挡着，terminate() 就叫不停；
/// 起之前放开、起完还原。这个模块里写的 Process 都是它
class Process: Foundation.Process, @unchecked Sendable {
    /// 系统的 Process 起程序时，先数到这会儿开着的最大的号，叫新程序把这些一个个关掉；数完到起来之间，别的线程新开的连接、管道不在里面，
    /// 就被带走了：这边关了也断不开，问话的、读输出的一直等到那个程序退出。先占住一个很大的号，每回都关到那里，新开的号小，都在里面
    private static let highest: Int32 = {
        let null = open("/dev/null", O_RDONLY | O_CLOEXEC)
        defer { close(null) }
        return fcntl(null, F_DUPFD_CLOEXEC, min(getdtablesize(), 4096) - 1)
    }()

    /// 系统的 Process 起程序时，给自己挂了一个抓着自己的记号，只有 waitUntilExit() 拆得开；我们靠 terminationHandler 收尾、不叫它，
    /// 程序对象连同交给它的管道就一直不放，读的那头一直开着。开着的号过了一千三百多个，起程序会读过界、整个检查程序崩掉
    /// （2026-12-23「后台 6/7」）。所以程序一结束就自己叫一回：这时已经结束，马上返回
    private static let cleanup = NSLock()

    override func waitUntilExit() {
        while isRunning { usleep(10_000) }
        Self.cleanup.lock()
        defer { Self.cleanup.unlock() }  // 调用方也在等的话，两边别同时拆
        super.waitUntilExit()
    }

    override func run() throws {
        _ = Self.highest
        // 开着的号太多就在这儿停，说清楚为什么：不然是过一阵在系统库里崩一下，看不出是谁没关
        let spare = open("/dev/null", O_RDONLY | O_CLOEXEC)
        close(spare)
        precondition(spare < 1000, "开着的号太多（新开一个拿到的是 \(spare)：\(Self.whatIsOpen())），先查谁没关：过了一千三百个，起程序会让整个进程崩掉")
        let after = terminationHandler
        terminationHandler = { done in
            done.waitUntilExit()
            after?(done)
        }
        var none = sigset_t(), before = sigset_t()
        sigemptyset(&none)
        pthread_sigmask(SIG_SETMASK, &none, &before)
        defer { pthread_sigmask(SIG_SETMASK, &before, nil) }
        for _ in 0..<200 {
            do { return try super.run() } catch where Self.busy(error) { usleep(5000) }
        }
        try super.run()
    }

    /// 开着的都是什么，各几个。核心库多，是停掉的后台没放掉（多半有个计时攥着它，见 ServerReleaseTests）
    private static func whatIsOpen() -> String {
        let here = "/proc/self/fd/"
        let kinds = ((try? FileManager.default.contentsOfDirectory(atPath: here)) ?? []).compactMap { name -> String? in
            guard let to = try? FileManager.default.destinationOfSymbolicLink(atPath: here + name) else { return nil }
            return to.hasPrefix("/") ? (to.contains(CoreDatabase.fileName) ? "核心库" : "文件") : String(to.split(separator: ":")[to.hasPrefix("anon") ? 1 : 0])
        }
        return Dictionary(grouping: kinds) { $0 }.sorted { $0.value.count > $1.value.count }.map { "\($0.key) \($0.value.count)" }.joined(separator: "、")
    }

    /// 刚写好的脚本马上跑，Linux 偶尔说「正被占着」：写它的那一下别的程序正好在起，换上自己之前也攥着写它的口子。等一下再起就行
    private static func busy(_ error: any Error) -> Bool {
        ((error as NSError).userInfo[NSUnderlyingErrorKey] as? NSError)?.code == Int(ETXTBSY)
    }
}

/// Linux 的 NSUserName 几条线程一起取，偶尔取出别人的名字、半截密码文件（2026-12-23 在 GitHub 的机器上量过，12.8 万次里错 24～116 次）；
/// 自己问系统要，同样的取法一次没错。Mac 上系统的那份也一次没错
func NSUserName() -> String { userName() }

/// 另起一个名字给检查用：检查里写 Agent.NSUserName() 编不过，说分不清是哪一个
func userName() -> String {
    withUnsafeTemporaryAllocation(of: CChar.self, capacity: 1 << 14) { space in
        var entry = passwd(), found: UnsafeMutablePointer<passwd>?
        guard getpwuid_r(geteuid(), &entry, space.baseAddress!, space.count, &found) == 0, found != nil else { return "" }
        return String(cString: entry.pw_name)
    }
}

/// Linux 的 Foundation 发请求前先另开一条线程查「以前存过没有」，这时来的取消跟在后面排队。机器忙时轮到它，请求可能已经做完、从名单上划掉了，
/// 它查不到就整个退出（2026-12-23「后台 6/7」崩过一回）。不带缓存就没有这一步，取消当场就办；后台本来也用不着这份缓存
extension URLSessionConfiguration {
    static var ephemeral: URLSessionConfiguration { withoutCache() }
}

/// 一个文件在硬盘上占多少：Linux 的 totalFileAllocatedSize 大了 8 倍（把 512 字节一块的当成 4096 字节一块的），自己数
func occupied(_ file: URL) -> Int64 {
    var info = stat()
    return stat(file.path, &info) == 0 ? Int64(info.st_blocks) * 512 : 0
}
#endif
