import Foundation

// AI 模型（第 1 段第 22 张工单，规格「AI 模型调度」）：网上的 AI 模型一个个登记在资料库的设置里（名称、接口地址、模型名），
// 密钥只存在这台 Mac 的钥匙串里，不写进资料库、不跟着备份走，也从不回给网页（只说有没有）。接口只要求 OpenAI 通用格式（/chat/completions）。
// 功能分配：每个功能用哪个模型（这一段只有外文翻译，第 23 张工单用它）。测试：后台照填的问一句，回能不能用、多快，不通说清原因。
// 网页经外框转过来（docs/adr/0007），后台只收不带 Origin 的。网页那边照同一份格式写（web/src/bridge），样例在 app/Tests/Samples/WindowMessages.json，三边的小测试照它核对。
public enum AIModelAPI {
    /// GET 模型名单和功能分配，回 Models（本机 AI 工具是上次找到的，读名单不会起一回找）；POST 加一个（排在最后）：正文 Draft（不写 id），回 Models
    public static let models = "/v1/ai/models"
    /// POST 改一个：正文 Draft（写 id），回 Models
    public static let edit = "/v1/ai/models/edit"
    /// POST 删一个：正文 Pick。钥匙串里它的密钥一起删，分给它的功能空出来。回 Models
    public static let remove = "/v1/ai/models/delete"
    /// POST 一个功能换用哪个模型：正文 Use，回 Models。分给本机 AI 工具时一起写用它的哪个模型（本机 AI 工具第 07 张；2026-12-04 用户定
    /// 模型跟着功能走：翻译用 Claude Code 的 haiku、整理用它的 opus），只换工具里的模型也走这里
    public static let use = "/v1/ai/uses"
    /// POST 试一下能不能用：正文 Trial，回 Tested（不通也回 200，原因写在 message 里）
    public static let test = "/v1/ai/test"
    /// POST 叫后台找一遍本机 AI 工具（本机 AI 工具第 03 张；正在找就不再起一回）：正文 {"deep": false} 是快找（打开设置「模型」时），
    /// {"deep": true} 找得更深（点「重新找」时）。回 Models：本机那一栏先是上次的，searching 是 true；网页隔一会儿读一次名单，searching 变回 false 就是找完了
    public static let findLocal = "/v1/ai/local/find"

    /// POST 照填的画一张试试（GitHub这条线第 09 张；真的画，按接口的价钱算钱）：正文 Trial（不写 format），回 Drawn（没画成也回 200，原因写在 message 里）。
    /// 编一个项目，画它的封面；图只给窗口看，不留
    public static let draw = "/v1/ai/test/image"

    public static let paths: Set<String> = [models, edit, remove, use, test, findLocal, draw]
    /// 名称最多几个字（列表放不下的截掉，这里只防贴进来一大段）
    public static let maxName = 40
    /// 接口地址、模型名、密钥最长多少
    public static let maxField = 2000
    /// 问一句最多等多久（秒）
    public static let timeoutSeconds = 60
    /// 当场画完才回话的接口、设置里试画，最多等多久（秒）：平常半分钟到两分钟。先给任务号的等得更久（CoverPainter.Pace）
    public static let drawingSeconds = 10 * 60
    /// 外框等 draw 回话的时限：比后台等的长一截，后台先说话
    public static let drawingPatience = TimeInterval(drawingSeconds + 60)
    /// 一张图最贵写多少（元）
    public static let maxPrice = 1000.0
    /// 语义搜索分给本机下载的那个模型时写的编号（和 LocalModelAPI.Key.semantic 一样）
    public static let localVectors = "semantic"
    /// 识别图片文字不找模型的两种：Mac 自带的文字识别（没选过就是它）、本机下载的小模型（和 LocalModelAPI.Key.pictures 一样）
    public static let (macPictures, localPictures) = ("mac", "pictures")
    /// 语义搜索、识别图片文字选了「不使用」，后台存着的写法；回给窗口的名单里没有它
    public static let unused = "off"

