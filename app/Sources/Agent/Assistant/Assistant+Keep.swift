import Foundation
import Shared
import Synchronization

// 点「存到知识库」（知识库第 42 张、docs/adr/0034）：读这几条，翻他有关的收藏和已经有的那一页，先说怎么看，末尾给几句他可能会回的话；
// 他回一句接一句，聊定了写成一页，标着出处的几行回原文里对过才存盘。每一问另开一段，把要带的带全（KeepAsk），himind 重开过也接得上。
extension Assistant {
    /// 一问下来：有答话了（写好了一页也是）；要先去查；说的是别的事
    private enum Kept { case told(Result<String, AIClient.Failure>), look, other }

    func keep(_ asked: AssistantKeepAPI.Keep) async throws -> AssistantAPI.Line {
        try await take { [library] in
            try await library.keepable(asked.items)
            return try await library.hearKeep(asked.items, topic: asked.topic)
        } work: { [self] line, asker, _, draft in
            do {
                await ready(asked.items, draft)
                guard case .told(let result) = await discuss(try await library.keepTalk(of: line.id), nil, for: line, asker, draft) else {
                    return .failure(Self.unread)
                }
                return result
            } catch { return .failure(Self.failure(error)) }
        }
    }

    /// 他说了一句：上一句在聊着整理的，先当接着聊；说的是别的事、要去查的，照平常那样答
    func hear(_ line: AssistantRecords.Line, _ asker: any AIAsker, _ chosen: [String?], _ draft: Draft) async -> Result<String, AIClient.Failure> {
        do {
            guard let talk = try await library.goOnKeeping(line) else { return await reply(to: line, asker, chosen, draft) }
            switch await discuss(talk, line.said, for: line, asker, draft) {
            case .told(let result): return result
            case .other:
                try await library.leaveKeep(line.id)
                return await reply(to: line, asker, chosen, draft)
            case .look:
                let result = await reply(to: line, asker, chosen, draft)
                if case .success = result { try await library.carryReplies(talk, to: line) }
                return result
            }
        } catch { return .failure(Self.failure(error)) }
    }

    /// 他叫助手存的：和点「存到知识库」一样，就在这一句里聊
    func keep(_ one: AssistantOrder.Keeping, for line: AssistantRecords.Line, _ asker: any AIAsker, _ draft: Draft) async -> Revised {
        do {
            let items = try await library.keepItems(one.keys)
            try await library.keepable(items)
            let (talk, goesOn) = try await library.joinKeep(line, one.keys, topic: try await library.keepTopic(one.into))
            if !goesOn { await ready(items, draft) }
            switch await discuss(talk, goesOn ? line.said : nil, for: line, asker, draft) {
            case .told(let result): return .said(result)
            case .look: return .unfit("这一句要先上网查、翻他的收藏才答得了：查好了直接答他")
            case .other:
                try await library.leaveKeep(line.id)
                return .unfit("这一句不是叫你存到知识库：直接答他")
            }
        } catch let why as Rejection {
            return .unfit(why.message)
        } catch { return .said(.failure(Self.failure(error))) }
    }

    // MARK: - 等图、等视频

    /// 图里的字、视频里说的话先弄出来：没认过的图现在认，没转过的视频现在转。等得太久的先照现有的聊
    private func ready(_ items: [Int64], _ draft: Draft) async {
        do {
            try await readPictures(items, draft)
            try await hearVideos(items, draft)
        } catch is CancellationError {} catch { AgentLog.write("整理收藏：图、视频没等成，先照现有的聊：\(error)") }
    }

    private func readPictures(_ items: [Int64], _ draft: Draft) async throws {
        var waiting: [Int64] = [], total = 0
        for id in items {
            let all = try await library.pictures(of: id).pictures, new = all.filter { $0.state == nil }.map(\.file)
            if !new.isEmpty {
                // 设置里选了不使用的、不让发出去的，跳过
                do { _ = try await library.readPictures(.init(id: id, files: new)) } catch is Rejection { continue }
            }
            let count = new.count + all.count { $0.state == .reading }
            if count > 0 { (waiting, total) = (waiting + [id], total + count) }
        }
        let end = ContinuousClock.now + limits.pictures
        while !waiting.isEmpty, .now < end {
            var left = 0
            for id in waiting { left += try await library.pictures(of: id).pictures.count { $0.state == .reading } }
            guard left > 0 else { return }
            draft.begin(.init(kind: .picture, what: "\(max(total - left, 0)) / \(total)"))
            try await Task.sleep(for: limits.look)
        }
    }

