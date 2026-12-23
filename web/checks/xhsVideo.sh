# 网页检查：小红书的视频笔记（小红书这条线第 06 张；browserCheck.sh 拼进来跑，自己开页、用 browserCheck.sh 里的 open_shell 和 $S）。
# 后台存视频笔记时那一行写一张（note_count 1）、配图是视频（封面当缩略图）、时长（duration「0:15」）；卡片右下角写时长、没有「1/几」。
# 点开：图那个位置是视频，形状照视频的比例（竖屏 9:16），整个露在详情里、左右居中；没放时露封面，点了放起来。
# 排法照视频详情（2026-12-16 用户在小样里选「和抖音、视频文件一样」）：视频在上面、往下滚时停在工具栏下面跟着缩，作者那一行从它底下滚过；
# 铺满窗口时也不左右排。
# 「⋯」和右键里有下载、导出、删除已下载的（对齐公众号原版里的视频）；最后是详情里的文字稿（第 08 张）。等后台回话才画出来的一律用 expect。每个 ✓ 后面写着它防什么问题。
ab set viewport 1440 900 >/dev/null
open_shell "?sources=all"
ab eval "$(cat <<'JS'
window.__xv = (() => {
  const S = window.__shell, F = () => window.__fakeShell, $ = S.$;
  const card = (id) => $(`.list-pane .note-card[data-item-id="${id}"]`);
  const d = (sel) => $(`.detail-pane .detail-body:not(.detail-ghost) ${sel}`);
  const frame = () => d('.note-video');
  const video = () => frame()?.querySelector('video');
  const rows = () => [...document.querySelectorAll('.menu:not([data-leaving]) .menu-item')];
  const names = () => rows().map((one) => one.querySelector('.menu-name')?.textContent);
  const item = (label) => rows().find((one) => one.querySelector('.menu-name')?.textContent === label);
  // 「⋯」：没开始放时是封面右下角那颗，放起来以后在控制栏上
  const more = () => frame()?.querySelector('.player-cover-more, .player-more');
  // 最近一回叫下载、删除的（之后窗口还会问现在怎样，不看那些）
  const asked = (path) => JSON.stringify(F().mediaFiles.asked.filter((one) => one.path === path).at(-1));
  const state = () => frame()?.dataset.state;
  const right = () => { const v = video(), r = v.getBoundingClientRect();
    v.dispatchEvent(new MouseEvent('contextmenu', { bubbles: true, cancelable: true, clientX: r.left + 20, clientY: r.top + 20 })); return true; };
  const box = (el) => el.getBoundingClientRect();
  const wait = (ms) => new Promise((done) => setTimeout(done, ms));
  const page = () => $('.detail-pane .detail-body:not(.detail-ghost) > .scroller');
  // 等页面跟上刚才那一下滚动：播放区连着 3 帧位置、大小都不变才量，最多等 2 秒（和 media.sh 的一样，机器忙时滚动、重画会晚）
  const settle = async () => {
    // 只认真画过的帧：机器很挤时 0.1 秒里一帧都没画，量到的还是老样子，不算停稳（待定第 205 张）
    const frame = () => Promise.race([new Promise((done) => requestAnimationFrame(() => done(true))), wait(100)]);
    let last = '', same = 0;
    for (let n = 0; n < 120 && same < 3; n++) {
      const drawn = await frame();
      const r = d('.vd-player').getBoundingClientRect(), now = [r.left, r.top, r.width, r.height].join();
      same = drawn && now === last ? same + 1 : 0;
      last = now;
    }
  };
  // 从头滚到底，每停一下量播放区（和 media.sh 的 walk 一样量）：上沿一直在工具栏下面同一处；高 = 原来的高减去滚过的、最矮半个看得见的高；
  // 宽按比例、居中；没缩到底时作者那一行紧跟着它的下沿
  const walk = async (r) => {
    const sc = page(), bad = [], seen = [], px = S.px;
    const top0 = parseFloat(getComputedStyle(sc).paddingTop) + px('--list-top') + px('--wall-top');
    const vis = () => sc.clientHeight - parseFloat(getComputedStyle(sc).paddingTop);
    const head = d('.note-author'), m = box(head).top - box(d('.vd-player')).bottom;
    for (const want of [0, 150, 400, 1e5]) {
      sc.scrollTop = want; await wait(120);
      // 对不上就再量，最多 5 秒：机器很挤时连着几帧都没重画，看着像停稳了、其实还没动（待定第 205 张）
      const until = performance.now() + 5000;
      let said, size;
      do {
        await settle(); said = [];
        const s = Math.round(sc.scrollTop), pl = box(d('.vd-player')), col = box(d('.vd-pad')), base = box(sc).top;
        const big = Math.min(col.width / r, vis() - px('--video-title-room')), h = Math.max(Math.min(big, vis() / 2), big - s);
        const gap = box(head).top - pl.bottom, mid = pl.left + pl.width / 2 - (col.left + col.width / 2);
        size = `滚 ${s}：${Math.round(pl.width)}×${Math.round(pl.height)}`;
        if (Math.abs(pl.top - base - top0) > 1) said.push(`滚 ${s} 时上沿在 ${Math.round(pl.top - base)}，应该 ${top0}`);
        if (Math.abs(pl.height - h) > 1) said.push(`滚 ${s} 时高 ${Math.round(pl.height)}，应该 ${Math.round(h)}`);
        if (Math.abs(pl.width - pl.height * r) > 1) said.push(`滚 ${s} 时 ${Math.round(pl.width)}×${Math.round(pl.height)} 不是视频的比例`);
        if (Math.abs(mid) > 1) said.push(`滚 ${s} 时偏离中线 ${mid.toFixed(1)}`);
        if (big - s > vis() / 2 && Math.abs(gap - m) > 1) said.push(`滚 ${s} 时作者那一行离它下沿 ${Math.round(gap)}，应该 ${Math.round(m)}`);
      } while (said.length && performance.now() < until);
      bad.push(...said); seen.push(size);
    }
    if (s0(sc)) bad.push('滚过去以后回不到顶');
    return bad.length ? [...bad, seen.join('，')] : [];
  };
  const s0 = (sc) => { sc.scrollTop = 0; return sc.scrollTop !== 0; };
  const full = async (on) => { if ((S.detail() === 'full') !== on) { S.fullKey(); await wait(900); } return true; };
  // 照后台的样子加一条小红书视频笔记：只写几张、时长、配图（视频，封面当缩略图），不写 note（那是假外框给新原型那几条的整份卡片数据）
  const add = (src) => {
    const base = F().items.find((one) => one.source === 'xhs' && !one.trashed);
    const cover = F().picture(91, 720, 1280);
    const id = F().add({ authorHandle: base.author_handle, lead: '虚构的视频笔记', wire: {
      source: 'xhs', url: 'https://www.xiaohongshu.com/explore/6a0000000000000000000002', author_id: base.author_id, author_name: base.author_name,
      avatar: base.avatar, note_count: 1, duration: '0:15', stats: { likes: 34000, replies: 2, reposts: null, views: null },
      media: [{ kind: 'video', width: 720, height: 1280, thumb: cover }] } });
    const comments = [...Array(12).keys()].map((n) => ({ name: `看海的人 ${n + 1}`, avatar: null, text: '在哪个海边？傍晚几点去合适。', time: '1天前', likes: n, self: false }));
    F().putNote({ id, text: '傍晚六点的那十五秒。', images: [{ src: cover, width: 720, height: 1280, file: '1.webp', state: 'remote' }], comments,
      video: { src, width: 720, height: 1280, file: '2.mp4', state: 'remote' } });
    window.__xvId = id;
    return id;
  };
  return { card, d, frame, video, names, item, more, asked, state, right, box, add, walk, full };
})();
window.__shell.sampleClip().then((src) => window.__xv.add(src));
true
JS
)" >/dev/null
V=window.__xv
expect "拿到了一小段能放的视频、存进来一条视频笔记（检查自己的准备）" "typeof window.__xvId === 'number'"
expect "侧栏里小红书那一行出来了（检查自己的准备）" "!!$S.\$('.sb-nav [data-source=\"xhs\"]')"
ab eval "$S.\$('.sb-nav [data-source=\"xhs\"]').click()" >/dev/null
expect "小红书的卡片墙里有这一条（检查自己的准备）" "!!$V.card(window.__xvId)"
check "卡片右下角写时长「0:15」、没有「1/几」（防：视频笔记看着和图文一样，不知道是视频）" \
  "(() => { const c = $V.card(window.__xvId), dur = c.querySelector('.card-dur'), img = c.querySelector('.card-img');
    if (!dur || dur.textContent !== '0:15' || c.querySelector('.card-count')) return false;
    const a = $V.box(dur), b = $V.box(img);
    return a.right <= b.right && a.bottom <= b.bottom && a.left > b.left + b.width / 2 && a.top > b.top + b.height / 2; })()"
