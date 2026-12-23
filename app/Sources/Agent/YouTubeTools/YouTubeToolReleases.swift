import Foundation

// YouTube 工具去哪下（YouTubeTools，YouTube这条线第 08 张）：问 GitHub 的发布接口，yt-dlp 和 Deno 各自最新的那一版。
// 只认官方仓库的 macOS（Apple 芯片）那一份：yt-dlp 的 yt-dlp_macos（自带解题脚本 yt-dlp-ejs），Deno 的 deno-aarch64-apple-darwin.zip。
// GitHub 给每个文件写了大小和 sha256（digest），下完照它核对（FileDownload），对不上不用。检查换成本机的假接口，绝不连真的 GitHub。
struct YouTubeToolReleases: Sendable {
    struct Failure: Error, CustomStringConvertible {
        let description: String
    }

    /// 一个要下的文件
    struct Asset: Sendable, Equatable {
        let url: URL
        let size: Int64
        let sha256: String
    }

    /// 一样工具最新的那一版：版本号（yt-dlp 写日期「2026.12.12」，Deno 去掉前面的 v「2.9.9」）和要下的那个文件
    struct Release: Sendable, Equatable {
        let version: String
        let asset: Asset
    }

    /// 发布接口的地址（真的是 https://api.github.com）
    let api: URL
    let network: URLSessionConfiguration

    static func live(network: URLSessionConfiguration) -> YouTubeToolReleases {
        YouTubeToolReleases(api: URL(string: "https://api.github.com")!, network: network)
    }

    func ytdlp() async throws -> Release { try await latest("yt-dlp/yt-dlp", file: "yt-dlp_macos") }
    func deno() async throws -> Release { try await latest("denoland/deno", file: "deno-aarch64-apple-darwin.zip") }

    private func latest(_ repo: String, file: String) async throws -> Release {
        var request = URLRequest(url: api.appending(path: "repos/\(repo)/releases/latest"), timeoutInterval: 30)
        request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        let session = URLSession(configuration: network)
        defer { session.finishTasksAndInvalidate() }
        let (data, response) = try await session.data(for: request)
        guard (response as? HTTPURLResponse)?.statusCode == 200 else {
            throw Failure(description: "GitHub 回了 \((response as? HTTPURLResponse)?.statusCode ?? 0)（问 \(repo) 最新版时）")
        }
        guard case .object(let release) = try JSONValue.parse(data), case .string(let tag)? = release["tag_name"],
              case .array(let assets)? = release["assets"] else { throw Failure(description: "GitHub 回的 \(repo) 最新版看不懂") }
        let found = assets.first { $0["name"].string == file }
        guard let found, let address = found["browser_download_url"].string, let url = URL(string: address), let size = found["size"].int,
              let digest = found["digest"].string, digest.hasPrefix("sha256:") else {
            throw Failure(description: "\(repo) 最新版（\(tag)）里没有 \(file)，或者没写大小、校验码")
        }
        let version = tag.hasPrefix("v") ? String(tag.dropFirst()) : tag
        return Release(version: version, asset: Asset(url: url, size: size, sha256: String(digest.dropFirst("sha256:".count))))
    }
}
