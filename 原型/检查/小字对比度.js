// 地址：#/X?d=t01
// 要读的小字（时间、计数、小标题、说明、快捷键）不用最浅那档灰：它在白底上对比度只有约 2.2:1，达不到要读的字至少 4.5:1；只有搜索框的占位字、禁用的项可以用它。
// 侧栏、各来源的列表和详情、作者目录、知识库的目录、⌘K、右键菜单、设置都翻一遍，看每段看得见的字是什么颜色
(async () => {
  const t = 检查工具(), { $, w } = t;
  const paint = v => { const i = document.createElement('i'); i.style.color = v; document.body.append(i); const c = getComputedStyle(i).color; i.remove(); return c; };
  const lum = c => { const [r, g, b] = c.match(/[\d.]+/g).slice(0, 3).map(v => { v /= 255; return v <= .03928 ? v / 12.92 : ((v + .055) / 1.055) ** 2.4; }); return .2126 * r + .7152 * g + .0722 * b; };
  const ratio = (a, b) => { const [x, y] = [lum(a), lum(b)].sort((m, n) => n - m); return +((x + .05) / (y + .05)).toFixed(2); };
  const FAINT = paint('var(--color-on-surface-faint)'), MUTED = paint('var(--color-on-surface-variant)'), WHITE = paint('var(--color-surface)');
  t.ok(ratio(MUTED, WHITE) >= 4.5, '次一级的灰在白底上对比度够 4.5:1', ratio(MUTED, WHITE));

  const ALLOWED = '.sx-entry, .field .kbd, :disabled, .dir-idx.off, .rd-quote-mark';   // 侧栏搜索框里的占位字和快捷键提示、禁用的项、金句前面装饰用的大引号
  const bad = new Map();
  const scan = where => {
    const tw = document.createTreeWalker(document.body, NodeFilter.SHOW_TEXT);
    for (let n; (n = tw.nextNode());) {
      const el = n.parentElement;
      if (!el || !n.textContent.trim() || getComputedStyle(el).color !== FAINT || el.closest(ALLOWED)) continue;
      const r = el.getBoundingClientRect(); if (!r.width || !r.height) continue;   // 没显示出来的不算
      const k = el.className || el.tagName.toLowerCase();   // 同一种字只报一次，带一个例子
      if (!bad.has(k)) bad.set(k, `${where}「${n.textContent.trim().slice(0, 10)}」`);
    }
  };
  scan('侧栏、X 列表和详情');
  for (const [where, hash] of [['小红书详情（评论）', '#/小红书?d=x01'], ['抖音详情（文字稿）', '#/抖音?d=v01'], ['公众号列表', '#/公众号'], ['文件列表和 PDF', '#/文件?d=fl01'],
    ['X 作者目录', '#/X/作者'], ['设置·本地模型', '#/设置/本地模型'], ['设置·图片', '#/设置/图片']]) { await t.go(hash, 1300); scan(where); }
  await t.go('#/知识库?d=k01', 1300); SH.toggleFull(); await w(900); scan('知识库铺满（目录）'); SH.toggleFull(); await w(700);
  await t.key('k', { metaKey: true }, 500); scan('⌘K'); await t.key('Escape', {}, 400);
  $('.list-scroll [data-id]').dispatchEvent(new MouseEvent('contextmenu', { bubbles: true, cancelable: true, clientX: 400, clientY: 300 })); await w(400); scan('右键菜单');
  await t.key('Escape', {}, 400);
  t.ok(!bad.size, '要读的小字都不用最浅那档灰（只有占位字、禁用的项用它）', [...bad].map(([k, v]) => `${k}：${v}`));
  return t.done();
})()
