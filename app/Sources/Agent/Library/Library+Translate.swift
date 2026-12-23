import Foundation
import Shared

// 翻译（TranslateAPI，第 1 段第 23 张工单）分两步，TranslateRoutes 在中间问模型：
// 1. translationPieces：这一回要交给模型的几段（来源的适配器挑：外文、有字的那几条，SourceAdapter.translationUnits；翻过的跳过）。
// 2. saveTranslation：模型回来的交回来存。两步中间不占着资料库（模型要想好几秒，这时收件、打开别的照常）；
//    交回来时照这时的原始数据重新对一遍（中间重新抓取过也对得上），一条的几段收齐了才算它翻好。
//    存进收藏文件夹的 .译文.json，重写 内容.md（末尾「译文」一节），列表那一行和要搜的字跟着变，推送「这条变了」；回重算好的详情。
// 推文以外，Reddit 的帖子和评论（Reddit这条线第 02 张）、YouTube 的标题简介和评论（YouTube这条线第 03 张）、网页的标题和正文（网页这条线第 06 张，
// WebTranslation，按段存、按段对）也能翻；别的来源说「暂不支持」。
// 几条评论一回翻（part 是 comments:编号,编号，评论区的「全部翻译」，Reddit这条线第 09 张）：每条照它单独点「翻译」那样分，
// 合在一起交给模型；中间被删了的那条跳过，不让一组都没翻成。
extension Library {
    func translationPieces(_ request: TranslateAPI.Request) throws -> [Translator.Piece] {
        let item = try translatable(request.id)
        return try units(item, part: request.part).filter { item.translations[$0.id] == nil }.flatMap(\.pieces)
    }

    func saveTranslation(_ request: TranslateAPI.Request, _ texts: [String: String]) throws -> ItemDetail.Detail {
        let item = try translatable(request.id)
        var more: [String: ItemDetail.Translation] = [:]
        for unit in try units(item, part: request.part) {
            if let one = unit.assemble(texts) { more[unit.id] = one }
        }
        if !more.isEmpty {
            try item.translations.merging(more).write(to: item.folder)
            let contents = try write(item.source, item.raw, saved: item.savedAt, to: item.folder, item: request.id,
                                     rule: .init(download: try downloadsMedia(item.source)))
            try database.annotated(item: request.id, contents: contents, at: now())
            changes.record([request.id])
            queueSemantic([request.id])
        }
        guard let detail = try detail(request.id) else { throw Self.gone }
        return detail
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
