import Foundation

// 手机收集只认 X 的推文链接；不跟跳转、不拿用户给的地址直接发请求。真正请求只用校验过的数字编号。
struct XLink: Sendable {
    let id: String
    let handle: String
    let url: String

    init(_ text: String) throws(Rejection) {
        guard let parts = URLComponents(string: text.trimmingCharacters(in: .whitespacesAndNewlines)),
              parts.scheme?.lowercased() == "https", parts.user == nil, parts.password == nil, parts.port == nil,
              ["x.com", "www.x.com", "mobile.x.com", "twitter.com", "www.twitter.com", "mobile.twitter.com"].contains(parts.host?.lowercased() ?? "") else {
            throw .badRequest("目前仅支持保存 X 的推文链接")
        }
        let path = parts.path.split(separator: "/").map(String.init)
        let short = path.count >= 3 && path[1] == "status"
        let web = path.count >= 4 && path[0...2] == ["i", "web", "status"]
        guard short || web, let author = path.first, author.wholeMatch(of: /[A-Za-z0-9_]{1,15}/) != nil else {
            throw .badRequest("链接中没有 X 推文的编号")
        }
        let id = path[web ? 3 : 2]
        guard id.count <= 20, id.allSatisfy({ $0.isASCII && $0.isNumber }), let number = UInt64(id), number > 0 else {
            throw .badRequest("链接中的 X 推文编号无效")
        }
        self.id = String(number)
        handle = author == "i" ? "" : author
        url = "https://x.com/\(handle.isEmpty ? "i" : handle)/status/\(self.id)"
    }
}
