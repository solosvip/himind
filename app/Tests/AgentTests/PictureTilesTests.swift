import CoreGraphics
import Foundation
import Testing
@testable import Agent

/// 一张图是不是几张拼的、每一格在哪，两张是不是同一张（提示词第 12 张）。图是自己画的。
@Suite struct PictureTilesTests {
    typealias Photo = DrawnPicture.Photo

    static func file(_ data: Data) throws -> URL {
        let file = TestTemp.root.appending(path: "himind-tiles-\(UUID().uuidString)")
        try data.write(to: file)
        return file
    }

    static func read(_ image: CGImage, jpeg: Bool = false) throws -> (file: URL, reading: PictureTiles.Reading) {
        let file = try file(jpeg ? DrawnPicture.jpeg(image) : DrawnPicture.png(image))
        return (file, try PictureTiles.read(file))
    }

    /// 这一格和画的时候那一块，四边差几个点
    static func off(_ tile: PictureTiles.Tile, _ x: Int, _ y: Int, _ width: Int, _ height: Int) -> Int {
        [tile.x - x, tile.y - y, tile.x + tile.width - x - width, tile.y + tile.height - y - height].map(abs).max()!
    }

    @Test("六宫格切成六格，从左到右、从上到下，一格的边不带缝；切出来的就是那一格") func grid() throws {
        let names = ["红", "黄", "绿", "青", "蓝", "紫"]
        let (file, reading) = try Self.read(DrawnPicture.sheet(names.map { Photo(color: $0) }, across: 3))
        try #require(reading.tiles.count == 6, "\(reading.tiles)")
        for (index, tile) in reading.tiles.enumerated() {
            let off = Self.off(tile, 12 + index % 3 * 252, 12 + index / 3 * 172, 240, 160)
            #expect(off <= 2, "第 \(index + 1) 格 \(tile)")
        }
        #expect(!reading.plain && reading.looks.count == 6)
        let parts = try PictureTiles.cut([reading.tiles[4], reading.tiles[0]], from: file)
        #expect(try parts.map { try DrawnPicture.color(of: $0) } == ["蓝", "红"])
        #expect(parts.map(\.width) == [reading.tiles[4].width, reading.tiles[0].width])
    }

    @Test("比看的时候缩得小的大图，格子还是照原图数") func large() throws {
        let photos = (0..<20).map { Photo(color: DrawnPicture.colors[$0 % 6].name, seed: $0 / 6) }
        let sheet = DrawnPicture.sheet(photos, across: 2), (_, reading) = try Self.read(sheet, jpeg: true)
        #expect(sheet.height > 1600)
        try #require(reading.tiles.count == 20, "\(reading.tiles)")
        for (index, tile) in reading.tiles.enumerated() {
            #expect(Self.off(tile, 12 + index % 2 * 252, 12 + index / 2 * 172, 240, 160) <= 4, "第 \(index + 1) 格 \(tile)")
        }
    }

    @Test("写在画面底下的说明不算进格子，每格底下那条写着说明的黑带裁掉；只有一格有的是它自己的底栏，留着") func captions() throws {
        let below = try Self.read(DrawnPicture.sheet([Photo(color: "红"), Photo(color: "蓝")], across: 2, captioned: true)).reading
        try #require(below.tiles.count == 2, "\(below.tiles)")
        #expect(Self.off(below.tiles[1], 264, 12, 240, 160) <= 2, "\(below.tiles[1])")
        let inside = try Self.read(DrawnPicture.sheet([Photo(color: "红", banded: true), Photo(color: "蓝", banded: true)], across: 2)).reading
        try #require(inside.tiles.count == 2, "\(inside.tiles)")
        #expect(Self.off(inside.tiles[0], 12, 12, 240, 128) <= 2, "\(inside.tiles[0])")
        let own = try Self.read(DrawnPicture.sheet([Photo(color: "红", banded: true), Photo(color: "蓝")], across: 2)).reading
        try #require(own.tiles.count == 2, "\(own.tiles)")
        #expect(Self.off(own.tiles[0], 12, 12, 240, 160) <= 2, "防：海报自己的底栏被裁掉了：\(own.tiles[0])")
    }

    @Test("一张照片、带白边的一张、大小不齐的两块都不是拼图；截下来的一页字认得出是一页字") func single() throws {
        #expect(try Self.read(DrawnPicture.photo("红")).reading.tiles.isEmpty)
        #expect(try Self.read(DrawnPicture.sheet([Photo(color: "红")], across: 1)).reading.tiles.isEmpty, "防：带白边的一张当成一格，又切一回")
        let page = try Self.read(DrawnPicture.page()).reading
        #expect(page.tiles.isEmpty && page.plain)
        #expect(throws: ImageCoder.Failure.self) { try PictureTiles.read(try Self.file(Data("不是图".utf8))) }
    }

    @Test("同一张认得出：重新压过的、缩小了的、角上贴了字条的、拼图里又放了一遍的；花样不一样的、长宽不一样的不算") func same() throws {
        func look(_ photo: Photo, width: Int = 240, height: Int = 160, jpeg: Bool = false) throws -> PictureLook {
            try Self.read(DrawnPicture.photo(photo, width: width, height: height), jpeg: jpeg).reading.look
        }
        let one = try look(Photo(color: "红"))
        let again = [try look(Photo(color: "红"), jpeg: true), try look(Photo(color: "红"), width: 480, height: 320)]
        #expect(again.map { one.same(as: $0) } == [true, true])
        #expect(one.same(as: try look(Photo(color: "红", stamped: true))), "防：封面角上多了一张字条，就当成另一张")
        let sheet = try Self.read(DrawnPicture.sheet([Photo(color: "红", seed: 1), Photo(color: "红")], across: 2)).reading
        #expect(sheet.looks.map { $0.same(as: one) } == [false, true])
        let others = [try look(Photo(color: "蓝")), try look(Photo(color: "红"), width: 160, height: 160)]
        #expect(others.map { one.same(as: $0) } == [false, false])
        // 同一套模板，只换了正中间那样东西
        let cores = try ["黄", "绿", "紫"].map { try look(Photo(color: "红", core: $0)) }
        #expect(cores.map { $0.same(as: cores[0]) } == [true, false, false], "防：底子一样、主体不一样的几张当成同一张，后面几条提示词的图没了")
        #expect(cores[0].same(as: try look(Photo(color: "红", stamped: true, core: "黄"), width: 480, height: 320, jpeg: true)))
    }
}
