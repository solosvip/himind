import Foundation

extension SettleWork {
    /// 读一份收藏，写进知识树（知识库第 15 张）
    func study(_ one: Library.ToStudy, _ finder: KnowledgeFinder, _ pictures: any PictureReading) async throws {
        let unseen = try await ExtractPictures(library: library, reader: pictures).read(one.item) { !Task.isCancelled }
        guard let unseen else { throw CancellationError() }
        let source: Library.StudySource
        do { source = try await library.studySource(one.item) } catch let rejection as Rejection { throw Missed(why: rejection.message) }
        // 没有字的图片、只有一段提示词的：没什么可记，不问
        guard source.hasWords else { return try await library.skipStudy(one) }
        let read: Student.Read
        do { read = try await Student(library: library, finder: finder, ask: ask).read(source) } catch let failure as Student.Failure {
            AgentLog.write("读收藏：\(one.what) \(failure)")
            throw Missed(why: "无法识别 AI 的回复", unsure: true)
        }
        try Task.checkCancellation()
        try await library.finishStudy(one, read, from: source, unseen: unseen)
    }
}
