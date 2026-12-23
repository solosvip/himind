# 网页检查：图文详情里「从备份恢复」（待定第 163 张，照推文详情的 restoreDetail.sh；browserCheck.sh 拼进来跑，假后台见 fakeDetailBackup.ts、fakeTidy.ts）。
# 看：小红书图文里只在备份里的图，打不开时替换图上字下面一颗「从备份恢复」（原网站的写「原图已不可访问」，本机打不开的写「本机文件已丢失」），
# 打得开的照常显示；字和按钮在图那一块里居中，量两种宽度；按钮点得到（不打开看大图）；图上右键「查看大图」下面多一项；
# 点了几张一起「正在恢复」、照整理备份的记法发一回，取回来当场换成图；视频笔记的视频本机读不出、只在备份里也一样（打开就换成替换图）；
# 抖音视频的详情（视频详情那一份）也一样，原网站已经拿不到的写「原视频已不可访问」。每个 ✓ 后面写着它防什么问题。
ab set viewport 1440 900 >/dev/null
open_shell "?sources=all&photos=4"
ab eval "$(cat <<'JS'
window.__nr = (() => {
  const S = window.__shell, F = () => window.__fakeShell, $ = S.$;
  const card = (id) => $(`.list-pane .note-card[data-item-id="${id}"]`);
  const d = (sel) => $(`.detail-pane .detail-body:not(.detail-ghost) ${sel}`);
  const slides = () => [...(d('.note-detail[data-phase=ready] .note-track')?.querySelectorAll('.note-slide') ?? [])];
  const lost = (box) => box?.querySelector('.picture-lost') ?? null;
  const label = (box) => { const one = lost(box); return (one?.matches('[role=img]') ? one : one?.querySelector('[role=img]'))?.textContent ?? ''; };
  const buttons = (box) => [...(lost(box)?.querySelectorAll('button') ?? [])].map((one) => one.textContent.trim());
  const button = (box, text) => [...(lost(box)?.querySelectorAll('button') ?? [])].find((one) => one.textContent.trim() === text);
  const shown = (box) => !lost(box) && !!box?.querySelector('.picture[data-phase=shown] img, .picture[data-phase=fading] img');
  const mid = (r) => (r.left + r.right) / 2, middle = (r) => (r.top + r.bottom) / 2;
  // 量：字、下面那一行在图那一块里水平居中，两行一起上下居中，隔 --sp-12；替换图铺满这一格
  const centered = (box) => {
    const one = lost(box), b = one.getBoundingClientRect(), cell = box.getBoundingClientRect(), gap = parseFloat(getComputedStyle(one).rowGap);
    const rows = [...one.children].map((r) => r.getBoundingClientRect());
    const token = parseFloat(getComputedStyle(document.documentElement).getPropertyValue('--sp-12'));
    const ok = rows.length >= 2 && gap === token && rows.every((r) => Math.abs(mid(r) - mid(b)) < 0.5)
      && Math.abs((rows[0].top + rows.at(-1).bottom) / 2 - middle(b)) < 0.5 && rows.slice(1).every((r, k) => Math.abs(r.top - rows[k].bottom - gap) < 0.5)
      && ['left', 'top', 'width', 'height'].every((k) => Math.abs(b[k] - cell[k]) < 0.5);
    return ok || JSON.stringify({ gap, token, box: [b.left, b.top, b.width, b.height], cell: [cell.left, cell.top, cell.width, cell.height],
      rows: rows.map((r) => [r.left, r.top, r.width, r.height]) });
  };
  // 点按钮正中，点到的就是它（不是铺在图上看大图的那颗透明按钮）
  const reachable = (box) => [...lost(box).querySelectorAll('button')].every((one) => {
    const r = one.getBoundingClientRect();
    return one.contains(document.elementFromPoint(mid(r), middle(r)));
  });
  const menu = () => S.$$('.menu:not([data-leaving]) .menu-item').map((one) => one.querySelector('.menu-name')?.textContent);
  const rightClick = (el) => { const r = el.getBoundingClientRect();
    return el.dispatchEvent(new MouseEvent('contextmenu', { bubbles: true, cancelable: true, clientX: r.left + 8, clientY: r.top + 8 })); };
  // 右键那一刻的现场：选中的字、焦点、开着和正在收起的菜单
  const scene = () => { const sel = getSelection(), focus = document.activeElement;
    return { selected: sel && !sel.isCollapsed ? sel.toString().slice(0, 40) : '', focus: focus ? `${focus.tagName}.${focus.className}`.slice(0, 60) : '',
      menus: document.querySelectorAll('.menu').length, leaving: document.querySelectorAll('.menu[data-leaving]').length }; };
  // 照后台的样子加一条小红书笔记：images 是详情里的图，files 是只在备份里的
  const put = (lead, images, files, video) => {
    const base = F().items.find((one) => one.source === 'xhs' && !one.trashed);
    const id = F().add({ authorHandle: base.author_handle, lead, wire: {
      source: 'xhs', url: 'https://www.xiaohongshu.com/explore/6a00000000000000000000' + String(F().items.length).padStart(2, '0'),
      author_id: base.author_id, author_name: base.author_name, avatar: base.avatar, note_count: images.length,
      ...(video ? { duration: '0:15' } : {}), stats: { likes: 120, replies: 0, reposts: null, views: null },
      media: [{ kind: video ? 'video' : 'image', width: images[0].width, height: images[0].height,
        thumb: F().picture(81, images[0].width, images[0].height) }] } });
    F().putNote({ id, text: lead, images, comments: [], ...(video ? { video } : {}) });
    F().detailBackup(id, files);
    return id;
  };
  const decided = () => F().backup.tidy.sent.filter((one) => one.path.endsWith('/decide'));
  return { card, d, slides, lost, label, buttons, button, shown, centered, reachable, menu, rightClick, scene, put, decided };
})();
JS
)" >/dev/null
R=window.__nr
B="window.__fakeShell.backup"
slides="$R.slides()"
open_card() {
  expect "新摆的那一条在卡片墙里（检查自己的准备）" "!!$R.card($1)"
  ab eval "$R.card($1).click(); true" >/dev/null
  expect "点开了这一条（检查自己的准备）" "!!$R.d('.note-detail[data-phase=ready]')"
}
ab eval "const at = new Date(Date.now() - 3600e3).toISOString(); Object.assign($B, { password: true, destinations: [
  { id: 't7', kind: 'folder', name: 'Samsung T7', location: '/Volumes/T7/himind备份', reachable: true, last_at: at, last_ok_at: at, last_result: 'ok' }
] }); true" >/dev/null
# 侧栏等来源计数回来才列全：先等「小红书」那一行出来再点（待定 169：CI 里一开头 0、1 秒就点，那一行还没画出来）
expect "侧栏里小红书那一行出来了（检查自己的准备）" "!!document.querySelector('.sb-nav [data-source=\"xhs\"]')"
ab eval "$S.\$('.sb-nav [data-source=\"xhs\"]').click(); true" >/dev/null

