/* PROTOTYPE — 浮层：菜单（自己画的，照 Craft）、小面板、弹出窗口（Mac 的 sheet）、右下角的提示条、确认框。
   同一时间只开一个浮层；点外面、按 Esc、窗口大小变了都关。挂在 HM 上，用法和以前一样：HM.menu / popover / sheet / toast / confirm / closeFloat */
(function () {
  const { h, put, cssPx } = window.HM;
  // —— 浮层的公共收尾：点外面、按 Esc、窗口大小变了都关；同一时间只开一个。
  //    has：哪些地方算「里面」（菜单的下一级另外挂在 body 上，也算里面）；onKey 返回 true 表示这个键它自己处理了
  let open = null, uid = 0;
  const fadeOut = el => { el.style.pointerEvents = 'none'; const gone = () => el.remove(); MO.animate(el, [{ opacity: 1 }, { opacity: 0 }], { d: 'fast', ease: 'out', fill: 'forwards' }).finished.then(gone, gone); };
  function float(el, anchorEl, onClose) {
    closeFloat();
    document.body.append(el);
    const close = (instant) => {
      if (open !== api) return; open = null;
      document.removeEventListener('mousedown', out, true); document.removeEventListener('keydown', key, true); removeEventListener('resize', shut);
      api.onClose && api.onClose(instant);
      instant ? el.remove() : fadeOut(el);
      onClose && onClose();
    };
    const out = e => { if (!(api.has ? api.has(e.target) : el.contains(e.target)) && !(anchorEl && anchorEl.contains && anchorEl.contains(e.target))) close(); };
    const key = e => { if (api.onKey && api.onKey(e)) return; if (e.key === 'Escape') { e.stopPropagation(); close(); } };
    const shut = () => close(true);
    // 等这一下点击、按键过去再开始听，免得打开它的那一下就把它关了
    setTimeout(() => { if (open !== api) return; document.addEventListener('mousedown', out, true); document.addEventListener('keydown', key, true); addEventListener('resize', shut); });
    const api = { el, close, anchor: anchorEl };
    open = api;
    return api;
  }
  const closeFloat = () => open && open.close(true);

  function place(el, at, { align = 'start', gap = 6 } = {}) {
    const w = el.offsetWidth, ht = el.offsetHeight;
    let x, y, ox = 'left', oy = 'top';
    if (at.nodeType) {
      const r = at.getBoundingClientRect();
      x = align === 'end' ? r.right - w : align === 'center' ? r.left + r.width / 2 - w / 2 : r.left;
      y = r.bottom + gap;
      if (y + ht > innerHeight - 8) { y = r.top - ht - gap; oy = 'bottom'; }
      if (align !== 'start') ox = align === 'end' ? 'right' : 'center';
    } else {
      x = at.x; y = at.y;
      if (x + w > innerWidth - 8) { x = at.x - w; ox = 'right'; }
      if (y + ht > innerHeight - 8) { y = Math.max(8, at.y - ht); oy = 'bottom'; }
    }
    el.style.left = Math.max(8, Math.min(x, innerWidth - w - 8)) + 'px';
    el.style.top = Math.max(8, Math.min(y, innerHeight - ht - 8)) + 'px';
    el.style.transformOrigin = `${oy} ${ox}`;
  }

  // 出现：从贴着锚点的那一角轻轻放大、淡入（transform-origin 由摆放的地方定）
  const pop = el => MO.animate(el, [{ opacity: 0, transform: 'scale(.98)' }, { opacity: 1, transform: 'none' }], { d: 'fast', ease: 'out' });
  // 点 p 在不在三角 [a, b, c] 里（往下一级斜着走的那块地方）
  const side = (p, a, b) => (p[0] - b[0]) * (a[1] - b[1]) - (a[0] - b[0]) * (p[1] - b[1]);
  const inTri = (p, [a, b, c]) => { const s = [side(p, a, b), side(p, b, c), side(p, c, a)]; return !(s.some(v => v < 0) && s.some(v => v > 0)); };

  // —— 菜单：自己画的（照 Craft），不用系统菜单。at 是元素（贴着它下方展开）或 {x, y}（右键菜单）。
  //    items = [{ label, icon, checked, shortcut, danger, disabled, onClick, sep, head, sub, value, subWidth }]
  //    sub 是下一级的 items：「N 选一」的放进下一级，value 写现在选的是哪个（名字下面小一号的灰字），不用点开就知道
  //    键盘：↑↓ 移动（跳过分隔线、小标题、灰掉的），↩ 或空格执行，→ 打开下一级、← 收回，Esc 一层层关，打字母跳到这个字开头的项
  const SUB_OPEN = 200, GRACE = 300;   // 停多久打开下一级；往下一级斜着走时，这么久之内路过别的项不算数
  function menu(at, items, { width = 230, align = 'start', onClose } = {}) {
    const anchor = at.nodeType ? at : null;
    if (anchor && open && open.menu && open.anchor === anchor) { closeFloat(); return null; }   // 再点一下打开它的按钮是收起
    const was = document.activeElement, levels = [];
    let active = null, grace = null, typed = '', typedAt = 0;

    // 一层：根菜单和每个下一级各是一块。rows 是能停的项（不含分隔线、小标题、灰掉的），cur 是高亮的那一项
    function level(list, w, parent, trigger) {
      list = list.filter(Boolean);
      const anyCheck = list.some(i => i.checked != null);
      const L = { el: h('div', { class: 'menu', role: 'menu', tabindex: -1, style: w ? { width: w + 'px' } : null }), rows: [], cur: -1, parent, trigger, sub: null, t: 0 };
      put(L.el, list.map(it => {
        if (it.sep) return h('div', { class: 'menu-sep', role: 'separator' });
        if (it.head) return h('div', { class: 'menu-head' + (anyCheck ? ' indent' : ''), role: 'presentation' }, it.head);
        const b = row(it, anyCheck, L);
        if (!it.disabled) L.rows.push(b);
        return b;
      }));
      // 鼠标离开这一块就不高亮了；下一级开着时留着，那是回来的路
      L.el.addEventListener('pointerleave', () => { clearTimeout(L.t); L.t = 0; if (!L.sub) hi(L, -1); });
      levels.push(L);
      return L;
    }
    function row(it, anyCheck, L) {
      const ck = it.checked != null;
      const b = h('button', { class: 'menu-item' + (it.danger ? ' danger' : '') + (it.value != null ? ' has-value' : ''), id: 'mi' + (++uid), tabindex: -1, disabled: it.disabled,
          role: ck ? 'menuitemcheckbox' : 'menuitem', 'aria-checked': ck ? String(!!it.checked) : null, 'aria-haspopup': it.sub ? 'menu' : null, 'aria-expanded': it.sub ? 'false' : null,
          onpointermove: e => hover(L, b, e), onclick: e => { e.stopPropagation(); run(L, b, e); } },
        anyCheck ? h('span', { class: 'menu-check' }, it.checked ? icon('check', 'md') : null) : null,
        it.icon ? icon(it.icon, 'md') : null,
        h('span', { class: 'menu-label' }, h('span', {}, it.label), it.value != null ? h('span', { class: 'menu-value' }, it.value) : null),
        it.shortcut ? h('span', { class: 'menu-key' }, it.shortcut) : null,
        it.sub ? h('span', { class: 'menu-sub-ic' }, icon('chevronR', 'sm')) : null);
      if (it.sub) b.addEventListener('pointerleave', e => aim(L, b, e));
      b._it = it;
      return b;
    }
    // 高亮第 i 项（-1 是都不亮）；读屏软件靠 aria-activedescendant 知道现在在哪一项
    function hi(L, i) {
      L.cur = i;
      L.rows.forEach((r, k) => r.classList.toggle('hi', k === i));
      const b = L.rows[i];
      if (b) { L.el.setAttribute('aria-activedescendant', b.id); b.scrollIntoView({ block: 'nearest' }); } else L.el.removeAttribute('aria-activedescendant');
    }
    const focusOn = L => { active = L; L.el.focus({ preventScroll: true }); };

    // 鼠标停在一项上：高亮它，有下一级的停一会儿再打开；正往开着的下一级斜着走、路过别的项时（在三角里），先不换
    function hover(L, b, e) {
      if (grace && grace.L === L && performance.now() < grace.until && inTri([e.clientX, e.clientY], grace.tri)) {
        clearTimeout(grace.t); grace.t = setTimeout(() => { if (b.matches(':hover')) pick(L, b); }, grace.until - performance.now());
        return;
      }
      pick(L, b);
    }
    function pick(L, b) {
      if (grace) { clearTimeout(grace.t); grace = null; }
      if (active !== L) focusOn(L);
      if (L.rows[L.cur] !== b) {
        hi(L, L.rows.indexOf(b));
        clearTimeout(L.t); L.t = 0;
        if (L.sub && L.sub.trigger !== b) closeSub(L);
      }
      if (b._it.sub && !b.disabled && !L.sub && !L.t) L.t = setTimeout(() => openSub(L, b), SUB_OPEN);
    }
    // 从有下一级的项出来时记下三角：出发点 → 下一级靠这边的上下两角。之后一小会儿鼠标在三角里，就是在往下一级走
    function aim(L, b, e) {
      const s = L.sub;
      if (!s || s.trigger !== b) return;
      const r = s.el.getBoundingClientRect(), x = s.flip ? r.right : r.left;
      grace = { L, until: performance.now() + GRACE, tri: [[e.clientX + (s.flip ? 4 : -4), e.clientY], [x, r.top], [x, r.bottom]] };
    }

    // 打开 b 的下一级；key：用键盘打开的，高亮跳进去第一项
    function openSub(L, b, key) {
      clearTimeout(L.t); L.t = 0;
      if (!L.sub || L.sub.trigger !== b) {
        closeSub(L);
        const s = L.sub = level(b._it.sub, b._it.subWidth, L, b);
        document.body.append(s.el);
        placeSub(s, b, L);
        b.classList.add('open'); b.setAttribute('aria-expanded', 'true');
        pop(s.el);
      }
      if (key) { focusOn(L.sub); hi(L.sub, 0); }
    }
    function closeSub(L) {
      const s = L.sub;
      if (!s) return;
      closeSub(s);
      L.sub = null; levels.splice(levels.indexOf(s), 1);
      s.trigger.classList.remove('open'); s.trigger.setAttribute('aria-expanded', 'false');
      fadeOut(s.el);
      if (active === s) focusOn(L);
    }
    // 下一级贴着这一项的右边出来（和上一级叠一点点，像 Mac 的菜单），第一项和这一项对齐；右边放不下就翻到左边，上下不出窗口
    function placeSub(s, b, L) {
      const el = s.el, w = el.offsetWidth, ht = el.offsetHeight, p = L.el.getBoundingClientRect(), M = 8, lap = cssPx('--sp-4');
      let x = p.right - lap;
      if (x + w > innerWidth - M) { x = p.left - w + lap; s.flip = true; }
      el.style.left = Math.max(M, x) + 'px';
      el.style.top = Math.max(M, Math.min(b.getBoundingClientRect().top - cssPx('padding-top', el), innerHeight - ht - M)) + 'px';
      el.style.transformOrigin = s.flip ? 'top right' : 'top left';
    }

    // 执行：有下一级的只是打开它；别的先关菜单（焦点回到锚点），再做事
    function run(L, b, e, key) {
      const it = b._it;
      if (it.disabled) return;
      if (it.sub) return openSub(L, b, key);
      f.close();
      it.onClick && it.onClick(e);
    }
    function step(L, d, to) {
      const n = L.rows.length;
      if (!n) return;
      const i = to != null ? to : L.cur < 0 ? (d > 0 ? 0 : n - 1) : (L.cur + d + n) % n;
      hi(L, i);
      if (L.sub && L.sub.trigger !== L.rows[i]) closeSub(L);
    }
    // 打字跳到这个字开头的项；连着快打几个字母，就按这几个字母找
    function jump(L, ch) {
      const now = performance.now();
      typed = (now - typedAt < 800 ? typed : '') + ch.toLowerCase(); typedAt = now;
      const n = L.rows.length, from = typed.length > 1 ? Math.max(L.cur, 0) : L.cur + 1;
      for (let k = 0; k < n; k++) { const i = (from + k) % n; if (String(L.rows[i]._it.label).toLowerCase().startsWith(typed)) return step(L, 0, i); }
    }

    const root = level(items, width, null, null);
    const f = float(root.el, anchor, onClose);
    f.menu = true;
    f.has = t => levels.some(l => l.el.contains(t));
    // 菜单开着时键盘都归它，别的快捷键不算；最外一层按 Esc 交给浮层关掉
    f.onKey = e => {
      const L = active || root, k = e.key, b = L.rows[L.cur];
      if (k === 'Escape' && !L.parent && !L.sub) return false;
      e.preventDefault(); e.stopPropagation();
      if (k === 'ArrowDown' || k === 'ArrowUp') step(L, k === 'ArrowDown' ? 1 : -1);
      else if (k === 'Home' || k === 'End') step(L, 0, k === 'Home' ? 0 : L.rows.length - 1);
      else if (k === 'ArrowRight') { if (b && b._it.sub) openSub(L, b, true); }
      else if (k === 'Escape' && L.sub) closeSub(L);   // 鼠标停出来的下一级还开着：先收它
      else if ((k === 'ArrowLeft' || k === 'Escape') && L.parent) { const P = L.parent, t = L.trigger; closeSub(P); focusOn(P); hi(P, P.rows.indexOf(t)); }
      else if (k === 'Enter' || k === ' ') { if (b) run(L, b, e, true); }
      else if (k.length === 1 && !e.metaKey && !e.ctrlKey && !e.altKey) jump(L, k);
      return true;
    };
    // 关的时候下一级跟着收；焦点还在菜单里的，还给打开它的按钮（右键菜单还给原来有焦点的地方）
    f.onClose = instant => {
      const inside = levels.some(l => l.el.contains(document.activeElement)), to = anchor && anchor.isConnected ? anchor : was;
      if (grace) clearTimeout(grace.t);
      levels.forEach(l => clearTimeout(l.t));
      levels.slice(1).forEach(l => instant ? l.el.remove() : fadeOut(l.el));
      if (anchor) anchor.setAttribute('aria-expanded', 'false');
      if (inside && to && to !== document.body && to.focus) to.focus({ preventScroll: true });
    };
    if (anchor) { anchor.setAttribute('aria-haspopup', 'menu'); anchor.setAttribute('aria-expanded', 'true'); }
    place(root.el, at, { align });
    pop(root.el);
    focusOn(root);
    return f;
  }

  // 浮出的小面板（选择分类、作者名片、目录）：玻璃质感，点外面关闭
  function popover(at, content, { width = 260, align = 'start', cls = '' } = {}) {
    const el = h('div', { class: 'popover ' + cls, style: { width: width + 'px' } }, content);
    const f = float(el, at.nodeType ? at : null);
    place(el, at, { align, gap: 8 });
    el.animate && el.animate([{ opacity: 0, transform: 'scale(.96)' }, { opacity: 1, transform: 'none' }], { duration: 160, easing: 'cubic-bezier(.34,1.25,.6,1)' });
    return f;
  }

  // 弹出窗口：照 Mac 的 sheet，从窗口顶部滑下来，背后压暗；没有右上角的叉，用按钮或 Esc 关。
  //    键盘和 Mac 一样：一打开焦点就在窗口里；↩ 是右下角的蓝色按钮（输入框里的回车归输入框自己），Tab 只在窗口里面转，关掉后焦点回到原处。
  //    height：几步换着显示的（进知识库）给一个固定高度，换步时窗口不忽高忽低、按钮不跳
  function sheet(content, { width = 640, height, onClose } = {}) {
    closeFloat();
    const was = document.activeElement;
    const panel = h('div', { class: 'sheet', tabindex: -1, style: { width: `min(${width}px, 94vw)`, height: height ? `min(${height}px, calc(100vh - 2 * var(--tb-band)))` : null } }, content);
    const wrap = h('div', { class: 'sheet-wrap', onmousedown: e => { if (e.target === wrap) close(); } }, panel);
    document.body.append(wrap);
    panel.focus({ preventScroll: true });
    const esc = e => {
      if (open) return;   // 窗口上面还开着菜单：键盘先归菜单
      if (e.key === 'Escape') { e.stopPropagation(); close(); }
      else if (e.key === 'Enter' && !e.isComposing && !/^(INPUT|TEXTAREA|SELECT)$/.test(e.target.tagName)) { const b = panel.querySelector('.sheet-foot .btn.primary:not(:disabled)'); if (b) { e.preventDefault(); e.stopPropagation(); b.click(); } }
      else if (e.key === 'Tab') {
        const f = [...panel.querySelectorAll('button:not(:disabled), input, [tabindex="0"]')].filter(x => x.offsetParent), i = f.indexOf(document.activeElement);
        if (f.length && (i < 0 || (e.shiftKey ? i === 0 : i === f.length - 1))) { e.preventDefault(); f[e.shiftKey ? f.length - 1 : 0].focus(); }
      }
    };
    document.addEventListener('keydown', esc, true);
    const T = window.MO ? MO.t('layout') : 320, dim = getComputedStyle(document.documentElement).getPropertyValue('--c-backdrop').trim();
    wrap.animate([{ backgroundColor: 'transparent' }, { backgroundColor: dim }], { duration: T, fill: 'forwards' });
    panel.animate([{ opacity: 0, transform: 'translateY(-18px)' }, { opacity: 1, transform: 'none' }], { duration: T, easing: 'cubic-bezier(.22,.9,.26,1)' });
    let closed = false;
    function close() {
      if (closed) return; closed = true;
      document.removeEventListener('keydown', esc, true);
      wrap.animate([{ backgroundColor: dim }, { backgroundColor: 'transparent' }], { duration: 200, fill: 'forwards' });
      panel.animate([{ opacity: 1, transform: 'none' }, { opacity: 0, transform: 'translateY(-12px)' }], { duration: 200, easing: 'ease-in', fill: 'forwards' }).onfinish = () => wrap.remove();
      if (panel.contains(document.activeElement) && was && was.isConnected && was.focus) was.focus({ preventScroll: true });
      onClose && onClose();
    }
    return { close, panel };
  }

  // —— 提示条：右下角的玻璃浮条。只在东西不见了或挪去别处时出（进废纸篓、放进分类、进知识库、批量操作），
  //    带「撤销」或「去看看」：action: { label, onClick }，两个按钮用 actions: [...]。ic 是左边的图标，ok 让它用表示完成的绿色（ic 是勾时默认绿）。
  //    4 秒左右自己走，鼠标停在上面时不走；多条往上叠、新的在最下面，最多留三条。返回 { el, close }
  const TOAST_MS = 4000, TOAST_MAX = 3;
  function toast(msg, { ic = 'check', ok = ic === 'check', action, actions, ms = TOAST_MS } = {}) {
    let box = document.querySelector('.toasts');
    if (!box) { box = h('div', { class: 'toasts', role: 'status', 'aria-live': 'polite' }); document.body.append(box); }
    const live = () => [...box.children].filter(x => !x._gone);
    let left = ms, from = 0, timer = 0;
    const wait = () => { from = performance.now(); timer = setTimeout(leave, left); };
    const t = h('div', { class: 'toast float-bar', dataset: { key: 'toast' + (++uid) },
        onpointerenter: () => { clearTimeout(timer); left = Math.max(1500, left - (performance.now() - from)); }, onpointerleave: () => { if (!t._gone) wait(); } },
      ic ? h('span', { class: 'toast-ic' + (ok ? ' ok' : '') }, icon(ic, 'md')) : null,
      h('span', { class: 'toast-msg', title: msg }, msg),
      (actions || (action ? [action] : [])).map(a => h('button', { class: 'toast-act', onclick: e => { leave(); a.onClick && a.onClick(e); } }, a.label)));
    // 走：淡出，走了以后上面的几条落下来补位
    function leave() {
      if (t._gone) return;
      t._gone = true; clearTimeout(timer);
      const gone = () => { const rest = live(); MO.flip(() => rest, () => t.remove()); };
      MO.animate(t, [{ opacity: 1 }, { opacity: 0 }], { d: 'control', ease: 'out', fill: 'forwards' }).finished.then(gone, gone);
    }
    t._leave = leave;
    const old = live();
    MO.flip(() => old, () => box.append(t));   // 原来的几条往上让出位置
    MO.animate(t, [{ opacity: 0, transform: 'translateY(16px)' }, { opacity: 1, transform: 'none' }], { d: 'control', ease: 'out' });
    old.slice(0, Math.max(0, old.length + 1 - TOAST_MAX)).forEach(x => x._leave());
    wait();
    return { el: t, close: leave };
  }

  // —— 确认框：只给「从废纸篓彻底删除」这种做了就回不去的事用；别的删除都立即生效、能撤销，不弹它。
  //    焦点先放在「取消」上（危险操作的惯例：顺手一个空格不会删掉），↩ 是确认，Esc 是取消。返回 Promise<是否确认>
  function confirm({ title, sub, ok = '删除', cancel = '取消', danger = true, ic = danger ? 'trash' : null } = {}) {
    closeFloat();
    const was = document.activeElement, id = 'dlg' + (++uid);
    return new Promise(resolve => {
      const no = h('button', { class: 'btn', onclick: () => done(false) }, cancel);
      const yes = h('button', { class: 'btn ' + (danger ? 'danger' : 'primary'), onclick: () => done(true) }, ok);
      const box = h('div', { class: 'dialog', role: 'alertdialog', 'aria-modal': 'true', 'aria-labelledby': id + 't', 'aria-describedby': sub ? id + 's' : null },
        ic ? h('div', { class: 'dialog-ic' }, icon(ic, 'xl')) : null,
        h('div', { class: 'dialog-t', id: id + 't' }, title),
        sub ? h('div', { class: 'dialog-s', id: id + 's' }, sub) : null,
        h('div', { class: 'dialog-acts' }, no, yes));
      // 背后压暗的那层挡住滚动和两指横划返回；点它不关（和 Mac 的提醒框一样，得选一个）
      const wrap = h('div', { class: 'dialog-wrap', onwheel: e => e.preventDefault() }, box);
      // 挂在 window 上、抢在别的快捷键前面：开着时别的快捷键都不算，Tab 只在两个按钮之间转
      const key = e => {
        e.stopPropagation();
        if (e.key === 'Escape') { e.preventDefault(); done(false); }
        else if (e.key === 'Enter') { e.preventDefault(); done(document.activeElement !== no); }   // 回车按的是带焦点的那个：一打开焦点在「删除」上（和访达一样回车就删），Tab 到「取消」再回车就是取消
        else if (e.key === 'Tab') { e.preventDefault(); (document.activeElement === no ? yes : no).focus(); }
      };
      addEventListener('keydown', key, true);
      document.body.append(wrap);
      MO.animate(wrap, [{ opacity: 0 }, { opacity: 1 }], { d: 'control', ease: 'out' });
      MO.animate(box, [{ transform: 'scale(.96)' }, { transform: 'none' }], { d: 'control', ease: 'control' });
      yes.focus({ preventScroll: true });
      let closed = false;
      function done(v) {
        if (closed) return;
        closed = true;
        removeEventListener('keydown', key, true);
        fadeOut(wrap);
        if (was && was !== document.body && was.isConnected && was.focus) was.focus({ preventScroll: true });
        resolve(v);
      }
    });
  }

  Object.assign(window.HM, { menu, popover, sheet, toast, confirm, closeFloat });
})();
