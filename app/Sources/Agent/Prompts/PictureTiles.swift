import CoreGraphics
import Foundation
import ImageIO

/// 几张拼成的一张大图（六宫格、九宫格、一长条），一格一格各在哪（提示词第 12 张）：作者常把几条提示词的效果图拼在一起，一条只该拿自己那一格。
/// 只看颜色：一整行、一整列都是底色的是缝，缝切开的一块块里有画面的留下，照从左到右、从上到下排。
/// 格子外面的细边、作者给每格写说明的那条色带不要；印在画面里头的小字去不掉，照原样。
enum PictureTiles {
    /// 一格，照转正以后的原图数
    typealias Tile = WhiteMargin.Crop

    struct Reading: Sendable, Equatable {
        /// 两格以上才算拼的；不是拼的是空的
        var tiles: [Tile] = []
        /// 整张什么样，每一格各什么样
        var look: PictureLook
        var looks: [PictureLook] = []
        /// 大半是一个颜色：截下来的一页字、空白多的示意图
        var plain = false
    }

    /// 缩到这么长来看：再小，两三个点宽的缝就没了
    private static let looked = 1600

    static func read(_ file: URL) throws(ImageCoder.Failure) -> Reading {
        let source = try ImageCoder.source(file), size = try ImageCoder.uprightSize(source)
        let image = try ImageCoder.shrunk(source, longest: min(looked, max(size.width, size.height)))
        let canvas = Canvas(width: image.width, height: image.height, pixels: try ImageCoder.pixels(of: image, width: image.width, height: image.height))
        let across = Double(size.width) / Double(image.width), down = Double(size.height) / Double(image.height)
        let found = Cutter(canvas).tiles.compactMap { box -> (Tile, PictureLook)? in
            // 缩小时边上那一点混着缝的颜色，往里多收一个
            let spare = across > 1 || down > 1 ? 1 : 0
            let left = Int((Double(box.x + spare) * across).rounded(.up)), top = Int((Double(box.y + spare) * down).rounded(.up))
            let right = Int((Double(box.right - spare) * across).rounded(.down)), bottom = Int((Double(box.bottom - spare) * down).rounded(.down))
            guard right > left, bottom > top else { return nil }
            return (Tile(x: left, y: top, width: right - left, height: bottom - top), canvas.look(box))
        }
        let tiles = found.count > 1 ? found : []
        return Reading(tiles: tiles.map(\.0), look: canvas.look(canvas.whole), looks: tiles.map(\.1), plain: !canvas.pictured(canvas.whole))
    }

    /// 切出这几格，原来多清楚就多清楚；整张只解一回
    static func cut(_ tiles: [Tile], from file: URL) throws(ImageCoder.Failure) -> [CGImage] {
        let source = try ImageCoder.source(file), size = try ImageCoder.uprightSize(source)
        let image = try ImageCoder.shrunk(source, longest: max(size.width, size.height))
        var parts: [CGImage] = []
        for tile in tiles {
            guard let part = image.cropping(to: CGRect(x: tile.x, y: tile.y, width: tile.width, height: tile.height)) else {
                throw ImageCoder.Failure(description: "无法从拼图里切出这一格")
            }
            parts.append(part)
        }
        return parts
    }
}

// MARK: - 看颜色

/// 一张图的点，和里面的一块
private struct Canvas {
    let width: Int, height: Int
    /// 一个点 4 个字节：红绿蓝和透明度
    let pixels: [UInt8]

    struct Box: Equatable {
        var x: Int, y: Int, width: Int, height: Int

        var right: Int { x + width }
        var bottom: Int { y + height }

        func inset(left: Int = 0, top: Int = 0, right: Int = 0, bottom: Int = 0) -> Box {
            Box(x: x + left, y: y + top, width: width - left - right, height: height - top - bottom)
        }
    }

    struct Color: Equatable {
        var red: Int, green: Int, blue: Int

