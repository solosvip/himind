import Foundation

// 和 Telegram 的机器人接口说话（第 1 段第 26 张工单）：https://api.telegram.org/bot<口令>/<方法>，正文 JSON，回 {"ok": true, "result": …}。
// 口令在地址里：出错时只把「连不上」「口令不对」「Telegram 说的原话」交出去，绝不把地址、原始错误写进日志和回话（里面带着口令）。
// 等新消息用长轮询（getUpdates 带 timeout，Telegram 有新消息马上回，没有就等到点回一个空的），这一回的超时要比它长。
struct TelegramClient: Sendable {
    enum Failure: Error, Equatable {
        /// 口令不对（Telegram 回 401；口令写法都不对时回 404）
        case unauthorized
        /// 连不上（国内没开代理、断网）
        case unreachable
        /// Telegram 回了别的错，原话
        case refused(String)
    }

    /// 正式的是 https://api.telegram.org；检查换成本机的假 Telegram
    let base: URL
    private let session: URLSession

    init(base: URL, network: URLSessionConfiguration) {
        self.base = base
        let configuration = network.copy() as! URLSessionConfiguration
        // 长轮询一回最多等 pollSeconds 秒才有回话：两次收到字节之间的超时要比它长
        configuration.timeoutIntervalForRequest = TimeInterval(TelegramBot.pollSeconds + 20)
        configuration.timeoutIntervalForResource = TimeInterval(TelegramBot.pollSeconds + 40)
        session = URLSession(configuration: configuration)
    }

    func call(_ token: String, _ method: String, _ body: JSONValue = .object([:])) async throws(Failure) -> JSONValue {
        var request = URLRequest(url: base.appending(path: "bot\(token)").appending(path: method))
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try? body.encoded()
        let data: Data
        do {
            (data, _) = try await session.data(for: request)
        } catch {
            throw .unreachable
        }
        guard let reply = try? JSONValue.parse(data) else { throw .refused("Telegram 返回的内容不是 JSON") }
        if reply["ok"] == .bool(true) { return reply["result"] }
        if let code = reply["error_code"].int, code == 401 || code == 404 { throw .unauthorized }
        throw .refused(reply["description"].string ?? "Telegram 未说明原因")
    }
}
