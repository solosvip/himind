import Foundation
import Shared

// 设置页要的（第 1 段第 21 张工单，Shared 的 SettingsAPI）：设置本身（外观那几项在 PaperPreferences，快捷键在 ShortcutPreferences，导出放哪在 ExportPreferences，
// 浏览器插件页的自动保存在 PluginPreferences、小圆钮在 WebDotPreferences）、资料库各部分占多少空间、没下成的图片、浏览器插件的动静。
// 设置一项一行记在核心库的 settings 表里（CoreDatabase），关掉再开还在。
extension Library {
    private static let pluginSeenKey = "plugin_seen_at"
    private static let pluginSavedKey = "plugin_saved_at"
    /// 插件报到时说的自己的版本（插件跟着himind走第 02 张）
    private static let pluginVersionKey = "plugin_version"
    private static let pluginStuckKey = "plugin_stuck"
    private static let storageKey = "storage_measured"
    /// 设置里露着「高级」那一页（待定第 37 张）：1 是露着，没有这一行是藏着
    private static let advancedKey = "advanced_settings"
    /// 插件看着推特时一直来查蓝勾：说话的时间不每回都写进核心库，隔这么久才写一回（设置页按分钟说「刚刚」「几分钟前」）
    static let pluginSeenEvery: TimeInterval = 30

    func settings() throws -> SettingsAPI.Settings {
        SettingsAPI.Settings(imageQuality: try imageQuality(), imageRatios: ImageSizes.ofOriginal,
                             paper: try paper(), paperAlpha: try paperAlphas(),
                             mediaDownload: try mediaDownload(), mediaSources: Self.mediaSources,
                             advanced: try database.setting(Self.advancedKey) == "1", shortcuts: try shortcuts(),
                             exportAsk: try exportAsk(), exportFolder: try exportFolder(), wechatLook: try wechatLook(),
                             wechatAutoSave: try wechatAutoSave(), inboxTweetAutoSave: try inboxTweetAutoSave(),
                             xhsAutoSave: try xhsAutoSave(), douyinAutoSave: try douyinAutoSave(),
                             redditAutoSave: try redditAutoSave(), youtubeAutoSave: try youtubeAutoSave(), biliAutoSave: try biliAutoSave(),
                             insAutoSave: try insAutoSave(),
                             webDot: try webDot(), webDotHidden: try webDotHidden(), photoFiling: try photoFiling(), automatic: try automatics())
    }

    /// 改几项。有一项不对（图片质量不在 70～95 里、纸的名字写法不对、不透明度不在 0～100 里、不认识或下不了的来源）回 Rejection，什么都不改
    func change(_ change: SettingsAPI.Change) throws -> SettingsAPI.Settings {
        if let quality = change.imageQuality, !Self.qualityRange.contains(quality) {
            throw Rejection.badRequest("图片质量应为 \(Self.qualityRange.lowerBound)～\(Self.qualityRange.upperBound) 的整数")
        }
        if let media = change.mediaDownload, let id = Self.notDownloadable(media.ticked) {
            throw Rejection.badRequest("暂不支持下载的来源：\(id)")
        }
        if let paper = change.paper, !SettingsAPI.isPaperName(paper) { throw Rejection.badRequest("纸的名字只能是小写字母、数字、连字符：\(paper)") }
        for (paper, alpha) in change.paperAlpha ?? [:] {
            guard SettingsAPI.isPaperName(paper) else { throw Rejection.badRequest("纸的名字只能是小写字母、数字、连字符：\(paper)") }
            guard SettingsAPI.paperAlphas.contains(alpha) else { throw Rejection.badRequest("纸的不透明度要 0～100 的整数") }
        }
        if let shortcuts = change.shortcuts, !SettingsAPI.isShortcuts(shortcuts) { throw Rejection.badRequest("快捷键要写成「操作: 键」") }
        if let folder = change.exportFolder, !SettingsAPI.isExportFolder(folder) { throw Rejection.badRequest("导出到的文件夹要写完整路径（/ 开头）") }
        if let look = change.wechatLook, !SettingsAPI.wechatLooks.contains(look) { throw Rejection.badRequest("公众号列表只能是 rows（列表）或 cards（大图）") }
        let automatic = try (change.automatic ?? [:]).sorted { $0.key < $1.key }.map { name, on in
            guard let one = SettingsAPI.Automatic(rawValue: name) else { throw Rejection.badRequest("没有这个开关：\(name)") }
            return (one, on)
        }
        if let quality = change.imageQuality { try setImageQuality(quality) }
        if let paper = change.paper { try setPaper(paper) }
        if let tuned = change.paperAlpha, !tuned.isEmpty { try mergePaperAlphas(tuned) }
        if let media = change.mediaDownload { try setMediaDownload(media) }
        if let advanced = change.advanced { try database.setSetting(Self.advancedKey, advanced ? "1" : "0") }
        if let shortcuts = change.shortcuts { try setShortcuts(shortcuts) }
        if let ask = change.exportAsk { try setExportAsk(ask) }
        if let folder = change.exportFolder { try setExportFolder(folder) }
        if let look = change.wechatLook { try setWechatLook(look) }
        if let on = change.wechatAutoSave { try setWechatAutoSave(on) }
        if let on = change.inboxTweetAutoSave { try setInboxTweetAutoSave(on) }
        if let on = change.xhsAutoSave { try setXhsAutoSave(on) }
        if let on = change.douyinAutoSave { try setDouyinAutoSave(on) }
        if let on = change.redditAutoSave { try setRedditAutoSave(on) }
        if let on = change.youtubeAutoSave { try setYoutubeAutoSave(on) }
        if let on = change.biliAutoSave { try setBiliAutoSave(on) }
        if let on = change.insAutoSave { try setInsAutoSave(on) }
        if let on = change.webDot { try setWebDot(on) }
        if let site = change.webDotRestore { try restoreWebDot(on: site) }
        if let on = change.photoFiling { try setPhotoFiling(on) }
        for (one, on) in automatic { try setAutomatic(one, on) }
        return try settings()
    }

