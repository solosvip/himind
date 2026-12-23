import Foundation

// 以前存的小红书（小红书这条线第 03 张，2026-12-17 用户选「没下的图，内容.md 里改写成小红书转好 JPG 的地址」）：
// 开后台时把每条小红书的 内容.md 照新写法重写一回（relinkContents：下到本机的照旧写本地路径，没下的写转好 JPG 的地址，XhsImageLink）。
// 过完记一笔，以后不再过；哪条没写成 relinkContents 自己记日志，下次重新抓取、文件的下载状态变了重写 内容.md 时照样改过来
extension Library {
    static let xhsContentsLinksKey = "xhs_contents_jpeg_links"

    func relinkXhsContentsOnce() {
        guard sources.contains(.xhs) else { return }
        do {
            guard try database.setting(Self.xhsContentsLinksKey) == nil else { return }
            for item in try database.moves.items(source: Source.xhs.id) { relinkContents(item: item.id) }
            try database.setSetting(Self.xhsContentsLinksKey, "1")
        } catch {
            AgentLog.write("以前存的小红书，内容.md 里没下的图没改写完，下次开后台再试：\(error)")
        }
    }
}
