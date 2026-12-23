# 网页检查：详情里「从备份恢复」（browserCheck.sh 拼进来跑，备份整理第 10 张，照用户点过头的小样；假后台见 fakeDetailBackup.ts、fakeTidy.ts）。
# 看：只在备份里的图、视频，替换图上字下面一颗「从备份恢复」（原网站没了写「原图已不可访问」，本机打不开的写「本机文件已丢失」），视频的旁边
# 「在 X 上查看」；字和按钮在格子里居中，量两种宽度；按钮点得到（不打开看大图）；图上右键「查看大图」下面多一项，看大图里的替换图也有这颗按钮；
# 点了整条的几处一起「正在恢复」，取回来当场换成图，列表那一格也换；备份硬盘没连上写「连接「Samsung T7」后自动恢复」，连上以后自己接着；
# 没成写原因、能重试。每个 ✓ 后面写着它防什么问题。
ab set viewport 1440 900 >/dev/null
open_shell ""
ab eval "$(cat <<'JS'
window.__rd = (() => {
  const S = window.__shell, F = () => window.__fakeShell;
  const rowOf = (id) => S.$('.item-row[data-item-id="' + id + '"]');
  const openRow = (id) => rowOf(id)?.dispatchEvent(new MouseEvent('click', { bubbles: true, cancelable: true }));
  const detail = () => S.$('.detail-pane .detail-body:not(.detail-ghost) .tweet-detail[data-phase=ready]');
  const cells = () => [...(detail()?.querySelectorAll('.tw-media-stack .tw-media-cell') ?? [])];
  const lost = (cell) => cell?.querySelector('.picture-lost') ?? null;
  const label = (cell) => { const box = lost(cell); return (box?.matches('[role=img]') ? box : box?.querySelector('[role=img]'))?.textContent ?? ''; };
  const buttons = (cell) => [...(lost(cell)?.querySelectorAll('button') ?? [])].map((one) => one.textContent.trim());
  const button = (cell, text) => [...(lost(cell)?.querySelectorAll('button') ?? [])].find((one) => one.textContent.trim() === text);
  const note = (cell) => lost(cell)?.querySelector('.restore-note')?.textContent ?? '';
  const shown = (cell) => !lost(cell) && !!cell.querySelector('.picture[data-phase=shown] img, .picture[data-phase=fading] img');
  const mid = (r) => (r.left + r.right) / 2, middle = (r) => (r.top + r.bottom) / 2;
  // 量：字、下面那一行在格子里水平居中，几行一起上下居中，行和行隔 --sp-12；一行里的几样上下居中（按钮和按钮、小钟和字）
  const centered = (cell) => {
    const box = lost(cell), b = box.getBoundingClientRect(), gap = parseFloat(getComputedStyle(box).rowGap);
    const rows = [...box.children].map((one) => one.getBoundingClientRect());
    const token = parseFloat(getComputedStyle(document.documentElement).getPropertyValue('--sp-12'));
    const inside = [...box.querySelectorAll('.restore-actions, .restore-note')]
      .map((row) => [...row.children].map((one) => middle(one.getBoundingClientRect())));
    const ok = rows.length >= 2 && gap === token && rows.every((r) => Math.abs(mid(r) - mid(b)) < 0.5)
      && Math.abs((rows[0].top + rows.at(-1).bottom) / 2 - middle(b)) < 0.5 && rows.slice(1).every((r, k) => Math.abs(r.top - rows[k].bottom - gap) < 0.5)
      && inside.every((row) => row.every((y) => Math.abs(y - row[0]) < 0.5));
    return ok || JSON.stringify({ gap, token, box: [b.left, b.top, b.width, b.height], rows: rows.map((r) => [r.left, r.top, r.width, r.height]), inside });
  };
  // 点按钮正中，点到的就是它（不是盖在整格上看大图的那颗透明按钮）；先滚到看得见，屏幕外面哪儿都点不到
  const reachable = (cell) => [...lost(cell).querySelectorAll('button')].every((one) => {
    one.scrollIntoView({ block: 'center' });
    const r = one.getBoundingClientRect();
    return one.contains(document.elementFromPoint(mid(r), middle(r)));
  });
  const menu = () => S.$$('.menu:not([data-leaving]) .menu-item').map((one) => one.querySelector('.menu-name')?.textContent);
  const rightClick = (cell) => {
    const zoom = cell.querySelector('.tw-media-zoom'), r = zoom.getBoundingClientRect();
    return zoom.dispatchEvent(new MouseEvent('contextmenu', { bubbles: true, cancelable: true, clientX: r.left + 8, clientY: r.top + 8 }));
  };
  const gone = (w, h, kind = 'image') => ({ kind, width: w, height: h, thumb: null, gone: true });
  const lostInList = (id) => [...(rowOf(id)?.querySelectorAll('.tw-media-cell') ?? [])].filter((one) => !!one.querySelector('.picture-lost')).length;
  // 摆一条：list 是列表那一行的图，media 是详情里的，files 是只在备份里的
  const put = (handle, text, list, media, files) => {
    const id = F().add({ authorHandle: handle, lead: text, wire: { media: list } });
    const it = F().items.find((one) => one.id === id);
    F().setDetail(id, { id, source: 'x', url: it.url, saved_at: it.saved_at, file: '/Users/me/himind资料库/收藏/X/@' + handle + '/内容.md',
      root: { id: '1', url: it.url, author_handle: handle, author_name: handle, text, published_at: it.published_at, quote: [], media },
      thread: [], comments: [] });
    F().detailBackup(id, files);
    return id;
  };
  const decided = () => F().backup.tidy.sent.filter((one) => one.path.endsWith('/decide'));
  return { rowOf, openRow, detail, cells, lost, label, buttons, button, note, shown, centered, reachable, menu, rightClick, gone, lostInList, put, decided };
})();
JS
)" >/dev/null
R=window.__rd
B="window.__fakeShell.backup"
D="window.__fakeShell.backup.tidy"
# 新摆的那一条等它在列表里画出来再点开（刚摆下去那一下还没有那一行，点了白点）
open_item() {
  expect "新摆的那一条在列表里（检查自己的准备）" "!!$R.rowOf($1)"
  ab eval "$R.openRow($1); true" >/dev/null
}
opened="window.__fakeShell.sent.filter((m) => m.type === 'open').map((m) => m.url)"
cells="$R.cells()"
ab eval "const at = new Date(Date.now() - 3600e3).toISOString(); Object.assign($B, { password: true, destinations: [
  { id: 't7', kind: 'folder', name: 'Samsung T7', location: '/Volumes/T7/himind备份', reachable: true, last_at: at, last_ok_at: at, last_result: 'ok' }
] }); true" >/dev/null

