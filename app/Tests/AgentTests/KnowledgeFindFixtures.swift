import Foundation
import Testing
@testable import Agent

// 「找」的检查用的编的知识树：25 个主题，每个一句话、两个方面、三句说法、一段正文、四句问话（一共一百句）。内容全是编的。
enum KnowledgeFindFixtures {
    struct Subject {
        var trunk, name, line: String
        var facets: [String]
        var claims: [String]
        var body: String
        var asks: [String]
    }

    static let subjects: [Subject] = [
        .init(trunk: "厨房", name: "手冲咖啡发酸", line: "酸了先把豆子磨细", facets: ["研磨", "水温"],
              claims: ["发酸先把咖啡豆磨细一点", "浅烘的豆子水温要到九十二度", "闷蒸三十秒让二氧化碳排出来"], body: "一次只改一样，冲一杯尝一杯。",
              asks: ["咖啡喝起来太酸怎么办", "浅烘豆该用多高的水温", "冲之前为什么要闷一会儿", "研磨粗细会不会影响酸味"]),
        .init(trunk: "厨房", name: "青菜炒出水", line: "大火快炒、后放盐", facets: ["火候", "下盐"],
              claims: ["锅烧到冒烟再下青菜", "出锅前才放盐菜不出水", "洗过的菜叶要沥干再炒"], body: "菜多就分两锅炒。",
              asks: ["炒菜老是出一锅水", "盐什么时候放合适", "菜叶洗完能直接下锅吗", "青菜要用大火还是小火"]),
        .init(trunk: "厨房", name: "和面发酵不起来", line: "看酵母和温度", facets: ["酵母", "温度"],
              claims: ["酵母用温水化开，超过四十度会烫死", "发到两倍大就可以排气", "冬天放进烤箱关着门发酵"], body: "盐和酵母别直接碰在一起。",
              asks: ["面团半天发不起来", "化酵母的水要多热", "发到什么程度算好了", "天冷的时候在哪里发面"]),
        .init(trunk: "厨房", name: "冰箱里的菜怎么放", line: "分区、控湿、先进先出", facets: ["分区", "保鲜"],
              claims: ["叶菜用厨房纸包着竖放", "香蕉和番茄不要进冰箱", "熟食放上层生肉放下层"], body: "每周清一次，快过期的摆在外面。",
              asks: ["叶子菜怎么存才不烂", "哪些水果不能冷藏", "生肉该放冰箱哪一层", "冰箱多久整理一回"]),
        .init(trunk: "厨房", name: "菜刀越切越钝", line: "磨刀石定角度", facets: ["磨刀", "养护"],
              claims: ["磨刀石先泡水十分钟", "刀刃和石面保持十五度角", "磨刀棒只能扶直刀口不能开刃"], body: "用完立刻擦干，别泡在水里。",
              asks: ["刀钝了怎么磨", "磨刀石用之前要泡吗", "磨的时候刀要斜多少度", "磨刀棒能把钝刀磨快吗"]),
        .init(trunk: "厨房", name: "熬骨头汤发白", line: "先煎后煮、火要够大", facets: ["处理", "火力"],
              claims: ["骨头冷水下锅焯掉血沫", "先煎一下再加开水汤更白", "保持翻滚的火力脂肪才能乳化"], body: "中途别加冷水。",
              asks: ["怎么把汤熬成奶白色", "焯骨头用冷水还是热水", "煲汤中途能添冷水吗", "汤不白是不是火太小"]),
        .init(trunk: "出行", name: "自行车链条上油", line: "听声音决定", facets: ["清洁", "上油"],
              claims: ["链条发出沙沙声就该上油", "上油前先用布擦掉旧油泥", "雨天骑完当天要擦干"], body: "干地两三百公里一次。",
              asks: ["单车链子多久该保养", "链条响是不是缺油", "下雨骑车回来要做什么", "上链条油之前要洗吗"]),
        .init(trunk: "出行", name: "开车省油", line: "匀速、少急刹", facets: ["驾驶", "车况"],
              claims: ["提前松油门滑行比急刹省油", "胎压偏低油耗会升高", "原地热车超过一分钟纯属浪费"], body: "后备箱别长期放重物。",
              asks: ["怎样开车油耗低", "轮胎气不足费油吗", "冬天要不要原地热车", "车里东西多会不会更耗油"]),
        .init(trunk: "出行", name: "长途飞行不难受", line: "补水、活动、调时差", facets: ["身体", "时差"],
              claims: ["每两小时起来走一走防血栓", "机舱干燥要多喝水少喝酒", "到达前按目的地时间睡觉"], body: "靠过道的座位方便起身。",
              asks: ["坐十几个小时飞机腿肿怎么办", "时差怎么倒得快", "飞机上能喝酒吗", "长途航班选哪个座位好"]),
        .init(trunk: "出行", name: "露营帐篷防潮", line: "地布、通风、选地势", facets: ["选址", "装备"],
              claims: ["帐篷别扎在低洼处", "地布要比帐底小一圈免得接雨水", "睡前拉开通风窗减少结露"], body: "收帐前把外帐晾干。",
              asks: ["野营睡觉地上返潮", "帐篷里面为什么有水珠", "营地应该挑什么位置", "地布尺寸怎么选"]),
        .init(trunk: "出行", name: "跑步配速怎么定", line: "大部分要能说话", facets: ["强度", "恢复"],
              claims: ["轻松跑要能完整说出一句话", "每周里程增加别超过一成", "间歇跑后隔天只做慢跑"], body: "心率表只当参考。",
              asks: ["慢跑应该多快", "跑量每周能加多少", "高强度训练第二天怎么安排", "跑起来喘得说不出话正常吗"]),
        .init(trunk: "出行", name: "游泳换气呛水", line: "水里呼、出水吸", facets: ["呼吸", "身位"],
              claims: ["脸在水下时用鼻子慢慢呼气", "侧头换气一只眼留在水里", "抬头太高腿就会下沉"], body: "先扶池边练呼吸节奏。",
              asks: ["自由泳一换气就喝水", "在水下该怎么出气", "换气时头要抬多高", "游的时候下半身总往下掉"]),
        .init(trunk: "居家", name: "绿植叶子发黄", line: "先看盆土干湿", facets: ["浇水", "光照"],
              claims: ["盆土表面两指深干了再浇", "底盘积水会烂根", "新叶发黄多半是缺铁"], body: "换位置后掉几片叶子是正常的。",
              asks: ["花的叶子黄了是浇多了吗", "植物多久浇一次水", "花盆托盘里的水要倒吗", "嫩叶颜色发浅是什么原因"]),
        .init(trunk: "居家", name: "晚上睡不着", line: "固定起床时间", facets: ["作息", "环境"],
              claims: ["起床时间固定比入睡时间固定更有用", "下午三点后不喝含咖啡因的东西", "躺二十分钟没睡着就起来"], body: "卧室温度二十度左右。",
              asks: ["失眠有什么办法", "几点以后不能喝茶和咖啡", "躺床上翻来覆去怎么办", "周末能不能补觉睡懒觉"]),
        .init(trunk: "居家", name: "家里无线网信号差", line: "路由器放中间高处", facets: ["摆放", "频段"],
              claims: ["路由器别塞进弱电箱里", "穿墙选二点四吉赫兹", "信道拥挤时手动换一个"], body: "两层楼可以加一台做组网。",
              asks: ["房间里无线网总是断", "路由器应该摆在哪", "隔着墙用哪个频段", "邻居的网太多会干扰吗"]),
        .init(trunk: "居家", name: "衣服上的油渍", line: "先去油再下水", facets: ["预处理", "洗涤"],
              claims: ["油渍先滴洗洁精揉一揉", "血渍只能用冷水泡", "洗掉之前不要烘干"], body: "深色衣物翻面洗。",
              asks: ["衬衫沾了油怎么洗掉", "血迹能用热水搓吗", "污渍没洗净可以烘吗", "厨房溅到的油点怎么处理"]),
        .init(trunk: "居家", name: "衣柜收纳总乱", line: "先扔后分、按季换", facets: ["取舍", "分类"],
              claims: ["一年没穿过的衣服先拿出来", "常穿的挂在伸手就到的高度", "抽屉里衣服竖着叠看得见"], body: "换季时只留当季的在外面。",
              asks: ["衣服太多放不下怎么整理", "哪些旧衣该处理掉", "叠衣服怎样一眼找到", "柜子收拾完没几天又乱"]),
        .init(trunk: "居家", name: "猫不爱喝水", line: "多放几处活水", facets: ["器具", "饮食"],
              claims: ["水碗离猫砂盆远一点", "流动的饮水机能让猫多喝", "湿粮能补不少水分"], body: "胡须碰到碗边它会嫌弃。",
              asks: ["猫咪喝水少怎么办", "饮水机有没有用", "猫的水盆放哪里合适", "吃罐头能代替喝水吗"]),
        .init(trunk: "兴趣", name: "拍照构图太呆", line: "让主体偏一点", facets: ["位置", "层次"],
              claims: ["主体放在三分线的交点上", "前景放点东西画面更有纵深", "地平线不要压在正中间"], body: "多走两步换个机位。",
              asks: ["照片怎么构图才好看", "人要站画面正中吗", "风景照显得很平", "海平线放在哪个高度"]),
        .init(trunk: "兴趣", name: "背单词记不住", line: "隔几天再碰一次", facets: ["复习", "语境"],
              claims: ["间隔复习比一天死记有效", "放在句子里记比记词表牢", "睡前看一遍第二天再测"], body: "每天新词别超过二十个。",
              asks: ["单词背了就忘", "一天学多少生词合适", "复习间隔多久好", "只看词汇书行不行"]),
        .init(trunk: "兴趣", name: "钢笔断墨", line: "冲洗笔尖和供墨器", facets: ["清洗", "墨水"],
              claims: ["换墨水颜色前用清水吸排几次", "长期不用要洗干净晾干", "碳素墨容易堵笔尖"], body: "别用酒精泡笔杆。",
              asks: ["钢笔写不出水了", "换一种颜色前要洗笔吗", "什么墨水容易堵", "很久不写字钢笔怎么收"]),
        .init(trunk: "兴趣", name: "阳台种番茄只长叶", line: "控氮、授粉、打杈", facets: ["施肥", "整枝"],
              claims: ["开花后少施氮肥多补钾", "叶腋里的侧芽要掐掉", "没有虫子时用手轻摇花序帮它授粉"], body: "每天要晒六小时以上。",
              asks: ["西红柿不结果光长叶子", "侧枝需要剪吗", "楼上没有蜜蜂怎么授粉", "开花期该上什么肥"]),
        .init(trunk: "兴趣", name: "薄荷越长越稀", line: "勤掐顶、定期分盆", facets: ["修剪", "换盆"],
              claims: ["掐掉顶芽会分出两枝", "根盘满了要分株换盆", "开花前剪一次叶子更香"], body: "水培也能生根。",
              asks: ["薄荷长得又高又稀", "什么时候给薄荷分盆", "摘顶有什么用", "剪下来的枝条能泡水生根吗"]),
        .init(trunk: "兴趣", name: "键盘进灰按键发涩", line: "拔键帽吹刷", facets: ["清灰", "进液"],
              claims: ["拔键帽用拔键器垂直向上", "洒了饮料先断电倒扣", "键帽可以温水泡洗晾透再装"], body: "拆之前拍一张键位照片。",
              asks: ["键盘缝里全是灰怎么清", "水洒到键盘上了", "键帽能不能水洗", "按键按下去弹不回来"]),
        .init(trunk: "兴趣", name: "每月钱花到哪了", line: "先记三个月", facets: ["记账", "预算"],
              claims: ["发工资当天先把储蓄划走", "订阅服务每季度清一次", "大额支出冷静一天再买"], body: "分类别超过八种。",
              asks: ["工资总是月底就没了", "怎么存下钱", "自动续费怎么管", "记账分多少类合适"]),
    ]

