import CoreGraphics
import Foundation
import Shared

// 网页和外框之间的消息（docs/adr/0007、0009）。网页那边照同一份写（web/src/bridge），两边的样例在检查里对着。
//   网页 → 外框：window.webkit.messageHandlers.himind.postMessage({type, …})
//     ready                          网页准备好收消息了（外框这才把后台在不在、窗口在不在前台告诉它）
//     request  {id, method, path, body?}  向后台要东西；只转 WindowAPI.forwarded 里的路
//     controls {rects: [{x, y, w, h}]}    窗口最上面那一条里哪些地方是按钮（其余拿来拖窗口）
//     traffic  {x, y}                     红绿灯第一颗的圆心摆在哪（网页坐标，从左上角算）
//     menu     {sidebar, full, canFull, back, forward, keys}  菜单栏那几项怎么写、点不点得了、各是什么键（MenuState）
//     reveal   {id, what, path?, item?}  在访达里显示：what 是 library（设置的资料库页）、plugin（浏览器插件的固定文件夹，外框先放好再选中它，
//                                    回 {path}；插件跟着himind走第 01 张）或 saved（看大图里刚存的图，带 path；
//                                    只认这次开着时外框自己存的文件）或 exported（导出好的，带 path；只认这次开着时 place 给过网页的导出文件夹里面的，
//                                    媒体下载第 04 张）或 item（一条收藏，带 item 编号：外框问后台它的 内容.md 在哪、选中它，回 {path}；
//                                    详情下面「文件路径」那一行、本机文件的「O」，公众号这条线第 21 张）或 prompt（一条提示词，item 是它的编号：
//                                    选中它的 提示词.md，提示词第 06 张）；外框回一条 response
//     save     {id, src, format, name, folder?}  导出一张图（第 20 张工单）：src 只认资料库里的原图（himind://files/item/…）
//                                    或详情里记着的原网站地址（交给后台核对、下），format 是 webp、png 或 mp4（动图），name 是不带扩展名的文件名；
//                                    folder 是 place 给过的导出文件夹（不写是「下载」），回 response {path}；不照办的（不是原图、没写对）回 400 和原因
//     open     {url}                  用浏览器打开网上的地址（推文里的链接、原帖）；只认 http、https，不回话
//     chrome   {id, url}              不管默认浏览器是哪个，用 Chrome 打开网上的地址（手机发来、还没存的公众号文章：插件装在 Chrome 里，
//                                    公众号这条线第 09 张，ChromeOpener）；只认 http、https，外加一字不差的 chrome://extensions（装插件的引导，
//                                    插件跟着himind走第 01 张）；外框回 response，打开了是 {}，没装 Chrome、
//                                    打不开的回 409 和原因
//     copy     {text}                 把这段字放进剪贴板（复制路径给 AI，第 17 张工单）；最多 maxCopy 个字，不回话
//     pick     {id, what}             选一个文件夹或文件（Pick）：what 是 folder（设置「备份」加外接硬盘或文件夹，第 27 张工单）
//                                    、tweet-database（设置「资料库」导入旧推文，第 35 张工单）
//                                    或 higithub-export（设置「高级」从 HiGitHub 导入，GitHub这条线第 06 张）；
//                                    外框弹系统的面板，回 response {path}，用户点了取消是 {path: null}
//     place    {id, for, ask, folder} 导出放哪（下载与导出「导出放哪」，Place）：for 是 items（整条收藏）、files（一张图、一个视频）、
//                                    setting（设置里点「其他文件夹」）；ask 是每次询问，folder 是设置里记着的文件夹（空字是「下载」）。
//                                    不问的照 folder，找不到了退回「下载」；问的、setting 弹面板，从 folder 打开（找不到从「下载」）。
//                                    回 response {path, downloads, fell_back}（downloads 是不是「下载」那个文件夹；fell_back 是设置里的找不到、退回了「下载」），
//                                    用户点了取消是 {path: null}
//     library  {id, action, path?}    第一次打开时资料库放哪（第 1 段第 36 张，LibrarySetup）：action 是 pick（弹面板换一个文件夹，
//                                    回 response {path, shown, cloud}，点了取消回 null）或 use（就放 path：只认外框这回给网页看过的，
//                                    回 response {path}）；不是第一次打开、已经定好了的回 409
//     cancelAdding {}                 「取消添加」：正在拷进来的停下（LocalImport，电脑上的文件第 01 张）
//   外框 → 网页：window.__himind.receive({type, …})
//     response {id, status, body}    body 是后台回的 JSON；后台没开时 status 是 0
//     agent    {online}              后台在不在
//     changed  {ids}                 后台有新东西；ids 是 null 时全部重取
//     active   {active}              窗口在不在前台
//     command  {name}                菜单栏里点了哪一项（Command）
//     show     {source, item}         到 source 那一页、打开 item 这一条（插件提示里的「在 himind 里看」，ShowLink，公众号这条线第 05 张）；
//                                    网页还没准备好时外框先记着，网页说 ready 以后再说
//     setup    {library: {path, shown, cloud}}  资料库还没定放哪（第一次打开，第 1 段第 36 张）：网页出第一屏问，先给「文稿」里那个；
//                                    cloud 是网盘的名字（在网盘同步的文件夹里，劝阻），不在是 null。不是第一次打开不发；
//                                    网页说 ready 时排在 active 前面（网页听到 setup 或 active 才决定出哪一屏）
//     adding   {done, total, progress, name}  正在收拖进来的文件：收完了几个、一共几个、手上这个拷到几成（0…1）、它叫什么
//     added    {added, existed, failed, unsupported, hints, cancelled, accepts}  这一批收完了：added、existed（之前添加过的）是
//                                    [{id, source, name}]，failed 是 [{name, reason}]，unsupported 是收不了的文件名，
//                                    hints 是收不了、要单独说的几句话（老的 .doc），accepts 是现在收哪几种
enum BridgeMessage {
    enum Incoming: Equatable {
        case ready
        case request(id: Int, method: String, path: String, body: String?)
        case controls([CGRect])
        case traffic(CGPoint)
        case menu(MenuState)
        case reveal(id: Int, what: Reveal)
        /// folder：place 给过的导出文件夹，nil 是「下载」
        case save(id: Int, image: ListImage, format: ImageSaver.Format, name: String, folder: String?)
        /// 存只记了原地址的图或动图（媒体下载关着的来源，待定第 42 张）：src 是详情里那张的原网站地址，交给后台核对、下
        case saveOriginal(id: Int, src: String, format: ImageSaver.Format, name: String, folder: String?)
        /// 电脑上拖进来的图片存「原文件」（电脑上的文件第 05 张）：原件在哪问后台
        case saveDragged(id: Int, item: Int64, name: String, folder: String?)
        /// 带着编号、但外框不照办的（存图片给的不是资料库里的原图……）：回一条 response 说为什么，网页不会一直等着
        case refused(id: Int, reason: String)
        case open(URL)
        case chrome(id: Int, url: URL)
        case copy(String)
        case pick(id: Int, what: Pick)
        case place(id: Int, how: Place)
        case library(id: Int, action: LibraryAction)
        case cancelAdding
    }

