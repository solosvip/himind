import Foundation

// 翻译外文推文（第 1 段第 23 张工单，推特这条线第 09 张票定的做法）：网页经外框转过来，外框是本机程序、不带 Origin。
// 用设置「功能分配」里给外文翻译选的模型（AIModelAPI.Feature.translate）。翻好的存进这条收藏文件夹里隐藏的译文文件，
// 也写进 内容.md 的「译文」一节、要搜的字和列表里那一行；回的是重算好的详情（ItemDetail.Detail），网页照它换上中文。
// 视频的文字稿也用同一个模型翻（待定第 29 张，详情里文字稿卡片右上角的「翻译」）：时间线、整理稿两页都翻，存进隐藏的 .视频文字译文.json，
// 内容.md「视频文字」一节里多一段「译文」，要搜的字跟着变。
// 新存进来的外文不用点，后台自己翻（待定第 274 张，提示词第 19 张）：开没开、翻到哪了、补翻以前的，走 auto。
public enum TranslateAPI {
    /// POST Request，回 ItemDetail.Detail
    public static let path = "/v1/items/translate"
    /// POST TranscribeAPI.Request（哪条收藏的哪个视频），回这个视频的 ItemDetail.Transcript。还没转好、没听出话 409
    public static let transcript = "/v1/items/transcribe/translate"
    /// GET 自动翻译翻到哪了，回 Auto；POST 开、关、补翻以前的、停下、重试：正文 Act，回 Auto。没选模型就要补翻的回 428
    public static let auto = "/v1/translating"
    public static let paths: Set<String> = [path, transcript, auto]
    /// 翻完才回话的
    public static let slow: Set<String> = [path, transcript]
    /// 外框等这几个接口回话最多这么久（秒）：长文分几回问模型，回话要等全翻完，不能照平常的 30 秒
    public static let patience: TimeInterval = 900

    /// 还没选外文翻译用的模型（或者选的那个删了）：网页见到它出「去设置」
    public static let noModelStatus = 428
    public static let noModel = "尚未选择翻译模型，请在设置的「AI 功能」中选择"

    /// 一回翻哪些
    public struct Request: Codable, Sendable, Equatable {
        /// 收藏的编号
        public var id: Int64
        /// main：第一条、推文串、它们引用的、作者本人的评论（作者补充）里能翻的，一次翻完；
        /// 别的写一条评论的推文编号：只翻它（连同它引用的），别人的评论各自点；
        /// comments: 后面接几条评论的编号（逗号隔开）：这几条一回翻，评论区的「全部翻译」几条一组这样要（Reddit这条线第 09 张）
        public var part: String

        public static let main = "main"
        public static let commentsPrefix = "comments:"

        /// 几条评论一回翻的 part
        public static func comments(_ ids: [String]) -> String { commentsPrefix + ids.joined(separator: ",") }

        /// part 是几条评论一回翻的：那几条的编号（照写的先后，去掉空的）；不是 nil
        public static func commentIds(in part: String) -> [String]? {
            guard part.hasPrefix(commentsPrefix) else { return nil }
            return part.dropFirst(commentsPrefix.count).split(separator: ",").map { String($0) }
        }

        public init(id: Int64, part: String) {
            self.id = id
            self.part = part
        }
    }

    public struct Act: Codable, Sendable, Equatable {
        /// on、off 以后存进来的自己翻不翻；fill 以前存的也翻；stop 补翻停下，新存的照旧翻；retry 没翻成的、停住的再来
        public enum Action: String, Codable, Sendable { case on, off, fill, stop, retry }

        public var action: Action

        public init(action: Action) { self.action = action }
    }

    /// 自动翻译翻到哪了
    public struct Auto: Codable, Sendable, Equatable {
        /// 以后存进来的自己翻
        public var on: Bool
        /// 还没翻、也没排上的（以前存的，关着时存的）：收藏几条、提示词几条，一共多少个字母
        public var items: Int
        public var prompts: Int
        public var letters: Int
        /// 排着的，其中补翻的几条；没翻成的几条
        public var waiting: Int
        public var filling: Int
        public var failed: Int
        /// 整队停住了，要用户去改（密钥不对、余额不足……）；没停不写
        public var stopped: String?
        /// 自己会好的（模型忙、连不上）：在等什么、等到几点；没在等不写
        public var held: String?
        public var until: Date?

        public init(on: Bool = true, items: Int = 0, prompts: Int = 0, letters: Int = 0, waiting: Int = 0, filling: Int = 0, failed: Int = 0,
                    stopped: String? = nil, held: String? = nil, until: Date? = nil) {
            self.on = on
            self.items = items
            self.prompts = prompts
            self.letters = letters
            self.waiting = waiting
            self.filling = filling
            self.failed = failed
            self.stopped = stopped
            self.held = held
            self.until = until
        }
    }
}
