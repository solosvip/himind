import AppKit
import LocalAPI

// 给测试用的本地口子（只听本机 127.0.0.1）：量原生部件的位置、在网页里跑脚本、改窗口大小、退出。
// 不占前台、不动鼠标键盘就能量和操作。正式版不带这个。
//   GET  /geometry   原生部件在窗口里的位置（从左上角算）+ 网页报来的侧栏面板位置
//   POST /eval       {"js": "…"} 在网页里跑，可以 await，结果按 JSON 返回
//   POST /resize     {"w": 1440, "h": 900} 改窗口内容区大小
//   POST /hittest    {"points": [[x, y], …]} 鼠标点在这些地方会交给谁（只问不点）
//   POST /base       {"kind": "vev:sidebar"} 换底板（三层原生玻璃时，种类见 窗口.swift 的 setBase）
//   POST /sidetint   {"alpha": 0.6} 侧边栏玻璃加白色染色，null 去掉（窗口.swift 的 setSideTint）
//   POST /edges      {"on": true} 侧边栏和内容板外面那圈细线开 / 关（边线.swift）
//   POST /sideveil   {"on": true} 侧边栏玻璃上照 Craft 压暗一点开 / 关（薄层.swift）
//   POST /sideglass  {"clear": true} 自己摆的侧边栏玻璃（--sidebar glass）换透明款，false 换回普通款
//   POST /views      {"x": 1104, "y": 700} 窗口里盖着这一点的所有视图（从下到上，含系统私有的），查哪一层在叠颜色
//   POST /backdrop   {"on": true} 主窗口正后面垫一张彩色测试图（衬底.swift），false 撤掉
//   POST /stage      {"on": false} 内容板整块藏起来（只看底板），true 露出来
//   POST /flat       {"on": true} 去掉内容板，列表和详情直接放在底板上（窗口.swift 的 setFlat），false 换回来
//   POST /opaque     {"on": true} 窗口当成不透明的（系统按不透明窗口画外圈的线和影子），false 换回透明的
//   GET  /shadow     系统给窗口的影子和贴边细线的设置；POST {"props": {"键": 数}} 改几项交给窗口服务，{} 换回系统的（影子.swift）
//   POST /bgalpha    {"alpha": 0.01} 窗口底色换成带这点不透明度的白，0 换回全透明；回报系统是不是改照窗口圆角形状画贴边细线（影子.swift）
//   POST /sideshadow {"opacity": 0.09, "radius": 18, "down": 0, "force": true} 后台时侧边栏投在底板上的影子，调深浅、宽窄、往下偏；force 前台也显示（薄层.swift）
//   POST /set        {"key": "titlebarAppearsTransparent", "value": 0} 直接改窗口的一项设置（数字和真假都写成数），查哪项设置造成差别
//   POST /key        让窗口成为接收键盘的那个窗口（应用已经在前台时才有用；open -g 打开、没被点过的窗口切到前台也不是）
//   POST /quit       退出

@MainActor
final class ControlPort {
    private var server: LocalServer?
    private weak var window: MainWindow?