# —— 一条收藏：原网站没了的图、本机打不开的图、只剩封面的视频，都只在备份里
ab eval "$R.one = $R.put('lena_layout', '版式参考：瑞士海报的网格、杂志内页的留白，最后是讲字距的视频',
  [$R.gone(1600, 1000), $R.gone(1200, 1200), $R.gone(1280, 720, 'video')],
  [{ kind: 'image', width: 1600, height: 1000, state: 'gone', file: 'grid.jpg', error: '原网站上已没有此文件（404），原内容可能已被删除' },
   { kind: 'image', width: 1200, height: 1200, state: 'done', src: '/没有这张/spread.jpg', file: 'spread.jpg' },
   { kind: 'video', width: 1280, height: 720, state: 'gone', file: 'kerning.jpg', link: 'https://x.com/lena_layout/status/1/video/1' }],
  { images: ['grid.jpg', 'spread.jpg', 'kerning.jpg'], places: ['t7'] }); true" >/dev/null
open_item $R.one
expect "三格都是替换图、字下面一颗「从备份恢复」：原网站没了的写「原图已不可访问」，本机打不开的写「本机文件已丢失」（防：本机丢了的只露一块灰、没处点）" \
  "(() => { const c = $cells; return c.length === 3 && $R.label(c[0]) === '原图已不可访问' && $R.label(c[1]) === '本机文件已丢失'
    && $R.buttons(c[0]).join() === '从备份恢复' && $R.buttons(c[1]).join() === '从备份恢复'; })()"
