import Foundation

// 按意思找到的够不够像（待定第 260 张）。照意思排，没收过的事也总有个最像的，不划条线就是一整页不相干的。
// 搜收藏（SemanticSearch）、知识库里的「找」（KnowledgeFinder）用同一条线，给其他 AI 的入口跟着它们；一字不差有的不看这条线。
enum Likeness: Sendable {
    /// 最像的也不像：按意思找到的都不算
    case none
    /// 最像的也说不准是不是：照列，在最前面说一声
    case near
    case clear

    /// 拿真模型（Qwen3-VL-Embedding-2B）、真资料库量的，比的是最像的那一段字：
    /// - 该找到的 154 句（照着一条收藏写的整句话、两三个字的短词，照着一个主题写的问话），最低的一句 0.54；
    /// - 没收过的 194 句（居家的事、同一个圈子里的事，整句的、短词的），搜收藏时近八成低于 0.53，到 0.62 的不到 2%；
    ///   知识库里都是短句，短词容易撞上，低于 0.53 的近一半，到 0.62 的 8%。
    /// 减掉每一段「平时有多像」、整体居中、换成「比平均高出多少」，都没有直接看分数分得开。
    /// 图片和视频画面没量过，不照它。换了向量模型要重新量
    static let least: Float = 0.53, enough: Float = 0.62

    /// 两段算好的向量有多像：对应相乘再加起来（向量服务回的长度都是 1）
    static func between(_ one: [Float], _ other: [Float]) -> Float {
        var sum: Float = 0
        for at in 0..<min(one.count, other.count) { sum += one[at] * other[at] }
        return sum
    }

    /// 收藏的段切短以后（Passages.shortened，搜索第 10 张）分数整个高了一截，「对得上」那条跟着抬；least 两边还是一样。
    /// 拿公开长文量过，两套各 90 句该找到的、90 句没收过的（一套一篇讲一件事，一套一篇讲十件）：
    /// 该找到的，够得上 least 的从 127 句到 178 句，到这条线的从 75 句到 116 句；
    /// 没收过的，够不上 least 的从 162 句到 156 句，到这条线的从 6 句到 5 句（多列的几句都说了「比较接近」）
    static let enoughOfItem: Float = 0.66

    /// best 是最像的那一段的分数；一段都没有是 nil
    init(_ best: Float?, enough: Float = Self.enough) {
        let best = best ?? -1
        self = best < Self.least ? .none : best < enough ? .near : .clear
    }

    // MARK: - 一句话拆开了按字找的（搜索第 10 张）

    /// 对上几成（ItemPages.Asked.score）才列、才算对得上、才跟按意思找到的掺着排；一小截里至少对上几截，只对上一截的多半是碰巧。
    /// 拿上面那些问话量过：没收过的，到 half 的十句里一句，不到 some 的十句里七句
    static let some = 0.3, half = 0.5, sure = 0.7, apart = 2

    /// asked 是最对得上的那条
    init(_ asked: ItemPages.Asked?) {
        guard let asked, asked.words >= Self.apart, asked.score >= Self.some else {
            self = .none
            return
        }
        self = asked.score >= Self.half ? .clear : .near
    }
}
