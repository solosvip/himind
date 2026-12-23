// 看大图、详情里的视频、详情里的右键：几个检查脚本公用的小工具（lib/viewerPage.zsh 的 open_viewer 开页时装上）。
// 看大图（$P）
window.__qv = (() => {
  const S = window.__shell, F = () => window.__fakeShell;
  // 一张纯色的图，宽高照给的（假外框的图是 data: 地址，看大图里照样画）
  const pic = (w, h, color) => 'data:image/svg+xml;utf8,'
    + encodeURIComponent('<svg xmlns="http://www.w3.org/2000/svg" width="' + w + '" height="' + h + '">'
      + '<rect width="100%" height="100%" fill="' + color + '"/></svg>');
  const image = (w, h, color) => ({ kind: 'image', width: w, height: h, thumb: pic(w, h, color) });
  const rowOf = (id) => S.$('.item-row[data-item-id="' + id + '"]');
  const openRow = (id) => rowOf(id)?.dispatchEvent(new MouseEvent('click', { bubbles: true, cancelable: true }));
  const detail = () => S.$('.detail-pane .detail-body:not(.detail-ghost) .tweet-detail[data-phase=ready]');
  const zooms = () => [...(detail()?.querySelectorAll('.tw-media-zoom') ?? [])];
  const qv = () => S.$('.qv:not([data-leaving])');
  const img = () => S.$('.qv:not([data-leaving]) .qv-img');
  const count = () => S.$('.qv .qv-count')?.textContent ?? '';
  const nav = (side) => S.$('.qv .qv-nav[data-side="' + side + '"]');
  const key = (k, mods = {}) => (document.activeElement ?? document.body).dispatchEvent(
    new KeyboardEvent('keydown', { key: k, code: k === ' ' ? 'Space' : k, bubbles: true, cancelable: true, ...mods }),
  );
  // 两指横划：一串横着的滚轮（dx 正是往左划，看下一张）
  const swipe = (dx, n = 8) => {
    const once = () => qv()?.dispatchEvent(new WheelEvent('wheel', { deltaX: dx, deltaY: 0, bubbles: true, cancelable: true }));
    for (let k = 0; k < n; k += 1) setTimeout(once, k * 16);
    return true;
  };
  const toasts = () => S.$$('.toast:not([data-leaving]) .toast-message').map((one) => one.textContent);
  const last = () => toasts().at(-1) ?? '';
  // 找最新那条上的按钮：提示条最多叠三条，前面留下的那条（同样带「在访达中显示」「撤销」）可能还没走，机器慢时更常见
  const toastAction = (label) => S.$$('.toast:not([data-leaving]) button').findLast((one) => one.textContent === label);
  const menu = () => S.$$('.menu:not([data-leaving]) .menu-item')
    .map((one) => [one.querySelector('.menu-name')?.textContent, one.querySelector('.menu-key')?.textContent ?? '']);
  const heading = () => S.$('.menu:not([data-leaving]) .menu-head')?.textContent ?? '';
  const pick = (label) => S.$$('.menu:not([data-leaving]) .menu-item').find((one) => one.querySelector('.menu-name')?.textContent === label)?.click();
  const ratio = (el) => { const r = el.getBoundingClientRect(); return r.width / r.height; };
  return { pic, image, rowOf, openRow, detail, zooms, qv, img, count, nav, key, swipe, toasts, last, toastAction, menu, heading, pick, ratio };
})();

