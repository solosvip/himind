import Foundation

// 把已有的 GitHub 项目重新整理一遍（GitHub这条线第 16 张）：换了模型、改了标签表以后用。先整理 20 个样本，写好的只给用户看，说「替换」才换上、接着整理剩下的；
// 看完说「放弃」，一个项目都不变。能暂停、接着来，后台重开从停下的地方接上。用的是「GitHub 项目介绍」选的模型。
// 网页经外框转过来，后台只收不带 Origin 的。网页那边照同一份写（web/src/bridge/lib/projectReworkProtocol.ts），样例在 app/Tests/Samples/WindowMessages.json。
public enum ProjectReworkAPI {
    /// GET 能整理几个、整理到哪了，回 State；POST 开始、继续、暂停、结束、重试一个：正文 Act，回 State。没选模型就要开始的回 428
    public static let rework = "/v1/github/rework"
    /// GET 整理好、还没换上的样本，新旧两份，回 Samples
    public static let samples = "/v1/github/rework/samples"
    public static let paths: Set<String> = [rework, samples]

    /// 先整理几个给用户看
    public static let firstSamples = 20

    public enum Mode: String, Codable, Sendable, CaseIterable {
        /// 介绍重写一遍，标签重挑
        case all
        /// 介绍不动，只照现在的标签表重挑用途标签
        case tags
    }

    public struct Act: Codable, Sendable, Equatable {
        /// start 开始（带 mode）；proceed 暂停着的接着来，看完样本的换上、整理剩下的；pause 暂停；
        /// finish 收起来：样本还没换上的就是不要了，已经换上的不动；retry 没整理成的再来：写了 id 的只来那一个
        public enum Action: String, Codable, Sendable { case start, proceed, pause, finish, retry }

        public var action: Action
        public var mode: Mode?
        public var id: Int64?

        public init(_ action: Action, mode: Mode? = nil, id: Int64? = nil) {
            self.action = action
            self.mode = mode
            self.id = id
        }
    }

    public struct State: Codable, Sendable, Equatable {
        /// 两种各能整理几个；手上有一趟没整理完时用不上，是空的
        public var plans: [Plan]
        /// 手上这一趟；没有不写
        public var run: Run?

        public init(plans: [Plan], run: Run? = nil) {
            self.plans = plans
            self.run = run
        }
    }

    public struct Plan: Codable, Sendable, Equatable {
        public var mode: Mode
        public var count: Int

        public init(mode: Mode, count: Int) {
            self.mode = mode
            self.count = count
        }
    }

    public struct Run: Codable, Sendable, Equatable {
        /// sampling 在整理样本，sampled 样本好了等用户看，running 在整理剩下的，paused 停着，done 整理完了
        public enum Phase: String, Codable, Sendable { case sampling, sampled, running, paused, done }

        public var mode: Mode
        public var phase: Phase
        /// 一共几个；这一段（样本，或者全部）要整理几个、完了几个（没整理成的也算完了）
        public var total: Int
        public var target: Int
        public var done: Int
        /// 停着是因为出了毛病：为什么；用户自己暂停的不写
        public var problem: String?
        /// 自己会好的（模型忙、连不上）：在等什么、等到几点；没在等不写
        public var held: String?
        public var until: Date?
        /// 没整理成的，还是原来的样子
        public var failed: [Failed]

        public init(mode: Mode, phase: Phase, total: Int, target: Int, done: Int, problem: String? = nil, held: String? = nil, until: Date? = nil,
                    failed: [Failed] = []) {
            self.mode = mode
            self.phase = phase
            self.total = total
            self.target = target
            self.done = done
            self.problem = problem
            self.held = held
            self.until = until
            self.failed = failed
        }
    }

    public struct Failed: Codable, Sendable, Equatable {
        public var id: Int64
        public var name: String
        public var problem: String

        public init(id: Int64, name: String, problem: String) {
            self.id = id
            self.name = name
            self.problem = problem
        }
    }

    public struct Samples: Codable, Sendable, Equatable {
        public var samples: [Sample]

        public init(samples: [Sample]) { self.samples = samples }
    }

    /// fresh 是换上以后的样子：用户自己改过的几样已经照现在的放好
    public struct Sample: Codable, Sendable, Equatable {
        public var id: Int64
        public var name: String
        public var intro: ProjectIntro
        public var fresh: ProjectIntro

        public init(id: Int64, name: String, intro: ProjectIntro, fresh: ProjectIntro) {
            self.id = id
            self.name = name
            self.intro = intro
            self.fresh = fresh
        }
    }
}
