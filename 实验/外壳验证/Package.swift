// swift-tools-version: 6.2
// 开工前验证一：Swift 原生外框 + 网页内容、常驻后台、「开启语义搜索」的下载和向量服务。只是实验，不是正式版代码。
import PackageDescription

let package = Package(
    name: "HiMindShellCheck",
    platforms: [.macOS(.v26)],
    targets: [
        .target(name: "LocalAPI", path: "共用"),                                                    // 只听本机的小 HTTP 服务，后台和外框都用
        .executableTarget(name: "HiMindBackend", dependencies: ["LocalAPI"], path: "后台"),          // 常驻后台
        .executableTarget(name: "HiMindApp", dependencies: ["LocalAPI"], path: "外框"),              // 原生窗口外框 + 网页内容
    ]
)
