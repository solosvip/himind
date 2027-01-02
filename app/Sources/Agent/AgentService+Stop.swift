import Foundation

// 后台停下来：开着的一件件停。加了一件自己会干活的，这里也要加一行，不然检查删了临时资料库它还在写。
extension AgentService {
    /// 只有检查用（正式的后台是整个进程退掉）。各样是一件件停的，回的这件活做完才真停了
    @discardableResult
    func stop() -> Task<Void, Never> {
        server.stop()
        sharingServer?.stop()
        // 补记视频那一遍（以前存的收藏）跟着停：不然检查删了临时资料库，它还一条条接着试、每条报一回错
        oldVideos.cancel()
        oldCovers.cancel()
        return Task { [links, inbox, bot, gitHubCollector, biliCollector, insCollector, stars, backups, scheduler, restorer, importer, higithub, slow, exporter,
                transcriber, semantic, speech, pictures, pictureWorker, semanticWorker, knowledgeFinder, filer, photoFiler, categoryFinder, localQueue,
                pageParts, extractor, settler, introWriter, promptGatherer, promptMatcher, autoTranslator, assistant, reworker, coverPainter,
                shotFinder, covers = downloads.fetcher.covers] in
            await pageParts.stop()
            await links.videos.stop()
            await covers.stop()
            await inbox.stop()
            await bot.stop()
            await stars.stop()
            await gitHubCollector.stop()
            await biliCollector.stop()
            await insCollector.stop()
            await scheduler.stop()
            await backups.stop()
            await restorer.stop()
            await importer.stop()
            await higithub.stop()
            await slow.stop()
            await exporter.stop()
            await transcriber.stop()
            await localQueue.stop()
            await semanticWorker.stop()
            await knowledgeFinder.stop()
            await pictureWorker.stop()
            await filer.stop()
            await photoFiler.stop()
            await extractor.stop()
            await settler.stop()
            await introWriter.stop()
            await promptGatherer.stop()
            await promptMatcher.stop()
            await autoTranslator.stop()
            await assistant.stop()
            await reworker.stop()
            await coverPainter.stop()
            await shotFinder.stop()
            await categoryFinder.stop()
            await semantic.stop()
            await speech.stop()
            await pictures.stop()
        }
    }
}
