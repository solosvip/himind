import AppKit

// 验证一第 2 小步：原生窗口外框（系统窗口、侧栏、菜单）+ 网页内容（原型的列表、详情），截图和原型比对。只是实验。
// 用法：open -g /tmp/himind-验证/HiMind验证.app --args [--route '#/X'] [--sidebar web|system|glass] [--layers web|native] [--layout board] [--stage regular|clear] [--background] [--control 17863]
//   网页用应用里自带的那份原型（拼应用.sh 拷进 Contents/Resources/网页）；--web <文件夹> 改用别处的
//   --background      自动测试用：当「后台小工具」那类应用跑，启动时不会跳到前台（窗口样子不变）；
//                     窗口被别的窗口完全挡住时网页也照常画（不然动画停住，截图和检查卡住）
//   --keep-rendering  只要「挡住也照常画」，应用照常在程序坞和菜单栏里（给用户看、自己点菜单，同时能在后台截图）
//   --sidebar web     侧栏是网页自己画的（新原型里那个），原生不画侧栏，侧栏和列表、详情一样画在铺满窗口的纸上；不写就是这个（网页侧栏.swift）
//   --sidebar system  原生侧栏，用系统分栏自带的（NSSplitViewController 的侧栏，自动是液态玻璃），对照用
//   --sidebar glass   原生侧栏，自己摆的一块液态玻璃（NSGlassEffectView），位置、圆角完全照原型，对照用
//   --layers native   用系统玻璃：底板透出桌面，网页背景透明；默认去掉内容板，列表和详情直接放在底板上（docs/adr/0008，窗口.swift 的 setFlat）；
//                     不写是 web，网页自己画模拟的玻璃
//   --layout board    --layers native 时留着内容板（玻璃垫在透明网页底下）、列表垫白块，是 0004、0005 的旧排法，对照用；菜单「布局」也能切
//   --stage clear     内容板那块系统玻璃用「透明」那一种（NSGlassEffectView.Style.clear），不写是 regular
//   --base 种类       底板用哪种：craft、vev:材质名、glass、glass-clear、none（窗口.swift 的 setBase），不写是 vev:underWindowBackground；控制口 /base 能随时换
//   --control         给测试用的本地口子：量尺寸、在网页里跑脚本、改窗口大小（控制口.swift）

@main
@MainActor
enum AppMain {
    static func main() {
        let app = NSApplication.shared
        let delegate = AppDelegate()
        app.delegate = delegate
        app.setActivationPolicy(CommandLine.arguments.contains("--background") ? .accessory : .regular)
        app.run()
        withExtendedLifetime(delegate) {}
    }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private var window: MainWindow?
    private var control: ControlPort?

    func applicationDidFinishLaunching(_ notification: Notification) {
        let args = CommandLine.arguments
        func value(_ name: String) -> String? {
            guard let i = args.firstIndex(of: name), args.indices.contains(i + 1) else { return nil }
            return args[i + 1]
        }
        guard let web = value("--web") ?? Bundle.main.resourceURL?.appending(path: "网页").path else {
            FileHandle.standardError.write(Data("没找到网页：应用里没带，也没给 --web <原型文件夹>\n".utf8))
            exit(2)
        }
        NSApp.mainMenu = mainMenu()
        let window = MainWindow(webRoot: URL(fileURLWithPath: web, isDirectory: true),
                                route: value("--route") ?? "#/X",
                                sidebarStyle: SidebarStyle(rawValue: value("--sidebar") ?? "web") ?? .web,
                                layers: value("--layers") == "native" ? .native : .web,
                                stageStyle: value("--stage") == "clear" ? .clear : .regular,
                                baseKind: value("--base") ?? "vev:underWindowBackground")
        window.orderBack(nil)   // 在后台打开、放在别的窗口后面，不挡用户；截图被挡住也截得到
        if args.contains("--background") || args.contains("--keep-rendering") { window.web.keepRenderingWhenCovered() }
        self.window = window
        control = ControlPort(port: UInt16(value("--control") ?? "") ?? 17863, window: window)
        // 默认去掉内容板（docs/adr/0008）：网页里那组样式和纸要等网页加载完才加得上
        if value("--layers") == "native" && value("--layout") != "board" {
            Task { @MainActor in
                while !window.web.loaded { try? await Task.sleep(for: .milliseconds(50)) }
                window.setFlat(true)
            }
        }
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }

