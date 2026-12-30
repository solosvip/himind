import Foundation

// 一条收藏的详情（第 1 段第 10 张工单）：网页打开一条时经外框要，后台照文件夹里的 .原始数据.json 现算，不另存一份。
// X 是一整个对话：第一条、作者接着发的推文串、评论（回复挂在被回复的那条下面），和 内容.md 分的三块一样（XThread）。
// 图片指向窗口能读的地址（ListImage 的 item）：编号和 内容.md 里的一样；还没下好、没下成的写状态，不给地址。
public enum ItemDetail {
    /// GET ?id=<收藏编号>，回 Detail；没有这一条回 404。字段名用下划线（WindowAPI.encoder）
    public static let path = "/v1/items/detail"

    public struct Detail: Codable, Sendable, Equatable {
        public var id: Int64
        public var source: String
        public var url: String
        public var savedAt: Date
        /// 内容.md 的完整路径（详情里「给 AI」那一行写着，第 17 张工单）
        public var file: String
        /// 第一条
        public var root: Post
        /// 推文串里第一条之后的那些，按发布先后
        public var thread: [Post]
        /// 最外层的评论按先后，每条下面挂着回它的
        public var comments: [Comment]
        /// 只在备份里的图片、视频（备份整理第 10 张，DetailBackup.swift）；没有是 nil
        public var backup: Backup?
        /// 正文正在翻、或者翻到一半停下了：翻到几成；没有是 nil
        public var progress: TranslationProgress?
        /// 排着等后台自己翻、正轮到它，或者后台没翻成；别的是 nil
        public var auto: AutoTranslation?
        /// 几条一起在翻的评论里，还没翻好的那几条的编号；没在翻不写
        public var translating: [String]?

        public init(id: Int64, source: String, url: String, savedAt: Date, file: String, root: Post, thread: [Post], comments: [Comment],
                    backup: Backup? = nil, progress: TranslationProgress? = nil, auto: AutoTranslation? = nil, translating: [String]? = nil) {
            self.id = id
            self.source = source
            self.url = url
            self.savedAt = savedAt
            self.file = file
            self.root = root
            self.thread = thread
            self.comments = comments
            self.backup = backup
            self.progress = progress
            self.auto = auto
            self.translating = translating
        }
    }

    /// 后台自己翻这一条（TranslateAPI.auto）
    public struct AutoTranslation: Codable, Sendable, Equatable {
        /// running 从正文翻到最后一组评论都是，两组之间也是
        public enum Phase: String, Codable, Sendable { case waiting, running, failed }

        public var phase: Phase
        /// 没翻成是为什么
        public var problem: String?

        public init(phase: Phase, problem: String? = nil) {
            self.phase = phase
            self.problem = problem
        }
    }

    /// 翻到几成：照原文的字数算（段有长有短，照段数算会忽快忽慢）
    public struct TranslationProgress: Codable, Sendable, Equatable {
        /// 翻好了多少字、一共多少字
        public var done: Int
        public var total: Int
        /// 一共分了几段（一两段的一眨眼就好，网页不画进度条）
        public var pieces: Int
        /// 正在翻；false 是翻到一半停下了，再翻只翻剩下的
        public var running: Bool

        public init(done: Int, total: Int, pieces: Int, running: Bool) {
            self.done = done
            self.total = total
            self.pieces = pieces
            self.running = running
        }
    }

    /// 一条推文
    public struct Post: Codable, Sendable, Equatable {
        /// 平台上的编号
        public var id: String
        public var url: String
        public var authorHandle: String
        public var authorName: String
        /// 窗口能读的头像地址；还没下好是 nil（网页画单字头像）
        public var avatar: String?
        /// 正文：链接已换成完整的，回复开头的 @ 去掉了（和 内容.md 一样）
        public var text: String
        public var publishedAt: Date?
        public var stats: WindowAPI.Stats?
        public var media: [Medium]
        /// 引用的那条：没有是空的，有就一条（数组是因为一个类型里不能直接装它自己）
        public var quote: [Post]
        /// X 的长文：有它时 text 是推文里那句（通常只是个链接），正文在这里
        public var article: Article?
        /// 外文、有字，详情里出「翻译」（第 23 张工单，照 X 原始数据里的语言标记）；中文和没字的不写
        public var translatable: Bool?
        /// 翻过了：存着的中文（TranslateAPI）。打开就显示它，「显示原文」只在这次看时切回去
        public var translation: Translation?
        /// Reddit 帖子才有的：版块、帖子标签、赞同比例、链接帖的网址（Reddit这条线第 02 张）；别的来源、评论不写
        public var reddit: Reddit?

