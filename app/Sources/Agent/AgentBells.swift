import Foundation

/// 资料库里来了活，叫哪件醒过来（几个铃写在 Library 里，各说什么时候响）
struct AgentBells {
    let transcriber: Transcriber
    let semanticWorker: SemanticWorker
    let localQueue: LocalQueue
    let photoFiler: PhotoFiler
    let filer: AutoFiler
    let knowledgeFinder: KnowledgeFinder
    let categoryFinder: CategoryFinder
    let introWriter: IntroWriter
    let shotFinder: ShotFinder
    let extractor: Extractor
    let settler: Settler
    let promptGatherer: PromptGatherer
    let promptMatcher: PromptMatcher
    let autoTranslator: AutoTranslator
    let videoFiller: XVideoFiller
    let pictureWorker: PictureWorker

    func listen(to library: Library, _ assistant: Assistant) {
        // 视频下好了、选了马上转：资料库排上以后叫它接着转；新存的排进语义索引，叫它接着算
        library.transcriptionBell.listen { [weak transcriber] in Task { await transcriber?.wake() } }
        library.semanticBell.listen { [weak semanticWorker, weak photoFiler] in
            Task {
                await semanticWorker?.wake()
                await photoFiler?.wake()
            }
        }
        library.vectorBell.listen { [weak localQueue] in Task { await localQueue?.moved() } }
        library.photoBell.listen { [weak photoFiler] in Task { await photoFiler?.wake() } }
        library.knowledgeBell.listen { [weak knowledgeFinder] in Task { await knowledgeFinder?.wake() } }
        library.pictureBell.listen { [weak pictureWorker] in Task { await pictureWorker?.wake() } }
        library.filingBell.listen { [weak filer] in Task { await filer?.wake() } }
        library.findingBell.listen { [weak categoryFinder] in Task { await categoryFinder?.wake() } }
        library.introBell.listen { [weak introWriter] in Task { await introWriter?.wake() } }
        library.promptBell.listen { [weak promptGatherer, weak promptMatcher] in
            Task {
                await promptGatherer?.wake()
                await promptMatcher?.wake()
            }
        }
        library.shotBell.listen { [weak shotFinder] in Task { await shotFinder?.wake() } }
        library.translateBell.listen { [weak autoTranslator] in Task { await autoTranslator?.wake() } }
        // 每日检查：到点没到点它自己算，开机时、改过模型以后叫它看一眼
        Task { await assistant.daily.wake() }
        Task { try? await library.sweepKeeps() }
        library.splitBell.listen { [weak transcriber, weak extractor, weak settler, weak introWriter, weak promptGatherer, weak autoTranslator,
                                    weak assistant] in
            Task {
                await transcriber?.carryOn()
                await extractor?.carryOn()
                await settler?.carryOn()
                await introWriter?.carryOn()
                await promptGatherer?.carryOn()
                await autoTranslator?.carryOn()
                await assistant?.daily.wake()
            }
        }
        library.checkBell.listen { [weak assistant] in Task { await assistant?.daily.wake() } }
        library.lostVideoBell.listen { [weak videoFiller] in Task { await videoFiller?.wake() } }
        library.settleBell.listen { [weak settler] in Task { await settler?.wake() } }
    }
}
