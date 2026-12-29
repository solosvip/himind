// 改提示词的检查用的小工具（promptEdits.sh）：接在 promptWallHelpers.js 后面，添到 window.__pp 上
Object.assign(window.__pp, (() => {
  const P = window.__pp, S = window.__shell, F = window.__fakeShell, { box } = P;
  const live = (selector) => S.$$(`${selector}:not([data-leaving])`);
  // 一条提示词画在哪：墙上的一格，文字那一类的题目
  const drawn = (id) => S.$(`.prompt-wall .prompt-cell [data-prompt="${id}"], .prompt-names [data-prompt="${id}"]`);
  const one = (id) => P.list().find((each) => each.id === id);

  // —— 菜单：打开着的那几层里写着什么、哪项打着勾、点一项
  const nameOf = (each) => each.querySelector('.menu-name').textContent;
  const items = () => P.menu().map(nameOf);
  const checked = () => P.menu().filter((each) => each.getAttribute('aria-checked') === 'true').map(nameOf).join();
  const pick = (label) => P.menu().find((each) => nameOf(each) === label).click();
  const rightOn = (id) => P.right(drawn(id));
  // 在右边那一栏的全文头一行上点右键：回这一页自己接了没有
  const rightText = () => {
    const words = document.createRange();
    words.selectNodeContents(S.$('.prompt-read .prompt-text'));
    const line = [...words.getClientRects()].find((each) => each.width > 40), where = { clientX: line.left + 20, clientY: line.top + line.height / 2 };
    return !S.$('.prompt-read .prompt-text').dispatchEvent(new MouseEvent('contextmenu', { bubbles: true, cancelable: true, ...where }));
  };

  // 最近一回叫后台整理时说的话
  const gathered = () => F.sent.filter((each) => each.type === 'request' && each.path === '/v1/prompts/gather').at(-1)?.body;

  // —— 起名、改名的小面板；贴着那一格、整个露在窗口里
  const sheet = () => live('.panel').map((each) => each.querySelector('.name-panel')).find(Boolean) ?? null;
  const field = () => sheet()?.querySelector('input') ?? null;
  const save = () => [...sheet().querySelectorAll('button')].at(-1);
  const beside = (el) => {
    const [p, at] = [box(live('.panel')[0]), box(el)], shown = p.x >= 0 && p.right <= innerWidth && p.y >= 0 && p.bottom <= innerHeight;
    return (shown && p.x < at.right && p.right > at.x) || JSON.stringify([p, at]);
  };

  // —— 换图的小面板：每一格读屏念什么、圈着哪一张、最底下（还在等的时候是正中）那一句、摆在哪、有没有盖住 el
  const swapping = () => live('.panel').find((each) => each.querySelector('.swap-panel')) ?? null;
  const choices = () => [...(swapping()?.querySelectorAll('.swap-cell') ?? [])];
  const called = (each) => each.getAttribute('aria-label');
  const choice = (name) => choices().find((each) => called(each) === name);
  const ringed = () => choices().filter((each) => each.getAttribute('aria-pressed') === 'true').map(called).join();
  const swapSays = () => swapping()?.querySelector('.swap-panel-wait, .swap-panel-note')?.textContent ?? '';
  const swapAt = () => { const { x, y, w, h } = box(swapping()); return [x, y, w, h].map(Math.round); };
  const apart = (el) => {
    const [p, at] = [box(swapping()), box(el)];
    return p.right <= at.x || p.x >= at.right || p.bottom <= at.y || p.y >= at.bottom || JSON.stringify([p, at]);
  };
  // 第 n 格从整张上裁出来的，正好是它自己那一块
  const cropped = (n) => {
    const { tile, width } = F.prompts.pictures(one(P.idOf(P.cells()[0]))).choices[n];
    const [whole, cell] = [choices()[n].querySelector('.picture'), choices()[n]].map(box);
    const by = whole.w / width, left = (cell.x - whole.x) / by, top = (cell.y - whole.y) / by;
    const fits = left >= tile.x - 1 && top >= tile.y - 1 && left + cell.w / by <= tile.x + tile.width + 1 && top + cell.h / by <= tile.y + tile.height + 1;
    return fits || JSON.stringify([tile, left, top, cell.w / by, cell.h / by]);
  };
  // 这一条换上了能换的第 n 张：记下了，墙上画的也是它
  const wears = (id, n, pictures = F.prompts.pictures) => {
    const own = one(id), { src } = pictures(own).choices[n].media[0], face = [...(drawn(id)?.querySelectorAll('.picture[data-on] > img') ?? [])].at(-1);
    return (own.media[0].src === src && face?.src === src) || JSON.stringify([own.media[0].url, own.media[0].src === src, face?.src === src]);
  };

  // —— 提示条：最新的一条写着什么、上面有哪几颗、点一颗
  const buttons = () => [...(live('.toast').at(-1)?.querySelectorAll('button') ?? [])];
  const said = () => live('.toast').at(-1)?.querySelector('.toast-message').textContent ?? '';
  const offers = () => buttons().map((each) => each.textContent).join();
  const tapToast = (label) => buttons().find((each) => each.textContent === label).click();

  // —— 侧栏：label 那一行、写着几条、行尾那颗按钮、正写着名字的那一行
  const scope = (label) =>
    S.$$('.sb-scope [data-prompt-scope]').find((each) => !each.closest('[inert]') && each.querySelector('.nav-row-label').textContent === label) ?? null;
  const count = (label) => Number(scope(label)?.textContent.replace(/\D/g, '') || 0);
  const more = (label) => scope(label).closest('.sb-cat')?.querySelector('.sb-more') ?? null;
  const naming = () => S.$('.sb-scope .sb-edit');
  const rowTop = (label) => Math.round(box(scope(label)).y);

  // —— 废纸篓：里面是哪几条、墙上面那一句、这一页上写着 label 的按钮、弹出来问的
  const binned = () => P.list().filter((each) => each.trashed).map((each) => each.id).join();
  const toBin = (some) => {
    const ids = some.map((each) => each.id), trashed = new Date().toISOString();
    F.prompts.change(ids, (was) => was.map((each) => (ids.includes(each.id) ? { ...each, trashed } : each)));
  };
  const binLine = () => S.$('.prompt-bin')?.textContent ?? '';
  const button = (label) => S.$$('.prompt-pane button').find((each) => each.textContent === label);
  const asks = () => live('.confirm-backdrop')[0]?.querySelector('.confirm').textContent ?? '';
  return {
    drawn, one, items, checked, pick, rightOn, rightText, gathered, sheet, field, save, beside, said, offers, tapToast,
    swapping, choices, called, choice, ringed, swapSays, swapAt, apart, cropped, wears,
    scope, count, more, naming, rowTop, binned, toBin, binLine, button, asks,
  };
})());
