import AppKit
import UniformTypeIdentifiers

// 系统的「打开」面板，挂在 himind 窗口上。网页叫外框选什么（BridgeMessage.Pick）就弹哪一种：
// - 设置「备份」添加外接硬盘或文件夹（第 1 段第 27 张工单）：只能选文件夹、能新建文件夹；
// - 设置「资料库」导入旧推文（第 35 张工单）：选旧的推文保存服务的数据库文件（twitter.db 这样的 .db、.sqlite）；
// - 设置「高级」从 HiGitHub 导入（GitHub这条线第 06 张）：选 HiGitHub 下载的完整导出（.json）；
// - 给 GitHub 项目换封面时自己选一张（GitHub这条线第 09 张）：选图片；
// - 导出放哪（下载与导出「导出放哪」，pickExport）：设置里选了每次询问的，导出时选导出到哪个文件夹，从上次选的那个打开；
//   设置里点「其他文件夹」换一个。都能新建文件夹；
// - 菜单「文件 › 添加文件」（电脑上的文件第 01 张，pickFiles）：一次能选好几个，不经网页；
// - 第一次打开时换资料库放哪（第 1 段第 36 张）：外框自己弹（LibrarySetup），不经网页的 pick。
// 检查不走这里：外框的 --pick-folder 直接给一个临时文件夹（ShellOptions），检查版别的一律当点了取消。
@MainActor
enum FilePicker {
    /// 用户点了取消回 nil
    static func pick(_ what: BridgeMessage.Pick, over window: NSWindow?) async -> URL? {
        let panel = NSOpenPanel()
        panel.allowsMultipleSelection = false
        switch what {
        case .folder:
            panel.canChooseDirectories = true
            panel.canChooseFiles = false
            panel.canCreateDirectories = true
            panel.prompt = "备份到此处"
            panel.message = "选择存放备份的文件夹，可以位于外接硬盘上。himind 将在其中新建「himind备份」文件夹。"
        case .tweetDatabase:
            panel.canChooseDirectories = false
            panel.canChooseFiles = true
            panel.allowedContentTypes = ["db", "sqlite", "sqlite3"].compactMap { UTType(filenameExtension: $0) }
            panel.prompt = "导入"
            panel.message = "选择旧推文保存服务的数据库文件（通常名为 twitter.db）。himind 仅读取此文件，不会修改或移动。"
        case .higithubExport:
            panel.canChooseDirectories = false
            panel.canChooseFiles = true
            panel.allowedContentTypes = [.json]
            panel.prompt = "选取"
            panel.message = "选择从 HiGitHub 下载的完整导出文件（higithub-export-日期.json）。himind 仅读取此文件，不会修改或移动。"
        case .coverImage:
            panel.canChooseDirectories = false
            panel.canChooseFiles = true
            panel.allowedContentTypes = [.image]
            panel.prompt = "用作封面"
            panel.message = "选择一张图片作为封面，横图更合适（宽是高的两倍）。himind 会复制一份，原来的文件不会改动。"
        }
        return await run(panel, over: window)
    }

    /// 导出到哪个文件夹（下载与导出「导出放哪」）：从 from 打开（上次选的那个，找不到了是「下载」）
    static func pickExport(_ purpose: BridgeMessage.Place.Purpose, from: URL, over window: NSWindow?) async -> URL? {
        let panel = NSOpenPanel()
        panel.allowsMultipleSelection = false
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.canCreateDirectories = true
        panel.directoryURL = from
        switch purpose {
        case .items:
            panel.prompt = "导出到此处"
            panel.message = "每条收藏导出为一个文件夹，重名时在末尾加「 2」，不会覆盖已有文件夹，也不会修改收藏。"
        case .files:
            panel.prompt = "导出到此处"
            panel.message = "重名时在末尾加「 2」，不会覆盖已有文件，也不会修改资料库。"
        case .setting:
            panel.prompt = "选取"
            panel.message = "选择导出的文件存放的文件夹。之后导出时直接存进此文件夹，不再询问。"
        }
        return await run(panel, over: window)
    }

    /// 「添加文件」：能选好几个；收不收得了选完再说（和拖进来一样）。点了取消回空
    static func pickFiles(over window: NSWindow?) async -> [URL] {
        let panel = NSOpenPanel()
        panel.allowsMultipleSelection = true
        panel.canChooseDirectories = false
        panel.canChooseFiles = true
        panel.prompt = "添加"
        panel.message = "选择要添加到 himind 的文件。himind 会复制一份，原来的文件不会改动。"
        let answer = if let window { await panel.beginSheetModal(for: window) } else { panel.runModal() }
        return answer == .OK ? panel.urls : []
    }

    /// 第一次打开时换资料库放哪（第 1 段第 36 张，LibrarySetup）：选一个文件夹，himind 在里面建「himind资料库」；选的是原来的资料库就接着用
    static func pickLibrary(over window: NSWindow?) async -> URL? {
        let panel = NSOpenPanel()
        panel.allowsMultipleSelection = false
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.canCreateDirectories = true
        panel.prompt = "存放到此处"
        panel.message = "选择一个文件夹，himind 将在其中新建「himind资料库」；选择已有的 himind资料库则继续使用。请勿选择由 iCloud 云盘或网盘同步的文件夹。"
        return await run(panel, over: window)
    }

    private static func run(_ panel: NSOpenPanel, over window: NSWindow?) async -> URL? {
        let answer = if let window { await panel.beginSheetModal(for: window) } else { panel.runModal() }
        return answer == .OK ? panel.url : nil
    }
}
