import Foundation
import Testing
@testable import Shell

// 外框的 himind:// 按段回（ByteRange）：详情里的动图（MP4）WebKit 按段要，回不对就放不出来
@Suite struct ByteRangeTests {
    let whole = AppScheme.Resource(status: 200, headers: ["Content-Type": "video/mp4", "Content-Length": "10", "Cache-Control": "max-age=1"],
                                   body: Data(0..<10))

    @Test("要一段：回 206、只回这一段，写明是哪一段、一共多大，类型和缓存照旧") func oneRange() {
        let got = ByteRange.slice(whole, header: "bytes=2-5")
        #expect(got.status == 206 && got.body == Data([2, 3, 4, 5]))
        #expect(got.headers["Content-Range"] == "bytes 2-5/10" && got.headers["Content-Length"] == "4")
        #expect(got.headers["Content-Type"] == "video/mp4" && got.headers["Cache-Control"] == "max-age=1" && got.headers["Accept-Ranges"] == "bytes")
    }

    @Test("WebKit 常要的几种写法：开头两个字节、从某处到底、最后几个、超过结尾的截到结尾") func forms() {
        #expect(ByteRange.slice(whole, header: "bytes=0-1").body == Data([0, 1]))
        #expect(ByteRange.slice(whole, header: "bytes=7-").body == Data([7, 8, 9]))
        #expect(ByteRange.slice(whole, header: "bytes=-3").body == Data([7, 8, 9]))
        #expect(ByteRange.slice(whole, header: "bytes=8-100").headers["Content-Range"] == "bytes 8-9/10")
        #expect(ByteRange.slice(whole, header: "bytes=-30").body == whole.body)
    }

    @Test("没写、读不懂、多段的：回整份（说明能按段要）；整段在文件外面回 416；本来就没有的照旧") func otherwise() {
        for header in [nil, "items=1-2", "bytes=a-b", "bytes=1-2,4-5", "bytes=-0", "bytes=5"] {
            let got = ByteRange.slice(whole, header: header)
            #expect(got.status == 200 && got.body == whole.body && got.headers["Accept-Ranges"] == "bytes", "\(header ?? "nil")")
        }
        let outside = ByteRange.slice(whole, header: "bytes=10-12")
        #expect(outside.status == 416 && outside.body.isEmpty && outside.headers["Content-Range"] == "bytes */10")
        #expect(ByteRange.slice(whole, header: "bytes=6-3").status == 416)
        #expect(ByteRange.slice(.missing, header: "bytes=0-1").status == 404)
    }
}