    /// 没下成的、排着队的；busy 是下载工人这会儿在不在干活（它在 Downloads 里，由叫的地方问好了带过来）
    func downloadStatus(busy: Bool) throws -> SettingsAPI.Downloads {
        let failures = try database.downloads.failures()
        return SettingsAPI.Downloads(failed: failures.failed, reasons: failures.reasons.map { .init(reason: $0.reason, count: $0.count) },
                                     waiting: try database.downloads.waitingCount(), busy: busy)
    }

    /// 插件来说话了；saved：这回存下（或重新抓取）了一条；hello：这回是报到，说了自己是哪一版、是不是更新不了。变了才写
    func notePlugin(saved: Bool, hello: PluginProtocol.Hello? = nil) throws {
        let time = now()
        if let hello, hello.plugin != pluginVersionWritten {
            try database.setSetting(Self.pluginVersionKey, hello.plugin)
            pluginVersionWritten = hello.plugin
        }
        if let hello, hello.stuck != pluginStuckWritten {
            try database.setSetting(Self.pluginStuckKey, hello.stuck ? "1" : "0")
            pluginStuckWritten = hello.stuck
        }
        if saved { try database.setSetting(Self.pluginSavedKey, CoreDatabase.timestamp(time)) }
        if saved || pluginSeenWritten.map({ time.timeIntervalSince($0) >= Self.pluginSeenEvery }) ?? true {
            try database.setSetting(Self.pluginSeenKey, CoreDatabase.timestamp(time))
            pluginSeenWritten = time
        }
    }

    /// bundled：应用里带的那份插件是哪一版（PluginHome.bundledVersion，由叫的地方带过来）
    func pluginStatus(bundled: String? = nil) throws -> SettingsAPI.Plugin {
        SettingsAPI.Plugin(seenAt: try database.setting(Self.pluginSeenKey).flatMap(CoreDatabase.date(from:)),
                           savedAt: try database.setting(Self.pluginSavedKey).flatMap(CoreDatabase.date(from:)),
                           version: try database.setting(Self.pluginVersionKey), bundled: bundled,
                           stuck: try database.setting(Self.pluginStuckKey) == "1" ? true : nil)
    }

