import Foundation
import Shared

// 服务器（SFTP）、对象存储（S3 兼容的）这两种备份目的地（第 1 段第 28 张工单）：把设置里填的几项核对好（Form），换成交给 restic 的样子（target），
// restic 出错时的原话换成给人看的一句、说清是哪一项填错了（explain）。
// 资料库里只记「在哪」（Place 的 JSON）；服务器密码、对象存储的钥匙（Account）只进钥匙串（Backups 存取），不进资料库、不进备份。
// 服务器用系统的 ssh 连（restic 的 sftp.command）：头一回连上记下服务器的身份（accept-new），记在资料库 数据库/known_hosts（不进备份，换 Mac 还原后头一回再记），
// 也认用户 ~/.ssh/known_hosts 里已经记过的（身份对不上就不连）；用密码登录时 ssh 经 SSH_ASKPASS 问 himind 后台要密码（AskPass），密码只在环境变量里。
// restic 的 -o 是一串用逗号隔开的 CSV、sftp.command 再按引号拆成参数：带逗号、空格的设置照这两层的规矩包起来（Restic 里的 option、这里的 shellWord）。
enum BackupRemote {
    /// 在哪：服务器或者对象存储（资料库里记的是里面那个的 JSON：config、place）
    enum Place: Sendable, Equatable {
        case server(BackupAPI.Server)
        case bucket(BackupAPI.Bucket)

        var kind: BackupAPI.Kind {
            switch self {
            case .server: .sftp
            case .bucket: .s3
            }
        }
    }

    /// 登录要的：服务器密码（用密码登录时），对象存储的一对钥匙
    struct Account: Codable, Sendable, Equatable {
        var password: String?
        var keyId: String?
        var secret: String?
    }

    /// 填错了哪一项（字段名照正文）、怎么说
    struct Invalid: Error, Equatable {
        let field: String?
        let message: String
    }

    /// 钥匙串里这个目的地的账号那一条叫什么（和备份密码在同一组）
    static func account(for id: String) -> String { "dest-\(id)" }

    static let maxField = 300

    // MARK: 填的几项

    /// 正文里服务器、对象存储要的几项（kind 不是这两种回 nil）；name 另外看
    static func read(_ fields: [String: JSONValue]) throws(Invalid) -> (Place, Account) {
        switch fields["kind"]?.string {
        case BackupAPI.Kind.sftp.rawValue: return try server(fields)
        case BackupAPI.Kind.s3.rawValue: return try bucket(fields)
        default: throw Invalid(field: "kind", message: "kind 要是 sftp 或者 s3")
        }
    }

    /// 服务器那几项，正文里的字段名
    static let serverFields: Set<String> = ["kind", "host", "port", "user", "login", "password", "folder", "name"]
    /// 对象存储那几项
    static let bucketFields: Set<String> = ["kind", "provider", "region", "endpoint", "bucket", "folder", "key_id", "secret", "name"]

    private static func text(_ fields: [String: JSONValue], _ name: String) throws(Invalid) -> String {
        switch fields[name] {
        case nil, .null?: return ""
        case .string(let value)?:
            guard value.count <= maxField else { throw Invalid(field: name, message: "内容过长") }
            guard !value.contains(where: { $0.isNewline || $0 == "\0" }) else { throw Invalid(field: name, message: "不能包含换行") }
            return value
        default: throw Invalid(field: name, message: "\(name) 要写成一段字")
        }
    }