        public init(id: String, url: String, authorHandle: String, authorName: String, avatar: String?, text: String,
                    publishedAt: Date?, stats: WindowAPI.Stats?, media: [Medium], quote: [Post] = [], article: Article? = nil,
                    translatable: Bool? = nil, translation: Translation? = nil, reddit: Reddit? = nil) {
            self.id = id
            self.url = url
            self.authorHandle = authorHandle
            self.authorName = authorName
            self.avatar = avatar
            self.text = text
            self.publishedAt = publishedAt
            self.stats = stats
            self.media = media
            self.quote = quote
            self.article = article
            self.translatable = translatable
            self.translation = translation
            self.reddit = reddit
        }
    }

    /// 一条推文的中文（第 23 张工单）：text 对着 Post.text；长文的标题和每一段对着 Article.blocks 的下标，不用翻的段（图、代码、分隔线）是 nil
    public struct Translation: Codable, Sendable, Equatable {
        public var text: String
        public var article: ArticleTranslation?
        /// 还没翻完：没翻到的段是原文或 nil。翻完存下的没有这一项
        public var partial: Bool?

        public init(text: String, article: ArticleTranslation? = nil, partial: Bool? = nil) {
            self.text = text
            self.article = article
            self.partial = partial
        }
    }

    public struct ArticleTranslation: Codable, Sendable, Equatable {
        public var title: String
        public var blocks: [String?]

        public init(title: String, blocks: [String?]) {
            self.title = title
            self.blocks = blocks
        }
    }

    public struct Comment: Codable, Sendable, Equatable {
        public var post: Post
        /// 是第一条的作者自己写的（详情里叫「作者补充」，默认展开）
        public var byAuthor: Bool
        public var replies: [Comment]
        /// 下面还有几条回复存的时候页面上没展开（Reddit这条线第 02 张）；没有、别的来源不写
        public var more: Int?

        public init(post: Post, byAuthor: Bool, replies: [Comment], more: Int? = nil) {
            self.post = post
            self.byAuthor = byAuthor
            self.replies = replies
            self.more = more
        }
    }

    /// 一张图、一段动图、一个视频（视频没下载，只有封面，点了回 X 看）
    public struct Medium: Codable, Sendable, Equatable {
        public enum Kind: String, Codable, Sendable { case image, clip, video }
        /// done 存好了、pending 在下、failed 没下成（会再试）；remote 不下载、只记了原地址（媒体下载第 01 张），gone 原网站已经拿不到了
        public enum State: String, Codable, Sendable { case done, pending, failed, remote, gone }

        public var kind: Kind
        /// 原图多大（拿不到是 0）
        public var width: Int
        public var height: Int
        /// 窗口能读的地址（视频是封面）：存好了是本机的，不下载的是原网站的；没下好、没下成、拿不到是 nil
        public var src: String?
        public var state: State
        /// 没下成的原因，给人看的
        public var error: String?
        /// 视频：在 X 上看的地址
        public var link: String?
        /// 视频本身（媒体下载第 03 张；上面的 src、state 是它的封面）。X 没给各档地址的（旧数据、长文里的视频）没有，只能去 X 上看
        public var video: Video?
        /// 图片/ 里的文件名（视频是封面的；搜索结果点开时照它找到命中的那张，搜索第 07 张）；封面也没有的视频是 nil
        public var file: String?

