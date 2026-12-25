import Foundation

// 给一个 GitHub 项目换封面（GitHub这条线第 09 张）：能换的有哪几张跟着「存下了什么」（SavedArticle.Project）交给窗口，这里只管换。
// 换过的每一张都留着，能来回换。也能照这个项目重新画一张（重做封面）：点一次画一张、花一张的钱，画好自己换上。网页经外框转过来，后台只收不带 Origin 的。
// 网页那边照同一份写（web/src/bridge/lib/coversProtocol.ts），样例在 app/Tests/Samples/WindowMessages.json。
public enum ProjectCoverAPI {
    /// POST 换成哪一张：正文 Use，回 Choices。没有这一条、没有这一张的 404；原来的那张已经下载不到的 502，什么都不动
    public static let use = "/v1/github/covers/use"
    /// POST 用自己的一张图：正文 Add（path 是外框选文件回的），回 Choices。不是图片、太大的 400
    public static let add = "/v1/github/covers/add"
    /// POST 照这个项目重新画一张：正文 Draw，回 Redraw。没给「重做封面」选模型的 428；已经排着、正在画的不再下单，回现在画到哪了
    public static let draw = "/v1/github/covers/draw"
    /// POST 几个项目一起重新画：正文 Batch，回 Quote。order 是 false 只看一眼要花多少，什么都不动；没选模型的 428
    public static let batch = "/v1/github/covers/batch"
    /// POST 排着还没发出去的都不画了，正文 {}，回 Redraws；正在画的不停（钱已经花了）
    public static let cancel = "/v1/github/covers/cancel"
    /// POST 没画成的那句收起来：正文 Draw，回 Redraw
    public static let dismiss = "/v1/github/covers/dismiss"
    /// GET 哪几个在画、哪几个没画成，回 Redraws
    public static let redraws = "/v1/github/covers/redraws"
    /// GET 画图时说的话，回 Prompt；POST 改，正文 {text}，不写 text 是恢复默认，少了要留的那两处 400
    public static let prompt = "/v1/github/covers/prompt"
    public static let paths: Set<String> = [use, add, draw, batch, cancel, dismiss, redraws, prompt]
    /// 画图时说的话最多几个字
    public static let maxPrompt = 4000

    /// 能换的一张
    public struct Choice: Codable, Sendable, Equatable {
        public enum Kind: String, Codable, Sendable {
            /// 项目原来的：作者传的，说明书里的第一张图，都没有就是星图
            case original
            /// 从 HiGitHub 搬来的
            case moved
            /// 用户自己选的
            case own
            /// 重做的
            case drawn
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
        /// 原来的排第一，搬来的第二，自己选的、重做的照放进来的先后
        public var covers: [Choice]

        public init(covers: [Choice]) { self.covers = covers }
    }

    /// 一个项目的封面重做到哪了
    public struct Redraw: Codable, Sendable, Equatable {
        public enum Phase: String, Codable, Sendable {
            /// 没给「重做封面」选模型
            case unset
            case idle
            /// 排在别的后面，还没发出去
            case waiting
            case drawing
            /// 没画成，problem 写着为什么
            case failed
        }

        public var phase: Phase
        /// 什么时候发出去的；drawing 才有
        public var since: Date?
        public var problem: String?
        /// 再画一张大约多少钱（元）；用户没填的不写
        public var price: Double?
        /// 没等到、但接口那边可能已经画好了：再点是接着取这一张，不重新下单、不再花钱。没有不写
        public var kept: Bool?

        public init(phase: Phase, since: Date? = nil, problem: String? = nil, price: Double? = nil, kept: Bool? = nil) {
            self.phase = phase
            self.since = since
            self.problem = problem
            self.price = price
            self.kept = kept
        }
    }

    public struct Redraws: Codable, Sendable, Equatable {
        public struct Entry: Codable, Sendable, Equatable {
            public var id: Int64
            /// 项目叫什么（作者/名字）
            public var name: String
            public var problem: String?
            /// 还排着、没发出去（取消不花钱）；没有不写
            public var waiting: Bool?

            public init(id: Int64, name: String, problem: String? = nil, waiting: Bool? = nil) {
                self.id = id
                self.name = name
                self.problem = problem
                self.waiting = waiting
            }
        }

        /// 正在画的、排着的
        public var drawing: [Entry]
        public var failed: [Entry]

        public init(drawing: [Entry], failed: [Entry]) {
            self.drawing = drawing
            self.failed = failed
        }
    }

    public struct Prompt: Codable, Sendable, Equatable {
        public var text: String
        /// 没改过，是自带的那一份
        public var standard: Bool

        public init(text: String, standard: Bool) {
            self.text = text
            self.standard = standard
        }
    }

    public struct Draw: Codable, Sendable, Equatable {
        public var id: Int64

        public init(id: Int64) { self.id = id }
    }

    public struct Batch: Codable, Sendable, Equatable {
        public var ids: [Int64]
        /// 真的排上；false 只看一眼
        public var order: Bool

        public init(ids: [Int64], order: Bool) {
            self.ids = ids
            self.order = order
        }
    }

    /// 几个项目一起重新画，要画几张、花多少
    public struct Quote: Codable, Sendable, Equatable {
        /// 要新下单的几张
        public var count: Int
        /// 下过单、没等到的几张：接着取，不再花钱
        public var kept: Int
        /// 已经排着、正在画的几张：不重复画
        public var going: Int
        /// 一张大约多少钱（元）；没填的不写
        public var price: Double?
        /// 最多同时画几张
        public var parallel: Int

        public init(count: Int, kept: Int, going: Int, price: Double? = nil, parallel: Int) {
            self.count = count
            self.kept = kept
            self.going = going
            self.price = price
            self.parallel = parallel
        }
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
