import Foundation
import Shared
import Testing
@testable import Agent

// 「整理备份」的检查共用的（TidyTests、TidyTroubleTests、TidyEraseTests、TidyEraseTroubleTests）：能半路卡住、出错的 restic，记决定、数差异。
protocol TidyTesting {}
extension TidyTesting {
    typealias D = BackupDifferenceTests
    typealias Decision = (kind: TidyAPI.Kind, folder: String, choice: TidyAPI.Choice?)
    typealias Tool = TidyTool

    static func folder(_ name: String) -> String { "收藏/X/@tester/\(name)" }

    func decide(_ mac: D.Mac, _ decisions: [Decision]) async throws {
        _ = try await mac.backups.decide(decisions)
        await mac.backups.finish()
    }

    func states(_ mac: D.Mac, _ item: Int64) throws -> [String] {
        try mac.database.rows("SELECT name || ' ' || state || ' ' || single FROM files WHERE item_id = ? ORDER BY name", [.integer(item)]).compactMap { $0[0].text }
    }

    func refused(_ why: String, _ work: () async throws -> Void) async {
        do {
            try await work()
            Issue.record("该说「\(why)」")
        } catch { #expect((error as? Rejection)?.message == why) }
    }

    func leftovers(_ mac: D.Mac) -> [String] {
        ((try? FileManager.default.contentsOfDirectory(atPath: mac.library.folder(.cache).path)) ?? []).filter { $0.hasPrefix("从备份") || $0.hasPrefix("恢复-") }
    }

    /// 选从备份删除、马上删，等它做完
    func erase(_ mac: D.Mac, _ names: [String]) async throws {
        try await decide(mac, names.map { (.only, Self.folder($0), .delete) })
        _ = try await mac.backups.eraseNow(names.map(Self.folder))
        await mac.backups.finish()
    }

    /// 那里的全部里，这条收藏还有哪些文件：一份一行
    func left(_ disk: URL, _ name: String) async throws -> [[String]] {
        let prefix = Self.folder(name) + "/"
        return try await D.versions(disk).map { version in version.files.filter { $0.hasPrefix(prefix) }.map { String($0.dropFirst(prefix.count)) }.sorted() }
    }

    /// 备份完好（每块数据都读一遍）
    func intact(_ disk: URL) async throws {
        let restic = Restic(program: try BackupTests.restic(), cache: try BackupTests.temporary("缓存"))
        let checked = try await restic.run(["check", "--read-data"], repository: disk.appending(path: BackupAPI.folderName).path, password: BackupTests.password)
        #expect(checked.code == 0, "\(checked.said)")
    }

    func counts(_ mac: D.Mac) async throws -> TidyAPI.Counts? { try await mac.backups.state().tidy }
}

/// 能在半路卡住、出错的 restic：「坏了」里写着哪一步（或哪一步的第几回），那一步就出错；「等着」在，restore（或里面写的那一步）就一直等（被叫停才退）；
/// 一起来先认「叫停」再记下叫过哪一步：检查一看到记下了就叫停，那时还没认的话这一下就丢了；
/// 「装样子」里写着哪一步，那一步什么都不做、照样说成了；「锁着」里写着哪一步，那一步说被锁着；「重试过」里写着哪一步，那一步说删的时候重试过一回、照样做完
struct TidyTool {
    let program: URL, broken: URL, waiting: URL, idle: URL, locked: URL, retried: URL, calls: URL
    /// 最近一回改写时交给 restic 的那份名单
    let exclude: URL

    init() throws {
        let folder = try BackupTests.temporary("工具")
        (program, broken, waiting, calls) = (folder.appending(path: "restic"), folder.appending(path: "坏了"), folder.appending(path: "等着"), folder.appending(path: "叫过"))
        (idle, exclude) = (folder.appending(path: "装样子"), folder.appending(path: "名单"))
        (locked, retried) = (folder.appending(path: "锁着"), folder.appending(path: "重试过"))
        try """
            #!/bin/sh
            trap 'exit 130' INT TERM
            echo "$1" >> '\(calls.path)'
            [ -e '\(broken.path)' ] && [ "$1" = "$(cat '\(broken.path)')" ] && { echo 假装出错 >&2; exit 1; }
            [ -e '\(broken.path)' ] && [ "$1 $(grep -cx "$1" '\(calls.path)')" = "$(cat '\(broken.path)')" ] && { echo 假装出错 >&2; exit 1; }
            [ "$1" = rewrite ] && [ "$3" = --exclude-file ] && cp "$4" '\(exclude.path)'
            [ -e '\(locked.path)' ] && [ "$1" = "$(cat '\(locked.path)')" ] && { echo '{"message_type":"exit_error","code":11,"message":"unable to create lock in backend"}' >&2; exit 11; }
            [ -e '\(retried.path)' ] && [ "$1" = "$(cat '\(retried.path)')" ] && echo 'Remove(<data/0123>) returned error, retrying after 500ms: 编造的' >&2
            [ -e '\(idle.path)' ] && [ "$1" = "$(cat '\(idle.path)')" ] && exit 0
            step=restore; [ -s '\(waiting.path)' ] && step=$(cat '\(waiting.path)')
            if [ -e '\(waiting.path)' ] && { [ "$1" = "$step" ] || [ "$1 $(grep -cx "$1" '\(calls.path)')" = "$step" ]; }; then
              while [ -e '\(waiting.path)' ]; do sleep 0.05; done
            fi
            exec '\(try BackupTests.restic().path)' "$@"

            """.write(to: program, atomically: true, encoding: .utf8)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: program.path)
    }

    func count(_ step: String) -> Int { ((try? String(contentsOf: calls, encoding: .utf8)) ?? "").split(separator: "\n").filter { $0 == step }.count }
    func set(_ file: URL, _ text: String? = "") throws {
        if let text { try text.write(to: file, atomically: true, encoding: .utf8) } else { try? FileManager.default.removeItem(at: file) }
    }
}

/// 拖进来的一个文件：收进来以后在哪
struct Dragged {
    var id: Int64
    var folder: String
    var name: String
    var data: Data
    /// 原件在资料库里（也是备份里）的哪儿
    var path: String { folder + "/" + name }
    /// 差异里「条 文件」那种写法
    var key: String { (folder as NSString).lastPathComponent + " " + name }
}

extension TidyTesting {
    /// 照外框的做法拷到暂存处，再叫后台收
    func drag(_ mac: D.Mac, _ name: String, _ data: Data) async throws -> Dragged {
        let token = UUID().uuidString
        let staging = mac.library.staging.appending(path: token)
        try FileManager.default.createDirectory(at: staging, withIntermediateDirectories: true)
        try data.write(to: staging.appending(path: name))
        let added = try await LocalFileRoutes(library: mac.library).add(.init(staged: token + "/" + name, bytes: Int64(data.count)))
        try #require(!added.existed, "（检查自己的准备：内容要各不相同）\(name)")
        let folder = try #require(try mac.database.rows("SELECT folder FROM items WHERE id = ?", [.integer(added.id)]).first?[0].text)
        return Dragged(id: added.id, folder: folder, name: name, data: data)
    }

    /// 彻底删除
    func purge(_ mac: D.Mac, _ items: [Dragged]) async throws {
        let ids = items.map(\.id)
        _ = try await mac.library.trash(TrashAPI.Trash(ids: ids, trashed: true))
        _ = try await mac.library.purge(TrashAPI.Purge(ids: ids))
        await mac.library.finishDiscarding()
    }
}