// 详情里的视频、播放器和它的「⋯」（$V）
window.__vd = (() => {
  const S = window.__shell;
  const qualities = [
    { lines: 360, width: 640, height: 360, bytes: 1040000 },
    { lines: 720, width: 1280, height: 720, bytes: 17000000 },
    { lines: 1080, width: 1920, height: 1080 },
  ];
  const post = () => S.$('.detail-pane .detail-body:not(.detail-ghost) .tweet-detail[data-phase=ready]');
  const cells = () => [...(post()?.querySelectorAll('.tw-media-stack > .tw-media-cell') ?? [])];
  const player = (n) => cells()[n]?.querySelector('video.player-video') ?? null;
  const button = (n) => cells()[n]?.querySelector('.player-cover-more, .player-more') ?? null;
  const startButton = (n) => cells()[n]?.querySelector('.player-start') ?? null;
  const note = (n) => cells()[n]?.querySelector('.player-duration[role=status], .player-note')?.textContent ?? '';
  const xy = (el) => { const r = el.getBoundingClientRect(); return `${Math.round(r.left + r.width / 2)} ${Math.round(r.top + r.height / 2)}`; };
  const levels = () => [...document.querySelectorAll('.menu:not([data-leaving])')];
  const items = (level) => [...(levels()[level]?.querySelectorAll('.menu-item') ?? [])];
  const menu = (level = 0) => items(level)
    .map((one) => [one.querySelector('.menu-name')?.textContent, one.querySelector('.menu-value')?.textContent ?? '', one.getAttribute('aria-checked')]);
  const pick = (label, level = 0) => items(level).find((one) => one.querySelector('.menu-name')?.textContent === label)?.click();
  // 一行里直接挑的：[名字, [每样, 选着没有]…]
  const rows = () => [...(levels()[0]?.querySelectorAll('.menu-choices') ?? [])];
  const marked = (one) => one.textContent + (one.ariaChecked === 'true' ? ' ✓' : '');
  const choices = () => rows().map((row) => [row.querySelector('.menu-name').textContent, ...[...row.querySelectorAll('.menu-choice')].map(marked)]);
  const choose = (label) => rows().flatMap((row) => [...row.querySelectorAll('.menu-choice')]).find((one) => one.textContent === label)?.click();
  // 两样东西在不在同一行（中线差不过 1 像素）
  const level = (a, b) => {
    const p = a.getBoundingClientRect(), q = b.getBoundingClientRect();
    return Math.abs(p.top + p.height / 2 - q.top - q.height / 2) <= 1;
  };
  const toasts = () => S.$$('.toast:not([data-leaving]) .toast-message').map((one) => one.textContent);
  // 播放标记看得见（替换图上它在、但藏着）
  const play = (cell) => { const mark = cell?.querySelector('.tw-play'); return !!mark && getComputedStyle(mark).display !== 'none'; };
  return { qualities, cells, player, button, startButton, note, xy, levels, items, menu, rows, choices, choose, level, pick, toasts, play };
})();
// 要一小段能放的视频，当「原网站给的那档」（shellHelpers.js 的 sampleClip）
window.__shell.sampleClip().then((src) => {
  window.__vd.webm = src;
  window.__vd.qualities.forEach((one) => { one.src = one.lines === 360 ? src + '#360' : src + '#' + one.lines; });
});
// 存一条有两个视频、都能放的，在 window.__vd.two（换清晰度、同一时间只放一个、控制栏什么时候收用它）
window.__vd.addTwo = () => {
  const f = window.__fakeShell;
  window.__vd.two = f.add({ authorHandle: 'two_videos', lead: '两个都能放', wire: { media: [
    { kind: 'video', width: 1280, height: 720, thumb: window.__qv.pic(1280, 720, '#5b7fa6') },
    { kind: 'video', width: 1280, height: 720, thumb: window.__qv.pic(1280, 720, '#a65b7f') },
  ] } });
  const it = f.items.find((one) => one.id === window.__vd.two);
  const video = (file, color) => ({ kind: 'video', width: 1280, height: 720, src: window.__qv.pic(1280, 720, color), state: 'done',
    link: 'https://x.com/two_videos/status/1/video/1',
    video: { file, state: 'remote', lines: 720, src: window.__vd.webm, qualities: window.__vd.qualities } });
  f.setDetail(it.id, { id: it.id, source: 'x', url: it.url, saved_at: it.saved_at, file: '/Users/me/himind资料库/收藏/X/@two_videos/内容.md',
    root: { id: '2', url: it.url, author_handle: it.author_handle, author_name: it.author_name, text: '两个都能放', published_at: it.published_at, quote: [],
      media: [video('2.mp4', '#5b7fa6'), video('4.mp4', '#a65b7f')] }, thread: [], comments: [] });
  return true;
};

// 详情里的右键（$D）
window.__dm = (() => {
  const S = window.__shell, P = window.__qv;
  const detail = () => P.detail();
  const menus = () => S.$$('.menu:not([data-leaving])');
  // 菜单里的一项项，分隔线写成「—」
  const names = (menu) => [...(menu?.querySelectorAll('.menu-item .menu-name, .menu-sep') ?? [])]
    .map((one) => (one.classList.contains('menu-sep') ? '—' : one.textContent));
  const top = () => names(menus()[0]);
  const sub = () => names(menus()[1]);
  const pick = (label, level = 0) => [...(menus()[level]?.querySelectorAll('.menu-item') ?? [])]
    .find((one) => one.querySelector('.menu-name')?.textContent === label)?.click();
  const esc = () => (document.activeElement ?? document.body).dispatchEvent(
    new KeyboardEvent('keydown', { key: 'Escape', code: 'Escape', bubbles: true, cancelable: true }),
  );
  const text = () => detail()?.querySelector('.tweet-detail-text');
  const link = () => text()?.querySelector('a[href]');
  const image = () => P.zooms()[0];
  const video = () => detail()?.querySelector('.player-video');
  // 正文第一段字里从第 from 个字起选 n 个
  const select = (from = 0, n = 4) => {
    const walker = document.createTreeWalker(text(), NodeFilter.SHOW_TEXT);
    let node = walker.nextNode();
    while (node && node.textContent.trim().length < from + n) node = walker.nextNode();
    const range = document.createRange();
    range.setStart(node, from); range.setEnd(node, from + n);
    getSelection().removeAllRanges(); getSelection().addRange(range);
    return range.getBoundingClientRect();
  };
  const selected = () => getSelection().toString();
  // 在 el 上点右键：先按下右键（webkit 为真时：再像 macOS 那样把点到的词选上），再出菜单；点在 x、y（窗口里的位置，不写是 el 正中）。
  // 返回出菜单那一下拦没拦（true：拦了、出 himind 的菜单；false：照旧出系统的）
  const right = (el, x, y, webkit = false) => {
    const r = el.getBoundingClientRect();
    const at = { bubbles: true, cancelable: true, button: 2, clientX: x ?? r.left + r.width / 2, clientY: y ?? r.top + r.height / 2 };
    el.dispatchEvent(new MouseEvent('mousedown', at));
    if (webkit) select();
    return !el.dispatchEvent(new MouseEvent('contextmenu', at));
  };
  return { detail, menus, top, sub, pick, esc, text, link, image, video, select, selected, right };
})();
true
