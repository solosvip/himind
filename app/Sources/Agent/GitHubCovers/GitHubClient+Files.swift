import Foundation

/// 一个仓库里能当封面的图（GitHub这条线第 18 张）：问一回接口要整份文件名单，不登录每小时 60 次，和看星标的合用。
extension GitHubClient {
    /// 照 RepositoryImages 排好的地址；空仓库、项目没了是空的。照编号问，改过名也问得到
    func pictures(of id: String, _ link: GitHubLink, key: String?) async throws(Trouble) -> [String] {
        let (data, reply) = try await get("\(Self.api)/repositories/\(id)/git/trees/HEAD?recursive=1", accept: "application/vnd.github+json", key: key)
        switch reply.statusCode {
        case 200:
            guard let rows = (try? JSONValue.parse(data))?["tree"].array else { throw .unreadable }
            return RepositoryImages.ranked(rows.compactMap { row in
                guard row["type"] == .string("blob"), let path = row["path"].string, let size = row["size"].int else { return nil }
                return .init(path: path, size: Int(clamping: size))
            }).compactMap { path in
                path.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed).map { link.url + "/raw/HEAD/" + $0 }
            }
        case 404, 409, 410, 451: return []
        default: throw Self.trouble(reply, data)
        }
    }
}
