# 网页检查：YouTube 视频的详情（YouTube这条线第 05 张）；browserCheck.sh 拼进来跑，自己开页、用 browserCheck.sh 里的 open_shell 和 $S。
# 这两条是作者不许在别处放的（后台不给嵌着放的地址；能嵌着放的在 media.sh 里看）：放的地址是空的，播放区放封面，点了交给浏览器放；
# 文字稿是存下的字幕，底下小字写是哪种字幕、不写「转写：」；点时间线里的时间交给浏览器、从那一秒放。
# 没有字幕的出「转写」（第 08 张）：头一回点先问要不要下载 YouTube 工具，取消不下；答应了胶囊写下到几成，下好接着转；下好以后别的直接转。
# 第三条能嵌着放、字幕很长：看文字稿跟着放到哪亮、跟着滚、自己滚过就停、「回到正在说的」（2026-12-17 用户在问答台定）。
# 等后台回话才画出来的一律用 expect。每个 ✓ 后面写着它防什么问题。
ab set viewport 1440 900 >/dev/null
open_shell "?sources=all"
ab eval "$(cat <<'JS'
window.__yv = (() => {
  const S = window.__shell, F = () => window.__fakeShell, $ = S.$;
  const card = (id) => $(`.list-pane [data-item-id="${id}"]`);
  const d = (sel) => $(`.detail-pane .detail-body:not(.detail-ghost) ${sel}`);
  const sec = () => d('.vd-trans .vt-body');
  const lines = () => [...(sec()?.querySelectorAll('.vt-seg > span') ?? [])].map((one) => one.textContent);
  const time = (text) => [...(sec()?.querySelectorAll('.vt-at') ?? [])].find((one) => one.textContent === text) ?? null;
  const opened = () => F().sent.filter((m) => m.type === 'open').at(-1)?.url ?? null;
  const cap = () => sec()?.querySelector('.vt-cap') ?? null;
  const dialog = () => document.querySelector('.confirm-backdrop:not([data-leaving]) .confirm');
  // 照后台的样子加一条 YouTube 视频：列表那一行写时长、配图是视频（封面当缩略图）；视频详情放的地址是空的、文件写视频编号、没下
  const add = (video, lead, transcript, more = {}) => {
    const cover = F().picture(97, 1280, 720);
    const url = `https://www.youtube.com/watch?v=${video}`;
    const id = F().add({ authorHandle: 'made_up_channel', lead, wire: {
      source: 'youtube', url, author_id: 'UCfakechannel0000000001', author_name: 'Made Up Channel', duration: '12:34',
      stats: { likes: 678, replies: 2, reposts: null, views: 12345 }, media: [{ kind: 'video', width: 1280, height: 720, thumb: cover }] } });
    // 没有字幕的后台不写 transcript（不是写 null）
    F().putMedia({ id, kind: 'video', summary: 'How I take notes with tiny models.', play: '', ratio: { width: 1280, height: 720 }, file: video,
      state: 'remote', ...(transcript ? { transcript } : {}), ...more });
    return id;
  };
  const segments = [{ start: 0, end: 3.2, text: 'Small models are fine for notes.' }, { start: 65, end: 68, text: 'They run on a laptop.' }];
  const done = { state: 'done', progress: 1, segments, models: { transcribed: 'YouTube 人工字幕（en）' } };
  window.__yvWith = add('fakeVid0001', 'Small models for notes', done);
  window.__yvNone = add('fakeVid0002', 'A video without captions', null);
  return { card, d, sec, lines, time, opened, add, cap, dialog };
})();
true
JS
)" >/dev/null
Y=window.__yv
# 侧栏照后台回的各来源条数列来源，条数是开页以后另外问回来的：先等它露出来再点（待定第 174 张：抖音图文那串没等，扑过空）
expect "侧栏里有 YouTube 那一行（检查自己的准备）" "!!$S.\$('.sb-nav [data-source=\"youtube\"]')"
ab eval "$S.\$('.sb-nav [data-source=\"youtube\"]').click()" >/dev/null
expect "列表里有这两条（防：YouTube 还藏着）" "!!$Y.card(window.__yvWith) && !!$Y.card(window.__yvNone)"
ab eval "$Y.card(window.__yvWith).click()" >/dev/null
expect "点开：播放区是封面，写「YouTube · 在线播放」，没有 himind 自己的播放器（防：拿空地址去放，黑着一块放不出来）" \
  "!!$Y.d('.vd-poster') && !$Y.d('.player video') && $Y.d('.vd-poster .vd-src')?.textContent === 'YouTube · 在线播放'"
