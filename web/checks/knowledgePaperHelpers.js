// 知识库几页看不看得清用的小工具（knowledgePaper.sh）：纸上的字一处一处算对比度，图上的白线照拍下来的点算。
// 算法和底板玻璃的颜色用 appearanceHelpers.js 的，和它一起装。之后的式子用 window.__paper 里的函数。
window.__paper = (() => {
  const q = (selector, root = document) => root.querySelector(selector);
  const all = (selector, root = document) => [...root.querySelectorAll(selector)];
  const shown = (el) => el.checkVisibility({ opacityProperty: false, visibilityProperty: true }) && el.getClientRects().length > 0;
  /** 挑出来的毛病一条没有是 true，有就把头几条写出来（check 没过时印的就是它） */
  const fine = (bad) => (bad.length ? `${bad.length} 处：${bad.slice(0, 6).join('；')}` : true);

  /** 列表、分支、主题几页的底下往底下的框淡出：离窗口底边不到这么远的看不清是本来就要的，不量 */
  const FADED = 130;
  let papers = [];
  /** 从设置「外观」里把每种纸读出来，各一份拉满、一份最透：以后多一种纸、最透的那头改了，这里跟着量 */
  const readPapers = async () => {
    const look = window.__look;
    const until = async (ok) => {
      for (let i = 0; i < 200 && !ok(); i++) await new Promise((done) => setTimeout(done, 10));
    };
    papers = [];
    for (const name of look.names()) {
      look.pick(name);
      await until(() => look.on() === name);
      for (const alpha of [look.slider().max, look.slider().min]) {
        look.commit(alpha);
        await until(() => look.shown() === `${alpha}%`);
        papers.push({ name: `${name} ${alpha}%`, layer: look.win().style.getPropertyValue('--paper-layer'), see: look.see() });
      }
    }
    return papers.length;
  };
  /** 窗口换成这一种，和在设置里拖一样；窗口后面是黑的那一头，图上看得出最难的时候是什么样 */
  const lay = (one) => {
    const win = q('.win');
    win.style.setProperty('--paper-layer', one.layer);
    win.toggleAttribute('data-paper-see', one.see);
    document.documentElement.style.background = `rgb(${window.__look.GLASS.front.后面黑.slice(0, 3)})`;
  };
  const grounds = () => {
    const look = window.__look;
    return look.colorsOf(q('.win')).flatMap((c) => Object.values(look.GLASS.front).map((glass) => look.over(c, glass)));
  };
  /** 这一页一共量到几处字 */
  let counted = 0;
  /** 这一块里要读的字，在现在这种纸上不到 4.5:1 的。底下垫着不透的块的（白卡片、按钮）和纸无关，不算；占位字、禁用的、退下去的陪衬、底下淡出去那一截也不算 */
  const faint = (selector) => {
    const look = window.__look;
    const root = q(selector);
    const bases = grounds();
    const low = new Map();
    const walker = document.createTreeWalker(root, NodeFilter.SHOW_TEXT);
    for (let node = walker.nextNode(); node; node = walker.nextNode()) {
      const el = node.parentElement;
      if (!node.nodeValue.trim() || !shown(el) || el.closest(':disabled, [data-dim], [aria-hidden=true], script, style')) continue;
      const range = new Range();
      range.selectNodeContents(node);
      const box = range.getBoundingClientRect();
      if (!box.width || box.bottom < 0 || box.top > innerHeight - FADED) continue;
      const above = [];
      let fade = 1;
      for (let one = el; one && !one.matches('.win'); one = one.parentElement) {
        const s = getComputedStyle(one);
        fade *= Number(s.opacity);
        const c = look.rgba(s.backgroundColor);
        if (c?.[3]) above.push(c);
      }
      if (fade < 0.05 || above.some((c) => c[3] === 1)) continue;
      const color = look.rgba(getComputedStyle(el).color);
      counted += 1;
      for (const base of bases) {
        const under = above.reduceRight((back, c) => look.over(c, back), base);
        const r = look.ratio(look.over([...color.slice(0, 3), color[3] * fade], under), under);
        const key = `${el.className?.toString().split(' ')[0] || el.closest('[class]')?.className.toString().split(' ')[0]} ${el.tagName.toLowerCase()}`;
        if (r < 4.5 && r < (low.get(key)?.r ?? 9)) low.set(key, { r, text: node.nodeValue.trim().slice(0, 12) });
      }
    }
    return [...low].map(([key, one]) => `${key}「${one.text}」${one.r}`);
  };
  /** 换成第几种纸（从 0 数起），回它叫什么；没有这一种回空的 */
  const layAt = (i) => (papers[i] ? (lay(papers[i]), papers[i].name.replace(/[ %]/g, '')) : '');
  /** 一个颜色离纸多远（OKLab，乘一百）：叶子靠颜色认，不靠明暗 */
  const lab = ([r, g, b]) => {
    const [x, y, z] = [r, g, b].map((v) => (v / 255 <= 0.04045 ? v / 255 / 12.92 : ((v / 255 + 0.055) / 1.055) ** 2.4));
    const l = Math.cbrt(0.4122214708 * x + 0.5363325363 * y + 0.0514459945 * z);
    const m = Math.cbrt(0.2119034982 * x + 0.6806995451 * y + 0.1073969566 * z);
    const s = Math.cbrt(0.0883024619 * x + 0.2817188376 * y + 0.6299787005 * z);
    return [0.2104542553 * l + 0.793617785 * m - 0.0040720468 * s, 1.9779984951 * l - 2.428592205 * m + 0.4505937099 * s,
      0.0259040371 * l + 0.7827717662 * m - 0.808675766 * s];
  };
  const apart = (a, b) => 100 * Math.hypot(...lab(a).map((v, i) => v - lab(b)[i]));
  /** 几档叶子、几档线、句子后面的标记，在现在这种纸上离纸最近的有多近 */
  const leaves = () => {
    const look = window.__look;
    const names = ['leaf-1', 'leaf-2', 'leaf-3', 'leaf-4', 'silk-1', 'silk-2', 'silk-3', 'mark-ok', 'mark-weak'];
    return Math.round(Math.min(...names.flatMap((name) => grounds().map((base) => apart(look.tok(`--c-kb-${name}`), base)))));
  };

  /** 该放完的动画都放完了。跟着滚动走的（钟不是整页那一个）、一直转的永远在放，不算 */
  const settled = () => !document.getAnimations().some((one) => one.timeline === document.timeline && one.playState === 'running'
    && one.effect.getTiming().iterations !== Infinity);

  /** 这一块在每种纸上都量一遍；量完停在最难的那一种上，好拍一张看。选错了地方、没几个字的也算没过 */
  const everyPaper = (selector) => {
    counted = 0;
    // 换纸时字色跟着换：不等它慢慢变过去，当场就量到换好的
    const still = document.head.appendChild(document.createElement('style'));
    still.textContent = '*, ::before, ::after { transition: none !important; }';
    const bad = papers.flatMap((one) => {
      lay(one);
      const near = leaves();
      return [...faint(selector), ...(near < 18 ? [`叶子离纸只有 ${near}`] : [])].map((what) => `${one.name} ${what}`);
    });
    lay(papers.find((one) => one.see && one.name.startsWith('米灰')) ?? papers.at(-1));
    getComputedStyle(q(selector)).color;
    still.remove();
    return fine(counted < papers.length * 8 ? [`${papers.length} 种纸一共只量到 ${counted} 处字`, ...bad] : bad);
  };

  // —— 图上的白线：拍一张这一屏，看真画出来的点
  /** 提示词墙每张配图底下那根白线和刻度，和紧挨着的点差几比一，各取最差的一处。分全白的图、很花的图、别的图；shot 是拍下的图（data: 网址） */
  const filmLines = async (shot) => {
    const look = window.__look;
    const img = new Image();
    img.src = shot;
    await img.decode();
    const pen = Object.assign(document.createElement('canvas'), { width: img.naturalWidth, height: img.naturalHeight }).getContext('2d');
    pen.drawImage(img, 0, 0);
    const dot = (x, y) => [...pen.getImageData(x, y, 1, 1).data.slice(0, 3)];
    const bright = (c) => look.ratio(c, [0, 0, 0]);
    const lows = {};
    for (const el of all('.kb-cuts[data-picture]')) {
      const line = el.firstElementChild.getBoundingClientRect();
      if (line.bottom > innerHeight - FADED || line.top < 60) continue;
      const src = q('img', el.parentElement).src;
      const kind = src.includes(encodeURIComponent('fill="white"')) ? '全白' : src.includes(encodeURIComponent('hsl(67 90%')) ? '很花' : '别的';
      const [left, top] = [Math.round(line.left), Math.round(line.top)];
      const ticks = all('u', el).map((u) => Math.round(u.getBoundingClientRect().left));
      // 线高一格：哪一行最亮就是它
      const mid = [3, 4, 5].map((d) => top + d).sort((a, b) => bright(dot(left + 2, b)) - bright(dot(left + 2, a)))[0];
      const near = [];
      for (let x = left + 1; x < line.right - 6; x += 2) {
        if (ticks.every((at) => Math.abs(at - x) > 2)) near.push(...[-2, 2].map((d) => look.ratio(dot(x, mid), dot(x, mid + d))));
      }
      for (const at of ticks) for (const y of [top + 1, top + 7]) near.push(...[-3, 3].map((d) => look.ratio(dot(at, y), dot(at + d, y))));
      lows[kind] = Math.min(lows[kind] ?? 99, ...near);
    }
    return lows;
  };

  return { readPapers, settled, everyPaper, layAt, filmLines };
})();