    /// 导出放哪（下载与导出「导出放哪」）：为什么导、设置里选的每次询问没有、记着哪个文件夹（空字是「下载」）
    struct Place: Equatable {
        enum Purpose: String, Equatable {
            /// 整条收藏（每条导成一个文件夹）、一张图或一个视频、设置里点「其他文件夹」换一个文件夹
            case items, files, setting
        }

        var purpose: Purpose
        var ask: Bool
        var folder: String
    }

    /// 第一次打开时资料库放哪（LibrarySetup）：换一个位置（弹面板）、就放这里
    enum LibraryAction: Equatable {
        case pick
        case use(String)
    }

    /// 一次最多放进剪贴板多少个字：3000 条的标题加路径也就几十万字，再多是网页写错了
    static let maxCopy = 2_000_000

    /// 网页能叫外框在访达里显示的东西：资料库（在哪问后台），或外框自己存的图（Bridge 只认这次存过的路径），
    /// 或导出好的（Bridge 只认这次用户选过的导出文件夹里面的），网页给不了任意路径
    enum Reveal: Equatable {
        case library
        case plugin
        case saved(String)
        case exported(String)
        /// 一条收藏的 内容.md（只带编号，路径外框自己问后台）
        case item(Int64)
        /// 一条提示词的 提示词.md（同样只带编号）
        case prompt(Int64)
        /// 用默认程序打开一条电脑上的文件的原件（同样只带编号）
        case original(Int64)
    }