ab eval "$Y.d('.vd-poster').click(); true" >/dev/null
check "点封面：交给浏览器打开这个视频" "$Y.opened() === 'https://www.youtube.com/watch?v=fakeVid0001'"
expect "文字稿是存下的字幕：两句都在，底下小字写是 YouTube 人工字幕、不写「转写：」，没有「转写」（防：字幕说成 himind 转出来的；又叫人去转）" \
  "JSON.stringify($Y.lines()) === JSON.stringify(['Small models are fine for notes.', 'They run on a laptop.']) \
   && $Y.sec().querySelector('.vt-models')?.textContent === 'YouTube 人工字幕（en）' && !$Y.sec().querySelector('.vt-cap')"
ab eval "$Y.time('01:05').click(); true" >/dev/null
check "点「01:05」：交给浏览器从第 65 秒放（防：放不了的视频点时间没反应）" "$Y.opened() === 'https://www.youtube.com/watch?v=fakeVid0001&t=65s'"
# —— 标题、简介能翻译，简介下面数字那一行（第 05 张，照 Reddit 那一套）。这一条的详情另外要：假外框照它的简介编一份（prototypeYouTube.ts），
#    英文的能翻；观看数照编号编（10000 + 编号除 97 的余数 × 1234），赞是观看的四十分之一
ab eval "$(cat <<'JS'
window.__yvCount = (n) => (n >= 10000 ? `${(n / 10000).toFixed(n >= 100000 ? 0 : 1).replace(/\.0$/, '')}万` : n >= 1000 ? n.toLocaleString('en-US') : String(n));
window.__yvViews = 10000 + (window.__yvWith % 97) * 1234;
true
JS
)" >/dev/null
expect "简介下面一行「翻译」，再下面数字那一行：发布那天 · 几次观看 · 几赞，数是加粗的，再下面才是 himind 信息（防：外文视频没处翻；收藏时的数字没处看）" "(() => {
  const sum = $Y.d('.vd-sum'), tr = $Y.d('.video-detail > .td-translate'), counts = $Y.d('.vd-counts'), info = $Y.d('.video-detail > .item-info');
  if (!sum || !tr || !counts || !info) return false;
  const below = (a, b) => a.getBoundingClientRect().bottom <= b.getBoundingClientRect().top + 0.5;
  const parts = [...counts.querySelectorAll('.counts-part')].map((one) => one.textContent);
  const views = window.__yvViews, likes = Math.round(views / 40);
  return tr.textContent === '翻译' && !!counts.querySelector('time.counts-part') && parts.length === 3
    && parts[1] === window.__yvCount(views) + '次观看' && parts[2] === window.__yvCount(likes) + '赞'
    && [...counts.querySelectorAll('b')].map((b) => b.textContent).join('|') === window.__yvCount(views) + '|' + window.__yvCount(likes)
    && below(sum, tr) && below(tr, counts) && below(counts, info); })()"
check "数字那一行和推文、Reddit 的一个样子：离「翻译」那一行 16、字和数都灰，悬停说明写是收藏时 YouTube 上的数字（防：间距、颜色各写各的）" "(() => {
  const tr = $Y.d('.video-detail > .td-translate').getBoundingClientRect(), counts = $Y.d('.vd-counts'), box = counts.getBoundingClientRect();
  const paint = (value) => {
    const i = document.createElement('i');
    i.style.color = value;
    counts.append(i);
    const got = getComputedStyle(i).color;
    i.remove();
    return got;
  };
  const s = getComputedStyle(counts), b = getComputedStyle(counts.querySelector('b'));
  const got = { gap: box.top - tr.bottom, color: s.color === paint('var(--c-text-2)'), same: b.color === s.color, tip: counts.title };
  return (Math.abs(got.gap - 16) < 0.5 && got.color && got.same && got.tip === '收藏时 YouTube 上的数字') || JSON.stringify(got); })()"
