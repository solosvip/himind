// 视频那面墙的检查用的小工具（promptFilms.sh）：接在 promptWallHelpers.js 后面，添到 window.__pp 上。
// 编的十四条照 filmSamples.ts 的先后从 0 数：0 纸船过港（六段，三十秒）、1 没分段的、3 剪得很碎的、4 折两行的、5 平台没给视频的、
// 6 还没下载的、10 一条里两段的、12 什么画面都没有的
Object.assign(window.__pp, (() => {
  const P = window.__pp, S = window.__shell, F = window.__fakeShell, { box } = P;
  const near = (a, b) => Math.abs(a - b) < 0.5;
  const all = (root, selector) => [...(root?.querySelectorAll(selector) ?? [])];
  const id = (n) => 300000 - n;
  const film = (n) => P.cell(id(n));
  const cuts = (n) => all(film(n), '.prompt-cut');
  const facts = (n) => film(n).querySelector('.prompt-film-facts').textContent;

  // 编的视频换成真能放的那段：pages/film.webm，三十秒，每五秒一种颜色。用 ffmpeg 做的（没有真内容）：六个 color 源
  // （0xb05c5c、0xb0975c、0x6fae63、0x5ca9ae、0x5c6fb0、0x9a5cb0，160×90，10 帧一秒，各五秒）接起来，-c:v libvpx -g 5 -b:v 20k
  const playable = async () => {
    const answer = await fetch(new URL('../pages/film.webm', location.href));
    if (!answer.ok) throw new Error(`检查用的那段视频没读到：${answer.status}`);
    F.prompts.film(URL.createObjectURL(new Blob([await answer.arrayBuffer()], { type: 'video/webm' })));
    return true;
  };
  // 要看停在哪一刻的：先不让它自己往下放
  const play = HTMLMediaElement.prototype.play;
  const freeze = () => { HTMLMediaElement.prototype.play = () => Promise.resolve(); return true; };
  const thaw = () => { HTMLMediaElement.prototype.play = play; return true; };

  // 哪里没对齐：一排左边顶到头，两条之间 24；一条里头尾顶到边，两截之间 4；差一点满的一排，右边也要顶到头；宽都是整数
  const crooked = () => {
    const wall = box(S.$('.prompt-wall')), rows = new Map(), out = [];
    for (const one of P.cells()) {
      const b = box(one), y = Math.round(b.y);
      rows.set(y, [...(rows.get(y) ?? []), { b, name: P.of(one).title, lines: all(one, '.prompt-strip-line') }]);
    }
    for (const some of rows.values()) {
      some.sort((a, c) => a.b.x - c.b.x).forEach(({ b, name, lines }, k) => {
        if (!near(b.x, k ? some[k - 1].b.right + 24 : wall.x)) out.push(['左', name, b.x]);
        for (const line of lines) {
          const its = box(line), parts = all(line, '.prompt-cut').map(box);
          parts.forEach((part, n) => {
            if (!near(part.x, n ? parts[n - 1].right + 4 : its.x)) out.push(['缝', name, n, part.x]);
            if (!Number.isInteger(part.w)) out.push(['不是整数', name, n, part.w]);
          });
          if (!near(parts.at(-1).right, its.right) || its.right > b.right + 0.5) out.push(['尾', name, parts.at(-1).right, its.right]);
        }
      });
      const { right } = some.at(-1).b;
      if (right > wall.right + 0.5 || (right > wall.right - wall.w * 0.2 && !near(right, wall.right))) out.push(['右', some.at(-1).name, wall.right - right]);
    }
    return out;
  };
  const tidy = () => crooked().length === 0 || JSON.stringify(crooked());
  // 一秒多宽，这几条都一样（连后面那条缝算）
  const evenSeconds = (...some) => {
    const each = some.map((n) => (box(film(n)).w + 24) / Math.max(5, P.of(film(n)).media[0].seconds));
    return Math.max(...each) - Math.min(...each) < 0.2 || JSON.stringify(each);
  };

  // 第几秒在哪：root 里的几截照时间段排着
  const place = (prompt, parts, seconds, down) => {
    const some = prompt.segments.length > 1 ? prompt.segments : [{ start: 0, end: 30 }], k = some.findIndex((one) => seconds < one.end), b = box(parts[k]);
    return `${Math.round(b.x + (b.w * (seconds - some[k].start)) / (some[k].end - some[k].start))} ${Math.round(Math.max(b.y, 90) + down)}`;
  };
  const spotOf = (n, seconds) => place(P.of(film(n)), cuts(n), seconds, 30);
  const footOf = (n) => { const b = box(film(n).querySelector('.prompt-film-foot')); return `${Math.round(b.x + 60)} ${Math.round(b.y + b.h / 2)}`; };
  // 每一截抬了多高；露出来的各是什么字；写着它的那一段原文
  const lifts = (n) => cuts(n).map((one) => Math.round(box(one).bottom - box(one.querySelector('.prompt-cut-front') ?? one).bottom));
  const said = (n) => cuts(n).map((one) => one.querySelector('.prompt-cut-words')?.textContent ?? '');
  const written = (n) => { const { text, segments } = P.of(film(n)); return segments.map(({ at, length }) => text.slice(at, at + length)); };

  // 浮出来的那一格：角上写着几分几秒，画面在第几秒；没浮出来是 null
  const loupe = () => {
    const one = S.$('.prompt-loupe[data-on]');
    return one && { clock: one.querySelector('span').textContent, seconds: one.querySelector('video').currentTime, ...box(one) };
  };

  // —— 展开的那块
  const open = (n) => P.open(id(n));
  const now = () => P.inside('video');
  const prompt = () => F.prompts.list.find((one) => one.title === P.title());
  const trackSpot = (seconds) => place(prompt(), all(P.panel(), '.prompt-track-cut'), seconds, 20);
  const clock = () => P.inside('.prompt-play-clock').textContent;
  // 画面在第几秒，底下那条胶片、右边的字、几分几秒说的都是同一处
  const together = () => {
    const { currentTime: at } = now(), k = prompt().segments.findIndex((one) => at < one.end);
    const lit = all(P.panel(), '.prompt-track-cut').findIndex((one) => 'on' in one.dataset);
    const beat = Number(P.inside('.prompt-beat[data-on]')?.dataset.beat ?? -1), whole = Math.floor(at + 0.001);
    const want = `${Math.floor(whole / 60)}:${String(whole % 60).padStart(2, '0')} / 0:30`;
    return (!now().seeking && k === lit && k === beat && clock() === want) || JSON.stringify({ at, k, lit, beat, clock: clock() });
  };
  // 正放到的那段字露在框里
  const litShown = () => {
    const part = box(P.inside('.prompt-beat[data-on]')), frame = box(P.inside('.prompt-box'));
    return (part.y >= frame.y - 1 && part.bottom <= frame.bottom + 1) || JSON.stringify([part, frame]);
  };
  return {
    film, cuts, facts, playable, freeze, thaw, tidy, evenSeconds, spotOf, footOf, lifts, said, written, loupe,
    openFilm: open, now, trackSpot, clock, together, litShown,
  };
})());
