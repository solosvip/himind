# 网页检查：抖音视频详情里播放器上的单独下载、导出、删除已下载的（抖音这条线第 03 张），和详情里的文字稿（第 07 张，在最后）；
# browserCheck.sh 拼进来跑，自己开页、用 browserCheck.sh 里的 open_shell 和 $S。后台的视频详情说了这个视频叫「2.mp4」、下没下；「⋯」和右键里的几项和推文、公众号、
# 小红书的视频一样（菜单是 media-files 那一份）。本机拖进来的视频文件不是资料库记着的，没有这几项。
# 等后台回话才画出来的一律用 expect。每个 ✓ 后面写着它防什么问题。
ab set viewport 1440 900 >/dev/null
open_shell "?sources=all"
ab eval "$(cat <<'JS'
window.__dv = (() => {
  const S = window.__shell, F = () => window.__fakeShell, $ = S.$;
  const card = (id) => $(`.list-pane [data-item-id="${id}"]`);
  const d = (sel) => $(`.detail-pane .detail-body:not(.detail-ghost) ${sel}`);
  const detail = () => d('.video-detail');
  const video = () => detail()?.querySelector('.player video');
  const rows = () => [...document.querySelectorAll('.menu:not([data-leaving]) .menu-item')];
  const names = () => rows().map((one) => one.querySelector('.menu-name')?.textContent);
  const item = (label) => rows().find((one) => one.querySelector('.menu-name')?.textContent === label);
  // 「⋯」：没开始放时是封面右下角那颗，放起来以后在控制栏上
  const more = () => detail()?.querySelector('.player-cover-more, .player-more');
  // 最近一回叫下载、删除的（之后窗口还会问现在怎样，不看那些）
  const asked = (path) => JSON.stringify(F().mediaFiles.asked.filter((one) => one.path === path).at(-1));
  const state = () => detail()?.dataset.state;
  const right = () => { const v = video(), r = v.getBoundingClientRect();
    v.dispatchEvent(new MouseEvent('contextmenu', { bubbles: true, cancelable: true, clientX: r.left + 20, clientY: r.top + 20 })); return true; };
  // 照后台的样子加一条抖音视频：列表那一行写时长、配图是视频（封面当缩略图）；详情给能放的地址、画面比例、视频叫什么、没下
  const add = (src) => {
    const base = F().items.find((one) => one.source === 'douyin' && !one.trashed);
    const cover = F().picture(93, 1080, 1920);
    const id = F().add({ authorHandle: base.author_handle, lead: '虚构的山里露营', wire: {
      source: 'douyin', url: 'https://www.douyin.com/video/7700000000000000001', author_id: base.author_id, author_name: base.author_name,
      avatar: base.avatar, duration: '0:15', stats: { likes: 34000, replies: 2, reposts: 55, views: null },
      media: [{ kind: 'video', width: 1080, height: 1920, thumb: cover }] } });
    F().putMedia({ id, kind: 'video', summary: '第一次带猫去露营。', play: src, ratio: { width: 1080, height: 1920 }, file: '2.mp4', state: 'remote' });
    window.__dvId = id;
    return id;
  };
  return { card, d, detail, video, names, item, more, asked, state, right, add };
})();
window.__shell.sampleClip().then((src) => window.__dv.add(src));
true
JS
)" >/dev/null
V=window.__dv
expect "拿到了一小段能放的视频、存进来一条抖音视频（检查自己的准备）" "typeof window.__dvId === 'number'"
expect "侧栏里抖音那一行出来了（检查自己的准备）" "!!$S.\$('.sb-nav [data-source=\"douyin\"]')"
ab eval "$S.\$('.sb-nav [data-source=\"douyin\"]').click()" >/dev/null
expect "抖音的列表里有这一条（检查自己的准备）" "!!$V.card(window.__dvId)"
ab eval "$V.card(window.__dvId).click()" >/dev/null
expect "点开：用 himind 自己的播放器放，不是点了去浏览器的封面（检查自己的准备）" "!!$V.video() && !$V.d('.vd-poster')"

# —— 详情说了这个视频叫「2.mp4」、还没下
expect "详情说了这个视频叫什么、没下：播放器认得是哪个文件" "$V.state() === 'remote' && !!$V.more()"
ab eval "$V.more().click()" >/dev/null
expect "「⋯」里有「下载视频」「导出视频」，没有「删除已下载的视频」（防：推文、公众号、小红书的视频能下能导，抖音的不能）" \
  "$V.names().includes('下载视频') && $V.names().includes('导出视频') && !$V.names().includes('删除已下载的视频')"