ab eval "$V.card(window.__xvId).click()" >/dev/null
expect "点开：图那个位置是视频，不是一张张翻的图（防：视频笔记点开只有一张封面）" "!!$V.frame() && !$V.d('.note-dots') && !!$V.video()"
expect "没放时露封面、正中一颗播放圈（防：黑乎乎一块不知道能放）" \
  "!!$V.frame().querySelector('.player-poster img') && !!$V.frame().querySelector('.player-start')"
check "形状照视频的比例：竖屏 9:16（防：照图文夹成 3:4，两边垫黑、画面变小）" \
  "(() => { const r = $V.box($V.frame()); return Math.abs(r.width / r.height - 720 / 1280) < 0.01; })()"
check "整个视频露在详情里、不出底边（防：竖屏视频铺满宽，高过一屏，控制栏看不见）" \
  "(() => { const f = $V.box($V.frame()), p = $V.box($S.\$('.detail-pane')); return f.top >= p.top && f.bottom <= p.bottom + 0.5; })()"
check "视频左右居中（防：窄了以后贴在左边）" \
  "(() => { const f = $V.box($V.frame()), m = $V.box($V.d('.note-detail')); return Math.abs((f.left - m.left) - (m.right - f.right)) <= 1; })()"
check "视频在停在顶上的播放区里、不左右排（防：还是图文那样，用户选的是和抖音、视频文件一样）" \
  "!!$V.frame().closest('.vd-stage') && !$V.d('.note-detail').hasAttribute('data-side')"
