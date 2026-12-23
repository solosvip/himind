// 施工地图「推特这条线」第 5 张票：Swift 里怎么存 WebP。
// 苹果的图片框架（ImageIO）能读 WebP、写不了，能写的是 AVIF 和 HEIC；WebP 要靠官方的 libwebp（这里用它的命令行 cwebp 测）。
// 拿公开的样图（柯达测试图，先存成推特那样的 JPEG）和一张画出来的满屏中文截图，比各格式的体积和编码耗时。
//   swift 实验/图片格式/测图片格式.swift <样图文件夹>
// 样图和结果都不进仓库。
import AppKit
import Foundation
import ImageIO
import UniformTypeIdentifiers

let 样图夹 = URL(fileURLWithPath: CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "/tmp/himind-webp/样图")
let 出图夹 = 样图夹.appendingPathComponent("出图")
try? FileManager.default.createDirectory(at: 出图夹, withIntermediateDirectories: true)

func 读(_ url: URL) -> CGImage {
    let 源 = CGImageSourceCreateWithURL(url as CFURL, nil)!
    return CGImageSourceCreateImageAtIndex(源, 0, nil)!
}

func 写(_ 图: CGImage, 到 url: URL, 格式: UTType, 质量: Double?) -> Double {
    let 开始 = Date()
    let 目标 = CGImageDestinationCreateWithURL(url as CFURL, 格式.identifier as CFString, 1, nil)!
    var 选项: [CFString: Any] = [:]
    if let 质量 { 选项[kCGImageDestinationLossyCompressionQuality] = 质量 }
    CGImageDestinationAddImage(目标, 图, 选项 as CFDictionary)
    CGImageDestinationFinalize(目标)
    return Date().timeIntervalSince(开始)
}

/// 用 cwebp 编码，耗时取它自己报的编码时间（不算启动程序的时间）。
func cwebp(_ 输入: URL, 到 输出: URL, 参数: [String]) -> Double {
    let 进程 = Process()
    进程.executableURL = URL(fileURLWithPath: "/opt/homebrew/bin/cwebp")
    进程.arguments = 参数 + ["-v", 输入.path, "-o", 输出.path]
    let 管道 = Pipe()
    进程.standardError = 管道
    进程.standardOutput = Pipe()
    try! 进程.run()
    进程.waitUntilExit()
    let 文字 = String(data: 管道.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8) ?? ""
    let 行 = 文字.split(separator: "\n").first { $0.contains("Time to encode picture") } ?? ""
    return Double(行.split(separator: ":").last?.trimmingCharacters(in: .whitespaces).replacingOccurrences(of: "s", with: "") ?? "") ?? -1
}

func 大小(_ url: URL) -> Int { (try? FileManager.default.attributesOfItem(atPath: url.path)[.size] as? Int) ?? 0 }

/// 画一张 iPhone 尺寸、满屏中文的截图（推特上常见的「截图里全是字」）。
func 画截图(到 url: URL) {
    let 宽 = 1179, 高 = 2556
    let 位图 = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: 宽, pixelsHigh: 高, bitsPerSample: 8, samplesPerPixel: 4,
                              hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: 位图)
    NSColor.white.setFill()
    NSRect(x: 0, y: 0, width: 宽, height: 高).fill()
    let 段落 = "今天把提示词工程的经验整理了一下：先写清楚目标，再给例子，最后说明输出格式。大模型对结构化的指令更敏感，"
        + "ChatGPT 和 Claude 都一样。向量检索做知识库时，切块大小比模型选择更影响效果。"
    let 字体 = [NSAttributedString.Key.font: NSFont.systemFont(ofSize: 44), .foregroundColor: NSColor(white: 0.1, alpha: 1)]
    var y = 高 - 160
    while y > 120 {
        NSAttributedString(string: 段落, attributes: 字体).draw(in: NSRect(x: 60, y: y - 300, width: 宽 - 120, height: 300))
        NSColor(white: 0.9, alpha: 1).setFill()
        NSRect(x: 60, y: y - 330, width: 宽 - 120, height: 2).fill()
        y -= 360
    }
    NSGraphicsContext.restoreGraphicsState()
    try! 位图.representation(using: .png, properties: [:])!.write(to: url)
}

// 准备样图：柯达测试图存成质量 85 的 JPEG（推特下发的照片大多是这样）；截图存 PNG 和 JPEG 两份
var 输入们: [URL] = []
for 名 in (try! FileManager.default.contentsOfDirectory(atPath: 样图夹.path)).sorted() where 名.hasPrefix("kodim") && 名.hasSuffix(".png") {
    let jpg = 出图夹.appendingPathComponent(名.replacingOccurrences(of: ".png", with: ".jpg"))
    _ = 写(读(样图夹.appendingPathComponent(名)), 到: jpg, 格式: .jpeg, 质量: 0.85)
    输入们.append(jpg)
}
let 截图 = 出图夹.appendingPathComponent("截图.png")
画截图(到: 截图)
let 截图jpg = 出图夹.appendingPathComponent("截图.jpg")
_ = 写(读(截图), 到: 截图jpg, 格式: .jpeg, 质量: 0.85)
输入们 += [截图, 截图jpg]

print(String(format: "%-14@ %8@ | %16@ %16@ | %16@ %16@ | %16@", "样图", "原图KB", "WebP 80", "WebP 无损", "AVIF 0.8", "AVIF 1.0", "HEIC 0.8"))
for 输入 in 输入们 {
    let 名 = 输入.deletingPathExtension().lastPathComponent + "." + 输入.pathExtension
    let 图 = 读(输入)
    func 出(_ 后缀: String) -> URL { 出图夹.appendingPathComponent(名 + 后缀) }
    let w80 = cwebp(输入, 到: 出("-80.webp"), 参数: ["-q", "80", "-m", "4"])
    let w无损 = cwebp(输入, 到: 出("-无损.webp"), 参数: ["-lossless", "-z", "6"])
    let a80 = 写(图, 到: 出("-80.avif"), 格式: UTType("public.avif")!, 质量: 0.8)
    let a100 = 写(图, 到: 出("-100.avif"), 格式: UTType("public.avif")!, 质量: 1.0)
    let h80 = 写(图, 到: 出("-80.heic"), 格式: .heic, 质量: 0.8)
    func 格(_ 后缀: String, _ 秒: Double) -> String { String(format: "%5dKB %6.0fms", 大小(出(后缀)) / 1024, 秒 * 1000) }
    print(String(format: "%-14@ %8d | %@ %@ | %@ %@ | %@", 名, 大小(输入) / 1024,
                 格("-80.webp", w80), 格("-无损.webp", w无损), 格("-80.avif", a80), 格("-100.avif", a100), 格("-80.heic", h80)))
}