        public init(kind: Kind, width: Int, height: Int, src: String?, state: State, error: String? = nil, link: String? = nil, video: Video? = nil,
                    file: String? = nil) {
            self.kind = kind
            self.width = width
            self.height = height
            self.src = src
            self.state = state
            self.error = error
            self.link = link
            self.video = video
            self.file = file
        }

        /// 一个视频：放哪个地址、下到哪一步、有哪几档
        public struct Video: Codable, Sendable, Equatable {
            /// 视频/ 里的文件名（另下一档时照它说是哪个）
            public var file: String
            /// 能放的地址：存好了是本机的（himind://files/item/…），没下的是原网站那档的；原网站拿不到了是 nil
            public var src: String?
            /// 存好了、在下、没下成、只记地址（没下）、拿不到了
            public var state: State
            public var error: String?
            /// 现在这份（没下的是要下、在线放的那份）是几 p
            public var lines: Int
            /// X 给的各档，从小到大
            public var qualities: [Quality]
            /// 转文字转到哪了（视频转文字第 01 张）：没转过、没排着是 nil
            public var transcript: Transcript?
            /// 这一条里不止一个视频时是第几个（照 内容.md 里出现的先后，和「视频文字」一节标的一样）；只有一个是 nil
            public var number: Int?

            public init(file: String, src: String?, state: State, error: String? = nil, lines: Int, qualities: [Quality], transcript: Transcript? = nil,
                        number: Int? = nil) {
                self.file = file
                self.src = src
                self.state = state
                self.error = error
                self.lines = lines
                self.qualities = qualities
                self.transcript = transcript
                self.number = number
            }
        }

        /// 视频的一档：几 p（竖着的视频按短的那边算）、画面多大、按时长和码率估多大（算不出是 nil）
        public struct Quality: Codable, Sendable, Equatable {
            public var lines: Int
            public var width: Int
            public var height: Int
            public var bytes: Int64?
            /// 在线放这一档的地址（原网站的，窗口里换清晰度用；待定第 26 张）
            public var src: String?

            public init(lines: Int, width: Int, height: Int, bytes: Int64?, src: String? = nil) {
                self.lines = lines
                self.width = width
                self.height = height
                self.bytes = bytes
                self.src = src
            }
        }
    }

    /// 一个视频的文字（视频转文字第 01 张）：排着、在转、转好了、没转成；转好了带分段。
    /// 转好以后整理（第 05 张）：整理好了带 tidied；排着整理、在整理、没整理成写在 tidying 里（这时 state 是 done、分段照带着）
    public struct Transcript: Codable, Sendable, Equatable {
        public enum State: String, Codable, Sendable { case queued, running, done, failed }

        /// 整理到哪了：state 只会是 queued、running、failed；没整理成带原因
        public struct Tidying: Codable, Sendable, Equatable {
            public var state: State
            public var error: String?
            public init(state: State, error: String? = nil) {
                self.state = state
                self.error = error
            }
        }

        /// 转好、整理好时用的哪个模型（待定第 29 张，详情卡片底下一行小字写着）：以前转好、整理好的没记，是 nil
        public struct Models: Codable, Sendable, Equatable {
            /// 谁转的：本机模型写「Qwen3-ASR 1.7B（本机）」，网上的服务写它的模型名
            public var transcribed: String?
            /// 谁整理的：设置「AI 功能」里那个模型的名字
            public var tidied: String?
            /// 谁翻的：设置「AI 功能」里分给外文翻译的那个模型的名字
            public var translated: String?
            public init(transcribed: String? = nil, tidied: String? = nil, translated: String? = nil) {
                self.transcribed = transcribed
                self.tidied = tidied
                self.translated = translated
            }
        }

        /// 翻成中文的（待定第 29 张，详情卡片里点「翻译」）：时间线每段一句，和 segments 一一对应（那段没字是空的）；
        /// 整理稿翻过的才有 tidied（翻好以后又重新整理过，整理稿的译文作废、是 nil）
        public struct Translation: Codable, Sendable, Equatable {
            public var segments: [String]
            public var tidied: String?
            public init(segments: [String], tidied: String? = nil) {
                self.segments = segments
                self.tidied = tidied
            }
        }