    private static func server(_ fields: [String: JSONValue]) throws(Invalid) -> (Place, Account) {
        let host = try text(fields, "host").trimmingCharacters(in: .whitespaces)
        guard !host.isEmpty else { throw Invalid(field: "host", message: "请填写服务器地址（域名或 IP）") }
        guard host.first != "-", host.allSatisfy({ $0.isASCII && ($0.isLetter || $0.isNumber || ".-:[]".contains($0)) }) else {
            throw Invalid(field: "host", message: "地址只能包含字母、数字、点和连字符（IPv6 地址可包含冒号）")
        }
        let port: Int
        switch fields["port"] {
        case nil, .null?: port = 22
        case .int(let value)?: port = Int(exactly: value) ?? 0
        case .double(let value)?: port = Int(exactly: value) ?? 0
        case .string(let value)?: port = value.trimmingCharacters(in: .whitespaces).isEmpty ? 22 : Int(value.trimmingCharacters(in: .whitespaces)) ?? 0
        default: port = 0
        }
        guard (1...65535).contains(port) else { throw Invalid(field: "port", message: "端口应为 1 到 65535 之间的数字，通常为 22") }
        let user = try text(fields, "user").trimmingCharacters(in: .whitespaces)
        guard !user.isEmpty else { throw Invalid(field: "user", message: "请填写登录服务器的用户名") }
        guard user.first != "-", user.allSatisfy({ $0.isASCII && ($0.isLetter || $0.isNumber || "._-".contains($0)) }) else {
            throw Invalid(field: "user", message: "用户名只能包含字母、数字、点、下划线和连字符")
        }
        guard let login = BackupAPI.Login(rawValue: try text(fields, "login")) else { throw Invalid(field: "login", message: "请选择登录方式：本机的 SSH 密钥或密码") }
        let password = try text(fields, "password")
        if login == .password, password.isEmpty { throw Invalid(field: "password", message: "请填写登录服务器的密码") }
        let folder = try text(fields, "folder").trimmingCharacters(in: .whitespaces)
        let shown = folder.isEmpty ? BackupAPI.remoteFolder : folder
        guard shown.first != "-", !shown.split(separator: "/").contains("..") else { throw Invalid(field: "folder", message: "文件夹不能以 - 开头，也不能包含 ..") }
        guard !shown.contains("'") else { throw Invalid(field: "folder", message: "文件夹名称不能包含单引号") }
        let place = BackupAPI.Server(host: host, port: port, user: user, login: login, folder: shown)
        return (.server(place), Account(password: login == .password ? password : nil))
    }

    private static func bucket(_ fields: [String: JSONValue]) throws(Invalid) -> (Place, Account) {
        guard let provider = BackupAPI.Provider(rawValue: try text(fields, "provider")) else { throw Invalid(field: "provider", message: "请选择对象存储服务商") }
        var region = try text(fields, "region").trimmingCharacters(in: .whitespaces).lowercased()
        if provider == .aliyun, region.hasPrefix("oss-") { region.removeFirst(4) }  // 控制台上写的 oss-cn-hangzhou 也认
        if provider != .other, region.isEmpty { throw Invalid(field: "region", message: "请选择存储桶所在地域") }
        guard region.allSatisfy({ $0.isASCII && ($0.isLetter || $0.isNumber || $0 == "-") }) else {
            throw Invalid(field: "region", message: "地域只能包含小写字母、数字和连字符，例如 cn-hangzhou")
        }
        var endpoint: String?
        if provider == .other {
            let given = try text(fields, "endpoint").trimmingCharacters(in: .whitespaces)
            guard !given.isEmpty else { throw Invalid(field: "endpoint", message: "请填写服务商提供的地址（Endpoint），例如 https://s3.example.com") }
            let full = given.contains("://") ? given : "https://" + given
            guard let url = URL(string: full), ["http", "https"].contains(url.scheme?.lowercased() ?? ""), let host = url.host(), !host.isEmpty,
                  url.query == nil, url.path.isEmpty || url.path == "/" else {
                throw Invalid(field: "endpoint", message: "地址应为 https://域名 的形式，不包含存储桶和路径")
            }
            endpoint = full.hasSuffix("/") ? String(full.dropLast()) : full
        }
        let bucket = try text(fields, "bucket").trimmingCharacters(in: .whitespaces)
        guard !bucket.isEmpty else { throw Invalid(field: "bucket", message: "请填写存储桶名称") }
        guard (3...63).contains(bucket.count), bucket.allSatisfy({ $0.isASCII && ($0.isLowercase || $0.isNumber || ".-".contains($0)) }),
              bucket.first?.isLetter == true || bucket.first?.isNumber == true else {
            throw Invalid(field: "bucket", message: "存储桶名称应为 3 到 63 个小写字母、数字或连字符")
        }
        var folder = try text(fields, "folder").trimmingCharacters(in: .whitespaces)
        while folder.hasPrefix("/") { folder.removeFirst() }
        while folder.hasSuffix("/") { folder.removeLast() }
        if folder.isEmpty { folder = BackupAPI.remoteFolder }
        guard !folder.split(separator: "/", omittingEmptySubsequences: false).contains(where: { $0.isEmpty || $0 == "." || $0 == ".." }),
              !folder.contains("?"), !folder.contains("#") else {
            throw Invalid(field: "folder", message: "文件夹路径不能包含空的层级、..、? 或 #")
        }
        let (idName, secretName) = names(provider)
        let keyId = try text(fields, "key_id").trimmingCharacters(in: .whitespaces)
        guard !keyId.isEmpty else { throw Invalid(field: "key_id", message: "请填写 \(idName)") }
        guard !keyId.contains(where: \.isWhitespace) else { throw Invalid(field: "key_id", message: "\(idName) 不能包含空格，请检查是否多复制了内容") }
        let secret = try text(fields, "secret").trimmingCharacters(in: .whitespaces)
        guard !secret.isEmpty else { throw Invalid(field: "secret", message: "请填写 \(secretName)") }
        let place = BackupAPI.Bucket(provider: provider, region: region, endpoint: endpoint, bucket: bucket, folder: folder)
        return (.bucket(place), Account(keyId: keyId, secret: secret))
    }

