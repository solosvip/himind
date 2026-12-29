import CoreGraphics
import Foundation
import Shared

/// 配图那件活（提示词第 12 张）：一篇里的几条提示词，各在这篇的图里找画着它的那张，拼图切开只取自己那一格。看图用电脑里装着的模型，不花钱、不发到外面。
/// - 整理好一篇就配（PromptGatherer 拷图以前叫 match）；看图模型没开、在忙，先照先后配，等它开了、闲了再看着图配一遍。
/// - 图没下完的等下完；没配成的过一小时再来。
actor PromptMatcher {
    /// 第几版配法。改了配法、换了看图模型就加一，以前配过的会重配一遍（用户挑过的不动）
    static let version = 1

    struct Pace: Sendable {
        /// 看图模型在忙、图还在下、没配成，各隔多少秒再看
        var busy: TimeInterval = 60, coming: TimeInterval = 5, failed: TimeInterval = 3600
    }

    private let library: Library
    private let eyes: any PictureEyes
    private let pace: Pace
    private lazy var loop = StepLoop { [weak self] in await self?.step() ?? .rest(nil) }
    /// 正在配的
    private var working: Set<Int64> = []
    /// 没配成的，到什么时候再来
    private var again: [Int64: Date] = [:]

    init(library: Library, eyes: any PictureEyes, pace: Pace = Pace()) {
        self.library = library
        self.eyes = eyes
        self.pace = pace
    }

    func wake() async { await loop.wake() }
    func stop() async { await loop.stop() }
    /// 眼下能做的都做完（检查用）
    func idle() async { await loop.idle() }

    /// 刚整理好的一篇
    func match(_ item: Int64) async {
        guard (try? await library.downloadingPictures(of: item)) == false else { return }
        var seeing = await eyes.ready()
        if seeing { seeing = !(await eyes.busy()) }
        _ = await settle(item, seeing: seeing)
    }

    /// 以前没配过的，和上回没看着图配的
    private func step() async -> StepLoop.Next {
        do {
            let seeing = await eyes.ready(), now = Date()
            again = again.filter { $0.value > now }
            var wait = again.values.min().map { $0.timeIntervalSince(now) }
            for item in try await library.unmatchedPrompts(before: seeing ? Self.version : 0) where !working.contains(item) && again[item] == nil {
                guard !Task.isCancelled else { return .rest(nil) }
                guard try await !library.downloadingPictures(of: item) else {
                    wait = min(wait ?? pace.coming, pace.coming)
                    continue
                }
                if seeing, await eyes.busy() { return .rest(pace.busy) }
                let changed = await settle(item, seeing: seeing)
                await library.fillPrompts(changed)
                if !changed.isEmpty { await library.promptsMoved([], made: changed) }
                return .more
            }
            return .rest(wait)
        } catch {
            AgentLog.write("提示词配图出错，过一会儿再看：\(error)")
            return .rest(pace.failed)
        }
    }

    /// 配一篇，存下来；回哪几条换了图
    private func settle(_ item: Int64, seeing: Bool) async -> [Int64] {
        guard working.insert(item).inserted else { return [] }
        defer { working.remove(item) }
        do {
            let found = try await PromptPairing(try await library.promptScene(item)).pair(seeing ? eyes : nil)
            return try await library.keepPromptMatch(item, found.media, version: found.whole ? Self.version : 0)
        } catch {
            guard !Task.isCancelled else { return [] }
            AgentLog.write("提示词：第 \(item) 条收藏的图没配成：\(error)")
            again[item] = Date().addingTimeInterval(pace.failed)
        }
        // 看图没看成，先照先后配上
        guard seeing, let found = try? await PromptPairing(try await library.promptScene(item)).pair(nil) else { return [] }
        return (try? await library.keepPromptMatch(item, found.media, version: 0)) ?? []
    }
}