# —— 一条三张图：原网站拿不到的、本机打不开的都只在备份里，第三张好好的
ab eval "$R.one = $R.put('三张图里两张只在备份里', [
    { src: 'http://127.0.0.1:9/原网站没了.jpg', width: 1080, height: 1440, file: '1.webp', state: 'remote' },
    { src: '/没有这张/2.webp', width: 1080, height: 1440, file: '2.webp', state: 'done' },
    { src: window.__fakeShell.picture(83, 1080, 1440), width: 1080, height: 1440, file: '3.webp', state: 'done' }],
  { images: ['1.webp', '2.webp'], places: ['t7'] }); true" >/dev/null
open_card $R.one
expect "打不开的两张是替换图、字下面一颗「从备份恢复」：原网站的写「原图已不可访问」，本机的写「本机文件已丢失」；第三张照常显示（防：只露一块灰、没处点）" \
  "(() => { const s = $slides; return s.length === 3 && $R.label(s[0]) === '原图已不可访问' && $R.label(s[1]) === '本机文件已丢失'
    && $R.buttons(s[0]).join() === '从备份恢复' && $R.buttons(s[1]).join() === '从备份恢复' && $R.shown(s[2]); })()"
for width in 1440 1180; do
  ab set viewport $width 900 >/dev/null
  expect "$width 宽：替换图铺满图那一块，字和按钮水平居中、两行一起上下居中、隔一档间距（防：差一两个像素看着歪）" \
    "$slides.slice(0, 2).every((one) => $R.centered(one) === true)"
done
ab set viewport 1440 900 >/dev/null
check "替换图的底和推文详情的一样（防：图文这一块原来的浅灰底透出来，和推文的替换图两个样）" \
  "(() => { const probe = document.body.appendChild(Object.assign(document.createElement('i'), { style: 'background: var(--c-block)' }));
    const want = getComputedStyle(probe).backgroundColor, got = getComputedStyle(${slides}[0].querySelector('.picture')).backgroundColor;
    probe.remove(); return got === want || JSON.stringify({ got, want }); })()"
