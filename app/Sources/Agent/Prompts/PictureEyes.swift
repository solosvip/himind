import Foundation

/// 本机的看图模型（提示词第 12 张）：一段字、一张图都算成向量，挨得近就是像。图不发到外面。检查里换成假的
protocol PictureEyes: Sendable {
    /// 装好、开着
    func ready() async -> Bool
    /// 现在要用得排队
    func busy() async -> Bool
    /// 每段字、每张图各一段向量；读不出来的图是 nil
    func vectors(_ texts: [String], _ pictures: [URL]) async throws -> (texts: [[Float]], pictures: [[Float]?])
}

/// 就是本机下载的语义搜索那个模型（语义搜索选了接口的也用它）：按意思搜图用的也是它，问法照搜图的写
struct SemanticEyes: PictureEyes {
    let setup: SemanticSetup

    func ready() async -> Bool {
        guard await setup.localUsable() else { return false }
        return !(await setup.localNeedsUpdate())
    }

    func busy() async -> Bool { await setup.localWait() != nil }

    func vectors(_ texts: [String], _ pictures: [URL]) async throws -> (texts: [[Float]], pictures: [[Float]?]) {
        // 一篇算一件活，算到一半不给别的本地模型让位
        try await setup.localSession {
            let read = try await setup.localVectors(texts, instruction: SemanticSearch.imageInstruction)
            return (read, try await MediaVectors.inBatches(pictures) { try await setup.vectors(images: $0) })
        }
    }
}
