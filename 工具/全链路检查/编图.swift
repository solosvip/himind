// 全链路检查用的图（跑检查.sh 的「详情」那一段）：编一张 600×400 的 JPEG 和一段 64×48、两秒循环的 MP4（X 的动图就是这样），
// 还有一段只有声音的两秒 MP4（视频转文字第 01 张，转文字.sh 当 X 的视频存；放在 vid/avc1/64x48/ 下，和 X 的视频地址一样写着几乘几），
// 放进给定的文件夹，由本机的小网页服务交给后台下载。画面是纯色渐变、声音是一个 440Hz 的音，不含任何真内容。
// 用法：swift 编图.swift <文件夹>
import AVFoundation
import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

let folder = URL(filePath: CommandLine.arguments[1], directoryHint: .isDirectory)
try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)

func gradient(width: Int, height: Int, shade: CGFloat) -> CGImage {
    let context = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
                            space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    let colors = [CGColor(red: 0.8, green: 0.6 * shade, blue: 0.5, alpha: 1), CGColor(red: 0.3, green: 0.4, blue: 0.7 * shade, alpha: 1)] as CFArray
    let fill = CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB)!, colors: colors, locations: [0, 1])!
    context.drawLinearGradient(fill, start: .zero, end: CGPoint(x: width, y: height), options: [])
    return context.makeImage()!
}

let photo = folder.appending(path: "photo.jpg")
let destination = CGImageDestinationCreateWithURL(photo as CFURL, UTType.jpeg.identifier as CFString, 1, nil)!
CGImageDestinationAddImage(destination, gradient(width: 600, height: 400, shade: 1), nil)
guard CGImageDestinationFinalize(destination) else { fatalError("JPEG 没写出来") }

let clip = folder.appending(path: "clip.mp4")
try? FileManager.default.removeItem(at: clip)
let writer = try AVAssetWriter(outputURL: clip, fileType: .mp4)
let input = AVAssetWriterInput(mediaType: .video, outputSettings: [AVVideoCodecKey: AVVideoCodecType.h264, AVVideoWidthKey: 64, AVVideoHeightKey: 48])
let adaptor = AVAssetWriterInputPixelBufferAdaptor(assetWriterInput: input, sourcePixelBufferAttributes: [
    kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA, kCVPixelBufferWidthKey as String: 64, kCVPixelBufferHeightKey as String: 48,
])
writer.add(input)
writer.startWriting()
writer.startSession(atSourceTime: .zero)
for frame in 0..<20 {
    while !input.isReadyForMoreMediaData { Thread.sleep(forTimeInterval: 0.005) }
    var buffer: CVPixelBuffer?
    CVPixelBufferCreate(nil, 64, 48, kCVPixelFormatType_32BGRA, nil, &buffer)
    guard let buffer else { continue }
    CVPixelBufferLockBaseAddress(buffer, [])
    memset(CVPixelBufferGetBaseAddress(buffer), Int32(10 * frame + 40), CVPixelBufferGetDataSize(buffer))
    CVPixelBufferUnlockBaseAddress(buffer, [])
    adaptor.append(buffer, withPresentationTime: CMTime(value: CMTimeValue(frame), timescale: 10))
}
input.markAsFinished()
let done = DispatchSemaphore(value: 0)
writer.finishWriting { done.signal() }
done.wait()
guard writer.status == .completed else { fatalError("MP4 没写出来：\(String(describing: writer.error))") }

// 只有声音的那段：两秒 440Hz，AAC
let talkFolder = folder.appending(path: "vid/avc1/64x48", directoryHint: .isDirectory)
try FileManager.default.createDirectory(at: talkFolder, withIntermediateDirectories: true)
let talk = talkFolder.appending(path: "talk.mp4")
try? FileManager.default.removeItem(at: talk)
let rate = 44_100
let speaker = try AVAssetWriter(outputURL: talk, fileType: .mp4)
let voice = AVAssetWriterInput(mediaType: .audio, outputSettings: [AVFormatIDKey: kAudioFormatMPEG4AAC, AVSampleRateKey: rate, AVNumberOfChannelsKey: 1, AVEncoderBitRateKey: 64_000])
speaker.add(voice)
speaker.startWriting()
speaker.startSession(atSourceTime: .zero)
var pcm = AudioStreamBasicDescription(mSampleRate: Double(rate), mFormatID: kAudioFormatLinearPCM, mFormatFlags: kLinearPCMFormatFlagIsSignedInteger | kLinearPCMFormatFlagIsPacked,
                                      mBytesPerPacket: 2, mFramesPerPacket: 1, mBytesPerFrame: 2, mChannelsPerFrame: 1, mBitsPerChannel: 16, mReserved: 0)
var format: CMAudioFormatDescription?
CMAudioFormatDescriptionCreate(allocator: nil, asbd: &pcm, layoutSize: 0, layout: nil, magicCookieSize: 0, magicCookie: nil, extensions: nil, formatDescriptionOut: &format)
for second in 0..<2 {
    while !voice.isReadyForMoreMediaData { Thread.sleep(forTimeInterval: 0.005) }
    var samples = (0..<rate).map { Int16(sin(Double(second * rate + $0) * 2 * .pi * 440 / Double(rate)) * 8000) }
    var block: CMBlockBuffer?
    CMBlockBufferCreateWithMemoryBlock(allocator: nil, memoryBlock: nil, blockLength: rate * 2, blockAllocator: nil, customBlockSource: nil,
                                       offsetToData: 0, dataLength: rate * 2, flags: kCMBlockBufferAssureMemoryNowFlag, blockBufferOut: &block)
    guard let block, let format else { fatalError("声音没编出来") }
    samples.withUnsafeMutableBytes { _ = CMBlockBufferReplaceDataBytes(with: $0.baseAddress!, blockBuffer: block, offsetIntoDestination: 0, dataLength: rate * 2) }
    var sample: CMSampleBuffer?
    CMAudioSampleBufferCreateReadyWithPacketDescriptions(allocator: nil, dataBuffer: block, formatDescription: format, sampleCount: rate,
                                                         presentationTimeStamp: CMTime(value: CMTimeValue(second * rate), timescale: CMTimeScale(rate)),
                                                         packetDescriptions: nil, sampleBufferOut: &sample)
    guard let sample else { fatalError("声音没编出来") }
    voice.append(sample)
}
voice.markAsFinished()
let spoken = DispatchSemaphore(value: 0)
speaker.finishWriting { spoken.signal() }
spoken.wait()
guard speaker.status == .completed else { fatalError("有声音的 MP4 没写出来：\(String(describing: speaker.error))") }
