import AppKit

// 菜单栏「显示」那几项（第 1 段第 08 张工单）：隐藏侧栏 ⌥⌘S、铺满窗口阅读 ⇧⌘↩、返回 ⌘[、前进 ⌘]；
// 还有 himind 菜单里的「设置」⌘,（第 21 张工单；按住 ⌥ 换成「高级设置」⌥⌘,，待定第 37 张），编辑菜单里的「撤销」⌘Z（第 15 张工单：网页拿去撤收藏的操作，焦点在输入框里时撤打的字）
// 和「全选」⌘A（第 16 张工单：网页拿去选上列表里的全部，焦点在输入框里时全选打的字），
// 还有「在此页中搜索」⌘F、「搜索全部内容」⇧⌘F（第 18 张工单：网页打开搜索面板）、「查找或执行操作」⌘K（第 19 张工单：网页打开 ⌘K 的框）、
// 「向助手提问」⌘J（助手第 05 张：网页把光标放进底下的框）。
// 这些事都在网页里做：点了只告诉网页（BridgeMessage.command）；怎么写、点不点得了照网页说的（BridgeMessage.MenuState）。
// 每一项是什么键照网页说的（待定第 40 张：设置「快捷键」里能改，键表在 web/src/shortcuts）；网页没说之前是 defaults 那一份。
// 「高级设置」的键是固定的。
// 快捷键网页自己先接：在网页里按下时网页先收到、接住了就不再走菜单；网页没接住的（焦点不在网页上）才走到这里。
@MainActor
final class WindowCommands: NSObject, NSMenuItemValidation {
    typealias Command = BridgeMessage.Command

    var state = BridgeMessage.MenuState() {
        didSet { if state.keys != oldValue.keys { applyKeys() } }
    }
    /// 造出来的那几项：键改了要跟着改
    private var made: [(command: Command, item: NSMenuItem)] = []
    /// 把一条消息交给网页
    var send: @MainActor ([String: Any]) -> Void = { _ in }
    /// 「文件 › 添加文件」：弹面板选几个，外框自己收（AppDelegate）
    var addFiles: @MainActor () -> Void = {}

    /// 默认的键（和网页那份键表一样，WindowCommandsTests 照网页发来的样例核对）
    static let defaults: [Command: String] = [
        .toggleSidebar: "alt+cmd+KeyS", .toggleFull: "shift+cmd+Enter", .back: "cmd+BracketLeft", .forward: "cmd+BracketRight",
        .openSettings: "cmd+Comma", .undo: "cmd+KeyZ", .selectAll: "cmd+KeyA",
        .find: "cmd+KeyF", .findAll: "shift+cmd+KeyF", .commandPalette: "cmd+KeyK", .ask: "cmd+KeyJ",
    ]
    /// 「显示」菜单从上到下（nil 是一条分隔线）。字和点不点得了在 title(for:)、validateMenuItem 里
    private static let entries: [Command?] = [.toggleSidebar, .toggleFull, nil, .back, .forward]

    /// 点了哪一项都到这里，那一项带着它是哪件事
    @objc func run(_ sender: NSMenuItem) {
        guard let command = sender.representedObject as? Command else { return }
        send(BridgeMessage.command(command))
    }

    /// 「显示」菜单里的几项，点了交给这里
    func menuItems() -> [NSMenuItem] {
        Self.entries.map { $0.map(item) ?? .separator() }
    }

    /// himind 菜单里的「设置」⌘,，和按住 ⌥ 时换上的「高级设置」⌥⌘,（系统的备选项：两项挨着、同一个键，按住 ⌥ 才显示第二项）
    func settingsItems() -> [NSMenuItem] {
        let settings = item(.openSettings), advanced = item(.openAdvanced)
        advanced.keyEquivalent = ","
        advanced.keyEquivalentModifierMask = [.command, .option]
        advanced.allowsKeyEquivalentWhenHidden = true
        pairAdvanced(settings, advanced)
        return [settings, advanced]
    }

