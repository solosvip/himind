import Foundation
import Shared
import Testing
@testable import Shell

// 分类换图标的消息样例（app/Tests/Samples/WindowMessages.json 的 categoryWithIcon 和 webToShell 里的 setCategoryIcon、autoCategoryIcon，
// 待定第 32 张）：后台写出来的自己挑过图标的分类和样例一样；网页叫后台换上、改回自动配，外框读得懂、转得过去。
// 和 WindowMessageSamplesTests 同一组，单放一个文件（那个文件快 500 行了）。
extension WindowMessageSamplesTests {
    @Test("分类换图标（待定第 32 张）：挑过图标的分类写出来和样例一样，没挑过的不写 icon；换上、改回自动配外框读得懂、转得过去") func categoryIcons() throws {
        #expect(try written(CategoryAPI.Category(id: 3, name: "写作方法", initials: "xzff", icon: "note")) == json(sample("categoryWithIcon")))
        #expect(try written(CategoryAPI.Category(id: 3, name: "写作方法", initials: "xzff")) == json(sample("category")))
        #expect(BridgeMessage.parse(try sample("webToShell", "setCategoryIcon"))
            == .request(id: 154, method: "POST", path: CategoryAPI.icon, body: #"{"id":3,"icon":"note"}"#))
        #expect(BridgeMessage.parse(try sample("webToShell", "autoCategoryIcon"))
            == .request(id: 155, method: "POST", path: CategoryAPI.icon, body: #"{"id":3,"icon":null}"#))
        #expect(WindowAPI.forwarded.contains(CategoryAPI.icon))
    }

    @Test("分类说明（快速决策和技能第 05 张）：写了说明的分类写出来和样例一样；写上、删掉外框读得懂、转得过去") func categoryNotes() throws {
        let note = "收怎么写的，不收写好的文章"
        #expect(try written(CategoryAPI.Category(id: 3, name: "写作方法", initials: "xzff", note: note)) == json(sample("categoryWithNote")))
        #expect(BridgeMessage.parse(try sample("webToShell", "setCategoryNote"))
            == .request(id: 914, method: "POST", path: CategoryAPI.note, body: #"{"id":3,"note":"\#(note)"}"#))
        #expect(BridgeMessage.parse(try sample("webToShell", "clearCategoryNote"))
            == .request(id: 915, method: "POST", path: CategoryAPI.note, body: #"{"id":3,"note":null}"#))
        #expect(WindowAPI.forwarded.contains(CategoryAPI.note))
    }
}
