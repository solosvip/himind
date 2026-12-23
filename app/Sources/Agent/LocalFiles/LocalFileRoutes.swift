import Foundation
import Shared

/// 电脑上的文件的接口（Shared 的 LocalFilesAPI）：外框把文件拷到暂存处以后叫这里收。只认暂存处里的东西，给不了别处的路径。
/// 带 Origin 的一律不收。算校验值、读内容这些慢活在这里做（不占着资料库），记账、挪文件在资料库里做。
struct LocalFileRoutes: Sendable {
    static let unsupported = "不支持此文件类型"
    /// 收不了、但告诉用户怎么办的（规格里不收老的 .doc）
    static let hints = ["doc": "不支持旧版 .doc 格式，请用 Word 另存为 .docx 后重新添加"]

    let library: Library
    var kinds: [LocalKind] = LocalKind.all

    func handle(_ request: Request) async -> Response {
        guard request.origin == nil else { return .rejected("这个接口只给 himind 窗口用", status: 403) }
        do {
            switch request.path {
            case LocalFilesAPI.kinds:
                guard request.method == "GET" else { return .rejected("这个接口只收 GET", status: 405) }
                return .encoded(accepted)
            case LocalFilesAPI.add:
                guard request.method == "POST" else { return .rejected("这个接口只收 POST", status: 405) }
                guard let add = try? JSONDecoder().decode(LocalFilesAPI.Add.self, from: request.body) else {
                    return .rejected("请求的内容没写对", status: 400)
                }
                return .encoded(try await self.add(add))
            case LocalFilesAPI.original:
                guard request.method == "GET" else { return .rejected("这个接口只收 GET", status: 405) }
                guard let id = request.query["id"].flatMap(Int64.init) else { return .rejected("请求的内容没写对", status: 400) }
                guard let original = try await library.localOriginal(id) else { return .rejected("此收藏不存在，可能已被删除", status: 404) }
                guard FileManager.default.fileExists(atPath: original.path) else { return .rejected(Library.originalGone, status: 404) }
                return .encoded(LocalFilesAPI.Original(path: original.path(percentEncoded: false)))
            default:
                return .rejected("没有这个接口：\(request.path)", status: 404)
            }
        } catch let rejection as Rejection {
            return .rejected(rejection.message, status: rejection.status)
        } catch {
            AgentLog.write("\(request.path) 出错：\(error)")
            return .rejected("无法添加此文件，详细信息已记录在后台日志中", status: 500)
        }
    }

    var accepted: LocalFilesAPI.Kinds {
        LocalFilesAPI.Kinds(staging: library.staging.path(percentEncoded: false), kinds: kinds.map {
            LocalFilesAPI.Kind(source: $0.source.id, label: $0.source.folder, name: $0.name, extensions: $0.reader.extensions.sorted())
        }, hints: Self.hints)
    }

    func add(_ add: LocalFilesAPI.Add) async throws -> LocalFilesAPI.Added {
        let staged = try file(add.staged)
        let values = try? staged.resourceValues(forKeys: [.isRegularFileKey, .fileSizeKey])
        guard values?.isRegularFile == true, let size = values?.fileSize, Int64(size) == add.bytes else {
            throw Rejection(status: 409, message: "文件没拷全，请重新添加")
        }
        guard let kind = LocalKind.of(staged.lastPathComponent, in: kinds) else {
            throw Rejection(status: 415, message: Self.hints[staged.pathExtension.lowercased()] ?? Self.unsupported)
        }
        // 认重复：先比大小，一样大的才算校验值
        let same = try await library.localFiles(sized: add.bytes)
        var hash: String?
        if !same.isEmpty {
            let computed = try FileDownload.hash(staged)
            hash = computed
            for row in same where row.sha256 == nil {
                if let stored = try? FileDownload.hash(library.url(of: row)) { try await library.setLocalHash(stored, item: row.item) }
            }
            if let found = try await library.reuseLocalFile(staged, bytes: add.bytes, sha256: computed) { return found }
        }
        let reading: LocalFileReading
        do { reading = try await kind.reader.read(staged) } catch {
            AgentLog.write("打不开拖进来的文件：\(error)")
            throw Rejection(status: 415, message: "打不开这个文件，可能已损坏")
        }
        // 文件名撞上 himind 自己那几份的换个名字放（换的是暂存处的那一份，读法已经读完了）
        let name = Library.storedName(staged.lastPathComponent)
        var placed = staged
        if name != staged.lastPathComponent {
            placed = staged.deletingLastPathComponent().appending(path: name)
            try FileManager.default.moveItem(at: staged, to: placed)
        }
        let record = LocalFileRecord(source: kind.source.id, id: UUID().uuidString.lowercased(), file: name, bytes: add.bytes, reading: reading)
        return try await library.addLocalFile(placed, record: record, source: kind.source, sha256: hash)
    }

    /// 暂存处里的「<文件夹>/<文件名>」；写别的（绕出去、多几层、点开头的文件夹）一律不认
    private func file(_ relative: String) throws -> URL {
        let parts = relative.split(separator: "/", omittingEmptySubsequences: false).map(String.init)
        guard parts.count == 2, !parts[0].isEmpty, !parts[0].hasPrefix("."), !parts[1].isEmpty, parts[1] != ".", parts[1] != ".." else {
            throw Rejection.badRequest("要收的文件没写对")
        }
        return library.staging.appending(path: parts[0]).appending(path: parts[1])
    }

}
