import Foundation

// 检查用的「不上网」：下载时除了本机（检查自己开的假图片服务）一律当网断了。
// 后台带 --offline 启动时用它（插件检查对着真后台跑时），Swift 的检查也用它：检查里的推文是编的，图片地址不能真去下。
final class LocalOnlyNetwork: URLProtocol {
    override class func canInit(with request: URLRequest) -> Bool { request.url?.host != "127.0.0.1" }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func startLoading() { client?.urlProtocol(self, didFailWithError: URLError(.notConnectedToInternet)) }
    override func stopLoading() {}
}

extension Downloads {
    /// 只连本机的网络设置
    static var offlineNetwork: URLSessionConfiguration {
        let configuration = network
        configuration.protocolClasses = [LocalOnlyNetwork.self]
        return configuration
    }
}
