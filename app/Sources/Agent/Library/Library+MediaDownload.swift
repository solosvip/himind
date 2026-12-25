import Foundation
import Shared

// 收藏里的内容媒体下不下到资料库（媒体下载第 01 张，规格 .scratch/媒体下载/spec.md）：设置「下载媒体」是总开关，加每个来源的图片、视频各勾没勾（待定第 59 张）。
// 不下载的来源，图片、动图、视频封面只记原地址（DownloadRecords 的 remote），内容.md 里写原地址，窗口看的时候从原网站拿；
// 原网站已经拿不到的（gone）内容.md 也写原地址。头像这类固定资源不归它管，一律下载（导入时先不下，见 collect 的 imported）。
// 设置记在核心库 settings 表的一行（JSON）；还没有这一行时定一次：资料库里下过东西的（升级上来的）照旧开着、只勾 X，新的资料库默认关。
// 原地址几天就失效的来源（Source.expires，Instagram）例外：默认就勾着，下不下只看它自己那两格、不看总开关（Instagram这条线第 04 张，2026-12-23 用户定）。
// 图默认就存到本机的来源（Source.keeps，GitHub）也一样（GitHub这条线第 18 张）。
extension Library {
    private static let mediaDownloadKey = "media_download"

    /// 勾选名单，按这个顺序列：有适配器的来源自己报能下什么（Source），以后加一个来源自动出现（规格故事 59）。
    /// 照正式的来源名单 Source.all 列，不照资料库手里那份（检查给资料库另加的假来源不进设置）。
    /// 收得下、但图和视频都还不下的来源不列（名单里冒一行「暂时下不了」反而让人纳闷；Reddit 在第 03 张接上图以前就是这样）；
    /// 视频在线放的（YouTube）列着、写清楚（YouTube这条线第 05 张）
    static let mediaSources: [SettingsAPI.MediaSource] =
        Source.all.filter { $0.images || $0.videos || $0.playsOnline }
            .map { SettingsAPI.MediaSource(id: $0.id, images: $0.images, videos: $0.videos, online: $0.playsOnline) }

    /// 默认就勾着、不看总开关的来源
    private static let standing = Set(Source.all.filter { $0.expires || $0.keeps }.map(\.id))

    func mediaDownload() throws -> SettingsAPI.MediaDownload {
        if let text = try database.setting(Self.mediaDownloadKey),
           let saved = try? JSONDecoder().decode(SavedMediaDownload.self, from: Data(text.utf8)) {
            return Self.tidy(saved.setting)
        }
        let first = try database.downloads.hasDownloaded()
            ? Self.tidy(SettingsAPI.MediaDownload(enabled: true, sources: [Source.x.id] + Self.standing))
            : Self.tidy(SettingsAPI.MediaDownload(enabled: false, sources: Self.mediaSources.map(\.id)))
        try saveMediaDownload(first)
        return first
    }

    /// 核心库里存的那一行。图片、视频分开勾（待定第 59 张）以前只有 sources：那时勾着的，两样都算勾着；
    /// 现在也照旧写 sources（哪样勾着都算），回退到以前的版本还读得懂
    private struct SavedMediaDownload: Codable {
        var enabled: Bool
        var sources: [String]
        var images: [String]?
        var videos: [String]?
        /// 默认就勾着的来源里，这一行已经连它一起定过的：里面没有的是更新以前存的，读的时候补勾上；去掉过勾的在里面，不再替用户勾回来
        var settled: [String]?

        init(_ setting: SettingsAPI.MediaDownload) {
            enabled = setting.enabled
            sources = Library.mediaSources.map(\.id).filter { setting.images.contains($0) || setting.videos.contains($0) }
            images = setting.images
            videos = setting.videos
            settled = Library.standing.sorted()
        }

        var setting: SettingsAPI.MediaDownload {
            let unsettled = Library.standing.subtracting(settled ?? [])
            return .init(enabled: enabled, images: (images ?? sources) + unsettled, videos: (videos ?? sources) + unsettled)
        }
    }

    /// 只留下这个来源能下的那几样，照名单的顺序
    private static func tidy(_ setting: SettingsAPI.MediaDownload) -> SettingsAPI.MediaDownload {
        .init(enabled: setting.enabled, images: mediaSources.filter { $0.images && setting.images.contains($0.id) }.map(\.id),
              videos: mediaSources.filter { $0.videos && setting.videos.contains($0.id) }.map(\.id))
    }

    /// 勾的来源里头一个认不出、或下不了那一样的；都下得了是 nil（设置、补下载的接口先照它拦）
    static func notDownloadable(_ choice: SettingsAPI.MediaChoice) -> String? {
        choice.images.first { id in !mediaSources.contains { $0.id == id && $0.images } }
            ?? choice.videos.first { id in !mediaSources.contains { $0.id == id && $0.videos } }
    }

    /// 现在在下的：总开关开着，勾着的都下；关着，只下不看总开关的来源里勾着的
    static func downloading(_ setting: SettingsAPI.MediaDownload) -> SettingsAPI.MediaChoice {
        guard !setting.enabled else { return setting.ticked }
        return .init(images: setting.images.filter(standing.contains), videos: setting.videos.filter(standing.contains))
    }

