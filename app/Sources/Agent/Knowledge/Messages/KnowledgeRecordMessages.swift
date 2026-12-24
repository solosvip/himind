import Foundation

// 待归类和最近更新（样例 waiting、recent）。
extension Knowledge {
    /// 待归类：放不准的先放着，讲同一件事的几句放一格，可以来自几条收藏
    struct Waiting: Codable, Sendable, Equatable {
        struct EntryRef: Codable, Sendable, Equatable {
            var id: String
            var title: String
        }

        /// 格子里的一句，和它从哪来
        typealias Sentence = Joined<Said, Source>

        struct Source: Codable, Sendable, Equatable {
            var entry: EntryRef
            /// 哪条收藏（Item.key，这一格的 sources 里有）
            var item: String
        }

        /// 像树上哪一处。是主题的，能直接归进去；是主干、分支的，只说明大概在哪一带，那儿还没有讲这件事的主题
        typealias Near = Joined<Place, Layer>

        struct Layer: Codable, Sendable, Equatable {
            var kind: Level
        }

        struct Row: Codable, Sendable, Equatable {
            var id: String
            /// 这件事先叫什么
            var name: String
            /// 为什么先放着，还差什么
            var why: String
            /// 最近一次放进来是什么时候
            var addedAt: Date
            var sources: [Item]
            var claims: [Sentence]
            /// 像树上哪几处
            var near: [Near]
            /// 在等哪根想添的主干（trunks 里有）
            var trunk: String?
        }

        /// AI 想添的一根主干，等用户点头：点一次，等着它的几格一起放回去重新归
        struct Proposal: Codable, Sendable, Equatable {
            var id: String
            var name: String
            var takes: String
            var excludes: String
            var why: String
            /// 几格在等它
            var rows: Int
            var addedAt: Date
        }

        /// 一共几格
        var total: Int
        var offset: Int
        /// 想添的主干，全给
        var trunks: [Proposal]
        var rows: [Row]
    }

    struct Recent: Codable, Sendable, Equatable {
        /// 做了哪一样
        enum Did: String, Codable, Sendable, CaseIterable {
            case newTopic = "new_topic", add, support, correct, dispute, rename, edit, move, merge, divide, remove
        }

        struct Step: Codable, Sendable, Equatable {
            var what: Did
            var topic: Place
            var text: String
        }

        struct Row: Codable, Sendable, Equatable {
            /// settle 沉淀；edit 用户改的
            enum Kind: String, Codable, Sendable { case settle, edit }

            var id: String
            var at: Date
            var by: Hand
            var kind: Kind
            var item: Item?
            var entry: Waiting.EntryRef?
            var canUndo: Bool
            var undoneAt: Date?
            var did: [Step]
        }

        var total: Int
        var offset: Int
        var rows: [Row]
    }
}
