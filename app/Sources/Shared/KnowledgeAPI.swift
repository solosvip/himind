import Foundation

// 知识库（收藏 → 知识库 → 知识树）：收藏照用户挑的「拆解方向」拆成一份份条目，这是知识库；条目里的说法沉淀到一棵树上，这是知识树。
// 网页经外框转过来，后台只收不带 Origin 的。读的几条都是 GET；改只有一个门：POST change（用户改了什么都走它，每改一次算一回，能退）。
// 每条回什么，照 app/Tests/Samples/knowledge/ 里同名的那份样例；类型在后台的 Agent/Knowledge/Messages（只有后台写它，外框原样转）。
public enum KnowledgeAPI {
    /// 全部拆解方向，照用户排的先后
    public static let directions = "/v1/knowledge/directions"
    /// 整棵树：左栏和全景用
    public static let tree = "/v1/knowledge/tree"
    /// ?id=&rows= 一个主干、分支、下级分支的那一页：下一层各是什么、各给前几个主题
    public static let branch = "/v1/knowledge/branch"
    /// ?id=&offset=&limit= 一处底下的主题，一段一段要
    public static let topics = "/v1/knowledge/topics"
    /// ?id= 一个主题的一页
    public static let topic = "/v1/knowledge/topic"
    /// ?direction=&group=&offset=&limit= 一个方向下的条目
    public static let entries = "/v1/knowledge/entries"
    /// ?id= 一个条目
    public static let entry = "/v1/knowledge/entry"
    /// ?key=来源/平台编号 一条收藏拆出了什么、长进了哪几个主题
    public static let item = "/v1/knowledge/item"
    /// ?key=来源/平台编号 一条收藏的原文，长在树上的几句标在字上：站不站得住、为什么、写进了哪儿
    public static let original = "/v1/knowledge/original"
    /// ?offset=&limit= 待归类
    public static let waiting = "/v1/knowledge/waiting"
    /// ?offset=&limit= 最近更新
    public static let recent = "/v1/knowledge/recent"
    /// 用户改一样东西，正文照样例 changes.json
    public static let change = "/v1/knowledge/change"
    /// ?q=&wait=1 在知识库里找：主题、树上的说法、条目三串（样例 find.json）。带 thinking 的带 wait=1 再问一次
    public static let find = "/v1/knowledge/find"
    /// 「拆」：GET 进度、POST 开始；下面几样照样例 extract.json（知识库第 02 张）
    public static let extract = "/v1/knowledge/extract"
    public static let extractPlan = "/v1/knowledge/extract/plan"
    public static let extractCancel = "/v1/knowledge/extract/cancel"
    public static let extractRetry = "/v1/knowledge/extract/retry"
    /// AI 回了话、读不懂的那一回的原话
    public static let extractHeard = "/v1/knowledge/extract/heard"
    /// 试跑：POST 开始、GET 看拆成什么样，什么都不存
    public static let extractTry = "/v1/knowledge/extract/try"
    /// 每存一条自己读一遍：GET 开没开、读到哪了、花了多少，POST {"action": …} 开关、补读以前的（样例 study.json）
    public static let study = "/v1/knowledge/study"
    /// ?sources=&categories= 以前收的、还没读过的有多少条，每个来源、分类各几条；挑几样用逗号隔开，不写是都要
    public static let studyOlder = "/v1/knowledge/study/older"
    public static let extracts: Set<String> = [extract, extractPlan, extractCancel, extractRetry, extractHeard, extractTry]

    public static let paths: Set<String> = [directions, tree, branch, topics, topic, entries, entry, item, original, waiting, recent, change, find, study,
                                             studyOlder]
}
