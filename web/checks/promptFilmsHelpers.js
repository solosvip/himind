// 视频、前端那两面墙的检查用的小工具（promptFilms.sh）：接在 promptWallHelpers.js 后面，添到 window.__pp 上。
// 编的十四条照 filmSamples.ts 的先后从 0 数：0 纸船过港（六段，三十秒）、1 没分段的、2 竖的、3 剪得很碎的、5 平台没给视频的、
// 6 还没下载的、10 一条里两段的、12 什么画面都没有的、13 方的。前端的、一套的直接写编号：460000 起往下、480000
Object.assign(window.__pp, (() => {
  const P = window.__pp, S = window.__shell, F = window.__fakeShell, { box } = P;
  const near = (a, b) => Math.abs(a - b) < 0.5;
  const all = (root, selector) => [...(root?.querySelectorAll(selector) ?? [])];
  const id = (n) => (n > 1000 ? n : 300000 - n);
  const film = (n) => P.cell(id(n));
  // 名字底下那一行写着什么；画面分几格；底下那条细线断成几截
  const facts = (n) => film(n).querySelector('.prompt-film-foot > span:last-child').textContent;
  const panes = (n) => all(film(n), '.prompt-shot-part').length;
  const parts = (n) => all(film(n), '.prompt-rule > i').map(box);

  // 编的视频换成真能放的那段：pages/film.webm，三十秒，每五秒一种颜色。用 ffmpeg 做的（没有真内容）：六个 color 源
  // （0xb05c5c、0xb0975c、0x6fae63、0x5ca9ae、0x5c6fb0、0x9a5cb0，160×90，10 帧一秒，各五秒）接起来，-c:v libvpx -g 5 -b:v 20k
  const playable = async () => {
    const answer = await fetch(new URL('../pages/film.webm', location.href));
    if (!answer.ok) throw new Error(`检查用的那段视频没读到：${answer.status}`);
    F.prompts.film(URL.createObjectURL(new Blob([await answer.arrayBuffer()], { type: 'video/webm' })));
    return true;
  };

  // 哪里没对齐：一排几格照这一栏多宽分，格子一样大、画面 16:9，左右顶到边，左右隔 16、上下隔 28；宽都是整数
  const crooked = () => {
    const wall = box(S.$('.prompt-wall')), columns = Math.max(1, Math.round(wall.w / 330)), rows = new Map(), out = [];
    const wide = (wall.w + 16) / columns - 16;
    for (const one of P.cells()) {
      const b = box(one), y = Math.round(b.y), high = box(one.querySelector('.prompt-shot')).h;
      rows.set(y, [...(rows.get(y) ?? []), b]);
      if (!Number.isInteger(b.w) || Math.abs(b.w - wide) > 1 || Math.abs(high - (wide * 9) / 16) > 1) out.push(['大小', P.of(one).title, b.w, high]);
    }
    const tops = [...rows.keys()].sort((a, b) => a - b);
    tops.forEach((y, row) => {
      const some = rows.get(y).sort((a, b) => a.x - b.x);
      some.forEach((b, k) => near(b.x, k ? some[k - 1].right + 16 : wall.x) || out.push(['左', row, k, b.x]));
      if (row < tops.length - 1 && !(some.length === columns && near(some.at(-1).right, wall.right))) out.push(['右', row, some.length, wall.right]);
      if (row && Math.round(y - rows.get(tops[row - 1])[0].bottom) !== 28) out.push(['上下', row, y]);
    });
    return out;
  };
  const tidy = () => crooked().length === 0 || JSON.stringify(crooked());
  // 细线每一截的长短就是那几秒的长短
  const evenSeconds = (n) => {
    const each = P.of(film(n)).segments.map((one, k) => parts(n)[k].w / (one.end - one.start));
    return Math.max(...each) - Math.min(...each) < 1 || JSON.stringify(each);
  };

  // 往哪儿指：画面上从左数几成的地方、细线上的第几秒（三十秒的）、名字
  const at = (x, y) => `${Math.round(x)} ${Math.round(y)}`;
  const spotOf = (n, across = 0.5) => { const b = box(film(n).querySelector('.prompt-shot')); return at(b.x + b.w * across, Math.max(b.y, 90) + 40); };
  const ruleSpot = (n, seconds) => { const b = box(film(n).querySelector('.prompt-rule')); return at(b.x + (b.w * seconds) / 30, b.y + 1); };
  const footOf = (n) => { const b = box(film(n).querySelector('.prompt-film-foot')); return at(b.x + 60, b.y + b.h / 2); };
  // 墙上那一格正放着的：放到第几秒；没在放的是 null
  const live = (n) => {
    const one = film(n).querySelector('.prompt-live[data-on]');
    return one && { at: one.currentTime, quiet: one.muted, paused: one.paused };
  };
  // 第几秒在哪一段：那一行该写着几分几秒、在演什么
  const clockOf = (seconds) => `${Math.floor(seconds / 60)}:${String(Math.floor(seconds) % 60).padStart(2, '0')}`;
  const saysAt = (n, seconds) => { const one = P.of(film(n)).segments.find(({ end }) => seconds < end); return clockOf(one.start) + one.line; };
  // 放到哪，细线就黑到哪，底下写着的就是那几秒
  const follows = (n) => {
    const now = live(n), rule = film(n).querySelector('.prompt-rule-played');
    if (!now) return '没在放';
    const wide = box(rule).w, dark = (wide - parseFloat(getComputedStyle(rule).clipPath.split(' ')[1])) / wide;
    return (Math.abs(dark - now.at / 30) < 0.02 && facts(n) === saysAt(n, now.at)) || JSON.stringify({ at: now.at, dark, says: facts(n) });
  };
  const playing = () => S.$$('.prompt-wall video').length;

  // —— 展开的那块
  const open = (n) => P.open(id(n));
  const now = () => P.inside('video');
  const prompt = () => F.prompts.list.find((one) => one.title === P.title());
  const trackSpot = (seconds) => {
    const { segments } = prompt(), k = segments.findIndex((one) => seconds < one.end), b = box(all(P.panel(), '.prompt-track-cut')[k]);
    return `${Math.round(b.x + (b.w * (seconds - segments[k].start)) / (segments[k].end - segments[k].start))} ${Math.round(b.y + 20)}`;
  };
  const clock = () => P.inside('.prompt-play-clock').textContent;
  // 画面在第几秒，底下那条胶片、那句在演什么、右边的字、几分几秒说的都是同一处
  const together = () => {
    const { currentTime: at } = now(), { segments } = prompt(), k = segments.findIndex((one) => at < one.end);
    const lit = all(P.panel(), '.prompt-track-cut').findIndex((one) => 'on' in one.dataset), says = P.inside('.prompt-play-say').textContent;
    const beat = Number(P.inside('.prompt-beat[data-on]')?.dataset.beat ?? -1), want = `${clockOf(at + 0.001)} / 0:30`;
    return (!now().seeking && k === lit && k === beat && clock() === want && says === (segments[k].line ?? ''))
      || JSON.stringify({ at, k, lit, beat, clock: clock(), says });
  };
  // 正放到的那段字露在框里
  const litShown = () => {
    const part = box(P.inside('.prompt-beat[data-on]')), frame = box(P.inside('.prompt-box'));
    return (part.y >= frame.y - 1 && part.bottom <= frame.bottom + 1) || JSON.stringify([part, frame]);
  };
  // 一套的最上面那一排
  const stepNames = () => all(P.panel(), '.prompt-step-go').map((one) => one.textContent).join();
  const stepNow = () => P.inside('.prompt-step-go[aria-current]')?.textContent;
  return {
    film, facts, panes, parts, playable, tidy, evenSeconds, spotOf, ruleSpot, footOf, live, saysAt, follows, playing,
    openFilm: open, now, trackSpot, clock, together, litShown, stepNames, stepNow,
  };
})());