ab eval "window.__fakeShell.ai.uses = { translate: 'm00000001' }; $Y.d('.video-detail > .td-translate button').click(); true" >/dev/null
expect "点「翻译」：标题、简介一起换成译文，前面一颗「译」，按钮写「显示原文」（防：点了没反应；只翻了标题）" \
  "$Y.d('.vd-title')?.textContent === '译文：Small models for notes' && $Y.d('.vd-sum')?.textContent === '译文：How I take notes with tiny models.' \
   && $Y.d('.video-detail > .td-translate button')?.textContent === '显示原文' && !!$Y.d('.video-detail > .td-translate .tw-translated')"
check "字幕不跟着翻：文字稿还是原来那两句英文（防：文字稿也换成译文）" "JSON.stringify($Y.lines()) === JSON.stringify(['Small models are fine for notes.', 'They run on a laptop.'])"
ab eval "$Y.d('.video-detail > .td-translate button').click(); true" >/dev/null
expect "点「显示原文」：标题、简介换回英文，按钮写「显示译文」" \
  "$Y.d('.vd-title')?.textContent === 'Small models for notes' && $Y.d('.vd-sum')?.textContent === 'How I take notes with tiny models.' \
   && $Y.d('.video-detail > .td-translate button')?.textContent === '显示译文'"
ab eval "$Y.card(12000004).click()" >/dev/null
expect "简介是中文的（新原型那条「I built a menu bar app…」）：有数字那一行、没有「翻译」（防：后台不带「能翻」时整份详情不认，数字那一行跟着没了）" \
  "$Y.d('.vd-title')?.textContent === 'I built a menu bar app in one weekend with AI' && !!$Y.d('.vd-counts') && !$Y.d('.video-detail > .td-translate')"

# —— 没有字幕的转写（第 08 张；2026-12-17 用户在问答台定：YouTube 工具不打进安装包，要用时先问一句再下）
ab eval "Object.assign(window.__fakeShell.settings.transcribe, { engine: 'online', url: 'https://api.openai.com/v1', model: 'whisper-1', key: 'sk-good' });
  Object.assign(window.__fakeShell.video.youtubeTools, { wait: 150, held: true });
  window.__yvNone2 = $Y.add('fakeVid0004', 'Another video without captions', null); $Y.card(window.__yvNone).click()" >/dev/null
expect "没有字幕的：文字稿下面是「转写」胶囊，和别的平台一样（防：还写「这个视频没有字幕」，转不了）" \
  "$Y.sec()?.dataset.transcript === 'none' && $Y.cap()?.textContent === '转写'"
ab eval "$Y.cap().click(); true" >/dev/null
expect "头一回点「转写」先问一句：蓝的选择框，写多大、只下一次，按钮「取消」「下载并转写」（防：不问就下 80 MB；红框像要删东西）" \
  "$Y.dialog()?.dataset.tone === 'choice' && $Y.dialog().querySelector('.confirm-title')?.textContent === '先下载 YouTube 工具？' \
   && /约 80 MB/.test($Y.dialog().textContent) && $Y.dialog().querySelector('[data-answer=no]')?.textContent === '取消' \
   && $Y.dialog().querySelector('.confirm-detail')?.textContent === '此视频没有字幕，转写前需下载 YouTube 工具。只需下载一次，之后 himind 会自动更新。' \
   && $Y.dialog().querySelector('[data-answer=yes]')?.textContent === '下载并转写'"
ab eval "$Y.dialog().querySelector('[data-answer=no]').click(); true" >/dev/null
expect "点「取消」：框收起，不下工具、不转，胶囊还是「转写」（防：取消了也照样下）" \
  "!$Y.dialog() && !window.__fakeShell.video.transcribe.asked.some((one) => one.file === 'fakeVid0002') && $Y.cap()?.textContent === '转写'"