    // 菜单由系统提供：编辑菜单让网页里的拷贝、粘贴能用；显示菜单的「隐藏侧栏」交给网页去算放不放得下
    private func mainMenu() -> NSMenu {
        let main = NSMenu()
        func submenu(_ title: String, _ items: [NSMenuItem]) {
            let item = NSMenuItem(title: title, action: nil, keyEquivalent: "")
            let menu = NSMenu(title: title)
            items.forEach(menu.addItem)
            item.submenu = menu
            main.addItem(item)
        }
        func item(_ title: String, _ action: Selector, _ key: String, _ mods: NSEvent.ModifierFlags = .command) -> NSMenuItem {
            let i = NSMenuItem(title: title, action: action, keyEquivalent: key)
            i.keyEquivalentModifierMask = mods
            return i
        }
        submenu("HiMind验证", [item("退出 HiMind验证", #selector(NSApplication.terminate(_:)), "q")])
        submenu("编辑", [item("撤销", Selector(("undo:")), "z"), item("重做", Selector(("redo:")), "z", [.command, .shift]), .separator(),
                       item("剪切", #selector(NSText.cut(_:)), "x"), item("拷贝", #selector(NSText.copy(_:)), "c"),
                       item("粘贴", #selector(NSText.paste(_:)), "v"), item("全选", #selector(NSText.selectAll(_:)), "a")])
        submenu("显示", [item("隐藏侧栏", #selector(MainWindow.toggleSidebarFromMenu(_:)), "s", [.command, .option])])
        // 实验用：三层原生玻璃时换底板材质、换纸，用户自己切着看（实验窗口.swift 不另开文件，菜单项的动作在 MainWindow 里）
        func pick(_ title: String, _ action: Selector, _ value: String) -> NSMenuItem {
            let i = NSMenuItem(title: title, action: action, keyEquivalent: "")
            i.representedObject = value
            return i
        }
        submenu("底板", [pick("照 Craft：弹出框 + 一层白（量出来的）", #selector(MainWindow.pickBase(_:)), "craft"),
                       pick("毛玻璃：窗口底（现在用的）", #selector(MainWindow.pickBase(_:)), "vev:underWindowBackground"),
                       pick("毛玻璃：侧栏", #selector(MainWindow.pickBase(_:)), "vev:sidebar"),
                       pick("毛玻璃：全屏界面", #selector(MainWindow.pickBase(_:)), "vev:fullScreenUI"),
                       pick("毛玻璃：弹出框", #selector(MainWindow.pickBase(_:)), "vev:popover"),
                       pick("毛玻璃：菜单", #selector(MainWindow.pickBase(_:)), "vev:menu"),
                       pick("毛玻璃：HUD", #selector(MainWindow.pickBase(_:)), "vev:hudWindow"),
                       .separator(),
                       pick("液态玻璃：透明款", #selector(MainWindow.pickBase(_:)), "glass-clear"),
                       pick("液态玻璃：透明款 + 白 20%", #selector(MainWindow.pickBase(_:)), "glass-clear:0.2"),
                       pick("液态玻璃：透明款 + 白 40%", #selector(MainWindow.pickBase(_:)), "glass-clear:0.4"),
                       pick("液态玻璃：普通款", #selector(MainWindow.pickBase(_:)), "glass"),
                       pick("液态玻璃：普通款 + 白 30%", #selector(MainWindow.pickBase(_:)), "glass:0.3"),
                       pick("液态玻璃：普通款 + 白 60%", #selector(MainWindow.pickBase(_:)), "glass:0.6"),
                       .separator(),
                       pick("什么都不垫", #selector(MainWindow.pickBase(_:)), "none"),
                       .separator(),
                       item("藏起 / 露出内容板（只看底板）", #selector(MainWindow.toggleStage(_:)), ""),
                       .separator(),
                       item("窗口后面垫 / 撤掉彩色测试图", #selector(MainWindow.toggleBackdrop(_:)), "")])
        submenu("侧边栏", [pick("不染色（系统原样）", #selector(MainWindow.pickSideTint(_:)), ""),
                        pick("白 30%", #selector(MainWindow.pickSideTint(_:)), "0.3"),
                        pick("白 60%", #selector(MainWindow.pickSideTint(_:)), "0.6"), .separator(),
                        item("照 Craft 压暗一点 开 / 关", #selector(MainWindow.toggleSideVeil(_:)), "")])
        submenu("板子的边", [item("侧边栏和内容板外面的细线（照 Craft）开 / 关", #selector(MainWindow.toggleEdges(_:)), "")])
        submenu("布局", [item("去掉内容板：列表和详情直接放在底板上 开 / 关", #selector(MainWindow.toggleFlat(_:)), "")])
        submenu("纸", [pick("米灰", #selector(MainWindow.pickPaper(_:)), "米灰"),
                      pick("白", #selector(MainWindow.pickPaper(_:)), "白"),
                      pick("淡蓝", #selector(MainWindow.pickPaper(_:)), "淡蓝"),
                      pick("侧栏色", #selector(MainWindow.pickPaper(_:)), "侧栏色"),
                      pick("透明（不要纸）", #selector(MainWindow.pickPaper(_:)), "透明"), .separator()]
                     + [("35%（约等于 Craft 的底板）", "35"), ("45%", "45"), ("60%", "60"), ("75%", "75"), ("90%", "90"), ("100%（不透）", "100")]
                        .map { pick("不透明度 " + $0.0, #selector(MainWindow.pickPaperAlpha(_:)), $0.1) })
        submenu("次要字", [pick("现在的灰 #636368", #selector(MainWindow.pickTextTone(_:)), "#636368"),
                        pick("深一档 #57575C", #selector(MainWindow.pickTextTone(_:)), "#57575C"),
                        pick("深两档 #4A4A4F", #selector(MainWindow.pickTextTone(_:)), "#4A4A4F")])
        return main
    }
}
