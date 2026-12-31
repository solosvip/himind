import Foundation
import Shared

// 设置「收集」用的接口（Shared 的 PhoneAPI：iPhone 收件箱，第 1 段第 25 张工单；还没存的公众号文章，公众号这条线第 09 张；
// TelegramAPI：Telegram 机器人，第 26 张）：
// 网页经外框转过来，外框是本机程序、不带 Origin。带 Origin 的一律不收：插件、网页都开关不了收件箱、碰不到机器人的口令。
// 正文多写了别的、类型不对都拒收，原话写清楚哪里不对。口令只进不出：回话里只有机器人的名字、认的账号。
struct PhoneRoutes: Sendable {
    let inbox: PhoneInbox
    let bot: TelegramBot
    let waiting: WaitingLinks
    let links: LinkSaver

    func handle(_ request: Request) async -> Response {
        guard request.origin == nil else { return .rejected("这个接口只给 himind 窗口用", status: 403) }
        do {
            switch (request.method, request.path) {
            case ("GET", PhoneAPI.inbox): return .encoded(await inbox.status())
            case ("PUT", PhoneAPI.inbox):
                guard case .bool(let on)? = try Self.only("on", request.body) else { throw Rejection.badRequest("on 要写 true 或 false") }
                return .encoded(try await inbox.turn(on))
            case ("GET", PhoneAPI.waiting): return .encoded(try await waiting.list())
            case ("POST", PhoneAPI.removeWaiting), ("POST", PhoneAPI.restoreWaiting):
                guard case .string(let url)? = try Self.only("url", request.body), !url.isEmpty else { throw Rejection.badRequest("url 要写成一段字") }
                return .encoded(try await waiting.setRemoved(url, request.path == PhoneAPI.removeWaiting))
            case ("POST", PhoneAPI.retryWaiting):
                guard case .string(let url)? = try Self.only("url", request.body), !url.isEmpty else { throw Rejection.badRequest("url 要写成一段字") }
                return .encoded(try await waiting.retry(url))
            case ("POST", PhoneAPI.addWaiting):
                guard case .string(let url)? = try Self.only("url", request.body), let link = GitHubLink(url) else {
                    throw Rejection.badRequest("不是 GitHub 项目的网址")
                }
                _ = try await waiting.record(github: [link], via: .window)
                return .encoded(try await waiting.list())
            case ("POST", PhoneAPI.save):
                guard case .string(let url)? = try Self.only("url", request.body), !url.isEmpty else { throw Rejection.badRequest("url 要写成一段字") }
                let outcome = try await links.save(url, via: .helper), said = try outcome.said()
                if case .failed = outcome { throw Rejection(status: 502, message: said) }
                return .encoded(PhoneAPI.Saved(said: said))
            case ("GET", TelegramAPI.bot): return .encoded(await bot.status())
            case ("POST", TelegramAPI.token):
                guard case .string(let token)? = try Self.only("token", request.body) else { throw Rejection.badRequest("token 要写成一段字") }
                return try await connect(token)
            case ("POST", TelegramAPI.rebind):
                _ = try Self.only(nil, request.body)
                return .encoded(try await bot.rebind())
            case ("POST", TelegramAPI.remove):
                _ = try Self.only(nil, request.body)
                return .encoded(try await bot.disconnect())
            case (_, let path) where PhoneAPI.paths.contains(path) || TelegramAPI.paths.contains(path):
                return .rejected("\(path) 不收 \(request.method)", status: 405)
            default: return .rejected("没有这个接口：\(request.path)", status: 404)
            }
        } catch let rejection as Rejection {
            return .rejected(rejection.message, status: rejection.status)
        } catch {
            AgentLog.write("\(request.method) \(request.path) 出错：\(error)")
            return .rejected("设置手机收集时出错，详细信息已记录在后台日志中", status: 500)
        }
    }

    private func connect(_ token: String) async throws(Rejection) -> Response {
        guard token.count <= TelegramAPI.maxToken else { throw .badRequest("口令过长，BotFather 提供的口令通常为几十个字符") }
        do {
            return .encoded(try await bot.connect(token))
        } catch {
            switch error {
            case .badFormat: throw .badRequest("口令格式不正确，请完整粘贴 BotFather 提供的口令（数字、冒号和一长串字母）")
            case .unauthorized: throw .badRequest("口令无效，请在 BotFather 中发送 /mybots，选择你的机器人，点「API Token」重新复制")
            case .unreachable: throw Rejection(status: 502, message: "无法连接 Telegram，请检查网络（中国大陆需使用代理），然后重新点「连接」")
            case .refused(let said): throw Rejection(status: 502, message: "Telegram 返回错误：\(said)")
            case .notSaved(let said): throw Rejection(status: 500, message: "无法将口令存入钥匙串：\(said)")
            }
        }
    }

    /// 正文是 JSON，最多只有 name 这一项（name 写 nil 是 {}，也可以不写正文）；回这一项的值
    private static func only(_ name: String?, _ body: Data) throws(Rejection) -> JSONValue? {
        guard let name else { _ = try RequestBody.fieldsOrEmpty(body, known: []); return nil }
        return try RequestBody.fields(body, known: [name])[name]
    }
}
