import CryptoKit
import Foundation
import Shared

// 图片和分类怎么比（图片页第 02 张）：每个分类写成几句话，和图算好的向量比有多像，算出放进每个分类有几成把握。
// - 说明里用顿号、逗号隔开的几样各写一句、分开认，取最像的那一样：「照片」两个字太泛，「人物」「食物」「风景」分开认准得多。
// - 有多大把握看第一名比第二名高出多少，不看分数本身：每张图的分数高低不一样，高出多少才说得清是不是它。
// - 子分类跟着上一层一起比，上一层赢了，再在里面比是哪个子分类；比不出来放上一层。
// - 只有一个（上一层）分类时没有别的可比，不判。
// 两个数是 2026-12 拿 89 张公开的图量出来的：高出 0.10 的有 43 张、对 42 张，六类以外的 13 张一张没混进来；高出 0.04 的 70 张、对 59 张。
struct PhotoMatch: Sendable, Equatable {
    /// 和按意思搜图不是一句：说的是种类，不是「记得有这么一张」
    static let instruction = "Given a kind of picture, retrieve the images of that kind."
    /// 比第二名高出这么多：直接放（FilingRecords.sure）；高出这么多：写「可能是」（FilingRecords.unsure）；再少不提
    static let sureLead: Float = 0.10
    static let unsureLead: Float = 0.04
    /// 说明里最多分开认几样
    private static let mostParts = 12
    /// 认法变了（那句说明、两个数、怎么写成几句）就加一：以前判过、还没放进分类的照新的再判一回
    private static let version = 1

    struct Place: Sendable, Equatable {
        var category: Int64
        var parent: Int64?
        var texts: [String]
    }
    let places: [Place]

    /// all 是图片那一套的全部分类
    init(_ all: [CategoryAPI.Category]) {
        let names = Dictionary(uniqueKeysWithValues: all.map { ($0.id, $0.name) })
        places = all.map { one in
            let title = one.parent.flatMap { names[$0] }.map { "\($0)：\(one.name)" } ?? one.name
            return Place(category: one.id, parent: one.parent, texts: Self.texts(title, note: one.note))
        }
    }

    /// 名字加整句说明，再加说明里分开的几样；没写说明的只有名字。说「不收什么」的那几句不拿去认：写着「不收截图」，认出来的反倒是截图
    static func texts(_ title: String, note: String?) -> [String] {
        let sentences = trimmed((note ?? "").split { "，,；;。".contains($0) || $0.isNewline })
        let said = sentences.filter { one in !refusals.contains { one.hasPrefix($0) } }
        guard !said.isEmpty else { return [title] }
        let whole = said.joined(separator: "，")
        let parts = trimmed((whole.split(separator: "：").last ?? "").split { "、，".contains($0) })
        return ["\(title)：\(whole)"] + (parts.count > 1 ? parts.prefix(mostParts).map { "\(title)：\($0)" } : [])
    }

    /// 一句话这样打头就是说不收什么。认整个词：只看「别」「不」，「别墅」「不锈钢」也会被扔掉
    private static let refusals = ["不收", "不要", "不含", "不包", "不放", "不算", "不是", "别收", "别放", "别要", "除了", "除外"]

    private static func trimmed(_ pieces: [Substring]) -> [String] {
        pieces.map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
    }

    /// 有得比：上一层至少两个
    var comparable: Bool { places.filter { $0.parent == nil }.count > 1 }

    /// 要算向量的几句，同样的只算一回
    var texts: [String] {
        var seen: Set<String> = []
        return places.flatMap(\.texts).filter { seen.insert($0).inserted }
    }

    /// 照什么判的：分类改了名字、说明、上一层，多了、少了一个，都变
    var stamp: String {
        let lines = places.sorted { $0.category < $1.category }.map { "\($0.category)/\($0.parent ?? 0)/\($0.texts.joined(separator: "|"))" }
        return SHA256.hash(data: Data(("\(Self.version)\n" + lines.joined(separator: "\n")).utf8)).map { String(format: "%02x", $0) }.joined()
    }

    /// 这张图放进每个分类有几成把握；likeness 是它和一句话有多像
    func chances(_ likeness: (String) -> Float) -> [Int64: Double] {
        let fits = Dictionary(uniqueKeysWithValues: places.map { ($0.category, $0.texts.map(likeness).max() ?? 0) })
        let tops = places.filter { $0.parent == nil }.map(\.category)
        let children = Dictionary(grouping: places.filter { $0.parent != nil }, by: { $0.parent! }).mapValues { $0.map(\.category) }
        let whole = Dictionary(uniqueKeysWithValues: tops.map { top in (top, (children[top, default: []] + [top]).compactMap { fits[$0] }.max() ?? 0) })
        var found: [Int64: Double] = [:]
        for top in tops {
            let chance = Self.chance(whole, top)
            found[top] = chance
            let family = Dictionary(uniqueKeysWithValues: (children[top, default: []] + [top]).map { ($0, fits[$0] ?? 0) })
            for child in children[top, default: []] { found[child] = min(chance, Self.chance(family, child)) }
        }
        return found
    }

    /// 高出别的里最高的那个多少，换成几成：正好高出 sureLead 是 FilingRecords.sure，正好 unsureLead 是五成
    private static func chance(_ fits: [Int64: Float], _ one: Int64) -> Double {
        guard let mine = fits[one], let rival = fits.filter({ $0.key != one }).values.max() else { return 0 }
        let steep = log(FilingRecords.sure / (1 - FilingRecords.sure)) / Double(sureLead - unsureLead)
        return 1 / (1 + exp(-Double(mine - rival - unsureLead) * steep))
    }
}
