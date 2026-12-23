// 全链路检查用：打出来的 himind 跑起来用哪种语言（待定第 43 张）。打出这个应用照用户的语言设置会选哪一种（和系统给应用挑语言是同一个算法），
// 系统画的网页右键菜单、存文件和选文件夹的面板、通知、问权限的框都照这个。用法：swift 应用语言.swift <himind.app 的路径>
import Foundation

guard CommandLine.arguments.count == 2, let bundle = Bundle(url: URL(filePath: CommandLine.arguments[1])) else {
    FileHandle.standardError.write(Data("用法：swift 应用语言.swift <应用的路径>\n".utf8))
    exit(2)
}
print(Bundle.preferredLocalizations(from: bundle.localizations).first ?? "")
