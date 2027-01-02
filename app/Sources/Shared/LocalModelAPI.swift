import Foundation

// 本地模型（搜索第 04 张，规格 .scratch/搜索/spec.md 用户故事 1～3、7）：只在这台电脑上跑的模型下到哪一步、开没开，设置「模型」那一页用。
// 三个模型，各一行：语义搜索（semantic）打开时把运行环境（uv、Python、PyTorch 和库）和向量模型下进资料库的「运行环境」「模型」，
// 下好以后要用时起向量服务、闲 10 分钟自己退出；本地语音识别（asr，视频转文字第 03 张）一样，下的是 MLX 和库、Qwen3-ASR 1.7B，
// 转文字时起语音识别服务；识别图片文字（pictures，图片文字第 01 张）下的是百度开源的 PP-OCRv6 小号。uv 和 Python 几个模型共用一份。
// 本地处理队列（搜索第 06 张，设置「本地处理」那一页）：语义搜索要算、又不急的什么时候算，算到哪了；一条收藏「现在处理」插到最前。
// 网页经外框转过来（docs/adr/0007），后台只收不带 Origin 的。网页那边照同一份写（web/src/bridge/lib/localProtocol.ts），样例在 app/Tests/Samples/WindowMessages.json。
public enum LocalModelAPI {
    /// GET 各本地模型现在怎样，回 State
    public static let state = "/v1/local"
    /// POST 对一个模型做一件事：正文 {"key": "semantic", "action": Action}，回 State
    public static let model = "/v1/local/model"
    /// POST 改本地处理队列：正文 QueueChange（不写的不改），回 State
    public static let queue = "/v1/local/queue"
    /// POST 这几条现在就处理（插到最前）：正文 {"ids": [1, 2]}，回 Processed；没打开语义搜索回 409
    public static let process = "/v1/local/process"
    public static let paths: Set<String> = [state, model, queue, process]

    public enum Key: String, Codable, Sendable, CaseIterable {
        case semantic, asr
        /// 识别图片文字（图片文字第 01 张）
        case pictures
    }

    /// download 开始下（没下、没下成时）；pause、resume 暂停、接着下；on、off 下好以后开关（off 顺带让向量服务退出）；
    /// delete 删掉下好的和下到一半的（没在下时），腾出地方
    public enum Action: String, Codable, Sendable, CaseIterable {
        case download, pause, resume, on, off, delete
    }

    public struct Model: Codable, Sendable, Equatable {
        /// none 没下；downloading 正在下（或正在装、正在试）；paused 停在半路；failed 没下成、停着（error 说为什么）；ready 下好了（on 是开没开）
        public enum State: String, Codable, Sendable {
            case none, downloading, paused, failed, ready
        }

        public var key: Key
        public var state: State
        /// 下了百分之几（0～100，几样合起来按大小算；下好了是 100）
        public var progress: Int
        /// 正在下第几样（从 0 数）：0 运行环境（Python），1 模型要用的库（语义搜索是 PyTorch 和库），2 模型（下完试一回也算这一样）
        public var part: Int
        public var on: Bool
        /// 没下成的原因（state 是 failed 时有）
        public var error: String?
        /// 它的服务（向量服务、语音识别服务）这会儿起着没有（起着时模型在内存里，闲 10 分钟自己退出）
        public var running: Bool
        /// 下到这台电脑上的占多少字节（删掉能腾出这么多）
        public var bytes: Int64
        /// 干活时约占多少内存（字节，实验量的最高值；内存统筹照它算，设置页「约占多少内存」照它写）
        public var memory: Int64
        /// 正在照新的版本单补装库（himind 升级改了版本单，已经下好的模型头一回用到时；本地模型统一管理第 02 张）：state 是 downloading，
        /// 进度照装库那一步走，设置页写「正在更新库」；补装没成是 failed，点「重试」（resume）接着装
        public var updating: Bool
        /// 正在做的这一步自己下了多少（待定第 25 张）：下 uv、装 Python、装库、下模型时有，暂停、没下成、正在试的时候没有。
        /// 设置页那一行照它写「12 MB / 约 100 MB · 60 KB/秒 · 剩余约 25 分钟」，整条进度条照旧按 progress 走
        public var current: Current?

        public struct Current: Codable, Sendable, Equatable {
            /// 这一步下了多少字节（不超过 total）
            public var done: Int64
            /// 这一步约多大（实测的大概数）
            public var total: Int64
            /// 每秒多少字节（最近 30 秒里算的）；刚开始、量得还不够久时没有
            public var speed: Int64?

            public init(done: Int64, total: Int64, speed: Int64?) {
                self.done = done
                self.total = total
                self.speed = speed
            }
        }

