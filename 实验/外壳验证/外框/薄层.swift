import AppKit

// 照 Craft 给侧边栏玻璃压一层极淡的黑。Craft 自己的侧边栏是：它的玻璃 + 一层半透明的浅色（代码里叫假染色层），
// 但它的玻璃和我们用的系统侧边栏玻璃不是一种，照搬那层浅色对不上，只能量：
// Craft 和实验窗口摆在同一个位置、一样大，后面轮流垫纯黑、白、红、绿、蓝、灰六种颜色，底板换成 craft 那种以后，
// 我们的系统侧边栏玻璃比 Craft 的亮一点（前台约亮 2%，后台约亮 3%）。盖一层黑：
//   前台 1.5%：六种底色每个通道误差在 ±2.5 个色阶以内（Craft 稍暖一点，红色通道差得最多）；
//   后台 3%：系统玻璃压成一块平的颜色，误差 ±1 个色阶。
// 只是看的，点击穿过去；放在侧边栏内容的最底下

@MainActor
final class SideVeil: NSView {
    static let activeColor = NSColor(srgbRed: 0, green: 0, blue: 0, alpha: 0.015)
    static let inactiveColor = NSColor(srgbRed: 0, green: 0, blue: 0, alpha: 0.03)

    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
        layer?.cornerRadius = 18          // 和侧边栏玻璃一样：顺滑曲线、半径 18（两边都实测过）
        layer?.cornerCurve = .continuous
        paint()
    }
    required init?(coder: NSCoder) { fatalError() }

    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    /// 窗口在不在前台：系统玻璃自己跟着变，这层也跟着换深浅
    var isActive = true { didSet { paint() } }
    private func paint() { layer?.backgroundColor = (isActive ? Self.activeColor : Self.inactiveColor).cgColor }
}

// 侧边栏投在底板上的那圈淡影子，只在窗口退到后台时补上。前台时系统侧边栏玻璃自己带一圈，和 Craft 的几乎一样
// （白底上离侧边栏 1 点暗 10 个色阶，越远越淡，30 点外没了）；退到后台系统把它收掉了，Craft 的侧边栏是自己画的，影子一直在，
// 后台时我们侧边栏周围就比 Craft 亮一截（下面那条缝差 17 个色阶）。深浅、宽窄、往下偏多少是同一套垫色办法对着 Craft 后台量的：
// 黑 10%、模糊 16 点、往下偏 12 点时，侧边栏四周的缝每处差 2 个色阶以内，多数差 1。
// 放在窗口内容上面、两圈细线下面，侧边栏和内容板那两块挖掉，影子只落在板子外面的缝里：
//   不能垫在底板里——侧边栏外那 8 点系统盖了一条模糊带，会把影子糊开；后台的侧边栏玻璃是半透明的，垫在底下的影子还会透上来。
// 只是看的，点击穿过去。
@MainActor
final class SideShadow: NSView {
    var opacity: Float = 0.1 { didSet { paint() } }
    var radius: CGFloat = 16 { didSet { paint() } }
    var offsetDown: CGFloat = 12 { didSet { paint() } }  // 往下偏多少点
    var force = false { didSet { paint() } }              // 调参数用：前台也显示
    var isActive = true { didSet { paint() } }
    private let caster = CALayer()
    private let hole = CAShapeLayer()
    private var side: CGRect?
    private var stage: (rect: CGRect, radius: CGFloat)?

    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
        caster.shadowColor = NSColor.black.cgColor
        hole.fillRule = .evenOdd
        caster.mask = hole
        layer?.addSublayer(caster)
        paint()
    }
    required init?(coder: NSCoder) { fatalError() }

    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    /// 侧边栏和内容板在这个视图里的位置（nil 是这块现在没有，比如侧边栏收起来了），侧边栏圆角 18
    func place(side: CGRect?, stage: CGRect?, stageRadius: CGFloat) {
        self.side = side
        self.stage = stage.map { ($0, stageRadius) }
        paint()
    }

    private func paint() {
        CATransaction.begin(); CATransaction.setDisableActions(true)
        defer { CATransaction.commit() }
        guard let side, force || !isActive else { caster.isHidden = true; return }
        caster.isHidden = false
        caster.frame = bounds
        let sidePath = continuousRoundedRect(side, radius: 18)
        caster.shadowPath = sidePath
        let cut = CGMutablePath()
        cut.addRect(bounds)
        cut.addPath(sidePath)
        if let stage { cut.addPath(continuousRoundedRect(stage.rect, radius: stage.radius)) }
        hole.frame = bounds
        hole.path = cut
        caster.shadowOpacity = opacity
        caster.shadowRadius = radius
        caster.shadowOffset = CGSize(width: 0, height: isFlipped ? offsetDown : -offsetDown)
    }
}