        public var state: State
        /// 转到几成（0～1）：在转的照转完的时长算，转好了是 1
        public var progress: Double
        /// 没转成的原因
        public var error: String?
        /// 转好了的才有
        public var segments: [TranscriptSegment]
        /// AI 模型整理好的文字（一段一段用空行隔开）；没整理过是 nil
        public var tidied: String?
        public var tidying: Tidying?
        /// 开着「外文的转完翻成中文」时自己翻到哪了（待定第 29 张）：和 tidying 一样只会是 queued、running、failed，没翻成带原因；不在翻是 nil
        public var translating: Tidying?
        /// 本机模型因为内存不够两个本地模型一起跑、排着在等谁做完（那个模型干活时叫什么：「建索引」）；不用等是 nil。
        /// 点「转写」的回话里是「现在开始的话要等谁」（网页照它弹提示条）
        public var waitingFor: String?
        /// 在转的这个视频先等本地语音识别照新的版本单补装库（himind 升级以后头一回用；本地模型统一管理第 02 张）：true；不是 nil（不写）
        public var updating: Bool?
        /// 转好的才有；没记过是 nil（不写）
        public var models: Models?
        /// 翻过的才有
        public var translation: Translation?
        /// 转出来的不是中文（照 ChineseText 判，和推文、长文一样）：true，网页照它出「翻译」；中文的、没转好的、没听出话的是 nil（不写）
        public var foreign: Bool?
        /// 正在翻、翻到一半停下时先给看的样子（没翻到的段是原文），和翻到几成；没在翻、翻完了是 nil
        public var draft: Translation?
        public var draftProgress: TranslationProgress?

        public init(state: State, progress: Double = 0, error: String? = nil, segments: [TranscriptSegment] = [], tidied: String? = nil, tidying: Tidying? = nil,
                    waitingFor: String? = nil, updating: Bool? = nil, models: Models? = nil, translation: Translation? = nil, foreign: Bool? = nil,
                    translating: Tidying? = nil, draft: Translation? = nil, draftProgress: TranslationProgress? = nil) {
            self.state = state
            self.progress = progress
            self.error = error
            self.segments = segments
            self.tidied = tidied
            self.tidying = tidying
            self.draft = draft
            self.draftProgress = draftProgress
            self.waitingFor = waitingFor
            self.updating = updating
            self.models = models
            self.translation = translation
            self.foreign = foreign
            self.translating = translating
        }
    }

    /// 转出的一段：从视频第几秒到第几秒、说了什么
    public struct TranscriptSegment: Codable, Sendable, Equatable {
        public var start: Double
        public var end: Double
        public var text: String

        public init(start: Double, end: Double, text: String) {
            self.start = start
            self.end = end
            self.text = text
        }
    }

    /// X 的长文：标题、封面、一段段正文
    public struct Article: Codable, Sendable, Equatable {
        public var title: String
        public var cover: Medium?
        public var blocks: [Block]

        public init(title: String, cover: Medium?, blocks: [Block]) {
            self.title = title
            self.cover = cover
            self.blocks = blocks
        }
    }

    /// 长文里的一段。kind 决定用哪几个字段：
    /// paragraph、bullet、numbered、quote、code、markdown 用 text；heading 用 text 和 level（1 是最大的小标题）；
    /// media 用 medium；tweet（嵌入的推文）用 url；divider 什么都不用
    public struct Block: Codable, Sendable, Equatable {
        public enum Kind: String, Codable, Sendable { case paragraph, heading, bullet, numbered, quote, code, markdown, media, tweet, divider }

        public var kind: Kind
        public var text: String?
        public var level: Int?
        public var medium: Medium?
        public var url: String?

        public init(kind: Kind, text: String? = nil, level: Int? = nil, medium: Medium? = nil, url: String? = nil) {
            self.kind = kind
            self.text = text
            self.level = level
            self.medium = medium
            self.url = url
        }
    }
}
