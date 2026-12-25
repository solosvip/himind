import CryptoKit
import Foundation
@testable import Agent

// 检查用的假 YouTube 工具（YouTube这条线第 08 张）：假的 GitHub 发布接口和两样工具的下载文件，绝不连真的 GitHub、YouTube，也不碰真的 Chrome。
//   /repos/yt-dlp/yt-dlp/releases/latest、/repos/denoland/deno/releases/latest   照 GitHub 的样子写最新版、文件的地址、大小、sha256
//   /dl/yt-dlp/<版本>、/dl/deno/<版本>                                           下载文件（yt-dlp 是 sh 脚本，Deno 是装着一个 sh 脚本的 zip）
// 假 yt-dlp：--version 说自己的版本；别的照 mode 文件里写的办，每回的参数一行记进 ran：
//   ok       先报两行进度（下了一半、下完），-f 是画面那档（bv 开头，导出 YouTube 视频，第 09 张）的把 FakeImageServer 那段 6 秒的画面
//            拷到 -o 指的地方，别的拷 FakeTalk 那段 3 秒的声音（合成时画面照声音截成 3 秒）
//   login    不带 --cookies-from-browser 时说要登录（证明不是机器人），带了就照 ok
//   always   带不带都说要登录
//   gone     说视频没了
//   broken <版本>   那一版说一句别的错（像 YouTube 改了、旧的 yt-dlp 下不了），别的版本照 ok
//   said     照 said(…) 给的那句说错
// 哔哩哔哩的一回取画面、声音两样（-o 里写着 height&picture|sound，第 06 张）：两段各拷一份，叫 picture.mp4、sound.mp4；
// 只要声音的（-f 是 ba 开头，第 08 张）只有 sound.mp4。
// brokenDeno 打开时 Deno 的 sha256 写错（看核对不过不用）。
// 假 ffmpeg（导出 1080p 以上转格式，第 10 张；converter 指着它，ffmpeg(false) 拿掉就是这台 Mac 上没有）：每回的参数一行记进 converted，
// 报两行进度（转到 1 秒、转完），把第一个 -i（画面）原样拷到最后那个参数（要写到的文件）。绝不跑真的 ffmpeg。
final class FakeYouTubeTools: @unchecked Sendable {
    private let lock = NSLock()
    private var server: HTTPServer?
    private var counts: [String: Int] = [:]
    private var zips: [String: Data] = [:]
    let folder: URL
    private var versions = (ytdlp: "2026.12.12", deno: "2.9.9")
    private var badDeno = false

    private init(folder: URL) { self.folder = folder }

    static func start() async throws -> FakeYouTubeTools {
        let folder = TestTemp.root.appending(path: "himind-fake-yt-tools-\(UUID().uuidString)", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try await FakeTalk.clip.value.write(to: folder.appending(path: "声音.mp4"))
        try await FakeImageServer.scene.value.write(to: folder.appending(path: "画面.mp4"))
        let fake = FakeYouTubeTools(folder: folder)
        fake.mode("ok")
        fake.ffmpeg(true)
        let server = try HTTPServer(port: 0, maxBodyBytes: 1024) { [fake] request in fake.answer(request.path) }
        server.start()
        fake.server = server
        return fake
    }

    func stop() {
        server?.stop()
        try? FileManager.default.removeItem(at: folder)
    }

    var releases: YouTubeToolReleases {
        YouTubeToolReleases(api: URL(string: "http://127.0.0.1:\(server?.port ?? 0)")!, network: Downloads.offlineNetwork)
    }

    func mode(_ mode: String) { try? Data(mode.utf8).write(to: folder.appending(path: "mode")) }

    /// 接下来每回都说这一句错
    func said(_ words: String) {
        try? Data(words.utf8).write(to: folder.appending(path: "said"))
        mode("said")
    }

    /// 后台找 ffmpeg 只找这一个地方
    var converter: VideoConverter { VideoConverter(candidates: [folder.appending(path: "ffmpeg")]) }

    /// 有没有假 ffmpeg（拿掉就是这台 Mac 上找不到）
    func ffmpeg(_ on: Bool) {
        let file = folder.appending(path: "ffmpeg"), ran = folder.appending(path: "ffmpeg-ran").path
        guard on else { try? FileManager.default.removeItem(at: file); return }
        try? Data("""
        #!/bin/sh
        printf '%s\\n' "$*" >> '\(ran)'
        input=''; prev=''; last=''
        for one in "$@"; do
          [ "$prev" = "-i" ] && [ -z "$input" ] && input="$one"
          prev="$one"; last="$one"
        done
        echo 'out_time_us=1000000'
        echo 'progress=continue'
        cp "$input" "$last"
        echo 'out_time_us=3000000'
        echo 'progress=end'
        """.utf8).write(to: file)
        _ = try? FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: file.path)
    }

    /// 假 ffmpeg 每回收到的参数（一回一行）
    func converted() -> [String] {
        ((try? String(contentsOf: folder.appending(path: "ffmpeg-ran"), encoding: .utf8)) ?? "").split(separator: "\n").map(String.init)
    }
    func release(ytdlp: String? = nil, deno: String? = nil) { lock.withLock { versions = (ytdlp ?? versions.ytdlp, deno ?? versions.deno) } }
    func brokenDeno(_ on: Bool) { lock.withLock { badDeno = on } }
    func requests(_ path: String) -> Int { lock.withLock { counts[path] ?? 0 } }