/// 顺滑圆角（和系统 cornerCurve = .continuous 一样的曲线）的圆角矩形。点取自苹果的曲线，和 桥.swift 里网页那份 sq 是同一组；
/// 每个角的弯从离角 1.52866 倍半径处起，所以矩形每边要比 3.06 倍半径长
func continuousRoundedRect(_ rect: CGRect, radius r: CGFloat) -> CGPath {
    let P: [CGPoint] = [(0, 1.52866), (0, 1.08849), (0, 0.86841), (0.07491, 0.63149), (0.16906, 0.37282), (0.37282, 0.16906),
                        (0.63149, 0.07491), (0.86841, 0), (1.08849, 0), (1.52866, 0)].map { CGPoint(x: $0.0 * r, y: $0.1 * r) }
    let path = CGMutablePath()
    // 四个角轮流：角上那点、往里的方向、点的顺序（相邻两个角一正一反，才能首尾接上）
    let corners: [(CGFloat, CGFloat, CGFloat, CGFloat, Bool)] = [(rect.minX, rect.minY, 1, 1, true), (rect.maxX, rect.minY, -1, 1, false),
                                                                 (rect.maxX, rect.maxY, -1, -1, true), (rect.minX, rect.maxY, 1, -1, false)]
    for (i, (cx, cy, ux, uy, forward)) in corners.enumerated() {
        let q = (forward ? P : P.reversed()).map { CGPoint(x: cx + ux * $0.x, y: cy + uy * $0.y) }
        if i == 0 { path.move(to: q[0]) } else { path.addLine(to: q[0]) }
        path.addCurve(to: q[3], control1: q[1], control2: q[2])
        path.addCurve(to: q[6], control1: q[4], control2: q[5])
        path.addCurve(to: q[9], control1: q[7], control2: q[8])
    }
    path.closeSubpath()
    return path
}

// 照 Craft 盖在底板上的那层。Craft 的底板是弹出框材质（反汇编看到的），上面还亮一截，代码里没找到是哪层画的，
// 是同一套垫六种纯色的办法量出来的「Craft = 我们的弹出框材质上再盖什么」：前台盖 35.5% 的白，后台（材质压成一块平的颜色）盖 33%。
// 早先量着前台还差一截亮，加过一层「相加」的灰提亮 2 个色阶；后来复核（两个窗口互换位置、各拍两遍，结果都一样），
// 提亮反而让我们亮 1～3 个色阶、看着偏冷，去掉后六种底色每个通道差 1 个色阶以内，冷暖也一样了。两次为什么不一样没查清。
// （要再加「相加」那种层，用图层自带的 compositingFilter = "plusL"，别用 Core Image 的相加滤镜：它让窗口后方模糊卡住不动。）
@MainActor
final class BaseVeil: NSView {
    static let activeWhite: CGFloat = 0.355
    static let inactiveWhite: CGFloat = 0.33

    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
        paint()
    }
    required init?(coder: NSCoder) { fatalError() }

    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    var isActive = true { didSet { paint() } }   // 自己的 init 里设属性不会触发 didSet，所以 init 里直接调 paint
    private func paint() {
        layer?.backgroundColor = NSColor(srgbRed: 1, green: 1, blue: 1, alpha: isActive ? Self.activeWhite : Self.inactiveWhite).cgColor
    }
}
