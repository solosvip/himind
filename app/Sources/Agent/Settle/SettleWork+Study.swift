import Foundation

extension SettleWork {
    /// 写一页最上面那几样：「结论」「常见误解」、每节收着时的一句（知识库第 35 张）
    func top(_ topic: String) async throws {
        let page: TopQuestion.Page
        do { page = try await library.pageForTop(topic) } catch let rejection as Rejection where rejection.status == 404 { throw Later() }
        let written = try await Topper(ask: ask).write(TopQuestion(page, today: LocalTime.day(library.now(), library.timeZone)))
        if !written.troubles.isEmpty { AgentLog.write("沉淀：\(topic) 最上面没收下的几样：\(written.troubles.joined(separator: "；"))") }
        try Task.checkCancellation()
        let kept: Library.KeptTop
        do { kept = try await library.finishTop(written, asked: page) } catch let rejection as Rejection {
            AgentLog.write("沉淀：\(topic) 写好的结论没存进去：\(rejection.message)")
            throw Missed(why: "正文未能保存")
        }
        if kept == .moved { throw Later() }
        guard written.failed.isEmpty else {
            throw Missed(why: written.failed.map { "「\($0)」" }.joined() + "未通过核对", unsure: written.steps.isEmpty)
        }
        if kept == .refused { throw Missed(why: "部分正文未能保存") }
    }

    /// 用户在页上改过一行：整句和别的页上的短句，跟着改成一样的意思
    func reword(_ claim: String) async throws {
        guard let row = try await library.rowToReword(claim) else { return }
        guard let result = try await Rewording(ask: ask).write(row) else { throw Missed(why: "改写未通过核对", unsure: true) }
        if !result.troubles.isEmpty { AgentLog.write("沉淀：\(claim) 跟着改的几句没收下：\(result.troubles.joined(separator: "；"))") }
        try Task.checkCancellation()
        if try await !library.finishReword(row, result) { throw Later() }
    }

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
