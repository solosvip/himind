import AppKit

// 菜单栏：系统的那几样，加上「设置」和「显示」（侧栏、铺满阅读、返回前进），这些 WindowCommands 转给网页。
// 编辑菜单要有，网页里的拷贝、粘贴才能用。「撤销」⌘Z 交给网页（WindowCommands.undoItem：撤收藏的操作，焦点在输入框里时撤打的字）；
// 「全选」⌘A 也交给网页（WindowCommands.selectAllItem：选上列表里的全部，焦点在输入框里时全选打的字，第 16 张工单）。
// 「重做」还是系统的，只管输入框里打的字。编辑菜单最后是搜索（⌘F、⇧⌘F，第 18 张工单）和 ⌘K（第 19 张工单），也交给网页
@MainActor
enum MainMenu {
    static func build(commands: WindowCommands) -> NSMenu {
        let main = NSMenu()
        func submenu(_ title: String, _ items: [NSMenuItem]) {
            let item = NSMenuItem(title: title, action: nil, keyEquivalent: "")
            let menu = NSMenu(title: title)
            items.forEach(menu.addItem)
            item.submenu = menu
            main.addItem(item)
        }
        func item(_ title: String, _ action: Selector, _ key: String, _ modifiers: NSEvent.ModifierFlags = .command) -> NSMenuItem {
            let item = NSMenuItem(title: title, action: action, keyEquivalent: key)
            item.keyEquivalentModifierMask = modifiers
            return item
        }
        submenu("himind", [
            item("关于 himind", #selector(NSApplication.orderFrontStandardAboutPanel(_:)), ""), .separator(),
        ] + commands.settingsItems() + [
            .separator(),
            item("隐藏 himind", #selector(NSApplication.hide(_:)), "h"),
            item("隐藏其他", #selector(NSApplication.hideOtherApplications(_:)), "h", [.command, .option]), .separator(),
            item("退出 himind", #selector(NSApplication.terminate(_:)), "q"),
        ])
        submenu("文件", [commands.addFilesItem()])
        submenu("编辑", [
            commands.undoItem(), item("重做", Selector(("redo:")), "z", [.command, .shift]), .separator(),
            item("剪切", #selector(NSText.cut(_:)), "x"), item("拷贝", #selector(NSText.copy(_:)), "c"),
            item("粘贴", #selector(NSText.paste(_:)), "v"), commands.selectAllItem(), .separator(),
        ] + commands.findItems())
        submenu("显示", commands.menuItems())
        let windowMenu = [item("最小化", #selector(NSWindow.performMiniaturize(_:)), "m"), item("缩放", #selector(NSWindow.performZoom(_:)), ""),
                          .separator(), item("前置全部窗口", #selector(NSApplication.arrangeInFront(_:)), "")]
        submenu("窗口", windowMenu)
        NSApp.windowsMenu = main.items.last?.submenu
        return main
    }
}
