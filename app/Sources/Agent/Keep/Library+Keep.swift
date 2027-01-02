import Foundation
import Shared

// 聊着整理（知识库第 42 张、docs/adr/0034）在资料库这边的几步：哪几句属于哪一回、说过什么、已经有的那一页给 AI 看的样子。存盘和撤销在 Library+Kept。
extension Library {
    /// 点了「存到知识库」：在聊天里记一句，开一回聊
    func hearKeep(_ items: [Int64], topic: String?) throws -> AssistantRecords.Line {
        let heads = try keepHeads(items).map { ($0.source.key, $0.source.title) }
        guard !heads.isEmpty else { throw KeepWords.gone }
        let page = try topic.map { id in
            guard let ref = try assistantRefs([id]).first else { throw KeepWords.noPage }
            return (key: ref.key, title: ref.title)
        }
        let line = try database.together {
            let talk = try database.assistant.current() ?? database.assistant.begin(at: now())
            let said = page == nil ? KeepWords.said : KeepWords.more
            let line = try database.assistant.add(said, place: KeepWords.place(heads, page: page), to: talk.id, at: now())
            try database.keeps.join(line.id, to: database.keeps.begin(heads.map(\.0), topic: page?.key, in: talk.id))
            return line
        }
        changes.recordAssistant()
        return line
    }

    /// 他叫助手存的：这段聊天里聊过同样几条的接着聊，没有的新开一回。回 true 是接着聊
    func joinKeep(_ line: AssistantRecords.Line, _ items: [String], topic: String?) throws -> (talk: KeepTalk, goesOn: Bool) {
        try database.together {
            let had = try database.keeps.latest(about: items, in: line.talk)
            let id = try had?.id ?? database.keeps.begin(items, topic: topic, in: line.talk)
            try database.keeps.join(line.id, to: id)
            guard var talk = try database.keeps.talk(of: line.id) else { throw KeepWords.gone }
            if let topic, talk.topic != topic {
                talk.topic = topic
                try database.keeps.update(talk)
            }
            return (talk, had != nil)
        }
    }

    /// 上一句在聊哪一回，这一句先算接着聊；不在聊的是 nil
    func goOnKeeping(_ line: AssistantRecords.Line) throws -> KeepTalk? {
        guard line.notes.isEmpty, let talk = try database.keeps.going(before: line) else { return nil }
        try database.keeps.join(line.id, to: talk.id)
        return talk
    }

    func keepTalk(of line: Int64) throws -> KeepTalk {
        guard let talk = try database.keeps.talk(of: line) else { throw KeepWords.gone }
        return talk
    }

    /// 说的是别的事：这一句不算在聊
    func leaveKeep(_ line: Int64) throws { try database.keeps.leave(line) }
    func saveKeep(_ talk: KeepTalk) throws { try database.keeps.update(talk) }
    func giveReplies(_ replies: [String], on line: Int64) throws { try database.keeps.give(replies, on: line) }

    /// 查好了回来接着聊：前面给过、还没点的那几句接着摆
    func carryReplies(_ talk: KeepTalk, to line: AssistantRecords.Line) throws {
        guard try database.keeps.replies(of: line.id).isEmpty, try database.keeps.turn(by: line.id) == nil else { return }
        let last = try database.keeps.said(in: talk, before: line.id).last { !$0.replies.isEmpty }
        try giveReplies((last?.replies ?? []).filter { $0 != line.said }, on: line.id)
    }

    func keepSaid(_ talk: KeepTalk, before line: Int64) throws -> [KeepRecords.Said] { try database.keeps.said(in: talk, before: line) }

    /// 这几个编号是哪几条收藏，照给的先后。有一条没有了的说一声
    func keepItems(_ keys: [String]) throws -> [Int64] {
        try keys.map { key in
            guard let id = try extractItem(key) else { throw KeepWords.gone }
            return id
        }
    }

    /// 补进哪一页：写编号、写名字都行
    func keepTopic(_ into: String?) throws -> String? {
        guard let into else { return nil }
        guard let id = try KnowledgeID.isValid(into, .node) ? knowledge.home(into) : knowledge.topic(named: into) else { throw KeepWords.noPage }
        return id
    }

    /// 聊天里这一句末尾他可能会回的几句、写的那一回撤得了吗；没想成的，再来一回照哪几条
    func keepShown(_ line: AssistantRecords.Line) throws -> (replies: [String], undo: AssistantAPI.Line.Undo?, again: AssistantKeepAPI.Keep?) {
        let undo = try database.keeps.turn(by: line.id).flatMap { one -> AssistantAPI.Line.Undo? in
            guard one.turn != nil || !one.edits.isEmpty else { return nil }
            // 在那一页的更新记录里撤了的也算撤了
            let isOver = try one.isUndone || one.edits.isEmpty && one.turn.map { try !knowledge.isStanding($0) } ?? false
            return isOver ? .done : .can
        }
        var again: AssistantKeepAPI.Keep?
        if line.state == .failed, let asked = KeepWords.keys(in: line.place), let items = try? keepItems(asked.items) {
            again = .init(items: items, topic: asked.topic)
        }
        return (line.state == .done ? try database.keeps.replies(of: line.id) : [], undo, again)
    }

    // MARK: - 已经有的那一页

    /// 没有了、整页不给看的是 nil
    func keepOld(_ topic: String) throws -> KeepOld? {
        guard let id = try knowledge.home(topic), let page = try? knowledge.readerGate().topic(knowledge.topic(id)) else { return nil }
        let paragraphs = try knowledge.rows(.paragraphs, "WHERE topic = ? AND gone_at IS NULL", [.text(id)])
        return KeepOld(page, his: Set(paragraphs.filter { $0.mine["text"] != nil }.compactMap { $0["id"] }))
    }
}