check "按钮点得到：盖在铺满图的看大图按钮上面（防：点了「从备份恢复」却打开看大图）" "$R.reachable(${slides}[0])"
# 右键没过时印出现场（待定 165、169：CI 里这两处右键偶发等满了也没出菜单，只印了 false）：菜单里实际是哪几项、
# 有没有正在收起的上一个菜单、右键有没有人接（dispatchEvent 回 false 是接了）、当时有没有选中的字（点在选中的字上让给系统菜单）、焦点在哪，
# 菜单开了又关的前后记下的事（shellHelpers.js 的 __menuLog：开了被什么关的）
settle  # 前面改过窗口大小、按过 Esc，压着的事晚到会把刚开的菜单关掉（待定第 165 张）
ab eval "window.__nrRight = $R.rightClick(${slides}[0].querySelector('.note-zoom')); window.__nrSel = $R.scene(); true" >/dev/null
expect "图上右键：「查看大图」下面一项「从备份恢复」" \
  "$R.menu().slice(0, 2).join() === '查看大图,从备份恢复'
    || JSON.stringify({ menu: $R.menu(), handled: window.__nrRight === false, at: window.__nrSel, now: $R.scene(), log: window.__menuLog() })"
ab press Escape >/dev/null
settle  # 前面改过窗口大小、按过 Esc，压着的事晚到会把刚开的菜单关掉（待定第 165 张）
ab eval "window.__nrRight = $R.rightClick(${slides}[2].querySelector('.note-zoom')); window.__nrSel = $R.scene(); true" >/dev/null
expect "好好的那张右键：没有「从备份恢复」，有「删除已下载的图片」（防：每张都说能从备份恢复）" \
  "($R.menu()[0] === '查看大图' && !$R.menu().includes('从备份恢复') && $R.menu().includes('删除已下载的图片'))
    || JSON.stringify({ menu: $R.menu(), handled: window.__nrRight === false, at: window.__nrSel, now: $R.scene(), log: window.__menuLog() })"
ab press Escape >/dev/null

# —— 点了：两张一起「正在恢复」，只发一回；取回来当场换成图
ab eval "$B.hold('restore'); $R.button(${slides}[0], '从备份恢复').click(); true" >/dev/null
expect "点了：两张一起写「正在恢复」（防：只有点的那一张在转，另一张还能点，重复发）" "$slides.slice(0, 2).every((one) => $R.buttons(one)[0] === '正在恢复')"
check "照整理备份的记法发一回：这一条的文件夹定成恢复" \
  "JSON.stringify($R.decided().map((one) => one.body.decisions.map((d) => d.choice)))  === JSON.stringify([['restore']])"
ab eval "$B.release('restore'); true" >/dev/null
# 后台取回来以后推送「这条变了」，详情再要一回就是存好的图（假后台照这样换上能打开的地址）
ab eval "window.__fakeShell.patchNote($R.one, { images: [0, 1, 2].map((k) => ({ src: window.__fakeShell.picture(83 + k, 1080, 1440), width: 1080, height: 1440,
  file: (k + 1) + '.webp', state: 'done' })) }); true" >/dev/null
expect "取回来了：两张当场换成图，替换图和按钮都没了（防：要关掉详情再打开才看得到）" "$slides.length === 3 && $slides.every((one) => $R.shown(one))"

# —— 视频笔记：视频本机打不开、只在备份里
ab eval "$R.two = $R.put('视频只在备份里', [{ src: window.__fakeShell.picture(86, 720, 1280), width: 720, height: 1280, file: '1.webp', state: 'done' }],
  { images: [], videos: ['2.mp4'], places: ['t7'] }, { src: '/没有这个/2.mp4', width: 720, height: 1280, file: '2.mp4', state: 'done' }); true" >/dev/null
open_card $R.two
video="$R.d('.note-video')"
# 播放器一打开就去读视频多长，读不出就知道放不了（和推文详情的视频一样），不用等点了播放
expect "视频读不出来：换成「本机文件已丢失」，字下面一颗「从备份恢复」，铺满视频那一块、居中（防：点了播放才发现放不了，播放器转着圈一直等）" \
  "!!$video && $R.label($video) === '本机文件已丢失' && $R.buttons($video).join() === '从备份恢复' && $R.centered($video) === true"