check "视频和作者那一行之间空 sp-16，和图文的图下面一样（防：两个上边距叠成一个只剩 8，停住那一层下沿的淡出蒙在头像上）" \
  "(() => { const gap = $V.box($V.d('.note-author')).top - $V.box($V.d('.vd-player')).bottom; return Math.abs(gap - $S.px('--sp-16')) < 0.5 || gap; })()"
check "分栏：往下滚时视频停在工具栏下面，滚多少缩多少、最矮半个窗口高，按 9:16、居中，作者那一行紧跟着它（防：视频跟着滚走，边看评论边放看不见）" \
  "(async () => { const bad = await $V.walk(720 / 1280); return !bad.length || JSON.stringify(bad); })()"
ab eval "$V.full(true)" >/dev/null
expect "铺满窗口：照样不左右排，视频在上、字在下（防：铺满时变回左右两栏）" \
  "$S.detail() === 'full' && !!$V.frame()?.closest('.vd-stage') && !$V.d('.note-detail').hasAttribute('data-side')"
check "铺满窗口：一样停在工具栏下面、跟着缩" "(async () => { const bad = await $V.walk(720 / 1280); return !bad.length || JSON.stringify(bad); })()"
ab eval "$V.full(false)" >/dev/null
expect "回到分栏（检查自己的准备）" "$S.detail() !== 'full' && !!$V.frame()"

# —— 播放器上的下载、导出、删除（对齐公众号原版里的视频）：详情说了这个视频叫「2.mp4」、还没下
expect "详情说了这个视频叫什么、没下：播放器认得是哪个文件（检查自己的准备）" "$V.state() === 'remote' && !!$V.more()"
ab eval "$V.more().click()" >/dev/null
expect "「⋯」里有「下载视频」「导出视频」，没有「删除已下载的视频」（防：推文、公众号的视频能下能导，小红书的不能）" \
  "$V.names().includes('下载视频') && $V.names().includes('导出视频') && !$V.names().includes('删除已下载的视频')"
ab eval "window.__fakeShell.mediaFiles.held = true; $V.item('下载视频').click()" >/dev/null
expect "点「下载视频」：叫后台下这一条里的这个文件，马上写在下" \
  "$V.asked('/v1/media/download') === JSON.stringify({ path: '/v1/media/download', ids: [window.__xvId], file: '2.mp4' }) && $V.state() === 'pending'"
ab eval "$V.more().click()" >/dev/null
expect "在下：「⋯」里写「正在下载」、点不了（防：点两回排两回）" "$V.item('正在下载')?.disabled === true && !$V.names().includes('下载视频')"
ab press Escape >/dev/null
ab eval "window.__fakeShell.mediaFiles.held = false" >/dev/null
expect "下好了：后台说这一条变了，播放器跟着改成存好了（防：一直写正在下载）" "$V.state() === 'done'"
ab eval "$V.right()" >/dev/null
expect "下好的在视频上右键：菜单最前面是带图标的「导出视频」「删除已下载的视频」" \
  "JSON.stringify($V.names().slice(0, 2)) === JSON.stringify(['导出视频', '删除已下载的视频']) \
   && ['导出视频', '删除已下载的视频'].every((label) => !!$V.item(label).querySelector('.menu-icon'))"
ab eval "$V.item('删除已下载的视频').click()" >/dev/null
expect "点「删除已下载的视频」：叫后台删这个文件，播放器改回没下" \
  "$V.asked('/v1/media/remove') === JSON.stringify({ path: '/v1/media/remove', ids: [window.__xvId], file: '2.mp4' }) && $V.state() === 'remote'"
