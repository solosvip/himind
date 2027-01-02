import Foundation
import Shared

/// 存的时候网页上已经显示出来的评论（哔哩哔哩这条线第 09 张），视频、动态、专栏一样：raw.comments 是 { total, upper, list }。
/// total 是一共多少条（回复也算在内），upper 是 UP 主的编号；list 照哔哩哔哩的字段：rpid、ctime（秒）、like、rcount（一共几条回复）、
/// member { mid, uname, avatar }、content { message, pictures [{ img_src, img_width, img_height }] }、
/// reply_control { location（「IP属地：北京」）, is_up_top（置顶） }、replies（已经显示出来的回复，写法一样）。
/// 2026-12-24 在登录着的三种真页面上核对过；点开回复以后那一份是照公开的写法读的。
/// 一条都没显示出来的插件不交这一格，再存一次留着上一回的（keeping）。
struct BiliComments: Sendable {
    struct Comment: Sendable {
        let mid: String
        let name: String
        let avatar: String?
        /// 表情写成 [doge] 这样，照原样
        let text: String
        let time: Date?
        /// 只写地方（「北京」）；没有是空的
        let place: String
        /// 没人点赞的是 nil，哔哩哔哩的页面上也不写 0
        let likes: Int?
        let images: [BiliOpus.Image]
        let pinned: Bool
        let byOwner: Bool
        let replies: [Comment]
        /// 还有几条回复没显示出来，没存
        let more: Int
    }

    static let key = "comments"
    static let none = BiliComments(list: [], total: 0)

    let list: [Comment]
    /// 存的那一刻一共多少条，回复也算
    let total: Int

    private init(list: [Comment], total: Int) { (self.list, self.total) = (list, total) }

    init(_ raw: JSONValue) {
        let upper = BiliFields.number(raw["upper"])
        list = (raw["list"].array ?? []).compactMap { Self.comment($0, upper: upper) }
        total = max(BiliFields.count(raw["total"]) ?? 0, Self.everyone(list).count)
    }

    /// 连回复一起，照页面上的先后
    var everyone: [Comment] { Self.everyone(list) }
    private static func everyone(_ list: [Comment]) -> [Comment] { list.flatMap { [$0] + everyone($0.replies) } }

    /// 这条评论是 UP 主自己写的
    static func isOwner(_ comment: JSONValue, _ upper: String?) -> Bool { upper != nil && BiliFields.number(comment["member"]["mid"]) == upper }

    private static func comment(_ raw: JSONValue, upper: String?) -> Comment? {
        let text = raw["content"]["message"].string?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let images = (raw["content"]["pictures"].array ?? []).compactMap { picture -> BiliOpus.Image? in
            guard let url = BiliFields.image(picture["img_src"]) else { return nil }
            return .init(url: url, width: BiliFields.count(picture["img_width"]) ?? 0, height: BiliFields.count(picture["img_height"]) ?? 0)
        }
        guard !text.isEmpty || !images.isEmpty else { return nil }
        let mid = BiliFields.number(raw["member"]["mid"]) ?? "", name = BiliFields.line(raw["member"]["uname"])
        let place = BiliFields.line(raw["reply_control"]["location"])
        let replies = (raw["replies"].array ?? []).compactMap { comment($0, upper: upper) }
        return Comment(mid: mid, name: name.isEmpty ? "哔哩哔哩用户" : name, avatar: BiliFields.image(raw["member"]["avatar"]), text: text,
                       time: BiliFields.time(raw["ctime"]), place: place.split(separator: "：").last.map(String.init) ?? "",
                       likes: BiliFields.count(raw["like"]).flatMap { $0 > 0 ? $0 : nil }, images: images,
                       pinned: raw["reply_control"]["is_up_top"] == .bool(true), byOwner: isOwner(raw, upper),
                       replies: replies, more: max(0, (BiliFields.count(raw["rcount"]) ?? 0) - replies.count))
    }

    /// 这一回一条评论都没带来的（多半没翻到评论区），把以前存着的那份接过来；带来了的整份换成这一回的
    static func keeping(_ file: JSONValue, after existing: [JSONValue]) -> JSONValue {
        guard BiliComments(file["raw"][key]).list.isEmpty, case .object(var fields) = file, case .object(var raw) = file["raw"],
              let before = existing.map({ $0["raw"][key] }).last(where: { !BiliComments($0).list.isEmpty }) else { return file }
        raw[key] = before
        fields["raw"] = .object(raw)
        return .object(fields)
    }

    // MARK: - 内容.md

    /// 「## 评论」那一节和评论里的图。图接着前面的往下编号，照「下载媒体」下，登记成评论里的
    func markdown(from first: Int, timeZone: TimeZone) -> (lines: [String], files: [Contents.File]) {
        guard !list.isEmpty else { return ([], []) }
        var lines = ["", "## 评论", "", "共 \(total) 条，已保存 \(everyone.count) 条。", ""], files: [Contents.File] = []
        func write(_ comment: Comment, _ indent: String) {
            let name = comment.name + (comment.byOwner ? "（UP 主）" : "")
            let facts = [comment.pinned ? "置顶" : "", Self.when(comment, timeZone: timeZone), comment.likes.map { "\($0) 赞" } ?? ""]
            lines.append(([indent + "- **\(HTMLToMarkdown.escaped(name))**"] + facts.filter { !$0.isEmpty }).joined(separator: " · "))
            lines += comment.text.components(separatedBy: .newlines).filter { !$0.trimmingCharacters(in: .whitespaces).isEmpty }
                .map { indent + "  " + HTMLToMarkdown.plainLine($0) }
            for image in comment.images {
                let name = "\(first + files.count).webp"
                files.append(Contents.File(name: name, url: image.url, kind: .image, comment: true))
                lines.append(indent + "  ![评论里的图](图片/\(name))")
            }
            for reply in comment.replies { write(reply, indent + "  ") }
            if comment.more > 0 { lines.append(indent + "  - （还有 \(comment.more) 条回复，存的时候页面上没展开）") }
        }
        for comment in list { write(comment, "") }
        return (lines, files)
    }

    /// 名字后面那段：「2026-12-15 湖南」，和抖音一样；读不出的不写
    static func when(_ comment: Comment, timeZone: TimeZone) -> String {
        [comment.time.map { LocalTime.day($0, timeZone) } ?? "", comment.place].filter { !$0.isEmpty }.joined(separator: " ")
    }

    // MARK: - 详情

    func shown(_ lookup: DetailLookup) -> [NoteAPI.Comment] {
        func show(_ comment: Comment) -> NoteAPI.Comment {
            NoteAPI.Comment(name: comment.name, avatar: comment.avatar, text: comment.text, time: Self.when(comment, timeZone: lookup.timeZone),
                            likes: comment.likes, byAuthor: comment.byOwner, pinned: comment.pinned,
                            images: comment.images.map { lookup.noteImage(url: $0.url, width: max($0.width, 1), height: max($0.height, 1)) },
                            replies: comment.replies.map(show), more: comment.more)
        }
        return list.map(show)
    }
}
