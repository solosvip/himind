import Foundation

// 共享给本机其他程序（docs/adr/0018，本地模型共享第 02 张）在设置里的那一块：开没开、地址、哪些程序有钥匙、最近用过没有。
// 设置「模型」那一页经外框转过来（本地接口 17861，不带 Origin；设置页那一块在第 03 张）。
// 别的程序用的是另一个端口上照 OpenAI 写法的服务（后台的 SharingServer），不经这里。
public enum ModelSharingAPI {
    /// GET 现在什么样，回 State
    public static let state = "/v1/local/sharing"
    /// POST 改：正文 Change（打开关掉、添一个程序、删一个程序，一回只做一样），回 State；添程序的回话里 added 带上新钥匙
    public static let change = "/v1/local/sharing/change"
    /// POST 再要一回某个程序的钥匙（设置里「复制钥匙」）：正文 {"id": 程序的编号}，回 Key
    public static let key = "/v1/local/sharing/key"
    public static let paths: Set<String> = [state, change, key]

    /// 一个拿了钥匙的程序
    public struct Program: Codable, Sendable, Equatable {
        public var id: String
        /// 用户起的名字（「记忆系统」）
        public var name: String
        /// 什么时候添的、最近一回什么时候用的（「2026-12-04 21:05」，照这台电脑的时区；没用过是 nil）
        public var added: String
        public var lastUsed: String?
        /// 今天用了几回、算了几段字、转了几秒声音
        public var today: Usage

        public init(id: String, name: String, added: String, lastUsed: String?, today: Usage) {
            self.id = id
            self.name = name
            self.added = added
            self.lastUsed = lastUsed
            self.today = today
        }
    }

    public struct Usage: Codable, Sendable, Equatable {
        public var requests: Int
        public var texts: Int
        public var seconds: Int

        public init(requests: Int = 0, texts: Int = 0, seconds: Int = 0) {
            self.requests = requests
            self.texts = texts
            self.seconds = seconds
        }
    }

    /// 一个模型是干什么的：算向量（/v1/embeddings）、语音转文字（/v1/audio/transcriptions）
    public enum Kind: String, Codable, Sendable {
        case embedding, transcription
    }

    /// 一个别的程序用得上的模型：name 是请求里 model 写的名字，kind 让设置页写清它是干什么的
    public struct Model: Codable, Sendable, Equatable {
        public var name: String
        public var kind: Kind

        public init(name: String, kind: Kind) {
            self.name = name
            self.kind = kind
        }
    }

    public struct State: Codable, Sendable, Equatable {
        public var on: Bool
        /// 别的程序填的地址（http://127.0.0.1:17862/v1）
        public var address: String
        public var programs: [Program]
        /// 现在别的程序用得上的本地模型（下好了、开着的；照 OpenAI 写法的模型名）
        public var models: [Model]
        /// 那个服务没开起来（端口被别的程序占着）时说为什么；开着是 nil
        public var error: String?
        /// 刚添的那个程序和它的钥匙（只在添程序的回话里有）
        public var added: Key?

        public init(on: Bool, address: String, programs: [Program], models: [Model], error: String? = nil, added: Key? = nil) {
            self.on = on
            self.address = address
            self.programs = programs
            self.models = models
            self.error = error
            self.added = added
        }
    }

    /// 一回只写一样：on 打开关掉；add 添一个程序（写名字）；remove 删一个程序（写编号）
    public struct Change: Codable, Sendable, Equatable {
        public var on: Bool?
        public var add: String?
        public var remove: String?

        public init(on: Bool? = nil, add: String? = nil, remove: String? = nil) {
            self.on = on
            self.add = add
            self.remove = remove
        }
    }

    public struct KeyRequest: Codable, Sendable, Equatable {
        public var id: String
        public init(id: String) { self.id = id }
    }

    public struct Key: Codable, Sendable, Equatable {
        public var id: String
        public var key: String
        public init(id: String, key: String) {
            self.id = id
            self.key = key
        }
    }
}
