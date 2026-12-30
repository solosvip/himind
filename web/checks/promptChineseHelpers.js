// 外文提示词看中文的检查用的小工具（promptChinese.sh）：接在墙、视频、改动那三份后面，添到 window.__pp 上
Object.assign(window.__pp, (() => {
  const P = window.__pp, S = window.__shell, F = window.__fakeShell, { box } = P;
  // 正看着的那一条：墙上展开的那块
  const side = () => P.panel();
  const swap = () => side()?.querySelector('.prompt-swap') ?? null;
  // 那颗现在写着什么：原文、中文、正在翻译35%；不能换着看的写「没有」
  const shows = () => (swap()?.querySelector('.prompt-swap-busy') ?? swap()?.querySelector('[aria-checked="true"]'))?.textContent ?? '没有';
  const face = (label) => [...swap().querySelectorAll('[role="radio"]')].find((one) => one.textContent === label).click();

  const copy = () => side().querySelector('.prompt-copy').click();

  // 全文写着的；换好了：盖着的旧的那份也收走了
  const written = () => side().querySelector('.prompt-text').textContent;
  const turned = (label, text) => (!S.$('.prompt-turn') && shows() === label && written() === text) || JSON.stringify([shows(), written().slice(0, 30)]);

  // 按钮那一排：各在哪、是不是一行；全文从哪开始
  const acts = () => [...side().querySelector('.prompt-acts').children].filter((one) => one.offsetWidth);
  const spots = () => acts().map((one) => { const b = box(one); return [b.x, b.y, b.w].map(Math.round).join(); }).join(' ');
  const oneRow = () => new Set(acts().map((one) => { const b = box(one); return Math.round(b.y + b.h / 2); })).size === 1;
  const textTop = () => Math.round(box(side().querySelector('.prompt-box')).y);

  // 全文滚到几成（0～1）
  const rolled = (to) => {
    const frame = side().querySelector('.prompt-box'), range = frame.scrollHeight - frame.clientHeight;
    if (to !== undefined) frame.scrollTop = Math.round(range * to);
    return frame.scrollTop / range;
  };
  // 文字那一类：墙上那一格露着的头几个字；往下读到全文的几成（照工具栏下面那一行）；把一条变成十二倍长
  const peeked = (id) => P.cell(id).querySelector('.prompt-peek').textContent.slice(0, 8);
  // 展开的那块上面的（连它自己那一排）各在哪：下面的跟着那块变高变矮，不算
  const upper = () => P.cells().filter((one) => !('belowA' in one.dataset || 'belowB' in one.dataset))
    .map((one) => [one.dataset.cell, ...Object.values(box(one)).map(Math.round)].join(':')).join(' ');
  const readTo = () => { const b = box(side().querySelector('.prompt-text')); return (70 - b.y) / b.h; };
  const lengthen = (id) => {
    const more = (text) => Array(12).fill(text).join('\n\n');
    const long = (one) => ({ ...one, text: more(one.text), chinese: { ...one.chinese, text: more(one.chinese.text) } });
    F.prompts.change([id], (was) => was.map((one) => (one.id === id ? long(one) : one)));
  };
  const beats = () => [...side().querySelectorAll('.prompt-beat[data-beat]')];
  return { side, shows, face, copy, written, turned, acts, spots, oneRow, textTop, rolled, peeked, upper, readTo, lengthen, beats };
})());
