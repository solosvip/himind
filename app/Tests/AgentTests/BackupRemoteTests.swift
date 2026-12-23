import Foundation
import Shared
import Testing
@testable import Agent

// 备份到服务器（SFTP）和对象存储（S3）（第 1 段第 28 张工单）：填的几项怎么核对、怎么交给 restic、出错时说是哪一项（不连网的小检查），
// 再用真的 restic 对着本机的假服务备份、还原、逐个文件比对——假 S3 是 工具/全链路检查/假S3服务.py（照 AWS 签名第 4 版核对钥匙），
// 假 SFTP 是系统自带的 /usr/libexec/sftp-server（不开 ssh，直接当 restic 的 sftp.command）。不碰真的云、真的服务器。
@Suite struct BackupRemoteTests {
    typealias T = FakeTweets
    static let keyId = "e2e-key-id", secret = "e2e-secret", bucket = "himind-e2e"
    static let knownHosts = URL(filePath: "/资料 库/数据库/known_hosts")

    static func fields(_ pairs: [String: String]) -> [String: JSONValue] {
        pairs.mapValues { .string($0) }
    }

    static func invalid(_ pairs: [String: String]) -> BackupRemote.Invalid? {
        do {
            _ = try BackupRemote.read(fields(pairs))
            return nil
        } catch {
            return error
        }
    }

    static let server = ["kind": "sftp", "host": "nas.local", "user": "alice", "login": "key"]
    static let aliyun = ["kind": "s3", "provider": "aliyun", "region": "cn-hangzhou", "bucket": "my-bucket", "key_id": "LTAI", "secret": "s"]

    @Test("填的几项：缺了、写错了说是哪一项；没写的端口、文件夹用默认的（防：填错了只说「不行」，用户不知道改哪）")
    func readsFields() throws {
        #expect(Self.invalid(Self.server.merging(["host": ""]) { $1 })?.field == "host")
        #expect(Self.invalid(Self.server.merging(["host": "-oProxyCommand=x"]) { $1 })?.field == "host", "地址不能被 ssh 当成参数")
        #expect(Self.invalid(Self.server.merging(["port": "70000"]) { $1 })?.field == "port")
        #expect(Self.invalid(Self.server.merging(["user": "a b"]) { $1 })?.field == "user")
        #expect(Self.invalid(Self.server.merging(["login": "password"]) { $1 })?.field == "password", "用密码登录要填密码")
        #expect(Self.invalid(Self.server.merging(["folder": "../etc"]) { $1 })?.field == "folder")
        let (place, account) = try BackupRemote.read(Self.fields(Self.server))
        #expect(place == .server(.init(host: "nas.local", port: 22, user: "alice", login: .key, folder: "himind")) && account == .init())
        let (withPassword, secret) = try BackupRemote.read(Self.fields(Self.server.merging(["login": "password", "password": "pw", "port": "2222"]) { $1 }))
        #expect(withPassword == .server(.init(host: "nas.local", port: 2222, user: "alice", login: .password, folder: "himind")) && secret.password == "pw")

        #expect(Self.invalid(Self.aliyun.merging(["region": ""]) { $1 })?.field == "region")
        #expect(Self.invalid(Self.aliyun.merging(["bucket": "My_Bucket"]) { $1 })?.field == "bucket")
        #expect(Self.invalid(Self.aliyun.merging(["key_id": ""]) { $1 })?.field == "key_id")
        #expect(Self.invalid(Self.aliyun.merging(["secret": ""]) { $1 })?.field == "secret")
        #expect(Self.invalid(Self.aliyun.merging(["provider": "other"]) { $1 })?.field == "endpoint", "别的家要填地址")
        #expect(Self.invalid(Self.aliyun.merging(["provider": "other", "endpoint": "https://s3.example.com/bucket"]) { $1 })?.field == "endpoint")
        let (bucket, keys) = try BackupRemote.read(Self.fields(Self.aliyun.merging(["region": "oss-cn-hangzhou", "folder": "/备份/"]) { $1 }))
        #expect(bucket == .bucket(.init(provider: .aliyun, region: "cn-hangzhou", endpoint: nil, bucket: "my-bucket", folder: "备份")), "控制台上的 oss- 前缀也认")
        #expect(keys == .init(keyId: "LTAI", secret: "s"))
        let (other, _) = try BackupRemote.read(Self.fields(Self.aliyun.merging(["provider": "other", "region": "", "endpoint": "s3.example.com/"]) { $1 }))
        #expect(other == .bucket(.init(provider: .other, region: "", endpoint: "https://s3.example.com", bucket: "my-bucket", folder: "himind")))
    }

