import Foundation
import Shared

/// 把一条外文提示词翻成中文存下（提示词第 08 张），用「外文翻译」选的模型：新存的自己翻（AutoTranslator），还没翻到的用户点「中文」当场翻。
/// 怎么问模型在 PromptTranslation。
/// - 同一条正翻着又点的，等同一回；窗口关了也接着翻完。
/// - 没翻完就停下的，翻好的几截留在手上，再点只翻剩下的；后台重开就没有了。
actor PromptTranslator {
    private struct Work {
        let source: PromptAPI.Prompt
        let translation: PromptTranslation

        init(_ source: PromptAPI.Prompt) {
            self.source = source
            translation = .init(source.text, slots: source.slots, segments: source.segments)
        }
    }

    private let library: Library
    private let models: AIModelBook
    private var works: [Int64: Work] = [:]
    private var running: [Int64: Task<Void, any Error>] = [:]

    init(library: Library, models: AIModelBook) {
        self.library = library
        self.models = models
    }

    /// 用户点的：翻好、存下了才回；已经有中文的直接回
    func translate(_ id: Int64) async throws -> MarkAPI.Marked {
        let asker = try await models.asker(for: .translate)
        guard try await library.promptToTranslate(id).chinese == nil else { return .init(changed: []) }
        guard let asker else { throw Rejection(status: TranslateAPI.noModelStatus, message: TranslateAPI.noModel) }
        do { try await run(id, with: asker) } catch let failure as AIClient.Failure { throw Rejection(status: 502, message: failure.message) }
        await library.translatedByHand(.prompt(id))
        return .init(changed: [id])
    }

    /// 翻好、存下；没问通的抛 AIClient.Failure
    func run(_ id: Int64, with asker: any AIAsker) async throws {
        let source = try await library.promptToTranslate(id)
        guard source.chinese == nil else { return }
        if running[id] == nil {
            let work = works[id].flatMap { Self.same($0.source, source) ? $0 : nil } ?? Work(source)
            works[id] = work
            running[id] = Task {
                defer { running[id] = nil }
                let chinese = try await work.translation.run(with: asker)
                try Task.checkCancellation()
                try await library.keepPromptChinese(chinese, of: work.source)
                works[id] = nil
            }
        }
        try await running[id]?.value
    }

    /// 这条不翻了
    func drop(_ id: Int64) { running[id]?.cancel() }

    /// 翻到几成；没在翻的是 nil
    func progress(of id: Int64) -> PromptAPI.Translating? { running[id] == nil ? nil : works[id].map { .init(percent: $0.translation.percent) } }

    func stop() async {
        let all = running.values
        all.forEach { $0.cancel() }
        for task in all { _ = await task.result }
    }

    /// 还是翻的那时候的字，可替换处、时间段也没变
    static func same(_ one: PromptAPI.Prompt, _ other: PromptAPI.Prompt) -> Bool {
        one.text == other.text && one.slots == other.slots && one.segments == other.segments
    }
}

extension Library {
    fileprivate func promptToTranslate(_ id: Int64) throws -> PromptAPI.Prompt {
        guard let one = try database.prompts.list(only: [id]).first else { throw Rejection(status: 404, message: "找不到这条提示词，可能已被删除") }
        guard one.foreign == true else { throw Rejection(status: 409, message: "这条提示词的原文就是中文") }
        return one
    }

    /// 翻的时候原文换了（重新整理过）、删掉了的不存
    fileprivate func keepPromptChinese(_ chinese: PromptAPI.Chinese, of source: PromptAPI.Prompt) throws {
        guard let now = try database.prompts.list(only: [source.id]).first else { throw Rejection(status: 404, message: "找不到这条提示词，可能已被删除") }
        guard PromptTranslator.same(now, source) else { throw Rejection(status: 409, message: "这条提示词的原文已更新，请重新翻译") }
        try database.prompts.setChinese(chinese, of: source.id)
        do { try writePromptFile(source.id) } catch { AgentLog.write("提示词：第 \(source.id) 条的译文没写进 \(Self.promptFile)：\(error)") }
        changes.recordPrompts([source.id])
    }
}
