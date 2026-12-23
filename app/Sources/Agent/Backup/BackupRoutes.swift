import Foundation
import Shared

// 设置「备份」用的接口（Shared 的 BackupAPI，第 1 段第 27 张工单）：网页经外框转过来，外框是本机程序、不带 Origin。
// 带 Origin 的一律不收：插件、网页都碰不到备份密码、改不了备份到哪。正文多写了别的、类型不对都拒收，原话写清楚哪里不对。
// 备份密码只进不出：回话里只说设过没有。什么时候自动备份、历史版本是第 29 张加的，恢复演练、改备份密码是第 30 张。
struct BackupRoutes: Sendable {
    let backups: Backups

    func handle(_ request: Request) async -> Response {
        guard request.origin == nil else { return .rejected("这个接口只给 himind 窗口用", status: 403) }
        do {
            switch (request.method, request.path) {
            case ("GET", BackupAPI.state): return .encoded(try await backups.state())
            case ("POST", BackupAPI.password):
                let fields = try RequestBody.fieldsOrEmpty(request.body, known: ["password"])
                guard case .string(let password)? = fields["password"] else { throw Rejection.badRequest("password 要写成一段字") }
                return .encoded(try await backups.setPassword(password))
            case ("POST", BackupAPI.changePassword):
                let fields = try RequestBody.fieldsOrEmpty(request.body, known: ["old", "new"])
                guard case .string(let old)? = fields["old"] else { throw Rejection.badRequest("old 要写成一段字") }
                guard case .string(let new)? = fields["new"] else { throw Rejection.badRequest("new 要写成一段字") }
                return .encoded(try await backups.changePassword(old: old, new: new))
            case ("POST", BackupAPI.add):
                let fields = try RequestBody.fieldsOrEmpty(request.body)
                switch fields["kind"]?.string.flatMap(BackupAPI.Kind.init(rawValue:)) {
                case .folder?:
                    try RequestBody.only(fields, known: ["kind", "path", "name"])
                    guard case .string(let path)? = fields["path"] else { throw Rejection.badRequest("path 要写选的文件夹") }
                    return .encoded(try await backups.addFolder(path: path, name: try Self.name(fields)))
                case let kind?:
                    try RequestBody.only(fields, known: kind == .sftp ? BackupRemote.serverFields : BackupRemote.bucketFields)
                    return .encoded(try await backups.addRemote(fields, name: try Self.name(fields)))
                case nil: throw Rejection.badRequest("kind 要是 folder、sftp 或者 s3")
                }
            case ("POST", BackupAPI.test):
                let fields = try RequestBody.fieldsOrEmpty(request.body)
                switch fields["kind"]?.string.flatMap(BackupAPI.Kind.init(rawValue:)) {
                case let kind? where kind != .folder:
                    try RequestBody.only(fields, known: kind == .sftp ? BackupRemote.serverFields : BackupRemote.bucketFields)
                    return .encoded(try await backups.test(fields))
                default: throw Rejection.badRequest("kind 要是 sftp 或者 s3")
                }
            case ("POST", BackupAPI.remove):
                guard case .string(let id)? = try RequestBody.fieldsOrEmpty(request.body, known: ["id"])["id"] else { throw Rejection.badRequest("id 要写成一段字") }
                return .encoded(try await backups.remove(id: id))
            case ("POST", BackupAPI.run):
                _ = try RequestBody.fieldsOrEmpty(request.body, known: [])
                return .encoded(try await backups.start())
            case ("POST", BackupAPI.schedule):
                return .encoded(try await backups.setSchedule(try Self.schedule(request.body)))
            case ("POST", BackupAPI.history):
                guard case .string(let id)? = try RequestBody.fieldsOrEmpty(request.body, known: ["id"])["id"] else { throw Rejection.badRequest("id 要写成一段字") }
                return .encoded(try await backups.history(id: id))
            case ("POST", BackupAPI.drill):
                guard case .string(let id)? = try RequestBody.fieldsOrEmpty(request.body, known: ["id"])["id"] else { throw Rejection.badRequest("id 要写成一段字") }
                return .encoded(try await backups.startDrill(id: id))
            case ("POST", BackupAPI.macs):
                let fields = try RequestBody.fields(request.body, known: ["choice", "merge"])
                guard let choice = fields["choice"]?.string.flatMap(BackupAPI.MacChoice.init(rawValue:)) else {
                    throw Rejection.badRequest("choice 要是 retired 或者 separate")
                }
                let merge: Bool
                switch fields["merge"] {
                case nil: merge = false
                case .bool(let value)?: merge = value
                default: throw Rejection.badRequest("merge 要写成 true 或者 false")
                }
                if merge, choice != .retired { throw Rejection.badRequest("merge 只能跟着 retired") }
                return .encoded(try await backups.decideMacs(choice, merge: merge))
            case ("GET", BackupAPI.macsExtra):
                return .encoded(try await backups.macsExtra())
            case ("GET", TidyAPI.list):
                guard let kind = request.query["kind"].flatMap(TidyAPI.Kind.init(rawValue:)) else { throw Rejection.badRequest("kind 要是 only、broken、local 或者 updated") }
                return .encoded(try await backups.tidyList(kind))
            case ("POST", TidyAPI.decide):
                return .encoded(try await backups.decide(try Self.decisions(request.body)))
            case ("POST", TidyAPI.erase):
                guard case .array(let rows)? = try RequestBody.fields(request.body, known: ["folders"])["folders"] else { throw Rejection.badRequest("folders 要写成一列") }
                let folders = rows.compactMap(\.string)
                guard folders.count == rows.count, folders.count <= TidyAPI.maxDecisions else { throw Rejection.badRequest("folders 里要写收藏的文件夹，一次最多 \(TidyAPI.maxDecisions) 条") }
                return .encoded(try await backups.eraseNow(folders))
            case (_, let path) where BackupAPI.paths.contains(path) || TidyAPI.paths.contains(path):
                return .rejected("\(path) 不收 \(request.method)", status: 405)
            default: return .rejected("没有这个接口：\(request.path)", status: 404)
            }
        } catch let rejection as Rejection {
            return .rejected(rejection.message, status: rejection.status)
        } catch let missing as Restic.Missing {
            return .rejected(missing.description, status: 500)
        } catch {
            AgentLog.write("\(request.method) \(request.path) 出错：\(error)")
            return .rejected("设置备份时出错，详细信息已记录在后台日志中", status: 500)
        }
    }