check "按钮点得到" "$R.reachable($video)"
check "视频笔记这块一样：播放区的深色底换掉了、有一圈细边" \
  "getComputedStyle($video.parentElement).backgroundColor === 'rgb(255, 255, 255)' && !$video.querySelector('.picture').hasAttribute('data-edge')"

# —— 抖音视频的详情（视频详情那一份）：视频本机读不出、只在备份里；原网站已经拿不到的
ab eval "$R.vid = (() => { const F = window.__fakeShell, base = F.items.find((one) => one.source === 'douyin' && !one.trashed);
  const put = (lead, k, state) => { const id = F.add({ authorHandle: base.author_handle, lead, wire: { source: 'douyin',
    url: 'https://www.douyin.com/video/77000000000000000' + k, author_id: base.author_id, author_name: base.author_name, avatar: base.avatar,
    duration: '0:15', stats: { likes: 1, replies: 0, reposts: 0, views: null },
    media: [{ kind: 'video', width: 1080, height: 1920, thumb: F.picture(k, 1080, 1920) }] } });
    F.putMedia({ id, kind: 'video', summary: lead, play: '/没有这个/' + k + '.mp4', ratio: { width: 1080, height: 1920 }, file: '2.mp4', state });
    return id; };
  const only = put('抖音视频只在备份里', 94, 'done');
  F.detailBackup(only, { images: [], videos: ['2.mp4'], places: ['t7'] });
  return { only, gone: put('抖音视频原网站已经没了', 95, 'gone') }; })(); true" >/dev/null
ab eval "$S.\$('.sb-nav [data-source=\"douyin\"]').click(); true" >/dev/null
expect "抖音的卡片墙里有这两条（检查自己的准备）" "!!$R.card($R.vid.only) && !!$R.card($R.vid.gone)"
ab eval "$R.card($R.vid.only).click(); true" >/dev/null
lost_video="$R.d('.video-detail .vd-lost')"
expect "抖音视频读不出来：换成「本机文件已丢失」，字下面一颗「从备份恢复」，铺满播放区、居中（防：只在备份里的抖音视频放不出来、没处恢复）" \
  "!!$lost_video && $R.label($lost_video) === '本机文件已丢失' && $R.buttons($lost_video).join() === '从备份恢复' && $R.centered($lost_video) === true"
check "按钮点得到" "$R.reachable($lost_video)"
check "占位和图片的一个样：白底、一圈细边，播放区的深色底换掉了（防：圆角边上露出深色的弧、整块和白纸分不开）" \
  "getComputedStyle($lost_video.parentElement).backgroundColor === 'rgb(255, 255, 255)' && !$lost_video.querySelector('.picture').hasAttribute('data-edge')"
ab eval "$R.card($R.vid.gone).click(); true" >/dev/null
expect "原网站已经拿不到的：写「原视频已不可访问」，没有「从备份恢复」（防：写成本机文件丢了、给一颗恢复不了的按钮）" \
  "!!$lost_video && $R.label($lost_video) === '原视频已不可访问' && $R.buttons($lost_video).length === 0"

# —— 拖进来的图片原件丢了：「处理」那一行不再写存了几张原图（和上面「本机文件已丢失」打架）
ab eval "$R.pics = (() => { const F = window.__fakeShell, two = F.items.filter((one) => one.source === 'image' && !one.trashed).slice(1, 3);
  F.patchNote(two[1].id, { images: [{ src: '/没有这个/1.png', width: 1200, height: 900, file: '照片.png', state: 'done', live: null }],
    backup: { folder: '收藏/图片/' + two[1].id, kinds: ['broken'], images: [], videos: [], original: true, places: [], restoring: false, problem: null } });
  return { ok: two[0].id, lost: two[1].id }; })(); true" >/dev/null
ab eval "$S.\$('.sb-nav [data-source=\"image\"]').click(); true" >/dev/null
expect "图片那一页有这两条（检查自己的准备）" "!!$R.card($R.pics.ok) && !!$R.card($R.pics.lost)"
ab eval "$R.card($R.pics.ok).click(); true" >/dev/null
proc="$R.d('.item-info [data-row=\"proc\"]')"
expect "原件在的图片：「处理」那一行写存了几张原图（检查自己的准备）" "!!$proc?.textContent.includes('张原图')"
ab eval "$R.card($R.pics.lost).click(); true" >/dev/null
expect "原件丢了的图片：写着「本机文件已丢失」，「处理」那一行不写存了原图（防：上面说丢了、下面说存好了）" \
  "!!$R.d('.picture-lost') && !!$proc && !$proc.textContent.includes('张原图')"
no_page_errors "图文详情里从备份恢复"
