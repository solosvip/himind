import Foundation
import Shared

/// 翻译时的一条（推特这条线第 09 张那一套，第 1 段第 23 张工单）：一条推文、一篇帖子、一条评论。
/// 各来源的适配器（SourceAdapter.translationUnits）挑出这一回要翻哪几条、每条拆成哪几段交给模型、收回来怎么拼成译文；
/// 资料库只管跳过翻过的、存 .译文.json（按 id）、重写 内容.md，不管是哪个平台。
struct TranslationUnit: Sendable {
    /// 推文、帖子、评论的编号（.译文.json 里按它存，详情照它对）
    let id: String
    /// 交给模型的几段（编号在这一回里不重）
    let pieces: [Translator.Piece]
    /// 收回来的几段拼成这一条的译文；这条要的段有一段没收回来就是 nil（不存半条）
    let assemble: @Sendable ([String: String]) -> ItemDetail.Translation?
    /// 是一整篇里的一段（网页、说明书按段存）：整篇翻完才存进正式的；别的一条就是一条，翻完一条能先存一条
    var fragment = false
}