    @Test("交给 restic 的样子：阿里云、腾讯云照地域算地址，钥匙只走环境变量；服务器用系统 ssh，密码经 SSH_ASKPASS（防：钥匙、密码出现在命令行里）")
    func buildsTargets() throws {
        let keys = BackupRemote.Account(keyId: "LTAI", secret: "s3cr3t")
        let aliyun = BackupRemote.target(.bucket(.init(provider: .aliyun, region: "cn-hangzhou", endpoint: nil, bucket: "b-1", folder: "himind")), keys,
                                         knownHosts: Self.knownHosts, askpass: nil)
        #expect(aliyun.repository == "s3:https://oss-cn-hangzhou.aliyuncs.com/b-1/himind")
        #expect(aliyun.options == ["s3.bucket-lookup=dns", "s3.region=oss-cn-hangzhou"])
        #expect(aliyun.environment == ["AWS_ACCESS_KEY_ID": "LTAI", "AWS_SECRET_ACCESS_KEY": "s3cr3t"])
        let tencent = BackupRemote.target(.bucket(.init(provider: .tencent, region: "ap-guangzhou", endpoint: nil, bucket: "b-125", folder: "x/y")), keys,
                                          knownHosts: Self.knownHosts, askpass: nil)
        #expect(tencent.repository == "s3:https://cos.ap-guangzhou.myqcloud.com/b-125/x/y" && tencent.options == ["s3.bucket-lookup=dns", "s3.region=ap-guangzhou"])

        let key = BackupRemote.target(.server(.init(host: "nas.local", port: 2222, user: "alice", login: .key, folder: "/volume1/备份")), .init(),
                                      knownHosts: Self.knownHosts, askpass: URL(filePath: "/Applications/himind.app/Contents/MacOS/Agent"))
        #expect(key.repository == "sftp:server:/volume1/备份")
        let command = try #require(key.options.first)
        #expect(command.hasPrefix("sftp.command=/usr/bin/ssh -p 2222 "))
        #expect(command.contains("'UserKnownHostsFile=${HIMIND_KNOWN_HOSTS} ~/.ssh/known_hosts'") && command.contains("BatchMode=yes"))
        #expect(command.hasSuffix(" -l alice -s nas.local sftp"))
        #expect(key.environment == [BackupRemote.knownHostsVariable: Self.knownHosts.path], "用钥匙登录不带密码")

        let password = BackupRemote.target(.server(.init(host: "nas.local", port: 22, user: "alice", login: .password, folder: "himind")), .init(password: "pw"),
                                           knownHosts: Self.knownHosts, askpass: URL(filePath: "/x/Agent"))
        #expect(password.options.first?.contains("PreferredAuthentications=password,keyboard-interactive") == true)
        #expect(password.options.first?.contains("pw") == false, "密码不进命令行")
        #expect(password.environment["SSH_ASKPASS"] == "/x/Agent" && password.environment["SSH_ASKPASS_REQUIRE"] == "force")
        #expect(password.environment[AskPass.flag] == "1" && password.environment[AskPass.secret] == "pw")

        let fake = BackupRemote.target(.server(.init(host: "nas.local", port: 22, user: "alice", login: .key, folder: "/tmp/x")), .init(),
                                       knownHosts: Self.knownHosts, askpass: nil, sftpCommand: "/usr/libexec/sftp-server")
        #expect(fake.options == ["sftp.command=/usr/libexec/sftp-server"])
    }

