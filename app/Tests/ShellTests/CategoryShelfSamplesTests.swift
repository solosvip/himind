import Foundation
import Shared
import Testing
@testable import Shell

// 停用、重新启用分类（GitHub这条线第 17 张）的消息样例。和 WindowMessageSamplesTests 同一组、同一份样例，单放一个文件（那个文件快 500 行了）。
extension WindowMessageSamplesTests {
    @Test("停用的分类：后台写出来的和样例一样，没有的不写；网页停用、要名单、重新启用的三条，外框读得懂、转得过去，后台读得出") func categoryShelf() throws {
        typealias API = CategoryAPI
        let later = Date(timeIntervalSince1970: 1_795_058_400)
        let shelf = API.Shelf(shelved: [
            .init(id: 1, name: "效率工具", icon: "note", note: "省时间的小工具", source: "github", children: ["终端"], at: later),
            .init(id: 2, name: "游戏", source: "github", at: Date(timeIntervalSince1970: 1_795_053_600)),
        ])
        #expect(try written(shelf) == json(sample("categoryShelf")))
        let sent: [(String, Int, String, String, String?, API.Shelving?)] = [
            ("shelveCategory", 1009, "POST", API.shelve, #"{"id":3,"to":4}"#, .init(id: 3, to: 4)),
            ("requestShelf", 1010, "GET", API.shelf, nil, nil),
            ("unshelveCategory", 1011, "POST", API.shelf, #"{"id":1}"#, .init(id: 1)),
        ]
        for (name, id, method, path, body, shelving) in sent {
            #expect(BridgeMessage.parse(try sample("webToShell", name)) == .request(id: id, method: method, path: path, body: body), "\(name)")
            if let body { #expect(try WindowAPI.decoder.decode(API.Shelving.self, from: Data(body.utf8)) == shelving, "\(name)") }
            #expect(WindowAPI.forwarded.contains(path), "防：后台加了路，外框没放行")
        }
    }
}
