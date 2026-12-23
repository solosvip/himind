import Foundation

// 共享给本机其他程序（docs/adr/0018）在资料库这边记的：开没开、有哪些程序、各自什么时候添的、最近一回用、今天用了多少，
// 记在核心库的设置里（跟着资料库走）。钥匙本身不在这里，在 himind 自己的钥匙串组（Sharing/ModelSharing）。
extension Library {
    struct StoredSharing: Codable, Sendable, Equatable {
        var on = false
        var programs: [StoredProgram] = []
    }

    struct StoredProgram: Codable, Sendable, Equatable {
        var id: String
        var name: String
        var added: Date
        var lastUsed: Date?
        /// 下面几个数是哪一天的（「2026-12-04」，照这台电脑的时区）；换了一天从 0 数
        var day: String?
        var requests = 0
        var texts = 0
        var seconds = 0
    }

    func storedSharing() throws -> StoredSharing {
        guard let text = try database.setting(Self.sharingKey) else { return StoredSharing() }
        return (try? JSONDecoder().decode(StoredSharing.self, from: Data(text.utf8))) ?? StoredSharing()
    }

    func setStoredSharing(_ stored: StoredSharing) throws {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        try database.setSetting(Self.sharingKey, String(decoding: try encoder.encode(stored), as: UTF8.self))
    }

    private static let sharingKey = "model_sharing"
}