    /// 那一对钥匙各家怎么叫：腾讯云叫 SecretId、SecretKey，阿里云和大多数家叫 AccessKey ID、AccessKey Secret
    static func names(_ provider: BackupAPI.Provider) -> (id: String, secret: String) {
        provider == .tencent ? ("SecretId", "SecretKey") : ("AccessKey ID", "AccessKey Secret")
    }

    // MARK: 给 restic 的样子

    /// 交给 restic 的仓库地址、设置、环境变量。sftpCommand 给了（检查用）就用它代替 ssh；askpass 是密码登录时 ssh 问密码找的程序（后台自己）
    static func target(_ place: Place, _ account: Account, knownHosts: URL, askpass: URL?, sftpCommand: String? = nil) -> Restic.Target {
        switch place {
        case .server(let server):
            var environment: [String: String] = [:]
            var command = ["/usr/bin/ssh", "-p", String(server.port), "-o", "ConnectTimeout=15", "-o", "ServerAliveInterval=30",
                           "-o", "StrictHostKeyChecking=accept-new", "-o", "UserKnownHostsFile=${\(Self.knownHostsVariable)} ~/.ssh/known_hosts"]
            environment[Self.knownHostsVariable] = knownHosts.path
            if server.login == .password {
                command += ["-o", "PubkeyAuthentication=no", "-o", "PreferredAuthentications=password,keyboard-interactive", "-o", "NumberOfPasswordPrompts=1"]
                if let askpass {
                    environment["SSH_ASKPASS"] = askpass.path
                    environment["SSH_ASKPASS_REQUIRE"] = "force"
                    environment[AskPass.flag] = "1"
                    environment[AskPass.secret] = account.password ?? ""
                }
            } else {
                command += ["-o", "BatchMode=yes"]
            }
            command += ["-l", server.user, "-s", server.host, "sftp"]
            let line = sftpCommand ?? command.map(shellWord).joined(separator: " ")
            return Restic.Target(repository: "sftp:server:\(server.folder)", options: ["sftp.command=\(line)"], environment: environment)
        case .bucket(let bucket):
            let environment = ["AWS_ACCESS_KEY_ID": account.keyId ?? "", "AWS_SECRET_ACCESS_KEY": account.secret ?? ""]
            var options: [String] = []
            let base: String
            switch bucket.provider {
            case .aliyun:
                base = "https://oss-\(bucket.region).aliyuncs.com"
                options = ["s3.bucket-lookup=dns", "s3.region=oss-\(bucket.region)"]
            case .tencent:
                base = "https://cos.\(bucket.region).myqcloud.com"
                options = ["s3.bucket-lookup=dns", "s3.region=\(bucket.region)"]
            case .other:
                base = bucket.endpoint ?? ""
                if !bucket.region.isEmpty { options = ["s3.region=\(bucket.region)"] }
            }
            return Restic.Target(repository: "s3:\(base)/\(bucket.bucket)/\(bucket.folder)", options: options, environment: environment)
        }
    }

    /// ssh 的 UserKnownHostsFile 里写的环境变量（ssh 自己展开；资料库的路径带空格也不用再包一层引号）
    static let knownHostsVariable = "HIMIND_KNOWN_HOSTS"