    /// 这个来源的内容媒体现在下哪几种：在下的里有它的图片就下图片（含动图、视频封面），有它的视频就下视频
    func downloadsMedia(_ source: Source) throws -> Set<Contents.File.Kind> {
        let now = Self.downloading(try mediaDownload())
        return Set(Contents.File.Kind.allCases.filter { ($0 == .video ? now.videos : now.images).contains(source.id) })
    }

    /// 换掉「下载媒体」（不认识、下不了的来源由 change 先拦下，这里只留下能下的，照名单的顺序记）。
    /// 不再下的那几样（哪个来源的图片、视频），还在排队、没下成的改成只记地址，那几条的 内容.md 改写原地址。已经下好的一概不动；以前没下的补不补是媒体下载第 02 张
    func setMediaDownload(_ next: SettingsAPI.MediaDownload) throws {
        let before = try mediaDownload()
        let tidy = Self.tidy(next)
        try saveMediaDownload(tidy)
        let items = try database.downloads.stopQueued(Self.downloading(before).subtracting(Self.downloading(tidy)), at: now())
        for item in items { relinkContents(item: item) }
        if !items.isEmpty { changes.record(items) }
    }

    private func saveMediaDownload(_ setting: SettingsAPI.MediaDownload) throws {
        try database.setSetting(Self.mediaDownloadKey, String(decoding: try JSONEncoder().encode(SavedMediaDownload(setting)), as: UTF8.self))
    }

    /// 小绿书从公众号里分出来（公众号这条线第 19 张，Library+WechatNotes 只叫一回）：公众号勾着的，小绿书跟着勾上；还没定过的不动
    static func inheritWechatNoteMedia(_ database: CoreDatabase) throws {
        guard let text = try database.setting(mediaDownloadKey),
              let saved = try? JSONDecoder().decode(SavedMediaDownload.self, from: Data(text.utf8)) else { return }
        var setting = saved.setting
        let (wechat, note) = (Source.wechat.id, Source.wechatNote.id)
        if setting.images.contains(wechat), !setting.images.contains(note) { setting.images.append(note) }
        if setting.videos.contains(wechat), !setting.videos.contains(note) { setting.videos.append(note) }
        try database.setSetting(mediaDownloadKey, String(decoding: try JSONEncoder().encode(SavedMediaDownload(tidy(setting))), as: UTF8.self))
    }

    /// 写 内容.md 之前：照 rule 记完以后，这次列的文件里哪些不在本地（只记地址、拿不到了），文件名 → 原地址。item 是 nil：新的一条。
    /// untilStored（Source.remoteUntilStored，公众号）：还没存好的都写原地址，刚存下马上看，原版里的图照原地址显示
    func remoteAfterRecording(item: Int64?, files: [Contents.File], rule: DownloadRecords.Rule, untilStored: Bool) throws -> [String: String] {
        let states = try database.downloads.planned(item: item, files: files, rule: rule)
        var names: [String: String] = [:]
        for file in files where states[file.name]?.linkedLocally(untilStored: untilStored) == false { names[file.name] = file.url }
        return names
    }

    /// 一张图下好了、没下成：图在本机存好之前写原地址的来源（公众号），这一条的图都不在下了，内容.md 和原版改回本地路径
    /// （存好的写本地、没下成的照旧写原地址）。一张一改的话，几十张图的文章要整篇重算几十回；没存好的那几张以后补下好了再来一回
    func relinkWhenStored(item: Int64) {
        guard let found = try? database.detailItem(item), source(found.source)?.remoteUntilStored == true,
              (try? database.downloads.downloading(item: item)) == false else { return }
        relinkContents(item: item)
    }

    /// 文件的状态变了（原网站拿不到了、不下载了、补下载下好了、删掉了已下载的）：照原始数据重写这条的 内容.md（有原版的连 原版.html），
    /// 不在本地的照核心库写原地址、在本地的写 图片/ 里的路径（两个方向都对：补下好的从原地址改回本地路径，第 02 张）。
    /// 没改成只记日志：图片的状态已经记对了，下次重新抓取、删评论、翻译重写 内容.md 时照样会改过来
    func relinkContents(item: Int64) {
        do {
            guard let found = try database.detailItem(item), !found.needsCompletion,
                  let source = self.source(found.source) else { return }
            let folder = root.appending(path: found.folder, directoryHint: .isDirectory)
            guard let raw = try existingRawData(in: folder) else { return }
            let contents = try source.adapter.contents(raw, saved: found.savedAt, timeZone: timeZone, annotations: Annotations.read(in: folder))
            let remote = source.contentsLinks(try database.downloads.remoteFiles(item: item, untilStored: source.remoteUntilStored))
            _ = try writeLinked(contents, remote: remote, in: folder)
        } catch {
            AgentLog.write("收藏 \(item) 的 内容.md 没改成：\(error)")
        }
    }

    /// 内容.md 里指向 图片/<文件名>、视频/<文件名> 的，换成原地址（各来源的适配器都照「](图片/<文件名>)」「](视频/<文件名>)」写；
    /// 文件名的编号两个文件夹一起排，不会对错）。地址里的空格、括号转写一下，免得把 md 的链接截断
    static func linking(_ text: String, remote: [String: String]) -> String {
        var text = text
        for (name, url) in remote.sorted(by: { $0.key < $1.key }) {
            let safe = HTMLToMarkdown.linkTarget(url)
            for folder in Contents.File.Kind.folders {
                text = text.replacingOccurrences(of: "](\(folder)/\(name))", with: "](\(safe))")
            }
        }
        return text
    }
}
