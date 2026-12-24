import Foundation
import Shared

// 画图的模型（GitHub这条线第 09 张）：照填的真画一张试试，窗口里看得到画成什么样、花了多久。问法在 ImageClient。
extension AIModelBook {
    /// 试画的那张给窗口看时缩到多宽
    private static let shownWidth = 960

    /// 照填的画一张。没画成（填得不对、接口不收、回来的不是图）也回 Drawn，原因写在 message 里
    func draw(_ trial: AIModelAPI.Trial, prompt: String) async throws -> AIModelAPI.Drawn {
        let target: ImageClient.Target
        switch try filled(trial) {
        case .failure(let problem): return .init(ok: false, seconds: 0, message: problem.message)
        case .success(let read): target = .init(url: read.url, model: read.model, key: read.key)
        }
        let start = ContinuousClock.now
        let result = await ImageClient(client: client).draw(prompt, target)
        let seconds = AIClient.seconds(since: start)
        switch result {
        case .failure(let failure): return .init(ok: false, seconds: seconds, message: failure.message)
        case .success(let data):
            // 转图费一点时间，不占着这份名单
            guard let picture = await Task.detached(operation: { try? Self.shown(data) }).value else {
                return .init(ok: false, seconds: seconds, message: "接口返回的内容不是可用的图片")
            }
            return .init(ok: true, seconds: seconds, message: "", picture: picture)
        }
    }

    private static func shown(_ data: Data) throws -> AIModelAPI.Picture {
        let size = try ImageCoder.uprightSize(of: data)
        let small = try ImageCoder.fitted(data, width: shownWidth)
        return .init(src: "data:image/webp;base64," + small.base64EncodedString(), width: size.width, height: size.height)
    }
}