ab eval "$Y.cap().click(); true" >/dev/null
expect "再点「转写」又问（取消过不算答应）" "$Y.dialog()?.querySelector('.confirm-title')?.textContent === '先下载 YouTube 工具？'"
ab eval "$Y.dialog().querySelector('[data-answer=yes]').click(); true" >/dev/null
expect "点「下载并转写」：胶囊是在做、写下到几成，悬停说明写只下一次、下完自动转（防：看不出在等什么，以为卡住了）" \
  "$Y.cap()?.textContent === '正在下载 YouTube 工具 70%' && $Y.cap().title === '只需下载一次，下载完成后自动开始转写' && !!$Y.cap().querySelector('.vt-dot')"
ab eval "window.__fakeShell.video.youtubeTools.held = false; true" >/dev/null
expect "下好了接着转：转好的文字稿照常出来（防：下完工具停住不转）" "!$Y.cap() && $Y.lines().length > 0"
ab eval "$Y.card(window.__yvNone2).click()" >/dev/null
expect "（检查自己的准备）打开另一条没有字幕的" "$Y.d('.vd-title')?.textContent === 'Another video without captions' && $Y.cap()?.textContent === '转写'"
ab eval "$Y.cap().click(); true" >/dev/null
expect "工具下好以后，别的没有字幕的点「转写」直接转、不再问（防：每个视频都问一遍）" \
  "!$Y.dialog() && window.__fakeShell.video.transcribe.asked.some((one) => one.file === 'fakeVid0004') && $Y.cap()?.dataset.transcript !== 'none'"

