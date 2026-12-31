import Foundation

// 选用一个接口的向量模型以前先试一回（待定第 303 张）：看它连不连得上、找得准不准，顺便把它的分数换算到本机模型那把尺子上。
// 「对得上」「比较接近」「相近的项目」那几条线（Likeness、RelatedProjects、KnowledgeFinder+Uses）都是照本机的 Qwen3-VL-Embedding-2B 量的，
// 各家的分数高低差得远，照原样用会把该找到的说成没有。
// 做法：十二组编的话，每组一句问话、答得上的一段、换个说法再说一遍的一段、同一个圈子里答不上的一段。它算一遍，拿「对的平均几分、不相干的平均几分」
// 和本机的对齐，中间照比例换算。拿一个三百兆的小模型和公开文章的考题试过：该找到的 90 句，照原样只有 20 句算对得上，换算以后 66 句，本机自己 69 句；
// 没收过的 90 句，换算以后挡得住 65 句，本机 71 句。
enum VectorTrial {
    struct Case: Sendable {
        let asks, answer, again, beside: String
    }

    /// 本机那个模型量的：问话和答得上的、和不相干的；同一件事两种说法、两件不相干的事
    static let local = (asked: (right: Float(0.742), wrong: Float(0.278)), alike: (right: Float(0.846), wrong: Float(0.355)))
    /// 十二句问话里，自己那段答案排第一的至少几句才算能用；本机十二句全对
    static let least = 9

    /// 试出来的：一段几个数、两种换算
    struct Measured: Sendable, Equatable {
        var dimensions: Int
        var asked: VectorScale
        var alike: VectorScale
    }

    static func run(_ vectors: OnlineVectors) async throws(AIClient.Failure) -> Measured {
        var texts: [String] = []
        for one in cases { texts += [one.answer, one.beside] }
        let asks = try await strictly(vectors, cases.map(\.asks), asking: SemanticSearch.instruction)
        let told = try await strictly(vectors, texts, asking: nil), again = try await strictly(vectors, cases.map(\.again), asking: nil)
        guard let measured = measure(asks: asks, told: told, again: again) else {
            throw .init(message: "这个模型不适合用来语义搜索：试了 \(cases.count) 句，多数没有找到对应的内容。请换一个支持中文的向量模型")
        }
        return measured
    }

    /// 试的时候一段都不能少：哪段不收就是没试成
    private static func strictly(_ vectors: OnlineVectors, _ texts: [String], asking: String?) async throws(AIClient.Failure) -> [[Float]] {
        var all: [[Float]] = []
        for start in stride(from: 0, to: texts.count, by: OnlineVectors.batch) {
            all += try await vectors.once(Array(texts[start..<min(start + OnlineVectors.batch, texts.count)]), asking)
        }
        return all
    }

    /// told 是每组两段：答得上的、答不上的。找不准的、对的分数不比不相干的高的是 nil
    static func measure(asks: [[Float]], told: [[Float]], again: [[Float]]) -> Measured? {
        guard let dimensions = asks.first?.count, told.first?.count == dimensions, again.first?.count == dimensions else { return nil }
        func compare(_ from: [[Float]]) -> (right: Float, wrong: Float, first: Int) {
            var right: [Float] = [], wrong: [Float] = [], first = 0
            for (at, one) in from.enumerated() {
                let scores = told.map { Likeness.between(one, $0) }
                right.append(scores[at * 2])
                wrong += scores.indices.filter { $0 / 2 != at }.map { scores[$0] }
                if scores.max() == scores[at * 2] { first += 1 }
            }
            return (right.reduce(0, +) / Float(right.count), wrong.reduce(0, +) / Float(wrong.count), first)
        }
        func scale(_ got: (right: Float, wrong: Float, first: Int), _ want: (right: Float, wrong: Float)) -> VectorScale? {
            guard got.right - got.wrong > 0.02 else { return nil }
            let times = (want.right - want.wrong) / (got.right - got.wrong)
            return VectorScale(times: times, plus: want.right - times * got.right)
        }
        let asked = compare(asks)
        guard asked.first >= least, let one = scale(asked, local.asked), let other = scale(compare(again), local.alike) else { return nil }
        return Measured(dimensions: dimensions, asked: one, alike: other)
    }

