// 合集的检查用的小工具（promptSets.sh）：接在 promptWallHelpers.js、promptTextsHelpers.js、promptEditsHelpers.js 后面，添到 window.__pp 上。
// 编的合集每类一个（setSamples.ts，?sets=24）：编号从 500000（图片）、510000（视频）、520000（文字）数起，第 n 条是第 n 个节气
Object.assign(window.__pp, (() => {
  const P = window.__pp, S = window.__shell, F = window.__fakeShell, { box } = P;
  const BASE = { image: 500000, video: 510000, text: 520000 };
  const twin = (id) => ({ id: id + 3000, url: 'https://example.com/twin', collection: '另一篇里的十二条' });

  // —— 墙上：收着的那几格；name 里的几个字认是哪一个
  const sets = () => S.$$('.prompt-wall [data-bundle][data-face]');
  const setOf = (name) => sets().find((one) => one.getAttribute('aria-label').includes(name));
  // 合集那一格写着的字上下都露全：没有一样比自己的框高，也没伸到那一格外面
  const wordsWhole = (cell) => {
    const all = [...cell.querySelectorAll('.prompt-set-words > *')], edge = box(cell.querySelector('.prompt-set-words'));
    return all.every((one) => one.scrollHeight <= one.clientHeight && box(one).y >= edge.y && box(one).bottom <= edge.bottom)
      || JSON.stringify([edge.h, ...all.map((one) => [one.scrollHeight, one.clientHeight])]);
  };
  // 摊开着的几块，从上往下；k 是第几块
  const trays = () => S.$$('.prompt-tray');
  const trayNames = () => trays().map((one) => one.querySelector('h3').textContent).join();
  const backOf = (tray) => box(tray.querySelector('.prompt-tray-back'));
  const kidsOf = (k = 0) => [...(trays()[k]?.querySelectorAll('[data-cell]') ?? [])];
  const trayButton = (label, k = 0) => trays()[k].querySelector(`[data-tray-top] [aria-label="${label}"]`);
  // 第 k 块在它那一排（或者上一块）的正下面，隔 gap；里面的都在这一块里、在名字那一行下面；外面的一条都没被它压着
  const sits = (k = 0, gap = 8) => {
    const tray = trays()[k];
    if (!tray) return '没摊开';
    const wall = box(S.$('.prompt-wall')), its = backOf(tray), name = box(tray.querySelector('h3')), out = [];
    const outside = S.$$('.prompt-wall [data-cell]').filter((one) => !one.closest('.prompt-tray')).map(box);
    const over = [...outside, ...trays().slice(0, k).map(backOf)].filter((b) => b.y < its.y).map((b) => b.bottom);
    if (kidsOf(k).map(box).some((b) => b.y < name.bottom || b.bottom > its.bottom || b.x < wall.x - 0.5 || b.right > wall.right + 0.5)) out.push('里面的出了这一块');
    if (outside.some((b) => b.bottom > its.y + 0.5 && b.y < its.bottom - 0.5)) out.push('压着外面的');
    if (Math.round(its.y - Math.max(...over)) !== gap) out.push(`上面隔着 ${its.y - Math.max(...over)}`);
    return out.length === 0 || out.join();
  };
  // 头上那一行在工具栏下面、在窗口里
  const topSeen = (k = 0) => { const b = box(trays()[k].querySelector('h3')); return (b.y >= 70 && b.bottom < innerHeight - 40) || `${b.y}`; };
  // 摊开的那几条一样宽
  const sameWide = () => { const all = kidsOf().map((one) => box(one).w); return (all.length > 5 && Math.max(...all) - Math.min(...all) < 1.5) || all.join(); };

  // —— 名单：另编一个合集挨着头一个；一个合集里的全没有画面；从头一个合集里拿走一条
  const addTwin = (kind) => {
    const ids = Array.from({ length: 12 }, (_, n) => BASE[kind] + n);
    F.prompts.change(ids.map((id) => id + 3000), (was) => {
      const at = was.findIndex((one) => one.id === ids[0]);
      return [...was.slice(0, at), ...was.filter((one) => ids.includes(one.id)).map((one) => ({ ...one, ...twin(one.id) })), ...was.slice(at)];
    });
  };
  const strip = (kind) => {
    const its = (one) => one.kind === kind && !!one.collection;
    F.prompts.change(P.list().filter(its).map((one) => one.id), (was) => was.map((one) => (its(one) ? { ...one, media: [] } : one)));
  };
  const drop = (id) => F.prompts.change([id], (was) => was.filter((one) => one.id !== id));
  const idAt = (kind, n) => BASE[kind] + n;

  // —— 文字那一列：合集那一行、它摊开的那几条、右边的目录
  const row = () => S.$('.prompt-name[data-bundle]');
  const kidNames = () => S.$$('.prompt-names-in .prompt-name').length;
  const picks = () => S.$$('.prompt-read [data-pick]');
  // 目录里第 n 条（从 0 数）往哪儿指：题目上，或者它右头的「复制」上；这会儿露着「复制」的、写着「已复制」的各是第几条
  const pickSpot = (n, copy = false) => {
    const b = box(copy ? picks()[n].nextElementSibling : picks()[n]);
    return `${Math.round(copy ? b.x + b.w / 2 : b.x + 90)} ${Math.round(b.y + b.h / 2)}`;
  };
  const rowsWhere = (test) => picks().filter((one) => test(one.nextElementSibling)).map((one) => one.firstElementChild.textContent).join();
  const pickReady = () => rowsWhere((copy) => getComputedStyle(copy).opacity === '1');
  const pickSaid = () => rowsWhere((copy) => copy.textContent === '已复制');
  // 停在合集那一行上：只有它是黑的，右边是目录
  const onRow = () => {
    const on = S.$$('.prompt-name[data-on]'), its = on.length === 1 && on[0] === row();
    return (its && S.$('.prompt-read')?.dataset.bundle === row().dataset.bundle) || JSON.stringify([on.length, on[0]?.textContent]);
  };
  // 指着合集那一行，等右边换成它的目录；页面还在动时指的不算，隔一会儿再动一下，最多 6 秒
  const pointRow = async () => {
    for (let k = 0; k < 120 && onRow() !== true; k++) {
      const b = box(row()), spot = { clientX: b.x + 30, clientY: Math.round(b.y + 14) + (k % 2) };
      document.elementFromPoint(spot.clientX, spot.clientY).dispatchEvent(new PointerEvent('pointermove', { bubbles: true, ...spot }));
      await new Promise((done) => setTimeout(done, 50));
    }
    return onRow();
  };
  // 出处那一行末尾的合集名：点得了的是按钮，废纸篓里的只写着
  const homeName = () => S.$$('.prompt-unfold:not([data-gone]) .prompt-meta .prompt-from, .prompt-read .prompt-meta .prompt-from').at(-1);
  return {
    sets, setOf, wordsWhole, trays, trayNames, kidsOf, trayButton, sits, topSeen, sameWide, addTwin, strip, drop, idAt,
    bundleRow: row, kidNames, picks, pickSpot, pickReady, pickSaid, onRow, pointRow, homeName,
  };
})());
