import Foundation
@testable import Agent

/// 编的普通网页：字段照插件 平台/网页/正文.js 交来的那一份（网页这条线第 02 张，WebPage 写着），内容全是编的
enum FakeWeb {
    static let url = "https://blog.example.com/posts/small-notes"
    static let key = "blog.example.com/posts/small-notes"
    /// 2026-12-15 20:00（上海），秒
    static let published: Int64 = 1_797_336_000

    static func xhtml(_ inner: String) -> String { "<div xmlns=\"http://www.w3.org/1999/xhtml\">\(inner)</div>" }

    static func content(image: String = "https://img.example.com/one.png") -> String {
        xhtml("""
            <p>记笔记要<strong>写短</strong>，见<a href="https://example.com/more">这一篇</a>。</p>\
            <figure><img src="\(image)" alt=""/></figure><h2>为什么</h2><ul><li>找得到</li><li>看得完</li></ul>
            """)
    }

    static func page(url: String = url, title: String = "编的一篇：笔记写短一点", extra: [String: JSONValue] = [:], without: [String] = []) -> JSONValue {
        var raw: [String: JSONValue] = [
            "url": .string(url), "title": .string(title), "site": .string("编的博客"), "author": .string("张三"), "published": .int(published),
            "description": .string("一句话说说为什么要写短"), "content": .string(content()), "recognized": .bool(true),
        ]
        raw.merge(extra) { $1 }
        for key in without { raw[key] = nil }
        return .object(raw)
    }

    static func collect(_ action: String = "save", id: String = key, kind: String = "article", raw: JSONValue = page()) -> JSONValue {
        .object([
            "version": .int(2), "source": .string("web"), "action": .string(action), "page_url": raw["url"],
            "root": .object(["kind": .string(kind), "id": .string(id), "url": raw["url"]]),
            "raw": raw, "captured_at": .string("2026-12-21T12:00:00.000Z"),
        ])
    }
}
