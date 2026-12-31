import Foundation

// 接口说「太频繁了，过几秒再试」（429）、「太忙」（503）时，读出它要我们等几秒（快速决策和技能第 18 张：找一遍碰到太频繁自己等着接着问）。
// 各家说法不一样，都认：
//   响应头 Retry-After（秒数，或者一个时间）、retry-after-ms（OpenAI）
//   谷歌正文 error.details 里 RetryInfo 的 retryDelay（"11s"、"11.400s"）
//   谷歌一天的次数用完了（QuotaFailure 的 quotaId 带 PerDay）：太平洋时间半夜才恢复（ai.google.dev 的 rate-limits），它同时给的那几秒不作数
//   OpenRouter 免费模型一天的次数用完了，写在 X-RateLimit-Reset（到什么时候，毫秒）
//   正文那句话里的「Please retry in 11.4s」「try again in 20ms」「retry after 3 seconds」
// 读不出来回 nil：等多久由用的地方定。
enum RetryAfter {
    /// body 是整段正文：给用户看的那句（AIClient.said）截到 200 字，谷歌那句「Please retry in」常在后面
    static func seconds(_ response: HTTPURLResponse?, _ reply: JSONValue?, body: Data, now: Date = Date()) -> Double? {
        if let ms = response?.value(forHTTPHeaderField: "retry-after-ms").flatMap({ Double($0) }), ms >= 0 { return ms / 1000 }
        if let header = response?.value(forHTTPHeaderField: "Retry-After")?.trimmingCharacters(in: .whitespaces) {
            if let seconds = Double(header), seconds >= 0 { return seconds }
            if let date = httpDate().date(from: header) { return max(0, date.timeIntervalSince(now)) }
        }
        if let reset = response?.value(forHTTPHeaderField: "X-RateLimit-Reset").flatMap({ Double($0) }), reset > 1_000_000_000 {
            let left = (reset > 100_000_000_000 ? reset / 1000 : reset) - now.timeIntervalSince1970
            if left > 0, left < 2 * 86400 { return left }
        }
        let details = reply?["error"]["details"].array ?? []
        let quotas = details.flatMap { $0["violations"].array ?? [] }.compactMap { $0["quotaId"].string }
        if quotas.contains(where: { $0.contains("PerDay") }) { return untilPacificMidnight(now) }
        for detail in details {
            if let delay = detail["retryDelay"].string, delay.hasSuffix("s"), let seconds = Double(delay.dropLast()) { return seconds }
        }
        return inWords(String(decoding: body.prefix(8000), as: UTF8.self))
    }

    /// 到太平洋时间半夜还有几秒
    static func untilPacificMidnight(_ now: Date) -> Double {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "America/Los_Angeles") ?? .gmt
        let next = calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: now)) ?? now.addingTimeInterval(86400)
        return next.timeIntervalSince(now) + 60
    }

    /// 那句话里写的：retry in 11.4s、try again in 20ms、retry after 3 seconds（大小写都认）
    static func inWords(_ text: String) -> Double? {
        let pattern = /(?:retry|try again)\s+(?:in|after)\s+([0-9]+(?:\.[0-9]+)?)\s*(ms|milliseconds?|s|secs?|seconds?)\b/.ignoresCase()
        guard let match = text.firstMatch(of: pattern), let number = Double(match.1) else { return nil }
        return match.2.lowercased().hasPrefix("m") ? number / 1000 : number
    }

    /// Retry-After 写时间的样子（Wed, 21 Oct 2026 07:28:00 GMT）；只在回了 429 时用一下，不留着
    private static func httpDate() -> DateFormatter {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(identifier: "GMT")
        formatter.dateFormat = "EEE, dd MMM yyyy HH:mm:ss zzz"
        return formatter
    }
}