ab eval "window.__fakeShell.mediaFiles.held = true; $V.item('下载视频').click()" >/dev/null
expect "点「下载视频」：叫后台下这一条里的这个文件，马上写在下" \
  "$V.asked('/v1/media/download') === JSON.stringify({ path: '/v1/media/download', ids: [window.__dvId], file: '2.mp4' }) && $V.state() === 'pending'"
ab eval "$V.more().click()" >/dev/null
expect "在下：「⋯」里写「正在下载」、点不了（防：点两回排两回）" "$V.item('正在下载')?.disabled === true && !$V.names().includes('下载视频')"
ab press Escape >/dev/null
ab eval "window.__fakeShell.mediaFiles.held = false" >/dev/null
expect "下好了：后台说这一条变了，详情跟着改成存好了（防：一直写正在下载）" "$V.state() === 'done'"
ab eval "$V.right()" >/dev/null
expect "下好的在视频上右键：菜单最前面是带图标的「导出视频」「删除已下载的视频」" \
  "JSON.stringify($V.names().slice(0, 2)) === JSON.stringify(['导出视频', '删除已下载的视频']) \
   && ['导出视频', '删除已下载的视频'].every((label) => !!$V.item(label).querySelector('.menu-icon'))"
ab eval "$V.item('删除已下载的视频').click()" >/dev/null
expect "点「删除已下载的视频」：叫后台删这个文件，详情改回没下" \
  "$V.asked('/v1/media/remove') === JSON.stringify({ path: '/v1/media/remove', ids: [window.__dvId], file: '2.mp4' }) && $V.state() === 'remote'"
ab eval "$V.more().click()" >/dev/null
expect "删了以后「⋯」里又是「下载视频」（防：还写着删除，点了删个空）" "$V.names().includes('下载视频') && !$V.names().includes('删除已下载的视频')"
ab eval "window.__dvExports = window.__fakeShell.settings.exports.started.length; $V.item('导出视频').click()" >/dev/null
expect "点「导出视频」：叫后台导这一个视频，只有一档（几 p 写 0），名字照作者和发布日期起（防：导成整条、名字乱码）" \
  "(() => { const all = window.__fakeShell.settings.exports.started, one = all.at(-1);
    return all.length === window.__dvExports + 1 && JSON.stringify(one.ids) === JSON.stringify([window.__dvId]) && one.format === 'video'
      && one.video.file === '2.mp4' && one.video.lines === 0 && /^@\\S+ \\d{4}-\\d{2}-\\d{2}$/.test(one.video.name); })()"

# —— 文字稿（抖音这条线第 07 张）：视频转出来的文字就是正文，在 himind 信息下面；没设好服务写差什么，设好了点「转写」，
# 排着、在转几成跟着变，转好了整份露着（没有底色、没有「收起」），点时间从那一秒放。
ab eval "$(cat <<'JS'
window.__dt = (() => {
  const V = window.__dv, F = () => window.__fakeShell;
  const sec = () => V.d('.vd-trans .vt-body');
  const phase = () => sec()?.dataset.transcript ?? null;
  const cap = () => sec()?.querySelector('.vt-cap') ?? null;
  const label = () => cap()?.textContent ?? null;
  const dot = () => cap()?.querySelector('.status-dot')?.dataset.state ?? null;
  const note = () => sec()?.querySelector('.vt > .vt-note')?.textContent ?? '';
  const button = (text) => [...(sec()?.querySelectorAll('.button') ?? [])].find((one) => one.textContent === text) ?? null;
  const lines = () => [...(sec()?.querySelectorAll('.vt-seg > span') ?? [])].map((one) => one.textContent);
  const time = (text) => [...(sec()?.querySelectorAll('.vt-at') ?? [])].find((one) => one.textContent === text) ?? null;
  // 记下点时间以后视频被拨到第几秒、叫没叫它放（那段视频只有 3 秒，真拨过去会被截在结尾）
  const spy = () => { const one = V.video(); window.__dt.sought = null; window.__dt.played = false;
    Object.defineProperty(one, 'currentTime', { configurable: true, get: () => window.__dt.sought ?? 0, set: (value) => { window.__dt.sought = value; } });
    one.play = () => { window.__dt.played = true; return Promise.resolve(); }; return true; };
  const other = () => F().items.find((one) => one.source === 'douyin' && !one.trashed && one.id !== window.__dvId).id;
  return { sec, phase, cap, label, dot, note, button, lines, time, spy, other };
})();
true
JS
)" >/dev/null
T=window.__dt
plan=window.__fakeShell.video.transcribe
expect "没设好转文字的服务：himind 信息下面是「文字稿」，写差什么、带「打开设置」，不出「转写」（防：抖音的视频看不出能转文字；点了才知道没设好）" \
  "$V.d('.video-detail > .item-info')?.nextElementSibling === $V.d('.vd-trans') && $T.sec()?.querySelector('h2')?.textContent === '文字稿' \
   && $T.phase() === 'unset' && $T.note() === '请先在设置中选择识别方式' && !!$T.button('打开设置') && !$T.cap()"
