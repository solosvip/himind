import Foundation

// 改报告里的一段（助手第 06 张）：用户选中的那几个字是正文的哪一段，把那一段拿出来、换上改好的。一步步里的一步、几点里的一点也算一段。
extension ReportText {
    /// 哪几块；只是一串里的几步、几点时，items 是第几步到第几步
    struct Part: Equatable, Sendable {
        var blocks: Range<Int>
        var items: Range<Int>?
    }

    /// 选中的字、照抄的开头在哪一段。within 是那一段开头的字：选中的只有两三个字时，别处也有一样的，从那一段找起。
    /// 只比字母和汉字：窗口里选中的一段夹着出处的号，标点、空格也常常对不上。选中的只有小标题，算它下面那一节。
    /// 没有 within 的是模型抄的：说的多半是哪一节、一段的开头，「授粉」不认开头那段里顺口提到的那个
    func part(saying words: String, within: String? = nil) -> Part? {
        let wanted = Self.letters(words)
        guard !wanted.isEmpty else { return nil }
        if within == nil, let section = section(named: String(wanted)) { return section }
        // 每一截字到第几个字为止，是哪一块、那一块里的第几步
        var all: [Character] = [], ends: [(end: Int, block: Int, item: Int)] = []
        for (at, block) in blocks.enumerated() {
            let texts: [[String]] = if case .list(let items, _) = block { items.map { [$0.text] + $0.figures.map(\.text) } } else { [Self.texts(in: block)] }
            for (item, words) in texts.enumerated() {
                all += Self.letters(words.joined())
                ends.append((all.count, at, item))
            }
        }
        func spot(of words: [Character], from start: Int) -> Int? {
            guard start + words.count <= all.count else { return nil }
            return (start...(all.count - words.count)).first { all[$0..<($0 + words.count)].elementsEqual(words) }
        }
        let near = within.map(Self.letters).flatMap { $0.isEmpty ? nil : spot(of: $0, from: 0) } ?? 0
        let range: ClosedRange<Int>
        let opening = within == nil ? ([0] + ends.map(\.end)).first { all[$0...].starts(with: wanted) } : nil
        if let start = opening ?? spot(of: wanted, from: near) ?? spot(of: wanted, from: 0) {
            range = start...(start + wanted.count - 1)
        } else {
            // 中间夹了别的字：照头尾几个字认
            guard wanted.count > Self.edge, let start = spot(of: Array(wanted.prefix(Self.edge)), from: near) else { return nil }
            range = start...((spot(of: Array(wanted.suffix(Self.edge)), from: start) ?? start) + Self.edge - 1)
        }
        guard let first = ends.first(where: { $0.end > range.lowerBound }), let last = ends.first(where: { $0.end > range.upperBound }) else { return nil }
        if case .heading = blocks[last.block] { return .init(blocks: first.block..<sectionEnd(after: last.block)) }
        guard first.block == last.block, case .list(let items, _) = blocks[first.block], last.item - first.item + 1 < items.count else {
            return .init(blocks: first.block..<(last.block + 1))
        }
        return .init(blocks: first.block..<(first.block + 1), items: first.item..<(last.item + 1))
    }

    /// 说的是哪一节：小标题一样的，「授粉那一节」这样多说几个字的，只说了小标题里几个字的
    private func section(named words: String) -> Part? {
        let words = words.replacing(/(?:[这那]一?|一)(?:节|段|部分)$/, with: "")
        guard words.count > 1 else { return nil }
        let headings = blocks.indices.compactMap { at in if case .heading(let text) = blocks[at] { (at: at, name: String(Self.letters(text))) } else { nil } }
        let found = headings.first { $0.name == words } ?? (words.count > 8 ? nil : headings.first { $0.name.contains(words) })
        return found.map { .init(blocks: $0.at..<sectionEnd(after: $0.at)) }
    }

    /// 照头尾认的时候各比几个字
    private static let edge = 12

    /// 从这个小标题起的一节到第几块为止
    private func sectionEnd(after heading: Int) -> Int {
        blocks[(heading + 1)...].firstIndex { if case .heading = $0 { true } else { false } } ?? blocks.count
    }

    /// 只要这一段
    func taking(_ part: Part) -> ReportText {
        guard let items = part.items, case .list(let all, let ordered) = blocks[part.blocks.lowerBound] else {
            return .init(blocks: Array(blocks[part.blocks]))
        }
        return .init(blocks: [.list(Array(all[items]), ordered: ordered)])
    }

    /// 这一段换成 new；空的是拿掉
    func replacing(_ part: Part, with new: ReportText) -> ReportText {
        var report = self
        if let items = part.items, case .list(var all, let ordered) = blocks[part.blocks.lowerBound] {
            if let points = new.points {
                all.replaceSubrange(items, with: points)
                report.blocks[part.blocks.lowerBound] = .list(all, ordered: ordered)
            } else {
                // 改成了表格、另起了小标题：放不进这一串，前后几步分开
                report.blocks.replaceSubrange(part.blocks, with: [.list(Array(all[..<items.lowerBound]), ordered: ordered)] + new.blocks
                    + [.list(Array(all[items.upperBound...]), ordered: ordered)])
            }
        } else {
            report.blocks.replaceSubrange(part.blocks, with: new.blocks)
        }
        return report.trimmed
    }

    /// 去掉这份报告别处已经有的几步、几块：叫它只改 part 那一段，它有时把别的段落也抄一遍回来，换上去就重了
    func without(_ report: ReportText, except part: ReportText) -> ReportText {
        let had = Set(report.passages).subtracting(part.passages)
        return .init(blocks: blocks.compactMap { block in
            guard case .list(let items, let ordered) = block else { return had.isDisjoint(with: ReportText(blocks: [block]).passages) ? block : nil }
            let left = items.filter { !had.contains(Self.letters($0.text)) }
            return left.isEmpty ? nil : .list(left, ordered: ordered)
        })
    }

    /// 一步步、一块块的字；没有字的不算
    private var passages: [[Character]] {
        blocks.flatMap { block in if case .list(let items, _) = block { items.map(\.text) } else { [Self.texts(in: block).joined()] } }
            .map(Self.letters).filter { !$0.isEmpty }
    }

    /// 当成一步步的看：没写号的一段也算一步，单独一行的图归前面那一步。有放不进去的是 nil
    private var points: [Item]? {
        var items: [Item] = []
        for block in blocks {
            switch block {
            case .list(let more, _): items += more
            case .text(let text): items.append(.init(text: text))
            case .figures(let figures): if items.isEmpty { return nil } else { items[items.count - 1].figures += figures }
            case .heading, .table: return nil
            }
        }
        return items
    }

    /// 这一块在哪个小标题下面
    func heading(before at: Int) -> String? {
        for case .heading(let text) in blocks[..<at].reversed() { return text }
        return nil
    }

    private static func letters(_ text: String) -> [Character] { AssistantCites.bare(text).filter(\.isLetter).map(\.self) }

    /// 一句句，去掉前后空格：没动过的那几句认得出来
    var sentences: Set<String> {
        Set(blocks.flatMap(Self.texts).flatMap(ReportCheck.sentences).map { $0.trimmingCharacters(in: .whitespacesAndNewlines) })
    }
}