    private func hearVideos(_ items: [Int64], _ draft: Draft) async throws {
        var waiting = items, asked: Set<Int64> = []
        let end = ContinuousClock.now + limits.speech
        while .now < end {
            var still: [Int64] = []
            for id in waiting {
                switch try await library.extractReady(id) {
                case .transcribing, .downloading: still.append(id)
                case .untranscribed where asked.insert(id).inserted:
                    // 没选语音识别的、要先下工具的，跳过
                    do { try await transcribe([id]) } catch let why as Rejection {
                        AgentLog.write("整理收藏：视频没排上转文字，照现有的字聊：\(why.message)")
                        continue
                    }
                    still.append(id)
                case .gone, .ready, .untranscribed: break
                }
            }
            guard !still.isEmpty else { return }
            waiting = still
            draft.begin(.init(kind: .speech))
            try await Task.sleep(for: limits.look)
        }
    }

    // MARK: - 聊

    /// now 是他这一句，头一回是 nil
    private func discuss(_ talk: KeepTalk, _ now: String?, for line: AssistantRecords.Line, _ asker: any AIAsker, _ draft: Draft) async -> Kept {
        await leave()
        do {
            var talk = talk, room = limits.material
            let ask = try await gathered(&talk, now, for: line, draft)
            while true {
                var side = SideTalk(library: library, line: line, asker: asker)
                let kept: Kept
                do { kept = try await discuss(ask, talk, room, &side, for: line, asker.name, draft) } catch {
                    await side.close()
                    throw error
                }
                await side.close()
                if Task.isCancelled { return .told(.failure(LocalTalk.cancelled)) }
                // 说太长了：材料减半再来一回
                guard case .told(.failure(let failure)) = kept, failure.reach == .shorter, room > limits.material / 4 else { return kept }
                room /= 2
            }
        } catch { return .told(.failure(Self.failure(error))) }
    }

    private func discuss(_ ask: KeepAsk, _ talk: KeepTalk, _ room: Int, _ side: inout SideTalk, for line: AssistantRecords.Line, _ model: String,
                         _ draft: Draft) async throws -> Kept {
        if let failure = await side.open(KeepScript.who) { return .told(.failure(failure)) }
        draft.begin(.init(kind: .think))
        let ear = Ear(ask.numbers, draft)
        var reply = await side.ask(ask.text(in: room), did: .init(kind: .think, seen: ask.seen), { ear.hear($0) })
        if case .success(let said) = reply, KeepReply.isUntitled(said, ask.olds) {
            draft.begin(.init(kind: .page))
            reply = await side.ask(KeepScript.untitled, did: .init(kind: .page), { _ in })
        }
        switch reply {
        case .failure(let failure): return .told(.failure(failure))
        case .success(let said):
            switch KeepReply(said) {
            case .look: return .look
            case .other: return .other
            case .said(let text, let replies):
                try await library.giveReplies(replies, on: line.id)
                return .told(.success(ask.numbers.shown(text)))
            case .page(let page): return .told(try await write(page, ask, talk, &side, for: line, model, draft))
            }
        }
    }

    /// 这一问要带的：那几条的全文，头一回找好的沾边的几条、几页，说着说着提到的，和说过的话
    private func gathered(_ talk: inout KeepTalk, _ now: String?, for line: AssistantRecords.Line, _ draft: Draft) async throws -> KeepAsk {
        let items = try await library.keepItems(talk.items)
        try await library.keepable(items)
        var ask = KeepAsk(heads: try await library.keepHeads(items))
        let past = try await library.keepSaid(talk, before: line.id)
        if talk.found == nil {
            // 他点名补进哪一页的不找：只看新来的几条各带来什么
            if talk.topic == nil { draft.begin(.init(kind: .alike)) }
            talk.found = talk.topic == nil ? await hands.near(ask.heads, besides: items) : .init()
            try await library.saveKeep(talk)
        }
        let found = talk.found ?? .init()
        if let topic = talk.topic { ask.into = try await library.keepOld(topic) }
        for page in found.pages where page != ask.into?.id { if let old = try await library.keepOld(page) { ask.pages.append(old) } }
        let cited = ask.olds.flatMap(\.keys), told = past.flatMap { AssistantCites.all(in: $0.answer) }.map(\.key).filter { $0.contains("/") }
        var had = Set(talk.items)
        ask.near = try await library.keepNear(Array((found.near + told + cited).filter { had.insert($0).inserted }.prefix(KeepAsk.mostNear)))
        for key in cited + talk.items + ask.near.map(\.source.key) { ask.numbers.add(key) }
        for (key, id) in zip(talk.items, items) { ask.unheard[key] = try await library.unheard(id) }
        let first = past.first?.said ?? line.said
        ask.wish = KeepWords.isClick(first) ? nil : first
        ask.talk = past.enumerated().compactMap { at, one in
            at == 0 ? .init(said: "", answer: one.answer) : one.answer.isEmpty ? nil : .init(said: one.said, answer: one.answer)
        }
        ask.now = now.map { $0 + (KeepWords.beside(line.place, talk.items).map { "\n〔他\($0)〕" } ?? "") }
        return ask
    }

