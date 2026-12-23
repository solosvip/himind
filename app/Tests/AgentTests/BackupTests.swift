import Foundation
import Shared
import Testing
@testable import Agent

// 备份到外接硬盘或文件夹（第 1 段第 27 张工单）：用真的 restic（工具/取外部程序.sh 下的，和装进 himind.app 的是同一个），
// 备份到临时文件夹，再用 restic 还原到另一个临时文件夹逐个文件比对。备份密码放内存里的密钥簿（不碰钥匙串），资料库和备份里都搜不到；
// 模型、运行环境、缓存、正在用的数据库没进备份，数据库进的是备份前拍的快照。
@Suite struct BackupTests {
    typealias T = FakeTweets
    static let password = "correct horse battery"

    /// 工具/取外部程序.sh 下的 restic（没下过就先下，核对过 SHA256），外面包一层 quickKeys
    static func restic() throws -> URL {
        try #require(fast, "没拿到 restic：先跑 zsh 工具/取外部程序.sh")
    }

    private static let fast: URL? = {
        let script = URL(filePath: #filePath).deletingLastPathComponent().appending(path: "../../../工具/取外部程序.sh").standardizedFileURL
        let process = Process()
        // GitHub 的 Linux 机器上没有 zsh，那几行 bash 也认
        process.executableURL = URL(filePath: FileManager.default.isExecutableFile(atPath: "/bin/zsh") ? "/bin/zsh" : "/bin/bash")
        process.arguments = [script.path]
        let out = Pipe()
        process.standardOutput = out
        guard (try? process.run()) != nil else { return nil }
        let printed = String(decoding: out.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
        process.waitUntilExit()
        let path = printed.split(separator: "\n").last.map(String.init) ?? ""
        let cheap = URL(filePath: #filePath).deletingLastPathComponent().appending(path: "Support/cheap_key.py").path
        guard process.terminationStatus == 0, FileManager.default.isExecutableFile(atPath: path), !(path + cheap).contains("'") else { return nil }
        let wrapper = TestTemp.root.appending(path: "restic-检查用.sh")
        let text = quickKeys.replacingOccurrences(of: "@RESTIC@", with: path).replacingOccurrences(of: "@CHEAP@", with: cheap)
            .replacingOccurrences(of: "@TEMPLATES@", with: TestTemp.root.appending(path: "restic-空备份").path)
        guard (try? text.write(to: wrapper, atomically: true, encoding: .utf8)) != nil,
              (try? FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: wrapper.path)) != nil else { return nil }
        return wrapper
    }()

    /// restic 从密码算出钥匙时故意算很久，每回打开备份都要花这一下；一条备份的检查要开它二三十回，CI 一轮多出十来分钟（待定第 78 张）。
    /// 算多重写在备份的钥匙文件里，restic 没有开关调它，所以只在检查里：建钥匙的两样（新建备份、改密码）照旧由 restic 真做，
    /// 做完把那把钥匙换成最轻的（Support/cheap_key.py：密码、总钥匙、备份的内容都不变，密码错了照样打不开）。
    /// 2026-12-23 量的：打开一回从 0.53 秒降到 0.06 秒。换不成就算没过，不悄悄变慢。
    /// 别的命令原样交给 restic；建钥匙的要等它做完再换，停、超时的信号转给它，输入原样给它（改密码从输入读新密码）。
    /// 起 restic 那一下打开作业控制（set -m）：不然放到后面跑的程序不理会「叫停」（INT），外框叫停、超时都停不下它
    ///
    /// 还有两样只在检查里，省的都是 restic 白等的时间（2026-12-02 本机量的：最慢那条整理备份的检查单独跑 41 秒降到 23 秒，
    /// 两组整理备份的检查同时 6 条跑 105 秒降到 48 秒）：
    /// - 等锁：restic 每回加锁以后故意等 0.2 秒，再看有没有别的程序同时在加锁。只读的几样（列旧版本、列文件、找文件、比差异、数大小、读设置），
    ///   备份在本机文件夹、里面一把锁都没有时不加锁（restic 自带的 --no-lock）：每条检查用自己的临时备份，没有外人来抢，加锁必定成功，这一等是白等。
    ///   里面有锁（检查故意留下的、被叫停的程序留下的、应用自己正在写的）照旧加锁，应用碰到锁怎么办照样测得到。写的命令一律照旧。
    /// - 新建：在本机文件夹新建时，同一个密码只真建一回、留一份空备份当模子，以后复制模子（几十毫秒）。
    ///   这样同一轮检查里各个备份的编号一样：应用不用这个编号，
    ///   restic 只拿它给缓存分文件夹：同一个资料库里两个地方编号一样时共用一份缓存，restic 把对方的当成过期删掉，最多多读一回备份；
    ///   缓存里的都按内容取名、读时核对，读不错。服务器上的、文件夹里已经有东西的照旧真建（服务器上的建完也换成轻钥匙）
    static let quickKeys = #"""
        #!/bin/bash
        restic='@RESTIC@'
        run() {
          set -m; "$restic" "$@" <&0 &
          pid=$!; set +m
          trap 'kill -INT $pid 2>/dev/null' INT
          trap 'kill -TERM $pid 2>/dev/null' TERM
          while :; do wait $pid; code=$?; kill -0 $pid 2>/dev/null || return $code; done
        }
        cheap() { RESTIC_PASSWORD="$1" /usr/bin/python3 -I '@CHEAP@' "$restic" "$2" "$3" || { echo "检查用的轻钥匙没换成" >&2; exit 1; }; }
        repo= prev=
        for a in "$@"; do [ "$prev" = --repo ] && repo=$a; prev=$a; done
        # 假的备份服务器就在这台机器上：它的文件夹也直接看得到
        here=${repo#sftp:server:}
        case "$1" in
          snapshots|ls|find|diff|stats|cat)
            [ -n "$here" ] && [ -d "$here/locks" ] && [ -z "$(ls -A "$here/locks")" ] && exec "$restic" "$1" --no-lock "${@:2}" ;;
          init)
            if [ "$here" != "$repo" ]; then
              run "$@" || exit $?
              [ ! -d "$here/keys" ] || cheap "$RESTIC_PASSWORD" "$here" "$(ls "$here/keys")"
              exit 0
            fi
            if [ "${repo#/}" != "$repo" ] && { [ ! -e "$repo" ] || [ -z "$(ls -A "$repo")" ]; }; then
              mkdir -p '@TEMPLATES@'
              from="@TEMPLATES@/$(printf %s "$RESTIC_PASSWORD" | /usr/bin/shasum -a 256 | cut -c1-16)"
              if [ ! -d "$from" ]; then
                made="$from.$$" args=() prev=
                for a in "$@"; do if [ "$prev" = --repo ]; then args+=("$made"); else args+=("$a"); fi; prev=$a; done
                run "${args[@]}" >/dev/null || exit $?
                cheap "$RESTIC_PASSWORD" "$made" "$(ls "$made/keys")"
                ln -s "$made" "$from" 2>/dev/null || from=$made
              fi
              mkdir -p "$repo" && cp -R "$from/." "$repo/" && exit 0
            fi ;;
          key)
            if [ -d "$here/keys" ]; then
              before=$(ls "$here/keys") new=$(cat)
              run "$@" <<<"$new" || exit $?
              for name in $(ls "$here/keys"); do
                case "$before" in *"$name"*) ;; *) cheap "$new" "$here" "$name" ;; esac
              done
              exit 0
            fi ;;
        esac
        exec "$restic" "$@"
        """#

    static func temporary(_ name: String) throws -> URL {
        let folder = TestTemp.root.appending(path: "himind-backup-test-\(UUID().uuidString)/\(name)", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        return folder
    }

    static func start(_ secrets: MemorySecrets = MemorySecrets(), library: URL? = nil) async throws -> TestAgent {
        try await TestAgent.start(library: library, backupSecrets: secrets, restic: try restic())
    }

    static func state(_ agent: TestAgent) async throws -> BackupAPI.Backup {
        try WindowAPI.decoder.decode(BackupAPI.Backup.self, from: try await agent.get(BackupAPI.state).data)
    }

    /// 备份的请求等 60 秒：添加、测试连接要 restic 算一两回密码的钥匙，别的检查一起跑、电脑忙时一回就要好几秒
    static func post(_ agent: TestAgent, _ path: String, _ body: [String: JSONValue] = [:]) async throws -> TestAgent.Reply {
        try await agent.post(path, .object(body), origin: nil, wait: 60)
    }

    static func addFolder(_ agent: TestAgent, _ folder: URL, name: String? = nil) async throws -> TestAgent.Reply {
        var body: [String: JSONValue] = ["kind": .string("folder"), "path": .string(folder.path)]
        if let name { body["name"] = .string(name) }
        return try await post(agent, BackupAPI.add, body)
    }

    /// 立即备份，等它做完，回现在怎样
    static func backUp(_ agent: TestAgent) async throws -> BackupAPI.Backup {
        let started = try await post(agent, BackupAPI.run)
        #expect(started.status == 200, "\(started.body)")
        await agent.agent.backups.finish()
        return try await state(agent)
    }

    /// 用 restic 把最新的一份还原到 target
    static func restore(_ repository: URL, to target: URL, password: String = password) async throws {
        let restic = Restic(program: try restic(), cache: target.deletingLastPathComponent().appending(path: "restic-cache"))
        let done = try await restic.run(["restore", "latest", "--target", target.path], repository: repository.path, password: password)
        try #require(done.code == 0, "还原没成：\(done.said)")
    }

    /// 一个文件夹里所有的文件（相对它的路径 → 内容）
    static func files(_ folder: URL) throws -> [String: Data] {
        var found: [String: Data] = [:]
        let walker = FileManager.default.enumerator(at: folder, includingPropertiesForKeys: [.isRegularFileKey])
        while let file = walker?.nextObject() as? URL {
            guard try file.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile == true else { continue }
            found[String(file.standardizedFileURL.path.dropFirst(folder.standardizedFileURL.path.count))] = try Data(contentsOf: file)
        }
        return found
    }

    @Test("备份到临时文件夹再还原出来：内容文件、排版样式、数据库都一样；模型、运行环境、缓存、正在用的数据库没进去；密码只在密钥簿里")
    func backsUpAndRestores() async throws {
        let secrets = MemorySecrets()
        let agent = try await Self.start(secrets)
        let destination = try Self.temporary("T7")
        defer { agent.stop(); try? FileManager.default.removeItem(at: destination.deletingLastPathComponent()) }
        _ = try await agent.post("/v1/collect", T.collect(root: "100", [T.tweet("100", handle: "alice", text: "第一条收藏")]))
        _ = try await agent.post("/v1/collect", T.collect(root: "200", [T.tweet("200", handle: "bob", text: "第二条收藏")]))
        let items = agent.library.appending(path: "收藏")
        // 收藏里碰巧有个叫「缓存」的文件夹：照样备份（只排除资料库最外层的那几个）
        let nested = items.appending(path: "x/一个叫缓存的/缓存", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: nested, withIntermediateDirectories: true)
        try Data("留着".utf8).write(to: nested.appending(path: "内容.md"))
        for area in ["模型", "运行环境", "缓存"] { try Data("不备份 \(area)".utf8).write(to: agent.library.appending(path: "\(area)/大文件.bin")) }
        // 排版样式是用户自己写的，跟着备份（公众号这条线第 10 张）
        try Data("留白多，适合长文\n".utf8).write(to: agent.library.appending(path: "排版样式/简洁.md"))

        var state = try await Self.state(agent)
        #expect(state == BackupAPI.Backup(password: false, destinations: []))
        #expect(try await Self.post(agent, BackupAPI.run).body["error"].string == "请先设置备份密码")
        #expect(try await Self.addFolder(agent, destination).body["error"].string == "请先设置备份密码", "没密码不能加目的地")
        let short = try await Self.post(agent, BackupAPI.password, ["password": .string("1234567")])
        #expect(short.status == 400 && short.body["error"].string == "备份密码至少需要 8 个字符")
        let set = try await Self.post(agent, BackupAPI.password, ["password": .string(Self.password)])
        #expect(set.status == 200 && set.body["password"] == .bool(true))
        #expect(set.data.firstRange(of: Data(Self.password.utf8)) == nil, "回话只说设过没有，不带密码")
        #expect(try await Self.post(agent, BackupAPI.password, ["password": .string("another password")]).status == 409, "这一版只能设一次")
        #expect(secrets.all == [Backups.account: Self.password])
        #expect(try await Self.post(agent, BackupAPI.run).body["error"].string == "请先添加备份位置")

        let inside = try await Self.addFolder(agent, items)
        #expect(inside.status == 400 && inside.body["error"].string?.hasPrefix("备份不能放在资料库内") == true)
        let added = try await Self.addFolder(agent, destination)
        #expect(added.status == 200, "\(added.body)")
        state = try await Self.state(agent)
        let repository = destination.appending(path: BackupAPI.folderName)
        #expect(state.destinations.map(\.name) == ["T7"] && state.destinations.first?.location == Library.realPath(repository).path)
        #expect(state.destinations.first?.reachable == true && state.destinations.first?.lastAt == nil)
        #expect(try await Self.addFolder(agent, destination).body["error"].string == "此文件夹已添加为备份位置「T7」")
        #expect(try await Self.addFolder(agent, repository).body["error"].string == "此文件夹已添加为备份位置「T7」", "选那份备份本身也认得出")

        state = try await Self.backUp(agent)
        let done = try #require(state.destinations.first)
        #expect(state.running == nil && done.lastResult == .ok && done.lastMessage == nil, "\(done)")
        #expect(done.lastAt == TestAgent.now && (done.lastFiles ?? 0) >= 5 && (done.lastAdded ?? 0) > 0, "\(done)")
        #expect(!FileManager.default.fileExists(atPath: agent.library.appending(path: Library.backupSnapshot).path), "数据库快照传完就删")

        let restored = try Self.temporary("还原")
        defer { try? FileManager.default.removeItem(at: restored.deletingLastPathComponent()) }
        try await Self.restore(repository, to: restored)
        // 防：内容文件少了、变了，或者模型、缓存这些也进了备份
        #expect(try Self.files(restored.appending(path: "收藏")) == Self.files(items))
        let top = try FileManager.default.contentsOfDirectory(atPath: restored.path).sorted()
        #expect(top == [Library.backupSnapshot, "收藏", "排版样式"].sorted(), "最外层只有收藏、排版样式和数据库的快照：\(top)")
        #expect(try String(contentsOf: restored.appending(path: "排版样式/简洁.md"), encoding: .utf8) == "留白多，适合长文\n")
        let snapshot = try SQLite(path: restored.appending(path: "\(Library.backupSnapshot)/核心库.sqlite").path)
        let live = try SQLite(path: agent.library.appending(path: "数据库/核心库.sqlite").path)
        let query = "SELECT id, source, source_id, folder, saved_at, read_state, lead FROM items ORDER BY id"
        #expect(try snapshot.rows(query) == live.rows(query) && live.rows(query).count == 2, "快照里的收藏和正在用的一样")
        #expect(try snapshot.rows("SELECT id, location FROM backup_destinations").count == 1, "目的地跟着数据库进了备份")

        // 防：密码写进了资料库或备份里的哪个文件
        for folder in [agent.library, destination] {
            for (path, data) in try Self.files(folder) { #expect(data.firstRange(of: Data(Self.password.utf8)) == nil, "\(path) 里有备份密码") }
        }
    }

    @Test("那里已经有一份备份：密码对了接着用，不对说清楚；有个不是备份的 himind备份 不碰；硬盘拔了说没连上；移除不删备份")
    func existingAndMissing() async throws {
        let shared = try Self.temporary("共用的硬盘")
        defer { try? FileManager.default.removeItem(at: shared.deletingLastPathComponent()) }
        let first = try await Self.start()
        defer { first.stop() }
        _ = try await Self.post(first, BackupAPI.password, ["password": .string(Self.password)])
        #expect(try await Self.addFolder(first, shared, name: "  家里的硬盘 ").status == 200)
        #expect(try await Self.state(first).destinations.map(\.name) == ["家里的硬盘"])

        let other = try await Self.start()
        defer { other.stop() }
        _ = try await Self.post(other, BackupAPI.password, ["password": .string("a different password")])
        let wrong = try await Self.addFolder(other, shared)
        #expect(wrong.status == 400 && wrong.body["error"].string == "此位置已有一份 himind 备份，但它的备份密码与当前设置的不同")

        let again = try await Self.start()
        defer { again.stop() }
        _ = try await Self.post(again, BackupAPI.password, ["password": .string(Self.password)])
        #expect(try await Self.addFolder(again, shared).status == 200, "换了资料库（换新 Mac）同一个密码接着用那份备份")

        let messy = try Self.temporary("乱的")
        try FileManager.default.createDirectory(at: messy.appending(path: BackupAPI.folderName), withIntermediateDirectories: true)
        try Data("别的东西".utf8).write(to: messy.appending(path: "\(BackupAPI.folderName)/说明.txt"))
        let refused = try await Self.addFolder(again, messy)
        #expect(refused.body["error"].string?.hasPrefix("所选文件夹中已有一个「himind备份」，但其中不是备份") == true)
        #expect(try Data(contentsOf: messy.appending(path: "\(BackupAPI.folderName)/说明.txt")) == Data("别的东西".utf8), "不碰它")

        // 硬盘拔了：那份备份找不到
        let unplugged = shared.deletingLastPathComponent().appending(path: "拔下来的")
        try FileManager.default.moveItem(at: shared, to: unplugged)
        var state = try await Self.state(again)
        #expect(state.destinations.first?.reachable == false)
        state = try await Self.backUp(again)
        let failed = try #require(state.destinations.first)
        #expect(failed.lastResult == .failed && failed.lastMessage?.hasSuffix("外接硬盘未连接，或文件夹已被移走") == true, "\(failed)")

        try FileManager.default.moveItem(at: unplugged, to: shared)
        let removed = try await Self.post(again, BackupAPI.remove, ["id": .string(failed.id)])
        let left = try await Self.state(again).destinations
        #expect(removed.status == 200 && left.isEmpty)
        #expect(Backups.isRepository(shared.appending(path: BackupAPI.folderName)), "移除只是不再备份到那里，备份文件不删")
        #expect(try await Self.post(again, BackupAPI.remove, ["id": .string(failed.id)]).status == 404)
    }

    @Test("有个文件读不到：其余照样备份，结果写有几个读不到") func unreadableFile() async throws {
        let agent = try await Self.start()
        let destination = try Self.temporary("硬盘")
        let locked = agent.library.appending(path: "收藏/锁着的.md")
        defer {
            try? FileManager.default.setAttributes([.posixPermissions: 0o644], ofItemAtPath: locked.path)
            agent.stop()
            try? FileManager.default.removeItem(at: destination.deletingLastPathComponent())
        }
        _ = try await agent.post("/v1/collect", T.collect(root: "100", [T.tweet("100", text: "读得到的")]))
        try Data("读不到".utf8).write(to: locked)
        try FileManager.default.setAttributes([.posixPermissions: 0o000], ofItemAtPath: locked.path)
        _ = try await Self.post(agent, BackupAPI.password, ["password": .string(Self.password)])
        _ = try await Self.addFolder(agent, destination)
        let result = try #require(try await Self.backUp(agent).destinations.first)
        #expect(result.lastResult == .partial && result.lastMessage == "1 个文件无法读取，未能备份（例如 /收藏/锁着的.md）", "\(result)")
    }

    @Test("接口只给窗口：带 Origin 的不收；正文多写、写错类型、用错方法都拒收") func routesGuard() async throws {
        let agent = try await Self.start()
        defer { agent.stop() }
        #expect(try await agent.get(BackupAPI.state, origin: TestAgent.pluginOrigin).status == 403)
        #expect(try await agent.post(BackupAPI.password, .object(["password": .string(Self.password)])).status == 403)
        #expect(try await Self.post(agent, BackupAPI.password, ["password": .string(Self.password), "hint": .string("生日")]).body["error"].string == "不认识的一项：hint")
        #expect(try await Self.post(agent, BackupAPI.password, ["password": .int(12345678)]).body["error"].string == "password 要写成一段字")
        #expect(try await Self.post(agent, BackupAPI.add, ["kind": .string("ftp"), "path": .string("/tmp")]).body["error"].string == "kind 要是 folder、sftp 或者 s3")
        #expect(try await Self.post(agent, BackupAPI.add, ["kind": .string("s3"), "path": .string("/tmp")]).body["error"].string == "不认识的一项：path", "每种只收它要的几项")
        #expect(try await Self.post(agent, BackupAPI.test, ["kind": .string("folder")]).body["error"].string == "kind 要是 sftp 或者 s3")
        #expect(try await agent.get(BackupAPI.run).status == 405)
    }
}
