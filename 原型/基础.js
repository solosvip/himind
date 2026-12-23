/* PROTOTYPE — 基础：元素构造、菜单、浮层、弹出窗口（Mac 的 sheet）、提示条、头像、时间格式、地址 */
(function () {
  function h(tag, attrs, ...kids) {
    const el = document.createElement(tag);
    for (const [k, v] of Object.entries(attrs || {})) {
      if (v == null || v === false) continue;
      if (k === 'class') el.className = v;
      else if (k === 'style' && typeof v === 'object') Object.entries(v).forEach(([sk, sv]) => { if (sv == null) return; if (sk.startsWith('--')) el.style.setProperty(sk, sv); else el.style[sk] = sv; });
      else if (k === 'dataset') Object.assign(el.dataset, v);
      else if (k.startsWith('on')) el.addEventListener(k.slice(2), v);
      else if (k === 'html') el.innerHTML = v;
      else el.setAttribute(k, v === true ? '' : v);
    }
    if (!(attrs && 'html' in attrs)) put(el, ...kids);
    return el;
  }
  function put(el, ...kids) {
    el.replaceChildren(...kids.flat(Infinity).filter(k => k != null && k !== false).map(k => (k.nodeType ? k : document.createTextNode(String(k)))));
    return el;
  }
  const debounce = (fn, ms) => { let t; return (...a) => { clearTimeout(t); t = setTimeout(() => fn(...a), ms); }; };

  // —— 浮层的公共收尾：点外面、按 Esc 关闭；同一时间只开一个
  let open = null;
  function float(el, anchorEl, onClose) {
    closeFloat();
    document.body.append(el);
    const close = (instant) => {
      if (open !== api) return; open = null;
      document.removeEventListener('mousedown', out, true); document.removeEventListener('keydown', key, true);
      if (instant || !el.animate) el.remove();
      else el.animate([{ opacity: 1 }, { opacity: 0 }], { duration: 90 }).onfinish = () => el.remove();
      onClose && onClose();
    };
    const out = e => { if (!el.contains(e.target) && !(anchorEl && anchorEl.contains && anchorEl.contains(e.target))) close(); };
    const key = e => { if (e.key === 'Escape') { e.stopPropagation(); close(); } else api.onKey && api.onKey(e); };
    setTimeout(() => { document.addEventListener('mousedown', out, true); document.addEventListener('keydown', key, true); });
    const api = { el, close };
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
      if (align === 'end') ox = 'right';
    } else {
      x = at.x; y = at.y;
      if (x + w > innerWidth - 8) { x = at.x - w; ox = 'right'; }
      if (y + ht > innerHeight - 8) { y = Math.max(8, at.y - ht); oy = 'bottom'; }
    }
    el.style.left = Math.max(8, Math.min(x, innerWidth - w - 8)) + 'px';
    el.style.top = Math.max(8, Math.min(y, innerHeight - ht - 8)) + 'px';
    el.style.transformOrigin = `${oy} ${ox}`;
  }

  // 菜单：items = [{label, icon, checked, shortcut, danger, disabled, onClick, sep, head}]；at 是元素（在它下方展开）或 {x, y}（右键菜单）
  function menu(at, items, { width = 230, align = 'start' } = {}) {
    const anyCheck = items.some(i => i.checked != null);
    const el = h('div', { class: 'menu', role: 'menu', style: { width: width + 'px' } });
    const rows = [];
    put(el, items.map(it => {
      if (it.sep) return h('div', { class: 'menu-sep' });
      if (it.head) return h('div', { class: 'menu-head' + (anyCheck ? ' indent' : '') }, it.head);
      const b = h('button', { class: 'menu-item' + (it.danger ? ' danger' : ''), disabled: it.disabled, role: 'menuitem',
        onmouseenter: () => hi(rows.indexOf(b)), onclick: e => { e.stopPropagation(); f.close(); it.onClick && it.onClick(e); } },
        anyCheck ? h('span', { class: 'menu-check' }, it.checked ? icon('check', 13) : null) : null,
        it.icon ? icon(it.icon, 16) : null, h('span', { class: 'grow' }, it.label), it.shortcut ? h('span', { class: 'menu-key' }, it.shortcut) : null);
      if (!it.disabled) rows.push(b);
      return b;
    }));
    let cur = -1;
    const hi = i => { rows.forEach((r, k) => r.classList.toggle('hi', k === i)); cur = i; };
    const f = float(el, at.nodeType ? at : null);
    f.onKey = e => {
      if (e.key === 'ArrowDown' || e.key === 'ArrowUp') { e.preventDefault(); e.stopPropagation(); hi((cur + (e.key === 'ArrowDown' ? 1 : -1) + rows.length) % rows.length); }
      if (e.key === 'Enter' && cur >= 0) { e.preventDefault(); e.stopPropagation(); rows[cur].click(); }
    };
    place(el, at, { align });
    el.animate && el.animate([{ opacity: 0, transform: 'scale(.97)' }, { opacity: 1, transform: 'none' }], { duration: 110, easing: 'ease-out' });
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

  // 弹出窗口：照 Mac 的 sheet，从窗口顶部滑下来，背后压暗；没有右上角的叉，用按钮或 Esc 关
  function sheet(content, { width = 640, onClose } = {}) {
    closeFloat();
    const panel = h('div', { class: 'sheet', style: { width: `min(${width}px, 94vw)` } }, content);
    const wrap = h('div', { class: 'sheet-wrap', onmousedown: e => { if (e.target === wrap) close(); } }, panel);
    document.body.append(wrap);
    const esc = e => { if (e.key === 'Escape' && !open) { e.stopPropagation(); close(); } };
    document.addEventListener('keydown', esc, true);
    const T = window.MO ? MO.t('layout') : 320;
    wrap.animate([{ backgroundColor: 'rgba(0,0,0,0)' }, { backgroundColor: 'rgba(0,0,0,.2)' }], { duration: T, fill: 'forwards' });
    panel.animate([{ opacity: 0, transform: 'translateY(-18px)' }, { opacity: 1, transform: 'none' }], { duration: T, easing: 'cubic-bezier(.22,.9,.26,1)' });
    let closed = false;
    function close() {
      if (closed) return; closed = true;
      document.removeEventListener('keydown', esc, true);
      wrap.animate([{ backgroundColor: 'rgba(0,0,0,.2)' }, { backgroundColor: 'rgba(0,0,0,0)' }], { duration: 200, fill: 'forwards' });
      panel.animate([{ opacity: 1, transform: 'none' }, { opacity: 0, transform: 'translateY(-12px)' }], { duration: 200, easing: 'ease-in', fill: 'forwards' }).onfinish = () => wrap.remove();
      onClose && onClose();
    }
    return { close, panel };
  }

  // 提示条：浅色玻璃，出现在内容区底部正中，2.4 秒后自己消失
  function toast(msg, { ic = 'check' } = {}) {
    const stage = document.querySelector('.stage');
    let box = document.querySelector('.toasts');
    if (!box) { box = h('div', { class: 'toasts' }); document.body.append(box); }
    const r = stage ? stage.getBoundingClientRect() : { left: 0, width: innerWidth };
    box.style.left = (r.left + r.width / 2) + 'px';
    const t = h('div', { class: 'toast' }, ic ? h('span', { class: 'toast-ic' }, icon(ic, 13)) : null, msg);
    box.append(t);
    t.animate([{ opacity: 0, transform: 'translateY(8px) scale(.96)' }, { opacity: 1, transform: 'none' }], { duration: 240, easing: 'cubic-bezier(.34,1.25,.6,1)' });
    setTimeout(() => { t.animate([{ opacity: 1 }, { opacity: 0, transform: 'translateY(4px)' }], { duration: 200, fill: 'forwards' }).onfinish = () => t.remove(); }, 2400);
  }

  // 头像：有照片用照片（图片加载失败时退回单字头像）；没有照片用低饱和的单字头像
  const initials = name => /^[A-Za-z]/.test(name) ? name.split(/\s+/).slice(0, 2).map(w => w[0]).join('').toUpperCase() : (name || '?').replace(/^AI\s*/, 'A').slice(0, 1);
  // 头像只用五档（设计令牌 --avatar-*）：xs 一行小字旁、sm 工具栏里、md 名字加 @账号两行、lg 作者卡、xl 作者主页
  const AV_PX = { xs: 64, sm: 120, md: 120, lg: 240, xl: 240 };
  const avSize = tier => `var(--avatar-${tier})`;
  function mono(a, tier) {
    const s = avSize(tier);
    return h('span', { class: 'avatar mono t' + ((a.tone || 0) % 6), style: { width: s, height: s, fontSize: `calc(${s} * ${initials(a.name).length > 1 ? .36 : .44})` } }, initials(a.name));
  }
  const IC_PX = { xs: 12, sm: 17, md: 20, lg: 26, xl: 40 };
  function avatar(a, tier = 'md') {
    if (a.ic) return h('span', { class: 'avatar avatar-ic', style: { width: avSize(tier), height: avSize(tier) } }, icon(a.ic, IC_PX[tier]));   // 没有作者的（自己拖进来的视频、文件）放图标
    if (a.pic == null) return mono(a, tier);
    const px = AV_PX[tier], s = avSize(tier);
    const img = h('img', { class: 'avatar', alt: '', loading: 'lazy', decoding: 'async', src: `https://picsum.photos/id/${a.pic}/${px}/${px}`, style: { width: s, height: s } });
    img.onerror = () => img.replaceWith(mono(a, tier));
    return img;
  }

  // 时间：原型固定「现在」是 2026-10-18 上午 10:00
  const NOW = new Date('2026-10-18T10:00:00');
  const D = s => new Date(s.replace(' ', 'T'));
  const WK = '日一二三四五六';
  function ago(s) {
    const d = D(s), m = (NOW - d) / 6e4;
    if (m < 60) return Math.max(1, Math.round(m)) + '分钟';
    if (m < 1440) return Math.round(m / 60) + '小时';
    return d.getFullYear() === NOW.getFullYear() ? `${d.getMonth() + 1}月${d.getDate()}日` : `${d.getFullYear()}年${d.getMonth() + 1}月${d.getDate()}日`;
  }
  const fullTime = s => { const d = D(s); return `${d.getHours() < 12 ? '上午' : '下午'}${(d.getHours() % 12) || 12}:${String(d.getMinutes()).padStart(2, '0')} · ${d.getFullYear()}年${d.getMonth() + 1}月${d.getDate()}日`; };
  const dayKey = s => s.slice(0, 10);
  function dayLabel(k) {
    if (k === '2026-10-18') return '今天';
    if (k === '2026-10-17') return '昨天';
    const d = D(k + ' 12:00');
    return (d.getFullYear() === NOW.getFullYear() ? `${d.getMonth() + 1}月${d.getDate()}日` : `${d.getFullYear()}年${d.getMonth() + 1}月${d.getDate()}日`) + ` 周${WK[d.getDay()]}`;
  }
  // 读一个样式数值（像素）：设计令牌（--toolbar-h 这种）或元素算好的样式（scroll-padding-top 这种），没有就是 0
  const cssPx = (name, el = document.documentElement) => parseFloat(getComputedStyle(el).getPropertyValue(name)) || 0;
  const monthLabel = k => `${k.slice(0, 4)}年${+k.slice(5, 7)}月`;
  const num = n => typeof n !== 'number' ? n : n >= 1e4 ? (n / 1e4).toFixed(n >= 1e5 ? 0 : 1).replace(/\.0$/, '') + '万' : n >= 1000 ? n.toLocaleString() : String(n);

  // 地址：#/X/作者/amu_tools?d=t01 —— 前面是在看哪一组，d 是右侧打开的那一条；
  // 别的参数（params）是搜索的条件：#/搜索/提示词?分类=c-prompt&作者=tweet:amu_tools
  // 地址里没写看哪一组时是「首页」：是哪一组由外壳告诉这里（setHome），基础工具不认识来源
  let home = '';
  const setHome = n => { home = n; };
  function route() {
    const raw = location.hash.replace(/^#\/?/, ''), i = raw.indexOf('?');
    const parts = (i < 0 ? raw : raw.slice(0, i)).split('/').filter(Boolean).map(decodeURIComponent);
    const sp = new URLSearchParams(i < 0 ? '' : raw.slice(i + 1)), params = {};
    sp.forEach((v, k) => { if (k !== 'd') params[k] = v; });
    return { ws: parts[0] || home, path: parts.slice(1), d: sp.get('d'), params };
  }
  const href = (ws, path = [], d, params = {}) => {
    const sp = new URLSearchParams(Object.entries(params).filter(([, v]) => v != null && v !== '')); if (d) sp.set('d', d);
    const qs = sp.toString();
    return '#/' + [ws, ...path].map(encodeURIComponent).join('/') + (qs ? '?' + qs : '');
  };
  // nav：'root' 从侧栏这类最上一层切过去（记一步，但不出返回按钮）；不写时算从内容里点进去，外壳出返回按钮。
  // replace：在原地换掉（比如换开着的是哪一条），不留历史
  function go(ws, path = [], { d = null, replace = false, nav = null, params = {} } = {}) {
    const u = href(ws, path, d, params);
    if (u === location.hash) return;
    window.HM.nav = nav; window.HM.navReplace = replace;
    if (replace) { history.replaceState(null, '', u); window.dispatchEvent(new HashChangeEvent('hashchange')); }
    else location.hash = u.slice(1);
  }

  // 图片第一次加载出来时淡入，不「砰」地出现；同一张图再次出现（比如这一行被重画）就不再淡入
  const seenImg = new Set();
  document.addEventListener('load', e => {
    const t = e.target;
    if (t.tagName !== 'IMG' || t.classList.contains('no-fade')) return;
    const k = t.currentSrc || t.src;
    if (seenImg.has(k)) return;
    seenImg.add(k);
    t.animate && t.animate([{ opacity: 0 }, { opacity: 1 }], { duration: 260, easing: 'ease-out' });
  }, true);

  // 废纸篓列表最上面一行淡淡的说明（原来写在工具栏标题下面第二行）
  const trashNote = () => h('div', { class: 'list-note' }, '废纸篓不会自动清空，里面的内容随时可以放回。');

  window.HM = { h, put, debounce, menu, popover, sheet, toast, closeFloat, avatar, initials, ago, fullTime, dayKey, dayLabel, monthLabel, num, cssPx, route, setHome, href, go, NOW, trashNote };
})();
