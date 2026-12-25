import Foundation

// GitHub 项目的用途标签表和待确认的建议（GitHub这条线第 15 张）：AI 写介绍时只从表里挑，想用表里没有的标签、想开新分类先列在这里，用户同意了才加。
// 技术标签（Python、React 这类）不归表管，照旧由 AI 写。
// 网页经外框转过来，后台只收不带 Origin 的。网页那边照同一份写（web/src/bridge/lib/projectTagsProtocol.ts），样例在 app/Tests/Samples/WindowMessages.json。
public enum ProjectTagsAPI {
    /// GET 标签表、眼下用着的技术标签、待确认的建议，回 Tags
    public static let list = "/v1/github/tags"
    /// POST 改一样：正文 Change，回 Changed，带撤销编号。写得不对 400，标签、建议已经没有了 404，重名 409
    public static let change = "/v1/github/tags/change"
    public static let paths: Set<String> = [list, change]

    /// 一个标签最多几个字、说明最多几个字、一个项目最多贴几个用途标签
    public static let maxName = 20, maxNote = 200, perProject = 4

    public struct Tags: Codable, Sendable, Equatable {
        /// 用途标签：标签表里的都在，没用上的也列；用得多的在前
        public var usage: [Tag]
        /// 技术标签：眼下用着的
        public var tech: [Tag]
        /// 待确认的，先提的在前
        public var proposals: [Proposal]

        public init(usage: [Tag], tech: [Tag], proposals: [Proposal] = []) {
            self.usage = usage
            self.tech = tech
            self.proposals = proposals
        }
    }

    public struct Tag: Codable, Sendable, Equatable {
        public var name: String
        /// 几个项目用着
        public var count: Int
        /// 写给 AI 的说明：什么样的项目贴它；没写的不带
        public var note: String?

        public init(name: String, count: Int, note: String? = nil) {
            self.name = name
            self.count = count
            self.note = note
        }
    }

    public struct Proposal: Codable, Sendable, Equatable {
        public enum Kind: String, Codable, Sendable { case tag, category }

        public var id: Int64
        public var kind: Kind
        public var name: String
        /// 是哪几个项目提的
        public var projects: [Project]

        public init(id: Int64, kind: Kind, name: String, projects: [Project]) {
            self.id = id
            self.kind = kind
            self.name = name
            self.projects = projects
        }
    }

    public struct Project: Codable, Sendable, Equatable {
        public var id: Int64
        public var name: String

        public init(id: Int64, name: String) {
            self.id = id
            self.name = name
        }
    }

    public struct Change: Codable, Sendable, Equatable {
        /// add 新标签 name（可带 note）；edit 改 name 的名字（to）、说明（note），没写的不动；merge 把 names 合成 to（to 可以是其中一个，也可以是新名字）；
        /// delete 删掉 name，项目上的一起去掉；accept 同意一条建议（proposal）；fold 改用已有的标签（to）或分类（category）；ignore 忽略，以后不再提
        public enum Action: String, Codable, Sendable { case add, edit, merge, delete, accept, fold, ignore }

        public var action: Action
        public var name: String?
        public var names: [String]?
        public var to: String?
        public var note: String?
        public var proposal: Int64?
        public var category: Int64?

        public init(_ action: Action, name: String? = nil, names: [String]? = nil, to: String? = nil, note: String? = nil, proposal: Int64? = nil,
                    category: Int64? = nil) {
            self.action = action
            self.name = name
            self.names = names
            self.to = to
            self.note = note
            self.proposal = proposal
            self.category = category
        }
    }

    public struct Changed: Codable, Sendable, Equatable {
        public var tags: Tags
        /// 几个项目跟着变了
        public var projects: Int
        /// 提过它、但标签已经满了没加上的有几个；没有不写
        public var full: Int?

        public init(tags: Tags, projects: Int, full: Int? = nil) {
            self.tags = tags
            self.projects = projects
            self.full = full
        }
    }
}
