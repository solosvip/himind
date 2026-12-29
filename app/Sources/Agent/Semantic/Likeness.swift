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

    /// best 是最像的那一段的分数；一段都没有是 nil
    init(_ best: Float?) {
        let best = best ?? -1
        self = best < Self.least ? .none : best < Self.enough ? .near : .clear
    }
}
