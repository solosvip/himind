import Foundation
import Shared
import Testing
@testable import Agent

// 转文字接口里不用起后台就能查的几样（本地模型共享第 04 张）：读表单、语言换写法、几段字拼成整段、字幕的时间、存临时文件用的扩展名。
@Suite struct TranscriptionsRouteTests {
    @Test("读表单：照 boundary 分段，字和文件都原样取出（文件里的换行、二进制不动）；文件名里带分号、引号的照引号读，filename* 写的也认；不是表单、缺结尾的读不懂")
    func formData() throws {
        let audio = Data([0, 13, 10, 45, 45, 255]) + Data("\r\n--not-the-boundary\r\n".utf8)
        var body = Data("--b0und\r\nContent-Disposition: form-data; name=\"model\"\r\n\r\nTiny-ASR\r\n".utf8)
        body += Data("--b0und\r\nContent-Disposition: form-data; name=\"file\"; filename=\"会议;第\\\"2\\\"段.mp3\"\r\nContent-Type: audio/mpeg\r\n\r\n".utf8)
        body += audio + Data("\r\n--b0und--\r\n".utf8)
        let parts = try #require(FormData.parse(body, contentType: "multipart/form-data; boundary=\"b0und\""))
        #expect(parts.map(\.name) == ["model", "file"])
        #expect(parts[0].data == Data("Tiny-ASR".utf8) && parts[0].filename == nil)
        #expect(parts[1].data == audio && parts[1].filename == "会议;第\"2\"段.mp3" && parts[1].contentType == "audio/mpeg")

        #expect(FormData.parse(body, contentType: "application/json") == nil)
        #expect(FormData.parse(body, contentType: "multipart/form-data") == nil, "没写 boundary")
        #expect(FormData.parse(body.dropLast(12), contentType: "multipart/form-data; boundary=b0und") == nil, "没有结尾那条分隔线")
        let old = Data("--b0und\r\nContent-Disposition: form-data; name=\"file\"; filename*=utf-8''%E4%BC%9A.mp3\r\n\r\nv\r\n--b0und--\r\n".utf8)
        #expect(FormData.parse(old, contentType: "multipart/form-data; boundary=b0und")?.first?.filename == "会.mp3", "老的 Python 库写的中文文件名")
        let headless = Data("--b0und\r\nX\r\n\r\nv\r\n--b0und--\r\n".utf8)
        #expect(FormData.parse(headless, contentType: "multipart/form-data; boundary=b0und") == nil, "头不是「名字: 值」")
    }

    @Test("语言换成模型认的写法：两个字母、带地区、大小写、下划线、写全了的英文名都认；粤语认 yue 和 zh-yue；认不出的是 nil")
    func languages() {
        #expect(["zh", "zh-CN", "ZH_tw"].allSatisfy { SpeechLanguages.name(for: $0) == "Chinese" })
        #expect(SpeechLanguages.name(for: "en") == "English" && SpeechLanguages.name(for: " ja ") == "Japanese")
        #expect(SpeechLanguages.name(for: "yue") == "Cantonese" && SpeechLanguages.name(for: "zh-yue") == "Cantonese")
        #expect(SpeechLanguages.name(for: "english") == "English" && SpeechLanguages.name(for: "Chinese") == "Chinese")
        #expect(SpeechLanguages.name(for: "xx") == nil && SpeechLanguages.name(for: "klingon") == nil)
        #expect(SpeechLanguages.codes.contains("zh") && SpeechLanguages.codes.allSatisfy { $0.count == 2 })
    }

    @Test("几段字拼成整段：中文、日语之间不加空格，两边都是拉丁字母的加一个；英文之间加一个；空的段跳过")
    func joined() {
        #expect(SpeechLanguages.joined(["大家好，", " 今天讲 Swift", "Swift 很好用"], language: "Chinese") == "大家好，今天讲 Swift Swift 很好用")
        #expect(SpeechLanguages.joined(["こんにちは", "", "世界"], language: "Japanese") == "こんにちは世界")
        #expect(SpeechLanguages.joined(["Hello there.", "  ", "How are you?"], language: "English") == "Hello there. How are you?")
        #expect(SpeechLanguages.joined(["Bonjour", "à tous"], language: nil) == "Bonjour à tous", "听不出语言的照加空格")
        #expect(SpeechLanguages.joined([], language: "Chinese").isEmpty)
    }

    @Test("字幕的时间：时:分:秒，srt 用逗号、vtt 用点隔开毫秒，超过一小时照写")
    func subtitleTimes() {
        #expect(TranscriptFormats.time(0, ",") == "00:00:00,000")
        #expect(TranscriptFormats.time(3661.5, ",") == "01:01:01,500")
        #expect(TranscriptFormats.time(59.9996, ".") == "00:01:00.000", "四舍五入到毫秒进位")
        let segments: [ItemDetail.TranscriptSegment] = [.init(start: 1.25, end: 2, text: "一")]
        #expect(TranscriptFormats.srt(segments) == "1\n00:00:01,250 --> 00:00:02,000\n一\n\n")
        #expect(TranscriptFormats.vtt(segments) == "WEBVTT\n\n00:00:01.250 --> 00:00:02.000\n一\n\n")
        #expect(TranscriptFormats.vtt([]) == "WEBVTT\n\n")
    }

    @Test("存临时文件用的扩展名：照文件名（小写），没有、太长、带怪字的照类型猜，都看不出是空的")
    func endings() {
        #expect(TranscriptionsRoute.ending("会议.MP3", nil) == "mp3")
        #expect(TranscriptionsRoute.ending("a.b.m4a", "audio/mpeg") == "m4a")
        #expect(TranscriptionsRoute.ending("录音", "audio/x-wav; codecs=1") == "wav")
        #expect(TranscriptionsRoute.ending("x.../../etc", "video/quicktime") == "mov", "防：文件名里带路径")
        #expect(TranscriptionsRoute.ending(nil, "application/octet-stream").isEmpty)
    }
}
