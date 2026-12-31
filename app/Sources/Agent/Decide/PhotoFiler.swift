import Foundation
import Shared

// 图片照画面自动归类那件活（图片页第 02 张）：图片的画面算好了、分类改过了、打开了开关，就把还尚未归类的判一遍（Library+PhotoFiling）。
// 用语义搜索的那个模型，在本机算；要算的只有分类的几句话，图的向量存图片时已经算好。
// - 叫一声先等一小会儿（calm）：刚建的分类常常接着改名、写说明，连着存的几张也一起判。
// - 图的向量是本机那个模型算的：语义搜索选了接口、不使用时没有，停着。
// - 不抢别的本地模型：排在它们后面；这一回没算成只记日志，下回有人叫再来。
actor PhotoFiler {
    /// 一批几张：判完一批告诉窗口一回
    static let batch = 100

    private let library: Library
    private let setup: SemanticSetup
    private let calm: Duration
    /// 算过的几句话，分类没改过的不再算
    private var known: [String: [Float]] = [:]
    private lazy var loop = StepLoop { [weak self] in await self?.step() ?? .rest(nil) }

    init(library: Library, setup: SemanticSetup, calm: Duration = .seconds(2)) {
        self.library = library
        self.setup = setup
        self.calm = calm
    }

    func wake() async { await loop.wake() }
    func stop() async { await loop.stop() }
    /// 等眼下能判的都判完（检查用）
    func idle() async { await loop.idle() }

    private func step() async -> StepLoop.Next {
        try? await Task.sleep(for: calm)
        guard !Task.isCancelled, await setup.seesPictures(), await setup.usable(), !(await setup.needsUpdate()) else { return .rest(nil) }
        do {
            guard let work = try await library.nextPhotos(most: Self.batch) else { return .rest(nil) }
            let asked = try await vectors(work.match.texts)
            let judged = work.photos.map { photo in
                (photo.item, work.match.chances { text in photo.vectors.map { Likeness.between($0, asked[text] ?? []) }.max() ?? 0 })
            }
            try await library.settlePhotos(work, Dictionary(uniqueKeysWithValues: judged))
            return .more
        } catch {
            if !Task.isCancelled { AgentLog.write("图片照画面归类：这一回没判成：\(error)") }
            return .rest(nil)
        }
    }

    private func vectors(_ texts: [String]) async throws -> [String: [Float]] {
        known = known.filter { texts.contains($0.key) }
        let missing = texts.filter { known[$0] == nil }
        if !missing.isEmpty {
            for (text, vector) in zip(missing, try await setup.vectors(missing, instruction: PhotoMatch.instruction)) { known[text] = vector }
        }
        return known
    }
}
