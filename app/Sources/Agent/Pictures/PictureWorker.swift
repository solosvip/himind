import Foundation

/// 照队伍一张一张认图里的字（图片文字第 01 张）：排着哪几条、认好了写到哪在 Library+Pictures，用哪种方式认是设置里选的（ChosenPictures）。
/// 一次只认一张：用户点的那张最多等手上这一张
actor PictureWorker {
    struct Pace: Sendable {
        /// 自己认的没认成，过多久整条再来；用完了不再自己试，等用户点
        static let retries: [TimeInterval] = [60, 600, 3600]
        var delays = retries
        /// 图还在下，隔多久看一眼
        var look: TimeInterval = 5
    }

    private let library: Library
    private let reader: any PictureReading
    private let fetcher: MediaFetcher
    private let pace: Pace
    private lazy var loop = StepLoop { [weak self] in await self?.next() ?? .rest(nil) }

    init(library: Library, reader: any PictureReading, fetcher: MediaFetcher, pace: Pace = .init()) {
        (self.library, self.reader, self.fetcher, self.pace) = (library, reader, fetcher, pace)
    }

    func wake() async { await loop.wake() }
    func stop() async { await loop.stop() }
    func idle() async { await loop.idle() }

    private func next() async -> StepLoop.Next {
        do {
            guard let work = try await library.nextPicture(look: pace.look) else { return .rest(try await library.pictureWait()) }
            do {
                let words = try await read(work)
                guard !Task.isCancelled else { return .rest(nil) }
                try await library.keepPicture(work, words)
            } catch {
                guard !Task.isCancelled else { return .rest(nil) }
                AgentLog.write("认图：第 \(work.item) 条的一张没认成：\(error)")
                try await library.missPicture(work, Self.plain(error), rest: Self.rests(error), retry: pace.delays)
            }
            return .more
        } catch {
            AgentLog.write("认图出错，过一会儿再看：\(error)")
            return .rest(600)
        }
    }

    private func read(_ work: Library.PictureWork) async throws -> String {
        switch work.at {
        case .file(let file): return try await reader.read(file)
        case .web(let address):
            let data = try await fetcher.picture(address, item: work.item), file = Scratch.path("认图")
            defer { try? FileManager.default.removeItem(at: file) }
            try data.write(to: file)
            return try await reader.read(file)
        }
    }

    /// 不是这一张图的事：所选的模型用不了、要等
    private static func rests(_ error: any Error) -> Bool {
        if let failure = error as? AIClient.Failure { return failure.reach == .everything || failure.waits != nil }
        return error is ChosenPictures.Off || error is ModelService.Failure
    }

    private static func plain(_ error: any Error) -> String {
        switch error {
        case let failure as AIClient.Failure: failure.plain
        case let failure as MediaFetcher.Failure: failure.description
        case let failure as ModelService.Failure: failure.description
        case let rejection as Rejection: rejection.message
        case is PictureCanvas.Unreadable: "图片无法读取"
        case is MacPictureReader.Unsupported: "这台 Mac 不支持识别图片中的文字"
        case is ChosenPictures.Off: "「识别图片文字」未选择模型"
        default: "\(error)"
        }
    }
}
