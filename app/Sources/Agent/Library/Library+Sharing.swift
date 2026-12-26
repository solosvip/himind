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

    /// 两份名单各记各的，密钥不通用：能用本地模型的程序，看不到收藏
    enum SharingList: String, Sendable {
        /// 用本地模型的程序
        case models = "model_sharing"
        /// 看收藏和知识库的 AI（知识库第 07 张）
        case readers = "library_readers"
    }

    func storedSharing(_ list: SharingList = .models) throws -> StoredSharing {
        guard let text = try database.setting(list.rawValue) else { return StoredSharing() }
        return (try? JSONDecoder().decode(StoredSharing.self, from: Data(text.utf8))) ?? StoredSharing()
    }

    func setStoredSharing(_ stored: StoredSharing, _ list: SharingList = .models) throws {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        try database.setSetting(list.rawValue, String(decoding: try encoder.encode(stored), as: UTF8.self))
    }
}
