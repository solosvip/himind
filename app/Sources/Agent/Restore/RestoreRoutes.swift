import Foundation
import Shared

// 从备份还原用的接口（Shared 的 RestoreAPI，第 1 段第 30 张工单）：网页经外框转过来，外框是本机程序、不带 Origin。
// 带 Origin 的一律不收。找一找、开始的正文：外接硬盘或文件夹 {kind: folder, path, backup_password}；服务器、对象存储照添加时那几项（不要 name）再加 backup_password。
struct RestoreRoutes: Sendable {
    let restorer: Restorer

    func handle(_ request: Request) async -> Response {
        guard request.origin == nil else { return .rejected("这个接口只给 himind 窗口用", status: 403) }
        do {
            switch (request.method, request.path) {
            case ("GET", RestoreAPI.state): return .encoded(try await restorer.state())
            case ("POST", RestoreAPI.check):
                let (fields, password) = try Self.source(request.body)
                return .encoded(try await restorer.check(fields, password: password))
            case ("POST", RestoreAPI.start):
                let (fields, password) = try Self.source(request.body)
                return .encoded(try await restorer.start(fields, password: password))
            case ("POST", RestoreAPI.pause):
                guard case .bool(let paused)? = try RequestBody.fieldsOrEmpty(request.body)["paused"] else { throw Rejection.badRequest("paused 要写成 true 或者 false") }
                return .encoded(try await restorer.setPaused(paused))
            case (_, let path) where RestoreAPI.paths.contains(path):
                return .rejected("\(path) 不收 \(request.method)", status: 405)
            default: return .rejected("没有这个接口：\(request.path)", status: 404)
            }
        } catch let rejection as Rejection {
            return .rejected(rejection.message, status: rejection.status)
        } catch let missing as Restic.Missing {
            return .rejected(missing.description, status: 500)
        } catch {
            AgentLog.write("\(request.method) \(request.path) 出错：\(error)")
            return .rejected("从备份还原时出错，详细信息已记录在后台日志中", status: 500)
        }
    }

    /// 备份在哪那几项 + 备份密码（+ 挑了哪个资料库）；多写了别的说哪一项
    private static func source(_ body: Data) throws(Rejection) -> ([String: JSONValue], String) {
        var fields = try RequestBody.fieldsOrEmpty(body)
        guard case .string(let password)? = fields.removeValue(forKey: RestoreAPI.backupPassword), !password.isEmpty else {
            throw .badRequest("\(RestoreAPI.backupPassword) 要写备份密码")
        }
        let allowed: Set<String>
        switch fields["kind"]?.string.flatMap(BackupAPI.Kind.init(rawValue:)) {
        case .folder?: allowed = ["kind", "path"]
        case .sftp?: allowed = BackupRemote.serverFields.subtracting(["name"])
        case .s3?: allowed = BackupRemote.bucketFields.subtracting(["name"])
        case nil: throw .badRequest("kind 要是 folder、sftp 或者 s3")
        }
        // 开始还原时可以带上挑了哪个资料库（RestoreMacs）
        try RequestBody.only(fields, known: allowed.union([RestoreAPI.library]))
        if let chosen = fields[RestoreAPI.library], chosen.string == nil { throw .badRequest("\(RestoreAPI.library) 要写资料库编号") }
        return (fields, password)
    }
}
