import Foundation

// 电脑上的视频的画面段是第 01 张第二步才切的：只有第一步那一版时收进来、已经算过语义索引的几条，后台起来补排一回，画面才搜得到。
// 只做一回。自动转写不在这里补：网上的识别服务按次收费，升级不替人花钱。
extension Library {
    static let localScenesKey = "local_video_scenes"

    func queueLocalScenesOnce() {
        do {
            guard try database.setting(Self.localScenesKey) == nil else { return }
            queueSemantic(try database.moves.items(source: Source.video.id).map(\.id))
            try database.setSetting(Self.localScenesKey, "1")
        } catch {
            AgentLog.write("语义搜索：之前收进来的本机视频没补排上画面，下次开后台再试：\(error)")
        }
    }
}
