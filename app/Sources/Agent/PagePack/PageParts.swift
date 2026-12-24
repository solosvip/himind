import Foundation

/// 把原版缺的字体、还没滚到的图补下来（网页这条线第 03 张）：整页打包不带字体，也不带没载入的图。
/// 收下就开始，一次几样一起；带上来路（和浏览器里看那一页时一样，不然不少网站不给）。下不下来的不再要，框里那一处留空（webPage.ts）。
/// 窗口这时就来看的，等正在下的那一样（part），不用重开。
/// 一条补完了（没有缺的也算）叫一声 done：原版齐了，列表封面的截图照它重拍（CoverShots.add）。
actor PageParts {
    static let atOnce = 6
    static let mostBytes = 20 << 20

    private let library: Library
    private let session: URLSession
    private let done: @Sendable (Int64) async -> Void
    private var running: [String: Task<Data?, Never>] = [:]
    private var waiting: [Int64: Task<Void, Never>] = [:]

    init(library: Library, network: URLSessionConfiguration, done: @escaping @Sendable (Int64) async -> Void = { _ in }) {
        self.done = done
        self.library = library
        session = URLSession(configuration: network)
    }

    /// 这一条缺的都补下；正在补的（又重新抓取了一回）接在后面再补一遍新的
    func fill(_ item: Int64) {
        let before = waiting[item]
        waiting[item] = Task {
            await before?.value
            await work(item)
            if !Task.isCancelled { await done(item) }
        }
    }

    /// 上回没补完后台就关了的，接着补
    func resume() async {
        do { for item in try await library.pagesWithPending() { fill(item) } } catch { AgentLog.write("原版还缺什么没查成：\(error)") }
    }

    func stop() {
        for task in running.values { task.cancel() }
        for task in waiting.values { task.cancel() }
    }

    /// 等这一条补完（检查用）
    func finish(_ item: Int64) async { await waiting[item]?.value }

    /// 原版要的一样东西：在的直接给，正在下的等它
    func part(_ name: String, item: Int64) async throws -> Data? {
        if let data = try await library.pagePart(name, item: item) { return data }
        if let task = running["\(item)/\(name)"] { return await task.value }
        // 刚收下、还没轮到开始下的，和刚好在这两步中间下完的
        if try await library.pendingParts(item: item).contains(where: { $0.name == name }) { await waiting[item]?.value }
        return try await library.pagePart(name, item: item)
    }

    private func work(_ item: Int64) async {
        do {
            let missing = try await library.pendingParts(item: item)
            guard !missing.isEmpty else { return }
            let referer = await library.referer(item: item)
            // 上面两步等资料库的时候后台要关了：下面开的几个下载不跟着这一趟停，开了就要等到各自超时
            guard !Task.isCancelled else { return }
            let gate = Gate(Self.atOnce)
            let tasks = missing.map { one in
                let task = Task { [session] in await gate.run { await Self.fetch(one, referer: referer, session) } }
                running["\(item)/\(one.name)"] = task
                return (one, task)
            }
            for (one, task) in tasks {
                let data = await task.value
                guard !Task.isCancelled else { return }  // 后台要关了：名单留着，下次开起来接着补
                if let data { try await library.storePart(data, name: one.name, item: item) }
                running["\(item)/\(one.name)"] = nil
            }
            try await library.notePending([], item: item)
        } catch {
            AgentLog.write("原版缺的没补全：\(error)")
        }
    }

    private static func fetch(_ one: PagePack.Missing, referer: String?, _ session: URLSession) async -> Data? {
        guard let url = URL(string: one.url) else { return nil }
        var request = URLRequest(url: url, timeoutInterval: 20)
        if let referer { request.setValue(referer, forHTTPHeaderField: "Referer") }
        // 字体跨站要：不少网站照这个头认是从自己的页来的
        if one.kind == .font, let referer { request.setValue(String(referer.dropLast()), forHTTPHeaderField: "Origin") }
        guard let (data, response) = try? await session.data(for: request), (response as? HTTPURLResponse)?.statusCode == 200,
              data.count <= mostBytes, fits(data, one.kind) else { return nil }
        return data
    }

    /// 真是图、真是字体：被拦下时有的网站回一张网页
    static func fits(_ data: Data, _ kind: PagePack.Missing.Kind) -> Bool {
        let start = data.prefix(512)
        let fonts = ["wOF2", "wOFF", "OTTO", "true"].map { Data($0.utf8) } + [Data([0, 1, 0, 0])]
        if kind == .font { return fonts.contains { start.starts(with: $0) } }
        let text = String(decoding: start, as: UTF8.self).lowercased()
        return !data.isEmpty && (text.contains("<svg") || !text.drop(while: \.isWhitespace).hasPrefix("<"))
    }
}
