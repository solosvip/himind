import AppKit
import Shared

// 在访达里显示一条收藏（公众号这条线第 21 张：详情下面「文件路径」那一行的「在访达中显示」，本机文件的「O」也走这里）：
// 网页只给编号，路径外框自己问后台（和「复制路径」同一个接口 ContentPaths），文件在才开访达、选中这一条的 内容.md；
// 电脑上拖进来的文件选中原件本身（原件丢了的照旧选中 内容.md）。
// 网页给不了任意路径叫外框开，挪走了、只存了链接（没有 内容.md）、后台没开都回原因，网页照原因弹提示条。
extension Bridge {
    func showItem(id: Int, _ item: Int64) async -> [String: Any] {
        // 别的来源没有原件、原件不在了的，后台都回 404
        if case .at(let original) = await originalFile(id: id, item) {
            reveal(original)
            return BridgeMessage.response(id: id, status: 200, body: Self.path(original.path))
        }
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

    /// 在访达里显示一条提示词（提示词第 06 张）、一份报告（助手第 06 张）：文件在哪问后台，被删掉了的后台先重写一份
    func showPlace(id: Int, _ route: String, _ one: Int64, _ what: String) async -> [String: Any] {
        guard let reply = try? await client.send("GET", "\(route)?id=\(one)") else {
            return BridgeMessage.response(id: id, status: 0, body: Self.error("无法连接后台"))
        }
        guard reply.status == 200, let place = try? WindowAPI.decoder.decode(FilePlace.self, from: reply.body) else {
            return BridgeMessage.response(id: id, status: reply.status == 200 ? 500 : reply.status, body: Self.error("未能获取\(what)的文件位置"))
        }
        reveal(URL(filePath: place.path))
        return BridgeMessage.response(id: id, status: 200, body: Self.path(place.path))
    }

    /// 用默认程序打开一条电脑上的文件的原件（himind 放不了的视频格式）：和上面一样只认编号，路径问后台
    func openOriginal(id: Int, _ item: Int64) async -> [String: Any] {
        switch await originalFile(id: id, item) {
        case .failed(let reply): return reply
        case .at(let file):
            open(file)
            return BridgeMessage.response(id: id, status: 200, body: Self.path(file.path))
        }
    }

    /// 一条电脑上的文件的原件在哪：路径问后台；问不到的是该回给网页的那一包
    enum OriginalFile {
        case at(URL)
        case failed([String: Any])
    }

    func originalFile(id: Int, _ item: Int64) async -> OriginalFile {
        guard let reply = try? await client.send("GET", "\(LocalFilesAPI.original)?id=\(item)") else {
            return .failed(BridgeMessage.response(id: id, status: 0, body: Self.error("无法连接后台")))
        }
        guard reply.status == 200, let found = try? WindowAPI.decoder.decode(LocalFilesAPI.Original.self, from: reply.body) else {
            let said = (try? JSONSerialization.jsonObject(with: reply.body) as? [String: Any])?["error"] as? String
            return .failed(BridgeMessage.response(id: id, status: reply.status == 200 ? 500 : reply.status, body: Self.error(said ?? "未能获取原文件的位置")))
        }
        return .at(URL(filePath: found.path))
    }
}