    /// 网页能叫外框弹面板选的：放备份的文件夹、要导入的旧推文数据库文件、HiGitHub 的导出文件（FilePicker）；导出到哪走 place
    enum Pick: String, Equatable {
        case folder
        case tweetDatabase = "tweet-database"
        case higithubExport = "higithub-export"
        case coverImage = "cover-image"

        /// 选的是文件夹（回的路径不带最后的「/」）
        var isFolder: Bool { self == .folder }
    }

    /// 存图片的名字最长几个字（网页那边照这个截）
    static let maxName = 200

    /// 菜单栏「显示」那几项要的样子（网页说的；没说之前侧栏露着、别的都点不了）
    struct MenuState: Equatable {
        /// 侧栏露着：写「隐藏侧栏」；收着写「显示侧栏」
        var sidebar = true
        /// 铺满着：写「恢复分栏」；没铺满写「铺满窗口阅读」
        var full = false
        /// 现在能不能铺满、恢复（开着详情、不是一次只显示一栏）
        var canFull = false
        var back = false
        var forward = false
        /// 那几项各是什么键（待定第 40 张：设置里能改）：操作 → 键（MenuKey），没有快捷键的是空字；网页没说之前照 WindowCommands.defaults
        var keys: [String: String] = [:]
    }

    /// 菜单栏里点了哪一项（网页那边的 Command）
    enum Command: String {
        case toggleSidebar, toggleFull, back, forward
        /// 打开设置（himind 菜单里的「设置」⌘,）
        case openSettings
        /// 露出并打开设置的「高级」那一页（按住 ⌥ 时「设置」换成的「高级设置」⌥⌘,，待定第 37 张）
        case openAdvanced
        /// 编辑菜单里的「撤销」⌘Z（第 15 张工单）
        case undo
        /// 编辑菜单里的「全选」⌘A（第 16 张工单：不在输入框里时选上列表里的全部）
        case selectAll
        /// 编辑菜单里的「在此页中搜索」⌘F、「搜索全部内容」⇧⌘F（第 18 张工单：打开搜索面板）
        case find, findAll
        /// 编辑菜单里的「查找或执行操作」⌘K（第 19 张工单：打开 ⌘K 的框）
        case commandPalette
        /// 编辑菜单里的「向助手提问」⌘J（助手第 05 张：光标到底下的框里，已经在里面就收起）
        case ask
    }

