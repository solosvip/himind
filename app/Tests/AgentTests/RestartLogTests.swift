import Foundation
import Testing
@testable import Agent

/// 后台卡住自动重启的记录（待定 33）：记什么时候、卡在哪、各条线停在哪的那份；统计页数最近几次（第 34 张）。
@Suite struct RestartLogTests {
    private func folder() throws -> URL {
        let url = TestTemp.root.appending(path: "himind-restart-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    /// 顶替 sample 的小脚本；叫它时的第 5 个参数是写到哪个文件
    private func script(_ name: String, _ body: String, in root: URL) throws -> URL {
        let file = root.appending(path: name)
        try Data("#!/bin/sh\n\(body)\n".utf8).write(to: file)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: file.path)
        return file
    }

    @Test("每回卡住记一行；读回来照记的先后，数得出最近几天几次")
    func records() throws {
        let root = try folder()
        defer { try? FileManager.default.removeItem(at: root) }
        let log = RestartLog(root: root)
        let day = Date(timeIntervalSince1970: 1_800_000_000)
        log.write(StallWatch.Stall(part: "资料库", seconds: 60), at: day) { file in
            try? Data("Thread 0: Library.change".utf8).write(to: file)
            return true
        }
        log.write(StallWatch.Stall(part: "窗口发现没有响应", seconds: 10), at: day.addingTimeInterval(86_400 * 3)) { _ in false }
        let entries = log.entries()
        #expect(entries.map(\.part) == ["资料库", "窗口发现没有响应"])
        #expect(entries[0].seconds == 60)
        let sample = try #require(entries[0].sample, "防止卡在哪没留下来，重启把毛病盖住、回头修不了根")
        #expect(try String(contentsOf: log.samples.appending(path: sample), encoding: .utf8).contains("Library.change"))
        #expect(entries[1].sample == nil, "防止采样没成也写上一个不存在的文件名")
        let lines = try String(contentsOf: log.records, encoding: .utf8).split(separator: "\n")
        #expect(lines.count == 2 && lines[0].contains(".txt") && !lines[1].contains(".txt"), "文件里那一行也不写，只有读的时候当没有不够")
        #expect(log.count(since: day.addingTimeInterval(86_400)) == 1)
        #expect(RestartLog(root: root).entries().count == 2, "防止只记在内存里，重启以后就没了")
    }

    @Test("各条线停在哪的那份只留最近 5 份，记录照样全留")
    func keepsFewSamples() throws {
        let root = try folder()
        defer { try? FileManager.default.removeItem(at: root) }
        let log = RestartLog(root: root)
        for hour in 0..<7 {
            log.write(StallWatch.Stall(part: "资料库", seconds: 60), at: Date(timeIntervalSince1970: 1_800_000_000 + Double(hour) * 3600)) { file in
                (try? Data("stacks \(hour)".utf8).write(to: file)) != nil
            }
        }
        let kept = try FileManager.default.contentsOfDirectory(atPath: log.samples.path).sorted()
        #expect(kept.count == 5, "防止反复卡住时采样文件把资料库塞满")
        #expect(log.entries().count == 7)
        #expect(try String(contentsOf: log.samples.appending(path: kept.last!), encoding: .utf8) == "stacks 6", "防止删掉的是最新的")
    }

    @Test("采样当中被杀了：那一笔已经记下，只是没有采样（防：窗口等不及强制重开，这一回什么都没留下）")
    func recordedBeforeSampling() throws {
        let root = try folder()
        defer { try? FileManager.default.removeItem(at: root) }
        let log = RestartLog(root: root)
        var seen: [RestartLog.Entry] = []
        log.write(StallWatch.Stall(part: "资料库", seconds: 60), at: Date(timeIntervalSince1970: 1_800_000_000)) { file in
            seen = log.entries()
            try? Data("半份".utf8).write(to: file)
            return false
        }
        #expect(seen.map(\.part) == ["资料库"], "防止采样之前还没记下这一笔")
        #expect(seen.first?.sample == nil, "防止还没采成就说有采样")
        #expect(log.entries().first?.sample == nil, "防止没采成的半份留着、当成采好的")
        #expect((try? FileManager.default.contentsOfDirectory(atPath: log.samples.path))?.isEmpty == true)
    }

    @Test("采样等多久照醒着的时间算：钟停着就一直等到采好，走过了才算超时")
    func waitsAwakeTime() throws {
        let root = try folder()
        defer { try? FileManager.default.removeItem(at: root) }
        let file = root.appending(path: "停在哪.txt")
        // 换成假的：真的采一回这个装着全部检查的程序要十几秒，Linux 上也没有。真的那个由全链路的「卡住」跑
        let slow = try script("慢的sample.sh", "sleep 0.4; echo 采好了 > \"$5\"", in: root)
        #expect(RestartLog.sampleSelf(into: file, limit: 0.1, now: { 0 }, tool: slow), "要采 0.4 秒，钟没走：防止睡着的那段也算，醒来把快采好的删了")
        #expect(try String(contentsOf: file, encoding: .utf8) == "采好了\n", "写进给它的那个文件")
        var clock: TimeInterval = 0
        var said: [String] = []
        let stuck = try script("卡住的sample.sh", "exec sleep \(Patience.stuck)", in: root)
        #expect(!RestartLog.sampleSelf(into: file, limit: 1, now: { clock += 1; return clock }, say: { said.append($0) }, tool: stuck), "防止采样卡住时一直等下去")
        #expect(said == ["各条线停在哪没采到：sample 1 秒还没采完，停掉了"], "防止没采成只知道没采到、不知道是超时（待定第 130 张）")
    }

    @Test("sample 报错退出、起不来：各说各的为什么（待定第 130 张：CI 里偶发没采到，看不出为什么）")
    func saysWhySampleFailed() throws {
        let root = try folder()
        defer { try? FileManager.default.removeItem(at: root) }
        let file = root.appending(path: "停在哪.txt")
        // 换成一个先说两句、再报错退出的小脚本
        let failing = try script("假的sample.sh", "echo '开始采' >&2\necho 'sample cannot examine process' >&2\nexit 2", in: root)
        var said: [String] = []
        #expect(!RestartLog.sampleSelf(into: file, now: StallWatch.awakeSeconds, say: { said.append($0) }, tool: failing))
        #expect(said == ["各条线停在哪没采到：sample 退出码 2，sample cannot examine process"], "防止只说没采到：要有退出码和它报的最后一句")
        said = []
        #expect(!RestartLog.sampleSelf(into: file, now: StallWatch.awakeSeconds, say: { said.append($0) }, tool: root.appending(path: "没有这个程序")))
        #expect(said.count == 1 && said[0].hasPrefix("各条线停在哪没采到：sample 起不来（"), "防止程序起不来时什么都不说：\(said)")
    }

    @Test("记录文件里有一行读不懂：跳过那一行，别的照读")
    func skipsBrokenLine() throws {
        let root = try folder()
        defer { try? FileManager.default.removeItem(at: root) }
        let log = RestartLog(root: root)
        log.write(StallWatch.Stall(part: "主线程", seconds: 61), at: Date(timeIntervalSince1970: 1_800_000_000)) { _ in false }
        let handle = try FileHandle(forWritingTo: log.records)
        try handle.seekToEnd()
        try handle.write(contentsOf: Data("{半行\n".utf8))
        try handle.close()
        log.write(StallWatch.Stall(part: "资料库", seconds: 60), at: Date(timeIntervalSince1970: 1_800_000_100)) { _ in false }
        #expect(log.entries().map(\.part) == ["主线程", "资料库"], "防止退出时写断了半行，以后的记录全读不出来")
    }
}
