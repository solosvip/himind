import Foundation

// 本地接口在哪：后台只在本机这个地址收东西，插件、外框都按这里连（浏览器插件/通用/协议.js 里是同一个端口）。
// 检查用空着的端口单独启动后台，绝不用 17861，免得假数据写进用户的真资料库。
public enum LocalEndpoint {
    public static let host = "127.0.0.1"
    public static let defaultPort: UInt16 = 17861
    /// 共享给本机其他程序的那个服务（docs/adr/0018）：别的程序填进设置里的地址，定了就不换；检查一律用空端口
    public static let sharingPort: UInt16 = 17862

    /// 别的程序填的地址（照 OpenAI 的写法，后面接 /models、/embeddings……）
    public static func sharingAddress(port: UInt16) -> String { "http://\(host):\(port)/v1" }

    /// 其他 AI 看收藏和知识库填的地址（MCP，知识库第 07 张）
    public static func readerAddress(port: UInt16) -> String { "http://\(host):\(port)/mcp" }

    /// 后台在这个端口时的地址（http://127.0.0.1:端口）
    public static func url(port: UInt16) -> URL { URL(string: "http://\(host):\(port)")! }

    public struct BadPort: Error, CustomStringConvertible {
        public let text: String
        public var description: String { "端口写得不对：「\(text)」，要 1～65535 的整数" }
    }

    /// 没写（nil）就用正式的 17861；写了就必须是 1～65535 的整数，写错直接报错、不悄悄退回 17861。
    public static func port(from text: String?) throws -> UInt16 {
        guard let text else { return defaultPort }
        guard let port = UInt16(text), port > 0 else { throw BadPort(text: text) }
        return port
    }
}
