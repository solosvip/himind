import AppKit

// 实验用：读、改系统给窗口画的影子和贴着窗口边的那圈细线。
// 这圈细线和影子是窗口服务画的，设置项是系统私有的（键名形如 com.apple.WindowShadowRimRadiusActive），
// 系统窗口自己按 shadowParameters 交给窗口服务；这里只为量清楚 Craft 和我们差在哪，正式版用不用这种办法另议。

private typealias SetShadowProperties = @convention(c) (UInt32, CFDictionary) -> Void
private let setShadowProperties: SetShadowProperties? = {
    guard let sky = dlopen("/System/Library/PrivateFrameworks/SkyLight.framework/SkyLight", RTLD_NOW),
          let p = dlsym(sky, "SLSWindowSetShadowProperties") else { return nil }
    return unsafeBitCast(p, to: SetShadowProperties.self)
}()

extension MainWindow {
    /// 系统现在给这个窗口的影子设置（都是读出来原样转成文字）
    func shadowInfo() -> [String: String] {
        var out: [String: String] = [:]
        for key in ["shadowParameters", "shadowOptions", "shadowStyle", "_shadowRadius", "_shadowOffset",
                    "_cornerMaskShouldDefineShadow", "_contentHasShadow", "allowsInteriorShadow", "hasShadow", "isOpaque"] {
            out[key] = String(describing: value(forKey: key) ?? "nil")
        }
        return out
    }

    /// 窗口底色换成带一点不透明度的白（0 是全透明，我们现在用的）。系统按底色透不透明决定贴边细线
    /// 照「窗口的圆角形状」画还是照「内容的样子」画（AppKit 里叫 _cornerMaskShouldDefineShadow），量这个差别用
    func setBackgroundAlpha(_ alpha: Double) -> String {
        backgroundColor = alpha == 0 ? .clear : NSColor(white: 1, alpha: alpha)
        invalidateShadow()
        return String(describing: value(forKey: "_cornerMaskShouldDefineShadow") ?? "nil")
    }

    /// 在系统原来的设置上改几项，直接交给窗口服务；props 为空就把系统原来的整套重新交一遍
    /// （只叫系统重画影子不行：实测它不会再交一遍设置，改过的值一直留着）
    func setShadowProps(_ props: [String: Double]) -> Bool {
        guard let set = setShadowProperties else { return false }
        var dict = (value(forKey: "shadowParameters") as? [String: Any]) ?? [:]
        // 开关类的项系统给的是真/假，原样换成真/假再交；交成数字窗口服务整套不认，影子全没了（实测）
        for (k, v) in props {
            if let old = dict[k], CFGetTypeID(old as CFTypeRef) == CFBooleanGetTypeID() { dict[k] = v != 0 } else { dict[k] = v }
        }
        set(UInt32(windowNumber), dict as CFDictionary)
        return true
    }
}
