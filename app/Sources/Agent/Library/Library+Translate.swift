import Foundation
import Shared

// 翻译（TranslateAPI，第 1 段第 23 张工单）分两步，TranslateRoutes 在中间问模型：
// 1. translationPieces：这一回要交给模型的几段（来源的适配器挑：外文、有字的那几条，SourceAdapter.translationUnits；翻过的跳过）。
// 2. saveTranslation：模型回来的交回来存。两步中间不占着资料库（模型要想好几秒，这时收件、打开别的照常）；
//    交回来时照这时的原始数据重新对一遍（中间重新抓取过也对得上），一条的几段收齐了才算它翻好。
//    存进收藏文件夹的 .译文.json，重写 内容.md（末尾「译文」一节），列表那一行和要搜的字跟着变，推送「这条变了」；回重算好的详情。
// 翻的时候一段段记草稿（Library+TranslationDrafts），详情当场照它画；没翻完就停下的（leaveTranslation）已经翻好的整条先存，
// 剩下的留在草稿里，再点只交没翻的。
// 推文以外，Reddit 的帖子和评论（Reddit这条线第 02 张）、YouTube 的标题简介和评论（YouTube这条线第 03 张）、网页的标题和正文（网页这条线第 06 张，
// WebTranslation，按段存、按段对）也能翻；别的来源说「暂不支持」。
// 几条评论一回翻（part 是 comments:编号,编号，评论区的「全部翻译」，Reddit这条线第 09 张）：每条照它单独点「翻译」那样分，
// 合在一起交给模型；中间被删了的那条跳过，不让一组都没翻成。
extension Library {
    func translationPieces(_ request: TranslateAPI.Request) throws -> [Translator.Piece] {
        let item = try translatable(request.id)
        let drafts = translationDrafts(request.id, in: item.folder)
        return try units(item, part: request.part).filter { item.translations[$0.id] == nil }.flatMap(\.pieces).filter { drafts[$0.text] == nil }
    }

    func saveTranslation(_ request: TranslateAPI.Request, _ texts: [String: String]) throws -> ItemDetail.Detail {
        let saved = Result { try commitTranslation(request, texts, whole: true) }
        endTranslating(request.id, part: request.part, saved: (try? saved.get()) ?? [])
        _ = try saved.get()
        guard let detail = try detail(request.id) else { throw Self.gone }
        return detail
    }

    /// 没翻完就停下了（模型那边没成）：翻好的整条先存，翻到一半的留在草稿里
    func leaveTranslation(_ request: TranslateAPI.Request) {
        let saved = (try? commitTranslation(request, [:], whole: false)) ?? []
        endTranslating(request.id, part: request.part, saved: saved)
        changes.record([request.id], content: false)
    }

    /// 收齐了的几条存进正式的；回存进去的那几段原文
    private func commitTranslation(_ request: TranslateAPI.Request, _ texts: [String: String], whole: Bool) throws -> [String] {
        let item = try translatable(request.id)
        let drafts = translationDrafts(request.id, in: item.folder)
        var more: [String: ItemDetail.Translation] = [:]
        var used: [String] = []
        for unit in try units(item, part: request.part) where whole || !unit.fragment {
            let fresh = unit.pieces.contains { texts[$0.id] != nil }
            guard fresh || item.translations[unit.id] == nil, let one = unit.assemble(drafts.filling(unit.pieces, known: texts)) else { continue }
            more[unit.id] = one
            used += unit.pieces.map(\.text)
        }
        if !more.isEmpty {
            try item.translations.merging(more).write(to: item.folder)
            let contents = try write(item.source, item.raw, saved: item.savedAt, to: item.folder, item: request.id,
                                     rule: .init(download: try downloadsMedia(item.source)))
            try database.annotated(item: request.id, contents: contents, at: now())
            changes.record([request.id])
            // 从它里面整理出来的合集叫它的题目
            let renamed = try database.prompts.renameBundles(of: request.id)
            if !renamed.isEmpty { changes.recordPrompts(renamed) }
            queueSemantic([request.id])
        }
        return used
    }

    private struct Translating {
        let source: Source
        let folder: URL
        let savedAt: Date
        let raw: JSONValue
        let translations: Translations
    }

    private static let gone = Rejection(status: 404, message: "此收藏不存在，可能已被删除")

    /// 这一回的几个翻译单元：一条评论、main 照来源的适配器分；几条评论一回的，每条各自分了接起来（同一个单元不出两回）
    private func units(_ item: Translating, part: String) throws -> [TranslationUnit] {
        guard let ids = TranslateAPI.Request.commentIds(in: part) else { return try item.source.adapter.translationUnits(in: item.raw, part: part) }
        var seen: Set<String> = []
        return ids.flatMap { id in (try? item.source.adapter.translationUnits(in: item.raw, part: id)) ?? [] }.filter { seen.insert($0.id).inserted }
    }

    private func translatable(_ id: Int64) throws -> Translating {
        guard let item = try database.detailItem(id) else { throw Self.gone }
        guard !item.needsCompletion else { throw Rejection(status: 409, message: "此收藏仅保存了链接，尚未获取内容，无法翻译") }
        guard let source = self.source(item.source) else { throw Rejection(status: 400, message: "此来源暂不支持翻译") }
        let folder = root.appending(path: item.folder, directoryHint: .isDirectory)
        guard let raw = try existingRawData(in: folder) else {
            throw Rejection(status: 409, message: "此收藏的原始数据已不在文件夹中，无法翻译")
        }
        return Translating(source: source, folder: folder, savedAt: item.savedAt, raw: raw, translations: Translations.read(in: folder))
    }
}
