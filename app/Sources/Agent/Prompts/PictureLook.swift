/// 一张图大概什么样，用来认是不是同一张（提示词第 12 张）：一篇里同一张图常出现几回——封面一张、拼图里又有一格、重传了一遍，角上还各贴着不一样的字条。
/// 缩成 24×24 个色块来比。字条贴在边上，中间该是一模一样的；同一套模板换了主体的几张，底子也一样，差在中间。
/// 拿真图量过：同一张的，中间差得最多的四块平均差 23 以内；不是同一张的五千多对，只有一对不到 32（同一张照片上多画了几笔）。
struct PictureLook: Sendable, Equatable {
    private static let side = 24
    /// 四周各去掉 4 块，剩下的是中间
    private static let middle = (4..<side - 4).flatMap { row in (4..<side - 4).map { row * side + $0 } }
    /// 整张：差这么多以内算同一个颜色，这么多色块一样
    private static let near = 30.0, most = 0.9
    /// 中间：差得最多的这几块平均差这么多以内，深浅的分布也这么像
    private static let worst = 4, apart = 28.0, alike = 0.9

    let width: Int, height: Int
    /// 每个色块的平均颜色，红绿蓝挨着
    private let blocks: [Double]

    /// pixels 一个点 4 个字节，一行 row 个点；看的是从 (x, y) 起的这一块。一边取六百来个点：取稀了，花纹细的地方同一张也差出一截
    init(_ pixels: [UInt8], row: Int, x: Int, y: Int, width: Int, height: Int) {
        (self.width, self.height) = (width, height)
        var sums = [Double](repeating: 0, count: Self.side * Self.side * 3), counts = [Double](repeating: 0, count: Self.side * Self.side)
        for down in stride(from: 0, to: height, by: max(1, height / 640)) {
            for across in stride(from: 0, to: width, by: max(1, width / 640)) {
                let block = down * Self.side / height * Self.side + across * Self.side / width, at = ((y + down) * row + x + across) * 4
                for channel in 0..<3 { sums[block * 3 + channel] += Double(pixels[at + channel]) }
                counts[block] += 1
            }
        }
        blocks = sums.indices.map { sums[$0] / max(1, counts[$0 / 3]) }
    }

    func same(as other: PictureLook) -> Bool {
        // 长宽比差一成以上的不用比
        guard abs(width * other.height - height * other.width) * 10 <= width * other.height else { return false }
        /// 一个色块差多少：红绿蓝里差得最多的那样
        let away = (0..<blocks.count / 3).map { block in (0..<3).map { abs(blocks[block * 3 + $0] - other.blocks[block * 3 + $0]) }.max()! }
        guard Double(away.count { $0 <= Self.near }) >= Double(away.count) * Self.most else { return false }
        guard Self.middle.map({ away[$0] }).sorted().suffix(Self.worst).reduce(0, +) <= Self.apart * Double(Self.worst) else { return false }
        // 白底上摆一样浅浅的小东西，光看差多少分不出来：深浅的分布也要对得上。中间都是一片纯色的不用再比
        let (ours, theirs) = (spread, other.spread)
        guard ours.size > 3 || theirs.size > 3 else { return true }
        let both = zip(ours.from, theirs.from).reduce(0) { $0 + $1.0 * $1.1 } / Double(ours.from.count)
        return both >= Self.alike * ours.size * theirs.size
    }

    /// 中间每一样比平均深浅多少，和总共差得多开
    private var spread: (from: [Double], size: Double) {
        let values = Self.middle.flatMap { blocks[($0 * 3)..<($0 * 3 + 3)] }, middle = values.reduce(0, +) / Double(values.count)
        let from = values.map { $0 - middle }
        return (from, (from.reduce(0) { $0 + $1 * $1 } / Double(from.count)).squareRoot())
    }
}
