import Foundation
import Shared
import Testing
@testable import Agent

// 图片和分类怎么比（图片页第 02 张）：说明怎么拆成几句、高出多少算有把握、子分类怎么跟着上一层比。
@Suite struct PhotoMatchTests {
    private func one(_ id: Int64, _ name: String, note: String? = nil, under parent: Int64? = nil) -> CategoryAPI.Category {
        CategoryAPI.Category(id: id, name: name, initials: "", parent: parent, note: note, source: "image")
    }

    private func close(_ a: Double?, _ b: Double) -> Bool { a.map { abs($0 - b) < 0.01 } ?? false }

    @Test("说明里隔开的几样各写一句，冒号前面那截不算一样；没写说明的只有名字；子分类带上一层的名字")
    func texts() {
        #expect(PhotoMatch.texts("照片", note: nil) == ["照片"])
        #expect(PhotoMatch.texts("照片", note: "相机拍的照片：人物、风景，食物") == ["照片：相机拍的照片：人物、风景，食物", "照片：人物", "照片：风景", "照片：食物"])
        #expect(PhotoMatch.texts("灵感", note: "配色好看的") == ["灵感：配色好看的"], "只有一样的不再单写一句")
        #expect(PhotoMatch.texts("灵感", note: "配色\n排版。") == ["灵感：配色，排版", "灵感：配色", "灵感：排版"], "一行一样也算隔开")
        #expect(PhotoMatch.texts("照片", note: "人物、风景；不收截图、表情包") == ["照片：人物、风景", "照片：人物", "照片：风景"], "防：写着不收截图，截图反倒最像")
        #expect(PhotoMatch.texts("照片", note: "不收截图") == ["照片"])
        #expect(PhotoMatch.texts("房子", note: "别墅、城堡，不锈钢厨房") == ["房子：别墅、城堡，不锈钢厨房", "房子：别墅", "房子：城堡", "房子：不锈钢厨房"], "防：「别墅」当成「别收」扔了")
        #expect(PhotoMatch.texts("灵感", note: (1...40).map { "第\($0)样" }.joined(separator: "、")).count == 13, "防：说明写得很长，一张图要比上百句")
        #expect(PhotoMatch([one(1, "照片"), one(2, "猫", under: 1)]).places.map(\.texts) == [["照片"], ["照片：猫"]])
    }

    @Test("看高出第二名多少：高出 0.10 够直接放，0.04 是五成，并排的、垫底的都不到五成；分数高低不算数")
    func leads() {
        let match = PhotoMatch([one(1, "甲"), one(2, "乙"), one(3, "丙")])
        for base: Float in [0.05, 0.40] {
            let sure = match.chances { ["甲": base + 0.101, "乙": base, "丙": base - 0.05][$0]! }
            #expect(sure[1]! >= FilingRecords.sure && sure[2]! < FilingRecords.unsure && sure[3]! < FilingRecords.unsure, "\(sure)")
            let maybe = match.chances { ["甲": base + 0.041, "乙": base, "丙": base][$0]! }
            #expect(maybe[1]! >= FilingRecords.unsure && maybe[1]! < FilingRecords.sure, "\(maybe)")
            #expect(match.chances { ["甲": base + 0.02, "乙": base, "丙": base][$0]! }.values.allSatisfy { $0 < FilingRecords.unsure }, "防：差一点点也说可能是")
        }
    }

    @Test("说明里的几样取最像的那一样：整句不像，其中一样像就算")
    func bestPart() {
        let match = PhotoMatch([one(1, "照片", note: "拍的：人物、食物"), one(2, "海报")])
        let chances = match.chances { ["照片：食物": 0.4, "海报": 0.2][$0] ?? 0.05 }
        #expect(chances[1]! >= FilingRecords.sure, "\(chances)")
    }

    @Test("子分类替上一层挣分；里面比得出来才放子分类，比不出来放上一层；上一层没把握，子分类也没有")
    func children() {
        let all = [one(1, "照片"), one(2, "猫", under: 1), one(3, "狗", under: 1), one(4, "海报")]
        let match = PhotoMatch(all)
        let questions = all.map { Library.FilingWork.Question(category: $0.id, parent: $0.parent, text: "") }
        func chosen(_ fits: [String: Float]) -> [Int64] {
            let chances = match.chances { fits[$0] ?? 0 }
            return AutoFiler.chosen(questions, questions.map { chances[$0.category] })
        }
        #expect(chosen(["照片：猫": 0.5, "照片：狗": 0.2, "照片": 0.15, "海报": 0.2]) == [2])
        #expect(chosen(["照片：猫": 0.5, "照片：狗": 0.48, "照片": 0.15, "海报": 0.2]) == [1], "猫狗分不清：先放进照片")
        #expect(chosen(["照片：猫": 0.5, "照片：狗": 0.2, "照片": 0.15, "海报": 0.48]) == [], "防：子分类在里面赢得多，外面其实没把握，也放进去")
        #expect(close(match.chances { ["照片：猫": 0.5, "海报": 0.4][$0] ?? 0 }[1], 0.9))
    }

    @Test("只有一个上一层的分类时没得比；改名、改说明、多一个分类都算变了，换图标、换先后不算")
    func stamps() {
        #expect(!PhotoMatch([]).comparable && !PhotoMatch([one(1, "照片"), one(2, "猫", under: 1)]).comparable)
        let was = PhotoMatch([one(1, "照片"), one(2, "海报")])
        #expect(was.comparable)
        #expect(PhotoMatch([one(1, "相片"), one(2, "海报")]).stamp != was.stamp)
        #expect(PhotoMatch([one(1, "照片", note: "拍的"), one(2, "海报")]).stamp != was.stamp)
        #expect(PhotoMatch([one(1, "照片"), one(2, "海报"), one(3, "插画")]).stamp != was.stamp)
        #expect(PhotoMatch([one(2, "海报"), one(1, "照片")]).stamp == was.stamp, "防：拖一下顺序，全部图片重判一遍")
    }
}