    init(port: UInt16, window: MainWindow) {
        self.window = window
        guard let server = try? LocalServer(port: port) else { return }
        server.route("GET", "/geometry") { [weak self] _ in await self?.geometry() ?? .error("窗口没了", status: 409) }
        server.route("POST", "/eval") { [weak self] request in
            struct Body: Decodable { let js: String }
            guard let body = try? JSONDecoder().decode(Body.self, from: request.body) else { return .error("要 {\"js\": \"…\"}", status: 400) }
            return await self?.eval(body.js) ?? .error("窗口没了", status: 409)
        }
        server.route("POST", "/resize") { [weak self] request in
            struct Body: Decodable { let w: CGFloat; let h: CGFloat }
            guard let body = try? JSONDecoder().decode(Body.self, from: request.body) else { return .error("要 {\"w\": …, \"h\": …}", status: 400) }
            return await self?.resize(body.w, body.h) ?? .error("窗口没了", status: 409)
        }
        server.route("POST", "/hittest") { [weak self] request in
            struct Body: Decodable { let points: [[CGFloat]] }
            guard let body = try? JSONDecoder().decode(Body.self, from: request.body) else { return .error("要 {\"points\": [[x, y], …]}", status: 400) }
            return await self?.hitTest(body.points) ?? .error("窗口没了", status: 409)
        }
        server.route("POST", "/base") { [weak self] request in
            struct Body: Decodable { let kind: String }
            guard let body = try? JSONDecoder().decode(Body.self, from: request.body) else { return .error("要 {\"kind\": \"…\"}", status: 400) }
            return await self?.setBase(body.kind) ?? .error("窗口没了", status: 409)
        }
        server.route("POST", "/sidetint") { [weak self] request in
            struct Body: Decodable { let alpha: Double? }
            guard let body = try? JSONDecoder().decode(Body.self, from: request.body) else { return .error("要 {\"alpha\": 0.6} 或 null", status: 400) }
            return await self?.sideTint(body.alpha) ?? .error("窗口没了", status: 409)
        }
        server.route("POST", "/edges") { [weak self] request in
            struct Body: Decodable { let on: Bool }
            guard let body = try? JSONDecoder().decode(Body.self, from: request.body) else { return .error("要 {\"on\": true}", status: 400) }
            return await self?.edges(body.on) ?? .error("窗口没了", status: 409)
        }
        server.route("POST", "/sideveil") { [weak self] request in
            struct Body: Decodable { let on: Bool }
            guard let body = try? JSONDecoder().decode(Body.self, from: request.body) else { return .error("要 {\"on\": true}", status: 400) }
            return await self?.sideVeil(body.on) ?? .error("窗口没了", status: 409)
        }
        server.route("POST", "/sideglass") { [weak self] request in
            struct Body: Decodable { let clear: Bool }
            guard let body = try? JSONDecoder().decode(Body.self, from: request.body) else { return .error("要 {\"clear\": true}", status: 400) }
            return await self?.sideGlass(body.clear) ?? .error("窗口没了", status: 409)
        }
        server.route("POST", "/backdrop") { [weak self] request in
            struct Body: Decodable { let on: Bool }
            guard let body = try? JSONDecoder().decode(Body.self, from: request.body) else { return .error("要 {\"on\": true}", status: 400) }
            return await self?.backdrop(body.on) ?? .error("窗口没了", status: 409)
        }
        server.route("POST", "/views") { [weak self] request in
            struct Body: Decodable { let x: CGFloat; let y: CGFloat }
            guard let body = try? JSONDecoder().decode(Body.self, from: request.body) else { return .error("要 {\"x\": …, \"y\": …}", status: 400) }
            return await self?.views(at: NSPoint(x: body.x, y: body.y)) ?? .error("窗口没了", status: 409)
        }
        server.route("POST", "/stage") { [weak self] request in
            struct Body: Decodable { let on: Bool }
            guard let body = try? JSONDecoder().decode(Body.self, from: request.body) else { return .error("要 {\"on\": false}", status: 400) }
            await MainActor.run { self?.window?.setStageShown(body.on) }
            return .json(["stage": body.on])
        }
        server.route("POST", "/flat") { [weak self] request in
            struct Body: Decodable { let on: Bool }
            guard let body = try? JSONDecoder().decode(Body.self, from: request.body) else { return .error("要 {\"on\": true}", status: 400) }
            await MainActor.run { self?.window?.setFlat(body.on) }
            return .json(["flat": body.on])
        }
        server.route("POST", "/opaque") { [weak self] request in
            struct Body: Decodable { let on: Bool }
            guard let body = try? JSONDecoder().decode(Body.self, from: request.body) else { return .error("要 {\"on\": true}", status: 400) }
            await MainActor.run { self?.window?.isOpaque = body.on; self?.window?.invalidateShadow() }
            return .json(["opaque": body.on])
        }
        server.route("GET", "/shadow") { [weak self] _ in
            .json(await MainActor.run { self?.window?.shadowInfo() ?? [:] })
        }
        server.route("POST", "/shadow") { [weak self] request in
            struct Body: Decodable { let props: [String: Double] }
            guard let body = try? JSONDecoder().decode(Body.self, from: request.body) else { return .error("要 {\"props\": {\"键\": 数}}", status: 400) }
            let ok = await MainActor.run { self?.window?.setShadowProps(body.props) ?? false }
            return .json(["ok": ok])
        }
        server.route("POST", "/bgalpha") { [weak self] request in
            struct Body: Decodable { let alpha: Double }
            guard let body = try? JSONDecoder().decode(Body.self, from: request.body) else { return .error("要 {\"alpha\": 0.01}", status: 400) }
            let shape = await MainActor.run { self?.window?.setBackgroundAlpha(body.alpha) ?? "nil" }
            return .json(["cornerMaskShouldDefineShadow": shape])
        }
        server.route("POST", "/sideshadow") { [weak self] request in
            struct Body: Decodable { let opacity: Float?; let radius: Double?; let down: Double?; let force: Bool? }
            guard let body = try? JSONDecoder().decode(Body.self, from: request.body) else { return .error("要 {\"opacity\": 0.09, \"radius\": 18, \"down\": 0, \"force\": false}", status: 400) }
            let now = await MainActor.run { () -> [String: Double] in
                guard let s = self?.window?.sideShadow else { return [:] }
                if let v = body.opacity { s.opacity = v }
                if let v = body.radius { s.radius = v }
                if let v = body.down { s.offsetDown = v }
                if let v = body.force { s.force = v }
                return ["opacity": Double(s.opacity), "radius": s.radius, "down": s.offsetDown, "force": s.force ? 1 : 0]
            }
            return .json(now)
        }
        server.route("POST", "/set") { [weak self] request in
            struct Body: Decodable { let key: String; let value: Double }
            guard let body = try? JSONDecoder().decode(Body.self, from: request.body) else { return .error("要 {\"key\": \"titlebarAppearsTransparent\", \"value\": 0}", status: 400) }
            let now = await MainActor.run { () -> String in
                guard let w = self?.window else { return "窗口没了" }
                w.setValue(body.value, forKey: body.key)
                w.invalidateShadow()
                return String(describing: w.value(forKey: body.key) ?? "nil")
            }
            return .json([body.key: now])
        }
        server.route("POST", "/key") { [weak self] _ in
            await MainActor.run { self?.window?.makeKeyAndOrderFront(nil) }
            return .json(["isKey": await MainActor.run { self?.window?.isKeyWindow ?? false }])
        }
        server.route("POST", "/quit") { _ in
            await MainActor.run { DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) { NSApp.terminate(nil) } }
            return .json(["ok": true])
        }
        server.start()
        self.server = server
    }

    private func geometry() -> Response {
        guard let window else { return .error("窗口没了", status: 409) }
        var out = window.geometry()
        if let m = window.sidebarModel {
            out["webPanel"] = ["x": m.panel.x, "y": m.panel.y, "w": m.panel.w, "h": m.panel.h]
            out["webScope"] = m.scope ?? ""
            out["sidebarItems"] = m.items.count
        }
        out["loaded"] = window.web.loaded
        guard let data = try? JSONSerialization.data(withJSONObject: out, options: [.sortedKeys]) else { return .error("量不出来", status: 500) }
        return Response(body: data)
    }

    private func eval(_ js: String) async -> Response {
        guard let window else { return .error("窗口没了", status: 409) }
        do { return Response(body: Data(try await window.web.run(js).utf8)) }
        catch { return .error("网页里出错：\(error)", status: 500) }
    }

    /// 鼠标点在窗口这些位置（从左上角算的点），系统会把这一下交给谁：网页、原生侧栏，还是标题栏（标题栏拿到就是拖窗口）。
    /// 只问不点，不会真的点下去、也不会把窗口提到前台
    private func hitTest(_ points: [[CGFloat]]) -> Response {
        guard let window, let frameView = window.contentView?.superview else { return .error("窗口没了", status: 409) }
        let rows: [[String: Any]] = points.map { pt in
            let at = NSPoint(x: pt[0], y: window.frame.height - pt[1])
            let hit = frameView.hitTest(at)
            var chain: [String] = [], v = hit
            while let view = v, chain.count < 4 { chain.append(String(describing: type(of: view))); v = view.superview }
            // 按下去会发生什么：拖窗口、点侧栏的哪一项、交给网页，或者系统自己的部件（窗口按钮）
            let role: String
            switch hit {
            case is DragStrip: role = "拖窗口"
            case let canvas as SidebarCanvas:
                if let item = canvas.clickable(atWindowPoint: at) { role = "侧栏 \(item.kind)" }
                else { role = TitlebarBand.contains(at, of: window) ? "拖窗口" : "侧栏空白" }
            case let view? where view.isDescendant(of: window.web.webView): role = "网页"
            default: role = chain.first ?? "没有"
            }
            return ["at": pt, "role": role, "hit": chain.joined(separator: " ‹ ")]
        }
        guard let data = try? JSONSerialization.data(withJSONObject: rows, options: [.sortedKeys]) else { return .error("量不出来", status: 500) }
        return Response(body: data)
    }

    private func views(at pt: NSPoint) -> Response {
        guard let window, let root = window.contentView?.superview else { return .error("窗口没了", status: 409) }
        let at = NSPoint(x: pt.x, y: window.frame.height - pt.y)   // 从左上角算的点换成窗口坐标
        var rows: [String] = []
        func walk(_ v: NSView, _ depth: Int) {
            guard !v.isHidden, v.convert(v.bounds, to: nil).contains(at) else { return }
            var line = String(repeating: "  ", count: depth) + String(describing: type(of: v))
            if let e = v as? NSVisualEffectView { line += " 材质\(e.material.rawValue) 混合\(e.blendingMode.rawValue) 状态\(e.state.rawValue)" }
            if let l = v.layer {
                if let bg = l.backgroundColor, bg.alpha > 0 { line += " 底色\(bg.components ?? [])" }
                if l.opacity < 1 { line += " 透明度\(l.opacity)" }
                if let f = l.compositingFilter { line += " 合成\(f)" }
                if !(l.filters ?? []).isEmpty { line += " 滤镜\(l.filters!)" }
            }
            rows.append(line)
            v.subviews.forEach { walk($0, depth + 1) }
        }
        walk(root, 0)
        guard let data = try? JSONSerialization.data(withJSONObject: rows, options: []) else { return .error("量不出来", status: 500) }
        return Response(body: data)
    }

    private func backdrop(_ on: Bool) -> Response {
        guard let window else { return .error("窗口没了", status: 409) }
        if on { window.backdrop.show(behind: window) } else { window.backdrop.hide() }
        return .json(["backdrop": on])
    }

    private func edges(_ on: Bool) -> Response {
        guard let window else { return .error("窗口没了", status: 409) }
        window.setEdges(on)
        return .json(["edges": on])
    }

    private func sideGlass(_ clear: Bool) -> Response {
        guard let window else { return .error("窗口没了", status: 409) }
        return window.setSideGlassStyle(clear: clear) ? .json(["sideGlassClear": clear]) : .error("侧边栏不是自己摆的玻璃（要 --sidebar glass）", status: 404)
    }

    private func sideVeil(_ on: Bool) -> Response {
        guard let window else { return .error("窗口没了", status: 409) }
        return window.setSideVeil(on) ? .json(["sideVeil": on]) : .error("没有侧边栏", status: 404)
    }

    private func sideTint(_ alpha: Double?) -> Response {
        guard let window else { return .error("窗口没了", status: 409) }
        return window.setSideTint(alpha) ? .json(["sideTint": alpha.map { "\($0)" } ?? "无"]) : .error("没找到侧边栏的液态玻璃", status: 404)
    }

    private func setBase(_ kind: String) -> Response {
        guard let window else { return .error("窗口没了", status: 409) }
        return window.setBase(kind) ? .json(["base": kind]) : .error("不认识这种底板：\(kind)", status: 400)
    }

    private func resize(_ w: CGFloat, _ h: CGFloat) async -> Response {
        guard let window else { return .error("窗口没了", status: 409) }
        window.setContentSize(NSSize(width: w, height: h))
        try? await Task.sleep(for: .milliseconds(300))   // 等网页按新宽度排好、报来新的侧栏
        return geometry()
    }
}