        /// 三样里差得最多的那样差多少
        func away(_ other: Color) -> Int { max(abs(red - other.red), abs(green - other.green), abs(blue - other.blue)) }
    }

    /// 和一个颜色差这么多以内，看着是同一个颜色
    static let near = 14

    var whole: Box { Box(x: 0, y: 0, width: width, height: height) }

    func look(_ box: Box) -> PictureLook { PictureLook(pixels, row: width, x: box.x, y: box.y, width: box.width, height: box.height) }

    func color(_ x: Int, _ y: Int) -> Color {
        let at = (y * width + x) * 4
        return Color(red: Int(pixels[at]), green: Int(pixels[at + 1]), blue: Int(pixels[at + 2]))
    }

    /// 这几个点里居中的颜色
    static func middle(_ colors: [Color]) -> Color {
        func half(_ values: [Int]) -> Int { values.sorted()[values.count / 2] }
        return Color(red: half(colors.map(\.red)), green: half(colors.map(\.green)), blue: half(colors.map(\.blue)))
    }

    static func share(_ colors: [Color], near color: Color) -> Double { Double(colors.count { $0.away(color) <= near }) / Double(max(1, colors.count)) }

    func row(_ y: Int, _ box: Box) -> [Color] { (box.x..<box.right).map { color($0, y) } }
    func column(_ x: Int, _ box: Box) -> [Color] { (box.y..<box.bottom).map { color(x, $0) } }

    /// 四边一圈是同一个颜色的话，是什么颜色
    func ground(_ box: Box) -> Color? {
        let edge = row(box.y, box) + row(box.bottom - 1, box) + column(box.x, box) + column(box.right - 1, box)
        let color = Self.middle(edge)
        return Self.share(edge, near: color) >= 0.93 ? color : nil
    }

    /// 哪几行、哪几列整个是底色（几种底色里随便哪种）
    func flat(_ box: Box, _ grounds: [Color]) -> (rows: [Bool], columns: [Bool]) {
        var rows = [Bool](repeating: false, count: box.height), columns = [Bool](repeating: false, count: box.width)
        for ground in grounds {
            var down = [Int](repeating: 0, count: box.width)
            for y in 0..<box.height {
                var across = 0, at = ((box.y + y) * width + box.x) * 4
                for x in 0..<box.width {
                    if abs(Int(pixels[at]) - ground.red) <= Self.near, abs(Int(pixels[at + 1]) - ground.green) <= Self.near,
                       abs(Int(pixels[at + 2]) - ground.blue) <= Self.near {
                        across += 1
                        down[x] += 1
                    }
                    at += 4
                }
                if Double(across) >= Double(box.width) * 0.985 { rows[y] = true }
            }
            for x in 0..<box.width where Double(down[x]) >= Double(box.height) * 0.985 { columns[x] = true }
        }
        return (rows, columns)
    }

    /// 是画面，不是一块色、几行字：颜色够杂，最多的那个颜色占不到六成
    func pictured(_ box: Box) -> Bool {
        var counts = [Int](repeating: 0, count: 11 * 11 * 11)
        for y in box.y..<box.bottom {
            var at = (y * width + box.x) * 4
            for _ in 0..<box.width {
                counts[Int(pixels[at]) / 24 * 121 + Int(pixels[at + 1]) / 24 * 11 + Int(pixels[at + 2]) / 24] += 1
                at += 4
            }
        }
        let all = Double(max(1, box.width * box.height))
        return Double(counts.max() ?? 0) < all * 0.6 && counts.count { Double($0) > all * 0.004 } >= 8
    }
}

/// 从外往里一层层切：照缝切成几行，一行里再切成几列，切不动了就是一格
private struct Cutter {
    typealias Box = Canvas.Box

    private let canvas: Canvas
    private(set) var tiles: [Box] = []
    /// 缝窄过这么多个点的不算缝
    private static let thinnest = 2
    /// 一格至少这么大：再小的是图标、水印
    private static let smallest = 60

