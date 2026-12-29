import Foundation

// 设置里「接入说明」复制出去的那段话（知识库第 07 张）：用户发给要接入的 AI，由它自己装好。
// 读的是没见过 himind 的 AI：写清是什么、填什么、两个常用工具各怎么装。
enum ReaderGuide {
    static func text(address: String, key: String, saving: Bool) -> String {
        """
        请帮我接入 himind。接入后，你可以搜索和阅读我的收藏、知识库和提示词\(saving ? "，也可以在我要求时替我存入内容" : "")。

        himind 是这台 Mac 上的 MCP 服务：
        - 名称：himind
        - 类型：HTTP
        - 地址：\(address)
        - 请求头：Authorization: Bearer \(key)

        请按你所在的工具操作：
        - Claude Code：运行 claude mcp add --scope user --transport http himind \(address) --header "Authorization: Bearer \(key)"
        - Codex：在 ~/.codex/config.toml 中加入
          [mcp_servers.himind]
          url = "\(address)"
          http_headers = { Authorization = "Bearer \(key)" }
        - 其他工具：按它添加 MCP 服务的方式，填写上面的名称、地址和请求头

        如果已经有名为 himind 的服务，请替换它，不要改动其他设置。密钥只写进这个工具自己的设置，不要写进项目文件。完成后告诉我是否需要新开对话。
        """
    }
}
