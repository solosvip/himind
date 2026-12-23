import Foundation

/// 电脑上的文件（拖进窗口、「添加文件」选的，第 01 张）：外框先拷到资料库的暂存处，再叫后台收。
public enum LocalFilesAPI {
    /// GET，回 Kinds：现在能收哪几种、暂存处在哪。外框照它决定拷不拷，网页照它写蒙层上的话
    public static let kinds = "/v1/local-files/kinds"
    /// POST Add，回 Added：把暂存处的一个文件收进资料库。只有外框用，不给网页
    public static let add = "/v1/local-files/add"
    /// GET ?id=，回 Original：这一条收进来的那份原件在哪（「用默认程序打开」）。只有外框用，不给网页
    public static let original = "/v1/local-files/original"
    /// 外框等后台收一个文件最多等几秒
    public static let patience: TimeInterval = 600
    public static let paths: Set<String> = [kinds, add, original]
    /// 网页经外框能要的
    public static let forwarded: Set<String> = [kinds]

    public struct Kinds: Codable, Sendable, Equatable {
        /// 暂存处的完整路径
        public var staging: String
        public var kinds: [Kind]
        /// 收不了、但有话要单独说的后缀（小写，不带点）→ 那句话（老的 .doc）
        public var hints: [String: String]

        public init(staging: String, kinds: [Kind], hints: [String: String] = [:]) {
            self.staging = staging
            self.kinds = kinds
            self.hints = hints
        }
    }

    public struct Kind: Codable, Sendable, Equatable {
        /// 归哪一栏（来源编号）
        public var source: String
        /// 那一栏叫什么（「视频」「图片」「文件」）
        public var label: String
        /// 这一种文件写给用户看的叫法（「视频」「PDF」）
        public var name: String
        /// 后缀，小写，不带点
        public var extensions: [String]

        public init(source: String, label: String, name: String, extensions: [String]) {
            self.source = source
            self.label = label
            self.name = name
            self.extensions = extensions
        }
    }

    public struct Add: Codable, Sendable, Equatable {
        /// 暂存处里的哪一份：「<一个文件一个的文件夹>/<文件名>」
        public var staged: String
        /// 原件多大（字节）：和暂存的对不上就是没拷全，不收
        public var bytes: Int64

        public init(staged: String, bytes: Int64) {
            self.staged = staged
            self.bytes = bytes
        }
    }

    public struct Original: Codable, Sendable, Equatable {
        /// 原件的完整路径
        public var path: String

        public init(path: String) {
            self.path = path
        }
    }

    public struct Added: Codable, Sendable, Equatable {
        public var id: Int64
        public var source: String
        /// 早就收过这一份（内容一样），回的是原来那一条
        public var existed: Bool

        public init(id: Int64, source: String, existed: Bool) {
            self.id = id
            self.source = source
            self.existed = existed
        }
    }
}