# —— 文字稿跟着放到哪亮（2026-12-17 用户在问答台定「浅蓝底」「跟着滚，你一动就停」）：第三条能嵌着放（指向假中转页）、字幕四十句，
# 假中转页的 play(秒) 照真中转页报「在放、放到第几秒」。正在说的那一句垫浅蓝底、时间变蓝；快走出看得见的地方时自己滚过去；
# 自己滚过就不跟，那一句不在眼前时底下出「回到正在说的」，点了滚回去接着跟；点时间线里的时间也接着跟
ab eval "$(cat <<'JS'
(() => {
  const Y = window.__yv;
  const segments = Array.from({ length: 40 }, (_, k) => ({
    start: k * 5, end: k * 5 + 4, text: `Line ${k + 1}: a made-up sentence about small models on a laptop.` }));
  const done = { state: 'done', progress: 1, segments, models: { transcribed: 'YouTube 人工字幕（en）' } };
  const embed = new URL('../pages/youtube-relay.html?v=fakeVid0003', location.href).href;
  // 简介很长（真 YouTube 常这样）：一打开文字稿在下面看不见，窗口多高都一样
  const summary = Array.from({ length: 40 }, (_, k) => `${String(k).padStart(2, '0')}:00 Chapter ${k + 1}`).join('\n');
  window.__yvPlay = Y.add('fakeVid0003', 'A long talk that plays here', done, { embed, summary });
  const frame = () => Y.d('.vd-yt-frame');
  const segs = () => [...(Y.sec()?.querySelectorAll('.vt-seg') ?? [])];
  const lit = () => segs().flatMap((one, k) => (one.hasAttribute('data-now') ? [k] : []));
  const scroller = () => Y.d('.video-detail').closest('.scroller');
  // 看得见那一截：播放区下沿到滚动区底边
  const shown = (k) => {
    const r = segs()[k].getBoundingClientRect();
    return r.top >= Y.d('.vd-stage').getBoundingClientRect().bottom - 0.5 && r.bottom <= scroller().getBoundingClientRect().bottom + 0.5;
  };
  const back = () => Y.sec()?.querySelector('.vt-back') ?? null;
  // 令牌算出来是什么颜色（和页面上量的同一种写法才比得了）：放在文字稿里量，详情那一层的颜色令牌和页面最外层的不一样
  const paint = (prop, value) => {
    const el = document.createElement('i');
    el.style[prop] = value;
    Y.sec().append(el);
    const got = getComputedStyle(el)[prop];
    el.remove();
    return got;
  };
  // 自己滚：先来一下触控板（插件听的是它），再把滚动区拨到要的地方
  const roll = (top) => {
    scroller().dispatchEvent(new WheelEvent('wheel', { deltaY: top > scroller().scrollTop ? 120 : -120, bubbles: true }));
    scroller().scrollTop = top;
    return true;
  };
  // 不算你滚的那种拨（检查自己的准备）：把第 k 句拨到滚动区从上往下 70% 那里（播放区最多占上面一半）
  const bring = (k) => {
    const box = scroller().getBoundingClientRect();
    scroller().scrollTop += segs()[k].getBoundingClientRect().top - (box.top + box.height * 0.7);
    return true;
  };
  const wait = (ms) => new Promise((done) => setTimeout(done, ms));
  Object.assign(Y, { frame, segs, lit, scroller, shown, back, paint, roll, bring, wait });
  return true;
})()
JS
)" >/dev/null
ab eval "$Y.card(window.__yvPlay).click()" >/dev/null
expect "能嵌着放的那条：播放器能放了，还没开始放时一句都不亮（防：一打开第一句就亮着）" "$Y.d('.vd-yt')?.dataset.phase === 'ready' && $Y.segs().length === 40 && $Y.lit().length === 0"
top=$(ab eval "$Y.scroller().scrollTop")
ab eval "$Y.frame().contentWindow.play(0)" >/dev/null
expect "放起来：第一句亮，只亮这一句（防：一句都不亮、几句一起亮）" "JSON.stringify($Y.lit()) === '[0]'"
check "在顶上看视频、文字稿还在下面时放起来：页面不动（防：一放就把页面拽下去、视频跟着缩小）" "$Y.wait(400).then(() => $Y.scroller().scrollTop === $top)"
# 底色、时间的颜色是渐变过去的（transcript.css 的 transition），CI 挤时渐变晚一拍才走：用 expect 等它走完（待定第 178 张）
expect "亮的那一句垫很浅的强调色底、时间变蓝，别的句子的时间照旧灰（防：颜色写死、跟不上系统强调色）" "(() => {
  const [now, next] = $Y.segs(), got = { bg: getComputedStyle(now).backgroundColor, at: getComputedStyle(now.querySelector('.vt-at')).color,
    other: getComputedStyle(next.querySelector('.vt-at')).color, plain: getComputedStyle(next).backgroundColor };
  return (got.bg === $Y.paint('backgroundColor', 'var(--c-now)') && got.at === $Y.paint('color', 'var(--c-accent)')
    && got.other === $Y.paint('color', 'var(--c-text-2)') && got.plain === 'rgba(0, 0, 0, 0)') || JSON.stringify(got); })()"
check "浅蓝底比字左右各宽出 8、上下各 2、圆角 6；字没挪：时间和「文字稿」左边对齐，句子一句接一句、字和字之间还是 4（防：亮起来字跳一下）" "(() => {
  const [now, next] = $Y.segs(), s = getComputedStyle(now), at = now.querySelector('.vt-at').getBoundingClientRect();
  const head = $Y.sec().querySelector('.vt-heading').getBoundingClientRect(), a = now.getBoundingClientRect(), b = next.getBoundingClientRect();
  const got = { pad: s.padding, radius: s.borderRadius, out: at.left - a.left, edge: at.left - head.left, gap: b.top - a.bottom };
  return (got.pad === '2px 8px' && got.radius === '6px' && got.out === 8 && Math.abs(got.edge) < 0.5 && Math.abs(got.gap) < 0.5) || JSON.stringify(got); })()"
