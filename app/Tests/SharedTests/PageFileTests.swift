import Foundation
import Testing
@testable import Shared

@Suite struct PageFileTests {
    @Test("原版和原版里的图：地址能读懂，原版向后台要 /v1/pages/<编号>，图走看大图那一份") func addresses() throws {
        let written = PageFile.page(item: 12)
        #expect(written == "himind://page/12/%E5%8E%9F%E7%89%88.html")
        let page = try #require(PageFile(url: URL(string: written)!))
        #expect(page.item == 12 && page.target == .page && page.requestPath == "/v1/pages/12")
        #expect(PageFile(url: URL(string: written + "#章节")!)?.target == .page, "防：原版里点页内锚点要不到")
        // 原版里写的是 图片/3.webp，框照原版的地址解析出来
        let resolved = try #require(URL(string: "%E5%9B%BE%E7%89%87/3.webp", relativeTo: URL(string: written)!)?.absoluteURL)
        let image = try #require(PageFile(url: resolved))
        #expect(image.item == 12 && image.requestPath == "/v1/files/item/12/3.webp")
        let wanted = try #require(PageFile.wanted(requestPath: "/v1/pages/12"))
        #expect(wanted.item == 12 && wanted.part == nil)
    }

    @Test("普通网页的原版：样式、图在 原版/ 里，页内的框、样式里直接写旁边那份的名字，都解析到同一个文件夹") func parts() throws {
        let written = try #require(URL(string: PageFile.page(item: 12)))
        let css = try #require(URL(string: "%E5%8E%9F%E7%89%88/0123456789abcdef.css", relativeTo: written)?.absoluteURL)
        #expect(PageFile(url: css)?.target == .part("0123456789abcdef.css") && PageFile(url: css)?.requestPath == "/v1/pages/12/0123456789abcdef.css")
        let font = try #require(URL(string: "fedcba9876543210.woff2", relativeTo: css)?.absoluteURL)
        #expect(PageFile(url: font)?.requestPath == "/v1/pages/12/fedcba9876543210.woff2")
        let icon = try #require(URL(string: "fedcba9876543210.svg#home", relativeTo: css)?.absoluteURL)
        #expect(PageFile(url: icon)?.target == .part("fedcba9876543210.svg"), "防：图标合在一张矢量图里的（#某个）要不到，网页上的图标全空着")
        let wanted = try #require(PageFile.wanted(requestPath: "/v1/pages/12/0123456789abcdef.css"))
        #expect(wanted.item == 12 && wanted.part == "0123456789abcdef.css")
    }

    @Test("别的写法一律不认（防：借原版的地址读资料库里别的文件）", arguments: [
        "himind://page/0/%E5%8E%9F%E7%89%88.html", "himind://page/-1/%E5%8E%9F%E7%89%88.html", "himind://page/a/%E5%8E%9F%E7%89%88.html",
        "himind://page/12/%E5%86%85%E5%AE%B9.md", "himind://page/12/", "himind://page/12", "himind://page/12/%E5%8E%9F%E7%89%88.html?x=1",
        "himind://page/12/%E5%9B%BE%E7%89%87/..", "himind://page/12/%E5%9B%BE%E7%89%87/%2e%2e%2f1.webp", "himind://page/12/%E5%9B%BE%E7%89%87/a.png",
        "himind://page/12/%E5%9B%BE%E7%89%87/1.webp#x", "himind://page/12/%E5%9B%BE%E7%89%87/x/1.webp", "himind://page:80/12/%E5%8E%9F%E7%89%88.html",
        "himind://page/12/%E5%8E%9F%E7%89%88/.%E5%BE%85%E8%A1%A5.json", "himind://page/12/%E5%8E%9F%E7%89%88/..", "himind://page/12/%E5%8E%9F%E7%89%88/",
        "himind://page/12/%E5%8E%9F%E7%89%88/0123456789ABCDEF.css", "himind://page/12/%E5%8E%9F%E7%89%88/x/0123456789abcdef.css",
        "himind://u@page/12/%E5%8E%9F%E7%89%88.html", "himind://app/12/%E5%8E%9F%E7%89%88.html", "http://page/12/%E5%8E%9F%E7%89%88.html",
    ]) func invalid(_ value: String) { #expect(PageFile(url: URL(string: value)!) == nil) }

    @Test("后台路径只认 /v1/pages/<编号>，和它底下后台自己起的那种名字", arguments: [
        "/v1/pages/", "/v1/pages/0", "/v1/pages/1/2", "/v1/pages/x", "/v1/pagesx/1", "/v1/files/1", "/v1/pages/1/", "/v1/pages/1/../2",
        "/v1/pages/1/内容.md", "/v1/pages/1/0123456789abcdef.css/x",
    ]) func invalidPath(_ path: String) { #expect(PageFile.wanted(requestPath: path) == nil) }
}