    init(_ canvas: Canvas) {
        self.canvas = canvas
        var pieces: [Box] = []
        split(canvas.whole, depth: 0, grounds: [], into: &pieces)
        let all = Double(canvas.width * canvas.height)
        let found = Self.ordered(uncaptioned(pieces.filter { box in
            Double(box.width) >= Double(canvas.width) * 0.1 && Double(box.height) >= Double(canvas.height) * 0.04
                && min(box.width, box.height) >= Self.smallest && Double(box.width * box.height) >= all * 0.006 && canvas.pictured(box)
        }.map(bared)))
        tiles = found.filter { one in found.contains { $0 != one && Self.lined(one, $0) } }
    }

    /// 两格对得齐：同一行一样高，或者同一列一样宽。界面截图、示意图里的几块画面也切得开，可是大小不齐，不是拼的
    private static func lined(_ one: Box, _ other: Box) -> Bool {
        func same(_ a: Int, _ b: Int, of size: Int) -> Bool { abs(a - b) * 25 <= size }
        return same(one.y, other.y, of: one.height) && same(one.height, other.height, of: one.height)
            || same(one.x, other.x, of: one.width) && same(one.width, other.width, of: one.width)
    }

    private func split(_ box: Box, depth: Int, grounds: [Canvas.Color], into pieces: inout [Box]) {
        guard box.width >= 8, box.height >= 8 else { return }
        var grounds = grounds
        if let ground = canvas.ground(box), !grounds.contains(where: { $0.away(ground) <= 4 }) { grounds.append(ground) }
        guard !grounds.isEmpty, depth <= 24 else { return pieces.append(box) }
        // 缝的颜色和外面哪一层的底色一样都算：左右两张中间隔着卡片的边，外面又是一层底
        let flat = canvas.flat(box, grounds), rows = Self.runs(flat.rows), columns = Self.runs(flat.columns)
        guard let top = rows.first?.lowerBound, let left = columns.first?.lowerBound,
              let bottom = rows.last?.upperBound, let right = columns.last?.upperBound else { return }
        let filled = Box(x: box.x + left, y: box.y + top, width: right - left, height: bottom - top)
        if rows.count > 1 {
            for row in rows {
                split(Box(x: filled.x, y: box.y + row.lowerBound, width: filled.width, height: row.count), depth: depth + 1, grounds: grounds, into: &pieces)
            }
        } else if columns.count > 1 {
            for one in columns {
                split(Box(x: box.x + one.lowerBound, y: filled.y, width: one.count, height: filled.height), depth: depth + 1, grounds: grounds, into: &pieces)
            }
        } else if filled != box {
            split(filled, depth: depth + 1, grounds: grounds, into: &pieces)
        } else if let inside = (1..<7).lazy.map({ box.inset(left: $0, top: $0, right: $0, bottom: $0) })
            .prefix(while: { min($0.width, $0.height) >= 8 }).first(where: { canvas.ground($0) != nil }) {
            // 卡片外面那一圈细边：剥掉几个点，里面又是一整圈底色的，接着切
            split(inside, depth: depth + 1, grounds: grounds, into: &pieces)
        } else {
            pieces.append(box)
        }
    }

    /// 连着的、有东西的一段段；中间的缝太窄的并成一段
    private static func runs(_ flat: [Bool]) -> [Range<Int>] {
        var found: [Range<Int>] = [], start: Int?
        for index in 0...flat.count {
            if index < flat.count, !flat[index] {
                start = start ?? index
            } else if let from = start {
                if let last = found.last, from - last.upperBound < thinnest {
                    found[found.count - 1] = last.lowerBound..<index
                } else {
                    found.append(from..<index)
                }
                start = nil
            }
        }
        return found
    }

    /// 从左到右、从上到下：上下重着一半以上的算一行
    private static func ordered(_ boxes: [Box]) -> [Box] {
        var rows: [[Box]] = []
        for box in boxes.sorted(by: { $0.y < $1.y }) {
            if let first = rows.last?.first, min(first.bottom, box.bottom) - max(first.y, box.y) >= min(first.height, box.height) / 2 {
                rows[rows.count - 1].append(box)
            } else {
                rows.append([box])
            }
        }
        return rows.flatMap { $0.sorted { $0.x < $1.x } }
    }

