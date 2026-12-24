import Foundation

// 给一个 GitHub 项目换封面（GitHub这条线第 09 张）：能换的有哪几张跟着「存下了什么」（SavedArticle.Project）交给窗口，这里只管换。
// 换过的每一张都留着，能来回换。网页经外框转过来，后台只收不带 Origin 的。
// 网页那边照同一份写（web/src/bridge/lib/coversProtocol.ts），样例在 app/Tests/Samples/WindowMessages.json。
public enum ProjectCoverAPI {
    /// POST 换成哪一张：正文 Use，回 Choices。没有这一条、没有这一张的 404；原来的那张已经下载不到的 502，什么都不动
    public static let use = "/v1/github/covers/use"
    /// POST 用自己的一张图：正文 Add（path 是外框选文件回的），回 Choices。不是图片、太大的 400
    public static let add = "/v1/github/covers/add"
    public static let paths: Set<String> = [use, add]

    /// 能换的一张
    public struct Choice: Codable, Sendable, Equatable {
        public enum Kind: String, Codable, Sendable {
            /// 项目原来的：作者传的，说明书里的第一张图，都没有就是星图
            case original
            /// 从 HiGitHub 搬来的
            case moved
            /// 用户自己选的
            case own
        }

        /// 换的时候写它
        public var name: String
        public var kind: Kind
        /// 什么时候放进来的；原来的、搬来的不写
        public var at: Date?
        /// 现在用着这张
        public var current: Bool
        /// 小图的地址。原来的正用着时不写（窗口有列表那一张），没有图、画星图的也不写
        public var src: String?

        public init(name: String, kind: Kind, at: Date? = nil, current: Bool = false, src: String? = nil) {
            self.name = name
            self.kind = kind
            self.at = at
            self.current = current
            self.src = src
        }
    }

    public struct Choices: Codable, Sendable, Equatable {
        /// 原来的排第一，搬来的第二，别的照放进来的先后
        public var covers: [Choice]

        public init(covers: [Choice]) { self.covers = covers }
    }

    public struct Use: Codable, Sendable, Equatable {
        public var id: Int64
        public var name: String

        public init(id: Int64, name: String) {
            self.id = id
            self.name = name
        }
    }

    public struct Add: Codable, Sendable, Equatable {
        public var id: Int64
        public var path: String

        public init(id: Int64, path: String) {
            self.id = id
            self.path = path
        }
    }
}