ab eval "$V.more().click()" >/dev/null
expect "删了以后「⋯」里又是「下载视频」（防：还写着删除，点了删个空）" "$V.names().includes('下载视频') && !$V.names().includes('删除已下载的视频')"
ab eval "window.__xvExports = window.__fakeShell.settings.exports.started.length; $V.item('导出视频').click()" >/dev/null
expect "点「导出视频」：叫后台导这一个视频，只有一档（几 p 写 0），名字照作者和日期起（防：导成整条、名字乱码）" \
  "(() => { const all = window.__fakeShell.settings.exports.started, one = all.at(-1);
    return all.length === window.__xvExports + 1 && JSON.stringify(one.ids) === JSON.stringify([window.__xvId]) && one.format === 'video'
      && one.video.file === '2.mp4' && one.video.lines === 0 && /^(@\\S+|视频)( \\d{4}-\\d{2}-\\d{2})?$/.test(one.video.name); })()"

# —— 点画面放起来（真点，脚本点的浏览器不让出声的视频放）
ab click ".detail-pane .detail-body:not(.detail-ghost) .note-video .player-start" >/dev/null
expect "点播放圈：视频放起来（防：点了没反应）" "!$V.video().paused && $V.video().currentTime > 0"

# —— 文字稿（小红书这条线第 08 张，2026-12-17 用户定和抖音一样当正文）：himind 信息下面、评论上面；没设好服务写差什么，
# 设好了点「转写」，转好了整份露着，点时间从那一秒放。转到哪了的各种样子、校对、翻译和抖音同一份，在 douyinVideo.sh 和 transcribe.sh 里查。
ab eval "$(cat <<'JS'
window.__xt = (() => {
  const V = window.__xv, F = () => window.__fakeShell;
  const sec = () => V.d('.note-trans .vt-body');
  const phase = () => sec()?.dataset.transcript ?? null;
  const cap = () => sec()?.querySelector('.vt-cap') ?? null;
  const button = (text) => [...(sec()?.querySelectorAll('.button') ?? [])].find((one) => one.textContent === text) ?? null;
  const lines = () => [...(sec()?.querySelectorAll('.vt-seg > span') ?? [])].map((one) => one.textContent);
  const time = (text) => [...(sec()?.querySelectorAll('.vt-at') ?? [])].find((one) => one.textContent === text) ?? null;
  // 记下点时间以后视频被拨到第几秒、叫没叫它放
  const spy = () => { const one = V.video(); window.__xt.sought = null; window.__xt.played = false;
    Object.defineProperty(one, 'currentTime', { configurable: true, get: () => window.__xt.sought ?? 0, set: (value) => { window.__xt.sought = value; } });
    one.play = () => { window.__xt.played = true; return Promise.resolve(); }; return true; };
  const other = () => F().items.find((one) => one.source === 'xhs' && !one.trashed && one.id !== window.__xvId).id;
  return { sec, phase, cap, button, lines, time, spy, other };
})();
true
JS
)" >/dev/null
X=window.__xt
plan=window.__fakeShell.video.transcribe
expect "没设好转文字的服务：himind 信息下面、评论上面是「文字稿」，写差什么、带「打开设置」（防：小红书的视频笔记看不出能转文字）" \
  "$V.d('.note-side > .item-info')?.nextElementSibling === $V.d('.note-trans') && $V.d('.note-trans').nextElementSibling === $V.d('.note-cmts') \
   && $X.sec()?.querySelector('h2')?.textContent === '文字稿' && $X.phase() === 'unset' && !!$X.button('打开设置') && !$X.cap()"
ab eval "Object.assign(window.__fakeShell.settings.transcribe, { engine: 'online', url: 'https://api.openai.com/v1', model: 'whisper-1', key: 'sk-good' }); \
  $V.card($X.other()).click(); true" >/dev/null
expect "先点开另一篇（检查自己的准备）" "!!$V.d('.note-detail') && !$V.d('.note-trans')"
ab eval "$V.card(window.__xvId).click(); true" >/dev/null
expect "设好了再打开：文字稿下面一颗「转写」" "$X.phase() === 'none' && $X.cap()?.textContent === '转写'"
ab eval "Object.assign($plan, { wait: 300, held: false }); $X.cap().click(); true" >/dev/null
expect "点「转写」：叫后台转这一篇的 2.mp4，转好了整份五句、没有「收起」（防：点了转的是别的视频；转好了还要点开）" \
  "JSON.stringify($plan.asked.at(-1)) === JSON.stringify({ id: window.__xvId, file: '2.mp4' }) \
   && $X.phase() === 'done' && $X.lines().length === 5 && !$X.button('收起')"
ab eval "$X.spy(); $X.time('00:15').click(); true" >/dev/null
expect "点「00:15」：上面的视频从第 15 秒开始放（防：点了时间没反应）" "$X.sought === 15 && $X.played === true"
