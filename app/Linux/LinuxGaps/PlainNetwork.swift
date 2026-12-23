// 不带缓存的网络配置，后台在 Linux 上一律用它（见 Agent 的 OnLinux.swift 里的 URLSessionConfiguration）。
// 放在这里是因为这个模块里写 .ephemeral 还是系统的那个；Agent 里同一个名字已经换成了这一份。
import Foundation
import FoundationNetworking

extension URLSessionConfiguration {
    public static func withoutCache() -> URLSessionConfiguration {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.urlCache = nil
        return configuration
    }
}
