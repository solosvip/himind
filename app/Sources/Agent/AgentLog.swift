import Foundation

// 后台日志：一行一件，写到标准错误（开机自启时系统把它记下来）。给人看的出错原因另外记在核心库里，这里留原话
enum AgentLog {
    static func write(_ message: String) {
        FileHandle.standardError.write(Data("himind 后台：\(message)\n".utf8))
    }
}
