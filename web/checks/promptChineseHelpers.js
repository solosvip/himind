// 外文提示词看中文的检查用的小工具（promptChinese.sh）：接在墙、视频、改动那三份后面，添到 window.__pp 上（视频那份的 said 和改动那份的重名，改动的放后面）
Object.assign(window.__pp, (() => {
  const P = window.__pp, S = window.__shell, { box } = P;
  // 正看着的那一条：墙上展开的那块，文字那一类是右边那一栏
  const side = () => P.panel() ?? S.$('.prompt-read');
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
  const beats = () => [...side().querySelectorAll('.prompt-beat[data-beat]')];
  return { side, shows, face, copy, written, turned, acts, spots, oneRow, textTop, rolled, beats };
})());
