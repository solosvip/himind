import Foundation

/// 以前存的 GitHub 项目，说明书里的图只记了地址（GitHub这条线第 18 张）：后台开起来时排进慢慢下，只排这一回。
/// 先把 SVG 那几张的名字改对（以前一律叫 1.webp），再排：名字不对的存不了。用户不要 GitHub 的图片的，不排。
enum ReadmeImages {
    static func run(_ library: Library, _ slow: SlowDownloads) async {
        do {
            guard try await library.wantsReadmeImages() else { return }
            for item in try await library.projectsWithMisnamedVectors() {
                guard !Task.isCancelled else { return }
                do { try await library.renameVectors(item: item) } catch { AgentLog.write("第 \(item) 个项目的图没改名：\(error)") }
            }
            try await library.queueReadmeImages()
            await slow.kick()
        } catch {
            AgentLog.write("说明书里的图没排上，下次开后台再试：\(error)")
        }
    }
}
