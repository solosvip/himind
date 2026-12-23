// 侧栏由网页自己画（--sidebar web）：外框不画侧栏，新原型里的侧栏照常显示、自己管点击。
// 侧栏和列表、详情一样直接画在铺满窗口的那张纸上（桥.swift 的 .himind-flat），纸底下是底板的系统玻璃（窗口.swift 的 setBase）；
// 侧栏不另铺底，靠新原型里它自己的细边和影子浮起来。

extension Bridge {
    /// 在 Bridge.script 之前注入：告诉它侧栏是网页画的——不藏网页侧栏、工具栏那一条里侧栏的按钮也让给网页、不往原生报侧栏
    static let webSidebarFlag = "window.__himindWebSidebar = true;"

    /// 三层原生玻璃时多注入的，放在 nativeLayers 之后：侧栏收起后浮出来、盖在列表上面时，糊一下底下的字
    static let webSidebar = #"""
    (() => {
      const css = document.createElement('style');
      css.id = 'himind-web-sidebar';
      css.textContent = '.win[data-peek] .sb { -webkit-backdrop-filter: blur(24px); backdrop-filter: blur(24px); }';
      document.documentElement.appendChild(css);
    })();
    """#
}