    /// 文件菜单里的「添加文件」⌘O（电脑上的文件第 01 张）：不经网页，键是固定的
    func addFilesItem() -> NSMenuItem {
        let item = NSMenuItem(title: "添加文件", action: #selector(pickFiles(_:)), keyEquivalent: "o")
        item.target = self
        return item
    }

    @objc func pickFiles(_ sender: NSMenuItem) { addFiles() }

    /// 编辑菜单里的「撤销」⌘Z：交给网页（网页看焦点在哪：在输入框里撤打的字，不在撤上一步操作），一直点得了
    func undoItem() -> NSMenuItem { item(.undo) }

    /// 编辑菜单里的「全选」⌘A：交给网页（在输入框里全选打的字，不在选上列表里的全部），一直点得了
    func selectAllItem() -> NSMenuItem { item(.selectAll) }

    /// 编辑菜单里的「在此页中搜索」⌘F、「搜索全部内容」⇧⌘F：交给网页打开搜索面板，一直点得了（这一页没什么可搜的就搜全部）；
    /// 「查找或执行操作」⌘K：交给网页打开 ⌘K 的框，「向助手提问」⌘J：交给网页把光标放进底下的框，都一直点得了
    func findItems() -> [NSMenuItem] {
        [item(.find), item(.findAll), item(.commandPalette), item(.ask)]
    }

    private func item(_ command: Command) -> NSMenuItem {
        let item = NSMenuItem(title: title(for: command), action: #selector(run(_:)), keyEquivalent: "")
        item.representedObject = command
        item.target = self
        setKey(item, command)
        made.append((command, item))
        return item
    }

    private func setKey(_ item: NSMenuItem, _ command: Command) {
        guard let fallback = Self.defaults[command] else { return }
        let key = MenuKey(state.keys[command.rawValue] ?? fallback)
        item.keyEquivalent = key?.key ?? ""
        item.keyEquivalentModifierMask = key?.modifiers ?? []
    }

    private func applyKeys() {
        for (command, item) in made { setKey(item, command) }
        if let settings = made.last(where: { $0.command == .openSettings }), let advanced = made.last(where: { $0.command == .openAdvanced }) {
            pairAdvanced(settings.item, advanced.item)
        }
    }

    /// 系统的备选项要两项同一个键：「设置」改成别的键以后，「高级设置」藏起来（不然一直露在菜单里），⌥⌘, 照样管用
    private func pairAdvanced(_ settings: NSMenuItem, _ advanced: NSMenuItem) {
        let paired = settings.keyEquivalent == advanced.keyEquivalent && settings.keyEquivalentModifierMask == .command
        advanced.isAlternate = paired
        advanced.isHidden = !paired
    }

    /// 菜单打开、按快捷键之前系统来问：顺手把字改成现在该写的
    func validateMenuItem(_ item: NSMenuItem) -> Bool {
        guard let command = item.representedObject as? Command else { return true }
        item.title = title(for: command)
        switch command {
        case .toggleSidebar, .openSettings, .openAdvanced, .undo, .selectAll, .find, .findAll, .commandPalette, .ask: return true
        case .toggleFull: return state.canFull
        case .back: return state.back
        case .forward: return state.forward
        }
    }

    private func title(for command: Command) -> String {
        switch command {
        case .toggleSidebar: state.sidebar ? "隐藏侧栏" : "显示侧栏"
        case .toggleFull: state.full ? "恢复分栏" : "铺满窗口阅读"
        case .back: "返回"
        case .forward: "前进"
        case .openSettings: "设置"
        case .openAdvanced: "高级设置"
        case .undo: "撤销"
        case .selectAll: "全选"
        case .find: "在此页中搜索"
        case .findAll: "搜索全部内容"
        case .commandPalette: "查找或执行操作"
        case .ask: "向助手提问"
        }
    }
}