    // MARK: - 写

    /// 标着出处的几行回原文里对：抄不出原话的再要一回，还是抄不出的算它自己补的
    private func write(_ page: KeepPage, _ ask: KeepAsk, _ talk: KeepTalk, _ side: inout SideTalk, for line: AssistantRecords.Line, _ model: String,
                       _ draft: Draft) async throws -> Result<String, AIClient.Failure> {
        draft.begin(.init(kind: .proof))
        let head = try await library.keepItems(talk.items)[0], (trunks, home) = try await library.keepTrunks(for: head)
        var proof = KeepProof(page, olds: ask.olds, numbers: ask.numbers, materials: ask.heads + ask.near,
                              talk: (ask.talk.flatMap { [$0.said, $0.answer] } + [ask.now ?? ""]).joined(separator: "\n"), trunks: trunks, home: home)
        var next = proof.isNeeded ? proof.ask() : nil, asks = 0, isHeard = next == nil
        while let text = next, asks < 3 {
            asks += 1
            switch await side.ask(text, did: .init(kind: .proof, what: page.title), { _ in }) {
            case .failure(let failure): return .failure(failure)
            case .success(let said):
                if let fields = KeepFields(reply: said) {
                    proof.hear(fields)
                    next = isHeard || proof.left.isEmpty ? nil : proof.again()
                    isHeard = true
                } else {
                    next = isHeard ? nil : "刚才交的读不出来：没有读到 JSON，或者里面的引号、括号没有配上。整个重新交一遍，前后不写别的字。"
                }
            }
        }
        guard isHeard else { return .failure(Self.unread) }
        let made = proof.done()
        if Task.isCancelled { return .failure(LocalTalk.cancelled) }
        guard made.topic != nil || !made.isEmpty else { return .failure(.init(message: "写好的几行都和原文对不上，没有写进知识库。请再试一次，或换一个模型")) }
        let said = try await library.keepSaid(talk, before: line.id) + [.init(said: line.said, answer: "")]
        let done = try await library.finishKeep(made, talk, by: line.id, said, model: model, seen: ask.seen.map(\.key).filter { $0.contains("/") })
        return .success(done?.told ?? "这一页上已经都有了，没有要改的。" + (made.topic.map { AssistantCites.Cite(key: $0).mark } ?? ""))
    }

    private static let unread = AIClient.Failure(message: "模型的回复格式有误，已停止。请再试一次，或换一个模型")

    private static func failure(_ error: any Error) -> AIClient.Failure {
        if let why = error as? Rejection { return .init(message: why.message) }
        AgentLog.write("整理收藏：出错：\(error)")
        return .init(message: "himind 出错了，没有写成。详细信息已记录在后台日志中")
    }

    /// 边写边露：末尾给他的几句回话先不露，写的是一页就只说在写哪一页
    private final class Ear: Sendable {
        private let numbers: KeepNumbers, draft: Draft
        private let state = Mutex<(text: String, isPage: Bool)>(("", false))

        init(_ numbers: KeepNumbers, _ draft: Draft) { (self.numbers, self.draft) = (numbers, draft) }

        func hear(_ piece: String) {
            guard let text = state.withLock({ $0.text += piece; return $0.isPage ? nil : $0.text }) else { return }
            switch KeepReply.live(text) {
            case .nothing: break
            case .page(let title):
                draft.begin(.init(kind: .page, what: title.orNil))
                if !title.isEmpty { state.withLock { $0.isPage = true } }
            // 写到一半的 [1 先不露
            case .said(let said): draft.write(numbers.shown(said.replacing(/\[[^\]\n]{0,12}$/, with: "")))
            }
        }
    }
}
