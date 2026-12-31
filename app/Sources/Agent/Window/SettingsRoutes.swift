import Foundation
import Shared

// 设置页用的接口（Shared 的 SettingsAPI，第 1 段第 21 张工单）：网页经外框转过来，外框是本机程序、不带 Origin。
// 和列表那几条一样，带 Origin 的一律不收：插件、网页都改不了设置、读不到资料库在哪。
// 写错了回 400，原话写清楚哪里不对（网页把它当成「没改成」的原因给人看）。
struct SettingsRoutes: Sendable {
    let library: Library
    let downloads: Downloads
    let storage: StorageMeter
    /// 应用里带的那份插件是哪一版（PluginHome.bundledVersion）：浏览器插件页拿它和 Chrome 里那份比
    var bundledPlugin: String?

    func handle(_ request: Request) async -> Response {
        guard request.origin == nil else { return .rejected("这个接口只给 himind 窗口用", status: 403) }
        do {
            switch (request.method, request.path) {
            case ("GET", SettingsAPI.settings): return .encoded(try await library.settings())
            case ("PUT", SettingsAPI.settings): return .encoded(try await library.change(try Self.change(request.body)))
            case ("GET", SettingsAPI.library): return .encoded(SettingsAPI.Library(path: library.root.path))
            case ("GET", SettingsAPI.storage): return .encoded(await storageNow())
            // 「重新计算」（统计页第 04 张）：不管上回多久前数的都重数
            case ("POST", SettingsAPI.storage):
                await storage.invalidate()
                return .encoded(await storageNow())
            case ("GET", SettingsAPI.downloads): return .encoded(try await status())
            case ("POST", SettingsAPI.retry):
                try await library.retryFailedDownloads()
                await downloads.kick()
                return .encoded(try await status())
            case ("GET", SettingsAPI.plugin): return .encoded(try await library.pluginStatus(bundled: bundledPlugin))
            case (_, let path) where SettingsAPI.paths.contains(path):
                return .rejected("\(path) 不收 \(request.method)", status: 405)
            default: return .rejected("没有这个接口：\(request.path)", status: 404)
            }
        } catch let rejection as Rejection {
            return .rejected(rejection.message, status: rejection.status)
        } catch {
            AgentLog.write("\(request.method) \(request.path) 出错：\(error)")
            return .rejected("读取或保存设置时出错，详细信息已记录在后台日志中", status: 500)
        }
    }

    /// 已用空间（StorageMeter 记着的或刚数的），带上盘还剩多少：这一样每回现读
    private func storageNow() async -> SettingsAPI.Storage {
        var shown = await storage.current()
        shown.free = library.freeSpace()
        return shown
    }

    private func status() async throws -> SettingsAPI.Downloads {
        try await library.downloadStatus(busy: await downloads.busy)
    }

    /// 改得了的几项。助手那边也要样样改得了，或者写明为什么不给它（Deeds.settingsKept）
    static let known: Set<String> = ["image_quality", "paper", "paper_alpha", "media_download", "advanced", "shortcuts", "export_ask", "export_folder",
                                     "wechat_look", "wechat_auto_save", "inbox_tweet_auto_save", "xhs_auto_save", "douyin_auto_save", "reddit_auto_save",
                                     "youtube_auto_save", "bili_auto_save", "ins_auto_save", "web_dot", "web_dot_restore", "photo_filing", "automatic"]

