import Foundation
import Shared

// 设置「备份」背后的（第 1 段第 27 张工单，Shared 的 BackupAPI）：备份密码、目的地、立即备份。
// 目的地有文件夹、服务器、对象存储三种（后两种第 28 张，填的几项和怎么连在 BackupRemote）：服务器、对象存储加之前先连一次（测试连接也是这一下），
// 每次备份前也先连一下：连不上、钥匙不对时 restic 会一直重试，先连这一下能马上说清楚，不在那里干等十几分钟。账号存钥匙串，账户名 BackupRemote.account(for:)。
// 一次只备份一回：先给数据库拍快照（Library+Backup），再一个个目的地交给 restic（Restic）传，传完记下结果、删掉快照；
// 传成了、离上次清过期旧版本过了一周，接着清（BackupAPI.keep）；离上回恢复演练过了一个月，接着演练（第 30 张，Backups+Drill）。
// 自动备份（第 29 张，Backups+Schedule、BackupScheduler）也走 start(only:)；点「恢复演练」走 startDrill，和备份一次只做一样。
// 密码在钥匙串（KeychainSecrets.backup；检查里换成记在内存里的），只在开 restic 时经环境变量交给它，从不回给网页。
// 改备份密码（第 30 张，Backups+Password）：还是旧密码的目的地，钥匙串里另记着它的旧密码；备份前先换成新的，没换成就用旧的接着备份。
actor Backups {
    /// 钥匙串里备份密码那一条的账户名
    static let account = "password"
    /// 快照上记的电脑名：用户给 Mac 改了名，restic 照样认得出上一份（只传变化的部分）
    static let host = "himind"
    /// 目的地的名字最多几个字
    static let maxName = 40
    /// 连服务器、对象存储时最多等几秒（建备份等两倍）
    static let patience: Double = 20

    let library: Library
    let secrets: any AISecrets
    let restic: Restic
    /// 这台电脑现在怎样（几点、多久没人动、插没插电）：自动备份看它，检查里换成假的
    let machine: @Sendable () -> BackupSchedule.Machine
    /// 服务器用密码登录时，ssh 找它要密码（后台自己，见 AskPass）
    private let askpass: URL?
    /// 检查用：服务器那种不开 ssh，直接用这条命令当 SFTP 服务器（本机的 sftp-server）
    private let sftpCommand: String?
    private var running: BackupAPI.Running?
    private var job: Task<Void, Never>?
    /// 这一回在备份哪几个目的地（做完清空）：正在补的先不说「好久没备份成」（第 43 张工单，Backups+Schedule 的 newWarnings）
    private(set) var backingUp: Set<String> = []
    /// 从备份恢复（备份整理第 05 张）停了一下：什么时候再来、为什么
    var tidyPause: (until: Date, message: String?)?
    /// 从备份删除（第 06 张）：哪个位置停了一下、什么时候再来、为什么；正在删哪些；正在记几份决定
    var erasePauses: [String: (until: Date, message: String)] = [:]
    var erasing: Erasing?
    var recordingDecisions = 0
    /// 从备份恢复了图片、视频：列表要的缩略图该做了（下载工人那边）
    private(set) var arrived: @Sendable () async -> Void = {}

    /// 这台 Mac：每份备份记着是哪台写的（备份整理第 02 张，Backups+Macs）
    nonisolated let mac: BackupMac

    /// program：restic 在哪（应用里带的，检查给 工具/取外部程序.sh 下的那个）；mac 检查里给假的，好在一台机器上演两台
    init(library: Library, secrets: any AISecrets, program: URL, askpass: URL? = Bundle.main.executableURL, sftpCommand: String? = nil,
         machine: (@Sendable () -> BackupSchedule.Machine)? = nil, mac: BackupMac = .this) {
        self.library = library
        self.mac = mac
        self.machine = machine ?? MachineState.live(now: library.now)
        self.secrets = secrets
        restic = Restic(program: program, cache: library.backupCache)
        self.askpass = askpass
        self.sftpCommand = sftpCommand
    }

    func state() async throws -> BackupAPI.Backup {
        let records = try await library.backupDestinations()
        let schedule = try await library.backupSchedule()
        let machine = machine()
        let destinations = records.map { record in
            BackupAPI.Destination(id: record.id, kind: record.kind, name: record.name, location: record.location,
                                  reachable: Self.reachable(record),
                                  lastAt: record.lastAt, lastResult: record.lastResult, lastMessage: record.lastMessage,
                                  lastAdded: record.lastAdded, lastFiles: record.lastFiles, lastOkAt: record.lastOkAt,
                                  stale: BackupSchedule.stale(record.past, schedule, now: machine.now), drill: record.drill,
                                  oldPassword: (try? secrets.hasKey(for: Self.oldAccount(record.id))) ?? false, erased: record.erased,
                                  other: record.other)
        }
        return BackupAPI.Backup(password: try secrets.hasKey(for: Self.account), destinations: destinations, running: running,
                                schedule: schedule, nextAt: nextAt(records, schedule), onBattery: !machine.onPower, tidy: try await tidyState())
    }

    func whenRestored(_ arrived: @escaping @Sendable () async -> Void) { self.arrived = arrived }

    /// 正在备份（立即备份或者自动备份）
    var busy: Bool { job != nil }

    func calendar() -> Calendar { library.backupCalendar }

    /// 设备份密码：只能设一次（以后改走 changePassword，Backups+Password）
    func setPassword(_ password: String) async throws -> BackupAPI.Backup {
        guard try !secrets.hasKey(for: Self.account) else { throw Rejection(status: 409, message: "已设置备份密码") }
        guard password.count >= BackupAPI.minPassword else { throw Rejection.badRequest("备份密码至少需要 \(BackupAPI.minPassword) 个字符") }
        guard password.count <= BackupAPI.maxPassword else { throw Rejection.badRequest("备份密码不能超过 \(BackupAPI.maxPassword) 个字符") }
        do {
            try secrets.setKey(password, for: Self.account)
        } catch {
            throw Rejection(status: 500, message: "未能将密码储存到钥匙串：\(error)")
        }
        return try await state()
    }

    /// 添加外接硬盘或本机文件夹：在选的文件夹里建 himind备份（选的就是一份备份、或者里面已经有一份，核对密码对了就接着用）
    func addFolder(path: String, name: String?) async throws -> BackupAPI.Backup {
        guard let password = try secrets.key(for: Self.account) else { throw Rejection.badRequest("请先设置备份密码") }
        guard path.hasPrefix("/") else { throw Rejection.badRequest("文件夹需填写完整路径") }
        let chosen = Library.realPath(URL(filePath: path, directoryHint: .isDirectory))
        var isFolder: ObjCBool = false
        guard FileManager.default.fileExists(atPath: chosen.path, isDirectory: &isFolder), isFolder.boolValue else {
            throw Rejection.badRequest("找不到此文件夹：\(path)")
        }
        let root = library.realRoot
        guard !Self.isInside(chosen, root) else { throw Rejection.badRequest("备份不能放在资料库内，请选择资料库以外的文件夹") }
        let location = Self.isRepository(chosen) ? chosen : chosen.appending(path: BackupAPI.folderName, directoryHint: .isDirectory)
        if let same = try await library.backupDestinations().first(where: { Library.realPath(URL(filePath: $0.location)).path == location.path }) {
            throw Rejection.badRequest("此文件夹已添加为备份位置「\(same.name)」")
        }
        if Self.isRepository(location) {
            let checked = try await restic.run(["cat", "config"], repository: location.path, password: password)
            guard checked.code != Restic.Code.wrongPassword else { throw Rejection.badRequest("此位置已有一份 himind 备份，但它的备份密码与当前设置的不同") }
            guard checked.code == 0 else { throw Rejection.badRequest("此位置已有一份备份，但无法打开：\(checked.said)") }
        } else {
            if let inside = try? FileManager.default.contentsOfDirectory(atPath: location.path), !inside.isEmpty {
                throw Rejection.badRequest("所选文件夹中已有一个「\(BackupAPI.folderName)」，但其中不是备份。请换一个文件夹，或先将它移走")
            }
            guard FileManager.default.isWritableFile(atPath: chosen.path) else { throw Rejection.badRequest("无法写入此文件夹。请换一个文件夹，或在访达中检查它的权限") }
            let made = try await restic.run(["init"], repository: location.path, password: password)
            guard made.code == 0 else { throw Rejection.badRequest("未能在此位置创建备份：\(made.said)") }
        }
        try await library.addBackupDestination(id: Self.newID(), kind: .folder, name: Self.named(name, or: Self.defaultName(chosen)), location: location.path)
        return try await state()
    }

    /// 测试连接：服务器、对象存储填得对不对、连不连得上、那里有没有备份（不建、不记）
    func test(_ fields: [String: JSONValue]) async throws -> BackupAPI.Tested {
        guard let password = try secrets.key(for: Self.account) else { return .init(ok: false, message: "请先设置备份密码") }
        let place: BackupRemote.Place, account: BackupRemote.Account
        do {
            (place, account) = try BackupRemote.read(fields)
        } catch {
            return .init(ok: false, message: error.message, field: error.field)
        }
        switch await reach(remoteTarget(place, account), place, password: password) {
        case .found: return .init(ok: true, message: "已连接：此位置已有一份 himind 备份，备份密码一致")
        case .empty: return .init(ok: true, message: "已连接：此位置尚无备份，添加后将创建备份")
        case .failed(let invalid): return .init(ok: false, message: invalid.message, field: invalid.field)
        }
    }

    /// 添加服务器或对象存储：先连一次，那里没有备份就建一份，有了核对密码；成了才把账号存进钥匙串、把目的地记下
    func addRemote(_ fields: [String: JSONValue], name: String?) async throws -> BackupAPI.Backup {
        guard let password = try secrets.key(for: Self.account) else { throw Rejection.badRequest("请先设置备份密码") }
        let place: BackupRemote.Place, account: BackupRemote.Account
        do {
            (place, account) = try BackupRemote.read(fields)
        } catch {
            throw Rejection.badRequest(error.message)
        }
        let location = BackupRemote.location(place)
        if let same = try await library.backupDestinations().first(where: { $0.location == location }) {
            throw Rejection.badRequest("此位置已添加为备份位置「\(same.name)」")
        }
        let target = remoteTarget(place, account)
        switch await reach(target, place, password: password) {
        case .found: break
        case .failed(let invalid): throw Rejection.badRequest(invalid.message)
        case .empty:
            let made = try await restic.run(["init"], target: target, password: password, quick: Self.patience * 2)
            if let retried = made.retried { throw Rejection.badRequest(BackupRemote.explain(retried, place).message) }
            if made.timedOut { throw Rejection.badRequest(BackupRemote.tooSlow(place, seconds: Int(Self.patience * 2)).message) }
            guard made.code == 0 else { throw Rejection.badRequest("未能在此位置创建备份：\(BackupRemote.explain(made.complaints.joined(separator: "\n"), place).message)") }
        }
        let id = Self.newID()
        let key = BackupRemote.account(for: id)
        if account != BackupRemote.Account() {
            do {
                try secrets.setKey(try BackupRemote.encode(account), for: key)
            } catch {
                throw Rejection(status: 500, message: "未能将账号储存到钥匙串：\(error)")
            }
        }
        do {
            try await library.addBackupDestination(id: id, kind: place.kind, name: Self.named(name, or: BackupRemote.defaultName(place)),
                                                   location: location, config: try BackupRemote.config(place))
        } catch {
            try? secrets.removeKey(for: key)
            throw error
        }
        return try await state()
    }

    enum Reached {
        case found, empty
        case failed(BackupRemote.Invalid)
    }

    /// 连一下看看（restic cat config：要备份密码，那里有备份就顺带核对了密码）；连不上、钥匙不对的一出现就停，最多等 patience 秒
    func reach(_ target: Restic.Target, _ place: BackupRemote.Place, password: String) async -> Reached {
        do {
            let finished = try await restic.run(["cat", "config"], target: target, password: password, quick: Self.patience)
            if let retried = finished.retried { return .failed(BackupRemote.explain(retried, place)) }
            if finished.timedOut { return .failed(BackupRemote.tooSlow(place, seconds: Int(Self.patience))) }
            switch finished.code {
            case 0: return .found
            case Restic.Code.noRepository: return .empty
            case Restic.Code.wrongPassword:
                return .failed(.init(field: "folder", message: "此位置已有一份备份，但它的备份密码与当前设置的不同，请换一个文件夹"))
            default:
                let said = finished.complaints.joined(separator: "\n")
                let invalid = BackupRemote.explain(said, place)
                if invalid.field == nil, let knocked = await BackupRemote.knock(said, place) { return .failed(knocked) }
                return .failed(invalid)
            }
        } catch {
            return .failed(.init(field: nil, message: "\(error)"))
        }
    }

    func remoteTarget(_ place: BackupRemote.Place, _ account: BackupRemote.Account) -> Restic.Target {
        BackupRemote.target(place, account, knownHosts: library.backupKnownHosts, askpass: askpass, sftpCommand: sftpCommand)
    }

    /// 记下的目的地交给 restic 的样子；服务器、对象存储的账号从钥匙串拿，拿不到回为什么
    func target(of destination: BackupRecords.Destination) async -> Result<(Restic.Target, BackupRemote.Place?), BackupRemote.Invalid> {
        guard destination.kind != .folder else { return .success((Restic.Target(repository: destination.location), nil)) }
        guard let place = BackupRemote.place(kind: destination.kind, config: destination.config) else {
            return .failure(.init(field: nil, message: "无法读取此备份位置的设置，请移除后重新添加"))
        }
        let account: BackupRemote.Account
        do {
            account = try secrets.key(for: BackupRemote.account(for: destination.id)).map { try BackupRemote.decode(BackupRemote.Account.self, $0) } ?? BackupRemote.Account()
        } catch {
            return .failure(.init(field: nil, message: "无法从钥匙串读取此备份位置的账号：\(error)"))
        }
        let needed: Bool
        switch place {
        case .server(let server): needed = server.login == .password && account.password == nil
        case .bucket: needed = account.keyId == nil || account.secret == nil
        }
        if needed { return .failure(.init(field: nil, message: "本机钥匙串中没有此备份位置的账号（可能已更换 Mac），请移除后重新添加")) }
        return .success((remoteTarget(place, account), place))
    }

    static func newID() -> String { String(UUID().uuidString.prefix(8)).lowercased() }

    /// 填的名字（去掉前后空格，最多 maxName 个字）；没填用 fallback
    static func named(_ given: String?, or fallback: String) -> String {
        let trimmed = given?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return String((trimmed.isEmpty ? fallback : trimmed).prefix(maxName))
    }

    /// 移除目的地：那里的备份文件不删
    func remove(id: String) async throws -> BackupAPI.Backup {
        guard job == nil else { throw Rejection(status: 409, message: running?.phase == .restore ? "正在从备份恢复，请在恢复完成后再移除" : "正在备份，请在备份完成后再移除") }
        guard try await library.removeBackupDestination(id: id) else { throw Rejection(status: 404, message: "此备份位置不存在") }
        try? secrets.removeKey(for: BackupRemote.account(for: id))  // 服务器、对象存储的账号跟着删；那里的备份不删
        try? secrets.removeKey(for: Self.oldAccount(id))  // 还记着的旧密码也删
        return try await state()
    }

    /// 立即备份：在后面一个个目的地传，马上回（running 里是进度）；已经在备份就照样回。only 写了只备份那几个（自动备份到时候的）
    func start(only: Set<String>? = nil) async throws -> BackupAPI.Backup {
        if job == nil {
            if RestoreRecord.restoring(library.root) { throw Rejection(status: 409, message: "正在从备份还原，请在还原完成后再备份") }
            guard let password = try secrets.key(for: Self.account) else { throw Rejection.badRequest("请先设置备份密码") }
            let targets = try await library.backupDestinations().filter { only?.contains($0.id) ?? true }
            guard !targets.isEmpty else { throw Rejection.badRequest("请先添加备份位置") }
            running = BackupAPI.Running(phase: .snapshot)
            backingUp = Set(targets.map(\.id))
            job = Task { await self.perform(targets, password: password) }
        }
        return try await state()
    }

    /// 恢复演练（第 30 张）：在后面演练这一个目的地，马上回（running 的 phase 是 drill）；和备份一次只做一样
    func startDrill(id: String) async throws -> BackupAPI.Backup {
        guard job == nil else {
            switch running?.phase {
            case .drill: throw Rejection(status: 409, message: "正在进行恢复演练，请在演练完成后再试")
            case .password: throw Rejection(status: 409, message: "正在更换备份密码，请在更换完成后再演练")
            case .restore: throw Rejection(status: 409, message: "正在从备份恢复，请在恢复完成后再演练")
            default: throw Rejection(status: 409, message: "正在备份，请在备份完成后再演练")
            }
        }
        if RestoreRecord.restoring(library.root) { throw Rejection(status: 409, message: "正在从备份还原，请在还原完成后再演练") }
        guard let password = try secrets.key(for: Self.account) else { throw Rejection.badRequest("请先设置备份密码") }
        guard let destination = try await library.backupDestinations().first(where: { $0.id == id }) else {
            throw Rejection(status: 404, message: "此备份位置不存在")
        }
        if destination.kind == .folder, !Self.reachable(destination.location) {
            throw Rejection.badRequest("找不到 \(destination.location)：外接硬盘未连接，请连接后再演练")
        }
        guard destination.lastOkAt != nil else { throw Rejection.badRequest("「\(destination.name)」尚未成功备份，请先点「立即备份」") }
        let own = try self.password(for: id) ?? password
        running = BackupAPI.Running(phase: .drill, destination: id)
        job = Task { await self.performDrill(destination, password: own) }
        return try await state()
    }

    /// 点了才做的：结果窗口里马上说了，没通过也不再发系统通知（记成通知过了）
    private func performDrill(_ destination: BackupRecords.Destination, password: String) async {
        defer {
            running = nil
            job = nil
        }
        await drill(destination, password: password)
        if !Task.isCancelled { try? await library.recordBackupDrillWarned(id: destination.id) }
    }

    /// 在后面做一件事（换备份密码，Backups+Password）：和备份一次只做一样；做完清掉「正在做」
    func launch(_ now: BackupAPI.Running, _ work: @escaping @Sendable () async -> Void) {
        running = now
        job = Task {
            await work()
            self.running = nil
            self.job = nil
        }
    }

    /// 正在做的换一步（换密码时轮到哪个目的地）
    func mark(_ now: BackupAPI.Running) { running = now }

    /// 正在做什么（没在做是 nil）
    var phase: BackupAPI.Running.Phase? { running?.phase }

    /// 后台要退出：正在传的叫 restic 停下
    func stop() {
        job?.cancel()
    }

    /// 等这次备份做完（检查用）
    func finish() async {
        await job?.value
    }

    private func perform(_ targets: [BackupRecords.Destination], password: String) async {
        defer {
            running = nil
            job = nil
        }
        await backUp(targets, password: password)
    }

    /// 一个个位置备份（立即备份、自动备份、从备份恢复完接着的那一回）
    func backUp(_ targets: [BackupRecords.Destination], password: String) async {
        backingUp = Set(targets.map(\.id))
        running = BackupAPI.Running(phase: .snapshot)
        defer { backingUp = [] }
        let library = library
        let snapshot: URL
        do {
            _ = try await library.id()  // 先定好编号，再拍快照：头一份备份里就有它，换 Mac 还原以后接着用
            snapshot = try await Task.detached { try library.snapshotDatabases() }.value
        } catch {
            for target in targets { try? await library.recordBackup(id: target.id, .init(result: .failed, message: "未能创建数据库快照：\(error)")) }
            return
        }
        defer { try? FileManager.default.removeItem(at: snapshot) }
        for target in targets where !Task.isCancelled {
            // 还是旧密码的（改密码时没连着）：先换成新的；没换成用它的旧密码接着备份
            if (try? secrets.hasKey(for: Self.oldAccount(target.id))) == true {
                running = BackupAPI.Running(phase: .password, destination: target.id)
                _ = await switchPassword(target)
            }
            let password = (try? self.password(for: target.id)) ?? password
            running = BackupAPI.Running(phase: .upload, destination: target.id)
            let (outcome, finished, look) = await upload(to: target, password: password)
            do {
                try await library.recordBackup(id: target.id, outcome)
            } catch {
                AgentLog.write("备份的结果没记下来（\(target.name)）：\(error)")
            }
            // 另一台 Mac 也在往这里写（备份整理第 02 张）：这一回不比差异、不删、不清旧版本
            let alone = outcome.result != .failed && !Task.isCancelled ? await settle(target, look) : false
            // 比出备份和本机哪里不一样、把只剩备份里有的留住（备份整理第 03 张）：没比成的这回不清旧版本，免得清掉还没留住的
            var compared: Compared?
            if alone, !Task.isCancelled, let finished { compared = await compare(target, password: password, finished) }
            let held = look?.other.map { "「\($0.name)」也在备份到这里，暂不从备份删除" }
            if !Task.isCancelled { await erase(target, password: password, outcome.result, compared: compared, held: held) }
            if compared != nil, !Task.isCancelled, BackupSchedule.pruneDue(addedAt: target.addedAt, prunedAt: target.prunedAt, now: library.now()) {
                running = BackupAPI.Running(phase: .prune, destination: target.id)
                await prune(target, password: password, series: (look?.series ?? []) + [mac.tag])
            }
            if outcome.result != .failed, !Task.isCancelled, BackupSchedule.drillDue(addedAt: target.addedAt, drilledAt: target.drill?.at, now: library.now()) {
                running = BackupAPI.Running(phase: .drill, destination: target.id)
                await drill(target, password: password)
            }
        }
    }

    /// 传完回结果；restic 真跑过的连它说的一起回（比差异要知道是哪一份、哪些文件没读出来），传之前看了一眼的连看到的一起回（Backups+Macs）
    private func upload(to destination: BackupRecords.Destination, password: String) async -> (BackupRecords.Outcome, Restic.Finished?, Look?) {
        if destination.kind == .folder, !Self.reachable(destination.location) {
            return (.init(result: .failed, message: "找不到 \(destination.location)：外接硬盘未连接，或文件夹已被移走", tried: false), nil, nil)
        }
        let target: Restic.Target
        switch await self.target(of: destination) {
        case .failure(let invalid): return (.init(result: .failed, message: invalid.message), nil, nil)
        case .success(let (found, place)):
            target = found
            if let place {
                switch await reach(target, place, password: password) {
                case .found: break
                case .empty: return (.init(result: .failed, message: "此位置找不到备份，可能已被删除或移走"), nil, nil)
                case .failed(let invalid): return (.init(result: .failed, message: invalid.message), nil, nil)
                }
            }
        }
        await claim(destination, target, password: password)
        let look = await look(destination, target, password: password)
        let id = destination.id
        let send: @Sendable (Restic.Line) -> Void = { line in Task { await self.progress(id, line) } }
        do {
            // 上一份是这台最近那一份（Look.parent）；没列成照电脑名、路径、标签找：别的资料库的、别的 Mac 的不拿来当上一份
            let arguments = ["backup", ".", "--host", Self.host, "--tag", Self.himindTag, "--tag", try await ownTag(), "--tag", mac.tag,
                             "--group-by", "host,paths,tags"] + (look?.parent.map { ["--parent", $0] } ?? [])
                + library.notBackedUp.flatMap { ["--exclude", Self.pattern($0)] }
            var finished = try await restic.run(arguments, target: target, password: password, in: library.root, progress: send)
            if finished.code == Restic.Code.locked {
                // 上次没退干净（电脑断电、后台被强行关掉）留下的锁：只放掉已经没人用的，再来一次
                _ = try await restic.run(["unlock"], target: target, password: password)
                finished = try await restic.run(arguments, target: target, password: password, in: library.root, progress: send)
            }
            return (Self.outcome(finished, root: library.realRoot), finished, look)
        } catch {
            return (.init(result: .failed, message: "\(error)"), nil, look)
        }
    }

    private func progress(_ id: String, _ line: Restic.Line) {
        guard running?.destination == id else { return }
        running = BackupAPI.Running(phase: .upload, destination: id, fraction: min(max(line.percentDone ?? 0, 0), 1), secondsLeft: line.secondsRemaining)
    }

    /// restic 跑完的样子换成给人看的结果
    static func outcome(_ finished: Restic.Finished, root: URL) -> BackupRecords.Outcome {
        let added = finished.summary.flatMap { $0.dataAddedPacked ?? $0.dataAdded }
        let files = finished.summary.map { ($0.filesNew ?? 0) + ($0.filesChanged ?? 0) }
        switch finished.code {
        case 0:
            return .init(result: .ok, added: added, files: files)
        case Restic.Code.partial:
            let base = root.path.hasSuffix("/") ? String(root.path.dropLast()) : root.path
            let first = finished.unreadable.first.map { $0.hasPrefix(base + "/") ? String($0.dropFirst(base.count)) : $0 } ?? ""
            let count = max(finished.unreadable.count, 1)
            return .init(result: .partial, message: "\(count) 个文件无法读取，未能备份\(first.isEmpty ? "" : "（例如 \(first)）")", added: added, files: files)
        case Restic.Code.noRepository: return .init(result: .failed, message: "此位置找不到备份，可能已被删除或移走")
        case Restic.Code.locked: return .init(result: .failed, message: "此备份正被其他程序使用，请稍后再试")
        case Restic.Code.wrongPassword: return .init(result: .failed, message: "备份密码与此位置的备份不匹配")
        case Restic.Code.cancelled: return .init(result: .failed, message: "备份中断")
        default: return .init(result: .failed, message: "备份失败：\(finished.said.isEmpty ? "restic 退出码 \(finished.code)" : finished.said)")
        }
    }

    /// 文件夹那份备份还在（外接硬盘连着）
    static func reachable(_ location: String) -> Bool {
        FileManager.default.fileExists(atPath: URL(filePath: location).appending(path: "config").path)
    }

    /// 这个文件夹本身就是一份 restic 备份
    static func isRepository(_ folder: URL) -> Bool {
        var isFolder: ObjCBool = false
        return FileManager.default.fileExists(atPath: folder.appending(path: "config").path)
            && FileManager.default.fileExists(atPath: folder.appending(path: "keys").path, isDirectory: &isFolder) && isFolder.boolValue
    }

    static func isInside(_ folder: URL, _ root: URL) -> Bool {
        folder.path == root.path || folder.path.hasPrefix(root.path.hasSuffix("/") ? root.path : root.path + "/")
    }

    /// 外接硬盘叫它自己的名字，本机文件夹叫文件夹的名字（选的就是 himind备份 时叫它外面那一层）
    static func defaultName(_ chosen: URL) -> String {
        let parts = chosen.pathComponents
        if parts.count >= 3, parts[1] == "Volumes" { return parts[2] }
        let named = chosen.lastPathComponent == BackupAPI.folderName ? chosen.deletingLastPathComponent() : chosen
        return named.lastPathComponent.isEmpty || named.path == "/" ? "备份" : named.lastPathComponent
    }

    /// restic 的排除写法：完整路径，里面的 * ? [ ] \ 照字面算
    static func pattern(_ url: URL) -> String {
        var path = url.path
        if path.hasSuffix("/") { path.removeLast() }
        return path.reduce(into: "") { result, character in
            if "*?[]\\".contains(character) { result.append("\\") }
            result.append(character)
        }
    }
}
