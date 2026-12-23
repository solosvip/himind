// 注入原型网页的脚本（文档一开始就注入）：原生外框模式的样式，和把网页侧栏「画成什么样、画在哪」报给原生。
// 原生侧栏不自己排版，而是照网页算好的位置画：这样比出来的差别只剩系统材质、文字渲染这些排版以外的东西。
// 正式版不会这样做（侧栏有自己的数据和排版），这里只为了验证「原生画出来能不能和原型一模一样」。

enum Bridge {
    static let script = #"""
    (() => {
      if (window.__himind) return;
      // 页面报的错记下来：在这里跑原型自己的检查时，页面报了错也算没通过
      window.__himindErrors = [];
      addEventListener('error', e => __himindErrors.push(String(e.message || e) + (e.filename ? ` @ ${decodeURI(e.filename.split('/').pop())}:${e.lineno}:${e.colno}` : '') + (e.error && e.error.stack ? `\n${e.error.stack}` : '')));
      addEventListener('unhandledrejection', e => __himindErrors.push('Promise 出错没人接：' + String(e.reason && e.reason.message || e.reason)));
      // 网页仿的窗口按钮藏起来，原生在同样的位置摆系统的红绿灯。侧栏是原生画的时（--sidebar system / glass）网页侧栏也藏：
      // 位置还占着、排版一点不变，原生在同样的位置画真的。用全透明不用 visibility:hidden：拖一条推文经过侧栏时，
      // 网页靠 elementFromPoint 找放到哪个分类上，藏起来的就找不到了。侧栏是网页画的（网页侧栏.swift）就不藏
      const webSidebar = !!window.__himindWebSidebar;
      const css = document.createElement('style');
      css.id = 'himind-native-css';   // 跑原型自己的检查时拿掉它，网页就是原原本本的原型
      css.textContent = (webSidebar ? '' : '.sb { opacity: 0 !important; } ') + '.traffic { visibility: hidden !important; }';
      document.documentElement.appendChild(css);

      const post = (type, body) => window.webkit.messageHandlers.himind.postMessage({ type, body });
      const px = v => parseFloat(v) || 0;
      // 悬停的底色（:hover 量不出来，照 样式-外壳.css、样式-列表.css 抄过来）
      const HOVER = { 'sb-row': 'rgba(0, 0, 0, 0.045)', 'scope-row': 'rgba(0, 0, 0, 0.045)', 'sb-tog': 'rgba(0, 0, 0, 0.06)',
                      'sb-foot-btn': 'rgba(0, 0, 0, 0.05)', 'scope-sec-btn': 'rgba(118, 118, 128, 0.12)', 'sb-task': 'rgba(255, 255, 255, 0.75)' };
      // 这种字体的基线离字框顶多远：浏览器自己量的数，原生照着把字摆在同一条基线上（按字体量一次记下来）
      const ASC = {};
      function ascent(cs) {
        const key = `${cs.fontWeight} ${cs.fontSize} ${cs.fontFamily}`;
        if (key in ASC) return ASC[key];
        const box = document.createElement('div'), t = document.createTextNode('Hg'), m = document.createElement('span');
        box.style.cssText = `position:absolute;left:-9999px;top:0;white-space:nowrap;line-height:normal;font-family:${cs.fontFamily};font-size:${cs.fontSize};font-weight:${cs.fontWeight}`;
        m.style.cssText = 'display:inline-block;width:0;height:0;vertical-align:baseline';
        box.append(t, m); document.body.appendChild(box);
        const range = document.createRange(); range.selectNodeContents(t);
        const a = m.getBoundingClientRect().top - range.getBoundingClientRect().top;
        box.remove();
        return ASC[key] = a;
      }
      const ITEMS ='.sb-tog, .sb-search .field, .sb-row, .sb-sec, .scope-row, .scope-sec, .scope-sec-btn, .scope-sub, .sb-task, .sb-foot, .sb-foot-btn';
      const CLICK = /^(sb-tog|field|sb-row|scope-row|scope-sec-btn|sb-task|sb-foot-btn)$/;

      // 一棵元素树 → 原生能直接画的几样东西：底色块、字、图标、图片。坐标相对侧栏面板左上角
      function paint(el, o, out) {
        const cs = getComputedStyle(el);
        if (cs.display === 'none' || el.hidden) return;
        const r = el.getBoundingClientRect(), f = { x: r.left - o.left, y: r.top - o.top, w: r.width, h: r.height };
        if (el instanceof SVGSVGElement) {
          let svg = el.outerHTML.replaceAll('currentColor', 'black');
          if (!svg.includes('xmlns=')) svg = svg.replace('<svg', '<svg xmlns="http://www.w3.org/2000/svg"');
          out.push({ t: 'icon', frame: f, svg, color: cs.color, opacity: px(cs.opacity) });
          return;
        }
        if (el.tagName === 'IMG') { out.push({ t: 'image', frame: f, src: el.currentSrc || el.src, radius: px(cs.borderTopLeftRadius) }); return; }
        const bg = cs.backgroundColor, grad = cs.backgroundImage.startsWith('linear-gradient') ? cs.backgroundImage : null;
        const filled = grad || !/^rgba\(.*,\s*0\)$|^transparent$/.test(bg);
        const ring = cs.boxShadow !== 'none' ? cs.boxShadow : null;
        if (filled || ring) out.push({ t: 'box', frame: f, fill: filled ? bg : null, gradient: grad, ring, radius: px(cs.borderTopLeftRadius) });
        for (const n of el.childNodes) {
          // 自己也是一项的（底部那块里的任务框、设置按钮，分类标题里的「＋」）各画各的，不画进上一层——画两遍字会显得发粗
          if (n.nodeType === 1) { if (n.matches && n.matches(ITEMS)) continue; paint(n, o, out); continue; }
          if (n.nodeType !== 3 || !n.textContent.trim()) continue;
          const range = document.createRange(); range.selectNodeContents(n);
          const tr = range.getBoundingClientRect();
          const clip = el.getBoundingClientRect();
          out.push({ t: 'text', text: n.textContent, frame: { x: tr.left - o.left, y: tr.top - o.top, w: tr.width, h: tr.height },
            baseline: tr.top - o.top + ascent(cs), clipRight: clip.right - o.left - px(cs.paddingRight), size: px(cs.fontSize), weight: parseInt(cs.fontWeight) || 400,
            color: cs.color, tabular: cs.fontVariantNumeric.includes('tabular'), ellipsis: cs.textOverflow === 'ellipsis',
            kern: px(cs.letterSpacing), opacity: px(cs.opacity) || 1 });
        }
      }

      function sidebar() {
        const sb = document.querySelector('.sb'), win = document.querySelector('.win');
        if (!sb || !win) return null;
        const o = sb.getBoundingClientRect(), items = [];
        let n = 0;
        sb.querySelectorAll(ITEMS).forEach(el => {
          if (el.closest('[hidden]') || getComputedStyle(el).display === 'none') return;
          const r = el.getBoundingClientRect(); if (!r.width || !r.height) return;
          // 分类、作者那一段在网页里是能滚的一块：滚出这块的不画，露一半的只画露出来的那截
          const sc = el.closest('.scope-list'), c = sc && sc.getBoundingClientRect();
          if (c && (r.bottom <= c.top || r.top >= c.bottom)) return;
          const cls = el.classList[0], id = 'n' + (n++);
          if (el.dataset.nativeId !== id) el.dataset.nativeId = id;   // 一样就不写：写了又触发 MutationObserver，没完没了
          const parts = []; paint(el, o, parts);
          items.push({ id, kind: cls, frame: { x: r.left - o.left, y: r.top - o.top, w: r.width, h: r.height },
            radius: px(getComputedStyle(el).borderTopLeftRadius), hover: HOVER[cls] || null, click: CLICK.test(cls), title: el.title || '', parts,
            clip: c ? { x: c.left - o.left, y: c.top - o.top, w: c.width, h: c.height } : null });
        });
        return { panel: { x: o.left, y: o.top, w: o.width, h: o.height }, scope: win.dataset.scope, peek: win.dataset.peek || null, items };
      }

      let queued = false, last = '';
      function report() {
        if (queued) return; queued = true;
        requestAnimationFrame(() => {
          queued = false;
          const s = sidebar(); if (!s) return;
          const text = JSON.stringify(s); if (text === last) return; last = text;
          post('sidebar', s);
        });
      }
      // 窗口最上面那一条（工具栏，--toolbar-h 高）里能点的东西报给原生：这些地方让给网页，其余空白处按住拖窗口（拖窗口.swift）
      const CONTROLS = 'button, input, select, textarea, a[href], [role="button"], [contenteditable="true"], [contenteditable=""]';
      let band = 0;
      function controls() {
        // 新原型把 --toolbar-h 写在 .win 上（旧原型写在根上）：从根上读是 0，一个按钮都报不上来，整条都成了拖窗口的地方
        band = px(getComputedStyle(document.querySelector('.win') || document.documentElement).getPropertyValue('--toolbar-h'));
        const out = [];
        document.querySelectorAll(CONTROLS).forEach(el => {
          if (el.closest(webSidebar ? '.traffic' : '.sb, .traffic')) return;   // 原生画的（窗口按钮，原生侧栏）原生自己管
          const r = el.getBoundingClientRect(), cs = getComputedStyle(el);
          if (!r.width || !r.height || r.top >= band || cs.visibility === 'hidden' || cs.pointerEvents === 'none') return;
          out.push({ x: r.left, y: r.top, w: r.width, h: r.height });
        });
        return out;
      }
      let cQueued = false, cLast = '';
      function reportControls() {
        if (cQueued) return; cQueued = true;
        requestAnimationFrame(() => {
          cQueued = false;
          const c = controls(), text = JSON.stringify(c); if (text === cLast) return; cLast = text;
          post('controls', c);
        });
      }

      // 内容板在窗口里的位置和圆角：原生在网页底下同样的位置垫一块系统玻璃（--layers native）
      // 网页里那组仿的窗口按钮（藏着）第一颗的圆心：原生把系统的红绿灯挪到这里，和工具栏那一行对齐
      function stage() {
        const el = document.querySelector('.stage'); if (!el) return null;
        const r = el.getBoundingClientRect(), dot = document.querySelector('.win > .traffic i');
        const d = dot && dot.getBoundingClientRect();
        return { x: r.left, y: r.top, w: r.width, h: r.height, radius: px(getComputedStyle(el).borderTopLeftRadius),
                 traffic: d ? { x: d.left + d.width / 2, y: d.top + d.height / 2 } : null };
      }
      let sQueued = false, sLast = '';
      function reportStage() {
        if (sQueued) return; sQueued = true;
        requestAnimationFrame(() => {
          sQueued = false;
          const s = stage(), text = JSON.stringify(s); if (!s || text === sLast) return; sLast = text;
          post('stage', s);
        });
      }

      window.__himind = {
        click(id) { const el = document.querySelector(`[data-native-id="${id}"]`); if (el) el.click(); return !!el; },
        scroll(dy) { const sc = document.querySelector('.sb .scope-list'); if (sc) sc.scrollTop += dy; },
        // 窗口在不在前台由原生说了算（三层原生玻璃时 document.hasFocus 换成读这个，见 nativeLayers）
        setActive(on) { window.__himindActive = on; if (window.SH && SH.setActive) SH.setActive(); return on; },
        sidebar, controls, stage,
      };
      // 只盯侧栏和窗口的收起、浮出状态：列表滚动时大量改动 DOM，不该每帧都重报一遍侧栏
      const start = () => {
        const sb = document.querySelector('.sb'), win = document.querySelector('.win');
        if (!sb || !win) return setTimeout(start, 50);
        if (!webSidebar) {   // 网页自己画侧栏时原生用不着侧栏的样子
          new MutationObserver(report).observe(sb, { subtree: true, childList: true, attributes: true, characterData: true });
          new MutationObserver(report).observe(win, { attributes: true, attributeFilter: ['data-scope', 'data-peek'] });
          sb.addEventListener('scroll', report, true);   // 滚动不改 DOM，另外听
          addEventListener('resize', report);
          report();
        }
        // 工具栏按钮的位置：布局一换（侧栏收起、详情打开）、动画走完、窗口变大小、换页面、鼠标挪到最上面那一条附近时重新量
        new MutationObserver(reportControls).observe(win, { attributes: true });
        for (const type of ['resize', 'hashchange']) addEventListener(type, reportControls);
        for (const type of ['transitionend', 'animationend']) addEventListener(type, reportControls, true);
        addEventListener('mousemove', e => { if (e.clientY < band + 24) reportControls(); }, { passive: true });
        reportControls();
        // 内容板的位置：侧栏收起、浮出、窗口变大小时会变
        new MutationObserver(reportStage).observe(win, { attributes: true });
        addEventListener('resize', reportStage);
        for (const type of ['transitionend', 'animationend']) addEventListener(type, reportStage, true);
        reportStage();
      };
      if (document.readyState === 'loading') document.addEventListener('DOMContentLoaded', () => setTimeout(start, 0)); else start();
    })();
    """#

    /// 三层原生玻璃（--layers native）时多注入的：把新原型模拟的桌面和三层玻璃都换成透明，网页只画纸、白块和字，
    /// 纸透的地方露出底下的系统玻璃。新原型的文件一个字不改，只在这里用 !important 盖掉令牌
    static let nativeLayers = #"""
    (() => {
      window.__himindActive = false;
      Document.prototype.hasFocus = function () { return !!window.__himindActive; };
      // 顺滑曲线的圆角（系统和 Craft 大于 6 点的圆角都是这种，比正圆起弯早、过渡匀）：WebKit 还不认 corner-shape，
      // 画一张这种圆角的方块当九宫格遮罩，四个角原样、四条边拉长。点是系统圆角路径（SwiftUI .continuous）量出来的，以半径为 1
      const sq = r => {
        const P = [[0, 1.52866], [0, 1.08849], [0, 0.86841], [0.07491, 0.63149], [0.16906, 0.37282], [0.37282, 0.16906],
                   [0.63149, 0.07491], [0.86841, 0], [1.08849, 0], [1.52866, 0]].map(([x, y]) => [x * r, y * r]);
        const s = Math.ceil(1.52866 * r), n = 2 * s + 2;
        // 同一组点（从左边起弯、到顶边收）转到四个角上，顺时针：右上、右下、左下、左上
        const turns = [([x, y]) => [n - y, x], ([x, y]) => [n - x, n - y], ([x, y]) => [y, n - x], ([x, y]) => [x, y]];
        const f = p => p.map(v => +v.toFixed(3)).join(' ');
        let d = 'M' + f(P[9]);
        for (const t of turns) {
          const q = P.map(t);
          d += 'L' + f(q[0]) + 'C' + f(q[1]) + ' ' + f(q[2]) + ' ' + f(q[3]) + 'C' + f(q[4]) + ' ' + f(q[5]) + ' ' + f(q[6]) + 'C' + f(q[7]) + ' ' + f(q[8]) + ' ' + f(q[9]);
        }
        const svg = `<svg xmlns='http://www.w3.org/2000/svg' width='${n}' height='${n}'><path d='${d}Z'/></svg>`;
        return `url("data:image/svg+xml,${encodeURIComponent(svg)}") ${s} / ${s}px stretch`;
      };
      const css = document.createElement('style');
      css.id = 'himind-native-layers';
      css.textContent = `
        html, body { background: transparent !important; }
        html, body, .win {
          --wallpaper: linear-gradient(transparent, transparent) !important;
          --glass-lum: transparent !important; --glass-base: transparent !important;
          --glass-side: transparent !important; --glass-content: transparent !important;
        }
        .win { background: none !important; }
        .stage { box-shadow: none !important; }
        /* 圆角一层套一层都同心：窗口 26（macOS 26 带工具栏的窗口，实测）→ 玻璃板离窗口边 8，是 18 → 白块离玻璃板边 8，是 10 */
        html { --r-panel: 18px !important; --r-block: 10px !important; }
        /* 详情盖住列表时只剩底板和内容板两层：详情直接铺满内容板（原型里缩进 8、另铺一块和内容板一样的底，真玻璃底下画不出那块底），
           盖住的列表和压暗的那层藏起来，纸透的时候也透不出来 */
        .win[data-detail="overlay"] .detail-pane { top: 0 !important; right: 0 !important; bottom: 0 !important; left: 0 !important; }
        .win[data-detail="overlay"] .detail-pane .scroller { box-shadow: none !important; border-radius: var(--r-panel) !important; }
        .win[data-detail="overlay"] .list-pane, .win[data-detail="overlay"] .list-scroll, .win[data-detail="overlay"] .scrim { visibility: hidden !important; }
        /* 圆角都换成顺滑曲线（sq 上面）。内容板只剪它的纸：纸挪到底下垫的一层上，板子里冒出去的菜单、浮层不被剪掉 */
        .stage { background: none !important; isolation: isolate; }
        .stage::before { content: ""; position: absolute; inset: 0; z-index: -1; pointer-events: none;
          background: var(--paper-layer, linear-gradient(transparent, transparent)); background-attachment: fixed; -webkit-mask-box-image: ${sq(18)}; }
        .win[data-detail="overlay"] .detail-pane .scroller { -webkit-mask-box-image: ${sq(18)}; }
        .scroller, .scrim, .tw-media, .xd-frame, .vd-player, .rd-cover { -webkit-mask-box-image: ${sq(10)}; }
        /* 遮罩连白块自己的影子一起剪掉：影子改画在一样大的外层上 */
        .list-pane > .scroller { box-shadow: none !important; }
        .list-pane { border-radius: var(--r-block); box-shadow: var(--sh-block); }
        /* 实验用：内容板藏起来，只看底板（窗口.swift 的 setStageShown） */
        .himind-no-stage .stage { visibility: hidden !important; }
        /* 实验用：去掉内容板（窗口.swift 的 setFlat）。纸铺满整个窗口，就是底板的颜色；列表、详情都不垫块，直接写在纸上，中间一条细线。
           内容板那块地方往上、往右、往下伸到窗口边，内容一直滚到窗口顶和底（不然滚上去的图片在离顶 16 点处一刀切齐，露出一道硬边）；
           工具栏、滚动区顶上让出的那段、毛玻璃那一条都往下挪 --flat-top，工具栏那一行还在原来的高度、和红绿灯对齐 */
        .himind-flat .win { --flat-top: calc(var(--win-inset) + var(--stage-top));
          background: var(--paper-layer, linear-gradient(transparent, transparent)) !important; background-attachment: fixed !important; }
        .himind-flat .stage::before { background: none; }
        .himind-flat .stage { margin: calc(-1 * var(--win-inset)) calc(-1 * var(--win-inset)) calc(-1 * var(--win-inset)) 0; padding: 0 0 0 var(--block-inset); }
        .himind-flat .tb { top: var(--flat-top); }
        .himind-flat .scroller { padding-top: calc(var(--toolbar-h) + var(--flat-top)); }
        .himind-flat .list-scroll { scroll-padding-top: calc(var(--toolbar-h) + var(--list-top) + var(--flat-top)); }
        .himind-flat .edge { height: calc(var(--tb-band) + var(--sp-16) + var(--flat-top)); }
        .himind-flat .list-pane { box-shadow: none; border-radius: 0; --c-text-2: var(--c-text-2-glass); }
        .himind-flat .scroller { -webkit-mask-box-image: none !important; border-radius: 0 !important; }
        .himind-flat .list-pane > .scroller { background: none; }
        .himind-flat .list-pane > .edge { background: none; border-radius: 0; }
        .himind-flat .list-pane > .edge::before { content: ""; position: absolute; inset: 0; background: var(--paper-layer); background-attachment: fixed; opacity: var(--bar-mix); }
        .himind-flat .win[data-detail="overlay"] .detail-scroll { background: none !important; }
        .himind-flat .divider::before { content: ""; position: absolute; top: 0; bottom: 0; left: calc(50% - .25px); width: .5px; background: var(--c-hairline); }`;
      document.documentElement.appendChild(css);
    })();
    """#
}
