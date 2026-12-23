import Foundation

// 浏览器插件跟着 himind 走（插件跟着himind走第 01 张）：插件打在 himind.app 的 Resources 里，Chrome 装的是 himind 自己的一个固定文件夹里那份
// （和资料库位置的记录放在一起）。后台每次启动、外框「在访达中显示」之前都放一次：和应用里那份一样就什么都不动，
// 不一样（升级了 himind）就整份换新——先拷到旁边，再一下换上去，Chrome 不会读到半份。
// Chrome 每次都从这个文件夹读，不会自己拷一份进去：文件夹不能放「下载」这种用户会清理的地方。
public enum PluginHome {
    /// 固定文件夹（从家目录算起）
    public static let place = "Library/Application Support/himind/浏览器插件"
    /// 应用里那份在 Resources 下叫什么
    public static let bundledName = "浏览器插件"
    static let manifest = "manifest.json"

    public struct Missing: Error, CustomStringConvertible {
        public let description: String
        public init(description: String) { self.description = description }
    }

    public static func folder(home: URL) -> URL {
        home.appending(path: place, directoryHint: .isDirectory)
    }

    /// 应用里那份（外框、后台都在 himind.app 的 Contents/MacOS 里，Bundle.main 是 himind.app）；开发时直接跑、没打包的是 nil
    public static func bundled(in bundle: Bundle = .main) -> URL? {
        guard let folder = bundle.resourceURL?.appending(path: bundledName, directoryHint: .isDirectory),
              FileManager.default.fileExists(atPath: folder.appending(path: manifest).path) else { return nil }
        return folder
    }

    /// 应用里那份是哪一版（插件报到时回给它、设置页比对）；没打包的是 nil
    public static func bundledVersion(in bundle: Bundle = .main) -> String? {
        bundled(in: bundle).flatMap(version(at:))
    }

    /// 插件是哪一版：manifest.json 里写的 version；读不到是 nil
    public static func version(at folder: URL) -> String? {
        guard let data = try? Data(contentsOf: folder.appending(path: manifest)),
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return nil }
        return json["version"] as? String
    }

    /// 放好再给出固定文件夹：应用里带着插件就先放一次；没带（开发时直接跑）就看固定文件夹里原来有没有
    public static func prepared(home: URL, bundle: Bundle = .main) throws -> URL {
        let target = folder(home: home)
        if let source = bundled(in: bundle) { try install(from: source, to: target) }
        guard FileManager.default.fileExists(atPath: target.appending(path: manifest).path) else {
            throw Missing(description: "插件文件夹还没准备好：这个 himind 里没带浏览器插件")
        }
        return target
    }

    /// 把 source 放进 target：一样（不算访达留下的 .DS_Store 这类隐藏文件）就不动、回 false；不一样整份换新、回 true。
    /// 先拷到旁边的临时文件夹再换上去；中途出错，原来那份还在。上回中途退出留下的临时文件夹顺手清掉——
    /// 只清一分钟前的：后台和外框可能同时在放，别把对方正在拷的那份删了
    @discardableResult
    public static func install(from source: URL, to target: URL, now: Date = Date()) throws -> Bool {
        let manager = FileManager.default
        let parent = target.deletingLastPathComponent()
        try manager.createDirectory(at: parent, withIntermediateDirectories: true)
        let leftover = ".\(target.lastPathComponent)-"
        for name in (try? manager.contentsOfDirectory(atPath: parent.path)) ?? [] where name.hasPrefix(leftover) {
            let old = parent.appending(path: name)
            let changed = try? manager.attributesOfItem(atPath: old.path)[.modificationDate] as? Date
            guard let changed, now.timeIntervalSince(changed) > 60 else { continue }
            try? manager.removeItem(at: old)
        }
        let wanted = try files(in: source)
        if manager.fileExists(atPath: target.path), let had = try? files(in: target), had == wanted { return false }
        let fresh = parent.appending(path: leftover + UUID().uuidString, directoryHint: .isDirectory)
        defer { try? manager.removeItem(at: fresh) }
        try manager.copyItem(at: source, to: fresh)
        if manager.fileExists(atPath: target.path) {
            _ = try manager.replaceItemAt(target, withItemAt: fresh)
        } else {
            try manager.moveItem(at: fresh, to: target)
        }
        return true
    }

    /// 文件夹里的文件（相对路径 → 内容），跳过隐藏文件；插件只有几十个小文件，整份读进来比较
    static func files(in folder: URL) throws -> [String: Data] {
        let manager = FileManager.default
        var isFolder: ObjCBool = false
        guard manager.fileExists(atPath: folder.path, isDirectory: &isFolder), isFolder.boolValue else {
            throw Missing(description: "找不到插件文件夹：\(folder.path)")
        }
        guard let walker = manager.enumerator(at: folder, includingPropertiesForKeys: [.isRegularFileKey], options: [.skipsHiddenFiles]) else {
            throw Missing(description: "读不了插件文件夹：\(folder.path)")
        }
        let base = folder.standardizedFileURL.path
        var found: [String: Data] = [:]
        for case let file as URL in walker where (try? file.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile) == true {
            let path = file.standardizedFileURL.path
            found[String(path.dropFirst(base.count))] = try Data(contentsOf: file)
        }
        return found
    }
}