    /// 用得到模型的功能
    public enum Feature: String, Codable, Sendable, CaseIterable {
        /// 外文翻译（第 23 张工单）
        case translate
        /// 识别图片文字（图片文字第 01 张）：能用 Mac 自带的、本机下载的小模型，或者看得懂图的模型；选模型以前要用户点一回同意
        case readPictures
        /// 整理视频文字（视频转文字第 05 张）
        case tidyTranscript
        /// 快速决策：判断一条收藏该放进哪个分类（快速决策和技能第 10 张）。只有它能用决策模型，也只有它选用以前要用户点一回同意
        case quickDecide
        /// 知识库拆解：照拆解方向把一条收藏拆成条目（知识库第 02 张）
        case knowledgeSplit
        /// 知识树沉淀：把拆出来的说法归到知识树上、查证（知识库第 05 张）
        case knowledgeSettle
        /// GitHub 项目介绍：给新收的项目写中文介绍，顺手归类（GitHub这条线第 08 张）
        case projectIntro
        /// 重做封面：照一个 GitHub 项目画一张封面（GitHub这条线第 09 张）。只能用图片生成模型，图片生成模型也只给它用
        case projectCover
        /// 整理提示词：把收藏里能直接复制的提示词圈出来（提示词第 01 张）
        case promptGather
        /// 助手：用户和它说话，它替他找、读、写、改（助手第 02 张）
        case assistant
        /// 每日检查：每天把新存的看一遍，像是不对的列出来等用户点（助手第 09 张）。选用以前也要用户点一回同意
        case dailyCheck
        /// 语义搜索：记不清原话，按意思找（待定第 303 张）。只能用本机下载的那个模型（localVectors）或者向量模型；向量模型也只给它用。选用向量模型以前要用户点一回同意
        case semanticSearch
    }

    /// 思考深度：答以前想多少（本机 AI 工具第 12 张，2026-12-25 用户要的）。越深答得越仔细，也越慢、越费额度。
    /// 各家认的档不一样：Claude Code 收 low 到 max；接口模型、ChatGPT 看具体是哪个模型，不收的由它自己报错，照实说给用户
    public enum Effort: String, Codable, Sendable, CaseIterable {
        case minimal
        case low
        case medium
        case high
        case xhigh
        case max

        /// 界面上叫什么（网页的 effort.ts 写着同一套）
        public var name: String {
            switch self {
            case .minimal: "极低"
            case .low: "低"
            case .medium: "中"
            case .high: "高"
            case .xhigh: "超高"
            case .max: "最高"
            }
        }
    }

    /// 决策模型照哪一家的写法问（快速决策和技能第 10 张；各家的写法见 Agent 的 DecisionClient）。
    /// 阿里云百炼、火山方舟、OpenRouter 用的都是 TypeSafe 那一套
    public enum DecisionFormat: String, Codable, Sendable, CaseIterable {
        case typesafe
        case google
        case openai
    }

    /// 画图的模型多记的（GitHub这条线第 09 张）：问的是另一条路（/images/generations），画出来是一张图
    public struct Drawing: Codable, Sendable, Equatable {
        /// 画一张大约多少钱（元）：只用来在按钮上写着；用户没填的不写
        public var price: Double?
        /// 最多同时画几张；不写是 defaultParallel
        public var parallel: Int?
        public static let (defaultParallel, maxParallel) = (4, 8)

        public init(price: Double? = nil, parallel: Int? = nil) {
            self.price = price
            self.parallel = parallel
        }
    }

    public struct Model: Codable, Sendable, Equatable {
        /// 后台起的名字：m 加 8 位小写的十六进制
        public var id: String
        public var name: String
        /// 接口地址，比如 https://openrouter.ai/api/v1（写到 /chat/completions 也认）
        public var url: String
        /// 模型名，比如 google/gemini-2.5-flash-lite
        public var model: String
        /// 钥匙串里有没有它的密钥
        public var hasKey: Bool
        /// 决策模型照哪一家的写法问；接口模型（问一句回一段话的）不写
        public var format: DecisionFormat?
        /// 画图的才有；format、image、embedding 最多有一样
        public var image: Drawing?
        /// 向量模型写 true：问的是 /embeddings，一段字换回一串数
        public var embedding: Bool?
        public init(id: String, name: String, url: String, model: String, hasKey: Bool, format: DecisionFormat? = nil, image: Drawing? = nil,
                    embedding: Bool? = nil) {
            self.id = id
            self.name = name
            self.url = url
            self.model = model
            self.hasKey = hasKey
            self.format = format
            self.image = image
            self.embedding = embedding
        }
    }

