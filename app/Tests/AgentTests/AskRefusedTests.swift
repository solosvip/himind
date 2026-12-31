import Foundation
import Shared
import Testing
@testable import Agent

/// 接口没收，认是哪一种（待定第 300 张，AIClient+Refused、RetryAfter）：各家写法不一样，认错了要么整队停住，要么一遍遍白问。
/// 原话照各家官方的错误说明写，没有真密钥。
@Suite struct AskRefusedTests {
    static func refused(_ status: Int, _ body: String, _ headers: [String: String] = [:]) -> AIClient.Failure {
        AIClient.refused(HTTPURLResponse(url: URL(string: "http://localhost")!, statusCode: status, httpVersion: nil, headerFields: headers), Data(body.utf8))
    }

    @Test("内容不让过的，只算这一件不行，别的照问", arguments: [
        (403, #"{"error":{"message":"内容审计未通过：触发风险规则","type":"permission_error"}}"#),
        (400, #"{"error":{"message":"Your request was rejected as a result of our safety system."}}"#),
        (400, #"{"error":{"message":"The response was filtered by Azure OpenAI's content management policy.","code":"content_filter"}}"#),
        (400, #"{"code":"data_inspection_failed","message":"data_inspection_failed: Input data may contain inappropriate content."}"#),
        (500, #"{"error":{"message":"sensitive words detected"}}"#),
    ]) func review(_ status: Int, _ body: String) {
        let failure = Self.refused(status, body)
        #expect(failure.reach == .thisOne && failure.temporary == nil && failure.plain == "所选模型的服务不处理这段内容", "防：一条不让过，整队停住 \(failure)")
    }

    @Test("说的是账号、密钥的，不算内容的事", arguments: [
        (403, #"{"error":{"message":"该账号因违规已被封禁"}}"#), (401, #"{"error":{"message":"无效的令牌，敏感操作已记录"}}"#),
        (403, #"{"error":{"message":"Your account has been suspended for violating our content policy"}}"#),
    ]) func account(_ status: Int, _ body: String) {
        let failure = Self.refused(status, body)
        #expect(failure.reach == .everything && failure.temporary == nil, "\(failure)")
    }

    @Test("账户被停用：说去那家网站上看，不说密钥不对；密钥真不对的照旧", arguments: [
        (401, #"{"error":{"message":"User account is not active"}}"#, true), (403, #"{"error":{"message":"用户已被封禁"}}"#, true),
        (403, #"{"error":{"message":"Your account has been deactivated","code":"account_deactivated"}}"#, true),
        (401, #"{"error":{"message":"Incorrect API key provided"}}"#, false), (401, #"{"error":{"message":"该令牌已被禁用"}}"#, false),
    ]) func closed(_ status: Int, _ body: String, _ closed: Bool) {
        let failure = Self.refused(status, body)
        #expect((failure.plain == "所选模型的账户已停用，请到这家接口的网站上查看") == closed, "防：他去查密钥，密钥没错 \(failure)")
    }

    @Test("钱、额度用完了：不管回的是哪个状态码，都说余额不足，不再一遍遍问", arguments: [
        (429, #"{"error":{"message":"You exceeded your current quota, please check your plan and billing details.","code":"insufficient_quota"}}"#),
        (403, #"{"error":{"message":"用户额度不足, 剩余额度: ＄0.01","type":"new_api_error","code":"insufficient_user_quota"}}"#),
        (400, #"{"type":"error","error":{"type":"invalid_request_error","message":"Your credit balance is too low to access the Anthropic API."}}"#),
        (402, #"{"error":{"message":"Insufficient credits"}}"#),
        (400, #"{"code":"Arrearage","message":"Access denied, please make sure your account is in good standing.","error":{"code":"Arrearage"}}"#),
    ]) func broke(_ status: Int, _ body: String) {
        let failure = Self.refused(status, body)
        #expect(failure.brief == "所选模型的账户余额不足" && failure.temporary == nil && failure.reach == .everything, "\(failure)")
    }

    @Test("过一会儿就好的：太频繁、太忙、出错，接口说了等几秒的带上；说了别再问的不当场再问") func passing() {
        let google = Self.refused(429, #"""
        {"error":{"code":429,"message":"You exceeded your current quota, check your plan and billing. Please retry in 11.4s.","status":"RESOURCE_EXHAUSTED"}}
        """#)
        #expect(google.temporary == .busy && google.wait == 11.4, "谷歌问快了也这么写，不是没钱 \(google)")
        let overloaded = Self.refused(529, #"{"type":"error","error":{"type":"overloaded_error","message":"Overloaded"}}"#)
        #expect(overloaded.temporary == .server && !overloaded.later)
        #expect(Self.refused(503, "{}", ["Retry-After": "12"]).wait == 12)
        #expect(Self.refused(408, "{}").temporary == .server)
        #expect(Self.refused(500, "{}", ["x-should-retry": "false"]).later)
        let held = Self.refused(402, #"{"error":{"message":"Too many requests in flight for your balance"}}"#, ["Retry-After": "5"])
        #expect(held.temporary == .busy && held.wait == 5, "手上几笔还没算完，等一等就好 \(held)")
        let crowded = Self.refused(429, #"{"error":{"message":"Concurrency limit exceeded for user, please retry later"}}"#)
        #expect(crowded.temporary == .busy && crowded.wait == nil)
    }

    @Test("一天的次数用完了：等到它恢复的那一刻，不照它同时给的几秒") func perDay() throws {
        let body = #"""
        {"error":{"code":429,"message":"Quota exceeded","details":[{"@type":"type.googleapis.com/google.rpc.QuotaFailure","violations":
        [{"quotaId":"GenerateRequestsPerDayPerProjectPerModel-FreeTier"}]},{"@type":"type.googleapis.com/google.rpc.RetryInfo","retryDelay":"2s"}]}}
        """#
        // 太平洋时间 2026-12-30 20:00：到半夜还有四个钟头
        let now = try Date("2026-12-31T04:00:00Z", strategy: .iso8601)
        #expect(RetryAfter.seconds(nil, try JSONValue.parse(Data(body.utf8)), body: Data(body.utf8), now: now) == 4 * 3600 + 60)
        let free = HTTPURLResponse(url: URL(string: "http://localhost")!, statusCode: 429, httpVersion: nil,
                                   headerFields: ["X-RateLimit-Reset": "\(Int(now.timeIntervalSince1970 + 7200) * 1000)"])
        #expect(RetryAfter.seconds(free, nil, body: Data(), now: now) == 7200)
    }

    @Test("回的是 200、出错写在里面的：带着状态码的照样认，没带的当服务出错；内容不让过的、没回字的也认得出") func inside() throws {
        func reply(_ body: String) throws -> AIClient.Failure? { AIClient.reply(try JSONValue.parse(Data(body.utf8)), long: false).failure }
        #expect(try reply(#"{"error":{"code":429,"message":"Rate limited"}}"#)?.temporary == .busy)
        #expect(try reply(#"{"error":{"code":402,"message":"Insufficient credits"}}"#)?.brief == "所选模型的账户余额不足")
        #expect(try reply(#"{"error":{"message":"upstream closed"}}"#)?.temporary == .server)
        #expect(try reply(#"{"error":{"message":"内容安全检查未通过，请修改敏感内容"}}"#)?.reach == .thisOne)
        #expect(try reply(#"{"choices":[{"finish_reason":"content_filter","message":{"content":""}}]}"#)?.reach == .thisOne)
        #expect(try reply(#"{"choices":[{"message":{"content":"好"}}],"error":null}"#) == nil)
    }

    @Test("403 说不清是密钥、余额还是权限：照实说可能是哪几样，不一口咬定密钥坏了") func unclear() {
        let failure = Self.refused(403, #"{"error":{"message":"Forbidden"}}"#)
        #expect(failure.plain == "所选模型的接口拒绝了请求，可能是密钥、余额或权限的问题，请到设置的「模型」里测试")
        #expect(failure.message.hasSuffix("接口返回：Forbidden"))
    }
}
