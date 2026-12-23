import Foundation
import os
import Shared

/// 把一批拖进来（或「添加文件」选的）文件收进资料库（电脑上的文件，第 01 张）：问后台现在收哪几种，
/// 一个一个拷进暂存处（FileCopier），叫后台收（LocalFilesAPI），一路告诉网页拷到哪、最后说收了哪些。
/// 同一时间只做一批：做着的时候又拖进来的排在后面，算同一批。
@MainActor
final class LocalImport {
    struct Added: Equatable {
        let id: Int64
        let source: String
        let name: String

        var json: [String: Any] { ["id": id, "source": source, "name": name] }
    }

    struct Summary: Equatable {
        var added: [Added] = []
        /// 之前添加过的
        var existed: [Added] = []
        var failed: [(name: String, reason: String)] = []
        var unsupported: [String] = []
        /// 收不了、有话单独说的（老的 .doc）：那几句话，不重复
        var hints: [String] = []
        var cancelled = false
        /// 现在收哪几种（「视频」「图片」……），说收不了时用
        var accepts: [String] = []

        static func == (left: Summary, right: Summary) -> Bool {
            left.added == right.added && left.existed == right.existed && left.unsupported == right.unsupported && left.hints == right.hints
                && left.cancelled == right.cancelled && left.accepts == right.accepts
                && left.failed.map { [$0.name, $0.reason] } == right.failed.map { [$0.name, $0.reason] }
        }
    }

    private let client: AgentClient
    private let send: @MainActor ([String: Any]) -> Void
    private let clone: @Sendable (URL, URL) -> Bool
    private var waiting: [URL] = []
    private var total = 0
    private var finished = 0
    private(set) var running: Task<Void, Never>?
    private let stop = OSAllocatedUnfairLock(initialState: false)
    /// 正在拷的那一份的文件夹：退出 himind 时删掉
    private var copying: URL?

    init(client: AgentClient, clone: @escaping @Sendable (URL, URL) -> Bool = { FileCopier.clone($0, $1) },
         send: @escaping @MainActor ([String: Any]) -> Void) {
        self.client = client
        self.clone = clone
        self.send = send
    }

    func add(_ files: [URL]) {
        guard !files.isEmpty else { return }
        waiting += files
        total += files.count
        guard running == nil else { return }
        stop.withLock { $0 = false }
        running = Task { await self.run() }
    }

    /// 「取消添加」：正在拷的停下、删掉半截，排着的不做了；已经收进来的留着
    func cancel() {
        stop.withLock { $0 = true }
    }

    /// 退出 himind：停下，半截当场删掉（拷的那条线可能来不及删）
    func quit() {
        cancel()
        if let copying { try? FileManager.default.removeItem(at: copying) }
    }

    private func run() async {
        var summary = Summary()
        defer {
            waiting = []
            total = 0
            finished = 0
            running = nil
            send(BridgeMessage.added(summary))
        }
        // 下面要清空暂存处：回的路径不像暂存处的（空的、别的文件夹）当后台没连上，一个也不删
        guard let kinds = await kinds(), let staging = Self.stagingFolder(kinds.staging) else {
            summary.failed = waiting.map { ($0.lastPathComponent, "无法连接后台") }
            return
        }
        summary.accepts = kinds.kinds.map(\.name)
        // 这时手上没有别的：暂存处里有东西是上回中途退出留下的
        for old in (try? FileManager.default.contentsOfDirectory(at: staging, includingPropertiesForKeys: nil)) ?? [] {
            try? FileManager.default.removeItem(at: old)
        }
        while !waiting.isEmpty {
            if stop.withLock({ $0 }) {
                summary.cancelled = true
                return
            }
            let file = waiting.removeFirst()
            await take(file, into: staging, kinds: kinds, summary: &summary)
            finished += 1
        }
    }

    /// 后台说的暂存处：完整路径、最后是「缓存/添加中」才认
    static func stagingFolder(_ path: String) -> URL? {
        let url = URL(filePath: path, directoryHint: .isDirectory)
        let parts = url.pathComponents
        guard path.hasPrefix("/"), !parts.contains(".."), parts.suffix(2) == ["缓存", "添加中"] else { return nil }
        return url
    }

    private func kinds() async -> LocalFilesAPI.Kinds? {
        guard let reply = try? await client.send("GET", LocalFilesAPI.kinds), reply.status == 200 else { return nil }
        return try? JSONDecoder().decode(LocalFilesAPI.Kinds.self, from: reply.body)
    }

    private func take(_ file: URL, into staging: URL, kinds: LocalFilesAPI.Kinds, summary: inout Summary) async {
        let name = file.lastPathComponent
        var isFolder: ObjCBool = false
        let exists = FileManager.default.fileExists(atPath: file.path(percentEncoded: false), isDirectory: &isFolder)
        let ext = file.pathExtension.lowercased()
        guard !exists || !isFolder.boolValue, kinds.kinds.contains(where: { $0.extensions.contains(ext) }) else {
            if let hint = kinds.hints[ext], !isFolder.boolValue {
                if !summary.hints.contains(hint) { summary.hints.append(hint) }
            } else {
                summary.unsupported.append(name)
            }
            return
        }
        let token = UUID().uuidString
        let folder = staging.appending(path: token, directoryHint: .isDirectory)
        copying = folder
        defer { copying = nil }
        report(name, progress: 0)
        let bytes: Int64
        do {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            bytes = try await copy(file, to: folder.appending(path: name), name: name)
        } catch {
            try? FileManager.default.removeItem(at: folder)
            if error as? FileCopier.Failure == .cancelled {
                summary.cancelled = true
            } else {
                summary.failed.append((name, (error as? FileCopier.Failure)?.description ?? "无法写入资料库"))
            }
            return
        }
        report(name, progress: 1)
        let body = try? JSONEncoder().encode(LocalFilesAPI.Add(staged: token + "/" + name, bytes: bytes))
        // 没等到回话时不删暂存处：后台可能还在收
        guard let body, let reply = try? await client.send("POST", LocalFilesAPI.add, body: body) else {
            summary.failed.append((name, "无法连接后台"))
            return
        }
        try? FileManager.default.removeItem(at: folder)
        guard reply.status == 200, let added = try? JSONDecoder().decode(LocalFilesAPI.Added.self, from: reply.body) else {
            let reason = (try? JSONSerialization.jsonObject(with: reply.body) as? [String: Any])?["error"] as? String
            summary.failed.append((name, reason ?? "无法添加此文件"))
            return
        }
        let one = Added(id: added.id, source: added.source, name: name)
        if added.existed { summary.existed.append(one) } else { summary.added.append(one) }
    }

    /// 拷在别的线程上做，窗口不卡；进度隔一截报一次
    private func copy(_ file: URL, to destination: URL, name: String) async throws -> Int64 {
        let stop = stop, clone = clone
        let (steps, feed) = AsyncStream.makeStream(of: Double.self, bufferingPolicy: .bufferingNewest(1))
        let work = Task.detached {
            defer { feed.finish() }
            var said = 0.0
            return try FileCopier.copy(file, to: destination, clone: clone, isCancelled: { stop.withLock { $0 } }) { progress in
                if progress - said >= 0.01 || progress == 1 {
                    said = progress
                    feed.yield(progress)
                }
            }
        }
        for await progress in steps { report(name, progress: progress) }
        return try await work.value
    }

    private func report(_ name: String, progress: Double) {
        send(BridgeMessage.adding(done: finished, total: total, progress: progress, name: name))
    }
}