    /// PUT 的正文：只认 SettingsAPI.Change 里有的项，多写了别的、类型不对都拒收（免得写错了名字以为改成了）
    private static func change(_ body: Data) throws(Rejection) -> SettingsAPI.Change {
        guard let value = try? JSONValue.parse(body), case .object(let fields) = value else { throw .badRequest("要改的设置不是合法的 JSON") }
        if let unknown = fields.keys.sorted().first(where: { !known.contains($0) }) { throw .badRequest("不认识的设置：\(unknown)") }
        var change = SettingsAPI.Change()
        if let quality = fields["image_quality"] {
            guard let number = quality.int, let exact = Int(exactly: number) else {
                throw .badRequest("图片质量应为 \(Library.qualityRange.lowerBound)～\(Library.qualityRange.upperBound) 的整数")
            }
            change.imageQuality = exact
        }
        if let paper = fields["paper"] {
            guard let name = paper.string else { throw .badRequest("纸的名字要写成文字") }
            change.paper = name
        }
        if let alphas = fields["paper_alpha"] {
            guard case .object(let tuned) = alphas else { throw .badRequest("纸的不透明度要写成「纸的名字: 0～100 的整数」") }
            var parsed: [String: Int] = [:]
            for (paper, value) in tuned {
                guard let number = value.int, let exact = Int(exactly: number) else { throw .badRequest("纸的不透明度要 0～100 的整数") }
                parsed[paper] = exact
            }
            change.paperAlpha = parsed
        }
        if let media = fields["media_download"] {
            // 媒体下载第 01 张：总开关和勾着的来源一起写；图片、视频分开勾（待定第 59 张）
            guard case .object(let parts) = media, case .bool(let enabled) = parts["enabled"], case .array = parts["images"], case .array = parts["videos"],
                  Set(parts.keys) == ["enabled", "images", "videos"] else {
                throw .badRequest("下载媒体要写成 {\"enabled\": true 或 false, \"images\": [来源编号], \"videos\": [来源编号]}")
            }
            guard let images = MediaIDs.read(parts["images"]), let videos = MediaIDs.read(parts["videos"]) else {
                throw .badRequest("下载媒体的来源要写来源编号（文字）")
            }
            change.mediaDownload = .init(enabled: enabled, images: images, videos: videos)
        }
        if let advanced = fields["advanced"] {
            // 待定第 37 张：设置里露不露「高级」那一页
            guard case .bool(let shown) = advanced else { throw .badRequest("advanced 要写 true 或 false") }
            change.advanced = shown
        }
        if let shortcuts = fields["shortcuts"] {
            // 待定第 40 张：改过的快捷键，整个换掉
            guard case .object(let keys) = shortcuts else { throw .badRequest("快捷键要写成「操作: 键」") }
            var parsed: [String: String] = [:]
            for (action, value) in keys {
                guard let combo = value.string else { throw .badRequest("快捷键要写成「操作: 键」") }
                parsed[action] = combo
            }
            change.shortcuts = parsed
        }
        if let ask = fields["export_ask"] {
            // 下载与导出「导出放哪」：每次询问
            guard case .bool(let asking) = ask else { throw .badRequest("export_ask 要写 true 或 false") }
            change.exportAsk = asking
        }
        if let folder = fields["export_folder"] {
            guard let path = folder.string else { throw .badRequest("导出到的文件夹要写完整路径（/ 开头），「下载」写空字") }
            change.exportFolder = path
        }
        if let look = fields["wechat_look"] {
            // 公众号列表怎么排（2026-12-05）：写对没有（rows、cards）在 Library.change 里看
            guard let name = look.string else { throw .badRequest("公众号列表只能是 rows（列表）或 cards（大图）") }
            change.wechatLook = name
        }
        if let auto = fields["wechat_auto_save"] {
            // 公众号这条线第 05 张：设置「收集」页的公众号自动保存
            guard case .bool(let on) = auto else { throw .badRequest("wechat_auto_save 要写 true 或 false") }
            change.wechatAutoSave = on
        }
        if let auto = fields["inbox_tweet_auto_save"] {
            // 公众号这条线第 17 张：设置「收集」页的收件箱里的推文
            guard case .bool(let on) = auto else { throw .badRequest("inbox_tweet_auto_save 要写 true 或 false") }
            change.inboxTweetAutoSave = on
        }
        if let auto = fields["xhs_auto_save"] {
            // 小红书这条线第 04 张：设置「收集」页的小红书自动保存
            guard case .bool(let on) = auto else { throw .badRequest("xhs_auto_save 要写 true 或 false") }
            change.xhsAutoSave = on
        }
        if let auto = fields["douyin_auto_save"] {
            // 抖音这条线第 04 张：设置「收集」页的抖音自动保存
            guard case .bool(let on) = auto else { throw .badRequest("douyin_auto_save 要写 true 或 false") }
            change.douyinAutoSave = on
        }
        if let auto = fields["reddit_auto_save"] {
            // Reddit这条线第 05 张：设置「收集」页的 Reddit 自动保存
            guard case .bool(let on) = auto else { throw .badRequest("reddit_auto_save 要写 true 或 false") }
            change.redditAutoSave = on
        }
        if let auto = fields["youtube_auto_save"] {
            // YouTube这条线第 06 张：设置「收集」页的 YouTube 自动保存
            guard case .bool(let on) = auto else { throw .badRequest("youtube_auto_save 要写 true 或 false") }
            change.youtubeAutoSave = on
        }
        if let auto = fields["bili_auto_save"] {
            // 哔哩哔哩这条线第 10 张：设置「收集」页的哔哩哔哩自动保存
            guard case .bool(let on) = auto else { throw .badRequest("bili_auto_save 要写 true 或 false") }
            change.biliAutoSave = on
        }
        if let auto = fields["ins_auto_save"] {
            // Instagram这条线第 06 张：设置「收集」页的 Instagram 自动保存
            guard case .bool(let on) = auto else { throw .badRequest("ins_auto_save 要写 true 或 false") }
            change.insAutoSave = on
        }
        if let dot = fields["web_dot"] {
            // 网页这条线第 04 张：设置「收集」页的小圆钮
            guard case .bool(let on) = dot else { throw .badRequest("web_dot 要写 true 或 false") }
            change.webDot = on
        }
        if let restore = fields["web_dot_restore"] {
            guard let site = restore.string else { throw .badRequest("要恢复的网站要写域名（文字）") }
            change.webDotRestore = site
        }
        if let filing = fields["photo_filing"] {
            guard case .bool(let on) = filing else { throw .badRequest("photo_filing 要写 true 或 false") }
            change.photoFiling = on
        }
        if let automatic = fields["automatic"] {
            // 待定第 302 张：自动做的几样的开关；认不认得名字在 Library.change 里看
            guard case .object(let some) = automatic else { throw .badRequest("automatic 要写成「名字: true 或 false」") }
            var switches: [String: Bool] = [:]
            for (name, value) in some {
                guard case .bool(let on) = value else { throw .badRequest("automatic 要写成「名字: true 或 false」") }
                switches[name] = on
            }
            change.automatic = switches
        }
        return change
    }
}