    @Test("-o 的值带逗号、引号时包起来（restic 按 CSV 拆 -o）；ssh 问密码时后台只答密码，问要不要接着连答 no")
    func quotesAndAnswers() {
        #expect(Restic.option("s3.region=oss-cn-hangzhou") == "s3.region=oss-cn-hangzhou")
        #expect(Restic.option("sftp.command=ssh -o 'A=b,c'") == "\"sftp.command=ssh -o 'A=b,c'\"")
        #expect(Restic.option("x=\"y\"") == "\"x=\"\"y\"\"\"")
        #expect(AskPass.answer(environment: [:], prompt: "Password:") == nil, "平常开后台不受影响")
        #expect(AskPass.answer(environment: [AskPass.flag: "1", AskPass.secret: "pw"], prompt: "alice@nas's password: ") == "pw")
        #expect(AskPass.answer(environment: [AskPass.flag: "1", AskPass.secret: "pw"], prompt: "Are you sure you want to continue connecting (yes/no/[fingerprint])?") == "no")
        #expect(Restic.retrying("Stat(<config/>) returned error, retrying after 781.493452ms: Stat: The specified bucket does not exist") == "The specified bucket does not exist")
        #expect(Restic.retrying("Fatal: repository does not exist") == nil)
    }

    @Test("restic、ssh 的原话换成说哪一项错了（这几句是对着真的 restic 记下的）")
    func explainsErrors() {
        let bucket = BackupRemote.Place.bucket(.init(provider: .aliyun, region: "cn-hangzhou", endpoint: nil, bucket: "b-1", folder: "himind"))
        let other = BackupRemote.Place.bucket(.init(provider: .other, region: "", endpoint: "http://127.0.0.1:9", bucket: "b-1", folder: "himind"))
        let key = BackupRemote.Place.server(.init(host: "nas.local", port: 22, user: "alice", login: .key, folder: "himind"))
        let password = BackupRemote.Place.server(.init(host: "nas.local", port: 22, user: "alice", login: .password, folder: "himind"))
        #expect(BackupRemote.explain("The Access Key Id you provided does not exist in our records.", bucket).field == "key_id")
        #expect(BackupRemote.explain("The request signature we calculated does not match the signature you provided. Check your key and signing method.", bucket).field == "secret")
        #expect(BackupRemote.explain("The specified bucket does not exist", bucket).field == "bucket")
        #expect(BackupRemote.explain("The bucket you are attempting to access must be addressed using the specified endpoint.", bucket).field == "region")
        #expect(BackupRemote.explain("Get \"http://127.0.0.1:9/b-1/?location=\": dial tcp 127.0.0.1:9: connect: connection refused", other).field == "endpoint")
        #expect(BackupRemote.explain("dial tcp: lookup oss-cn-hangzhou.aliyuncs.com: no such host", bucket).field == nil, "阿里云连不上是网络，不是哪一项")
        #expect(BackupRemote.explain("subprocess /usr/bin/ssh: ssh: connect to host nas.local port 22: Connection refused\nFatal: unable to open repository", key).field == "port")
        #expect(BackupRemote.explain("subprocess /usr/bin/ssh: ssh: Could not resolve hostname nas.local: nodename nor servname provided, or not known", key).field == "host")
        #expect(BackupRemote.explain("subprocess /usr/bin/ssh: alice@nas.local: Permission denied (publickey).", key).field == "login")
        #expect(BackupRemote.explain("subprocess /usr/bin/ssh: alice@nas.local: Permission denied (publickey,password).", password).field == "password")
        #expect(BackupRemote.explain("subprocess /usr/bin/ssh: Host key verification failed.", key).field == "host")
        #expect(BackupRemote.explain("Fatal: create repository at sftp:server:himind failed: sftp: \"Permission denied\" (SSH_FX_PERMISSION_DENIED)", key).field == "folder")
        #expect(BackupRemote.explain("Fatal: 别的什么", key) == .init(field: nil, message: "操作失败：别的什么"))
    }

    // MARK: 对着假服务

