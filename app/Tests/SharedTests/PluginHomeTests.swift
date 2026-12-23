import Foundation
import Testing
@testable import Shared

// 浏览器插件放进 himind 自己的固定文件夹（插件跟着himind走第 01 张）：第一次放、一样时不动、不一样时整份换新、中途出错原来那份还在。
// 都在临时文件夹里做，不碰用户的；每条检查完（过了、没过都算）在 deinit 里删掉。
@Suite final class PluginHomeTests {
    let root: URL
    let source: URL
    let target: URL

    init() throws {
        root = FileManager.default.temporaryDirectory.appending(path: "himind-plugin-\(UUID().uuidString)", directoryHint: .isDirectory)
        source = root.appending(path: "应用里/浏览器插件", directoryHint: .isDirectory)
        target = PluginHome.folder(home: root.appending(path: "家", directoryHint: .isDirectory))
        try write("manifest.json", #"{"name": "himind 保存一切", "version": "0.4.5"}"#)
        try write("后台.js", "// 后台")
        try write("通用/协议.js", "// 协议")
    }

    deinit {
        try? FileManager.default.removeItem(at: root)
    }

    func write(_ name: String, _ text: String, in folder: URL? = nil) throws {
        let file = (folder ?? source).appending(path: name)
        try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data(text.utf8).write(to: file)
    }

    func read(_ name: String) throws -> String {
        try String(contentsOf: target.appending(path: name), encoding: .utf8)
    }

    func siblings() throws -> [String] {
        try FileManager.default.contentsOfDirectory(atPath: target.deletingLastPathComponent().path).sorted()
    }

    @Test("固定文件夹和资料库位置的记录放在一起：家目录下的 Library/Application Support/himind/浏览器插件") func place() {
        let home = URL(filePath: "/Users/someone", directoryHint: .isDirectory)
        #expect(PluginHome.folder(home: home).path == "/Users/someone/Library/Application Support/himind/浏览器插件")
        #expect(PluginHome.folder(home: home).deletingLastPathComponent().path
            == home.appending(path: LibraryLocation.record).deletingLastPathComponent().path)
    }

    @Test("第一次放：整份拷进去，读得出版本；旁边不留临时文件夹") func first() throws {
        #expect(try PluginHome.install(from: source, to: target))
        #expect(try read("通用/协议.js") == "// 协议")
        #expect(PluginHome.version(at: target) == "0.4.5")
        #expect(try siblings() == ["浏览器插件"])
    }

    @Test("一样时不动：回 false，文件夹还是原来那个（Chrome 读着的不被换掉）；访达留下的 .DS_Store 不算不一样") func same() throws {
        try PluginHome.install(from: source, to: target)
        try write(".DS_Store", "访达记的", in: target)
        let before = try FileManager.default.attributesOfItem(atPath: target.path)[.systemFileNumber] as? Int
        #expect(try !PluginHome.install(from: source, to: target))
        #expect(try FileManager.default.attributesOfItem(atPath: target.path)[.systemFileNumber] as? Int == before)
    }

    @Test("不一样时整份换新：改了的、新加的都到，删掉的、固定文件夹里多出来的都不留；旁边不留临时文件夹") func replace() throws {
        try PluginHome.install(from: source, to: target)
        try write("多出来的.js", "// 不该留", in: target)
        try write("manifest.json", #"{"name": "himind 保存一切", "version": "0.4.6"}"#)
        try write("平台/公众号/整页.js", "// 新加的")
        try FileManager.default.removeItem(at: source.appending(path: "后台.js"))
        #expect(try PluginHome.install(from: source, to: target))
        #expect(PluginHome.version(at: target) == "0.4.6")
        #expect(try read("平台/公众号/整页.js") == "// 新加的")
        #expect(!FileManager.default.fileExists(atPath: target.appending(path: "后台.js").path))
        #expect(!FileManager.default.fileExists(atPath: target.appending(path: "多出来的.js").path))
        #expect(try siblings() == ["浏览器插件"])
    }

    @Test("中途出错原来那份还在：应用里那份找不到时报错、不动固定文件夹；上回中途退出留下的临时文件夹清掉，刚建的（另一边正在拷）留着") func failure() throws {
        try PluginHome.install(from: source, to: target)
        let parent = target.deletingLastPathComponent()
        let stale = parent.appending(path: ".浏览器插件-上回没换完", directoryHint: .isDirectory)
        let busy = parent.appending(path: ".浏览器插件-外框正在拷", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: stale, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: busy, withIntermediateDirectories: true)
        try FileManager.default.setAttributes([.modificationDate: Date(timeIntervalSinceNow: -120)], ofItemAtPath: stale.path)
        #expect(throws: PluginHome.Missing.self) { try PluginHome.install(from: root.appending(path: "没有这个"), to: target) }
        #expect(PluginHome.version(at: target) == "0.4.5")
        #expect(try siblings() == [".浏览器插件-外框正在拷", "浏览器插件"])
    }

    @Test("prepared：没打包的（测试里 Bundle.main 不带插件）不放，固定文件夹里没有就报错，有就给出它") func prepared() throws {
        let home = root.appending(path: "家", directoryHint: .isDirectory)
        #expect(PluginHome.bundled() == nil)
        #expect(throws: PluginHome.Missing.self) { try PluginHome.prepared(home: home) }
        try PluginHome.install(from: source, to: target)
        #expect(try PluginHome.prepared(home: home).path == target.path)
    }
}
