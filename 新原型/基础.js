/* PROTOTYPE — 基础：元素构造、头像、时间格式、地址。浮层（菜单、小面板、弹出窗口、提示条、确认框）在 浮层.js */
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
  // 中文和英文字母挨着时中间空一格：「在 Reddit 里搜」「打开 Instagram 主页」（来源名字拼进句子时用；数字不管，「10月17日」照旧不空）
  const pangu = s => String(s).replace(/([A-Za-z])(?=[\u4e00-\u9fff])/g, '$1 ').replace(/([\u4e00-\u9fff])(?=[A-Za-z])/g, '$1 ');
  const debounce = (fn, ms) => { let t; return (...a) => { clearTimeout(t); t = setTimeout(() => fn(...a), ms); }; };

  // 头像：有照片用照片（图片加载失败时退回单字头像）；没有照片用低饱和的单字头像
  const initials = name => /^[A-Za-z]/.test(name) ? name.split(/\s+/).slice(0, 2).map(w => w[0]).join('').toUpperCase() : (name || '?').replace(/^AI\s*/, 'A').slice(0, 1);
  // 头像只用五档（设计令牌 --avatar-*）：xs 一行小字旁、sm 工具栏里、md 名字加 @账号两行、lg 作者卡、xl 作者主页
  const AV_PX = { xs: 64, sm: 120, md: 120, lg: 240, xl: 240 };
  const avSize = tier => `var(--avatar-${tier})`;
  function mono(a, tier) {
    const s = avSize(tier);
    return h('span', { class: 'avatar mono t' + ((a.tone || 0) % 6), style: { width: s, height: s, fontSize: `calc(${s} * ${initials(a.name).length > 1 ? .36 : .44})` } }, initials(a.name));
  }
  const IC_PX = { xs: 11, sm: 17, md: 18, lg: 24, xl: 36 };   // 头像大小的图标块里，图标按 SF 的点号
  function avatar(a, tier = 'md') {
    if (a.ic) return h('span', { class: 'avatar avatar-ic', style: { width: avSize(tier), height: avSize(tier) } }, icon(a.ic, IC_PX[tier]));   // 没有作者的（自己拖进来的视频、文件）放图标
    if (a.pic == null) return mono(a, tier);
    const px = AV_PX[tier], s = avSize(tier);
    const img = h('img', { class: 'avatar', alt: '', loading: 'lazy', decoding: 'async', src: `https://picsum.photos/id/${a.pic}/${px}/${px}`, style: { width: s, height: s } });
    img.onerror = () => img.replaceWith(mono(a, tier));
    return img;
  }

  // 名字后面那一串说明（版块、时间、大小……）：一段一个，「·」单独一个、两边一样宽（外面用 flex 的 gap），折行只在「·」处；第一段写空字符串就是开头先来一个「·」（前面接着名字）
  const facts = parts => parts.filter(p => p != null && p !== false).map((p, i) => [i ? h('span', { class: 'meta-dot' }, '·') : null, p ? h('span', { class: 'meta-part' }, p) : null]);

  // 时间：原型固定「现在」是 2026-10-18 上午 10:00
  const NOW = new Date('2026-10-18T10:00:00');
  const D = s => new Date(s.replace(' ', 'T'));
  const WK = '日一二三四五六';
  // 日期全应用只有一种写法：今年的写「10月17日」，往年的写「2025年10月17日」。列表里一天以内的写「几分钟前」「几小时前」（ago），
  // 详情里一律写日期（「收藏于 10月18日」，date）——和邮件一样，列表看新旧、详情看哪天
  const date = s => { const d = D(s.length === 10 ? s + ' 12:00' : s); return (d.getFullYear() === NOW.getFullYear() ? '' : d.getFullYear() + '年') + `${d.getMonth() + 1}月${d.getDate()}日`; };
  function ago(s) {
    const m = (NOW - D(s)) / 6e4;
    if (m < 1) return '刚刚';
    if (m < 60) return Math.round(m) + '分钟前';
    if (m < 1440) return Math.round(m / 60) + '小时前';
    return date(s);
  }
  const fullTime = s => { const d = D(s); return `${d.getHours() < 12 ? '上午' : '下午'}${(d.getHours() % 12) || 12}:${String(d.getMinutes()).padStart(2, '0')} · ${d.getFullYear()}年${d.getMonth() + 1}月${d.getDate()}日`; };
  const dayKey = s => s.slice(0, 10);
  function dayLabel(k) {
    if (k === '2026-10-18') return '今天';
    if (k === '2026-10-17') return '昨天';
    return date(k) + ` 周${WK[D(k + ' 12:00').getDay()]}`;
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

  // 按下反馈：列表行、侧栏行、作者目录行、卡片在按下的那一刻就是选中的样子，不等松手（和访达一样）；按的是行里的小按钮、链接时不算。
  // 用 class 不用 :active——「按的不是里面的按钮」写成 :not(:has(button:active)) 时浏览器不认
  const PRESS = '.tw, .ar, .kb-row, .sr, .xn, .vc, .sb-row, .scope-row, .dir-row, .dir-hero-card';
  let pressed = null;
  const unpress = () => { if (pressed) pressed.classList.remove('press'); pressed = null; };
  document.addEventListener('pointerdown', e => {
    unpress();
    const ctl = e.target.closest('button, a, input, textarea, select');
    if (e.button || e.ctrlKey || (ctl && !ctl.matches(PRESS))) return;   // 右键、⌃ 点按是叫菜单，不算按下
    pressed = e.target.closest(PRESS);
    if (pressed) pressed.classList.add('press');
  }, true);
  ['pointerup', 'pointercancel', 'dragstart'].forEach(k => document.addEventListener(k, unpress, true));

  window.HM = { h, put, pangu, facts, debounce, avatar, initials, ago, date, fullTime, dayKey, dayLabel, monthLabel, num, cssPx, route, setHome, href, go, NOW };
})();
