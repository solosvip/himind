import CryptoKit
import Foundation

// 原网站不给图时照样回成功、给一张占位图的（公众号这条线第 04 张）：下完按内容认，认出来当没拿到（记成没下成），不当原图存、不给出去。
// 微信：文章里的图带外站来源网址去要，回一张 140×140、2090 字节的 JPEG（「此图片来自微信公众平台 未经允许不可引用」），状态码照样是 200；
// 原图是 JPEG、PNG、GIF 都回这同一张，回的头里还多一个 x-errinfo: banned，原图没有（2026-12-03 实测）。
// himind 下图本来不带来源网址（Downloads.network），拿得到原图；拿到占位图说明被拦了。认内容为主，头里那个记号兜底：微信换了占位图的样子也认得出。
// 检查里的假图片服务回的就是这张真的占位图（app/Tests/Samples/WechatPlaceholder.jpg）。
enum Placeholders {
    /// 记成没下成时写的原因（设置「下载失败的图片」里给人看）
    static let reason = "原网站回的是「未经允许不可引用」的占位图，不是原图"

    /// 认得的占位图：多大、内容的 SHA-256
    private static let known: [(bytes: Int, sha256: String)] = [
        (2090, "74c10f869f038762324b47d31ddfb8b1622dd6cff59ed4006fab8c57691970b8"),  // 微信
    ]

    /// 拿到的这张是不是占位图：回的头里写着被拦了（微信的 x-errinfo: banned），或者内容和认得的哪张一模一样
    static func isPlaceholder(_ data: Data, _ response: URLResponse) -> Bool {
        if (response as? HTTPURLResponse)?.value(forHTTPHeaderField: "x-errinfo")?.lowercased() == "banned" { return true }
        guard known.contains(where: { $0.bytes == data.count }) else { return false }
        let digest = SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
        return known.contains { $0.sha256 == digest }
    }
}
