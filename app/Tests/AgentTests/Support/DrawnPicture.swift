import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers
@testable import Agent

/// 自己画的图（提示词配图的检查，提示词第 12 张）：一张「照片」是同一个颜色深深浅浅的一片花格子，seed 不一样花样就不一样；
/// 拼图是几张照片摆在白底上，可以在每张底下写说明，也可以把说明写在画面里的一条黑带上。
enum DrawnPicture {
    struct Photo {
        var color: String
        var seed = 0
        /// 画面底下带一条写着字的黑带
        var banded = false
        /// 角上贴一张小字条
        var stamped = false
        /// 正中间换成这个颜色的一块：同一套模板，换了主体
        var core: String?
    }

    typealias Shade = (red: Double, green: Double, blue: Double)
    static let colors: [(name: String, shade: Shade)] = [
        ("红", (0.9, 0.12, 0.12)), ("黄", (0.9, 0.85, 0.1)), ("绿", (0.12, 0.75, 0.2)),
        ("青", (0.1, 0.8, 0.85)), ("蓝", (0.15, 0.25, 0.95)), ("紫", (0.85, 0.15, 0.85)),
    ]

    /// 一张照片
    static func photo(_ photo: Photo, width: Int = 240, height: Int = 160) -> CGImage {
        let board = Board(width, height)
        board.draw(photo, x: 0, y: 0, width: width, height: height)
        return board.image
    }

    static func photo(_ color: String, seed: Int = 0) -> CGImage { photo(Photo(color: color, seed: seed)) }

    /// 几张照片一行 across 张地摆在白底上，缝和边都是 gap 宽；captioned 是每张底下空 10 个点写两行说明
    static func sheet(_ photos: [Photo], across: Int, gap: Int = 12, captioned: Bool = false) -> CGImage {
        let width = 240, height = 160, words = captioned ? 40 : 0, down = (photos.count + across - 1) / across
        let board = Board(gap + across * (width + gap), gap + down * (height + words + gap))
        board.fill((1, 1, 1), 0, 0, board.width, board.height)
        for (index, photo) in photos.enumerated() {
            let x = gap + index % across * (width + gap), y = gap + index / across * (height + words + gap)
            board.draw(photo, x: x, y: y, width: width, height: height)
            if captioned { for line in 0..<2 { board.words(x: x, y: y + height + 10 + line * 14, width: width - 60 * line) } }
        }
        return board.image
    }

    /// 截下来的一页字：白底，一行行黑字
    static func page(width: Int = 480, height: Int = 640) -> CGImage {
        let board = Board(width, height)
        board.fill((1, 1, 1), 0, 0, width, height)
        for line in 0..<(height / 20 - 3) { board.words(x: 30, y: 30 + line * 20, width: width - 60 - line % 4 * 50) }
        return board.image
    }

    /// 写成文件里的样子
    static func png(_ image: CGImage) -> Data { encoded(image, .png) }
    static func jpeg(_ image: CGImage) -> Data { encoded(image, .jpeg) }

    private static func encoded(_ image: CGImage, _ type: UTType) -> Data {
        let data = NSMutableData()
        let destination = CGImageDestinationCreateWithData(data, type.identifier as CFString, 1, nil)!
        CGImageDestinationAddImage(destination, image, nil)
        precondition(CGImageDestinationFinalize(destination))
        return data as Data
    }

    /// 这张图是哪个颜色的：看平均颜色偏向哪边
    static func color(of image: CGImage) throws -> String {
        let pixels = try ImageCoder.pixels(of: image, width: 32, height: 32)
        func sum(_ channel: Int) -> Double { stride(from: channel, to: pixels.count, by: 4).reduce(0) { $0 + Double(pixels[$1]) } }
        func bias(_ shade: Shade) -> [Double] {
            let middle = (shade.red + shade.green + shade.blue) / 3, away = [shade.red - middle, shade.green - middle, shade.blue - middle]
            let size = max(0.0001, away.reduce(0) { $0 + $1 * $1 }.squareRoot())
            return away.map { $0 / size }
        }
        let seen = bias((sum(0), sum(1), sum(2)))
        return colors.max { a, b in zip(seen, bias(a.shade)).reduce(0) { $0 + $1.0 * $1.1 } < zip(seen, bias(b.shade)).reduce(0) { $0 + $1.0 * $1.1 } }!.name
    }

