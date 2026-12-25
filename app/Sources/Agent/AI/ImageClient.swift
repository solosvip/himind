import Foundation
import Shared

// 向画图接口要一张图（GitHub这条线第 09 张）：OpenAI 兼容的 POST <接口地址>/images/generations。各家回法有三种：当场给图（base64 或一个网址）；
// 先给任务号，隔几秒去 <接口地址>/tasks/<任务号> 看一眼，画好了给网址（中转站多是这样）。
// 画一张要花钱，所以：下单只发一次，没成的不自己再下；拿到任务号就交出去记着，后台重开了接着等同一个任务。
// 例外是接口说不收这个尺寸——没画、没花钱，换一种写法再下。封面要 2:1，各家认的写法不一样，挨个试。
struct ImageClient: Sendable {
    let client: AIClient
    /// 隔多久去看一眼画好没有
    var pause = Duration.seconds(3)

    struct Target: Sendable {
        var url: String
        var model: String
        var key: String?
    }

    /// 下单以后：当场就给了图，或者给了任务号
    enum Ordered: Sendable, Equatable {
        case picture(Data)
        case task(String)
    }

    typealias Failure = AIClient.Failure

    /// 下过单的那一张没拿到
    struct Lost: Error {
        let failure: Failure
        /// 接口那边可能还在画、或者已经画好了，再问还可能拿到（等满了、网断了、密钥暂时不对、图下载不了）；接口说没画成、没有这个任务的是 false
        var alive = false
    }

    private static let ending = "/images/generations"
    /// 一张图最多多少字节
    private static let largest = 40 << 20
    /// 2:1 的几种写法：写比例的（中转站多认这个），写像素的（OpenAI 认；有的模型最小要三百多万像素，就再大一倍）；
    /// 画不出 2:1 的（Gemini 那一家）最后要 16:9，用作封面时上下裁去一点
    private static let sizes = ["2:1", "1536x768", "3072x1536", "16:9"]

    /// 画一张，等到画好。一张从下单起最多等 AIClient.Patience.drawing
    func draw(_ prompt: String, _ target: Target) async -> Result<Data, Failure> {
        let deadline = ContinuousClock.now + .seconds(AIModelAPI.drawingSeconds)
        switch await order(prompt, target) {
        case .failure(let failure): return .failure(failure)
        case .success(.picture(let data)): return .success(data)
        case .success(.task(let task)): return await collect(task, target, until: deadline).mapError(\.failure)
        }
    }

    /// 下单
    func order(_ prompt: String, _ target: Target) async -> Result<Ordered, Failure> {
        guard let endpoint = AIClient.endpoint(target.url, ending: Self.ending) else { return .failure(Failure(message: AIModelBook.badURL)) }
        // OpenAI 自己的只认像素，还能选画得多细；别家不一定认得这一项，不写
        let official = endpoint.host == "api.openai.com"
        var refused: Failure?
        for size in official ? ["1536x768"] : Self.sizes {
            var body: [String: JSONValue] = ["model": .string(target.model), "prompt": .string(prompt), "size": .string(size), "n": .int(1)]
            if official { body["quality"] = .string("medium") }
            switch await client.post(endpoint, headers: AIClient.bearer(target.key), body: .object(body), patience: .drawing) {
            case .failure(let failure):
                guard Self.aboutSize(failure) else { return .failure(told(failure, target)) }
                refused = failure
            case .success(let reply):
                guard let reply else { return .failure(Failure(message: "接口返回的内容无法读取，请确认这是图片生成接口的地址")) }
                if let found = Self.picture(in: reply) { return await take(found).map(Ordered.picture) }
                if let task = Self.task(in: reply) { return .success(.task(task)) }
                return .failure(Failure(message: "接口没有返回图片，请确认所选的是图片生成模型"))
            }
        }
        return .failure(masked(refused!, target))
    }

    /// 等一个下过单的任务画好。中间网断了、接口偶尔出错都接着等（它还在那边画着），密钥、地址不对这类才停
    func collect(_ task: String, _ target: Target, until deadline: ContinuousClock.Instant) async -> Result<Data, Lost> {
        guard let endpoint = AIClient.endpoint(target.url, ending: Self.ending), let name = task.addingPercentEncoding(withAllowedCharacters: .alphanumerics),
              let page = URL(string: String(endpoint.absoluteString.dropLast(Self.ending.count)) + "/tasks/" + name) else {
            return .failure(Lost(failure: Failure(message: AIModelBook.badURL), alive: true))
        }
        let began = ContinuousClock.now
        // 再晚也至少问一回
        var asked = false
        while !asked || ContinuousClock.now < deadline {
            asked = true
            do { try await Task.sleep(for: pause) } catch { return .failure(Lost(failure: Failure(message: "已停止等待"), alive: true)) }
            let reply: JSONValue
            switch await client.get(page, headers: AIClient.bearer(target.key)) {
            case .failure(let failure) where failure.temporary != nil: continue
            case .failure(let failure):
                let failure = masked(failure, target)
                return .failure(Lost(failure: Failure(message: "无法查询生成进度：\(failure.message)", brief: failure.brief),
                                     alive: failure.brief != AIClient.brief(status: 404)))
            case .success(let data):
                guard let read = try? JSONValue.parse(data) else { continue }
                reply = read
            }
            let one = Self.first(reply)
            switch (one["status"].string ?? reply["status"].string ?? "").lowercased() {
            case "completed", "succeeded", "success":
                guard let found = Self.picture(in: reply) else {
                    return .failure(Lost(failure: Failure(message: "接口显示已生成，但没有返回图片")))
                }
                return await take(found).mapError { Lost(failure: $0, alive: $0.brief == Self.stuck) }
            case "failed", "error", "cancelled", "canceled":
                let said = [one["error"]["message"], one["error"], one["fail_reason"], one["message"]].lazy.compactMap(\.string).first { !$0.isEmpty }
                let failure = Failure(message: said.map { "生成失败。接口返回：\($0.prefix(200))" } ?? "生成失败，接口没有说明原因")
                return .failure(Lost(failure: told(failure, target)))
            default: continue
            }
        }
        let minutes = max(1, Int((ContinuousClock.now - began) / .seconds(60)))
        return .failure(Lost(failure: Failure(message: "等待 \(minutes) 分钟后仍未收到图片"), alive: true))
    }