        public init(key: Key, state: State, progress: Int, part: Int, on: Bool, error: String?, running: Bool, bytes: Int64, memory: Int64,
                    updating: Bool = false, current: Current? = nil) {
            self.key = key
            self.state = state
            self.progress = progress
            self.part = part
            self.on = on
            self.error = error
            self.running = running
            self.bytes = bytes
            self.memory = memory
            self.updating = updating
            self.current = current
        }
    }

    /// 什么时候处理：只在夜里（from 到 to）、马上、电脑空闲时（10 分钟没人动键盘鼠标）
    public enum Mode: String, Codable, Sendable, CaseIterable {
        case night, now, idle
    }

    /// 本地处理队列：做完几条、一共几条（有内容、不在废纸篓里的）、这会儿在算没有；什么时候处理；量出来一条平均几秒（还没量过没有）
    public struct Queue: Codable, Sendable, Equatable {
        public var done: Int
        public var total: Int
        /// 正在处理（新存的、不急的都算），或者刚点了「立即开始」、马上就算；点了「暂停」就不算在处理了
        public var running: Bool
        /// 点了「暂停」，手上那条还没算完（一条长视频要几分钟）
        public var finishing: Bool
        /// 这会儿拦着电脑睡眠（算不急的、点了「立即开始」的）；只算新存的不拦
        public var awake: Bool
        public var mode: Mode
        /// 「23:00」这样的钟点
        public var from: String
        public var to: String
        public var plug: Bool
        public var slow: Bool
        public var perItem: Double?
        /// 因为内存不够两个本地模型一起跑、排着在等谁做完（「转写」）；不用等是 nil。点了「现在开始」的回话里是「现在开始的话要等谁」
        public var waitingFor: String?
        /// 找接口算的（待定第 303 张）点了「暂停」：停到再点「立即开始」
        public var paused: Bool?
        /// 也是找接口算的：一时没问通，写着在等什么；停住了，写着为什么；until 是几点自己再来
        public var held: String?
        public var stopped: String?
        public var until: Date?

        public init(done: Int, total: Int, running: Bool, finishing: Bool, awake: Bool, mode: Mode, from: String, to: String, plug: Bool, slow: Bool,
                    perItem: Double?, waitingFor: String? = nil, paused: Bool? = nil, held: String? = nil, stopped: String? = nil, until: Date? = nil) {
            self.done = done
            self.total = total
            self.running = running
            self.finishing = finishing
            self.awake = awake
            self.mode = mode
            self.from = from
            self.to = to
            self.plug = plug
            self.slow = slow
            self.perItem = perItem
            self.waitingFor = waitingFor
            self.paused = paused
            self.held = held
            self.stopped = stopped
            self.until = until
        }
    }

    public struct State: Codable, Sendable, Equatable {
        public var models: [Model]
        /// 本地处理队列（第 06 张起后台一直写）
        public var queue: Queue?
        /// 语义搜索这会儿找谁算（待定第 303 张）；用不了是 nil：没选、本机那个没下好
        public var meaning: Meaning?
        public init(models: [Model], queue: Queue? = nil, meaning: Meaning? = nil) {
            self.models = models
            self.queue = queue
            self.meaning = meaning
        }
    }

    public struct Meaning: Codable, Sendable, Equatable {
        /// 接口的向量模型叫什么；本机那个不写
        public var online: String?
        public init(online: String? = nil) { self.online = online }
    }

    /// 改本地处理队列：running 是点了「现在开始」（true）或「暂停」（false）；钟点照「23:00」写
    public struct QueueChange: Codable, Sendable, Equatable {
        public var running: Bool?
        public var mode: Mode?
        public var from: String?
        public var to: String?
        public var plug: Bool?
        public var slow: Bool?

        public init(running: Bool? = nil, mode: Mode? = nil, from: String? = nil, to: String? = nil, plug: Bool? = nil, slow: Bool? = nil) {
            self.running = running
            self.mode = mode
            self.from = from
            self.to = to
            self.plug = plug
            self.slow = slow
        }
    }

    public struct ProcessRequest: Codable, Sendable, Equatable {
        public var ids: [Int64]
        public init(ids: [Int64]) { self.ids = ids }
    }

    /// 排上了几条；waitingFor 是因为内存不够、要等谁做完（「转写」，网页照它弹提示条），不用等是 nil
    public struct Processed: Codable, Sendable, Equatable {
        public var queued: Int
        public var waitingFor: String?
        public init(queued: Int, waitingFor: String? = nil) {
            self.queued = queued
            self.waitingFor = waitingFor
        }
    }

    public struct Request: Codable, Sendable, Equatable {
        public var key: Key
        public var action: Action
        public init(key: Key, action: Action) {
            self.key = key
            self.action = action
        }
    }
}
