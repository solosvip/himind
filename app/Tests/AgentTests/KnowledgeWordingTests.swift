import Testing
@testable import Agent

// AI 写给用户看的一两句话，末尾的标点（2026-12-24 拿真模型走一回看出来的：同一页里有的说法带句号、有的不带，待归类的理由接出来是「。；」）。话全是编的。
@Suite struct KnowledgeWordingTests {
    @Test("更新记录里提到一句话：长的断在停顿的地方，没有停顿、停顿太靠前的照宽度断；英文窄，多留几个，不从一个词、一个型号中间切开", arguments: [
        ("水温低一点", "「水温低一点」"),
        ("给薄荷浇水看土不看天数：手指插进土里两厘米，干了就浇，一次浇透", "「给薄荷浇水看土不看天数：手指插进土里两厘米…」"),
        ("薄荷叶子发黄先看根：盆底一直有积水的多半是水多，土又干又硬的是缺水", "「薄荷叶子发黄先看根：盆底一直有积水的多半是水多…」"),
        ("春天，把盆搬到一天能晒到四个小时以上太阳的窗边去养着", "「春天，把盆搬到一天能晒到四个小时以上太阳的窗边…」"),
        ("tidepool 做的 Nimbus-35B-A3B 三档都比原来的快", "「tidepool 做的 Nimbus-35B-A3B 三档都比原来的快」"),
        ("tidepool 做 Nimbus-35B-A3B 的时候改完权重又跑了一遍 Fresh-Post-Edit 校准", "「tidepool 做 Nimbus-35B-A3B 的时候改完权重又跑…」"),
        ("把盆搬到一天能晒到四个小时的 South-Facing-Window 旁边养着", "「把盆搬到一天能晒到四个小时的…」"),
        ("Water-The-Basil-Only-When-The-Top-Two-Centimetres-Are-Dry", "「Water-The-Basil-Only-When-The-Top-Two-Centimet…」"),
    ]) func brief(_ text: String, _ shown: String) {
        #expect(KnowledgeTurn.brief(text) == shown)
    }

    @Test("一句的不带句号，分了几句的带上；断在冒号、逗号上的去掉；感叹号、问号照旧", arguments: [
        ("滴快了就磨细一格。", "滴快了就磨细一格"),
        ("滴快了就磨细一格", "滴快了就磨细一格"),
        ("先磨细。再提水温", "先磨细。再提水温。"),
        ("先磨细。再提水温。", "先磨细。再提水温。"),
        ("作者常用这条提示词，让 AI 说该先改哪样：", "作者常用这条提示词，让 AI 说该先改哪样"),
        ("水温要够，", "水温要够"),
        ("要不要先烫滤纸？", "要不要先烫滤纸？"),
        ("他说「太酸了。」", "他说「太酸了。」"),
        ("15 克粉配 240 克水（1:16）。", "15 克粉配 240 克水（1:16）"),
        ("", ""),
    ]) func ended(_ said: String, _ shown: String) {
        #expect(KnowledgeWording.ended(said) == shown)
    }

    @Test("更新记录一回写成一行：挨着的同一个动作只写一遍", arguments: [
        (["补充「水温」", "补充「粗细」", "写成正文"], "补充「水温」「粗细」；写成正文"),
        (["重写「水温」「粗细」", "补充「豆子」", "重写「一句话」"], "重写「水温」「粗细」；补充「豆子」；重写「一句话」"),
        (["「92 度更甜」新增一条补充", "「磨细一格」新增一条补充"], "「92 度更甜」新增一条补充；「磨细一格」新增一条补充"),
        (["把「水温」移到「冲煮」", "把「粗细」移到「磨豆」"], "把「水温」移到「冲煮」；把「粗细」移到「磨豆」"),
    ]) func did(_ parts: [String], _ shown: String) {
        #expect(KnowledgeWording.did(parts) == shown)
    }

    @Test("几截接成一句：每截自己带的句号先去掉，空的不接") func joined() {
        #expect(KnowledgeWording.joined(["只有这一句，撑不起一页。", "还差一条讲怎么存豆子的。"]) == "只有这一句，撑不起一页；还差一条讲怎么存豆子的")
        #expect(KnowledgeWording.joined(["只有这一句。", ""]) == "只有这一句")
        #expect(KnowledgeWording.joined(["先看过。没有像的", "还差一条"]) == "先看过。没有像的；还差一条。")
    }

    @Test("一句看法写是谁的：转述别人的写那个人，发帖人只算转述（防：别人的看法记在发帖人头上）；英文名和汉字空一格，挨着标点的不空", arguments: [
        ("小林", false, nil, "小林的个人观点"),
        ("Ann Lee", false, nil, "Ann Lee 的个人观点"),
        ("", false, nil, "个人观点"),
        ("小林", true, "老周", "个人观点，出自老周，小林转述"),
        ("tester", true, "Ann Lee", "个人观点，出自 Ann Lee，tester 转述"),
        ("tester", true, "Ann（@ann）的推文", "个人观点，出自 Ann（@ann）的推文，tester 转述"),
        ("", true, "3 号辩手", "个人观点，出自 3 号辩手"),
        ("老周", true, "老周", "个人观点，出自老周"),
        ("小林", true, nil, "个人观点，小林转述"),
        ("", true, nil, "个人观点"),
    ] as [(String, Bool, String?, String)]) func opinion(_ author: String, _ relayed: Bool, _ who: String?, _ shown: String) {
        #expect(KnowledgeWording.opinion(of: author, relayed: relayed, who: who) == shown)
    }

    @Test("只有一处来源的写是谁：英文名两头空一格，名字带括号、带表情的那一头不空", arguments: [
        ("小林", "仅小林一处来源"), ("Ann Lee", "仅 Ann Lee 一处来源"), ("小林AI", "仅小林AI 一处来源"), ("小饭（@fan）", "仅小饭（@fan）一处来源"),
        ("🍵小林", "仅🍵小林一处来源"), ("", "仅一处来源"), (nil, "仅一处来源"),
    ] as [(String?, String)]) func alone(_ name: String?, _ shown: String) {
        #expect(KnowledgeWording.alone(name) == shown)
    }

    @Test("以前写下的照现在的写法重写；后面跟着的话留着；AI 写的、别人的名字对不上的不动", arguments: [
        ("tester的个人观点", "个人观点，出自老周，tester 转述"),
        ("个人观点", nil),
        ("仅tester一处来源", "仅 tester 一处来源"),
        ("仅老周一处来源，未上网查证", "仅老周一处来源，未上网查证"),
        ("仅tester一处来源，未找到可核实的出处", "仅 tester 一处来源，未找到可核实的出处"),
        ("小满的个人观点", nil),
        ("作者自己测的，没找到别人复测", nil),
    ] as [(String, String?)]) func renamed(_ why: String, _ shown: String?) {
        #expect(KnowledgeWording.renamed(why, author: "tester", relayed: true, who: "老周") == shown)
    }
}
