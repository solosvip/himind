import Foundation
import Shared
import Testing
@testable import Shell

// 排版样式（公众号这条线第 10 张）的消息样例：和 WindowMessageSamplesTests 同一组、同一份样例，单放一个文件（那个文件快 500 行了）。
extension WindowMessageSamplesTests {
    @Test("排版样式（公众号这条线第 10 张）：后台写出来的列表、导入的回话和样例一样；网页发的几条外框读得懂、转得过去") func typesetStyles() throws {
        let styles = TypesetStyleAPI.Styles(styles: [.init(name: "简洁", summary: "白底黑字、留白多，适合长文"),
                                                     .init(name: "杂志感", summary: "大标题、首字下沉，像翻杂志")], defaultStyle: "简洁")
        #expect(try written(styles) == json(sample("typesetStyles")))
        let imported = TypesetStyleAPI.Styles(styles: [.init(name: "design", summary: "calm and precise"),
                                                       .init(name: "design 2", summary: "calm and precise")],
                                              defaultStyle: nil, imported: "design 2")
        #expect(try written(imported) == json(sample("typesetImported")))
        for name in ["requestTypesetStyles", "createTypesetStyle", "importTypesetStyle", "openTypesetStyle", "renameTypesetStyle",
                     "defaultTypesetStyle", "removeTypesetStyle"] {
            let message = try sample("webToShell", name)
            guard case .request(_, _, let path, _)? = BridgeMessage.parse(message) else { Issue.record("外框读不懂 \(name)"); continue }
            // 防：后台加了路，外框没放行（网页一点就是「外框不转这条路」）
            #expect(WindowAPI.forwarded.contains(path), "\(name)")
        }
    }
}
