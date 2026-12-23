import Foundation

/// 后台开起来时补拍网页的封面（网页这条线第 10 张），新收的在前，一条一条来、歇一下再下一条，不和下载、转文字抢：
/// - 上回没拍成的，再拍；
/// - 以前收的、网页没给封面的，照原版补一张（只这一回，有没补成的下次再试）。
enum ShotBackfill {
    static func run(_ library: Library, _ downloads: Downloads, pause: Duration = .seconds(2)) async {
        do {
            for item in try await library.missedCovers() { await downloads.fetcher.covers.add(item) }
            var all = true
            for item in try await library.webItemsWantingShot() {
                guard !Task.isCancelled else { return }
                do {
                    guard try await library.addShotCover(item: item) else { continue }
                    await downloads.kick()
                    await downloads.idle()
                    try await Task.sleep(for: pause)
                } catch is CancellationError {
                    return
                } catch {
                    all = false
                    AgentLog.write("第 \(item) 条网页的封面没补上，下次开后台再试：\(error)")
                }
            }
            if all { try await library.webShotCoversDone() }
        } catch {
            AgentLog.write("网页的封面没补完，下次开后台再试：\(error)")
        }
    }
}
