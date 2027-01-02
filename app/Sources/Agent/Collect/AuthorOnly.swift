import Foundation

// 给 AI 读进知识库的那一份：评论区里别人说的去掉，作者自己说的留着（2027-01-02 用户定）；作者回在别人下面的提上来。
// 只改读的这一份：收藏里存着的、窗口里看的、内容.md 都不动。核对原话照旧看整份，以前拆出来的有引评论的。
extension SourceAdapter {
    /// 能一条条删评论的来源，认法和「仅保留作者本人」一样
    func authorOnly(_ raw: JSONValue) -> JSONValue {
        guard let comments = comments(in: raw) else { return raw }
        return removing(Set(comments.filter { !$0.byAuthor }.map(\.id)), from: raw)
    }
}

enum AuthorOnly {
    /// 一层套一层的评论（回复在 key 里）只留作者自己的；counted 是写着一共几条回复的那一格，去掉了的不再说「还有几条没展开」
    static func kept(_ list: [JSONValue], replies key: String, counted: String? = nil, _ isAuthor: (JSONValue) -> Bool) -> [JSONValue] {
        list.flatMap { one -> [JSONValue] in
            let replies = kept(one[key].array ?? [], replies: key, counted: counted, isAuthor)
            guard isAuthor(one), case .object(var fields) = one else { return replies }
            fields[key] = .array(replies)
            if let counted { fields[counted] = nil }
            return [.object(fields)]
        }
    }

    /// 换掉原始数据里 raw.comments 那一格
    static func changing(_ raw: JSONValue, _ change: (JSONValue) -> JSONValue) -> JSONValue {
        guard case .object(var file) = raw, case .object(var inner) = file["raw"] ?? .null, let comments = inner["comments"] else { return raw }
        inner["comments"] = change(comments)
        file["raw"] = .object(inner)
        return .object(file)
    }
}

extension XhsAdapter {
    func authorOnly(_ raw: JSONValue) -> JSONValue {
        AuthorOnly.changing(raw) { .array(AuthorOnly.kept($0.array ?? [], replies: "subComments", XhsNote.isAuthor)) }
    }
}

extension DouyinAdapter {
    func authorOnly(_ raw: JSONValue) -> JSONValue {
        let author = raw["raw"]["aweme"]["author"]["uid"].string ?? ""
        return AuthorOnly.changing(raw) { .array(AuthorOnly.kept($0.array ?? [], replies: "reply_comment") { DouyinAweme.isAuthor($0, author) }) }
    }
}

extension InsAdapter {
    /// 页面给的是平的一串，别人的去掉以后，作者的回复自己站成一条
    func authorOnly(_ raw: JSONValue) -> JSONValue {
        guard let post = try? InsPost(raw["raw"], allowsLocal: allowsLocal) else { return raw }
        return AuthorOnly.changing(raw) { comments in
            .array(AuthorOnly.kept(comments.array ?? [], replies: "child_comments", counted: "child_comment_count") { InsPost.writer($0) == post.authorId })
        }
    }
}

extension BiliAdapter {
    func authorOnly(_ raw: JSONValue) -> JSONValue {
        AuthorOnly.changing(raw) { comments in
            guard case .object(var fields) = comments else { return comments }
            let upper = BiliFields.number(comments["upper"])
            fields["list"] = .array(AuthorOnly.kept(comments["list"].array ?? [], replies: "replies", counted: "rcount") { BiliComments.isOwner($0, upper) })
            fields["total"] = nil
            return .object(fields)
        }
    }
}
