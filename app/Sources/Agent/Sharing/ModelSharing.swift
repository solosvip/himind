import Foundation
import Shared

// 共享给本机其他程序（docs/adr/0018，本地模型共享第 02 张）的开关和程序钥匙：
// - 默认关；关着时那个服务照样听着，一律回「没打开共享」。
// - 每个程序一把钥匙，用户起名；钥匙是「hm-」加一串 256 位的随机字（RandomText），存在 himind 自己的钥匙串组（KeychainSecrets.programs，账户名是程序的编号），
//   设置里随时能再复制；删掉程序连钥匙一起删，那个程序马上用不了。认钥匙比对记在内存里的那份，不每回去读钥匙串。
// - 每回用了记一笔：最近一回什么时候、今天几回、算了几段字、转了几秒声音（记在核心库的设置里，Library+Sharing）。
actor ModelSharing {
    struct Failure: Error, CustomStringConvertible {
        let description: String
    }

    /// 钥匙开头写什么：一眼看得出是 himind 的
    static let keyPrefix = "hm-"

    private let library: Library
    private let secrets: any AISecrets
    private let list: Library.SharingList
    /// 钥匙 → 程序的编号（开后台时从钥匙串读一回，添、删时跟着改）
    private var keys: [String: String] = [:]
    private var loaded = false

    init(library: Library, secrets: any AISecrets, list: Library.SharingList = .models) {
        self.library = library
        self.list = list
        self.secrets = secrets
    }

    /// 日志里写的是哪一份
    private var title: String { list == .models ? "共享给本机其他程序" : "给其他 AI 看收藏" }

    var on: Bool {
        get async throws { try await stored().on }
    }

    /// 设置页那一块：address 是别的程序填的地址，models 是现在用得上的模型，error 是服务没开起来的原因
    func state(address: String, models: [ModelSharingAPI.Model], error: String?) async throws -> ModelSharingAPI.State {
        let stored = try await stored()
        let today = LocalTime.day(library.now(), library.timeZone)
        let programs = stored.programs.map { one in
            ModelSharingAPI.Program(id: one.id, name: one.name, added: minute(one.added), lastUsed: one.lastUsed.map(minute),
                                    today: one.day == today ? .init(requests: one.requests, texts: one.texts, seconds: one.seconds) : .init())
        }
        return ModelSharingAPI.State(on: stored.on, address: address, programs: programs, models: models, error: error)
    }

    func turn(_ on: Bool) async throws {
        var stored = try await stored()
        stored.on = on
        try await library.setStoredSharing(stored, list)
        AgentLog.write("\(title)：\(on ? "打开" : "关掉")了")
    }

    /// 添一个程序：起名（去掉前后空白，不能空、不超过 40 个字），生成钥匙存进钥匙串，回编号和钥匙
    func add(name: String) async throws -> ModelSharingAPI.Key {
        let name = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty, name.count <= 40 else { throw Failure(description: "程序的名字要写 1～40 个字") }
        try await load()
        let id = UUID().uuidString.lowercased()
        let key = Self.keyPrefix + RandomText.make()
        try secrets.setKey(key, for: id)
        var stored = try await stored()
        stored.programs.append(.init(id: id, name: name, added: library.now()))
        try await library.setStoredSharing(stored, list)
        keys[key] = id
        AgentLog.write("\(title)：添了「\(name)」")
        return .init(id: id, key: key)
    }

    /// 某个程序的钥匙（设置里再复制一回）；没有这个程序是 nil
    func key(of id: String) async throws -> String? {
        guard try await stored().programs.contains(where: { $0.id == id }) else { return nil }
        return try secrets.key(for: id)
    }

    /// 只用一把钥匙的那份名单（给其他 AI 看收藏）：有就回原来那把，没有才做一把。资料库搬到新电脑上，钥匙串里没有原来的，也重做
    func onlyKey(name: String) async throws -> String {
        for one in try await stored().programs {
            if let key = try secrets.key(for: one.id) { return key }
            try await remove(one.id)
        }
        return try await add(name: name).key
    }

    /// 删掉一个程序和它的钥匙：马上用不了
    func remove(_ id: String) async throws {
        try await load()
        var stored = try await stored()
        guard let index = stored.programs.firstIndex(where: { $0.id == id }) else { return }
        let name = stored.programs.remove(at: index).name
        try await library.setStoredSharing(stored, list)
        try secrets.removeKey(for: id)
        keys = keys.filter { $0.value != id }
        AgentLog.write("\(title)：删了「\(name)」")
    }

    /// 带来的钥匙是哪个程序的；对不上是 nil
    func program(forKey key: String) async throws -> String? {
        try await load()
        return keys.first { Self.same($0.key, key) }?.value
    }

    /// 用了一回：texts 段字、seconds 秒声音
    func used(_ id: String, texts: Int = 0, seconds: Int = 0) async throws {
        var stored = try await stored()
        guard let index = stored.programs.firstIndex(where: { $0.id == id }) else { return }
        let now = library.now()
        let today = LocalTime.day(now, library.timeZone)
        var one = stored.programs[index]
        if one.day != today { (one.day, one.requests, one.texts, one.seconds) = (today, 0, 0, 0) }
        one.lastUsed = now
        one.requests += 1
        one.texts += texts
        one.seconds += seconds
        stored.programs[index] = one
        try await library.setStoredSharing(stored, list)
    }

    private func stored() async throws -> Library.StoredSharing {
        try await library.storedSharing(list)
    }

    /// 头一回要认钥匙时从钥匙串读进来（钥匙串里没有的那个程序认不了，设置里删了重添）
    private func load() async throws {
        guard !loaded else { return }
        for program in try await stored().programs {
            if let key = try secrets.key(for: program.id) { keys[key] = program.id }
        }
        loaded = true
    }

    private func minute(_ date: Date) -> String {
        LocalTime.minute(date, library.timeZone)
    }

    /// 比钥匙：不因为前面几个字对上就早回（不让别的程序靠量时间一个字一个字猜）
    private static func same(_ a: String, _ b: String) -> Bool {
        let left = Array(a.utf8), right = Array(b.utf8)
        guard left.count == right.count else { return false }
        return zip(left, right).reduce(UInt8(0)) { $0 | ($1.0 ^ $1.1) } == 0
    }
}
