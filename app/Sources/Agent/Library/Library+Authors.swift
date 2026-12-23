import Foundation
import Shared

// 作者（AuthorAPI，第 1 段第 14 张工单）：全部作者、一个作者的资料卡、置顶到侧栏。
// 简介照他最近存的那条的原始数据现读（各来源的适配器读，X 的推文里带着发推时他的资料），不另存；读不出来就不写简介，资料卡照样有。
// 置顶不碰收藏，不推给窗口：窗口换上回话（列表里的那几条没变）。
extension Library {
    func authors(source: String) throws -> AuthorAPI.Authors {
        AuthorAPI.Authors(authors: try database.authors.all(source: source))
    }

    func authorProfile(source: String, id: String) throws -> AuthorAPI.Profile? {
        guard let found = try database.authors.one(source: source, id: id), let adapter = self.source(source)?.adapter else { return nil }
        let raw = try? existingRawData(in: root.appending(path: found.folder, directoryHint: .isDirectory))
        return AuthorAPI.Profile(author: found.author, bio: raw.flatMap { adapter.bio(of: id, in: $0) },
                                 url: adapter.authorURL(id: id, handle: found.author.handle))
    }

    func pinAuthor(_ pin: AuthorAPI.Pin) throws -> AuthorAPI.Author {
        try database.authors.pin(pin, at: now())
    }
}
