import CoreGraphics

/// 一张画面缩成小小的灰度图（网页这条线第 09 张）：比两张差多少、画面里有没有东西
struct LiveFrame {
    static let width = 320
    static let height = 225
    /// 深浅差这么多才算不一样：字的毛边、渐变的抖动不算
    private static let apart = 12

    private let grays: [UInt8]

    init?(_ image: CGImage) {
        var grays = [UInt8](repeating: 0, count: Self.width * Self.height)
        let drawn = grays.withUnsafeMutableBytes { raw -> Bool in
            guard let context = CGContext(data: raw.baseAddress, width: Self.width, height: Self.height, bitsPerComponent: 8, bytesPerRow: Self.width,
                                          space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue) else { return false }
            context.interpolationQuality = .medium
            context.draw(image, in: CGRect(x: 0, y: 0, width: Self.width, height: Self.height))
            return true
        }
        guard drawn else { return nil }
        self.grays = grays
    }

    /// 和另一张差了百分之几
    func difference(_ other: LiveFrame) -> Double {
        share(zip(grays, other.grays).count { abs(Int($0) - Int($1)) > Self.apart })
    }

    /// 不是底色的占百分之几：底色是最多的那一种深浅
    var drawn: Double {
        var counts = [Int](repeating: 0, count: 256)
        for gray in grays { counts[Int(gray)] += 1 }
        let ground = counts.indices.max { counts[$0] < counts[$1] } ?? 255
        return share(grays.count { abs(Int($0) - ground) > Self.apart })
    }

    private func share(_ count: Int) -> Double { Double(count) / Double(grays.count) * 100 }
}