    /// 读不懂的返回 nil（网页那边写错了，不理它）
    static func parse(_ message: Any) -> Incoming? {
        guard let message = message as? [String: Any], let type = message["type"] as? String else { return nil }
        switch type {
        case "ready": return .ready
        case "request":
            guard let id = message["id"] as? Int, let method = message["method"] as? String, let path = message["path"] as? String else { return nil }
            return .request(id: id, method: method, path: path, body: message["body"] as? String)
        case "controls":
            guard let rects = message["rects"] as? [[String: Any]] else { return nil }
            return .controls(rects.compactMap(rect))
        case "traffic":
            guard let x = number(message["x"]), let y = number(message["y"]) else { return nil }
            return .traffic(CGPoint(x: x, y: y))
        case "menu":
            guard let sidebar = message["sidebar"] as? Bool, let full = message["full"] as? Bool, let canFull = message["canFull"] as? Bool,
                  let back = message["back"] as? Bool, let forward = message["forward"] as? Bool else { return nil }
            return .menu(MenuState(sidebar: sidebar, full: full, canFull: canFull, back: back, forward: forward, keys: message["keys"] as? [String: String] ?? [:]))
        case "reveal":
            guard let id = message["id"] as? Int, let what = message["what"] as? String else { return nil }
            switch what {
            case "library": return .reveal(id: id, what: .library)
            case "plugin": return .reveal(id: id, what: .plugin)
            case "item":
                guard let item = message["item"] as? Int, item > 0 else { return nil }
                return .reveal(id: id, what: .item(Int64(item)))
            case "prompt":
                guard let item = message["item"] as? Int, item > 0 else { return nil }
                return .reveal(id: id, what: .prompt(Int64(item)))
            case "original":
                guard let item = message["item"] as? Int, item > 0 else { return nil }
                return .reveal(id: id, what: .original(Int64(item)))
            case "saved", "exported":
                guard let path = message["path"] as? String, path.hasPrefix("/") else { return nil }
                return .reveal(id: id, what: what == "saved" ? .saved(path) : .exported(path))
            default: return nil
            }
        case "save":
            guard let id = message["id"] as? Int else { return nil }
            // 存资料库里的原图和动图（不是缩略图、头像）；图片存成 WebP、PNG，动图只存 MP4（待定第 42 张，ImageSaver.Format.fits）。
            // 只记了原地址的（媒体下载关着的来源）：外框自己不去网上下，交给后台，后台只下它记着的地址（OriginalAPI）——
            // 网页给不了任意地址让外框、后台去下；存成什么照下回来的是图还是动图核对（ImageSaver.save）。
            // 详情没读出来时网页拿列表的缩略图先画着，那时点存图片走这里，回一句原因
            let format = (message["format"] as? String).flatMap(ImageSaver.Format.init(rawValue:))
            let name = (message["name"] as? String).flatMap { !$0.isEmpty && $0.count <= maxName ? $0 : nil }
            // 导出到哪：place 给过的文件夹（Bridge 再核对是不是给过的），不写是「下载」
            let folder = message["folder"] as? String
            if message["folder"] != nil, folder?.hasPrefix("/") != true { return .refused(id: id, reason: "导出到的文件夹没写对") }
            guard let text = message["src"] as? String, let src = URL(string: text) else {
                return .refused(id: id, reason: "原图尚未载入，暂时无法保存")
            }
            if src.scheme == "https" || src.scheme == "http", src.host() != nil {
                guard let format, let name else { return .refused(id: id, reason: "存成什么格式、叫什么没写对") }
                return .saveOriginal(id: id, src: text, format: format, name: name, folder: folder)
            }
            if let image = ListImage(url: src), case .local(let item) = image.target, let name {
                if message["format"] as? String == "original" { return .saveDragged(id: id, item: item, name: name, folder: folder) }
                if format == .png { return .save(id: id, image: image, format: .png, name: name, folder: folder) }
            }
            guard let image = ListImage(url: src), case .original(_, let file) = image.target, file.hasSuffix(".webp") || file.hasSuffix(".mp4") else {
                return .refused(id: id, reason: "原图尚未载入，暂时无法保存")
            }
            guard let format, format.fits(file), let name else { return .refused(id: id, reason: "存成什么格式、叫什么没写对") }
            return .save(id: id, image: image, format: format, name: name, folder: folder)
        case "open":
            // 只开网上的：网页给不了 file:、自己的 himind:、别的应用的地址；
            // 系统设置只开「隐私与安全性 › 提醒事项」那一页（设置「收集」拒绝过读提醒事项时的按钮）
            // 和「登录项与扩展」那一页（后台要用户允许时列表上的按钮，待定 07），一字不差才认
            guard let text = message["url"] as? String, let url = URL(string: text) else { return nil }
            if text == PhoneAPI.privacySettings || text == BackgroundService.loginItemsSettings { return .open(url) }
            return webLink(text).map(Incoming.open)
        case "chrome":
            guard let id = message["id"] as? Int else { return nil }
            // 装插件的引导：让 Chrome 打开扩展程序页，一字不差才认（别的 chrome:// 页一律不开）
            if message["url"] as? String == ChromeOpener.extensionsPage, let page = URL(string: ChromeOpener.extensionsPage) {
                return .chrome(id: id, url: page)
            }
            guard let url = webLink(message["url"]) else { return .refused(id: id, reason: "只能用 Chrome 打开网上的链接") }
            return .chrome(id: id, url: url)
        case "cancelAdding": return .cancelAdding
        case "copy":
            guard let text = message["text"] as? String, !text.isEmpty, text.count <= maxCopy else { return nil }
            return .copy(text)
        case "pick":
            guard let id = message["id"] as? Int, let what = (message["what"] as? String).flatMap(Pick.init(rawValue:)) else { return nil }
            return .pick(id: id, what: what)
        case "place":
            guard let id = message["id"] as? Int, let purpose = (message["for"] as? String).flatMap(Place.Purpose.init(rawValue:)),
                  let ask = message["ask"] as? Bool, let folder = message["folder"] as? String, folder.isEmpty || folder.hasPrefix("/") else { return nil }
            return .place(id: id, how: Place(purpose: purpose, ask: ask, folder: folder))
        case "library":
            guard let id = message["id"] as? Int else { return nil }
            switch message["action"] as? String {
            case "pick": return .library(id: id, action: .pick)
            case "use":
                guard let path = message["path"] as? String, path.hasPrefix("/") else { return nil }
                return .library(id: id, action: .use(path))
            default: return nil
            }
        default: return nil
        }
    }

