import Foundation

// 公众号详情先问这一篇存下了什么（公众号这条线第 18 张）：有原版就装原版的框；没有、读不出来的换成 内容.md 的正文；
// 没买的付费文章在上面写一句只存了试读部分（第 07 张）；只在备份里的图带着，原版里那几张能「从备份恢复」（待定第 154 张）；
// 原版里的视频带着转到哪了（第 25 张）。网页照同一份格式读（web/src/bridge/lib/articleProtocol.ts）。
public enum SavedArticle {
    /// GET ?id=7，回 Reply；没有这一条是 404
    public static let path = "/v1/items/article"

    public struct Reply: Codable, Sendable, Equatable {
        /// 原版.html 在、读得出来
        public var original: Bool
        /// 付费文章没买，只存了试读部分
        public var trial: Bool
        /// 没有原版时的正文：内容.md 去掉开头两条横线夹着的那几行，图写窗口能读的地址；公众号有原版的、内容.md 也没有的是 nil
        /// （普通网页有原版也带着：详情里能来回切换，网页这条线第 03 张）
        public var text: String?
        /// 只在备份里的图（待定第 154 张）：原版里这几张打不开时换成替换图，上面一颗「从备份恢复」，和推文详情同一份（ItemDetail.Backup）；都在本机是 nil
        public var backup: ItemDetail.Backup?
        /// 只在备份里、原版里写的是原地址的那几张（在 himind 里删了已下载的，原版改回了原地址）：「图片」里的名字 → 原地址。
        /// 原版里照这个认出是哪一张，取回来以后换成本机那张；没有这种的不写
        public var links: [String: String]?
        /// 原版里能转文字的视频（第 25 张），照 内容.md 的先后：信息表「视频文字」那一行照它画；没有视频的不写
        public var videos: [Video]?
        /// 普通网页（网页这条线第 02 张）才有：开头写的作者、发布时间，认没认出正文
        public var page: Page?
        /// GitHub 的项目（GitHub这条线第 04 张）才有：详情上半截写的几样；这时 text 只有说明书，没有说明书是 nil
        public var project: Project?

        public init(original: Bool, trial: Bool, text: String?, backup: ItemDetail.Backup? = nil, links: [String: String]? = nil, videos: [Video]? = nil,
                    page: Page? = nil, project: Project? = nil) {
            self.original = original
            self.trial = trial
            self.text = text
            self.backup = backup
            self.links = links
            self.videos = videos
            self.page = page
            self.project = project
        }
    }

    /// 一个 GitHub 项目自己写的几样（名字、作者、简介、语言、星数在列表那一行里）
    public struct Project: Codable, Sendable, Equatable {
        /// 项目自己写的话题，照原来的先后；没写是空的
        public var topics: [String]
        /// 官网；没写是 nil
        public var website: String?
        /// 许可证（MIT、Apache-2.0……）；没写、GitHub 认不出是 nil
        public var license: String?
        /// 已归档，作者不再维护
        public var archived: Bool
        /// 中文介绍（第 06、08 张）；还没有的是 nil，窗口照旧写原简介
        public var intro: ProjectIntro?
        /// 从 HiGitHub 搬来的，说明书还没取到（第 06 张）；有说明书、项目自己没写说明书的是 nil
        public var readme: Readme?

        /// 中文介绍还没有、正在重新写时，写到哪了（第 08 张）；有介绍、没在重新写的是 nil
        public var introState: IntroState?
        /// AI 重写好、还没换上的那一份（第 13 张）：用户自己改过的几样已经照现在的放好；没有不写
        public var draft: ProjectIntro?
        /// 能换的封面（第 09 张），原来的排第一
        public var covers: [ProjectCoverAPI.Choice]
        /// 封面重做到哪了（第 09 张）
        public var redraw: ProjectCoverAPI.Redraw?

        public struct IntroState: Codable, Sendable, Equatable {
            public enum Phase: String, Codable, Sendable {
                /// 没给「GitHub 项目介绍」选模型
                case unset
                /// 选了模型，这一个没排上（以前存的）
                case idle
                case waiting
                /// 没写成，problem 写着为什么
                case failed
            }

            public var phase: Phase
            public var problem: String?

            public init(phase: Phase, problem: String? = nil) {
                self.phase = phase
                self.problem = problem
            }
        }

        public struct Readme: Codable, Sendable, Equatable {
            /// 为什么取不到；还排着的是 nil
            public var problem: String?

            public init(problem: String? = nil) { self.problem = problem }
        }

        public init(topics: [String], website: String?, license: String?, archived: Bool, intro: ProjectIntro? = nil, readme: Readme? = nil,
                    introState: IntroState? = nil, draft: ProjectIntro? = nil, covers: [ProjectCoverAPI.Choice] = [],
                    redraw: ProjectCoverAPI.Redraw? = nil) {
            self.topics = topics
            self.website = website
            self.license = license
            self.archived = archived
            self.intro = intro
            self.readme = readme
            self.introState = introState
            self.draft = draft
            self.covers = covers
            self.redraw = redraw
        }
    }

    /// 普通网页的正文开头写的几样
    public struct Page: Codable, Sendable, Equatable {
        /// 写文章的人；网页没写是 nil
        public var byline: String?
        /// 网页写的发布时间；没写是 nil（列表里那一条的发布时间这时是存的时候，不能当真的写出来）
        public var published: Date?
        /// 认出了正文；没认出的存的是整页看得见的字
        public var recognized: Bool
        /// 原版上回为什么没存成（网页这条线第 03 张）：too_big 太大、not_packed Chrome 没打成包、unreadable 后台拆不开；存成了、没试过（以前存的）是 nil
        public var problem: String?
        /// 会动的网页（网页这条线第 09 张）：源代码存下了、试放过放得好的，在窗口里从这个地址放（LiveAddress）；别的是 nil
        public var live: String?

        public init(byline: String?, published: Date?, recognized: Bool, problem: String? = nil, live: String? = nil) {
            self.byline = byline
            self.published = published
            self.recognized = recognized
            self.problem = problem
            self.live = live
        }
    }

    /// 原版里的一段视频（第 25 张）：转写、校对照文件名；点了文字稿里的时间，照视频编号在原版里找到那一段、从那一秒放
    public struct Video: Codable, Sendable, Equatable {
        /// 视频编号（wxv_…），原版里认它
        public var video: String
        /// 视频/ 里的文件名
        public var file: String
        /// 不止一段视频时是第几个（和 内容.md「视频文字」一节一样）；只有一段是 nil
        public var number: Int?
        /// 转到哪了；没转过是 nil
        public var transcript: ItemDetail.Transcript?

        public init(video: String, file: String, number: Int? = nil, transcript: ItemDetail.Transcript? = nil) {
            self.video = video
            self.file = file
            self.number = number
            self.transcript = transcript
        }
    }
}