    static let cases: [Case] = [
        .init(asks: "番茄炒蛋怎么炒才嫩",
              answer: "鸡蛋里加一勺清水打散，油温六成热下锅，刚凝固就盛出来；番茄单独炒出汁，再把蛋倒回去翻两下，蛋就是嫩的。",
              again: "想要鸡蛋软，关键是火候：蛋液兑点水，七八成凝固就关火出锅，番茄炒出沙以后再合到一起。",
              beside: "炖牛腩要用冷水下锅焯水，撇掉浮沫以后换热水小火慢炖两个小时，盐最后放，肉才不会柴。"),
        .init(asks: "绿萝叶子发黄是什么原因",
              answer: "绿萝黄叶多半是浇水太勤把根泡坏了。等盆土表面两厘米干透再浇，黄掉的叶子剪掉，放到散光的窗边，两周就缓过来。",
              again: "养绿萝发现叶子变黄，先别施肥，多数是浇多了水。土干了再浇，把黄叶摘掉，搬到有散射光的地方。",
              beside: "多肉夏天要断水遮阴，中午别晒，晚上开窗通风；等早晚凉下来再一点点恢复浇水。"),
        .init(asks: "自行车链条老是掉",
              answer: "骑车时链条往外掉，先看后拨的限位螺丝，顺时针拧半圈把行程收住；再检查链条有没有拉长，超过百分之零点七五就该换。",
              again: "掉链子的常见原因有两个：后拨限位没调好，或者链条用太久被拉长。前者拧螺丝，后者直接换新的。",
              beside: "刹车片磨到只剩一毫米就要换。换完在平地上慢慢捏刹车二十次，让新片和碟片磨合。"),
        .init(asks: "how to undo the last git commit but keep the changes",
              answer: "Run git reset --soft HEAD~1. The commit disappears from the history while every edited file "
                + "stays staged, so you can fix the message or split it into smaller commits.",
              again: "To redo your most recent commit, use a soft reset to the previous one: history moves back by one, "
                + "but all of your edits remain in the staging area.",
              beside: "Use git bisect to find the commit that introduced a bug: mark one good revision and one bad revision, "
                + "then test the versions it checks out for you."),
        .init(asks: "第一次去京都住哪里方便",
              answer: "头一回到京都，住四条河原町或者京都站附近最省事：去清水寺、伏见稻荷都不用换两次车，晚上吃饭的地方也多。",
              again: "京都新手住宿建议选车站周边或河原町一带，交通枢纽近，去主要寺庙神社基本一趟车，周围餐馆也密集。",
              beside: "冰岛环岛自驾要十天左右，冬天只跑南岸，出发前每天早上看一眼路况网站，封路是常有的事。"),
        .init(asks: "普通人怎么开始存钱",
              answer: "发工资当天先转走两成到另一张卡，剩下的才拿来花。先攒够六个月生活费放在随时能取的地方，再考虑买基金。",
              again: "存钱的顺序是先存后花：工资一到账就划走两成，备够半年开销的应急钱，剩下的再去做投资。",
              beside: "二手房过户要先结清物业费和水电费，双方带身份证到登记大厅取号，当天就能拿到受理单。"),
        .init(asks: "晚上拍照糊怎么办",
              answer: "夜里手持拍照发虚，是快门太慢。把感光度提到三千二，快门保持在一百二十五分之一秒以上，身体靠着墙，连拍三张挑一张。",
              again: "弱光下照片发虚通常不是对焦问题，而是曝光时间太长。提高感光度换更快的快门，再找东西靠稳，多拍几张。",
              beside: "拍人像时让模特站在窗边侧对光线，用一张白纸在另一侧补光，脸上的阴影就柔和了。"),
        .init(asks: "总是半夜醒来睡不着",
              answer: "半夜醒了别看手机，也别躺着数时间。起来坐到昏暗的地方，等有睡意再回床上；白天的咖啡中午以后就停。",
              again: "夜里睡到一半醒来，越看时间越清醒。不如离开床，在暗处待一会儿，困了再睡；下午以后不要再喝咖啡。",
              beside: "跑步后小腿酸，用泡沫轴从脚踝往上慢慢滚三分钟，再把脚后跟踩在台阶边上往下压，每边三十秒。"),
        .init(asks: "按钮颜色怎么选才显眼又不刺眼",
              answer: "一个页面只留一种强调色，只给最重要的那颗按钮用。背景越素，它越不需要鲜艳；对比度到四点五比一，字就看得清。",
              again: "界面里的强调色只用一种，并且只留给主要操作。底色干净时不需要很艳，保证文字对比度达到四点五就行。",
              beside: "标题和正文用同一种字体的两个粗细就够了，行高取字号的一点五倍，一行别超过三十五个字。"),
        .init(asks: "猫不肯喝水有什么办法",
              answer: "猫不爱喝水，把水碗和饭盆分开放，在家里多摆三四个宽口浅碗，或者换成流动的饮水机，罐头里再拌两勺温水。",
              again: "想让猫多喝水：水碗离食物远一点，多放几处，用宽而浅的碗或会流动的饮水器，湿粮里也可以加水。",
              beside: "小狗出门乱叫，先在家门口练：听到动静没叫就给一粒零食，每天五分钟，一周以后再带到楼下。"),
        .init(asks: "写文章开头总是写不好",
              answer: "开头别铺垫，直接写读者碰到的那件具体的事，第二句就说这篇能帮他解决什么。写完把第一段整个删掉，常常第二段才是真正的开头。",
              again: "好的开头从读者的具体处境写起，马上告诉他读完能得到什么。初稿写好后试着删去第一段，往往更好。",
              beside: "采访前先列十个问题，见面只问前三个，剩下的时间顺着对方的话往下追，录音回去当天就整理。"),
        .init(asks: "为什么要把会议改成异步的",
              answer: "Most status meetings can become a written update. Each person posts what changed and what is blocked before noon; "
                + "people in other time zones read it when they start, and only real decisions need a call.",
              again: "Replace recurring check-ins with short written notes: what moved, what is stuck. Everyone reads them "
                + "in their own hours, and you meet live only when a decision is needed.",
              beside: "To hire a good designer, ask for the messy middle of a project instead of the final screens, "
                + "and listen for how they changed their mind."),
    ]
}
