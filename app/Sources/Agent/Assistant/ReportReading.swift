import Foundation

/// 写一份报告一共带得下多少原文、每条带哪些（助手第 06 张）：短的整条带；长的留开头，再挑和他问的最像的几段，中间写明省略了多少字。
enum ReportReading {
    /// 长文切成这么长一段段来挑；开头那一段（谁写的、哪天、在讲什么）总留着
    static let piece = 600

    /// 每条带多少字：短的先带全，剩下的几条长的平分
    static func shares(_ lengths: [Int], room: Int) -> [Int] {
        var shares = lengths, left = room
        let order = lengths.indices.sorted { lengths[$0] < lengths[$1] }
        for (done, index) in order.enumerated() {
            shares[index] = min(lengths[index], max(left, 0) / (order.count - done))
            left -= shares[index]
        }
        return shares
    }

    /// 只留 room 个字。close 是按意思比过的几段，像的在前；没有的照 topic 里的字对得上多少挑
    static func trimmed(_ text: String, to room: Int, topic: String, close: [String]) -> String {
        guard text.count > room else { return text }
        let pieces = pieces(of: text, by: max(min(piece, room / 2), 1))
        var kept: Set<Int> = [0], left = room - pieces[0].count
        for index in ranked(pieces, topic, close) where !kept.contains(index) && pieces[index].count <= left {
            kept.insert(index)
            left -= pieces[index].count
        }
        var parts: [String] = [], skipped = 0
        for index in pieces.indices {
            if kept.contains(index) {
                if skipped > 0 { parts.append("（中间省略 \(skipped) 字）") }
                parts.append(pieces[index])
                skipped = 0
            } else {
                skipped += pieces[index].count
            }
        }
        if skipped > 0 { parts.append("（后面省略 \(skipped) 字）") }
        return parts.joined(separator: "\n")
    }

    /// 照行攒成一段段；一行就太长的（视频文字常常整篇一行）照句子切
    static func pieces(of text: String, by piece: Int = piece) -> [String] {
        let lines = text.components(separatedBy: "\n").flatMap { line -> [String] in
            guard line.count > piece else { return [line] }
            return ReportCheck.sentences(line).reduce(into: [""]) { parts, sentence in
                if parts[parts.count - 1].count + sentence.count > piece, !parts[parts.count - 1].isEmpty { parts.append("") }
                parts[parts.count - 1] += sentence
            }
        }
        var pieces: [String] = []
        for line in lines {
            if let last = pieces.last, last.count + line.count < piece { pieces[pieces.count - 1] = last + "\n" + line } else { pieces.append(line) }
        }
        return pieces
    }

    /// 从最像的到最不像的
    private static func ranked(_ pieces: [String], _ topic: String, _ close: [String]) -> [Int] {
        var order: [Int] = []
        if !close.isEmpty {
            // 向量那边切得更短：拿那一小段开头的字，认它落在哪一段里
            let squeezed = pieces.map { $0.filter { !$0.isWhitespace } }
            for passage in close {
                let lead = String(passage.filter { !$0.isWhitespace }.prefix(24))
                if let index = squeezed.firstIndex(where: { $0.contains(lead) }), !order.contains(index) { order.append(index) }
            }
        }
        let words = FindWords.indexed(topic).pairs.split(separator: " ").map(String.init).filter { !$0.allSatisfy(FindWords.filler.contains) }
        let lowered = pieces.map { $0.lowercased() }
        // 到处都有的字分量轻
        let weights = Set(words).reduce(into: [String: Double]()) { found, word in
            let count = lowered.count { $0.contains(word) }
            if count > 0 { found[word] = log(1 + Double(pieces.count) / Double(count)) }
        }
        let scores = lowered.map { text in weights.reduce(0) { text.contains($1.key) ? $0 + $1.value : $0 } }
        return order + pieces.indices.filter { !order.contains($0) }.sorted { scores[$0] != scores[$1] ? scores[$0] > scores[$1] : $0 < $1 }
    }
}
