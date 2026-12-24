# 设置「备份」里的「整理备份」：开页、装上小工具（$W；$B、$D 是假外框里的备份和差异）、摆好两个备份位置和三十来处编的差异。
# tidy.sh（样子和点一遍）、tidyScale.sh（五千处的快慢，在「网页规模」那台跑）共用，browserCheck.sh 引进来
open_tidy_page() {
  open_settings_page
  B="window.__fakeShell.backup"
  D="window.__fakeShell.backup.tidy"
  ab eval "$(cat <<'JS'
window.__td = (() => {
  const $ = (s, root = document) => root.querySelector(s), $$ = (s, root = document) => [...root.querySelectorAll(s)];
  const box = (el) => el.getBoundingClientRect();
  const near = (a, b) => Math.abs(a - b) < 0.6;
  const DAY = 86400000;
  const sources = ['x', 'youtube', 'xhs', 'x', 'x'];
  // 编一条：仅在备份的第 3、13、23 条整条删了，第 7、17 条原网站也没了，第 0 条以前选了只留在备份；都在 T7，单数的也在 OSS
  const item = (kind, i) => {
    const source = sources[i % sources.length], video = source === 'youtube';
    return {
      kind, folder: `收藏/${kind}/${i}`, id: i % 10 === 3 ? undefined : 100 + i, source, title: `${kind} 第 ${i} 条收藏`,
      images: video ? 0 : (i % 4) + 1, videos: video ? 1 : 0, whole: kind === 'only' && i % 10 === 3, bytes: (i + 1) * 1_000_000,
      at: new Date(Date.now() - (i + 1) * DAY).toISOString(), lost: kind === 'only' && i % 10 === 7, places: i % 2 ? ['d1', 'd2'] : ['d1'],
      ...(kind === 'only' && i === 0 ? { choice: 'keep' } : {}),
    };
  };
  const make = (only = 30) => [
    ...Array.from({ length: only }, (_, i) => item('only', i)),
    { ...item('broken', 1), title: '丢了一张图' },
    { ...item('broken', 2), title: '备份里也没有', places: [] },
    ...Array.from({ length: 3 }, (_, i) => item('local', i)),
    item('updated', 0),
  ];
  const sheet = () => $('.sheet[aria-label="整理备份"]:not([data-leaving])');
  const body = () => $('.sheet-body.tidy', sheet() ?? undefined);
  // 四类一排：名字和后面的浅灰数字（数字画在 data-count 上）
  const kinds = () => $$('.tidy-stage > .segmented button', sheet()).map((b) => `${b.textContent.trim()}${b.dataset.count ?? ''}`);
  const rows = () => $$('.tidy-stage > .tidy-list .tidy-row', sheet());
  const titles = () => rows().map((r) => $('.tidy-row-title', r).textContent);
  const row = (title) => rows().find((r) => $('.tidy-row-title', r).textContent === title);
  const tag = (title) => $('.tidy-choice .tag-label', row(title))?.textContent ?? null;
  const pick = (title) => $('.tidy-row-main', row(title)).click();
  // 按着 ⇧ 点一行
  const shift = (title) => $('.tidy-row-main', row(title)).dispatchEvent(new MouseEvent('click', { bubbles: true, shiftKey: true }));
  const all = () => $('.tidy-all', sheet());
  // 这一类（筛过的）一共几条：照「全选 N 条」读（长列表只画看得见的几十行，数画出来的不算）
  const count = () => Number((all() ?? $('.tidy-total', sheet()))?.textContent.match(/\d+/)?.[0]);
  const bar = () => $('.tidy-bar-text', sheet())?.textContent ?? null;
  const act = (name) => $$('.tidy-bar button', sheet()).find((b) => b.textContent === name);
  const foot = () => $('.sheet-foot .sheet-note', sheet())?.textContent ?? '';
  const button = (name) => $$('.sheet-foot button', sheet()).find((b) => b.textContent.trim() === name);
  const kind = (name) => $$('.tidy-stage > .segmented button', sheet()).find((b) => b.textContent.startsWith(name));
  const select = (label) => $(`.sheet [aria-label^="${label}"]`);
  const steps = () => $$('.step-bar-step', sheet()).map((s) => s.dataset.state ?? '');
  const run = (name) => $(`.tidy-run-row[data-row="${name}"]`, sheet());
  const runText = (name) => $('.tidy-run-desc', run(name))?.textContent ?? null;
  const runMark = (name) => $('.status-mark', run(name))?.dataset.state ?? null;
  const plans = () => $$('.tidy-stage > .tidy-list .tidy-row', sheet()).map((r) => [$('.tidy-row-title', r).textContent, $('.tidy-plan', r).textContent]);
  const toasted = (text) => $$('.toast').some((t) => t.textContent.includes(text));
  const backupRow = (name) => $(`.settings [data-row="${name}"]`);
  const backupText = (name) => [backupRow(name)?.querySelector('.set-label')?.textContent, backupRow(name)?.querySelector('.set-desc')?.textContent];
  const sent = () => window.__fakeShell.backup.tidy.sent;
  // 窗口小的时候：列表至少露两行半，横着没有东西伸出去，三件事的小字没被截断、不压着右边的选择
  const roomy = (list) => box(list).height >= 2.5 * 52 + 8 - 0.5;
  const inside = () => {
    const s = sheet();
    return $$('*', s).every((el) => box(el).right <= box(s).right + 0.5 || !el.getClientRects().length || el.closest('.tidy-list'));
  };
  const whole = () => $$('.tidy-run-desc', sheet()).every((el) => el.scrollWidth <= el.clientWidth) && (() => {
    const seg = $('.tidy-run-row .segmented', sheet());
    return !seg || box($('.tidy-run-text', run('从备份删除'))).right <= box(seg).left + 0.5;
  })();
  // 确认那一步下面按怎么处理分开看的那一排
  const shownAs = () => $$('.tidy-tools .segmented button', sheet()).map((b) => `${b.textContent.trim()}${b.dataset.count ?? ''}`);
  const showAs = (name) => $$('.tidy-tools .segmented button', sheet()).find((b) => b.textContent.trim().startsWith(name)).click();
  const when = (name) => $$('.tidy-run-row .segmented button', sheet()).find((b) => b.textContent.trim() === name);
  // 7 天以后是哪天（照 dateText：不是今年的带年份）
  const day = () => {
    const at = new Date(Date.now() + 7 * DAY), year = at.getFullYear() === new Date().getFullYear() ? '' : `${at.getFullYear()}年`;
    return `${year}${at.getMonth() + 1}月${at.getDate()}日`;
  };
  // 窗口、内容、按钮那一排、最右那颗按钮的位置（换步时不能动）
  const frame = () => {
    const s = sheet(), right = $$('.sheet-foot button', s).at(-1);
    return JSON.stringify([s, $('.sheet-body', s), $('.sheet-foot', s), right].map((el) => {
      const b = box(el);
      return [b.top, b.bottom, el === right ? b.right : b.left];
    }));
  };
  // 这一步滑进来的那一下放完了（换步时新的一步从右边滑 --t-swap 那么久；机器慢时量在半路上差几像素）
  const settled = () => $('.sheet-stage', sheet())?.getAnimations().length === 0;
  // 一行里的勾、图标、右边的标签（或做完写的）都在行的正中，行 52 高
  const middle = (one) => {
    const r = box(one), mid = (r.top + r.bottom) / 2;
    const parts = ['.check-box', '.tidy-row-main > .icon', '.tidy-choice .tag', '.tidy-plan'].map((s) => $(s, one)).filter(Boolean);
    return near(r.height, 52) && parts.every((el) => near((box(el).top + box(el).bottom) / 2, mid));
  };
  // 来源、类型弹出来的菜单里的几项
  const menuItems = () => $$('.menu:not([data-leaving]) [role=menuitemradio], .menu:not([data-leaving]) [role=menuitem]');
  const menuItem = (text) => menuItems().find((m) => m.textContent.trim() === text);
  return { $, $$, box, near, make, item, sheet, body, kinds, rows, titles, row, tag, pick, shift, all, bar, act, foot, button, kind, select, steps,
    run, runText, runMark, plans, menuItems,
    toasted, backupRow, backupText, sent, menuItem, count, roomy, inside, whole, shownAs, showAs, when, day, frame, settled, middle };
})();
JS
  )" >/dev/null
  W="window.__td"
  ab eval "const at = new Date(Date.now() - 3 * 3600e3).toISOString(); Object.assign($B, { password: true, destinations: [
    { id: 'd1', kind: 'folder', name: 'T7', location: '/Volumes/T7/himind备份', reachable: true, last_at: at, last_ok_at: at, last_result: 'ok' },
    { id: 'd2', kind: 's3', name: 'OSS', location: '阿里云 OSS · cn-hangzhou · b/himind', reachable: true, last_at: at, last_ok_at: at, last_result: 'ok' } ] });
    $D.items = $W.make()" >/dev/null
}
