import Foundation
import Shared

// 每日检查里知识库的那一份（助手第 09 张）：新写的几句和原文对一遍。它说错了、照抄的原话在原文里找不到的，悄悄不列：编出来的错比漏一句更糟。
extension Library {
    /// 给它看的几句：页上写的字、凭的原话、原话前后各一截。原文读不到了的、连着不给其他 AI 看的收藏的不拿
    func checkClaims(_ ids: [String]) throws -> [CheckScript.Claim] {
        let gate = try knowledge.readerGate()
        var pages: [String: Knowledge.Topic] = [:], texts: [String: String] = [:]
        return try ids.compactMap { id in
            guard !gate.claims.contains(id), let page = try knowledge.pages(of: id).first(where: { !gate.hidden.contains($0) }) else { return nil }
            let topic = try pages[page] ?? knowledge.topic(page)
            pages[page] = topic
            guard let claim = topic.claims.first(where: { $0.id == id }), !claim.editedFields.contains("text"), claim.whole != true else { return nil }
            let quotes = claim.supports.filter { $0.relation != .against && $0.removed != true && $0.was != true }.prefix(3).flatMap { one in
                if texts[one.item] == nil { texts[one.item] = (try? knowledgeText(of: one.item).text) ?? "" }
                return one.quotes.prefix(2).compactMap { quote in
                    Self.around(quote.text, in: texts[one.item] ?? "").map { CheckScript.Claim.Quote(from: one.item, text: quote.text, around: $0) }
                }
            }
            return quotes.isEmpty ? nil : .init(id: id, topic: page, name: topic.name, text: claim.short ?? claim.text, quotes: quotes)
        }
    }

    /// 原话连着前后各一截；找不到这句的是 nil
    private static func around(_ quote: String, in text: String) -> String? {
        guard let span = QuoteFinder(text).span(quote) else { return nil }
        let all = Array(text.unicodeScalars), start = max(0, span.lowerBound - checkAround), end = min(all.count, span.upperBound + checkAround)
        var some = String.UnicodeScalarView()
        some.append(contentsOf: all[start..<end])
        return (start > 0 ? "……" : "") + String(some).trimmingCharacters(in: .whitespacesAndNewlines) + (end < all.count ? "……" : "")
    }

    func checked(_ answers: [(CheckScript.Claim, CheckScript.Verdict, String?)], in batch: Int64) throws {
        for (claim, verdict, why) in answers {
            guard try !database.edits.isListed(claim: claim.id), let known = known(claim, verdict) else { continue }
            try list(.known(known), nil, why, batch)
        }
    }

    /// 要改成什么。改对的那句回原文里核对：照抄的原话要找得到，写的数原文里要有
    private func known(_ claim: CheckScript.Claim, _ verdict: CheckScript.Verdict) -> KnownEdit? {
        switch verdict {
        case .unsaid: return .init(did: .dropped, topic: claim.topic, name: claim.name, spot: claim.id, said: claim.text)
        case .wrong(let text, let quote):
            guard text != claim.text, text.count <= max(claim.text.count * 2, 60) else { return nil }
            let from = claim.quotes.reduce(into: [String]()) { if !$0.contains($1.from) { $0.append($1.from) } }
            guard let backing = from.lazy.compactMap({ try? self.backed(.init(from: $0, said: quote)) }).first,
                  (try? checkNumbers(in: text, was: claim.text, backing.full, by: nil)) != nil,
                  let proof = proof(backing, of: text, claim.text) else { return nil }
            return .init(did: .worded, topic: claim.topic, name: claim.name, spot: claim.id, from: claim.text, to: text, quote: proof)
        }
    }

    /// 单子上列着的一句，他点了改：还是列的时候那句才改，记下是知识库的哪一回
    func afresh(_ known: KnownEdit) throws -> Edit? {
        let gate = try knowledge.readerGate()
        guard let spot = known.spot, let (topic, claim) = try? claim(spot, on: known.topic, or: nil, gate), claim.isListed(as: known) else { return nil }
        do {
            switch known.did {
            case .worded: return try self.known(claim.worded(known.to ?? "", on: topic.id), known)
            case .dropped: return try self.known(.init(op: .remove, id: spot, page: topic.id), known)
            default: return nil
            }
        } catch let rejection as Rejection {
            AgentLog.write("每日检查：有一句没改成：\(rejection.message)")
            return nil
        }
    }
}