    // MARK: 一格的边

    /// 写说明的色带：贴着顶边或者底边的一条
    private struct Band {
        let height: Int
        let color: Canvas.Color

        func level(with other: Band) -> Bool { abs(height - other.height) * 8 <= max(height, other.height) }
    }

    /// 裁掉作者给每格写的说明：至少两格的同一边有一样高、一样颜色的一条才是，和它们一样高、换了颜色的（标出来的那一格）也是。
    /// 只有一格有的是那张图自己的底栏，留着
    private func uncaptioned(_ boxes: [Box]) -> [Box] {
        func heights(fromTop: Bool) -> [Int] {
            let bands = boxes.map { band($0, fromTop: fromTop) }, all = bands.compactMap { $0 }
            let captions = all.filter { one in all.count { $0.level(with: one) && $0.color.away(one.color) <= Canvas.near } > 1 }
            return bands.map { one in one.flatMap { one in captions.contains(where: one.level) ? one.height : nil } ?? 0 }
        }
        let tops = heights(fromTop: true), bottoms = heights(fromTop: false)
        return boxes.indices.map { index in
            tops[index] + bottoms[index] == 0 ? boxes[index] : bared(boxes[index].inset(top: tops[index], bottom: bottoms[index]))
        }
    }

    /// 描的边常是两三条颜色不一样的线挨着：一层层剥
    private func bared(_ box: Box) -> Box {
        var box = box
        for _ in 0..<4 {
            let next = peeled(box)
            if next == box { break }
            box = next
        }
        return box
    }

    /// 贴着边的几条线一整条是一个颜色、再往里突然不是了：描的边。一直是那个颜色的（天、墙）不动
    private func peeled(_ box: Box) -> Box {
        let most = max(3, min(box.width, box.height) / 60)
        func depth(_ line: (Int) -> [Canvas.Color]) -> Int {
            let first = line(0), color = Canvas.middle(first)
            guard Canvas.share(first, near: color) >= 0.97 else { return 0 }
            return (1...most).first { Canvas.share(line($0), near: color) < 0.6 } ?? 0
        }
        return box.inset(left: depth { canvas.column(box.x + $0, box) }, top: depth { canvas.row(box.y + $0, box) },
                         right: depth { canvas.column(box.right - 1 - $0, box) }, bottom: depth { canvas.row(box.bottom - 1 - $0, box) })
    }

    /// 贴着底边（顶边）的那条色带：两头是同一个颜色，中间写着字，字的上下各空一点；走到头两三行里突然就是画面
    private func band(_ box: Box, fromTop: Bool) -> Band? {
        func line(_ n: Int) -> [Canvas.Color] { canvas.row(fromTop ? box.y + n : box.bottom - 1 - n, box) }
        // 最外面三个点可能还沾着描的边：底色从里面几条取，那三个点不看
        let skin = 3, color = Canvas.middle((skin..<skin + 5).flatMap(line)), least = max(12, box.height / 25), most = box.height * 3 / 10
        var shares: [Double] = []
        while shares.count <= most {
            let colors = line(shares.count), ends = Array(colors.dropFirst(skin).prefix(5) + colors.dropLast(skin).suffix(5))
            let share = Canvas.share(colors, near: color)
            guard shares.count < skin || (Canvas.share(ends, near: color) >= 0.8 && share >= 0.35) else { break }
            shares.append(share)
        }
        let end = shares.count
        guard (least...most).contains(end), shares.suffix(3).max() ?? 0 >= 0.9, shares.reduce(0, +) >= Double(end) * 0.6 else { return nil }
        return (end..<min(end + 3, box.height)).first { Canvas.share(line($0), near: color) < 0.4 }.map { Band(height: $0, color: color) }
    }
}