    // MARK: - 读回话

    /// 一张图在回话里的样子：字节，或者一个网址
    private enum Found {
        case bytes(Data)
        case address(URL)
    }

    /// data 有的写成一串、有的直接写一个
    private static func first(_ reply: JSONValue) -> JSONValue { reply["data"].array?.first ?? reply["data"] }

    private static func picture(in reply: JSONValue) -> Found? {
        let one = first(reply), result = one["result"]
        for place in [one, result["images"].array?.first ?? .null, result, reply["images"].array?.first ?? .null] {
            if let text = place["b64_json"].string, let data = bytes(text) { return .bytes(data) }
            guard let address = place["url"].string ?? place["url"].array?.first?.string else { continue }
            if address.hasPrefix("data:") { return bytes(address).map(Found.bytes) }
            if let url = URL(string: address), ["http", "https"].contains(url.scheme?.lowercased()) { return .address(url) }
        }
        return nil
    }

    /// base64 的一段；前面带着「data:image/png;base64,」的去掉
    private static func bytes(_ text: String) -> Data? {
        let body = text.hasPrefix("data:") ? text.split(separator: ",", maxSplits: 1).last.map(String.init) ?? "" : text
        return Data(base64Encoded: body, options: .ignoreUnknownCharacters).flatMap { $0.isEmpty ? nil : $0 }
    }

    private static func task(in reply: JSONValue) -> String? {
        let one = first(reply)
        return [one["task_id"], reply["task_id"], one["id"], reply["id"]].lazy.compactMap(\.string).first { !$0.isEmpty }
    }

    private static let stuck = "图片已生成，但无法下载"

    /// 图放在别处的取回来：不带密钥（那是放图的地方，不是接口）
    private func take(_ found: Found) async -> Result<Data, Failure> {
        let data: Data
        switch found {
        case .bytes(let bytes): data = bytes
        case .address(let url):
            switch await client.get(url) {
            case .success(let bytes): data = bytes
            case .failure(let failure): return .failure(Failure(message: "\(Self.stuck)：\(failure.message)", brief: Self.stuck))
            }
        }
        return data.count <= Self.largest ? .success(data) : .failure(Failure(message: "生成的图片超过 \(Self.largest >> 20) MB，无法使用"))
    }

    /// 接口不收的原因是尺寸
    private static func aboutSize(_ failure: Failure) -> Bool {
        guard failure.reach == .unsure, failure.temporary == nil else { return false }
        let said = failure.message.lowercased()
        return ["size", "ratio", "dimension", "resolution", "pixel", "尺寸", "比例", "分辨率", "像素"].contains(where: said.contains)
    }

    /// 内容审核没过的说法，各家不一样：OpenAI 是 safety system、content policy，中转站多是 content safety review，国内的写中文
    private static let reviewWords = ["safety system", "safety review", "content safety", "content policy", "content_policy", "moderation",
                                      "内容审核", "内容安全", "审核未通过", "未通过审核", "不合规", "违规", "敏感"]
    private static let review = "未通过图片生成服务的内容审核，可以重试，或更换图片生成模型"

    /// 接口的原话给人看以前：密钥遮掉；内容审核没过的换成一句说得清该怎么办的，原话记进日志
    private func told(_ failure: Failure, _ target: Target) -> Failure {
        let failure = masked(failure, target), said = failure.message.lowercased()
        guard failure.temporary == nil, Self.reviewWords.contains(where: said.contains) else { return failure }
        AgentLog.write("画图：内容审核没过：\(failure.message)")
        return Failure(message: Self.review, brief: Self.review, reach: failure.reach)
    }

    private func masked(_ failure: Failure, _ target: Target) -> Failure {
        guard let key = target.key, !key.isEmpty else { return failure }
        return Failure(message: failure.message.replacingOccurrences(of: key, with: "***"), brief: failure.brief, temporary: failure.temporary,
                       wait: failure.wait, reach: failure.reach)
    }
}