expect "视频那一格：「原视频已不可访问」，「从备份恢复」和「在 X 上查看」并排，整块不再是去 X 的链接（防：点按钮也跳去 X）" \
  "(() => { const c = ${cells}[2]; return $R.label(c) === '原视频已不可访问' && $R.buttons(c).join() === '从备份恢复,在 X 上查看' && !c.querySelector('a.tw-video'); })()"
for width in 1440 1180; do
  ab set viewport $width 900 >/dev/null
  expect "$width 宽：字和按钮在格子里水平居中、两行一起上下居中、隔一档间距，并排的两颗上下对齐（防：差一两个像素看着歪）" \
    "$cells.length === 3 && $cells.every((one) => $R.centered(one) === true)"
done
ab set viewport 1440 900 >/dev/null
check "按钮点得到：盖在整格看大图那颗透明按钮上面（防：点了「从备份恢复」却打开看大图）" "$cells.every((one) => $R.reachable(one))"
ab eval "$R.button(${cells}[2], '在 X 上查看').click(); true" >/dev/null
expect "点「在 X 上查看」：交给浏览器打开 X 上的这段视频" "$opened.at(-1) === 'https://x.com/lena_layout/status/1/video/1'"
settle  # 前面「按钮点得到」把按钮滚到正中，那一下滚动晚到会把刚开的菜单关掉（待定第 165 张）
ab eval "window.__rdRight = $R.rightClick(${cells}[0]); true" >/dev/null
# 没过时印出菜单里实际是哪几项、有没有正在收起的上一个菜单、右键有没有人接（dispatchEvent 回 false 是接了）、那一格当时写的什么
# （待定第 165 张：CI 偶发没过只印了 false），菜单开了又关的前后记下的事（shellHelpers.js 的 __menuLog：开了被什么关的）
expect "图上右键：「查看大图」下面一项「从备份恢复」" \
  "(() => { const m = $R.menu(), c = ${cells}[0]; return m.slice(0, 2).join() === '查看大图,从备份恢复' || JSON.stringify({
    menu: m, leaving: document.querySelectorAll('.menu[data-leaving]').length, handled: window.__rdRight === false,
    label: c && $R.label(c), buttons: c && $R.buttons(c), log: window.__menuLog() }); })()"
ab press Escape >/dev/null
ab eval "${cells}[0].querySelector('.tw-media-zoom').click(); true" >/dev/null
expect "看大图里的替换图也有「从备份恢复」" \
  "(() => { const one = document.querySelector('.qv:not([data-leaving]) .qv-lost'); return one?.querySelector('button')?.textContent.trim() === '从备份恢复'; })()"
ab press Escape >/dev/null
expect "Esc 关掉看大图" "!document.querySelector('.qv')"

# —— 点了：整条的几处一起「正在恢复」，只发一回、两类照这一条有的发；取回来当场换成图
ab eval "$B.hold('restore'); $R.button(${cells}[0], '从备份恢复').click(); true" >/dev/null
expect "点了：三处一起写「正在恢复」（防：只有点的那一格在转，另两格还能点，重复发）" "$cells.every((one) => $R.buttons(one)[0] === '正在恢复')"
check "照整理备份的记法发一回：这一条的文件夹定成恢复" \
  "JSON.stringify($R.decided().map((one) => one.body))
    === JSON.stringify([{ decisions: [{ kind: 'only', folder: '收藏/X/@lena_layout/' + $R.one, choice: 'restore' }] }])"
settle  # 前面「按钮点得到」把按钮滚到正中，那一下滚动晚到会把刚开的菜单关掉（待定第 165 张）
ab eval "$R.rightClick(${cells}[0]); true" >/dev/null
expect "在恢复的时候右键没有「从备份恢复」" "$R.menu()[0] === '查看大图' && !$R.menu().includes('从备份恢复')"
ab press Escape >/dev/null
ab eval "$B.release('restore'); true" >/dev/null
expect "取回来了：三格当场换成图，替换图和按钮都没了（防：要关掉详情再打开才看得到）" "$cells.length === 3 && $cells.every((one) => $R.shown(one))"
expect "列表那一行的几格也换成图" "$R.lostInList($R.one) === 0"

