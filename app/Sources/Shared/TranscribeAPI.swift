import Foundation

// 视频转文字（视频转文字第 01 张，规格 .scratch/视频转文字/spec.md）：设置里选用什么转（这一张只有网上的语音识别服务，本机模型是第 03 张），
// 填服务的接口地址、模型名，密钥只存在这台 Mac 的钥匙串里（不写进资料库、不跟着备份走，也从不回给网页，只说有没有）。
// 详情里点「转写」把一个视频排进后台的队伍，一次转一个；转出的带时间戳的分段存进收藏文件夹（隐藏的 .视频文字.json），内容.md 多「视频文字」一节。
// 详情里每个视频带着它转到哪了（ItemDetail.Transcript）。接口照 OpenAI 通用的语音转文字格式（/audio/transcriptions，要带分段时间戳的回法）。
// 什么时候转（第 04 张）：默认自己点了才转；选了「下载完视频马上转」，这条自己的视频（第一条、推文串里的；评论里的不自动转，网上的服务按次收费）
// 下好就排上。列表里多选几条「更多 → 转写」一起排（startMany，评论里的也算）。
// 整理（第 05 张）：开着「自动校对」，转好以后交给设置「AI 功能」里分给「校对」的模型（加标点、分段、去口头禅、改听错的字，不改意思），
// 整理稿存进收藏文件夹（隐藏的 .视频文字整理稿.json），详情里整理稿在上、原文在下；以前转好的在详情里点「校对」补一份（tidy）。
// 网页经外框转过来（docs/adr/0007），后台只收不带 Origin 的。样例在 app/Tests/Samples/WindowMessages.json，三边的小测试照它核对。
public enum TranscribeAPI {
    /// GET 设置，回 Settings；POST 改：正文 Draft，回 Settings
    public static let settings = "/v1/transcribe/settings"
    /// POST 照填的试一下：正文 Trial，回 Tested（不通也回 200，原因写在 message 里、哪一项不对写在 field 里）
    public static let test = "/v1/transcribe/test"
    /// POST 转这个视频：正文 Request，回 ItemDetail.Transcript（排进去以后的样子）。服务没设好回 noEngineStatus；收藏、视频不在 404；已经排着、在转的照回它现在的样子
    public static let start = "/v1/items/transcribe"
    /// POST 把几条里的视频一起排上（第 04 张，列表多选「更多 → 转写」）：正文 Many，回 Queued
    public static let startMany = "/v1/items/transcribe/many"
    /// POST 整理这个视频转好的文字（第 05 张，详情里点「校对」「重试」）：正文 Request，回 ItemDetail.Transcript。
    /// 还没转好 409；没给「校对」分模型回 noModelStatus（网页出「去设置」）
    public static let tidy = "/v1/items/transcribe/tidy"
    public static let noModelStatus = 428
    public static let noModel = "尚未为「校对」选择模型，请在设置的「AI 功能」中选择"
    /// 一回最多几条（和标记、废纸篓一样）
    public static let maxIds = WindowAPI.maxLimit
    /// 服务没设好（和翻译没选模型一样回 428，网页出「去设置」），原话是 noEngine
    public static let noEngineStatus = 428
    public static let noEngine = "请先在设置中选择识别方式"
    /// 选了本机模型、本地语音识别还没下好（第 03 张），也回 noEngineStatus
    public static let noLocal = "本地语音识别尚未下载，请在设置的「模型」中下载"
    /// 选了本机模型、本地语音识别下好了但关着
    public static let localOff = "本地语音识别未开启，请在设置的「模型」中开启"

    public static let paths: Set<String> = [settings, test, start, startMany, tidy]
    /// 接口地址、模型名、密钥最长多少
    public static let maxField = 2000

    /// 用什么转
    public enum Engine: String, Codable, Sendable, CaseIterable {
        /// 网上的语音识别服务
        case online
        /// 本机模型（第 03 张接上）
        case local
    }

    /// 什么时候转（第 04 张）
    public enum When: String, Codable, Sendable, CaseIterable {
        /// 我自己点了才转（默认）
        case manual
        /// 下载完视频马上转：新存的、补下载的、另下一档的视频下好就排上（只这条自己的，评论里的不自动转；转过的不再转）
        case downloaded
    }

