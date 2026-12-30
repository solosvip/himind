import Foundation
import Shared

// 翻译一段段显示：翻的时候一段段记草稿、翻完收进正式的，正文、评论（Library+Translate）和视频的文字稿（Library+Transcribe）都走这里。
// part 是这一回翻的哪些：TranslateAPI.Request 的 part，文字稿是那个视频的地址。
extension Library {
    /// 这一条的草稿：正在翻的照手上的，没在翻的照文件夹里存着的
    func translationDrafts(_ item: Int64, in folder: URL) -> TranslationDrafts { desk.drafts(item) ?? .read(in: folder) }

    func beginTranslating(_ item: Int64, part: String) throws {
        guard let folder = try draftFolder(item) else { return }
        desk.open(item, part, stored: TranslationDrafts.read(in: folder).texts)
        changes.record([item], content: false)
    }

    /// 又翻好了几段：手上的草稿写进文件夹，叫开着这一条的窗口再要一回详情（已经翻完关掉的不算，那时已经说过）
    func tellTranslating(_ item: Int64) {
        desk.told(item)
        guard let drafts = desk.drafts(item), let folder = try? draftFolder(item) else { return }
        store(drafts, item, in: folder)
        changes.record([item], content: false)
    }

    /// 这一回翻完了、停了：saved 那几段已经存进正式的，剩下的草稿留着
    func endTranslating(_ item: Int64, part: String, saved originals: [String] = []) {
        guard let folder = try? draftFolder(item) else { return desk.close(item, part) }
        desk.drop(item, originals)
        var drafts = translationDrafts(item, in: folder)
        let before = drafts.texts.count
        for original in originals { drafts.texts[TranslationDrafts.key(original)] = nil }
        if desk.drafts(item) != nil || drafts.texts.count != before { store(drafts, item, in: folder) }
        desk.close(item, part)
    }

    private func store(_ drafts: TranslationDrafts, _ item: Int64, in folder: URL) {
        do { try drafts.write(to: folder) } catch { AgentLog.write("第 \(item) 条翻到一半的没存下来：\(error)") }
    }

    private func draftFolder(_ item: Int64) throws -> URL? {
        try database.detailItem(item).map { root.appending(path: $0.folder, directoryHint: .isDirectory) }
    }
}

extension Translator {
    /// 翻这一回、存下，回重算好的详情。没成的抛 AIClient.Failure，翻好的几段留着
    func carry(_ asked: TranslateAPI.Request, _ pieces: [Piece], in library: Library, with asker: any AIAsker) async throws -> ItemDetail.Detail {
        switch await translate(pieces, of: asked.id, part: asked.part, in: library, with: asker) {
        case .success(let texts): return try await library.saveTranslation(asked, texts)
        case .failure(let failure):
            await library.leaveTranslation(asked)
            throw failure
        }
    }

    /// 翻一条收藏的几段：翻好一段记一段，详情当场看得到。之后不管成没成都要叫资料库收尾（saveTranslation、leaveTranslation 那几个）
    func translate(_ pieces: [Piece], of item: Int64, part: String, in library: Library,
                   with asker: any AIAsker) async -> Result<[String: String], AIClient.Failure> {
        do { try await library.beginTranslating(item, part: part) } catch { return .failure(.init(message: "无法准备要翻译的内容", reach: .thisOne)) }
        let desk = library.desk
        let already = desk.drafts(item)?.texts.values.reduce(0) { $0 + ChineseText.tally($1.unicodeScalars).han } ?? 0
        return await translate(pieces, with: asker, already: already) { piece, text in
            guard let wait = desk.keep(item, original: piece.text, text) else { return }
            Task {
                try? await Task.sleep(for: wait)
                await library.tellTranslating(item)
            }
        }
    }
}
