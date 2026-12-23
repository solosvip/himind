import Foundation

// 旧推文数据库里一行的 raw_json 怎么读成 X 适配器认得的一条推文（第 35 张工单）。旧库里有三种写法（2026-11-21 数过用户的旧库）：
// ① {web, api?, article_api?}：web 是 X 网页原始数据（twitter-web-exporter 抓的 GraphQL 推文，和插件交来的一样），原样用；
// ② 整行就是 twitterapi.io 的推文（早先只给编号、后台去 twitterapi.io 取的）；
// ③ {web: {article}, api}：长文，推文本身只有 twitterapi.io 那份（api），长文在 web.article 里。
// 一个对话怎么拼成一次收件在 OldTweetImporter；这里只管一行。
enum OldTweetFormat {
    /// 读不出编号、作者、时间的是 nil
    static func tweet(_ raw: JSONValue) -> JSONValue? {
        let web = raw["web"]
        if XTweet(web) != nil { return web }
        let api = raw["api"].isObject ? raw["api"] : raw
        guard case .object(var tweet)? = XRemoteTweet.twitterAPI(api) else { return nil }
        if web["article"]["article_results"]["result"].isObject { tweet["article"] = web["article"] }
        return .object(tweet)
    }

    /// 旧库的 fetched_at：Python 写的 UTC 时间，秒后面有六位小数（2025-11-03T12:34:56.123456Z）；只认到秒
    static func date(_ text: String) -> Date? {
        guard text.count >= 19 else { return nil }
        return try? Date.ISO8601FormatStyle().parse(String(text.prefix(19)) + "Z")
    }
}
