import AVFoundation
import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers
@testable import Agent

// 本机的假图片服务（第 1 段第 04 张工单的检查）：照地址现画一张图，也会演「不在了」「先失败几次」「先不给」。
//   /photo/1600x900.jpg、/photo/40x40.png   这么宽这么高的图（PNG 带一块半透明）
//   /clip.mp4                                 一小段真的 MP4（X 的动图就是这样）
//   /missing.jpg                              404
//   /page.mp4                                 冒充视频的网页
//   /vid/1280x720/a.mp4                       一段假视频（不是真能放的 MP4，内容写着它是哪一档，看下的是哪档、换没换掉；媒体下载第 03 张）
//   /talk/1280x720/a.mp4                      一段真的、有 3 秒声音的 MP4（FakeTalk，转文字的检查用；视频转文字第 01 张）
//   /mute/1280x720/a.mp4                      一段真的、没有声音的 MP4（就是 /clip.mp4）
//   /color/red/64x64.jpg                      一整张红的（green、blue 同样；画面搜索的检查用，假向量服务照颜色算，搜索第 07 张）
//   /scene/a.mp4                              一段 6 秒的 MP4：前 2 秒红、中间 2 秒绿、最后 2 秒蓝
//   /wechat/placeholder.jpg                   微信真的占位图（app/Tests/Samples/WechatPlaceholder.jpg），照样回成功（公众号这条线第 04 张）
//   /wechat/banned/120x80.jpg                 这么宽这么高的一张普通图，回的头里带 x-errinfo: banned（微信拦下时带这个）
//   /vreddit/<编号>/DASHPlaylist.mpd、…        Reddit 的视频：清单、只有画面的、只有声音的各一份（FakeRedditVideo）
// 别的内容用 put 放上去，地址自己起。
// 要图时带没带来源网址记在 referers 里（下载不该带：带了微信回占位图）。
// 某个地址先失败几次用 failNext；先不给、等检查做完别的事再给用 hold 和 release（不靠算时间，机器慢也一样）。
// 借后台自己的本地服务器来听（只认本机）。
final class FakeImageServer: @unchecked Sendable {
    private let lock = NSLock()
    private var failures: [String: Int] = [:]
    private var counts: [String: Int] = [:]
    private var held: Set<String> = []
    private var placed: [String: (body: Data, type: String)] = [:]
    private var referred: [String] = []
    private var waiting: [String: [CheckedContinuation<Void, Never>]] = [:]
    private var server: HTTPServer?

    static func start() throws -> FakeImageServer {
        let fake = FakeImageServer()
        let server = try HTTPServer(port: 0, maxBodyBytes: 1024) { [fake] request in await fake.answer(request) }
        server.start()
        fake.server = server
        return fake
    }

    var port: UInt16 { server?.port ?? 0 }

    func url(_ path: String) -> String { "http://127.0.0.1:\(port)\(path)" }

    func stop() {
        for path in lock.withLock({ Array(held) }) { release(path) }
        server?.stop()
    }

    /// 这个地址回这份内容
    func put(_ path: String, _ body: Data, type: String) { lock.withLock { placed[path] = (body, type) } }

    /// 这个地址先不给：请求到了就等着，直到 release
    func hold(_ path: String) { lock.withLock { _ = held.insert(path) } }

    func release(_ path: String) {
        let continuations = lock.withLock { () -> [CheckedContinuation<Void, Never>] in
            held.remove(path)
            return waiting.removeValue(forKey: path) ?? []
        }
        for continuation in continuations { continuation.resume() }
    }

    func isHeld(_ path: String) -> Bool { lock.withLock { held.contains(path) } }

    /// 这个地址接下来先回 500 这么多次
    func failNext(_ path: String, times: Int) { lock.withLock { failures[path] = times } }

    /// 这个地址被要过几次（看有没有重新下载）
    func requests(_ path: String) -> Int { lock.withLock { counts[path] ?? 0 } }

    /// 带着来源网址来要的那几次，各自写的来源网址
    func referers() -> [String] { lock.withLock { referred } }

