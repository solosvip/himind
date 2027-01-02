import Foundation

/// 一页写好、对过原文的（知识库第 42 张）：KeepProof 照它交来的 KeepPage 弄成这样，KnowledgeStore+Keep 写进知识树
struct KeepDraft: Equatable, Sendable {
    /// 一处出处：哪条收藏里的哪一句
    struct Cite: Equatable, Sendable {
        var key: String
        /// 在原文里核对到的那一句；没有的，是照抄旧的那一句原来的出处
        var quote: KeptQuote?
        /// 是作者转述别人说的：谁
        var who = ""
        /// 光凭这一句就撑得住整行
        var isWhole = true
    }

    /// 页上原来的一句：换成这一行、又有人这么说、拿掉
    enum Was: Equatable, Sendable { case changed(String), same(String), gone(String) }

    struct Row: Equatable, Sendable {
        var label = ""
        var text: String
        var kind = Knowledge.Kind.fact
        /// 空着的是 AI 自己补的
        var cites: [Cite] = []
        var cells: [String] = []
        var was: Was?
        /// 为什么换掉、拿掉
        var why = ""
    }

    struct Section: Equatable, Sendable {
        var name: String
        var rows: [Row] = []
        var head: [String] = []
    }

    /// 能原样拿来用的一份；id 是页上已经有的那一份，换成这样
    struct Handy: Equatable, Sendable {
        var id: String?
        var handy: KeepPage.Handy
    }

    /// 改的是哪一页；从头写的是 nil
    var topic: String?
    var name: String
    var line: String
    /// 新的一页放在哪根主干下面
    var trunk = ""
    var sections: [Section] = []
    var handy: [Handy] = []
    var shots: [String] = []
    /// 和原文对不上、没写进去的有几行
    var dropped = 0

    var isEmpty: Bool { sections.allSatisfy(\.rows.isEmpty) && handy.isEmpty }
    /// 出处里用到了哪几条
    var keys: [String] { sections.flatMap(\.rows).flatMap(\.cites).map(\.key) }
}

/// 写进知识树以后：哪一页，各动了几条
struct KeepDone: Equatable, Sendable {
    var topic: String
    var name = "", trunk = ""
    var isNew = false
    var added = 0, changed = 0, gone = 0
    /// 又有人这么说，只添了出处的
    var same = 0
    /// 他自己改过的，没有动
    var held = 0
    /// AI 自己补的
    var own = 0
    var dropped = 0

    /// 更新记录里写的后半句
    var did: String {
        if isNew { return "写成这一页" }
        let did = [added > 0 ? "多了 \(added) 条" : nil, changed > 0 ? "改了 \(changed) 条" : nil, gone > 0 ? "去掉 \(gone) 条" : nil,
                   same > 0 ? "\(same) 条又有人这么说" : nil].compactMap(\.self)
        return did.isEmpty ? "改了说明" : did.joined(separator: "，")
    }

    /// 写完在聊天里答的那一句
    var told: String {
        var parts = [isNew ? "写好了，放在知识树的「\(trunk)」下面。" : "改好了：\(did)，别的没动。"]
        if changed > 0 { parts.append("点「改过」能看到原来怎么写的。") }
        if own > 0 { parts.append("我自己补的 \(own) 条，行末都写明了。") }
        if held > 0 { parts.append("有 \(held) 条是你自己改过的，没有动。") }
        if dropped > 0 { parts.append("有 \(dropped) 行和原文对不上，没有写进去。") }
        return parts.joined() + AssistantCites.Cite(key: topic).mark
    }
}