    /// 开一个假 S3（端口挑空着的），回它的地址和停下它的办法
    static func fakeS3(_ storage: URL) throws -> (URL, Process) {
        let script = URL(filePath: #filePath).deletingLastPathComponent().appending(path: "../../../工具/全链路检查/假S3服务.py").standardizedFileURL
        let process = Process()
        process.executableURL = URL(filePath: "/usr/bin/env")
        process.arguments = ["python3", "-I", script.path, "0", storage.path]
        let out = Pipe()
        process.standardOutput = out
        try process.run()
        var line = Data()
        while let byte = try out.fileHandleForReading.read(upToCount: 1), !byte.isEmpty, byte != Data("\n".utf8) { line += byte }
        let port = try #require(Int(String(decoding: line, as: UTF8.self)), "假 S3 没开起来")
        return (URL(string: "http://127.0.0.1:\(port)")!, process)
    }

    static func s3(_ endpoint: URL, keyId: String = keyId, secret: String = secret, bucket: String = bucket, name: String? = nil) -> [String: JSONValue] {
        var body = fields(["kind": "s3", "provider": "other", "endpoint": endpoint.absoluteString, "bucket": bucket, "folder": "备份/himind",
                           "key_id": keyId, "secret": secret])
        if let name { body["name"] = .string(name) }
        return body
    }

    static func tested(_ agent: TestAgent, _ body: [String: JSONValue]) async throws -> BackupAPI.Tested {
        let reply = try await BackupTests.post(agent, BackupAPI.test, body)
        try #require(reply.status == 200, "\(reply.body)")
        return try WindowAPI.decoder.decode(BackupAPI.Tested.self, from: reply.data)
    }

    /// 用 restic 把对象存储上最新的一份还原出来
    static func restore(_ target: Restic.Target, to folder: URL) async throws {
        let restic = Restic(program: try BackupTests.restic(), cache: folder.deletingLastPathComponent().appending(path: "restic-cache"))
        let done = try await restic.run(["restore", "latest", "--target", folder.path], target: target, password: BackupTests.password)
        try #require(done.code == 0, "还原没成：\(done.said)")
    }

    @Test("quick：restic 一说要隔一会儿再试就叫它停下、交回原话（防：钥匙填错时测试连接干等十几分钟）")
    func quickStops() async throws {
        let work = try BackupTests.temporary("quick")
        let (endpoint, server) = try Self.fakeS3(work.appending(path: "存储桶"))
        defer { server.terminate(); try? FileManager.default.removeItem(at: work.deletingLastPathComponent()) }
        let restic = Restic(program: try BackupTests.restic(), cache: work.appending(path: "restic-cache"))
        let place = BackupRemote.Place.bucket(.init(provider: .other, region: "", endpoint: endpoint.absoluteString, bucket: Self.bucket, folder: "himind"))
        let started = Date()
        let finished = try await restic.run(["cat", "config"], target: BackupRemote.target(place, .init(keyId: "wrong", secret: Self.secret), knownHosts: Self.knownHosts, askpass: nil),
                                            password: BackupTests.password, quick: 20)
        #expect(finished.retried == "The Access Key Id you provided does not exist in our records.", "\(finished)")
        #expect(!finished.timedOut && Date().timeIntervalSince(started) < 10)
    }

    @Test("对象存储：测试连接说清钥匙、存储桶哪个错了；添加、备份、还原出来一样；钥匙只在钥匙串里，移除时一起删")
    func objectStorage() async throws {
        let secrets = MemorySecrets()
        let agent = try await BackupTests.start(secrets)
        let work = try BackupTests.temporary("S3")
        let (endpoint, server) = try Self.fakeS3(work.appending(path: "存储桶"))
        defer { server.terminate(); agent.stop(); try? FileManager.default.removeItem(at: work.deletingLastPathComponent()) }
        _ = try await agent.post("/v1/collect", T.collect(root: "100", [T.tweet("100", handle: "alice", text: "要备份到云上的一条")]))

        #expect(try await Self.tested(agent, Self.s3(endpoint)) == .init(ok: false, message: "请先设置备份密码"))
        _ = try await BackupTests.post(agent, BackupAPI.password, ["password": .string(BackupTests.password)])
        #expect(try await Self.tested(agent, Self.s3(endpoint, keyId: "wrong-id")).field == "key_id")
        #expect(try await Self.tested(agent, Self.s3(endpoint, secret: "wrong-secret")).field == "secret")
        #expect(try await Self.tested(agent, Self.s3(endpoint, bucket: "no-such-bucket")).field == "bucket")
        let closed = URL(string: "http://127.0.0.1:9")!
        let started = Date()
        #expect(try await Self.tested(agent, Self.s3(closed)).field == "endpoint")
        #expect(Date().timeIntervalSince(started) < Backups.patience, "连不上的一出现就说，不干等")
        #expect(try await Self.tested(agent, Self.s3(endpoint)) == .init(ok: true, message: "已连接：此位置尚无备份，添加后将创建备份"))
        #expect(try await agent.agent.backups.state().destinations.isEmpty, "测试连接不记下")

        let wrong = try await BackupTests.post(agent, BackupAPI.add, Self.s3(endpoint, secret: "wrong-secret"))
        #expect(wrong.status == 400 && wrong.body["error"].string?.hasPrefix("AccessKey Secret 无效") == true, "\(wrong.body)")
        let added = try await BackupTests.post(agent, BackupAPI.add, Self.s3(endpoint, name: "云上"))
        #expect(added.status == 200, "\(added.body)")
        var state = try await BackupTests.state(agent)
        let destination = try #require(state.destinations.first)
        #expect(destination.kind == .s3 && destination.name == "云上" && destination.location == "127.0.0.1 · \(Self.bucket)/备份/himind" && destination.reachable)
        #expect(try await Self.tested(agent, Self.s3(endpoint)) == .init(ok: true, message: "已连接：此位置已有一份 himind 备份，备份密码一致"))
        let again = try await BackupTests.post(agent, BackupAPI.add, Self.s3(endpoint))
        #expect(again.body["error"].string == "此位置已添加为备份位置「云上」")
        let stored = try #require(secrets.all[BackupRemote.account(for: destination.id)])
        #expect(try BackupRemote.decode(BackupRemote.Account.self, stored) == .init(keyId: Self.keyId, secret: Self.secret))

        state = try await BackupTests.backUp(agent)
        #expect(state.destinations.first?.lastResult == .ok, "\(String(describing: state.destinations.first))")
        let restored = work.appending(path: "还原", directoryHint: .isDirectory)
        let place = try #require(BackupRemote.place(kind: .s3, config: try await agent.agent.library.backupDestinations().first?.config))
        try await Self.restore(BackupRemote.target(place, .init(keyId: Self.keyId, secret: Self.secret), knownHosts: Self.knownHosts, askpass: nil), to: restored)
        let items = agent.library.appending(path: "收藏")
        #expect(try BackupTests.files(restored.appending(path: "收藏")) == BackupTests.files(items) && !BackupTests.files(items).isEmpty)
        // 防：钥匙写进了资料库（核心库里只有在哪）或备份里
        for folder in [agent.library, restored, work.appending(path: "存储桶")] {
            for (path, data) in try BackupTests.files(folder) { #expect(data.firstRange(of: Data(Self.secret.utf8)) == nil, "\(path) 里有 Secret") }
        }

        _ = try await BackupTests.post(agent, BackupAPI.remove, ["id": .string(destination.id)])
        #expect(secrets.all[BackupRemote.account(for: destination.id)] == nil, "移除时钥匙串里的账号一起删")
        #expect(secrets.all[Backups.account] == BackupTests.password, "备份密码还在")
    }

    @Test("服务器连不上：用真的 ssh 连本机一个没开的端口，说是端口的事（防：拼给 ssh 的参数写错了 ssh 不认，或者连不上时干等）")
    func realSSHRefused() async throws {
        let agent = try await TestAgent.start(backupSecrets: MemorySecrets(), restic: try BackupTests.restic())
        defer { agent.stop() }
        _ = try await BackupTests.post(agent, BackupAPI.password, ["password": .string(BackupTests.password)])
        let started = Date()
        let tested = try await Self.tested(agent, Self.fields(["kind": "sftp", "host": "127.0.0.1", "port": "9", "user": "himind-test", "login": "key"]))
        #expect(tested == .init(ok: false, message: "此服务器的端口 9 未开启 SSH，请检查端口", field: "port"))
        #expect(Date().timeIntervalSince(started) < Backups.patience)
    }

    /// 假 restic：照 CI 里撞上过的那样，ssh 说的那句丢了，只剩 restic 自己那句「sftp 没开成、对方断开」（待定第 14 张）
    static func lostSSHLine() throws -> URL {
        let folder = try BackupTests.temporary("假restic")
        let program = folder.appending(path: "restic")
        try """
            #!/bin/sh
            echo '{"message_type":"exit_error","code":1,"message":"Fatal: \(Self.sftpFailed)"}' >&2
            exit 1
            """.write(to: program, atomically: true, encoding: .utf8)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: program.path)
        return program
    }

    static let sftpFailed = "unable to open repository at sftp:server:himind: unable to start the sftp session, error: error receiving version packet from server: server unexpectedly closed connection: unexpected EOF"

    @Test("ssh 说的「连接被拒」丢了（restic 偶尔转不出来，CI 里撞上过）：自己敲一下端口——没开还是说端口的事；连得上照 restic 说的，不给一整段 JSON")
    func lostSSHLine() async throws {
        let agent = try await TestAgent.start(backupSecrets: MemorySecrets(), restic: try Self.lostSSHLine())
        defer { agent.stop() }
        _ = try await BackupTests.post(agent, BackupAPI.password, ["password": .string(BackupTests.password)])
        let closed = try await Self.tested(agent, Self.fields(["kind": "sftp", "host": "127.0.0.1", "port": "9", "user": "himind-test", "login": "key"]))
        #expect(closed == .init(ok: false, message: "此服务器的端口 9 未开启 SSH，请检查端口", field: "port"), "防：用户填错端口，看到的是 restic 的原文")
        // 端口上有东西在听（这里借检查用的后台自己的端口），只是不是 SSH：说不准是哪一项，照 restic 说的
        let port = String(agent.agent.port)
        let open = try await Self.tested(agent, Self.fields(["kind": "sftp", "host": "127.0.0.1", "port": port, "user": "himind-test", "login": "key"]))
        #expect(open == .init(ok: false, message: "操作失败：\(Self.sftpFailed)", field: nil), "防：把 restic 出错时那一行 JSON 原样给人看")
    }

    @Test("服务器：添加、备份、还原出来一样；服务器上的文件夹不存在时自己建；备份前先连一下，连不上马上说")
    func server() async throws {
        let work = try BackupTests.temporary("SFTP")
        let folder = work.appending(path: "远处的 NAS/himind备份").path
        let agent = try await TestAgent.start(backupSecrets: MemorySecrets(), restic: try BackupTests.restic(), sftpCommand: "/usr/libexec/sftp-server")
        defer { agent.stop(); try? FileManager.default.removeItem(at: work.deletingLastPathComponent()) }
        _ = try await agent.post("/v1/collect", T.collect(root: "100", [T.tweet("100", handle: "alice", text: "要备份到 NAS 的一条")]))
        _ = try await BackupTests.post(agent, BackupAPI.password, ["password": .string(BackupTests.password)])
        let body = Self.fields(["kind": "sftp", "host": "nas.local", "port": "22", "user": "alice", "login": "key", "folder": folder])
        #expect(try await Self.tested(agent, body).ok)
        let added = try await BackupTests.post(agent, BackupAPI.add, body)
        #expect(added.status == 200, "\(added.body)")
        var state = try await BackupTests.state(agent)
        #expect(state.destinations.first?.location == "alice@nas.local:\(folder)" && state.destinations.first?.name == "nas.local")
        #expect(FileManager.default.fileExists(atPath: folder + "/config"), "那里建好了一份备份")

        state = try await BackupTests.backUp(agent)
        #expect(state.destinations.first?.lastResult == .ok, "\(String(describing: state.destinations.first))")
        let restored = work.appending(path: "还原", directoryHint: .isDirectory)
        try await BackupTests.restore(URL(filePath: folder), to: restored)
        let items = agent.library.appending(path: "收藏")
        #expect(try BackupTests.files(restored.appending(path: "收藏")) == BackupTests.files(items))

        // 那里的备份被挪走了：备份前那一下就说清楚
        try FileManager.default.moveItem(atPath: folder, toPath: folder + "-挪走")
        state = try await BackupTests.backUp(agent)
        #expect(state.destinations.first?.lastResult == .failed && state.destinations.first?.lastMessage == "此位置找不到备份，可能已被删除或移走")
    }
}
