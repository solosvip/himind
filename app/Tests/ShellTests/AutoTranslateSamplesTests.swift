import Foundation
import Shared
import Testing
@testable import Shell

// 存进来的外文后台自己翻（待定第 274 张）的消息样例。和 WindowMessageSamplesTests 同一组、同一份样例，单放一个文件（那个文件快 500 行了）。
extension WindowMessageSamplesTests {
    @Test("自动翻译：翻到哪了，后台写出来的和样例一样，没有的不写；网页问、补翻，外框读得懂、转得过去；没翻成的原因跟着详情") func autoTranslate() throws {
        typealias API = TranslateAPI
        let state = API.Auto(items: 58, prompts: 17, letters: 280_000, waiting: 12, filling: 11, failed: 3,
                             held: "模型繁忙，稍后自动继续", until: Date(timeIntervalSince1970: 1_795_058_400))
        #expect(try written(state) == json(sample("autoTranslate")))
        let none: [String: Any] = ["on": false, "items": 0, "prompts": 0, "letters": 0, "waiting": 0, "filling": 0, "failed": 0]
        #expect(try written(API.Auto(on: false)) == json(none))
        #expect(try written(ItemDetail.AutoTranslation(phase: .failed, problem: "余额不足")) == json(["phase": "failed", "problem": "余额不足"]))

        for (name, id, method, body) in [("requestAutoTranslate", 1038, "GET", nil), ("fillTranslations", 1039, "POST", #"{"action":"fill"}"#)] {
            #expect(BridgeMessage.parse(try sample("webToShell", name)) == .request(id: id, method: method, path: API.auto, body: body), "\(name)")
        }
        #expect(WindowAPI.forwarded.contains(API.auto), "防：后台加了路，外框没放行")
    }
}
