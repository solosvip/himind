import Foundation

// 测试读后台（和假服务）的地址时用的网络会话：不带缓存（待定第 50 张）。
// 系统共用的那个（URLSession.shared）会照后台回的 Cache-Control 记住整份回话，下回同一个地址直接给记住的那份；
// 测试的时钟停住、视频和图片地址里的版本号各条测试一样，端口偶尔撞上同一个，就读到别的测试（或同一条里换内容以前）的那一份。
enum TestHTTP {
    static let session: URLSession = {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.urlCache = nil
        configuration.requestCachePolicy = .reloadIgnoringLocalCacheData
        configuration.timeoutIntervalForRequest = RawHTTP.patience  // 和 TestAgent.get、post 一样有耐心（系统默认 60 秒）
        return URLSession(configuration: configuration)
    }()
}