    public struct Settings: Codable, Sendable, Equatable {
        /// 用什么转；还没选是 nil
        public var engine: Engine?
        /// 网上服务的接口地址，比如 https://api.openai.com/v1（写到 /audio/transcriptions 也认）
        public var url: String
        /// 模型名，比如 whisper-1
        public var model: String
        /// 钥匙串里有没有密钥
        public var hasKey: Bool
        /// 能转了没有：选了网上的、地址和模型名都填了，或者选了本机模型、本地语音识别下好了开着（第 03 张）
        public var ready: Bool
        /// 转不了时差什么（noEngine、noLocal、localOff；本地语音识别照新的版本单补装库没成、暂停着时是后台的原话；详情里视频下面照它说）；能转了是 nil
        public var missing: String?
        /// 什么时候转
        public var when: When
        /// 转完用 AI 模型整理（第 05 张），默认不整理
        public var tidy: Bool
        /// 外文的转完翻成中文（待定第 29 张）：开着整理的整理完接着翻，关着的转完就翻；用「外文翻译」那个模型，默认不翻（网上的模型按次收费）
        public var translate: Bool
        public init(engine: Engine?, url: String, model: String, hasKey: Bool, ready: Bool, missing: String? = nil, when: When = .manual, tidy: Bool = false,
                    translate: Bool = false) {
            self.engine = engine
            self.url = url
            self.model = model
            self.hasKey = hasKey
            self.ready = ready
            self.missing = missing
            self.when = when
            self.tidy = tidy
            self.translate = translate
        }
    }

    public struct Draft: Codable, Sendable, Equatable {
        public var engine: Engine?
        public var url: String
        public var model: String
        /// 不写：密钥不动；写空：删掉密钥（本机跑的服务不要密钥）；写了：换成它
        public var key: String?
        /// 不写：照旧（填服务的窗口不管这一项）
        public var when: When?
        /// 不写：照旧（同上）
        public var tidy: Bool?
        /// 不写：照旧（同上）
        public var translate: Bool?
        public init(engine: Engine?, url: String, model: String, key: String? = nil, when: When? = nil, tidy: Bool? = nil, translate: Bool? = nil) {
            self.engine = engine
            self.url = url
            self.model = model
            self.key = key
            self.when = when
            self.tidy = tidy
            self.translate = translate
        }
    }

    /// 照填的试一下（还没存的也能试）
    public struct Trial: Codable, Sendable, Equatable {
        public var url: String
        public var model: String
        /// 写了用它；不写用钥匙串里存着的
        public var key: String?
        public init(url: String, model: String, key: String? = nil) {
            self.url = url
            self.model = model
            self.key = key
        }
    }

    public struct Tested: Codable, Sendable, Equatable {
        /// 哪一项不对（设置里把它标红）
        public enum Field: String, Codable, Sendable { case url, model, key }

        public var ok: Bool
        /// 从问出去到回话用了几秒
        public var seconds: Double
        /// 不通的原因（通的写空）
        public var message: String
        /// 看得出是哪一项不对的才写
        public var field: Field?
        public init(ok: Bool, seconds: Double, message: String, field: Field? = nil) {
            self.ok = ok
            self.seconds = seconds
            self.message = message
            self.field = field
        }
    }

    /// 几条一起转（第 04 张）
    public struct Many: Codable, Sendable, Equatable {
        /// 收藏的编号
        public var ids: [Int64]
        public init(ids: [Int64]) { self.ids = ids }
    }

    /// 几条一起转排上了几个：queued 是这几条里现在排着的视频（这回排上的，连本来就排着、在转的），skipped 是已经转好、跳过的；
    /// 同一个视频在一条里出现几回只算一个
    public struct Queued: Codable, Sendable, Equatable {
        public var queued: Int
        public var skipped: Int
        /// 本机模型因为内存不够、排上的要等谁做完（「建索引」，网页照它弹提示条）；不用等是 nil
        public var waitingFor: String?
        public init(queued: Int, skipped: Int, waitingFor: String? = nil) {
            self.queued = queued
            self.skipped = skipped
            self.waitingFor = waitingFor
        }
    }

    public struct Request: Codable, Sendable, Equatable {
        /// 收藏的编号
        public var id: Int64
        /// 视频/ 里的文件名（ItemDetail 里 video.file）
        public var file: String
        /// 声音要临时下的（没有字幕的 YouTube 视频、没下到本机的哔哩哔哩视频）：用户答应了先下 YouTube 工具（YouTubeToolsAPI）是 true；别的不写。只有点「转写」看它，整理、翻译不收
        public var tools: Bool?
        public init(id: Int64, file: String, tools: Bool? = nil) {
            self.id = id
            self.file = file
            self.tools = tools
        }
    }
}