    /// restic 拆 sftp.command 的规矩：带空格、引号的整个包在单引号里（单引号本身不许出现，填的时候拦掉了）
    static func shellWord(_ word: String) -> String {
        word.contains(where: { $0.isWhitespace || "'\"\\".contains($0) }) ? "'\(word)'" : word
    }

    /// 设置里给人看的「在哪」，也拿它认是不是加过了
    static func location(_ place: Place) -> String {
        switch place {
        case .server(let server):
            return "\(server.user)@\(server.host):\(server.folder)\(server.port == 22 ? "" : "（端口 \(server.port)）")"
        case .bucket(let bucket):
            let at = "\(bucket.bucket)/\(bucket.folder)"
            switch bucket.provider {
            case .aliyun: return "阿里云 OSS · \(bucket.region) · \(at)"
            case .tencent: return "腾讯云 COS · \(bucket.region) · \(at)"
            case .other: return "\(URL(string: bucket.endpoint ?? "")?.host() ?? "S3") · \(at)"
            }
        }
    }

    /// 不写名字时叫什么
    static func defaultName(_ place: Place) -> String {
        switch place {
        case .server(let server): return server.host
        case .bucket(let bucket):
            switch bucket.provider {
            case .aliyun: return "阿里云 OSS"
            case .tencent: return "腾讯云 COS"
            case .other: return URL(string: bucket.endpoint ?? "")?.host() ?? "对象存储"
            }
        }
    }

    // MARK: 出错时怎么说

    /// restic（和它开的 ssh）说的原话换成给人看的一句、填错的是哪一项（说不准是哪一项不给）
    static func explain(_ said: String, _ place: Place) -> Invalid {
        let text = said.lowercased()
        func has(_ any: String...) -> Bool { any.contains { text.contains($0) } }
        switch place {
        case .bucket(let bucket):
            let (idName, secretName) = names(bucket.provider)
            if has("access key id you provided does not exist", "invalidaccesskeyid") {
                return Invalid(field: "key_id", message: "\(idName) 无效：服务商处不存在此 ID")
            }
            if has("signature we calculated does not match", "signaturedoesnotmatch") {
                return Invalid(field: "secret", message: "\(secretName) 无效：与 \(idName) 不匹配")
            }
            if has("bucket does not exist", "nosuchbucket") {
                return Invalid(field: "bucket", message: "存储桶不存在，请检查名称\(bucket.provider == .other ? "" : "和地域")")
            }
            if has("must be addressed using the specified endpoint", "permanentredirect", "authorizationheadermalformed", "region is wrong", "incorrect region") {
                return Invalid(field: "region", message: "地域不正确：该存储桶不在所选地域")
            }
            if has("access denied", "accessdenied", "forbidden") {
                return Invalid(field: "key_id", message: "此密钥无权访问该存储桶。请在服务商的控制台中为它授予该存储桶的读写权限")
            }
            if has("connection refused", "no such host", "timeout", "timed out", "connection closed", "connection reset", "unreachable", "x509", "certificate", "tls") {
                return bucket.provider == .other
                    ? Invalid(field: "endpoint", message: "无法连接此地址，请检查地址（Endpoint）和网络")
                    : Invalid(field: nil, message: "无法连接\(bucket.provider == .aliyun ? "阿里云" : "腾讯云")，请检查网络")
            }
        case .server(let server):
            if has("could not resolve hostname", "nodename nor servname", "no such host", "name or service not known") {
                return Invalid(field: "host", message: "找不到此服务器，请检查地址")
            }
            if has("connection refused") { return closedPort(server) }
            if has("host key verification failed", "remote host identification has changed") {
                return Invalid(field: "host", message: "此服务器的身份与之前记录的不一致。如果服务器重装过，请在「终端」中运行 ssh-keygen -R \(server.host) 清除旧记录后重试")
            }
            if has("permission denied (", "too many authentication failures", "authentication failed") {
                return server.login == .password
                    ? Invalid(field: "password", message: "用户名或密码错误")
                    : Invalid(field: "login", message: "无法用本机的 SSH 密钥登录。请检查用户名，以及服务器上是否已添加此密钥的公钥；也可以改用密码登录")
            }
            if has("timed out", "no route to host", "network is unreachable", "connection closed by", "connection reset") { return unreachable }
            if has("subsystem request failed") {
                return Invalid(field: "host", message: "服务器未开启 SFTP。请在服务器（NAS）的设置中开启 SFTP")
            }
            if has("permission denied") {
                return Invalid(field: "folder", message: "无法写入此文件夹。请换一个文件夹，或检查它在服务器上的权限")
            }
        }
        // 最后一句多半是 restic 出错退出时写的 exit_error（JSON）：只要里面那句话
        let line = said.split(separator: "\n").last.map(String.init) ?? said
        let message = Restic.exitMessage(line) ?? line
        let plain = message.hasPrefix("Fatal: ") ? String(message.dropFirst("Fatal: ".count)) : message
        return Invalid(field: nil, message: plain.isEmpty ? "操作失败，原因未知" : "操作失败：\(plain)")
    }

