import Foundation

// GitHub 首页要的几样（GitHub这条线第 11 张）：输入框里说大白话找，是在窗口里对着每个项目的介绍、标签、话题比的，所以一次把它们都交给窗口。
// 项目的名字、作者、封面、分类跟着列表那一条（/v1/items）来，这里只给列表里没有的；写介绍写到哪了、哪几个是刚收进来的也在这里。
// 网页经外框转过来，后台只收不带 Origin 的。网页那边照同一份写（web/src/bridge/lib/projectHomeProtocol.ts），样例在 app/Tests/Samples/WindowMessages.json。
public enum ProjectHomeAPI {
    /// GET 全部项目，回 Reply；?ids=1,2 只要这几个（有几个变了时），废纸篓里的、没有的不回
    public static let projects = "/v1/github/projects"
    /// POST 刚收进来的都看过了，不再单独摆在最上面：正文 {}，回 {"ok":true}
    public static let shelve = "/v1/github/projects/shelve"
    /// GET 有哪些标签可以挑（第 13 张，自己改标签时），回 Tags
    public static let tags = "/v1/github/tags"
    public static let paths: Set<String> = [projects, shelve, tags]

    public struct Tags: Codable, Sendable, Equatable {
        /// 用途标签：标签表里的都在，没用上的也列；用得多的在前
        public var usage: [Tag]
        /// 技术标签：眼下用着的
        public var tech: [Tag]

        public init(usage: [Tag], tech: [Tag]) {
            self.usage = usage
            self.tech = tech
        }
    }

    public struct Tag: Codable, Sendable, Equatable {
        public var name: String
        /// 几个项目用着
        public var count: Int

        public init(name: String, count: Int) {
            self.name = name
            self.count = count
        }
    }

    public struct Reply: Codable, Sendable, Equatable {
        public var projects: [Project]

        public init(projects: [Project]) { self.projects = projects }
    }

    public struct Project: Codable, Sendable, Equatable {
        public var id: Int64
        /// GitHub 上的原简介；没写的不带
        public var description: String?
        public var topics: [String]
        public var license: String?
        /// 中文介绍；还没有的不带
        public var intro: ProjectIntro?
        /// 介绍写到哪了；写好了的不带
        public var state: SavedArticle.Project.IntroState?
        /// 刚收进来、还没看过的
        public var fresh: Bool

        public init(id: Int64, description: String? = nil, topics: [String] = [], license: String? = nil, intro: ProjectIntro? = nil,
                    state: SavedArticle.Project.IntroState? = nil, fresh: Bool = false) {
            self.id = id
            self.description = description
            self.topics = topics
            self.license = license
            self.intro = intro
            self.state = state
            self.fresh = fresh
        }
    }
}
