import Foundation

// 后台盯着自己时问资料库的「还在吗」（StallWatch，待定 33），和只给检查用的「让资料库卡住」。
extension Library {
    /// 能跑到这里，就说明资料库这条线没被占死
    func ping() {}

    /// 只给检查：资料库这条线卡住 seconds 秒，什么都不接（后台写了 --stall-switch 才接得到，见 StatusRoutes）。
    /// 已经占住资料库、开始卡之前叫 begun：接口等它再回话，这之后来的读写一定排在卡住后面
    func freeze(seconds: Double, begun: @Sendable () -> Void) {
        begun()
        Thread.sleep(forTimeInterval: seconds)
    }
}

extension StallWatch.Probe {
    /// 资料库：所有读写都经过这一个 actor
    static func library(_ library: Library) -> StallWatch.Probe {
        StallWatch.Probe(name: "资料库") { answer in
            Task.detached {
                await library.ping()
                answer()
            }
        }
    }
}
