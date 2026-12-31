import Foundation
import Shared

// 他叫它改，它只说了「改好了」「要我改吗」，单子却没交（助手第 08 张，弱一点的模型常犯）：什么都没变，他会当成已经改了。
// 这一句里一样都没改过的，提一句，让它再来一回；提过一回还是答话，就照它说的给他。
extension AssistantOrder {
    static let unmadeTold = """
        〔himind：这一句里你还没有交过单子，什么都没有改。他叫你改的，现在就回单子，别先问他要不要改。\
        那一句和原文一样、他又没说该是什么的，或者他没叫你改的，把答话再写一遍，别说成已经改了。〕
        """

    /// 他叫它把网页存下来，它只搜了、读了，或者反过来问要不要存：提一句
    static func unsavedTold(_ page: String?) -> String {
        """
        〔himind：他叫你存下来，你还没有存。要存的写 {"do":[{"act":"存链接","url":"\(page ?? "w12")"}]}，换成你挑中的那一页的编号或者网址；他不是这个意思的，把刚才的答话原样再写一遍，不提这件事。〕
        """
    }

    /// 他话里有没有叫它存：「存一下」「也存了」「收藏起来」。问存过没有的不算
    static func asksSaving(_ said: String) -> Bool {
        !said.contains(/存(?:过|没存|了没|了吗|了几|了多少)/)
            && said.contains(/存(?:一下|下|起来|进|到|了|着|这|那|上|$)|(?:收藏|收)(?:一下|下来|起来)|(?:存|收藏)\s*https?:/)
    }

    /// 听着像改过了，或者停下来问他要不要改
    static func soundsMade(_ answer: String) -> Bool {
        answer.contains(/(?:改|挪|并|删|标|撤)好了/)
            || answer.contains(/已经?(?:按|照|把|将|帮|替)?[^，。；\n]{0,16}?(?:改|挪|并|删|标|撤|移)(?:成|到|进|掉|为|短|回|了)/)
            || answer.contains(/我(?:把|将)[^。\n]{0,40}?(?:改|挪|并|删|标)(?:成|到|进|掉|为|短|好|了)/)
            || answer.contains(/要我[^。\n]{0,30}?(?:改|挪|并|删|标|写成)[^。\n]{0,16}?(?:吗|？|\?|说一声|告诉我)/)
            || answer.contains(/确认(?:一下)?[^。\n]{0,6}我就|要(?:改|挪|并|删)的是/)
    }
}

extension AssistantOrder.Step {
    /// 动了东西的：改、撤、替他点。找、读、列、只看一眼的不算
    var isEdit: Bool {
        switch self {
        case .search, .web, .read, .tree, .list, .categories, .how, .go: false
        case .act(let one): Deeds.named(one["act"].string ?? "").map { $0.weight != .look } ?? false
        case .change, .category, .undo, .claims, .page, .prompts, .back: true
        }
    }
}
