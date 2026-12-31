import Foundation

/// 助手改的知识库的一处（助手第 08 张）。一处就是知识库自己的一回（kb_turns）：撤是退那一回，再改一次是把退回的那一回再退掉。
/// 还算不算数只看那一回（EditRecords.rows）：他在「最近更新」里自己退过的，这里跟着算撤了。
struct KnownEdit: Codable, Equatable, Sendable {
    enum Did: String, Codable, Sendable {
        /// 一句说法：改字、改标记、挪到别的页、从一页拿掉
        case worded, marked, shifted, dropped
        /// 一页：改名、改简介、在树上挪、并进别的页、整页删掉、标星、去掉星、新开；passage 是整段的正文里换几个字
        case renamed, lined, moved, merged, removed, starred, unstarred, made, passage
    }

    /// 凭哪条收藏的哪句原话，回原文里核对过的
    struct Quote: Codable, Equatable, Sendable {
        let from: String, text: String
    }

    let did: Did
    /// 在哪一页、那会儿叫什么
    let topic: String, name: String
    /// 哪一句说法，或者哪一段正文
    var spot: String?
    /// 说的是哪一句的字（改标记、挪、拿掉的）；换几个字的写那一节叫什么
    var said: String?
    /// 原来的、现在的：字、标记、名字，或者在哪儿
    var from: String?, to: String?
    /// 挪到、并进哪一页
    var into: String?
    var quote: Quote?
    /// 原来那样是用户自己改的
    var mine = false
    /// 知识库的哪一回；空着的是每日检查列的，还没改过
    var turn = ""

    /// 退回时报「后来又改过」，说的是不是它
    var subject: String { spot ?? topic }
    /// 说的是同一样
    func isSame(_ other: KnownEdit) -> Bool { did == other.did && subject == other.subject }
}

/// 助手改的提示词的一处（助手第 08 张）
struct PromptEdit: Codable, Equatable, Sendable {
    enum Did: Codable, Equatable, Sendable {
        case titled(from: String, to: String)
        case moved(from: Shelf, to: Shelf)
        /// 哪天标的星、哪天放进废纸篓的；没标、不在里面是 nil
        case starred(from: String?, to: String?)
        case trashed(from: String?, to: String?)
    }

    struct Shelf: Codable, Equatable, Sendable {
        let kind: String, id: Int64, path: String
    }

    let id: Int64
    /// 那会儿叫什么
    let title: String
    var did: Did
    /// 原来那样是用户自己改的
    var mine = false

    /// 放进废纸篓
    var isTrashing: Bool { if case .trashed(nil, _?) = did { true } else { false } }
}

extension KnownEdit {
    static func clip(_ text: String?, _ most: Int = 120) -> String {
        let line = (text ?? "").split(whereSeparator: \.isNewline).joined(separator: " ")
        return line.count > most ? line.prefix(most - 1) + "…" : line
    }

    static func markName(_ raw: String?) -> String { raw.flatMap(Knowledge.Mark.init(rawValue:)).flatMap { KnowledgeEditing.marks[$0] } ?? "" }

    var summary: String {
        let page = "知识库「\(name)」", line = "「\(Self.clip(said))」"
        return switch did {
        case .worded: "\(page)里的一句改成「\(Self.clip(to))」，原来是「\(Self.clip(from))」"
        case .passage: "\(page)的「\(said ?? "")」里，「\(Self.clip(from))」改成「\(Self.clip(to))」"
        case .marked: "\(page)里的\(line)标成\(Self.markName(to))，原来是\(Self.markName(from))"
        case .shifted: "\(page)里的\(line)挪到「\(to ?? "")」"
        case .dropped: "\(page)里拿掉了\(line)"
        case .renamed: "\(page)改名为「\(to ?? "")」"
        case .lined: "\(page)的简介" + (to?.isEmpty == false ? "改成「\(Self.clip(to))」" : "删掉了")
        case .moved: "\(page)挪到「\(to ?? "")」"
        case .merged: "\(page)并进「\(to ?? "")」"
        case .removed: "删掉了\(page)这一页"
        case .starred: "\(page)标了星"
        case .unstarred: "\(page)去掉了星"
        case .made: "新开了\(page)这一页，放在「\(to ?? "")」"
        }
    }

    /// 只给助手看的：编号、凭的哪一句
    var notes: [String] {
        [spot.map { "编号 \($0)" }, quote.map { "凭 \($0.from)「\(Self.clip($0.text))」" }, mine ? "原来那样是用户自己改的" : nil].compactMap(\.self)
    }
}

extension PromptEdit {
    var summary: String {
        let name = "提示词「\(title)」"
        return switch did {
        case .titled(_, let to): "\(name)改名为「\(to)」"
        case .moved(let from, let to): "\(name)从「\(from.path)」挪到「\(to.path)」"
        case .starred(_, let to): to == nil ? "\(name)去掉了星" : "\(name)标了星"
        case .trashed(_, let to): to == nil ? "\(name)从废纸篓放回来" : "\(name)放进废纸篓"
        }
    }
}