    static func response(id: Int, status: Int, body: Data) -> [String: Any] {
        ["type": "response", "id": id, "status": status, "body": (try? JSONSerialization.jsonObject(with: body, options: .fragmentsAllowed)) ?? NSNull()]
    }

    /// approval：后台没开是因为要用户在系统设置的「登录项」里允许（待定 07），只在是时写
    /// approval：没连上是因为要用户在系统设置里允许；restarting：后台卡住了、正在叫它重来（待定 33）。两样只在没连上时说
    static func agent(online: Bool, approval: Bool = false, restarting: Bool = false) -> [String: Any] {
        var message: [String: Any] = ["type": "agent", "online": online]
        if !online, approval { message["approval"] = true }
        if !online, restarting, !approval { message["restarting"] = true }
        return message
    }

    static func changed(_ ids: [Int64]?) -> [String: Any] { ["type": "changed", "ids": ids.map { $0 as Any } ?? NSNull()] }

    static var categories: [String: Any] { ["type": "categories"] }
    static func knowledge(_ pages: [String]) -> [String: Any] { ["type": "kb", "ids": pages] }
    static func prompts(_ ids: [Int64]) -> [String: Any] { ["type": "prompts", "ids": ids] }
    static var assistant: [String: Any] { ["type": "assistant"] }

    static func adding(done: Int, total: Int, progress: Double, name: String) -> [String: Any] {
        ["type": "adding", "done": done, "total": total, "progress": progress, "name": name]
    }

    @MainActor
    static func added(_ summary: LocalImport.Summary) -> [String: Any] {
        ["type": "added", "added": summary.added.map(\.json), "existed": summary.existed.map(\.json),
         "failed": summary.failed.map { ["name": $0.name, "reason": $0.reason] }, "unsupported": summary.unsupported,
         "hints": summary.hints, "cancelled": summary.cancelled, "accepts": summary.accepts]
    }

    static func active(_ on: Bool) -> [String: Any] { ["type": "active", "active": on] }

    static func command(_ name: Command) -> [String: Any] { ["type": "command", "name": name.rawValue] }

    static func setup(_ offer: LibrarySetup.Offer) -> [String: Any] { ["type": "setup", "library": offer.json] }

    static func show(_ link: ShowLink) -> [String: Any] { ["type": "show", "source": link.source, "item": link.item] }

    private static func rect(_ value: [String: Any]) -> CGRect? {
        guard let x = number(value["x"]), let y = number(value["y"]), let w = number(value["w"]), let h = number(value["h"]) else { return nil }
        return CGRect(x: x, y: y, width: w, height: h)
    }

    /// 网上的地址（http、https，带网站）：网页给不了 file:、javascript:、自己的 himind:、别的应用的地址
    private static func webLink(_ value: Any?) -> URL? {
        guard let text = value as? String, let url = URL(string: text), ["http", "https"].contains(url.scheme?.lowercased()),
              url.host?.isEmpty == false else { return nil }
        return url
    }

    private static func number(_ value: Any?) -> CGFloat? {
        (value as? NSNumber).map { CGFloat($0.doubleValue) }
    }
}