check "一打开第一句在下面看不见（检查自己的准备：简介很长；下一步往下滚到文字稿，要的就是滚之前它不在眼前）" "!$Y.shown(0)"
ab eval "$Y.roll($Y.scroller().scrollTop + 300); $Y.bring(0)" >/dev/null
ab eval "$Y.frame().contentWindow.play(125)" >/dev/null
expect "往下滚到文字稿（那时第一句不在眼前，不算不跟了），跳到第 26 句：文字稿自己滚过去，那一句在播放区下面看得见（防：亮的那句跑出屏幕）" \
  "JSON.stringify($Y.lit()) === '[25]' && $Y.shown(25) && !$Y.back()"
# 跟过去是平滑地滚（smooth），CI 挤时要滚好一阵：等滚停了再做下一步，不然下一步撞在半路上（待定第 178 张）
steady "$Y.scroller().scrollTop"
ab eval "$Y.d('.vd-stage').dispatchEvent(new PointerEvent('pointerdown', { bubbles: true })); $Y.frame().contentWindow.play(160)" >/dev/null
expect "按在播放区上（暂停、拖进度那种）不算自己滚：放到第 33 句照样跟过去" "JSON.stringify($Y.lit()) === '[32]' && $Y.shown(32) && !$Y.back()"
steady "$Y.scroller().scrollTop"
ab eval "$Y.roll($Y.scroller().scrollTop - 600); true" >/dev/null
top=$(ab eval "$Y.scroller().scrollTop")
ab eval "$Y.frame().contentWindow.play(170)" >/dev/null
expect "正跟着看时自己往上滚：再放到下一句文字稿不跟着滚（防：你在往回翻它一直把你拽走），底下出「回到正在说的」、箭头朝下" \
  "JSON.stringify($Y.lit()) === '[34]' && $Y.scroller().scrollTop === $top && $Y.back()?.dataset.toward === 'down' && $Y.back().textContent === '回到正在说的'"
# 它出来时往上滑 8（transcript.css 的 vt-back-in），等滑完再量
expect "「回到正在说的」是一颗白胶囊，浮在详情这一栏底边上 16、文字稿那一栏正中（防：盖在字上歪到一边、贴着窗口底边）" "(() => {
  const cap = $Y.back().querySelector('.capsule').getBoundingClientRect(), col = $Y.sec().getBoundingClientRect(), sc = $Y.scroller().getBoundingClientRect();
  const got = { mid: cap.left + cap.width / 2 - (col.left + col.width / 2), low: sc.bottom - cap.bottom, h: cap.height };
  const tall = parseFloat(getComputedStyle(document.documentElement).getPropertyValue('--h-control'));
  return (Math.abs(got.mid) < 0.5 && Math.abs(got.low - 16) < 0.5 && got.h === tall) || JSON.stringify(got); })()"
ab eval "$Y.back().querySelector('button').click(); true" >/dev/null
expect "点「回到正在说的」：滚回正在说的那一句，按钮收起" "$Y.shown(34) && !$Y.back()"
ab eval "$Y.frame().contentWindow.play(185)" >/dev/null
expect "接着跟：放到第 38 句又自己滚过去" "JSON.stringify($Y.lit()) === '[37]' && $Y.shown(37) && !$Y.back()"
steady "$Y.scroller().scrollTop"
ab eval "$Y.roll($Y.scroller().scrollHeight); $Y.frame().contentWindow.play(10)" >/dev/null
expect "自己滚到最下面、跳回前面那一句在上面看不见：不跟过去，「回到正在说的」箭头朝上" "JSON.stringify($Y.lit()) === '[2]' && $Y.back()?.dataset.toward === 'up'"
ab eval "$Y.bring(4); $Y.time('00:20').click(); $Y.frame().contentWindow.play(20)" >/dev/null
expect "点时间线里的「00:20」：播放器跳过去，那一句亮，按钮收起" "JSON.stringify($Y.frame().contentWindow.seeks) === '[20]' && JSON.stringify($Y.lit()) === '[4]' && !$Y.back()"
ab eval "$Y.frame().contentWindow.play(150)" >/dev/null
expect "点过时间就接着跟：放到第 31 句自己滚过去" "JSON.stringify($Y.lit()) === '[30]' && $Y.shown(30) && !$Y.back()"