check "原型样例那句「本地语音识别未就绪」不见了（防：抖音的视频说此内容仅保存了标题和简介）" "!$V.d('.vd-callout')"
ab eval "$T.button('打开设置').click(); true" >/dev/null
expect "点「打开设置」：打开设置的 AI 功能那一页（防：抖音详情说要去设置，点了没反应）" \
  "window.__shell.title() === 'AI 功能' && !!document.querySelector('.settings [data-group=\"视频转文字\"]') && $plan.asked.length === 0"
ab eval "Object.assign(window.__fakeShell.settings.transcribe, { engine: 'online', url: 'https://api.openai.com/v1', model: 'whisper-1', key: 'sk-good' }); \
  document.querySelector('.sb [data-leave]').click(); true" >/dev/null
expect "回到抖音（检查自己的准备）" "!!$V.card(window.__dvId)"
ab eval "$V.card($T.other()).click(); true" >/dev/null
expect "先点开另一条（检查自己的准备）" "$V.d('.video-detail') && $V.d('.vd-trans > h2')?.textContent === '文字稿'"
ab eval "$V.card(window.__dvId).click(); true" >/dev/null
expect "设好了再打开：文字稿下面一颗「转写」，差什么、「打开设置」都不见了" "$T.phase() === 'none' && $T.label() === '转写' && !$T.dot() && $T.note() === '' && !$T.button('打开设置')"

ab eval "Object.assign($plan, { wait: 1500, held: true }); $T.cap().click(); true" >/dev/null
expect "点「转写」：叫后台转这一条的 2.mp4，变灰点「正在排队」（防：点了没反应，又点好几下）" \
  "JSON.stringify($plan.asked.at(-1)) === JSON.stringify({ id: window.__dvId, file: '2.mp4' }) \
   && $T.phase() === 'queued' && $T.dot() === 'waiting' && $T.label() === '正在排队'"
expect "在转：呼吸的点、转到几成（防：转得慢时以为卡住了）" "$T.phase() === 'running' && $T.dot() === 'running' && $T.label() === '正在转写 50%'"
ab eval "window.__dtAsked = $plan.asked.length; $T.cap().click(); true" >/dev/null
check "在转时点它不算（防：点两次排两回）" "$plan.asked.length === window.__dtAsked && $T.cap().getAttribute('aria-disabled') === 'true'"
ab eval "$plan.held = false; true" >/dev/null
expect "转好了：「文字稿」下面整份五句，没整理过的不出「校对稿｜时间线」，没有「收起」，底下小字写谁转的（防：转好了还要点开；只露一截）" \
  "$T.phase() === 'done' && $T.lines().length === 5 && $T.lines()[0] === '大家好，今天聊聊怎么做笔记。' && !$T.sec().querySelector('.segmented') \
   && !$T.button('收起') && $T.sec().querySelector('.vt-models')?.textContent === '转写：whisper-1'"
check "当正文：没有卡片的灰底、不在属性表里，标题还是「文字稿」（防：抖音的正文画成推文那张收得起的卡片）" \
  "!$T.sec().classList.contains('vt-card') && getComputedStyle($T.sec()).backgroundColor === 'rgba(0, 0, 0, 0)' && !$T.sec().closest('.item-info') \
   && $T.sec().querySelector('h2')?.textContent === '文字稿'"
check "说的话标成内容（防：写法检查把视频里的人说的话当成界面的字挑毛病）" "[...$T.sec().querySelectorAll('.vt-seg > span')].every((one) => one.hasAttribute('data-content'))"
ab eval "$T.spy(); $T.time('00:15').click(); true" >/dev/null
expect "点「00:15」：上面的视频从第 15 秒开始放（防：点了时间没反应）" "$T.sought === 15 && $T.played === true"
