import Foundation
import Shared

// 他叫助手把收藏存到知识库（知识库第 42 张）：单子上写哪几条、补进哪一页，做的和窗口里点「存到知识库」是同一件事。
extension AssistantOrder {
    struct Keeping: Equatable, Sendable {
        /// 收藏的编号：来源/平台编号
        var keys: [String]
        /// 补进已经有的哪一页：编号或者名字
        var into: String?
    }

    /// 规矩里教它怎么写的那一段
    static let keepGuide = """
        他叫你把收藏存到知识库、整理成一页、补进知识库的哪一页，回：{"do":[{"keep":["x/123"]}]}
        - keep 写收藏的编号：他正看着的、选中的就是那几条；几条讲同一件事的写在一起，最多 \(AssistantKeepAPI.mostItems) 条。补进已经有的一页，加 "into" 写那一页的编号或者名字。
        - himind 会读它、翻他有关的收藏和知识库里已经有的那一页，先跟他聊怎么写，聊定了才写进去。不用先 read，也不用先问他要写什么；这一回别的都不用写。
        """

    static func keeping(_ one: JSONValue) throws(Unfit) -> Keeping {
        var had: Set<String> = []
        let all = (one["keep"].array ?? [one["keep"]]).compactMap { $0.string?.trimmingCharacters(in: .whitespaces) }
        let keys = all.filter { had.insert($0).inserted }
        guard !keys.isEmpty, keys.allSatisfy({ $0.contains("/") }) else { throw Unfit(why: "keep 要写收藏的编号，像 x/123；没有编号的先 search") }
        guard keys.count <= AssistantKeepAPI.mostItems else { throw Unfit(why: "一回最多整理 \(AssistantKeepAPI.mostItems) 条") }
        return .init(keys: keys, into: one["into"].string?.trimmingCharacters(in: .whitespaces).orNil)
    }

    /// 他说的是要存进知识库：弱的模型想不起来有这一样，读完就去总结
    static func asksKeeping(_ said: String) -> Bool {
        said.contains(/(?:存|放|收|写|加|补|整理|沉淀)[^，。？?]{0,8}知识库/) && !said.contains(/吗|没有|[？?]|自动/)
    }
}