    /// 什么时候自动备份：四项都要写（mode、hours、hour、only_on_power），类型不对说哪一项
    private static func schedule(_ body: Data) throws(Rejection) -> BackupAPI.Schedule {
        let fields = try RequestBody.fieldsOrEmpty(body, known: ["mode", "hours", "hour", "only_on_power"])
        guard let mode = fields["mode"]?.string.flatMap(BackupAPI.Schedule.Mode.init(rawValue:)) else { throw .badRequest("mode 要是 hours、daily、idle 或者 manual") }
        guard case .int(let hours)? = fields["hours"], abs(hours) < 1_000 else { throw .badRequest("hours 要写成整数") }
        guard case .int(let hour)? = fields["hour"], abs(hour) < 1_000 else { throw .badRequest("hour 要写成整数") }
        guard case .bool(let power)? = fields["only_on_power"] else { throw .badRequest("only_on_power 要写成 true 或者 false") }
        return BackupAPI.Schedule(mode: mode, hours: Int(hours), hour: Int(hour), onlyOnPower: power)
    }

    /// 「整理备份」里定的：一条一条认，哪条写得不对说哪里不对，一条也不记
    private static func decisions(_ body: Data) throws(Rejection) -> [(kind: TidyAPI.Kind, folder: String, choice: TidyAPI.Choice?)] {
        guard case .array(let rows)? = try RequestBody.fields(body, known: ["decisions"])["decisions"] else { throw .badRequest("decisions 要写成一列") }
        guard rows.count <= TidyAPI.maxDecisions else { throw .badRequest("一次最多 \(TidyAPI.maxDecisions) 条") }
        var decisions: [(kind: TidyAPI.Kind, folder: String, choice: TidyAPI.Choice?)] = []
        for row in rows {
            guard case .object(let fields) = row else { throw .badRequest("decisions 里每一条要写成 kind、folder、choice") }
            try RequestBody.only(fields, known: ["kind", "folder", "choice"])
            guard let kind = fields["kind"]?.string.flatMap(TidyAPI.Kind.init(rawValue:)) else { throw .badRequest("kind 要是 only 或者 broken") }
            guard let folder = fields["folder"]?.string, !folder.isEmpty else { throw .badRequest("folder 要写收藏的文件夹") }
            switch fields["choice"] {
            case .null?: decisions.append((kind, folder, nil))
            case .string(let text)?:
                guard let choice = TidyAPI.Choice(rawValue: text) else { throw .badRequest("choice 要是 restore、keep、delete 或者 null") }
                decisions.append((kind, folder, choice))
            default: throw .badRequest("choice 要是 restore、keep、delete 或者 null")
            }
        }
        return decisions
    }

    private static func name(_ fields: [String: JSONValue]) throws(Rejection) -> String? {
        switch fields["name"] {
        case nil, .null?: return nil
        case .string(let text)?: return text
        default: throw .badRequest("name 要写成一段字")
        }
    }
}
