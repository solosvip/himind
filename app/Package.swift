// swift-tools-version: 6.2
// himind 的 Swift 部分（AGENTS.md H 段「目录结构」）：
//   Shell  外框：窗口、红绿灯、底板玻璃、菜单栏、和网页之间的桥
//   Agent  常驻后台：资料库、本地接口、收件、处理队列、备份
//   Shared 两边都要的：本地接口的消息格式
// 外框和后台互相不引用，只经 Shared 说话。靠下面写的依赖关系，加上检查入口（工具/跑检查.sh 的「应用」）里
// swift test 带的 --explicit-target-dependency-import-check error 守着：不带这个开关，SwiftPM 会悄悄放过
// 没写依赖的 import Agent，照样编译通过。
//
// 外面的库只有一个：WebP 官方的编码库 libwebp（谷歌开源，BSD 许可），后台存图片用（系统能读 WebP、写不了，
// 见 .scratch/推特这条线/issues/05）。用 SDWebImage 维护的 Swift 包装把源码一起编进去，版本钉死，升级时改这里。
import PackageDescription

let package = Package(
    name: "himind",
    platforms: [.macOS(.v26)],
    dependencies: [
        .package(url: "https://github.com/SDWebImage/libwebp-Xcode.git", exact: "1.6.0"),
    ],
    targets: [
        .target(name: "Shared"),
        .executableTarget(name: "Shell", dependencies: ["Shared"]),
        // 向量服务的 Python 脚本不进编译：打包时放进 himind.app 的 Contents/Resources（工具/打包应用.sh，搜索第 04 张）
        .executableTarget(name: "Agent", dependencies: ["Shared", .product(name: "libwebp", package: "libwebp-Xcode")],
                          exclude: ["Semantic/embedding_service.py", "Transcribe/speech_service.py"]),
        .testTarget(name: "SharedTests", dependencies: ["Shared"]),
        .testTarget(name: "ShellTests", dependencies: ["Shell"]),
        .testTarget(name: "AgentTests", dependencies: ["Agent"]),
    ]
)
