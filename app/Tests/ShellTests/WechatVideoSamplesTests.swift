import Foundation
import Shared
import Testing
@testable import Shell

// 公众号原版里点了一段视频（公众号这条线第 20 张）的消息样例。和 WindowMessageSamplesTests 同一组、同一份样例，单放一个文件（那个文件 500 行了）。
extension WindowMessageSamplesTests {
    @Test("公众号原版里的视频（公众号这条线第 20 张）：后台回的和样例一样；网页发的外框读得懂、转得过去；播放器的地址外框认得、按视频转") func wechatVideo() throws {
        let reply = WechatVideoAPI.Reply(src: "himind://files/wxvideo/7/wxv_4800000000000000001", width: 1280, height: 720, duration: 120,
                                         file: "3.mp4", state: .remote)
        #expect(try written(reply) == json(sample("wechatVideo")))
        #expect(BridgeMessage.parse(try sample("webToShell", "playWechatVideo"))
            == .request(id: 932, method: "POST", path: WechatVideoAPI.play, body: #"{"id":7,"video":"wxv_4800000000000000001"}"#))
        let asked = try #require(try sample("webToShell", "playWechatVideo", "body") as? String)
        let request = try JSONDecoder().decode(WechatVideoAPI.Request.self, from: Data(asked.utf8))
        #expect(request == WechatVideoAPI.Request(id: 7, video: "wxv_4800000000000000001"))
        #expect(WechatVideoAPI.paths.isSubset(of: WindowAPI.forwarded), "防：后台加了路，外框没放行")
        let address = try #require(ListImage(url: URL(string: reply.src)!))
        #expect(address.target == .wechatVideo(item: 7, video: "wxv_4800000000000000001"))
        #expect(address.contentType == "video/mp4" && address.cacheControl == "no-store", "按视频转：播放器要哪段转哪段，不留缓存")
        #expect(address.requestPath == "/v1/files/wxvideo/7/wxv_4800000000000000001")
        for made in ["himind://files/wxvideo/7/wxv_", "himind://files/wxvideo/7/wxv_12a", "himind://files/wxvideo/7/../1", "himind://files/wxvideo/0/wxv_1"] {
            #expect(ListImage(url: URL(string: made)!) == nil, "防：编造的地址也去取：\(made)")
        }
    }
}
