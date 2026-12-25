import Foundation

/// 哔哩哔哩一条视频里的一集（哔哩哔哩这条线第 06 张）。资料库、内容.md、下载记录都照 address 认它：这个地址不会变，
/// 播放地址两小时就失效、里面还有账号，不拿来认（BiliPlays 只在内存里留着）。
struct BiliPart: Sendable, Equatable, Hashable {
    let id: String
    /// 第几集，从 1 起
    let page: Int

    init(id: String, page: Int) {
        self.id = id
        self.page = max(page, 1)
    }

    /// 只认 address 写出来的那种样子；别的地址是 nil
    init?(_ address: String) {
        guard let found = address.wholeMatch(of: /https:\/\/www\.bilibili\.com\/video\/(BV[A-Za-z0-9]{10})\?p=([1-9][0-9]{0,4})/),
              let page = Int(found.2) else { return nil }
        self.init(id: String(found.1), page: page)
    }

    var address: String { "\(BiliVideo.watch(id))?p=\(page)" }
}
