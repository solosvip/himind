import Foundation

/// 他这句话，和名单里哪几样最像（助手第 16 张）。一百多样只列个名字，弱的模型想不起来：问「哪个平台存得最多」它去搜收藏，说「影像排到设计前面」它答做不到。
/// himind 先照他的话挑几样，连怎么写一起递过去；挑错了不要紧，模型用不上就不用。
extension Deeds {
    /// 跟在头一遍材料后面的那几行；一样都不像的是 nil
    static func hint(_ said: String) -> String? {
        let near = near(said)
        return near.isEmpty ? nil : "himind 里和他这句话最像的几样。是他的意思就照着写进 {\"do\":[……]}，不是就当没看见：\n" + near.joined(separator: "\n")
    }

    /// 和这句话最像的几样怎么写，一样一行；都不像的是空的
    static func near(_ said: String, most: Int = 4) -> [String] {
        var best: [Int: Double] = [:]
        // 一小句一小句比：话长了，东碰一个字西碰一个字也能凑够
        for part in said.split(whereSeparator: { "，。！？；,!?;\n".contains($0) }) {
            let asked = pairs(String(part)), least = max(enough, Double(asked.count) * share)
            for (at, one) in known.enumerated() {
                let hits = asked.filter { one.pairs[$0] != nil }
                // 只碰上两个字的多半是凑巧：「为什么开花不结果」碰上了「检查结果」
                guard hits.count > 1 else { continue }
                // 说中了这一样多少，越少见的字越算数
                let score = hits.reduce(0.0) { $0 + (one.pairs[$1] ?? 0) * (rare[$1] ?? 0) }
                if score >= least { best[at] = max(best[at] ?? 0, score) }
            }
        }
        return best.sorted { ($0.value, $1.key) > ($1.value, $0.key) }.prefix(most).map { known[$0.key].usage }
    }

    /// 同一类里名字像、又收这一格的几样怎么写
    static func beside(_ deed: Deed, taking word: String) -> [String] {
        let name = pairs(deed.name), group = groups.first { $0.deeds.contains { $0.name == deed.name } }
        return (group?.deeds ?? []).filter { one in
            one.name != deed.name && one.needs.contains { $0.word == word } && !pairs(one.name).isDisjoint(with: name)
        }.prefix(3).map(usage)
    }

    /// 多像才递过去；share 是一小句里每一截字至少摊到几分。拿 app/Tests/Samples/AssistantSaid.json 里的话量过：再松，问内容的话、长话也会带上一堆
    private static let enough = 6.0, share = 0.9
    /// 问什么都会带的字，不算说中了哪一样
    private static let common: Set<String> = [
        "多少", "什么", "哪些", "哪条", "哪几", "有没", "没有", "为什", "怎么", "那条", "这条", "那几", "这几", "几条", "一条", "一个", "这个", "那个", "几个", "一下", "现在", "帮我",
        "上次", "我的", "的那", "是什", "么时", "时候", "还有", "有哪", "都是", "就是", "不是", "可以", "能不", "给我", "看看", "我看", "里的", "里面", "以后", "之前", "以前", "花了", "了多", "的有", "有几",
    ]

    private struct Known: Sendable { let usage: String, pairs: [String: Double] }

    private static let known: [Known] = {
        var found: [Known] = []
        for deed in all {
            var own: [String: Double] = [:]
            for pair in pairs(deed.about) { own[pair] = 0.7 }
            for pair in pairs(deed.name).union(pairs(sayings[deed.name] ?? "")) { own[pair] = 1.5 }
            found.append(.init(usage: usage(deed), pairs: own))
        }
        for one in others {
            var own: [String: Double] = [:]
            for pair in pairs(one.says) { own[pair] = 1.5 }
            found.append(.init(usage: one.usage, pairs: own))
        }
        return found
    }()

    /// 两个字的一截在几样里有：到处都有的（「收藏」「哪个」）不算数
    private static let rare: [String: Double] = {
        var counts: [String: Int] = [:]
        for one in known { for pair in one.pairs.keys { counts[pair, default: 0] += 1 } }
        return counts.mapValues { log(Double(known.count + 1) / Double($0)) }
    }()

    /// 拆成挨着的两个字；英文、数字整个算一截
    private static func pairs(_ text: String) -> Set<String> {
        var found: Set<String> = []
        for run in text.lowercased().split(whereSeparator: { !$0.isLetter && !$0.isNumber }) {
            for piece in run.matches(of: /[a-z0-9]+|\p{Han}+/).map({ Array($0.output) }) {
                if piece[0].isASCII {
                    if piece.count > 1 { found.insert(String(piece)) }
                } else {
                    for (one, next) in zip(piece, piece.dropFirst()) { found.insert("\(one)\(next)") }
                }
            }
        }
        return found.subtracting(common)
    }
}
