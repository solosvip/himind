import AppKit
import Shared

// 在访达里显示一条收藏（公众号这条线第 21 张：详情下面「文件路径」那一行的「在访达中显示」，本机文件的「O」也走这里）：
// 网页只给编号，路径外框自己问后台（和「复制路径」同一个接口 ContentPaths），文件在才开访达、选中这一条的 内容.md。
// 网页给不了任意路径叫外框开，挪走了、只存了链接（没有 内容.md）、后台没开都回原因，网页照原因弹提示条。
extension Bridge {
    func showItem(id: Int, _ item: Int64) async -> [String: Any] {
        guard let reply = try? await client.send("GET", "\(ContentPaths.path)?ids=\(item)") else {
            return BridgeMessage.response(id: id, status: 0, body: Self.error("无法连接后台"))
        }
        guard reply.status == 200, let found = try? WindowAPI.decoder.decode(ContentPaths.Paths.self, from: reply.body) else {
            return BridgeMessage.response(id: id, status: reply.status == 200 ? 500 : reply.status, body: Self.error("未能获取这一条的文件位置"))
        }
        guard let path = found.paths.first(where: { $0.id == item })?.path, FileManager.default.fileExists(atPath: path) else {
            return BridgeMessage.response(id: id, status: 404, body: Self.error("找不到这一条的文件，可能已被移动或删除"))
        }
        reveal(URL(filePath: path))
        return BridgeMessage.response(id: id, status: 200, body: Self.path(path))
    }

    /// 用默认程序打开一条电脑上的文件的原件（himind 放不了的视频格式）：和上面一样只认编号，路径问后台
    func openOriginal(id: Int, _ item: Int64) async -> [String: Any] {
        guard let reply = try? await client.send("GET", "\(LocalFilesAPI.original)?id=\(item)") else {
            return BridgeMessage.response(id: id, status: 0, body: Self.error("无法连接后台"))
        }
        guard reply.status == 200, let found = try? WindowAPI.decoder.decode(LocalFilesAPI.Original.self, from: reply.body) else {
            let said = (try? JSONSerialization.jsonObject(with: reply.body) as? [String: Any])?["error"] as? String
            return BridgeMessage.response(id: id, status: reply.status == 200 ? 500 : reply.status, body: Self.error(said ?? "未能获取原文件的位置"))
        }
        open(URL(filePath: found.path))
        return BridgeMessage.response(id: id, status: 200, body: Self.path(found.path))
    }
}