    /// 服务器的 sftp 没开成、ssh 说的那句却丢了（见 PortProbe）：自己敲一下端口再说原因。不是这种情况、敲了也说不清（连得上）的回 nil
    static func knock(_ said: String, _ place: Place) async -> Invalid? {
        guard case .server(let server) = place, said.contains("unable to start the sftp session"), !said.contains("subprocess ") else { return nil }
        switch await PortProbe.knock(server.host, server.port) {
        case .refused: return closedPort(server)
        case .unreachable: return unreachable
        case .open: return nil
        }
    }

    private static func closedPort(_ server: BackupAPI.Server) -> Invalid {
        Invalid(field: "port", message: "此服务器的端口 \(server.port) 未开启 SSH，请检查端口")
    }

    private static let unreachable = Invalid(field: "host", message: "无法连接此服务器，请检查地址、端口和网络")

    /// 等太久还没连上时怎么说
    static func tooSlow(_ place: Place, seconds: Int) -> Invalid {
        switch place {
        case .server: Invalid(field: "host", message: "连接超时（\(seconds) 秒），请检查地址、端口和网络")
        case .bucket(let bucket):
            Invalid(field: bucket.provider == .other ? "endpoint" : nil, message: "连接超时（\(seconds) 秒），请检查\(bucket.provider == .other ? "地址（Endpoint）" : "网络")")
        }
    }

    /// 资料库 config 那一栏记的
    static func config(_ place: Place) throws -> String {
        switch place {
        case .server(let server): try encode(server)
        case .bucket(let bucket): try encode(bucket)
        }
    }

    /// 资料库里记的换回来；对不上（文件夹那种、记坏了）回 nil
    static func place(kind: BackupAPI.Kind, config: String?) -> Place? {
        guard let config else { return nil }
        switch kind {
        case .folder: return nil
        case .sftp: return (try? decode(BackupAPI.Server.self, config)).map(Place.server)
        case .s3: return (try? decode(BackupAPI.Bucket.self, config)).map(Place.bucket)
        }
    }

    static func encode(_ value: some Encodable) throws -> String {
        let encoder = JSONEncoder()
        encoder.keyEncodingStrategy = .convertToSnakeCase
        encoder.outputFormatting = .sortedKeys
        return String(decoding: try encoder.encode(value), as: UTF8.self)
    }

    static func decode<T: Decodable>(_ type: T.Type, _ text: String) throws -> T {
        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        return try decoder.decode(type, from: Data(text.utf8))
    }
}

/// ssh 用密码登录时问密码：ssh 开 SSH_ASKPASS 指的程序（就是 himind 后台自己），把要密码的那句当参数给它、读它印出来的那一行。
/// 后台一开头就看是不是被这样叫起来的（main.swift）：是就印出环境变量里的密码、马上退出，不开资料库。问「要不要接着连（yes/no）」答 no
enum AskPass {
    static let flag = "HIMIND_ASKPASS"
    static let secret = "HIMIND_SSH_PASSWORD"

    /// 不是被 ssh 叫起来问密码的回 nil
    static func answer(environment: [String: String], prompt: String?) -> String? {
        guard environment[flag] == "1" else { return nil }
        if let prompt, prompt.lowercased().contains("(yes/no") { return "no" }
        return environment[secret] ?? ""
    }
}
