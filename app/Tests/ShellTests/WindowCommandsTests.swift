import AppKit
import Testing
@testable import Shell

// 菜单栏「显示」那几项（第 1 段第 08 张工单）：快捷键对、点了告诉网页、字和点不点得了照网页说的改
@MainActor
@Suite struct WindowCommandsTests {
    func item(_ commands: WindowCommands, _ title: String) throws -> NSMenuItem {
        try #require(commands.menuItems().first { $0.title == title }, "「显示」里没有「\(title)」")
    }

    @Test("快捷键和 Mac 上的习惯一样：⌥⌘S、⇧⌘↩、⌘[、⌘]") func keys() throws {
        let commands = WindowCommands()
        let keys = commands.menuItems().filter { !$0.isSeparatorItem }.map { "\($0.title) \($0.keyEquivalent) \($0.keyEquivalentModifierMask.rawValue)" }
        #expect(keys == [
            "隐藏侧栏 s \(NSEvent.ModifierFlags([.command, .option]).rawValue)",
            "铺满窗口阅读 \r \(NSEvent.ModifierFlags([.command, .shift]).rawValue)",
            "返回 [ \(NSEvent.ModifierFlags.command.rawValue)",
            "前进 ] \(NSEvent.ModifierFlags.command.rawValue)",
        ])
        // 防：点了没人接（target 没设，系统沿着响应链找不到这几个动作，菜单项一直是灰的）
        #expect(commands.menuItems().filter { !$0.isSeparatorItem }.allSatisfy { $0.target === commands })
    }

    @Test("点了只告诉网页是哪一项") func sends() throws {
        let commands = WindowCommands()
        var sent: [String] = []
        commands.send = { sent.append($0["name"] as? String ?? "?") }
        for title in ["隐藏侧栏", "铺满窗口阅读", "返回", "前进"] {
            let menuItem = try item(commands, title)
            _ = commands.perform(menuItem.action, with: menuItem)
        }
        #expect(sent == ["toggleSidebar", "toggleFull", "back", "forward"])
    }

    @Test("字和点不点得了照网页说的：侧栏收着写「显示侧栏」，铺满着写「恢复分栏」，没得退时「返回」是灰的") func follows() throws {
        let commands = WindowCommands()
        let sidebar = try item(commands, "隐藏侧栏"), full = try item(commands, "铺满窗口阅读")
        let back = try item(commands, "返回"), forward = try item(commands, "前进")
        // 网页还没说：侧栏露着，别的都点不了
        #expect(commands.validateMenuItem(sidebar) && sidebar.title == "隐藏侧栏")
        #expect(!commands.validateMenuItem(full) && !commands.validateMenuItem(back) && !commands.validateMenuItem(forward))

        commands.state = BridgeMessage.MenuState(sidebar: false, full: true, canFull: true, back: true, forward: false)
        #expect(commands.validateMenuItem(sidebar) && sidebar.title == "显示侧栏")
        #expect(commands.validateMenuItem(full) && full.title == "恢复分栏")
        #expect(commands.validateMenuItem(back) && !commands.validateMenuItem(forward))

        commands.state = BridgeMessage.MenuState(sidebar: true, full: false, canFull: false, back: false, forward: true)
        #expect(sidebar.title == "显示侧栏")  // 没问之前不改
        #expect(commands.validateMenuItem(sidebar) && sidebar.title == "隐藏侧栏")
        #expect(!commands.validateMenuItem(full) && full.title == "铺满窗口阅读")
        #expect(!commands.validateMenuItem(back) && commands.validateMenuItem(forward))
    }

    @Test("himind 菜单里有「设置」⌘,，按住 ⌥ 换成「高级设置」⌥⌘,（待定第 37 张）：点了告诉网页打开设置、打开高级，一直点得了") func settings() throws {
        let commands = WindowCommands()
        let items = commands.settingsItems()
        #expect(items.count == 2)
        let (item, advanced) = (items[0], items[1])
        #expect(item.title == "设置" && item.keyEquivalent == "," && item.keyEquivalentModifierMask == .command && !item.isAlternate)
        // 防：两项都露在菜单里（不是备选项），或者按住 ⌥ 时出来的不是它
        #expect(advanced.title == "高级设置" && advanced.keyEquivalent == "," && advanced.keyEquivalentModifierMask == [.command, .option] && advanced.isAlternate)
        #expect(item.target === commands && commands.validateMenuItem(item) && commands.validateMenuItem(advanced))
        var sent: [String] = []
        commands.send = { sent.append($0["name"] as? String ?? "?") }
        _ = commands.perform(item.action, with: item)
        _ = commands.perform(advanced.action, with: advanced)
        #expect(sent == ["openSettings", "openAdvanced"])
    }

    @Test("编辑菜单里的「撤销」⌘Z：点了告诉网页撤销（第 15 张工单），一直点得了") func undo() throws {
        let commands = WindowCommands()
        let item = commands.undoItem()
        #expect(item.title == "撤销" && item.keyEquivalent == "z" && item.keyEquivalentModifierMask == .command)
        #expect(item.target === commands && commands.validateMenuItem(item))
        var sent: [String] = []
        commands.send = { sent.append($0["name"] as? String ?? "?") }
        _ = commands.perform(item.action, with: item)
        #expect(sent == ["undo"])
        // 防：菜单栏里还留着系统的「撤销」，⌘Z 先被它接走，撤的是网页里打的字而不是收藏的操作
        _ = NSApplication.shared  // 菜单栏要挂「窗口」菜单，测试里也得先有这个程序
        let edit = try #require(MainMenu.build(commands: commands).items.first { $0.title == "编辑" }?.submenu)
        #expect(edit.items.filter { $0.keyEquivalent == "z" && $0.keyEquivalentModifierMask == .command }.map(\.title) == ["撤销"])
        #expect(edit.items.first?.target === commands)
    }

    @Test("编辑菜单里的「全选」⌘A：点了告诉网页全选（第 16 张工单），一直点得了；系统的「全选」不留着") func selectAll() throws {
        let commands = WindowCommands()
        let item = commands.selectAllItem()
        #expect(item.title == "全选" && item.keyEquivalent == "a" && item.keyEquivalentModifierMask == .command)
        #expect(item.target === commands && commands.validateMenuItem(item))
        var sent: [String] = []
        commands.send = { sent.append($0["name"] as? String ?? "?") }
        _ = commands.perform(item.action, with: item)
        #expect(sent == ["selectAll"])
        // 防：菜单栏里还留着系统的「全选」，点了选上的是整页的字而不是列表里的推文
        _ = NSApplication.shared
        let edit = try #require(MainMenu.build(commands: commands).items.first { $0.title == "编辑" }?.submenu)
        #expect(edit.items.filter { $0.keyEquivalent == "a" && $0.keyEquivalentModifierMask == .command }.map { $0.target === commands } == [true])
    }

    @Test("编辑菜单里的「在此页中搜索」⌘F、「搜索全部内容」⇧⌘F、「查找或执行操作」⌘K、「向助手提问」⌘J：点了告诉网页，一直点得了") func find() throws {
        let commands = WindowCommands()
        let items = commands.findItems()
        #expect(items.map(\.title) == ["在此页中搜索", "搜索全部内容", "查找或执行操作", "向助手提问"])
        #expect(items.map(\.keyEquivalent) == ["f", "f", "k", "j"])
        #expect(items.map(\.keyEquivalentModifierMask) == [.command, [.command, .shift], .command, .command])
        var sent: [String] = []
        commands.send = { sent.append($0["name"] as? String ?? "?") }
        for item in items {
            #expect(item.target === commands && commands.validateMenuItem(item))
            _ = commands.perform(item.action, with: item)
        }
        #expect(sent == ["find", "findAll", "commandPalette", "ask"])
        _ = NSApplication.shared
        let edit = try #require(MainMenu.build(commands: commands).items.first { $0.title == "编辑" }?.submenu)
        #expect(edit.items.suffix(4).map(\.title) == ["在此页中搜索", "搜索全部内容", "查找或执行操作", "向助手提问"])
    }

    @Test("设置里改了键（待定第 40 张）：菜单栏写的、按了管用的跟着换；没有快捷键的不写；恢复默认又是原来的") func rebinds() throws {
        let commands = WindowCommands()
        let find = commands.findItems(), undo = commands.undoItem()
        let sidebar = try item(commands, "隐藏侧栏")
        var state = BridgeMessage.MenuState()
        state.keys = ["find": "", "findAll": "ctrl+alt+KeyG", "undo": "cmd+F5", "toggleSidebar": "cmd+ArrowLeft"]
        commands.state = state
        #expect(find[0].keyEquivalent == "")
        #expect(find[1].keyEquivalent == "g" && find[1].keyEquivalentModifierMask == [.control, .option])
        #expect(undo.keyEquivalent == "\u{F708}" && undo.keyEquivalentModifierMask == .command)
        #expect(sidebar.keyEquivalent == "\u{F702}" && sidebar.keyEquivalentModifierMask == .command)
        // 没说的照默认
        #expect(find[2].keyEquivalent == "k" && find[2].keyEquivalentModifierMask == .command)
        // 防：菜单栏打开一次、别的状态变了，键又变回去
        state.back = true
        commands.state = state
        _ = commands.validateMenuItem(find[1])
        #expect(find[1].keyEquivalent == "g")
        commands.state = BridgeMessage.MenuState()
        #expect(find[0].keyEquivalent == "f" && undo.keyEquivalent == "z" && sidebar.keyEquivalentModifierMask == [.command, .option])
    }

    @Test("「设置」改成别的键：「高级设置」藏起来不露在菜单里，⌥⌘, 照样管用；改回来又是按住 ⌥ 换上") func advancedStaysHidden() {
        let commands = WindowCommands()
        let items = commands.settingsItems()
        #expect(!items[1].isHidden && items[1].isAlternate)
        var state = BridgeMessage.MenuState()
        state.keys = ["openSettings": "cmd+KeyG"]
        commands.state = state
        #expect(items[0].keyEquivalent == "g")
        #expect(items[1].isHidden && !items[1].isAlternate && items[1].allowsKeyEquivalentWhenHidden && items[1].keyEquivalent == ",")
        commands.state = BridgeMessage.MenuState()
        #expect(!items[1].isHidden && items[1].isAlternate)
    }

    @Test("键的写法换成菜单项要的：读不懂的、空的不写快捷键") func parsesKeys() {
        #expect(MenuKey("alt+cmd+KeyS") == MenuKey(key: "s", modifiers: [.option, .command]))
        #expect(MenuKey("cmd+Digit0") == MenuKey(key: "0", modifiers: .command))
        #expect(MenuKey("shift+cmd+Enter") == MenuKey(key: "\r", modifiers: [.shift, .command]))
        #expect(MenuKey("cmd+Backslash") == MenuKey(key: "\\", modifiers: .command))
        for bad in ["", "cmd", "cmd+", "hyper+KeyS", "cmd+Foo", "cmd+F21", "⌘S"] { #expect(MenuKey(bad) == nil, "\(bad)") }
        // 默认的键都读得懂（防：菜单栏少写一个快捷键）
        for (command, combo) in WindowCommands.defaults { #expect(MenuKey(combo) != nil, "\(command)") }
    }
}
