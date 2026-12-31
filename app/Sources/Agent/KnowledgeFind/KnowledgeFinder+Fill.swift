import Foundation

// 后台那件活（工单 知识库 06，「改了一句几秒后搜得到」）：知识库一改（Library.knowledgeBell），索引跟上，没算过向量的几小段接着算。
// 算向量排在最后（who 是 himind 自己的后台活）：按意思搜、转文字要用内存时它让。没开语义搜索时只跟字。
// 找接口算的一时没问通，和收藏那边一起歇着，到点由本地处理队列叫醒（LocalQueue.tick）。
extension KnowledgeFinder {
    static let batch = 16

    func wake() {
        if job != nil {
            again = true
            return
        }
        job = Task { await run() }
    }

    func stop() async {
        job?.cancel()
        await job?.value
    }

    /// 等能做的都做完（检查用）
    func idle() async {
        guard job != nil else { return }
        await withCheckedContinuation { waiters.append($0) }
    }

    private func run() async {
        repeat {
            again = false
            do {
                try await catchUp()
            } catch is CancellationError {
                break
            } catch {
                AgentLog.write("知识库的索引没跟上：\(error)")
                break
            }
            await fill(most: .max)
        } while again && !Task.isCancelled
        job = nil
        for waiter in waiters { waiter.resume() }
        waiters = []
    }

    /// 没算过的几小段接着算，最多 most 段。算不成只记日志、这一回停下：下回被叫醒再算
    func fill(most: Int) async {
        var done = 0
        do {
            while !Task.isCancelled, done < most, await setup.usable() {
                let maker = await setup.source().maker, waiting = try await library.knowledgeWaiting(Self.batch)
                guard !waiting.isEmpty else { return }
                let setup = self.setup
                let vectors = try await setup.session { try await setup.vectors(waiting.map(\.text), instruction: nil) }
                try await library.storeKnowledgeVectors(zip(waiting, vectors).map { (piece: $0, vector: SemanticIndex.encode($1)) }, by: maker)
                done += waiting.count
            }
        } catch is VectorResting {
            // 歇着，到点再来
        } catch {
            AgentLog.write("知识库里按意思找：向量没算成，回头再算：\(error)")
        }
    }
}
