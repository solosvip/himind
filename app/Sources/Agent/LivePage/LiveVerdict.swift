import Foundation

/// 断网试放几秒以后，算不算放得好的会动的网页（网页这条线第 09 张）。三条都过才留源代码，过不了的照旧用定格的原版：
/// 字没少（离不开网站的，断了网只剩一句「载入失败」）、没有一片白、自己在动或者第一屏有一大块画布。
struct LiveVerdict: Equatable {
    /// 保存时看得见几个字；试放时看得见几个字，几回里最多的
    let words: Int
    let shown: Int
    /// 试放时字数变了多少：几回里最多的减最少的
    var changed = 0
    /// 前后两张画面差了百分之几，几回里最大的
    let moved: Double
    /// 画面里不是底色的占百分之几
    let drawn: Double
    /// 第一屏里最大的画布占百分之几
    let canvas: Double
    /// 三秒里网页自己画了几帧，平常两百帧上下
    var frames = 200

    static let leastWords = 0.9
    /// 一步步讲的、一个字一个字打出来的，放到哪一步字数都不一样，够一半就行
    static let leastWordsTelling = 0.5
    static let leastChanged = 0.01
    static let leastMoved = 0.3
    static let leastDrawn = 1.0
    static let leastCanvas = 25.0
    static let leastFrames = 30

    var plays: Bool {
        Double(shown) >= Double(words) * (tells ? Self.leastWordsTelling : Self.leastWords) && !blank && moves
    }

    /// 看到第几秒了还没放好，要不要接着看：在动的、字在变的，字可能还没打完，看满一分钟；还是一片白的，开场可能没到，等到第 20 秒
    /// （断了网就放不出来的多半一直白着，别让后面排着的也等一分钟）；不动也不变的再看也一样
    func waits(at second: Int) -> Bool { !plays && (moves || tells || (blank && second < 20)) }

    private var blank: Bool { drawn < Self.leastDrawn }

    private var moves: Bool { moved >= Self.leastMoved || canvas >= Self.leastCanvas }

    /// 字自己在变。倒数几秒那样只变一两个字的不算
    private var tells: Bool { changed >= 5 && Double(changed) >= Double(words) * Self.leastChanged }

    /// 算不算数：电脑太忙，画面推不动，会动的也像不动（2026-12-23 虚拟机跑着检查时，六份会动的全判错过）。这种的过会儿再试
    var counts: Bool { plays || frames >= Self.leastFrames }
}