    /// 微信真的占位图（2026-12-03 带外站来源网址要文章里的图拿到的那张）
    static let wechatPlaceholder = try! Data(contentsOf: URL(filePath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
        .deletingLastPathComponent().appending(path: "Samples/WechatPlaceholder.jpg"))

    private func answer(_ request: Request) async -> Response {
        let path = request.path
        let failing = lock.withLock { () -> Bool in
            counts[path, default: 0] += 1
            if let referer = request.head.headers["referer"] { referred.append(referer) }
            guard let left = failures[path], left > 0 else { return false }
            failures[path] = left - 1
            return true
        }
        if failing { return Response(status: 500) }
        await withCheckedContinuation { continuation in
            let wait = lock.withLock { () -> Bool in
                guard held.contains(path) else { return false }
                waiting[path, default: []].append(continuation)
                return true
            }
            if !wait { continuation.resume() }
        }
        if let put = lock.withLock({ placed[path] }) { return Response(status: 200, headers: [("Content-Type", put.type)], body: put.body) }
        if let reddit = await FakeRedditVideo.respond(path) { return reddit }
        switch path {
        case "/missing.jpg": return Response(status: 404)
        case "/page.mp4": return Response(status: 200, headers: [("Content-Type", "text/html")], body: Data("<html>请先登录</html>".utf8))
        case "/clip.mp4": return Response(status: 200, headers: [("Content-Type", "video/mp4")], body: (try? await Self.clip.value) ?? Data())
        case "/wechat/placeholder.jpg": return Response(status: 200, headers: [("Content-Type", "image/jpeg")], body: Self.wechatPlaceholder)
        default: break
        }
        if path.hasPrefix("/wechat/banned/"), let (width, height, type) = Self.size(path), let data = Self.image(width, height, type) {
            return Response(status: 200, headers: [("Content-Type", type.preferredMIMEType ?? "image/jpeg"), ("x-errinfo", "banned")], body: data)
        }
        if path.hasPrefix("/mute/") {
            return Response(status: 200, headers: [("Content-Type", "video/mp4")], body: (try? await Self.clip.value) ?? Data())
        }
        if path.hasPrefix("/talk/") {
            return Response(status: 200, headers: [("Content-Type", "video/mp4")], body: (try? await FakeTalk.clip.value) ?? Data())
        }
        if path.hasPrefix("/scene/") {
            return Response(status: 200, headers: [("Content-Type", "video/mp4")], body: (try? await Self.scene.value) ?? Data())
        }
        if path.hasPrefix("/color/"), let color = Self.colors[path.split(separator: "/").dropFirst().first.map(String.init) ?? ""],
           let (width, height, type) = Self.size(path), let data = Self.solid(color, width, height, type) {
            return Response(status: 200, headers: [("Content-Type", type.preferredMIMEType ?? "image/jpeg")], body: data)
        }
        if path.hasPrefix("/vid/") {
            return Response(status: 200, headers: [("Content-Type", "video/mp4")], body: Self.fakeVideo(path))
        }
        guard path.hasPrefix("/photo/"), let (width, height, type) = Self.size(path), let data = Self.image(width, height, type) else {
            return Response(status: 404)
        }
        return Response(status: 200, headers: [("Content-Type", type.preferredMIMEType ?? "image/jpeg")], body: data)
    }

    /// 假视频的内容：写着地址，重复到 4000 字节（按段读的检查要它够长）
    static func fakeVideo(_ path: String) -> Data {
        let line = Data("假视频 \(path)\n".utf8)
        var data = Data()
        while data.count < 4000 { data.append(line) }
        return data
    }

    /// 「/photo/1600x900.jpg」→ 1600、900、JPEG
    /// 地址最后一段「宽x高.格式」；不写格式的（小红书的原图地址就没有，/photo/1080x1440）当 JPEG
    private static func size(_ path: String) -> (Int, Int, UTType)? {
        let name = (path as NSString).lastPathComponent
        let parts = (name as NSString).deletingPathExtension.split(separator: "x").compactMap { Int($0) }
        let ext = (name as NSString).pathExtension
        guard parts.count == 2, let type = ext.isEmpty ? .jpeg : UTType(filenameExtension: ext) else { return nil }
        return (parts[0], parts[1], type)
    }

    /// 一张渐变色的图；PNG 的左上角一块半透明
    static func image(_ width: Int, _ height: Int, _ type: UTType) -> Data? {
        guard let context = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
                                      space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        for row in stride(from: 0, to: height, by: max(1, height / 32)) {
            context.setFillColor(red: Double(row) / Double(height), green: 0.4, blue: 1 - Double(row) / Double(height), alpha: 1)
            context.fill(CGRect(x: 0, y: row, width: width, height: max(1, height / 32)))
        }
        if type == .png {
            context.clear(CGRect(x: 0, y: height / 2, width: width / 2, height: height / 2))
            context.setFillColor(red: 1, green: 0, blue: 0, alpha: 0.5)
            context.fill(CGRect(x: 0, y: height / 2, width: width / 2, height: height / 2))
        }
        return encode(context, type)
    }

    /// 红、绿、蓝（RGB，0～255）
    static let colors: [String: (UInt8, UInt8, UInt8)] = ["red": (220, 30, 30), "green": (30, 200, 40), "blue": (30, 40, 220)]

    /// 一整张同一种颜色的图
    static func solid(_ color: (UInt8, UInt8, UInt8), _ width: Int, _ height: Int, _ type: UTType) -> Data? {
        guard let context = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
                                      space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        context.setFillColor(red: Double(color.0) / 255, green: Double(color.1) / 255, blue: Double(color.2) / 255, alpha: 1)
        context.fill(CGRect(x: 0, y: 0, width: width, height: height))
        return encode(context, type)
    }

    /// 画好的存成这种格式
    private static func encode(_ context: CGContext, _ type: UTType) -> Data? {
        guard let image = context.makeImage() else { return nil }
        let data = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(data, type.identifier as CFString, 1, nil) else { return nil }
        CGImageDestinationAddImage(destination, image, nil)
        return CGImageDestinationFinalize(destination) ? data as Data : nil
    }

    /// 一小段 64×48、三帧的 MP4。所有检查共用这一份、只写一次：每写一次文件里记的时间都不一样，
    /// 并行的检查各写各的，就对不上自己下到的那份了
    private static let clip = Task { try await makeClip() }
    /// 6 秒、每半秒一帧：前 2 秒红、中间 2 秒绿、最后 2 秒蓝（同上，只写一次）
    /// （假 yt-dlp 下画面那档时也给它，FakeYouTubeTools）
    static let scene = Task {
        let order = [colors["red"]!, colors["green"]!, colors["blue"]!]
        return try await makeClip(frames: 12, timescale: 2, fill: { frame, pixels, count in
            let (red, green, blue) = order[frame / 4]
            for pixel in 0..<(count / 4) {
                pixels[pixel * 4] = blue
                pixels[pixel * 4 + 1] = green
                pixels[pixel * 4 + 2] = red
                pixels[pixel * 4 + 3] = 255
            }
        })
    }

    /// width×height、frames 帧，第 n 帧在 n/timescale 秒；fill 给每一帧涂色（BGRA），不给是一帧比一帧亮的灰
    static func makeClip(width: Int = 64, height: Int = 48, frames: Int = 3, timescale: Int32 = 10,
                                 fill: (@Sendable (Int, UnsafeMutablePointer<UInt8>, Int) -> Void)? = nil) async throws -> Data {
        #if os(Linux)
        // Linux 上编不出真视频：造一个外壳一样、每帧只记颜色的（app/Linux/AVFoundation/ClipShell.swift）
        return ClipShell.picture(width: width, height: height, frames: frames, perSecond: Int(timescale)) { frame in
            var pixel = [UInt8](repeating: UInt8(truncatingIfNeeded: 80 * frame + 40), count: 4)
            fill?(frame, &pixel, 4)
            return (pixel[2], pixel[1], pixel[0])
        }
        #else
        let file = TestTemp.root.appending(path: "himind-fake-clip-\(UUID().uuidString).mp4")
        defer { try? FileManager.default.removeItem(at: file) }
        let writer = try AVAssetWriter(outputURL: file, fileType: .mp4)
        let input = AVAssetWriterInput(mediaType: .video, outputSettings: [
            AVVideoCodecKey: AVVideoCodecType.h264, AVVideoWidthKey: width, AVVideoHeightKey: height,
        ])
        let adaptor = AVAssetWriterInputPixelBufferAdaptor(assetWriterInput: input, sourcePixelBufferAttributes: [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA, kCVPixelBufferWidthKey as String: width, kCVPixelBufferHeightKey as String: height,
        ])
        writer.add(input)
        writer.startWriting()
        writer.startSession(atSourceTime: .zero)
        for frame in 0..<frames {
            while !input.isReadyForMoreMediaData { try await Task.sleep(for: .milliseconds(5)) }
            var buffer: CVPixelBuffer?
            CVPixelBufferCreate(nil, width, height, kCVPixelFormatType_32BGRA, nil, &buffer)
            guard let buffer else { continue }
            CVPixelBufferLockBaseAddress(buffer, [])
            let size = CVPixelBufferGetDataSize(buffer)
            if let fill, let base = CVPixelBufferGetBaseAddress(buffer) {
                fill(frame, base.assumingMemoryBound(to: UInt8.self), size)
            } else {
                memset(CVPixelBufferGetBaseAddress(buffer), Int32(80 * frame + 40), size)
            }
            CVPixelBufferUnlockBaseAddress(buffer, [])
            adaptor.append(buffer, withPresentationTime: CMTime(value: CMTimeValue(frame), timescale: timescale))
        }
        input.markAsFinished()
        // 最后一帧也放满它那一段（6 秒的就是 6 秒，不是 5.5 秒）
        writer.endSession(atSourceTime: CMTime(value: CMTimeValue(frames), timescale: timescale))
        await writer.finishWriting()
        return try Data(contentsOf: file)
        #endif
    }
}
