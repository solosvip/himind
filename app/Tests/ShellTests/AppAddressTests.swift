import Testing
@testable import Shell

// 网页打包在应用里，用 himind 自己的网址前缀打开（docs/adr/0007）
@Suite struct AppAddressTests {
    @Test("首页的地址") func homeAddress() {
        #expect(AppAddress.page().absoluteString == "himind://app/index.html")
    }

    @Test("带上要去哪一页") func addressWithRoute() {
        // 防：中文的页面名没转码，打不开
        #expect(AppAddress.page(route: "X/作者").absoluteString == "himind://app/index.html#/X/%E4%BD%9C%E8%80%85")
    }

    @Test("网页进程没了、外框重开时的地址带 ?reopened（待定第 144 张：网页照它回到原来那一页）") func reopenedAddress() {
        #expect(AppAddress.reopened().absoluteString == "himind://app/index.html?reopened")
    }
}