    /// 把这些主题长到树上（走拆和沉淀那两步），回主题的号，照 subjects 的先后
    @discardableResult
    static func build(_ library: Library, _ subjects: [Subject]) async throws -> [String] {
        let direction = try #require(try await library.knowledgeDirections().directions.first(where: \.settles))
        var trunks: [String: String] = [:]
        var ids: [String] = []
        for (number, subject) in subjects.enumerated() {
            if trunks[subject.trunk] == nil {
                trunks[subject.trunk] = try await KnowledgeTreeTests.change(library, .init(op: .create, kind: .trunk, name: subject.trunk)).id
            }
            let key = try await KnowledgeLibraryTests.keep(library, "9\(number + 100)", subject.claims.joined(separator: "。"))
            let version = try await library.knowledgeText(of: key).version
            let entry = Knowledge.Split.Entry(
                title: "关于\(subject.name)的笔记", summary: subject.line, stake: nil, fields: [], body: subject.body, media: nil, quotes: [],
                claims: subject.claims.map { .init(text: $0, kind: .method, from: .author, who: nil, quotes: [$0]) })
            _ = try await library.storeSplit(.init(item: key, textVersion: version, direction: direction.id, directionVersion: direction.version,
                                                   model: "编的模型", entries: [entry], none: nil))
            let pending = try #require(try await library.knowledgePending(limit: 50).first)
            let said = pending.claims.map(\.id)
            var steps: [Knowledge.Settle.Step] = [
                .init(op: .topic, to: try #require(trunks[subject.trunk]), name: subject.name, ref: "$t"),
                .init(op: .line, topic: "$t", text: subject.line),
            ]
            for (index, facet) in subject.facets.enumerated() { steps.append(.init(op: .facet, topic: "$t", name: facet, ref: "$f\(index)")) }
            for (index, claim) in subject.claims.enumerated() {
                steps.append(.init(op: .claim, facet: "$f\(min(index, subject.facets.count - 1))", said: said[index], text: claim, kind: .method))
            }
            steps.append(.init(op: .write, facet: "$f0", text: subject.body))
            let settle = Knowledge.Settle(entry: pending.entry, model: "编的模型", ops: steps)
            let reply = try await library.withKnowledge { try $0.settle(settle, at: TestAgent.now) }
            #expect(reply.refused.isEmpty, "编的树没长成：\(reply.refused)")
            let name = subject.name
            let found = try await library.withKnowledge {
                try $0.database.rows("SELECT id FROM kb_nodes WHERE kind = 'topic' AND name = ?", [.text(name)]).first?[0].text
            }
            ids.append(try #require(found))
        }
        return ids
    }
}