    /// 资料库各部分占多少硬盘（和访达「显示简介」里的「磁盘上」、du 数的一样：按占了几块算，不按文件里有几个字节）。
    /// 把文件一个个数一遍，大的资料库要一会儿（百万条约 2～3 分钟）：不在这个 actor 里数，免得这段时间里收件都排着队等；设置页经 StorageMeter 要，不直接叫它
    nonisolated func storage() -> SettingsAPI.Storage {
        let names: [Area: String] = [.items: "items", .database: "database", .cache: "cache", .models: "models", .runtimes: "runtimes"]
        var bytes: [String: Int64] = [:]
        var media: [String: Int64] = [:]
        var semanticIndex: Int64 = 0
        var seen = DiskUse.Seen()
        let top = (try? FileManager.default.contentsOfDirectory(at: root, includingPropertiesForKeys: nil)) ?? []
        for entry in top {
            let area = Area(rawValue: entry.lastPathComponent)
            // 运行环境、缓存里下库下的：一起数，克隆出来的同一份只算一次，都算运行环境（设置页写「本地模型」）
            switch area {
            case .runtimes:
                bytes["runtimes", default: 0] += DiskUse.bytes(entry, seen: &seen)
            case .items:
                let counted = DiskUse.items(entry)
                bytes["items", default: 0] += counted.total
                media = counted.media
            case .database:
                bytes["database", default: 0] += DiskUse.bytes(entry)
                // 再单独数一遍语义索引（统计页第 04 张）：只是几个文件，不费事
                semanticIndex = DiskUse.bytes(entry.appending(path: SemanticIndex.folderName))
            case .cache:
                let inside = (try? FileManager.default.contentsOfDirectory(at: entry, includingPropertiesForKeys: nil)) ?? []
                for one in inside {
                    if Self.modelCaches.contains(one.lastPathComponent) {
                        bytes["runtimes", default: 0] += DiskUse.bytes(one, seen: &seen)
                    } else {
                        bytes["cache", default: 0] += DiskUse.bytes(one)
                    }
                }
            default:
                bytes[area.flatMap { names[$0] } ?? "other", default: 0] += DiskUse.bytes(entry)
            }
        }
        let order = [Area.items, .database, .cache, .models, .runtimes].compactMap { names[$0] } + ["other"]
        return SettingsAPI.Storage(parts: order.map { SettingsAPI.Storage.Part(name: $0, bytes: bytes[$0] ?? 0) },
                                   media: SettingsAPI.storageMedia.map { SettingsAPI.Storage.Part(name: $0, bytes: media[$0] ?? 0) },
                                   semanticIndex: semanticIndex)
    }

    /// 资料库所在的那块盘还剩多少（SettingsAPI.Storage.free）：照访达「可用」，算上系统能腾出来的；读不出来是 nil
    nonisolated func freeSpace() -> Int64? {
        let values = try? root.resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey, .volumeAvailableCapacityKey])
        return values?.volumeAvailableCapacityForImportantUsage ?? values?.volumeAvailableCapacity.map(Int64.init)
    }

    /// 「缓存」里是本地模型下载下来的：下库的缓存（uv）、下载中转（ModelRuntime）
    private static let modelCaches: Set<String> = ["uv", "下载"]

    /// 上回数的各部分多大、什么时候数的（StorageMeter 记的，后台重开也在；没数过、读不懂是 nil）
    func savedStorage() -> SettingsAPI.Storage? {
        guard let text = try? database.setting(Self.storageKey), let saved = try? Self.storageCoder.decoder.decode(SavedStorage.self, from: Data(text.utf8)) else { return nil }
        return SettingsAPI.Storage(parts: saved.parts, media: saved.media ?? [], semanticIndex: saved.semanticIndex, measuredAt: saved.measuredAt)
    }

    func saveStorage(_ storage: SettingsAPI.Storage) throws {
        guard let measuredAt = storage.measuredAt else { return }
        let saved = SavedStorage(parts: storage.parts, media: storage.media, semanticIndex: storage.semanticIndex, measuredAt: measuredAt)
        let data = try Self.storageCoder.encoder.encode(saved)
        try database.setSetting(Self.storageKey, String(decoding: data, as: UTF8.self))
    }

    private struct SavedStorage: Codable {
        var parts: [SettingsAPI.Storage.Part]
        /// 升级前记下的没有（统计页第 02 张起才分开数媒体）
        var media: [SettingsAPI.Storage.Part]?
        /// 统计页第 04 张起才单独数
        var semanticIndex: Int64?
        var measuredAt: Date
    }

    private static var storageCoder: (encoder: JSONEncoder, decoder: JSONDecoder) {
        let encoder = JSONEncoder(), decoder = JSONDecoder()
        encoder.dateEncodingStrategy = .iso8601
        decoder.dateDecodingStrategy = .iso8601
        return (encoder, decoder)
    }
}
