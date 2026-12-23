import Foundation
import Shared

// 按段要（Range: bytes=…）：WebKit 放 MP4（详情里的动图）时先要开头一小段、再按要放的位置接着要；
// 自己的网址（himind://）只回整份时，有的系统版本放不出来，所以这里照 HTTP 的规矩切一段回 206。
// 只认一段（怎么读在 Shared 的 ByteRangeHeader）；多段的、读不懂的当没写，回整份。要的段整个在文件外面回 416。
// 后台已经按段回了的（206，视频）原样转过去，不在这里再切。
enum ByteRange {
    static func slice(_ resource: AppScheme.Resource, header: String?) -> AppScheme.Resource {
        guard resource.status == 200 else { return resource }
        var headers = resource.headers
        headers["Accept-Ranges"] = "bytes"
        let total = resource.body.count
        switch ByteRangeHeader.answer(header, total: total) {
        case .whole:
            return AppScheme.Resource(status: 200, headers: headers, body: resource.body)
        case .outside:
            headers["Content-Range"] = "bytes */\(total)"
            headers["Content-Length"] = "0"
            return AppScheme.Resource(status: 416, headers: headers, body: Data())
        case .part(let start, let end):
            headers["Content-Range"] = "bytes \(start)-\(end)/\(total)"
            headers["Content-Length"] = String(end - start + 1)
            return AppScheme.Resource(status: 206, headers: headers, body: resource.body.subdata(in: start..<(end + 1)))
        }
    }
}