    static func color(of file: URL) throws -> String { try color(of: ImageCoder.shrunk(ImageCoder.source(file), longest: 400)) }
}

/// 画图的板子，从左上角数
private struct Board {
    let width: Int, height: Int
    private let context: CGContext

    init(_ width: Int, _ height: Int) {
        (self.width, self.height) = (width, height)
        context = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
                            space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    }

    var image: CGImage { context.makeImage()! }

    func fill(_ shade: DrawnPicture.Shade, _ x: Int, _ y: Int, _ width: Int, _ height: Int) {
        context.setFillColor(red: shade.red, green: shade.green, blue: shade.blue, alpha: 1)
        context.fill(CGRect(x: x, y: self.height - y - height, width: width, height: height))
    }

    /// 8×8 个花格子：深浅和掺多少白照位置、seed 错开着来
    func draw(_ photo: DrawnPicture.Photo, x: Int, y: Int, width: Int, height: Int) {
        let shade = DrawnPicture.colors.first { $0.name == photo.color }!.shade, across = width / 8, down = height / 8
        for row in 0..<8 {
            for column in 0..<8 {
                let light = 0.35 + 0.65 * Double((row * (3 + photo.seed) + column * 5 + row * column * photo.seed) % 8) / 7
                let white = 0.25 * Double((row + column * 2 + photo.seed) % 3) / 2
                func part(_ value: Double) -> Double { (value * (1 - white) + white) * light }
                fill((part(shade.red), part(shade.green), part(shade.blue)), x + column * across, y + row * down, across, down)
            }
        }
        if photo.stamped { fill((1, 1, 1), x + 4, y + 4, width / 8, height / 8) }
        if let core = DrawnPicture.colors.first(where: { $0.name == photo.core }) {
            fill(core.shade, x + width * 3 / 8, y + height * 3 / 8, width / 4, height / 4)
        }
        if photo.banded {
            fill((0, 0, 0), x, y + height - 32, width, 32)
            words(x: x + 60, y: y + height - 21, width: 120, (1, 1, 1))
        }
    }

    /// 一行字：一个个 6×8 的小方块
    func words(x: Int, y: Int, width: Int, _ shade: DrawnPicture.Shade = (0, 0, 0)) {
        for at in stride(from: x, to: x + width, by: 10) { fill(shade, at, y, 6, 8) }
    }
}

/// 假的看图模型：一张图里是哪个颜色看得准；一段字和这个颜色多像照 likes 说的，没说到的，字里写着这个颜色就是 0.7
final class FakeEyes: PictureEyes, @unchecked Sendable {
    private let lock = NSLock()
    private var likes: [String: [String: Float]]
    private var opened: Bool, waiting = false, broken = false, held = false, counted = 0

    /// likes 是「字里有这几个字的」→ 和哪个颜色多像
    init(on: Bool = true, likes: [String: [String: Float]] = [:]) { (opened, self.likes) = (on, likes) }

    var on: Bool { get { lock.withLock { opened } } set { lock.withLock { opened = newValue } } }
    var inUse: Bool { get { lock.withLock { waiting } } set { lock.withLock { waiting = newValue } } }
    var failing: Bool { get { lock.withLock { broken } } set { lock.withLock { broken = newValue } } }
    /// 看到一半停在那儿，等检查放开
    var holding: Bool { get { lock.withLock { held } } set { lock.withLock { held = newValue } } }
    /// 一共看过几回
    var looks: Int { lock.withLock { counted } }

    func ready() async -> Bool { on }
    func busy() async -> Bool { inUse }

    func vectors(_ texts: [String], _ pictures: [URL]) async throws -> (texts: [[Float]], pictures: [[Float]?]) {
        lock.withLock { counted += 1 }
        while holding, !Task.isCancelled { try? await Task.sleep(for: .milliseconds(10)) }
        if failing { throw AIClient.Failure(message: "看图模型没有回话") }
        let known = lock.withLock { likes }, names = DrawnPicture.colors.map(\.name)
        let read = texts.map { text in
            let said = known.first { text.contains($0.key) }?.value ?? [:]
            return names.map { said[$0] ?? (text.contains($0) ? 0.7 : 0) }
        }
        return (read, pictures.map { file in
            guard let color = try? DrawnPicture.color(of: file) else { return nil }
            return names.map { $0 == color ? 1 : 0 }
        })
    }
}