    public struct Models: Codable, Sendable, Equatable {
        /// 照加进来的顺序
        public var models: [Model]
        /// 功能（Feature 的名字）→ 分给的那一个的编号：网上模型的 id，或者本机 AI 工具的固定编号（claude、codex 这类，不在 models 里）；没分配的不写
        public var uses: [String: String]
        /// 功能 → 分给本机 AI 工具时用它的哪个模型（工具里的编号：haiku、gemini-4-neon-high……）；用它自己的默认、分给网上模型的不写
        public var toolModels: [String: String]
        /// 功能 → 思考深度（Effort）；没选的不写，照各家自己的默认
        public var efforts: [String: Effort]
        /// 本机 AI 工具（第 03 张）：上次找到的、名单上认得的那几家，能用的和装了但用不了的都在；没装的不写，
        /// 可是有功能分给它的照样写一行、状态是 missing（第 04 张：卸掉以后分配还在）。还没找过、也没分给本机工具的是空的
        public var local: [LocalTool]
        /// 后台正在找本机 AI 工具：找完再读一次名单就是新的
        public var searching: Bool
        /// 上次找的时候每一步找了哪里、找到了什么（找不到时给用户复制）；还没找过是空的
        public var looked: [String]
        /// 用来快速决策以前还要用户点一回同意的那几个的编号：内容会发到这台电脑外面、发给的这一家还没同意过
        public var toAgree: [String]
        /// 用来每日检查以前还要同意的那几个：多发知识库里的句子，另外问一回
        public var toAgreeChecks: [String]
        /// 用来语义搜索以前还要同意的那几个向量模型：全部收藏和知识库的文字都要发过去
        public var toAgreeVectors: [String]
        /// 用来识别图片文字以前还要同意的那几个：新收藏的图片会发过去
        public var toAgreePictures: [String]
        /// 快速决策选的那个，以前同意的那句里没有「图片中的文字」：归类时先不看图里的字，再同意一回（照样选它、写 agree）才看。不用问的不写
        public var toAgreeWords: String?
        /// 那一回大约发多少个字；没有要同意的不数
        public var letters: Int?
        public init(models: [Model], uses: [String: String], toolModels: [String: String] = [:], efforts: [String: Effort] = [:], local: [LocalTool] = [],
                    searching: Bool = false, looked: [String] = [], toAgree: [String] = [], toAgreeChecks: [String] = [], toAgreeVectors: [String] = [],
                    toAgreePictures: [String] = [], toAgreeWords: String? = nil, letters: Int? = nil) {
            self.models = models
            self.uses = uses
            self.toolModels = toolModels
            self.efforts = efforts
            self.local = local
            self.searching = searching
            self.looked = looked
            self.toAgree = toAgree
            self.toAgreeChecks = toAgreeChecks
            self.toAgreeVectors = toAgreeVectors
            self.toAgreePictures = toAgreePictures
            self.toAgreeWords = toAgreeWords
            self.letters = letters
        }
    }

    /// 一个本机 AI 工具（用户自己装好、登录好的 AI 命令行，himind 自己找出来）：不能编辑、删除，随装随卸
    public struct LocalTool: Codable, Sendable, Equatable {
        /// 固定的编号：claude、agy（功能分配里填它，和网上模型的 m 加十六进制不会撞）
        public var id: String
        /// 叫什么：Claude Code、Antigravity
        public var name: String
        public var state: LocalToolState
        /// 能用的写用的是什么（「用你的 Claude 订阅」）；用不了的写原因和怎么办（「还没登录：在终端里运行 claude auth login」）
        public var note: String
        /// 它报的版本（报不出来的没有）
        public var version: String?
        /// 程序在哪（找不到了的是空的）
        public var path: String
        /// 从工具里读到的模型名单（能用的才读；功能分配里选用它的哪个模型）；读不到的是空的，只能选「默认」
        public var models: [ModelChoice]
        public init(id: String, name: String, state: LocalToolState, note: String, version: String?, path: String,
                    models: [ModelChoice] = []) {
            self.id = id
            self.name = name
            self.state = state
            self.note = note
            self.version = version
            self.path = path
            self.models = models
        }
    }

    /// 本机 AI 工具里的一个模型：编号（选的时候记它、问的时候带它）、叫什么
    public struct ModelChoice: Codable, Sendable, Equatable {
        public var id: String
        public var name: String
        public init(id: String, name: String) {
            self.id = id
            self.name = name
        }
    }

    /// ready 能用；notLoggedIn 还没登录、tooOld 版本太旧、notOfficial 不是官方原版、broken 运行不了或查不了登录，这几种是装了但用不了；
    /// missing 是找不到了：有功能分给它，上回找的时候没找到（卸掉了、挪走了）
    public enum LocalToolState: String, Codable, Sendable {
        case ready
        case notLoggedIn = "not_logged_in"
        case tooOld = "too_old"
        case notOfficial = "not_official"
        case broken
        case missing
    }

