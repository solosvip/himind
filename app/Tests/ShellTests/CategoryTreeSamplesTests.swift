import Foundation
import Shared
import Testing
@testable import Shell

// 分类再分一层的消息样例（app/Tests/Samples/WindowMessages.json 的 categoryTree 和 webToShell 里的四条，快速决策和技能第 09 张）：
// 后台写出来的名单和样例一样；网页叫后台建子分类、挪、连子分类一起删，外框读得懂、转得过去。
extension WindowMessageSamplesTests {
    @Test("子分类：名单写着在谁下面，最上层的不写；建、挪、连子分类一起删外框读得懂、转得过去") func categoryTree() throws {
        let tree = CategoryAPI.Categories(categories: [
            .init(id: 3, name: "写作方法", initials: "xzff"), .init(id: 4, name: "标题", initials: "bt", parent: 3),
        ])
        #expect(try written(tree) == json(sample("categoryTree")))
        let requests: [(name: String, id: Int, path: String, body: String)] = [
            ("createSubcategory", 910, CategoryAPI.categories, #"{"name":"标题","parent":3}"#),
            ("moveCategory", 911, CategoryAPI.move, #"{"id":4,"parent":3}"#),
            ("liftCategory", 912, CategoryAPI.move, #"{"id":4,"parent":null}"#),
            ("removeCategoryTree", 913, CategoryAPI.remove, #"{"id":3,"children":true}"#),
        ]
        for one in requests {
            #expect(BridgeMessage.parse(try sample("webToShell", one.name)) == .request(id: one.id, method: "POST", path: one.path, body: one.body))
            #expect(WindowAPI.forwarded.contains(one.path))
        }
    }
}