# —— 备份硬盘没连上：写等哪一个，连上以后自己接着
ab eval "$B.destinations[0].reachable = false; $R.two = $R.put('away_case', '硬盘没连上时点恢复', [$R.gone(1600, 900)],
  [{ kind: 'image', width: 1600, height: 900, state: 'gone', file: 'a.jpg' }], { images: ['a.jpg'], places: ['t7'] }); true" >/dev/null
open_item $R.two
expect "打开第二条：「从备份恢复」" "$cells.length === 1 && $R.buttons(${cells}[0]).join() === '从备份恢复'"
ab eval "$R.button(${cells}[0], '从备份恢复').click(); true" >/dev/null
expect "硬盘没连上：写「连接「Samsung T7」后自动恢复」，不再有按钮（防：一直转圈，用户不知道在等什么）" \
  "$R.note(${cells}[0]) === '连接「Samsung T7」后自动恢复' && $R.buttons(${cells}[0]).length === 0"
for width in 1440 1180; do
  ab set viewport $width 900 >/dev/null
  expect "$width 宽：等着的那一行和字一起居中，小钟和字上下对齐" "$R.centered(${cells}[0]) === true"
done
ab set viewport 1440 900 >/dev/null
ab eval "$B.destinations[0].reachable = true; $D.kick(); true" >/dev/null
expect "硬盘连上了：自己接着恢复，图当场出来" "$cells.length === 1 && $R.shown(${cells}[0])"

# —— 没成：写原因，能重试
ab eval "$R.three = $R.put('fail_case', '备份里也没有的', [$R.gone(1200, 900)],
  [{ kind: 'image', width: 1200, height: 900, state: 'gone', file: 'b.jpg' }], { images: ['b.jpg'], places: ['t7'] });
  $D.restoreFail['收藏/X/@fail_case/' + $R.three] = '备份中没有此文件'; true" >/dev/null
open_item $R.three
expect "打开第三条：「从备份恢复」" "$cells.length === 1 && $R.buttons(${cells}[0]).join() === '从备份恢复'"
ab eval "$R.button(${cells}[0], '从备份恢复').click(); true" >/dev/null
expect "没成：写「未能恢复：备份中没有此文件」，按钮改成「重试」（防：一直写正在恢复）" \
  "$R.note(${cells}[0]) === '未能恢复：备份中没有此文件' && $R.buttons(${cells}[0]).join() === '重试' && $R.centered(${cells}[0]) === true"
steady "$R.decided().length"
ab eval "window.__rdSent = $R.decided().length; $R.button(${cells}[0], '重试').click(); true" >/dev/null
expect "点「重试」：再发一回，又没成照样写原因" "$R.decided().length === window.__rdSent + 1 && $R.note(${cells}[0]) === '未能恢复：备份中没有此文件'"

# —— 视频本身（在窗口里放的那种）只在备份里：替换图上一样两颗
ab eval "$R.four = $R.put('video_case', '视频只在备份里', [$R.gone(1280, 720, 'video')],
  [{ kind: 'video', width: 1280, height: 720, state: 'gone', file: 'v.jpg', link: 'https://x.com/video_case/status/1/video/1',
     video: { file: 'v.mp4', state: 'gone', lines: 720, qualities: [] } }], { images: ['v.jpg'], videos: ['v.mp4'], places: ['t7'] });
  true" >/dev/null
open_item $R.four
expect "在窗口里放的视频拿不到了：「原视频已不可访问」，「从备份恢复」「在 X 上查看」并排、居中" \
  "(() => { const c = ${cells}[0]; return !!c && $R.label(c) === '原视频已不可访问' && $R.buttons(c).join() === '从备份恢复,在 X 上查看' && $R.centered(c) === true; })()"
no_page_errors "详情里从备份恢复"