    /// 加一个（不写 id）、改一个（写 id）
    public struct Draft: Codable, Sendable, Equatable {
        public var id: String?
        public var name: String
        public var url: String
        public var model: String
        /// 不写：密钥不动（新加的就是没有）；写空：删掉密钥（本机的模型不要密钥）；写了：换成它
        public var key: String?
        /// 密钥照这个模型的抄一份（「复制一份」；写了 key 就不看它）
        public var keyFrom: String?
        /// 加决策模型时写照哪一家的写法问；接口模型不写。加好以后能换一家写法，不能和接口模型互相变
        public var format: DecisionFormat?
        /// 加画图的模型时写；和 format 一样，加好以后不能和别的互相变
        public var image: Drawing?
        /// 加向量模型时写 true；一样不能互相变
        public var embedding: Bool?
        public init(id: String? = nil, name: String, url: String, model: String, key: String? = nil, keyFrom: String? = nil, format: DecisionFormat? = nil,
                    image: Drawing? = nil, embedding: Bool? = nil) {
            self.id = id
            self.name = name
            self.url = url
            self.model = model
            self.key = key
            self.keyFrom = keyFrom
            self.format = format
            self.image = image
            self.embedding = embedding
        }
    }

    public struct Pick: Codable, Sendable, Equatable {
        public var id: String
        public init(id: String) { self.id = id }
    }

    public struct Use: Codable, Sendable, Equatable {
        /// Feature 的名字
        public var feature: String
        /// 模型的 id；null 是这个功能先不用
        public var model: String?
        /// model 是本机 AI 工具时用它的哪个模型：不写、写空是用它自己的默认；分给网上模型时不看
        public var toolModel: String?
        /// 思考深度；不写是用默认。决策模型、图片生成模型、Antigravity（深浅写在它的模型名里）不能写
        public var effort: Effort?
        /// 用户点了同意：文字可以发给这一家（选给快速决策、每日检查、语义搜索、识别图片文字时看它）。没同意过又没写 true 的回 409
        public var agree: Bool
        public init(feature: String, model: String?, toolModel: String? = nil, effort: Effort? = nil, agree: Bool = false) {
            self.feature = feature
            self.model = model
            self.toolModel = toolModel
            self.effort = effort
            self.agree = agree
        }
    }

    /// 照填的试一下（编辑窗口里还没存的也能试）
    public struct Trial: Codable, Sendable, Equatable {
        public var url: String
        public var model: String
        /// 写了用它；不写用 id 那个模型存在钥匙串里的（编辑时密钥框留空）；都没有就不带密钥
        public var key: String?
        public var id: String?
        /// 试的是决策模型：照这一家的写法问两道是非题；不写就当接口模型问一句
        public var format: DecisionFormat?
        /// 试的是向量模型：拿一句话算一回
        public var embedding: Bool?
        public init(url: String, model: String, key: String? = nil, id: String? = nil, format: DecisionFormat? = nil, embedding: Bool? = nil) {
            self.url = url
            self.model = model
            self.key = key
            self.id = id
            self.format = format
            self.embedding = embedding
        }
    }

    public struct Drawn: Codable, Sendable, Equatable {
        public var ok: Bool
        /// 从下单到拿到图用了几秒
        public var seconds: Double
        /// 没画成的原因（画成了写空）
        public var message: String
        public var picture: Picture?
        public init(ok: Bool, seconds: Double, message: String, picture: Picture? = nil) {
            self.ok = ok
            self.seconds = seconds
            self.message = message
            self.picture = picture
        }
    }

    /// 画出来的那张
    public struct Picture: Codable, Sendable, Equatable {
        /// 缩小过的一份，data: 开头，窗口直接画
        public var src: String
        /// 接口给的那张多宽多高：不是 2:1 的，用作封面时会裁掉一些
        public var width: Int
        public var height: Int
        public init(src: String, width: Int, height: Int) {
            self.src = src
            self.width = width
            self.height = height
        }
    }

    public struct Tested: Codable, Sendable, Equatable {
        public var ok: Bool
        /// 从问出去到回话用了几秒
        public var seconds: Double
        /// 不通的原因（通的写空）
        public var message: String
        public init(ok: Bool, seconds: Double, message: String) {
            self.ok = ok
            self.seconds = seconds
            self.message = message
        }
    }
}

extension AIModelAPI.LocalTool {
    /// 资料库里记着的上次找到的（第 07 张以前记的）没有 models：当成空的；第 07 张那一版带的 model 不再读（模型改成跟着功能走）
    public init(from decoder: any Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        self.init(id: try values.decode(String.self, forKey: .id), name: try values.decode(String.self, forKey: .name),
                  state: try values.decode(AIModelAPI.LocalToolState.self, forKey: .state), note: try values.decode(String.self, forKey: .note),
                  version: try values.decodeIfPresent(String.self, forKey: .version), path: try values.decode(String.self, forKey: .path),
                  models: try values.decodeIfPresent([AIModelAPI.ModelChoice].self, forKey: .models) ?? [])
    }
}
