import Foundation
import Shared

// 第一次打开 himind（第 1 段第 36 张，推特这条线第 22 张定的样子）：资料库还没定放哪时，网页出第一屏问
// （默认「文稿」里的 himind资料库，选到网盘同步的文件夹时劝阻）；用户点「开始使用」，外框记下位置（LibraryLocation），
// 这才登记后台开机启动、连上后台（chosen）。别的（插件、手机收集、备份、AI 模型……）都不在这里问，权限也等用到时再要。
// 什么时候问见 needed：这一版以前装的后台登记过，不问，后台开起来时自己补记一笔（AgentOptions.savesLocation）。
// 网页重新加载时接着给上回看到的那个位置（选到一半刷新了，不退回「文稿」）。
@MainActor
final class LibrarySetup {
    /// 给网页看的一个位置
    struct Offer: Equatable {
        /// 资料库文件夹的完整路径（不带最后的 /）
        let path: String
        /// 给人看的写法：「文稿 › himind资料库」
        let shown: String
        /// 在网盘同步的文件夹里：网盘叫什么（网页照它劝阻）；不在是 nil
        let cloud: String?

        /// 照三边消息样例（setup、libraryOffer）写给网页的样子
        var json: [String: Any] { ["path": path, "shown": shown, "cloud": cloud.map { $0 as Any } ?? NSNull()] }
    }

    /// 做不了：status 是回给网页的（定好以后再问是 409，给的位置不对、记不下是 400）
    struct Refused: Error {
        let status: Int
        let message: String
    }

    /// 要不要出第一屏：装好的 himind（managed）、没记过位置、后台也没登记过开机启动。
    /// 这一版以前装的后台都登记过；点过「退出后台」的也解除了登记，这样的再打开会问（默认还是「文稿」里那个，点「开始使用」接着用）
    static func needed(managed: Bool, home: URL) -> Bool {
        managed && LibraryLocation.saved(home: home) == nil && !BackgroundService.registered
    }

    private let home: URL
    private let synced: (URL) -> Bool
    private let pick: @MainActor () async -> URL?
    private let chosen: @MainActor () -> Void
    /// 这回给网页看过的位置：「开始使用」只认这些，网页给不了任意路径
    private var offered: Set<String> = []
    /// 最后给网页看的那个（网页重新加载时接着给它）
    private var latest: Offer?
    /// 定好了（记下了位置、叫后台开起来了）
    private(set) var done = false

    /// synced：文件夹是不是 iCloud 同步着的（检查里换掉）；pick：弹面板选一个文件夹，点了取消回 nil；chosen：定好以后登记后台、连上
    init(home: URL, synced: @escaping (URL) -> Bool = LibraryLocation.isUbiquitous, pick: @escaping @MainActor () async -> URL?,
         chosen: @escaping @MainActor () -> Void) {
        self.home = home
        self.synced = synced
        self.pick = pick
        self.chosen = chosen
    }

    /// 网页说 ready 时给的：头一回是「文稿」里的 himind资料库，换过位置就是最后换的那个
    func current() -> Offer {
        latest ?? offer(LibraryLocation.suggested(home: home))
    }

    /// 「更换位置」：弹面板，选的文件夹里放一个 himind资料库（选的就是现成的资料库就用它）；点了取消回 nil
    func choose() async throws(Refused) -> Offer? {
        try stillOpen()
        guard let folder = await pick() else { return nil }
        return offer(LibraryLocation.library(choosing: folder))
    }

    /// 「开始使用」：记下位置，叫后台开起来（资料库文件夹由后台建）
    func use(_ path: String) throws(Refused) {
        try stillOpen()
        guard offered.contains(path) else { throw Refused(status: 400, message: "所选位置与刚才显示的位置不一致，请重新选择") }
        do {
            try LibraryLocation.save(URL(filePath: path, directoryHint: .isDirectory), home: home)
        } catch {
            throw Refused(status: 400, message: "无法保存资料库的位置：\(error.localizedDescription)")
        }
        done = true
        chosen()
    }

    private func stillOpen() throws(Refused) {
        if done { throw Refused(status: 409, message: "资料库的位置已设置") }
    }

    private func offer(_ library: URL) -> Offer {
        let path = LibraryLocation.path(library)
        offered.insert(path)
        let offer = Offer(path: path, shown: LibraryLocation.shown(library, home: home), cloud: LibraryLocation.cloud(library, home: home, synced: synced))
        latest = offer
        return offer
    }
}
