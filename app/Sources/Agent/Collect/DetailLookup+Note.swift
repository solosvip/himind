import Foundation
import Shared

// 图文详情的一张图（NoteAPI.Image）：小红书、公众号小绿书都照原图地址在资料库记的文件里找。
// 下好的给本机那一份，没下的、在下的、没下成的给原网站的地址（刚存下马上看不裂图）；
// 带上它在 图片/ 里叫什么、下没下：详情里只在备份里的那几张照文件名认（「从备份恢复」，待定第 163 张），打不开时写什么照下没下。
// 实况图（小红书这条线第 07 张）带上会动的那一段，一样照地址找。
// online：没下好时从哪看。记的地址不能直接看的来源才给（Instagram 的 InsMedia）；不给就看 url。
extension DetailLookup {
    func noteImage(url: String, online: String? = nil, width: Int, height: Int, live: String? = nil) -> NoteAPI.Image {
        let found = file(url)
        let src = found?.value.state == .done ? found?.value.src : online
        let motion = live.map { url in
            file(url).map { NoteAPI.Live(src: $0.value.src ?? url, file: $0.key, state: $0.value.state) } ?? NoteAPI.Live(src: url)
        }
        return NoteAPI.Image(src: src ?? found?.value.src ?? url, width: width, height: height, file: found?.key,
                             state: found?.value.state ?? .remote, live: motion)
    }

    /// 同一个地址记了两个名字（很少）取名字排前面的那个，每回一样
    private func file(_ url: String) -> Dictionary<String, File>.Element? {
        files.filter { $0.value.url == url }.min { $0.key < $1.key }
    }
}
