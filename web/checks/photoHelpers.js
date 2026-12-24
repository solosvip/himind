// 图片墙的检查用的小工具（photoWall.sh、photoOpen.sh）：开好页面以后把这一份放进页面，叫 window.__pw
window.__pw = (() => {
  const S = window.__shell, F = window.__fakeShell;
  const cards = () => S.$$('.photo-tile');
  const item = (card) => F.items.find((one) => one.id === Number(card.dataset.itemId));
  const box = (el) => { const r = el.getBoundingClientRect(); return { x: r.left, y: r.top, w: r.width, h: r.height, right: r.right, bottom: r.bottom }; };
  // 一行一行：顶在同一个高度的算一行，从左到右
  const lines = () => {
    const rows = new Map();
    for (const card of cards()) { const b = box(card); rows.set(b.y, [...(rows.get(b.y) ?? []), b]); }
    return [...rows.entries()].sort((a, b) => a[0] - b[0]).map(([, row]) => row.sort((a, b) => a.x - b.x));
  };
  // 哪里没对齐：左右两边、一行里的高、左右的缝、上下的缝（中间隔着月份标题的不算；一个月最后剩一两张的可以不顶满）、不是整数点
  const crooked = () => {
    const all = lines(), wall = box(S.$('.row-wall-inner')), out = [];
    all.forEach((row, k) => {
      const last = row.at(-1), under = all[k + 1];
      const inside = under && under.length > 1 && under[0].y - row[0].bottom === 16;
      if (row[0].x !== wall.x) out.push(['左', k, row[0].x - wall.x]);
      if (last.right > wall.right || (inside && last.right !== wall.right)) out.push(['右', k, last.right - wall.right]);
      if (new Set(row.map((b) => b.h)).size > 1) out.push(['高', k]);
      row.slice(1).forEach((b, i) => b.x - row[i].right !== 16 && out.push(['缝', k, b.x - row[i].right]));
      if (under && under[0].y - row[0].bottom !== 16 && under[0].y - row[0].bottom < 60) out.push(['上下', k, under[0].y - row[0].bottom]);
      if (row.some((b) => [b.x, b.y, b.w, b.h].some((n) => !Number.isInteger(n)))) out.push(['不是整数', k]);
    });
    return out;
  };
  // 图变没变形：小图那一张照原图比例铺满（长截图只露上半截，不算）
  const bent = () => cards().filter((card) => {
    const b = box(card), m = item(card).media[0];
    return m.width / m.height > 0.42 && Math.abs(Math.log(b.w / b.h / (m.width / m.height))) > 0.04;
  }).map((card) => item(card).lead);
  const frame = () => new Promise((done) => requestAnimationFrame(() => done()));
  const zoom = (code) => window.dispatchEvent(new KeyboardEvent('keydown', { code, key: code, metaKey: true, bubbles: true }));
  // 整面墙多高：图越大越高（只看头一行不准，它在相邻两档里可能正好一样高）
  const tall = () => box(S.$('.row-wall-inner')).h;
  // 正在滑的那一下（悬停的淡入淡出不算）
  const slides = () => cards().flatMap((card) => card.getAnimations()).filter((one) => String(one.effect.getKeyframes()[0]?.transform).includes('scale'));
  const still = () => slides().length === 0 && !S.$('.row-wall[data-moving]');
  // 选中的是第几张（从 0 起）
  const chosen = () => cards().findIndex((card) => card.hasAttribute('data-selected'));
  // —— 点开的那张大图（photoOpen.sh）
  const big = (role = 'on') => S.$(`.photo-big[data-role="${role}"]`);
  // 墙上这一格的图框（图在外面时它空着）
  const cell = (id) => S.$(`.photo-tile[data-item-id="${id}"] .photo-frame`);
  const apart = (a, b) => Math.max(...['x', 'y', 'w', 'h'].map((k) => Math.abs(a[k] - b[k])));
  // 大图正在放的那一下（整块的和里面那块的）
  const flights = () => [...S.$$('.photo-big'), ...S.$$('.photo-big .photo-view')].flatMap((el) => el.getAnimations());
  // 停在走了多少毫秒的那一刻；'end' 是快到头那一下
  const freeze = (at) => {
    for (const one of flights()) {
      one.playbackRate = 0;
      one.currentTime = at === 'end' ? one.effect.getTiming().duration - 0.01 : at;
    }
  };
  const thaw = () => { for (const one of flights()) one.playbackRate = 1; };
  // 停稳了：只剩开着的这一张，没有在放的，清楚的那份换上了
  const open = () => S.$$('.photo-big').length === 1 && !!big()?.hasAttribute('data-sharp') && flights().length === 0;
  const shut = () => S.detail() === 'none' && !S.$('.photo-big, [data-away]');
  const said = () => S.$('.detail-body .tb-h')?.textContent;
  const name = () => S.$('.photo-facts b')?.textContent;
  const press = (code, key = code) =>
    (document.activeElement ?? document.body).dispatchEvent(new KeyboardEvent('keydown', { code, key, bubbles: true, cancelable: true }));
  return { cards, item, box, lines, crooked, bent, frame, zoom, tall, slides, still, chosen,
    big, cell, apart, flights, freeze, thaw, open, shut, said, name, press };
})();
