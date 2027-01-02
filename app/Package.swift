// swift-tools-version: 6.2
// himind 的 Swift 部分（AGENTS.md H 段「目录结构」）：
//   Shell  外框：窗口、红绿灯、底板玻璃、菜单栏、和网页之间的桥
//   Agent  常驻后台：资料库、本地接口、收件、处理队列、备份
//   Shared 两边都要的：本地接口的消息格式
// 外框和后台互相不引用，只经 Shared 说话。靠下面写的依赖关系，加上检查入口（工具/跑检查.py 的「应用」）里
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
                          exclude: ["Semantic/embedding_service.py", "Transcribe/speech_service.py", "Pictures/picture_service.py"]),
        .testTarget(name: "SharedTests", dependencies: ["Shared"]),
        .testTarget(name: "ShellTests", dependencies: ["Shell"]),
        // 备份的检查用的小工具（把 restic 的钥匙换成最轻的），检查跑的时候照路径叫，不进编译
        .testTarget(name: "AgentTests", dependencies: ["Agent"], exclude: ["Support/cheap_key.py"]),
    ]
)

// 下面这段只在 Linux 上生效：GitHub 的 Linux 机器多、开得快，后台的检查在那边跑（苹果的机器一次只有 5 台）。
// 苹果的框架在 Linux 上没有，用 Linux/ 里同名的替身顶上，应用代码不用改；Mac 上编 himind 用不到它们，一个也不编进去。
// 外框离不开窗口，Linux 上不编。
#if os(Linux)
func standIn(_ name: String, _ needs: [Target.Dependency] = ["LinuxGaps"]) -> Target {
    .target(name: name, dependencies: needs, path: "Linux/\(name)", swiftSettings: [.swiftLanguageMode(.v5)])
}
let webP = Target.Dependency.product(name: "libwebp", package: "libwebp-Xcode")
let shells: [Target] = ["SQLite3", "Darwin", "IOKit", "CoreImage"].map { .systemLibrary(name: $0, path: "Linux/\($0)") }
    // 头文件不在平常找的地方（/usr/include/libxml2），照 pkg-config 说的找
    + [.systemLibrary(name: "libxml2", path: "Linux/libxml2", pkgConfig: "libxml-2.0")]
let standIns: [Target] = shells + [
    // stb 的两个文件由 工具/跑Swift测试.py 备料 取到 .build 里
    .target(name: "CLinux", path: "Linux/CLinux",
            cSettings: [.headerSearchPath("../../.build/himind-linux/stb"), .unsafeFlags(["-O2"])],
            linkerSettings: [.linkedLibrary("crypto"), .linkedLibrary("m")]),
    standIn("LinuxGaps", ["CLinux"]), standIn("CryptoKit", ["CLinux"]), standIn("Security", ["CLinux", "LinuxGaps"]),
    standIn("Compression", ["CLinux", "LinuxGaps"]), standIn("UniformTypeIdentifiers"), standIn("Network"), standIn("os"),
    standIn("CoreGraphics", ["CLinux", "LinuxGaps"]), standIn("ImageIO", ["CLinux", "CoreGraphics", webP]),
    standIn("AVFoundation", ["CoreGraphics", "LinuxGaps"]), standIn("CoreText", ["CoreGraphics", "LinuxGaps"]),
    standIn("CoreImageParts", ["CoreGraphics", "LinuxGaps"]), standIn("AppKit", ["CoreGraphics", "ImageIO", "LinuxGaps"]),
    standIn("WebKit", ["AppKit", "LinuxGaps"]), standIn("PDFKit"), standIn("EventKit"), standIn("UserNotifications"),
    standIn("ServiceManagement"), standIn("SystemConfiguration"),
]
package.targets.removeAll { ["Shell", "ShellTests"].contains($0.name) }
// 只跑测试的机器：后台当普通模块编一遍就够。照程序编的话，SwiftPM 会编两遍（一遍做程序、一遍给测试引用），改一处多等 4 秒
if Context.environment["HIMIND_TESTS_ONLY"] != nil, let at = package.targets.firstIndex(where: { $0.name == "Agent" }) {
    let agent = package.targets[at]
    package.targets[at] = .target(name: "Agent", dependencies: agent.dependencies, exclude: agent.exclude + ["main.swift"])
}
// 这台没分到「共用」那几组检查，就不编它们（工具/跑Swift测试.py 的「编 测试 后台 3/7」）
if Context.environment["HIMIND_TESTS_ONLY"] == "AgentTests" { package.targets.removeAll { $0.name == "SharedTests" } }
for target in package.targets { target.dependencies += standIns.filter { $0.name != "CLinux" }.map { .target(name: $0.name) } }
// 测试框架看见 CoreGraphics 会自动去找一个只有 Mac 才装的配套模块，关掉
package.targets.first { $0.name == "AgentTests" }?.swiftSettings = [.unsafeFlags(["-Xfrontend", "-disable-cross-import-overlays"])]
package.targets += standIns
#endif