    /// 假 yt-dlp 每回收到的参数（一回一行）
    func ran() -> [String] {
        ((try? String(contentsOf: folder.appending(path: "ran"), encoding: .utf8)) ?? "").split(separator: "\n").map(String.init)
    }

    private func answer(_ path: String) -> Response {
        let (versions, bad) = lock.withLock { () -> ((ytdlp: String, deno: String), Bool) in
            counts[path, default: 0] += 1
            return (self.versions, badDeno)
        }
        let base = "http://127.0.0.1:\(server?.port ?? 0)"
        switch path {
        case "/repos/yt-dlp/yt-dlp/releases/latest":
            return Self.release(tag: versions.ytdlp, name: "yt-dlp_macos", url: "\(base)/dl/yt-dlp/\(versions.ytdlp)", data: ytdlp(versions.ytdlp))
        case "/repos/denoland/deno/releases/latest":
            let data = (try? deno(versions.deno)) ?? Data()
            return Self.release(tag: "v" + versions.deno, name: "deno-aarch64-apple-darwin.zip", url: "\(base)/dl/deno/\(versions.deno)", data: data,
                                wrongHash: bad)
        default:
            if path.hasPrefix("/dl/yt-dlp/") { return Response(status: 200, body: ytdlp(String(path.dropFirst("/dl/yt-dlp/".count)))) }
            if path.hasPrefix("/dl/deno/"), let zip = try? deno(String(path.dropFirst("/dl/deno/".count))) { return Response(status: 200, body: zip) }
            return Response(status: 404)
        }
    }

    private static func release(tag: String, name: String, url: String, data: Data, wrongHash: Bool = false) -> Response {
        let hash = wrongHash ? String(repeating: "0", count: 64) : SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
        let asset: JSONValue = .object(["name": .string(name), "browser_download_url": .string(url), "size": .int(Int64(data.count)),
                                        "digest": .string("sha256:" + hash)])
        let other: JSONValue = .object(["name": .string(name + ".sha256sum"), "browser_download_url": .string(url + ".sha256sum"), "size": .int(64)])
        return .json(.object(["tag_name": .string(tag), "assets": .array([other, asset])]))
    }

    private func ytdlp(_ version: String) -> Data {
        let mode = folder.appending(path: "mode").path, ran = folder.appending(path: "ran").path, talk = folder.appending(path: "声音.mp4").path
        let picture = folder.appending(path: "画面.mp4").path, said = folder.appending(path: "said").path
        return Data("""
        #!/bin/sh
        if [ "$1" = "--version" ]; then echo '\(version)'; exit 0; fi
        printf '%s\\n' "$*" >> '\(ran)'
        mode=$(cat '\(mode)')
        out=''; login=no; prev=''; format=''
        for one in "$@"; do
          [ "$prev" = "-o" ] && out="$one"
          [ "$prev" = "-f" ] && format="$one"
          [ "$one" = "--cookies-from-browser" ] && login=yes
          prev="$one"
        done
        say_login() {
          echo 'ERROR: [youtube] fakeVid0002: Sign in to confirm you’re not a bot.' \\
            'Use --cookies-from-browser or --cookies for the authentication.' >&2
          exit 1
        }
        case "$mode" in
          login) [ "$login" = yes ] || say_login ;;
          always) say_login ;;
          said) cat '\(said)' >&2; exit 1 ;;
          gone) echo 'ERROR: [youtube] fakeVid0002: Video unavailable. This video has been removed by the uploader' >&2; exit 1 ;;
          'broken \(version)') echo 'ERROR: [youtube] fakeVid0002: nsig extraction failed: Some formats may be missing' >&2; exit 1 ;;
        esac
        echo 'himind 50 100 NA'
        echo 'himind 100 NA 100'
        case "$out" in
          *'%(height&picture|sound)s'*)
            here=$(dirname "$out")
            case "$format" in ba*) ;; *) cp '\(picture)' "$here/picture.mp4" ;; esac
            cp '\(talk)' "$here/sound.mp4"; exit 0 ;;
        esac
        case "$format" in
          bv*) cp '\(picture)' "$out" ;;
          *) cp '\(talk)' "$out" ;;
        esac
        """.utf8)
    }

    /// 装着一个假 deno 的 zip（和真的一样，压缩包里最外层就是 deno）；同一版只做一回
    private func deno(_ version: String) throws -> Data {
        if let made = lock.withLock({ zips[version] }) { return made }
        let work = folder.appending(path: "deno-\(version)", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: work, withIntermediateDirectories: true)
        try Data("#!/bin/sh\necho 'deno \(version)'\n".utf8).write(to: work.appending(path: "deno"))
        let zip = folder.appending(path: "deno-\(version).zip")
        let process = Process()
        process.executableURL = URL(filePath: "/usr/bin/ditto")
        process.arguments = ["-c", "-k", work.appending(path: "deno").path, zip.path]
        try process.run()
        process.waitUntilExit()
        let data = try Data(contentsOf: zip)
        lock.withLock { zips[version] = data }
        return data
    }
}
