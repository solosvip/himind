import Foundation
import Shared

// 设置「资料库」里「导出」那一组存的（下载与导出「导出放哪」，Shared 的 SettingsAPI）：每次询问、导出到的文件夹（空字是「下载」）。
// 记在核心库 settings 表的两行里，关掉再开还在，跟着备份走。文件夹在不在、找不到退回「下载」是外框的事，这里只照原样记；
// 记着的读不懂就当「下载」。
extension Library {
    private static let exportAskKey = "export_ask"
    private static let exportFolderKey = "export_folder"

    func exportAsk() throws -> Bool {
        try database.setting(Self.exportAskKey) == "1"
    }

    func exportFolder() throws -> String {
        let saved = try database.setting(Self.exportFolderKey) ?? ""
        return SettingsAPI.isExportFolder(saved) ? saved : ""
    }

    func setExportAsk(_ ask: Bool) throws {
        try database.setSetting(Self.exportAskKey, ask ? "1" : "0")
    }

    func setExportFolder(_ folder: String) throws {
        try database.setSetting(Self.exportFolderKey, folder)
    }
}
