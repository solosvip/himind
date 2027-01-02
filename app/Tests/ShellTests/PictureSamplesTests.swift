import Foundation
import Shared
import Testing
@testable import Shell

// 图里的字（图片文字第 01 张）的消息样例。和 WindowMessageSamplesTests 同一组、同一份样例。
extension WindowMessageSamplesTests {
    @Test("图片文字：各张图认到哪了，后台写出来的和样例一样，没有的不写；网页问、叫认几张，外框读得懂、转得过去") func pictureTexts() throws {
        typealias API = PictureAPI
        func src(_ n: Int) -> String { "himind://files/item/7/original/\(n).webp" }
        let pictures = API.Pictures(id: 7, pictures: [
            .init(file: "1.webp", n: 1, src: src(1), state: .done, text: "水温 92 度\n粉水比 1:15"), .init(file: "2.webp", n: 2, src: src(2)),
            .init(file: "3.webp", n: 3, src: src(3), state: .reading), .init(file: "4.webp", n: 4, src: nil, state: .failed, problem: "图片无法读取"),
            .init(file: "5.webp", n: 5, src: src(5), state: .done, text: ""),
        ])
        #expect(try written(pictures) == json(sample("pictureTexts")))
        #expect(try written(API.Queued(queued: 2)) == json(sample("picturesQueued")))

        #expect(BridgeMessage.parse(try sample("webToShell", "requestPictures"))
                == .request(id: 1077, method: "GET", path: API.pictures + "?id=7", body: nil))
        let body = #"{"id":7,"files":["2.webp"]}"#
        #expect(BridgeMessage.parse(try sample("webToShell", "readPictures")) == .request(id: 1078, method: "POST", path: API.read, body: body))
        #expect(try WindowAPI.decoder.decode(API.Reading.self, from: Data(body.utf8)) == .init(id: 7, files: ["2.webp"]))
        #expect(API.paths.isSubset(of: WindowAPI.forwarded), "防：后台加了路，外框没放行")
    }
}
