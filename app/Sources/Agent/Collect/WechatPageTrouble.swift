import Foundation

// 取公众号文章页，回来的不是文章（页面里没有视频清单 video_page_infos）时是哪一种（公众号这条线第 20 张）。
// 2026-12-16 装好后实测撞到：同一篇文章，后台第一次取回一页十几 KB 的（不是文章），紧接着再取就是完整的文章页；
// 微信对不带登录的请求偶尔先给一页别的（多半是「环境异常，完成验证后即可继续访问」）。所以先重取一回（WechatVideos），
// 还不是文章再照页面上的字说为什么：别一律说「文章可能已被删除」，用户以为文章没了。
enum WechatPageTrouble: Equatable, Sendable {
    /// 发布者删了这篇
    case deleted
    /// 微信因违规、被投诉不给看
    case banned
    /// 微信要先验证（环境异常）
    case verify
    /// 认不出来的
    case unknown

    /// 页面是不是文章页（有视频清单）
    static func isArticle(_ page: String) -> Bool { page.contains("video_page_infos:") }

    /// 不是文章页时是哪一种；照页面上给人看的那几句认
    init(page: String) {
        if page.contains("该内容已被发布者删除") {
            self = .deleted
        } else if page.contains("此内容因违规无法查看") || page.contains("此内容被投诉") {
            self = .banned
        } else if page.contains("环境异常") || page.contains("完成验证后即可继续访问") {
            self = .verify
        } else {
            self = .unknown
        }
    }

    /// 给用户看的原因，窗口原样放进提示条（「视频放不了：<原因>，已在浏览器中打开原文」）
    var reason: String {
        switch self {
        case .deleted: return "这篇文章已被发布者删除"
        case .banned: return "微信不给看这篇文章"
        case .verify: return "微信要求先验证"
        case .unknown: return "微信这会儿没给完整的文章页"
        }
    }

    /// 删了、不给看的回 410（不会好了），别的回 502（过一会儿可能就好）
    var status: Int {
        switch self {
        case .deleted, .banned: return 410
        case .verify, .unknown: return 502
        }
    }

    /// 后台日志里记哪一种
    var name: String {
        switch self {
        case .deleted: return "删了"
        case .banned: return "违规"
        case .verify: return "要验证"
        case .unknown: return "认不出"
        }
    }
}
