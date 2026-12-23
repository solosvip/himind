import Foundation
import Shared

// 一条收藏里翻过的推文（第 1 段第 23 张工单）：存在收藏文件夹里隐藏的 .译文.json，推文编号 → 中文（ItemDetail.Translation）。
// 只记翻过的。原文在 .原始数据.json 里不动：「显示原文」照它，原帖删了也看得到。
// 用的时候只认对话里还在的推文：删掉的评论留着它的译文也不碍事，不写进 内容.md、不进搜索。
// 文件跟着收藏文件夹走（改名、挪资料库都一起），所以存相对的东西，不存路径。
struct Translations: Sendable, Equatable {
    static let file = ".译文.json"
    static let none = Translations()

    var byPost: [String: ItemDetail.Translation] = [:]

    subscript(id: String) -> ItemDetail.Translation? { byPost[id] }

    var isEmpty: Bool { byPost.isEmpty }

    /// 文件夹里存着的；没有这个文件是空的。读不懂（手改坏了）当没翻过，不拦着打开、收件。
    /// 以前把外文当译文存下的那种（Untranslated）也当没翻过，再点「翻译」就重翻
    static func read(in folder: URL) -> Translations {
        let url = folder.appending(path: file)
        guard let data = try? Data(contentsOf: url),
              let byPost = try? JSONDecoder().decode([String: ItemDetail.Translation].self, from: data) else { return .none }
        return Translations(byPost: byPost.filter { _, saved in
            let article = saved.article.map { [$0.title] + $0.blocks.compactMap { $0 } } ?? []
            return !Untranslated.isForeignSaved([saved.text] + article)
        })
    }

    /// 整份写回（先写临时文件再换上，写到一半断电也不会只剩半份）
    func write(to folder: URL) throws {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        try encoder.encode(byPost).write(to: folder.appending(path: Self.file), options: .atomic)
    }

    /// 这回翻好的盖上去（同一条翻第二回以新的为准）
    func merging(_ more: [String: ItemDetail.Translation]) -> Translations {
        Translations(byPost: byPost.merging(more) { $1 })
    }
}
