# 网页检查：详情里视频的「转写」（视频转文字第 01 张；待定第 29 张改成属性表里「视频文字」一行胶囊加一张卡片；browserCheck.sh 拼进来跑，自己开页：lib/viewerPage.zsh，用它的 $P、$V）。
# 属性表最后一行「视频文字」，一个视频一颗胶囊，状态写在胶囊里，视频下面不画字。服务没设好：还没转过的不出胶囊，写差什么、带「去设置」，点了去设置的 AI 功能；
# 选了本机模型还没下：写本机模型还没下好（第 03 张）；设好了点「转写」：正在排队（灰点）→ 正在转文字几成（呼吸的点）→ 转好的「视频 1」带小箭头，点开卡片是整份时间线，
# 时间点了滚回那个视频、从那一秒放；「收起」收回成胶囊、焦点回到胶囊；第一条和推文串里各一个视频，各自一颗、标后台数的第几个，点另一颗换成它的；
# 没转成红点「转写失败 · 重试」、原因停上去看；后台说没设好时提示条带「去设置」；太长的卡片底下也有「收起」。
# 列表多选「更多 → 转写」（第 04 张）：几条一起排上，提示条说排上几个、跳过几个转过的；没有视频的那条菜单里没有这一项。
# 内存统筹（本地模型统一管理第 03 张）：本机模型要等另一个本地模型做完时，点了的提示条说谁在跑、胶囊写正在排队、停上去看在等谁。
# 整理（第 05 张）：开着「自动校对」、没分模型——卡片出「校对稿｜时间线」，整理稿那一页写整理失败、带「重试」，时间线照样能看；以前转好的卡片里有「校对」，没分模型时提示条带「去设置」；
# 分了模型——正在排队整理 → 正在整理（胶囊也写）→ 整理稿两段，默认看整理稿，切到时间线；卡片底下一行小字写谁转的、谁整理的（待定第 29 张）。
# 翻译（待定第 29 张）：中文的没有「翻译」；外文的有，没选模型提示条带「去设置」，模型没成写「翻译失败」、按钮「重试翻译」，
# 翻好了「译 · 显示原文」、两页都换成中文、底下写谁翻的，「显示原文」换回去，收起再开还是译文；
# 开着「外文的转完翻成中文」后台自己翻时胶囊写「正在翻译」、按钮在做，没翻成写「重试翻译」、原因停上去看，点了直接翻好。
# 每个 ✓ 后面写着它防什么问题。
open_viewer
ab eval "$(cat <<'JS'
window.__vt = (() => {
  const S = window.__shell;
  const detail = () => S.$('.detail-pane .detail-body:not(.detail-ghost) .tweet-detail[data-phase=ready]');
  const row = () => detail()?.querySelector('.item-info-row[data-row="video-text"]') ?? null;
  const caps = () => [...(row()?.querySelectorAll('.vt-cap') ?? [])];
  const cap = (n) => caps()[n] ?? null;
  const state = (n) => cap(n)?.dataset.transcript ?? null;
  const label = (n) => cap(n)?.textContent ?? '';
  const why = (n) => cap(n)?.getAttribute('title') ?? null;
  const dot = (n) => cap(n)?.querySelector('.status-dot')?.dataset.state ?? null;
  const note = () => row()?.querySelector('.vt > .vt-note')?.textContent ?? '';
  const rowButton = (text) => [...(row()?.querySelectorAll('.vt > .button:not(.vt-cap)') ?? [])].find((one) => one.textContent === text) ?? null;
  const card = () => row()?.querySelector('.vt-card') ?? null;
  const cards = () => detail()?.querySelectorAll('.vt-card').length ?? 0;
  const cardButtons = () => [...(card()?.querySelectorAll('.vt-card-acts .button') ?? [])].map((one) => one.textContent);
  const cardButton = (text) => [...(card()?.querySelectorAll('.button') ?? [])].find((one) => one.textContent === text) ?? null;
  const foot = () => card()?.querySelector('.vt-card-foot .button') ?? null;
  const tabs = () => [...(card()?.querySelectorAll('.segmented [role=radio]') ?? [])].map((one) => one.textContent);
  const tab = () => card()?.querySelector('.segmented [aria-checked=true]')?.textContent ?? null;
  const pickTab = (text) => [...(card()?.querySelectorAll('.segmented [role=radio]') ?? [])].find((one) => one.textContent === text)?.click();
  const lines = () => [...(card()?.querySelectorAll('.vt-seg') ?? [])].map((one) => one.textContent);
  const paras = () => [...(card()?.querySelectorAll('.vt-para') ?? [])].map((one) => one.textContent);
  const tidying = () => card()?.querySelector('[data-tidying]')?.dataset.tidying ?? null;
  const tidyNote = () => card()?.querySelector('[data-tidying] .vt-note') ?? null;
  const models = () => card()?.querySelector('.vt-card-foot .vt-models')?.textContent ?? null;
  const time = (text) => [...(card()?.querySelectorAll('.vt-at') ?? [])].find((one) => one.textContent === text) ?? null;
  const player = (file) => detail()?.querySelector(`video[data-video-file="${file}"]`) ?? null;
  // 详情往下滚的那一层
  const scroller = (from) => { let at = from; while (at && !(at.scrollHeight > at.clientHeight && /auto|scroll/.test(getComputedStyle(at).overflowY))) at = at.parentElement; return at; };
  const inView = (el) => { const box = scroller(el).getBoundingClientRect(), r = el.getBoundingClientRect(); return r.bottom > box.top && r.top < box.bottom; };
  // 记下点时间以后视频被拨到第几秒、叫没叫它放（检查里那段视频只有 3 秒，真拨过去会被截在结尾）；
  // 叫它放以后照真视频那样算放过（played 不空）、报一声在放（文字稿跟着亮照它）
  const spy = (file) => { const one = player(file); window.__vt.sought = null; window.__vt.played = false;
    Object.defineProperty(one, 'currentTime', { configurable: true, get: () => window.__vt.sought ?? 0, set: (value) => { window.__vt.sought = value; } });
    Object.defineProperty(one, 'played', { configurable: true, get: () => ({ length: window.__vt.played ? 1 : 0 }) });
    one.play = () => { window.__vt.played = true; one.dispatchEvent(new Event('playing')); return Promise.resolve(); }; };
  const toasts = () => S.$$('.toast:not([data-leaving]) .toast-message').map((one) => one.textContent);
  const toastButton = (text) => S.$$('.toast:not([data-leaving]) button').find((one) => one.textContent === text);
  // 在设置弹出的窗口里照用户那样填（React 认的写法）
  const fill = (fields) => Object.entries(fields).forEach(([name, value]) => {
    const box = S.$(`.sheet [data-field="${name}"] input`);
    Object.getOwnPropertyDescriptor(HTMLInputElement.prototype, 'value').set.call(box, value);
    box.dispatchEvent(new Event('input', { bubbles: true }));
  });
  const ready = (on) => Object.assign(window.__fakeShell.settings.transcribe, on ? { engine: 'online', url: 'https://api.openai.com/v1', model: 'whisper-1', key: 'sk-good' } : { engine: null });
  // 只给这一条设好详情：一个视频（file 2.mp4）
  const single = (id, color, transcript = null) => { const f = window.__fakeShell, it = f.items.find((one) => one.id === id);
    f.setDetail(id, { id, source: 'x', url: it.url, saved_at: it.saved_at, file: `/Users/me/himind资料库/收藏/X/@${it.author_handle}/内容.md`,
      root: { id: '1', url: it.url, author_handle: it.author_handle, author_name: it.author_name, text: it.lead, published_at: it.published_at, quote: [], media: [
        { kind: 'video', width: 1280, height: 720, src: window.__qv.pic(1280, 720, color), state: 'done', link: `https://x.com/${it.author_handle}/status/1/video/1`,
          video: { file: '2.mp4', state: 'remote', lines: 720, qualities: window.__vd.qualities, src: window.__vd.webm, transcript, number: null } } ] },
      thread: [], comments: [] }); };
  // 列表那边（多选「更多 → 转文字」）
  const rowOf = (id) => S.$('.list-pane .item-row[data-item-id="' + id + '"]');
  const click = (id, mods = {}) => rowOf(id).dispatchEvent(new MouseEvent('click', { bubbles: true, cancelable: true, ...mods }));
  const rightClick = (id) => { const r = rowOf(id).getBoundingClientRect(); rowOf(id).dispatchEvent(new MouseEvent('contextmenu', { bubbles: true, cancelable: true, clientX: r.left + 40, clientY: r.top + 20 })); };
  const more = () => S.$$('.list-pane .tb-right .cap-button').find((one) => one.getAttribute('aria-label') === '更多')?.click();
  const menu = () => [...(S.$$('.menu:not([data-leaving])')[0]?.querySelectorAll('.menu-item .menu-name') ?? [])].map((one) => one.textContent);
  const pick = (text) => [...(S.$$('.menu:not([data-leaving])')[0]?.querySelectorAll('.menu-item') ?? [])].find((one) => one.querySelector('.menu-name')?.textContent === text)?.click();
  const esc = () => (document.activeElement ?? document.body).dispatchEvent(new KeyboardEvent('keydown', { key: 'Escape', code: 'Escape', bubbles: true, cancelable: true }));
  const plain = () => S.rows().map((one) => Number(one.dataset.itemId)).find((id) => !window.__fakeShell.items.find((one) => one.id === id)?.media?.some((m) => m.kind === 'video'));
  return { detail, row, caps, cap, state, label, why, dot, note, rowButton, card, cards, cardButtons, cardButton, foot, tabs, tab, pickTab, lines, paras, tidying, tidyNote, models, time, player,
    scroller, inView, spy, toasts, toastButton, fill, ready, single, rowOf, click, rightClick, more, menu, pick, esc, plain };
})();
true
JS
)" >/dev/null
W=window.__vt
plan=window.__fakeShell.video.transcribe

# —— 一条里两个视频，第一条一个、推文串里一个（后台照 内容.md 的先后数第几个）：第一个还没转，第二个上回没转成
ab eval "$W.id = window.__fakeShell.add({ authorHandle: 'talk_fan', lead: '两段讲话', wire: { media: [
  { kind: 'video', width: 1280, height: 720, thumb: $P.pic(1280, 720, '#5b7fa6') }, { kind: 'video', width: 1280, height: 720, thumb: $P.pic(1280, 720, '#a65b7f') } ] } }); true" >/dev/null
ab eval "(() => { const f = window.__fakeShell, it = f.items.find((one) => one.id === $W.id);
  const video = (file, number, transcript) => ({ kind: 'video', width: 1280, height: 720, src: $P.pic(1280, 720, '#5b7fa6'), state: 'done', link: 'https://x.com/talk_fan/status/1/video/1',
    video: { file, state: 'remote', lines: 720, qualities: $V.qualities, src: $V.webm, transcript, number } });
  const post = (id, text, media) => ({ id, url: it.url, author_handle: it.author_handle, author_name: it.author_name, text, published_at: it.published_at, quote: [], media });
  f.setDetail(it.id, { id: it.id, source: 'x', url: it.url, saved_at: it.saved_at, file: '/Users/me/himind资料库/收藏/X/@talk_fan/内容.md',
    root: post('1', '两段讲话', [video('2.mp4', 1, null)]),
    thread: [post('2', '第二段', [video('4.mp4', 2, { state: 'failed', progress: 0, error: '原视频已不可访问', segments: [] })])], comments: [] }); return true; })()" >/dev/null
ab eval "$P.openRow($W.id); true" >/dev/null
expect "服务还没设好：属性表最后一行「视频文字」，还没转过的不出胶囊，写「请先在设置中选择识别方式」、带「去设置」（防：点了才知道不行，或者点了没反应）" \
  "$W.row() === $W.detail().querySelector('.item-info').lastElementChild && $W.note() === '请先在设置中选择识别方式' && !!$W.rowButton('打开设置') && $W.caps().length === 1"
check "上回没转成的照旧有一颗：红点、写第几个视频、「转写失败 · 重试」，原因停上去看（防：没转成就一直空着，不知道出了什么事）" "$W.state(0) === 'failed' && $W.dot(0) === 'failed' && $W.label(0) === '视频 2 · 转写失败 · 重试' && $W.why(0) === '原视频已不可访问'"
check "视频下面不再画字，胶囊都在属性表那一行里（防：状态写在视频下面一行行蓝字，看不出转好的放在哪）" "$W.detail().querySelectorAll('.vt-cap').length === $W.caps().length && !$W.detail().querySelector('.tw-media-stack ~ .vt, .tw-media-stack ~ .transcript')"

# —— 没设好：点「去设置」，设好回来接着点
ab eval "$W.rowButton('打开设置').click(); true" >/dev/null
expect "点「去设置」：打开设置的 AI 功能那一页，有「视频转写」那一组（防：说要去设置，却不知道在哪一页）" "window.__shell.title() === 'AI 功能' \
  && !!document.querySelector('.settings [data-group=\"视频转文字\"]') && $plan.asked.length === 0"
ab eval "document.querySelector('.settings [data-row=\"用什么转\"] .select').click(); true" >/dev/null
expect "在设置里点「用什么转」：有本机模型" "[...document.querySelectorAll('.menu:not([data-leaving]) .menu-item')].some((one) => one.textContent === '本地语音识别')"
ab eval "[...document.querySelectorAll('.menu:not([data-leaving]) .menu-item')].find((one) => one.textContent === '本地语音识别').click(); true" >/dev/null
expect "选本机模型（本地语音识别还没下）：后台记下了" "window.__fakeShell.settings.transcribe.engine === 'local'"
ab eval "document.querySelector('.sb [data-leave]').click(); true" >/dev/null
expect "点「返回」：这一行写本机模型尚未下载、去「模型」下载（视频转文字第 03 张；防：选了本机模型还说「请先在设置中选择识别方式」）" "$W.note() === '本地语音识别尚未下载，请在设置的「模型」中下载' && !!$W.rowButton('打开设置')"
ab eval "$W.rowButton('打开设置').click(); true" >/dev/null
expect "再点「去设置」：又打开设置的 AI 功能那一页" "window.__shell.title() === 'AI 功能' && !!document.querySelector('.settings [data-group=\"视频转文字\"]') \
  && $plan.asked.length === 0"
ab eval "document.querySelector('.settings [data-row=\"用什么转\"] .select').click(); true" >/dev/null
expect "在设置里点「用什么转」：有在线语音识别服务" "[...document.querySelectorAll('.menu:not([data-leaving]) .menu-item')].some((one) => one.textContent === '在线语音识别服务')"
ab eval "[...document.querySelectorAll('.menu:not([data-leaving]) .menu-item')].find((one) => one.textContent === '在线语音识别服务').click(); true" >/dev/null
expect "选它：弹出填服务的窗口" "document.querySelector('.sheet:not([data-leaving]) .sheet-title')?.textContent === '在线语音识别服务'"
ab eval "$W.fill({ url: 'https://api.openai.com/v1', model: 'whisper-1', key: 'sk-good' }); [...document.querySelectorAll('.sheet .button')].find((one) => one.textContent === '保存').click(); true" >/dev/null
expect "填好存上：窗口收起，后台记下了网上的" "!document.querySelector('.sheet:not([data-leaving])') && window.__fakeShell.settings.transcribe.engine === 'online'"
ab eval "document.querySelector('.sb [data-leave]').click(); true" >/dev/null
expect "设好了点「返回」：差什么、「去设置」都不见了，两个视频各一颗胶囊、标后台数的第几个（防：设好了回来还说没设好；两个视频共用一颗）" "$W.note() === '' && !$W.rowButton('打开设置') && $W.caps().length === 2 && $W.state(0) === 'none' && $W.label(0) === '视频 1 · 转写' && $W.label(1) === '视频 2 · 转写失败 · 重试'"

# —— 点了：正在排队 → 正在转文字几成 → 转好了「视频 1」
ab eval "$pace.hold('transcribe'); $W.cap(0).click(); true" >/dev/null
expect "点了：叫后台转这一个，胶囊变灰点「正在排队」，停上去看正在等待其他视频完成（防：点了没反应，又点好几下）" "JSON.stringify($plan.asked.at(-1)) === JSON.stringify({ id: $W.id, file: '2.mp4' }) && $W.state(0) === 'queued' && $W.dot(0) === 'waiting' && $W.label(0) === '视频 1 · 正在排队' && $W.why(0) === '正在等待其他视频完成'"
ab eval "$pace.step('transcribe')" >/dev/null
expect "在转：呼吸的点、转到几成（防：转得慢时以为卡住了）" "$W.state(0) === 'running' && $W.dot(0) === 'running' && $W.label(0) === '视频 1 · 正在转写 50%'"
ab eval "window.__asked = $plan.asked.length; $W.cap(0).click(); true" >/dev/null
check "在转时点胶囊不算（防：点两次排两回）" "$plan.asked.length === window.__asked && $W.cap(0).getAttribute('aria-disabled') === 'true'"
ab eval "$pace.release('transcribe')" >/dev/null
expect "转好了：胶囊写「视频 1」、带向下的小箭头，还没展开（防：转好了自己铺开一大片，把评论挤到很下面）" "$W.state(0) === 'done' && $W.label(0) === '视频 1' && $W.cap(0).getAttribute('aria-expanded') === 'false' && !!$W.cap(0).querySelector('.icon') && !$W.card()"
ab eval "$W.cap(0).click(); true" >/dev/null
expect "点「视频 1」：这一行下面展开卡片，没整理过的只有时间线、不出两页，展开就是整份五段（防：看不出转好的文字在哪；只露一截还要再点「展开」）" "!!$W.card() && $W.cap(0).getAttribute('aria-expanded') === 'true' && $W.tabs().length === 0 && $W.card().dataset.page === 'timeline' && JSON.stringify($W.lines()) === JSON.stringify(['00:00大家好，今天聊聊怎么做笔记。', '00:07先说为什么要记：记下来的东西才能被找回来。', '00:15再说记什么：别人的观点、自己的想法、要做的事。', '00:22最后说怎么记：一条一件事，写清楚出处。', '00:30好，今天就到这里。'])"
check "卡片在胶囊那一排下面、属性表里，右上角只有「收起」；五段不长，底下不再放「收起」" "$W.card().getBoundingClientRect().top >= $W.cap(0).getBoundingClientRect().bottom && $W.row().contains($W.card()) && JSON.stringify($W.cardButtons()) === JSON.stringify(['收起']) && !$W.foot()"
check "说的话标成内容（防：写法检查把视频里的人说的话当成界面的字挑毛病）" "[...$W.card().querySelectorAll('.vt-seg > span')].every((one) => one.hasAttribute('data-content'))"

# 时间线里的时间：滚回那个视频、从那一秒放
ab eval "$W.spy('2.mp4'); const box = $W.scroller($W.card()); box.scrollTop = box.scrollHeight; true" >/dev/null
expect "滚到最下面，第一条的视频看不见了（检查自己的准备）" "!$W.inView($W.player('2.mp4'))"
ab eval "$W.time('00:15').click(); true" >/dev/null
expect "点时间线里的「00:15」：页面滚回第一条的视频，从第 15 秒开始放（防：视频离文字稿远，点了不知道在放哪）" "$W.inView($W.player('2.mp4')) && $W.sought === 15 && $W.played === true"
check "时间读屏软件念「从 00:15 开始播放」" "$W.time('00:15').getAttribute('aria-label') === '从 00:15 开始播放'"
expect "放起来以后卡片里「00:15」那一句亮（文字稿跟着放到哪亮，推文的视频也一样），只亮它；视频不停在顶上，没有「回到正在说的」" \
  "(() => { const lit = [...$W.card().querySelectorAll('.vt-seg[data-now]')]; return lit.length === 1 && lit[0].querySelector('.vt-at') === $W.time('00:15')
    && !$W.card().querySelector('.vt-back'); })()"
ab eval "$W.cardButton('收起').click(); true" >/dev/null
expect "点「收起」：收回成胶囊，焦点回到「视频 1」（防：收起以后焦点丢到页面开头）" "!$W.card() && $W.cap(0).getAttribute('aria-expanded') === 'false' && document.activeElement === $W.cap(0)"

# —— 没转成的重试：先又没成、说新的原因，再成
ab eval "$plan.failure = '无法连接网络（服务那边没回话）'; $W.cap(1).click(); true" >/dev/null
expect "点「重试」又没成：停上去看这回的原因，还能再重试（防：一直显示上回的原因）" "$W.state(1) === 'failed' && $W.why(1) === '无法连接网络（服务那边没回话）' && $W.label(1) === '视频 2 · 转写失败 · 重试' && $plan.asked.at(-1).file === '4.mp4'"
# 后台说没设好（在别处把服务改掉了）：提示条带「去设置」，那颗照旧是没转成、能重试
ab eval "$W.ready(false); $W.cap(1).click(); true" >/dev/null
expect "后台说服务没设好：提示条说请先在设置中选择识别方式、带「去设置」（防：点了没反应，不知道为什么）" "$W.toasts().includes('请先在设置中选择识别方式') && !!$W.toastButton('打开设置') && $W.state(1) === 'failed'"
ab eval "$W.ready(true); $plan.failure = null; $W.cap(1).click(); true" >/dev/null
expect "设好了再点「重试」：转好了，两颗各是各的（防：两个视频的文字混在一起）" "$W.state(1) === 'done' && $W.label(1) === '视频 2' && $W.state(0) === 'done' && $W.label(0) === '视频 1'"
ab eval "$W.cap(1).click(); true" >/dev/null
expect "点「视频 2」：开的是视频 2 的卡片" "$W.card()?.getAttribute('aria-label') === '视频 2 的文字稿' && $W.cap(1).getAttribute('aria-expanded') === 'true'"
ab eval "$W.cap(0).click(); true" >/dev/null
expect "再点「视频 1」：换成视频 1 的，同时只开一张（防：几张卡片叠着往下排，分不清哪段是哪个视频的）" "$W.cards() === 1 && $W.card()?.getAttribute('aria-label') === '视频 1 的文字稿' && $W.cap(1).getAttribute('aria-expanded') === 'false'"

# —— 很长的文字稿：卡片底下也有「收起」
ab eval "$W.long_id = window.__fakeShell.add({ authorHandle: 'talk_long', lead: '很长的讲话', wire: { media: [ { kind: 'video', width: 1280, height: 720, thumb: $P.pic(1280, 720, '#7f5ba6') } ] } }); $W.single($W.long_id, '#7f5ba6', { state: 'done', progress: 1, segments: Array.from({ length: 12 }, (_, n) => ({ start: n * 10, end: n * 10 + 9, text: '第 ' + (n + 1) + ' 段话' })) }); true" >/dev/null
ab eval "$P.openRow($W.long_id); true" >/dev/null
expect "只有一个视频：胶囊写「文字稿」（防：只有一个也写「视频 1」）" "$W.caps().length === 1 && $W.label(0) === '文字稿'"
ab eval "$W.cap(0).click(); true" >/dev/null
expect "十二段的卡片：整份露出来，底下也有「收起」（防：读到底还要滚回上面才能收起）" "$W.lines().length === 12 && !!$W.foot() && $W.foot().textContent === '收起'"
ab eval "$W.foot().click(); true" >/dev/null
expect "点底下的「收起」：收回成胶囊，焦点回到「文字稿」" "!$W.card() && document.activeElement === $W.cap(0)"

# —— 列表多选「更多 → 转写」（第 04 张）：上面那条两个都转过了，再来一条还没转的
ab eval "$W.more_id = window.__fakeShell.add({ authorHandle: 'talk_more', lead: '还没转的讲话', wire: { media: [ { kind: 'video', width: 1280, height: 720, thumb: $P.pic(1280, 720, '#7fa65b') } ] } }); $W.single($W.more_id, '#7fa65b'); true" >/dev/null
expect "两条都在列表里（检查自己的准备）" "!!$W.rowOf($W.id) && !!$W.rowOf($W.more_id) && $W.plain() !== undefined"
# 右键前先等列表停稳（那一行的位置连着 0.6 秒不动）：刚加了两条，列表还在挪时菜单一开就被外面的滚动关掉（菜单本来就这样）。
# 不把它滚过来：右键是直接发给那一行的，不用露全；滚了列表，后面打开最上面新加的那几条时它们没画出来。
# 待定第 157 张：CI 上连着两回一个菜单都没开着，那一行在屏幕下面只露出一点。等的时候菜单没了就再右键一回（隔 1 秒以上，
# 不和还没画出来的那个打架），过了也印一行「偶发」，带上右键以后菜单会因它关的事（谁滚过、窗口失焦、变大小，右键后几毫秒）；等满了还不对，印出现场
ab eval "$W.plain_id = $W.plain(); true" >/dev/null
steady "(() => { const r = $W.rowOf($W.plain_id)?.getBoundingClientRect(); return r ? Math.round(r.top) : -1; })()"
ab eval "(() => { window.__right = { at: Date.now(), tries: 1, scrolls: [] }; \
const note = (what) => window.__right.scrolls.length < 8 && window.__right.scrolls.push(what + '@' + (Date.now() - window.__right.at)); \
document.addEventListener('scroll', (event) => note(String(event.target.className || event.target.nodeName)), true); \
window.addEventListener('blur', () => note('窗口失焦')); window.addEventListener('resize', () => note('窗口变大小')); \
$W.rightClick($W.plain_id); })(); true" >/dev/null
expect "没有视频的那条，右键菜单里没有「转写」（防：点了没用的一项）" "(() => {
  const open = window.__shell.\$\$('.menu:not([data-leaving])').length > 0, row = $W.rowOf($W.plain_id);
  if (!open && row && Date.now() - window.__right.at > 1000 * window.__right.tries) {
    window.__right.tries += 1;
    $W.rightClick($W.plain_id);
  }
  if ($W.menu().includes('复制路径给 AI') && !$W.menu().includes('转写')) return true;
  const r = row?.getBoundingClientRect();
  return JSON.stringify({ menus: window.__shell.\$\$('.menu').length, menu: $W.menu(), row: r && [Math.round(r.top), Math.round(r.bottom)],
    view: innerHeight, tries: window.__right.tries, scrolls: window.__right.scrolls });
})()"
again=$(ab eval "window.__right.tries > 1 ? window.__right.scrolls.join('、') || '什么都没有' : ''" | tail -1 | tr -d '"')
[[ -z $again ]] || print -r -- "⚠ 偶发：转写「没有视频的那条右键」菜单第一回没开住，又右键一回才开（待定第 157 张；右键后：$again）"
ab eval "$W.esc(); $W.click($W.id); setTimeout(() => $W.click($W.more_id, { metaKey: true }), 120); true" >/dev/null
expect "点一条、再 ⌘ 点一条，选了这两条（检查自己的准备）" "window.__shell.title() === '已选 2 条'"
ab eval "$W.more(); true" >/dev/null
expect "多选工具栏的「更多」里有「转写」，排在导出后面" "(() => { const m = $W.menu(); return m.indexOf('转写') === m.indexOf('导出 2 条') + 1; })()"
ab eval "$W.pick('转写'); true" >/dev/null
expect "点「转写」：叫后台把这两条一起排上（防：只排了右键的那一条）" "[...($plan.many.at(-1) ?? [])].sort().join() === [$W.id, $W.more_id].sort().join()"
expect "提示条说排上 1 个视频、2 个转过了跳过（防：转过的又从头转、多花一回钱；排没排上看不出来）" "$W.toasts().includes('已将 1 个视频加入转写队列；2 个此前已完成，已跳过')"
ab eval "window.__dropToasts?.()" >/dev/null
expect "刚才的提示条都收起了（检查自己的准备：下面看的提示条是这一回的）" "$W.toasts().length === 0"
ab eval "$W.ready(false); $W.more(); true" >/dev/null
expect "再开「更多」（检查自己的准备）" "$W.menu().includes('转写')"
ab eval "$W.pick('转写'); true" >/dev/null
expect "服务没设好：提示条说请先在设置中选择识别方式、带「去设置」（和详情里一样）" "$W.toasts().includes('请先在设置中选择识别方式') && !!$W.toastButton('打开设置')"
ab eval "$W.ready(true); $W.esc(); $P.openRow($W.more_id); true" >/dev/null
expect "打开排上的那条：胶囊在转或者已经转好了（防：排上了详情里看不出来）" "['queued', 'running', 'done'].includes($W.state(0)) && $W.caps().length === 1"
expect "等一会儿：转好了，只有一个视频写「文字稿」" "$W.state(0) === 'done' && $W.label(0) === '文字稿'"

# —— 整理（第 05 张）：开着「自动校对」，还没给「校对」分模型
ab eval "window.__fakeShell.settings.transcribe.tidy = true; delete window.__fakeShell.ai.uses.tidyTranscript; true" >/dev/null
ab eval "$W.tidy_id = window.__fakeShell.add({ authorHandle: 'talk_tidy', lead: '要整理的讲话', wire: { media: [ { kind: 'video', width: 1280, height: 720, thumb: $P.pic(1280, 720, '#a6a65b') } ] } }); $W.single($W.tidy_id, '#a6a65b'); true" >/dev/null
ab eval "$P.openRow($W.tidy_id); true" >/dev/null
expect "打开要整理的那条（检查自己的准备）" "$W.state(0) === 'none' && $W.label(0) === '转写'"
ab eval "$W.cap(0).click(); true" >/dev/null
expect "没分模型：转好以后胶囊照样写「文字稿」（校对失败的原因在卡片里）" "$W.state(0) === 'done' && $W.label(0) === '文字稿'"
ab eval "$W.cap(0).click(); true" >/dev/null
expect "打开卡片：出「校对稿｜时间线」，默认校对稿那一页写「校对失败」、原因停上去看、带「重试」（防：只是没整理，看不出为什么）" "JSON.stringify($W.tabs()) === JSON.stringify(['校对稿', '时间线']) \
  && $W.tab() === '校对稿' && $W.tidying() === 'failed' && $W.tidyNote()?.textContent === '校对失败' && $W.tidyNote()?.title === '尚未为「校对」选择模型，请在设置的「AI 功能」中选择' \
  && !!$W.cardButton('重试') && $W.paras().length === 0"
ab eval "$W.pickTab('时间线'); true" >/dev/null
expect "切到时间线：原文照样能看（防：没整理成，原文也不给看）" "$W.tab() === '时间线' && $W.lines().length === 5"
ab eval "$W.pickTab('校对稿'); true" >/dev/null
expect "切回校对稿（检查自己的准备）" "$W.tab() === '校对稿' && !!$W.cardButton('重试')"
ab eval "window.__dropToasts?.()" >/dev/null
expect "刚才的提示条都收起了（检查自己的准备：下面看的提示条是这一回的）" "$W.toasts().length === 0"
ab eval "$W.cardButton('重试').click(); true" >/dev/null
expect "没分模型点「重试」：提示条说去 AI 功能里选、带「去设置」（防：点了没反应）" "$W.toasts().includes('尚未为「校对」选择模型，请在设置的「AI 功能」中选择') && !!$W.toastButton('打开设置')"

# 分了模型：点「重试」正在排队整理 → 正在整理 → 整理稿
ab eval "window.__fakeShell.ai.uses.tidyTranscript = 'm00000001'; $pace.hold('transcribe'); $W.cardButton('重试').click(); true" >/dev/null
expect "分了模型再点：叫后台整理这一个，校对稿那一页写「正在排队校对」，胶囊写「正在校对」（防：点了没反应）" "JSON.stringify($plan.tidyAsked.at(-1)) === JSON.stringify({ id: $W.tidy_id, file: '2.mp4' }) && $W.tidying() === 'queued' && $W.tidyNote()?.textContent === '正在排队校对' && $W.label(0) === '正在校对' && $W.dot(0) === 'waiting'"
ab eval "$pace.step('transcribe')" >/dev/null
expect "在整理：呼吸的点、写「正在校对」，胶囊也是（防：看不出整理到哪了）" "$W.tidying() === 'running' && $W.tidyNote()?.textContent === '正在校对' && $W.dot(0) === 'running' && !$W.cardButton('重试')"
ab eval "$pace.release('transcribe')" >/dev/null
expect "整理好了：看的是校对稿，两段全露出来，胶囊回到「文字稿」（防：整理好了还停在时间线）" "!$W.tidying() && $W.tab() === '校对稿' && JSON.stringify($W.paras()) === JSON.stringify(['大家好，今天聊聊怎么做笔记。先说为什么要记：记下来的东西才能被找回来。再说记什么：别人的观点、自己的想法、要做的事。', '最后说怎么记：一条一件事，写清楚出处。好，今天就到这里。']) && $W.label(0) === '文字稿'"
check "卡片底下一行小字写谁转的、谁整理的（待定第 29 张；防：看不出是哪个模型整理的）" "$W.models() === '转写：whisper-1 · 校对：Gemini 轻量'"
check "校对稿也标成内容（防：写法检查拿 AI 整理的字挑毛病）" "[...$W.card().querySelectorAll('.vt-para')].every((one) => one.hasAttribute('data-content'))"
ab eval "$W.pickTab('时间线'); true" >/dev/null
expect "切到时间线：带时间的五段（防：要核对时找不到原话）" "$W.tab() === '时间线' && $W.lines().length === 5 && $W.paras().length === 0"
ab eval "$W.cardButton('收起').click(); true" >/dev/null
expect "收起（检查自己的准备）" "!$W.card()"
ab eval "$W.cap(0).click(); true" >/dev/null
expect "收起再打开：又是校对稿（防：上回切到时间线，下回打开找不到校对稿）" "$W.tab() === '校对稿' && $W.paras().length === 2"

# 以前转好、没整理过的：开着整理时卡片右上角有「校对」，关着没有
ab eval "$P.openRow($W.more_id); true" >/dev/null
expect "换一条：卡片不跟过来（检查自己的准备；防：两条的视频都叫 2.mp4，上一条开着的卡片在这一条也开着）" "$W.state(0) === 'done' && !$W.card()"
ab eval "$W.cap(0).click(); true" >/dev/null
expect "以前转好的那条：卡片右上角有「校对」（防：打开整理以后，以前转好的没法补一份）" "JSON.stringify($W.cardButtons()) === JSON.stringify(['校对', '收起']) && $W.tabs().length === 0"
ab eval "$W.cardButton('校对').click(); true" >/dev/null
expect "点「校对」：整理好了，出两页、看的是校对稿，「校对」不见了（防：点了没反应）" "$plan.tidyAsked.at(-1)?.id === $W.more_id && $W.tab() === '校对稿' && $W.paras().length === 2 && !$W.cardButton('校对')"
ab eval "window.__fakeShell.settings.transcribe.tidy = false; $P.openRow($W.id); true" >/dev/null
expect "关着整理：换到转好的那条，卡片没开着（检查自己的准备）" "$W.state(0) === 'done' && !$W.card()"
ab eval "$W.cap(0).click(); true" >/dev/null
expect "关着整理：卡片只有「收起」、只有时间线（防：没让整理也多一颗按钮）" "JSON.stringify($W.cardButtons()) === JSON.stringify(['收起']) && $W.tabs().length === 0 && $W.lines().length === 5"
check "没整理过的：底下只写谁转的，没有「收起」（段不多）（防：写出「整理：」后面空着）" "$W.models() === '转写：whisper-1' && !$W.foot()"
check "中文的文字稿没有「翻译」（待定第 29 张；防：中文的也让人翻、白花钱）" "!$W.cardButton('翻译') && $W.card().dataset.showing === 'original'"

# —— 翻译（待定第 29 张）：外文的卡片右上角有「翻译」，用「外文翻译」那个模型两页都翻，翻好了「译 · 显示原文」
ab eval "$(cat <<'JS'
(() => {
  const en = [['Hello everyone, today we talk about notes.', 0], ['First, why we write things down.', 4.5]].map(([text, start]) => ({ start, end: start + 4.5, text }));
  window.__vt.en_id = window.__fakeShell.add({ authorHandle: 'talk_en', lead: 'An English talk', wire: { media: [ { kind: 'video', width: 1280, height: 720, thumb: window.__qv.pic(1280, 720, '#5b8aa6') } ] } });
  window.__vt.single(window.__vt.en_id, '#5b8aa6', { state: 'done', progress: 1, segments: en, tidied: 'Hello everyone.\n\nWhy we write.', foreign: true,
    models: { transcribed: 'whisper-1', tidied: 'Gemini 轻量' } });
  delete window.__fakeShell.ai.uses.translate;
  return true;
})()
JS
)" >/dev/null
ab eval "$P.openRow($W.en_id); true" >/dev/null
expect "打开英文的那条（检查自己的准备）" "$W.state(0) === 'done' && $W.label(0) === '文字稿'"
ab eval "$W.cap(0).click(); true" >/dev/null
expect "外文的卡片：右上角有「翻译」，看的是原文（防：英文的看不懂，也没处翻）" "JSON.stringify($W.cardButtons()) === JSON.stringify(['翻译', '收起']) && $W.card().dataset.showing === 'original' && $W.paras()[0] === 'Hello everyone.'"
ab eval "window.__dropToasts?.()" >/dev/null
expect "刚才的提示条都收起了（检查自己的准备：下面看的提示条是这一回的）" "$W.toasts().length === 0"
ab eval "$W.cardButton('翻译').click(); true" >/dev/null
expect "没给外文翻译选模型：提示条说去选、带「去设置」，按钮写「重试翻译」（防：点了没反应）" "$W.toasts().includes('尚未选择翻译模型，请在设置的「AI 功能」中选择') && !!$W.toastButton('打开设置') && !!$W.cardButton('重试翻译')"
ab eval "window.__fakeShell.ai.uses.translate = 'm00000001'; $pace.hold('translateTranscript'); \
  $plan.translateFailure = '模型那边超时了'; $W.cardButton('重试翻译').click(); true" >/dev/null
expect "选了模型再点：按钮在做、等模型回话（防：等的时候看着像没点上，又点好几下）" "$W.cardButton('重试翻译')?.getAttribute('aria-busy') === 'true'"
ab eval "$pace.release('translateTranscript')" >/dev/null
expect "模型那边没成：提示条说「翻译失败」和原因，按钮还是「重试翻译」" "$W.toasts().includes('翻译失败：模型那边超时了') && $W.cardButton('重试翻译')?.getAttribute('aria-busy') !== 'true'"
ab eval "$plan.translateFailure = null; $W.cardButton('重试翻译').click(); true" >/dev/null
expect "翻好了：右上角「译」小标加「显示原文」，校对稿换成中文（防：翻好了还是英文）" "$W.card().dataset.showing === 'translation' && !!$W.card().querySelector('.vt-card-acts .tw-translated') && JSON.stringify($W.cardButtons()) === JSON.stringify(['显示原文', '收起']) && JSON.stringify($W.paras()) === JSON.stringify(['译文：Hello everyone.', '译文：Why we write.'])"
check "叫后台翻的是这个视频（防：翻成了别的视频）" "JSON.stringify($plan.translateAsked.at(-1)) === JSON.stringify({ id: $W.en_id, file: '2.mp4' })"
check "卡片底下写上谁翻的" "$W.models() === '转写：whisper-1 · 校对：Gemini 轻量 · 翻译：Gemini 轻量'"
ab eval "$W.pickTab('时间线'); true" >/dev/null
expect "时间线也是译文，时间照旧（防：只翻了校对稿）" "JSON.stringify($W.lines()) === JSON.stringify(['00:00译文：Hello everyone, today we talk about notes.', '00:04译文：First, why we write things down.'])"
ab eval "$W.cardButton('显示原文').click(); true" >/dev/null
expect "点「显示原文」：换回英文，按钮写「显示译文」、「译」小标没了（防：要核对原话时找不到）" "$W.card().dataset.showing === 'original' && $W.lines()[0] === '00:00Hello everyone, today we talk about notes.' && !!$W.cardButton('显示译文') && !$W.card().querySelector('.tw-translated')"
ab eval "$W.cardButton('收起').click(); true" >/dev/null
expect "收起（检查自己的准备）" "!$W.card()"
ab eval "$W.cap(0).click(); true" >/dev/null
expect "再打开：看的是译文（防：翻过的每次打开还是英文）" "$W.card().dataset.showing === 'translation' && $W.paras()[0] === '译文：Hello everyone.'"

# —— 开着「外文的转完翻成中文」时后台自己翻（待定第 29 张）：在翻时胶囊写「正在翻译」、卡片里「翻译」在做；没翻成写「重试翻译」、原因停上去看，点了直接翻
ab eval "$(cat <<'JS'
(() => {
  const W = window.__vt;
  W.auto_seg = [{ start: 0, end: 4.5, text: 'Notes help us remember.' }];
  W.auto = (translating, more = {}) => W.single(W.auto_id, '#a6855b', { state: 'done', progress: 1, segments: W.auto_seg, foreign: true, translating,
    models: { transcribed: 'whisper-1' }, ...more });
  // 翻到一半的：第一句换上中文，后两句还是原文
  W.half = (running) => ({ draft: { segments: ['笔记帮我们记住。', 'Write them down.', 'Read them again.'] },
    draft_progress: { done: 23, total: 55, pieces: 3, running } });
  W.auto_id = window.__fakeShell.add({ authorHandle: 'talk_auto', lead: 'Auto translate', wire: { media: [ { kind: 'video', width: 1280, height: 720, thumb: window.__qv.pic(1280, 720, '#a6855b') } ] } });
  W.auto({ state: 'running' });
  return true;
})()
JS
)" >/dev/null
ab eval "$P.openRow($W.auto_id); true" >/dev/null
expect "后台在翻：胶囊写「正在翻译」、蓝点（防：在翻看不出来，又点一回「翻译」、多花一回钱）" "$W.state(0) === 'translating' && $W.label(0) === '正在翻译' && $W.dot(0) === 'running'"
ab eval "$W.cap(0).click(); true" >/dev/null
expect "点开：照样看原文，「翻译」在做" "$W.card()?.dataset.showing === 'original' && $W.cardButton('翻译')?.getAttribute('aria-busy') === 'true'"
ab eval "$W.auto_seg = ['Notes help us remember.', 'Write them down.', 'Read them again.'].map((text, k) => ({ start: k * 4, end: k * 4 + 4, text })); \
  $W.auto({ state: 'running' }, $W.half(true)); true" >/dev/null
expect "翻好一段换一段：先换上中文、没翻到的是原文，胶囊和按钮写翻到百分之几（防：全部翻完才显示）" \
  "$W.card()?.dataset.showing === 'draft' && $W.lines()[0] === '00:00笔记帮我们记住。' && $W.lines()[1] === '00:04Write them down.' \
  && $W.label(0) === '正在翻译 41%' && !!$W.cardButton('正在翻译 41%') && $W.card().querySelector('[role=progressbar]')?.getAttribute('aria-valuenow') === '41'"
check "进度条、按钮都在卡片里面，这一栏没被顶宽（防：整页左右能滑、左边的字被切掉）" "(() => { const card = $W.card(), acts = card.querySelector('.vt-card-acts'); \
  return acts.getBoundingClientRect().right <= card.getBoundingClientRect().right \
  && card.getBoundingClientRect().right <= card.closest('.tweet-detail').getBoundingClientRect().right + 1; })()"
ab eval "$W.auto(undefined, $W.half(false)); true" >/dev/null
expect "停在半路：翻好的留着，写「已翻译 41%」和「继续翻译」" "$W.card()?.dataset.showing === 'draft' && !!$W.cardButton('继续翻译') \
  && $W.card().querySelector('.vt-card-acts').textContent.includes('已翻译 41%')"
ab eval "$W.auto({ state: 'failed', error: '模型那边超时了' }); true" >/dev/null
expect "后台没翻成：胶囊回到「文字稿」，卡片按钮写「重试翻译」、原因停上去看（防：没翻成看不出，也不知道为什么）" "$W.label(0) === '文字稿' && $W.cardButton('重试翻译')?.title === '模型那边超时了' && $W.cardButton('重试翻译')?.getAttribute('aria-busy') !== 'true'"
ab eval "$plan.translateFailure = null; $W.cardButton('重试翻译').click(); true" >/dev/null
expect "点「重试翻译」：直接翻好，换成译文、「显示原文」（防：没翻成以后只能等后台再排）" "$W.card()?.dataset.showing === 'translation' && $W.lines()[0] === '00:00译文：Notes help us remember.' && !!$W.cardButton('显示原文')"

# —— 内存统筹（本地模型统一管理第 03 张）：本机模型因为内存不够两个本地模型一起跑、要等建索引做完——提示条照实说，胶囊写正在排队、停上去看在等谁
ab eval "$W.mem_id = window.__fakeShell.add({ authorHandle: 'talk_mem', lead: '等内存的讲话', wire: { media: [ { kind: 'video', width: 1280, height: 720, thumb: $P.pic(1280, 720, '#5ba67f') } ] } }); $W.single($W.mem_id, '#5ba67f'); true" >/dev/null
ab eval "$pace.hold('transcribe'); $pace.step('transcribe'); $plan.waitingFor = '建立索引'; $P.openRow($W.mem_id); true" >/dev/null
expect "打开要等内存的那条（检查自己的准备）" "$W.caps().length === 1 && $W.label(0) === '转写'"
ab eval "$W.cap(0).click(); true" >/dev/null
expect "点「转写」、内存不够：提示条说建索引正在执行、转写已排进队伍、它做完就接着做（防：看着排着不动，以为坏了）" "$W.toasts().includes('可用内存不足，建立索引正在进行，转写已加入队列，稍后自动开始')"
expect "胶囊写正在排队、灰点，停上去看在等建索引（后台把在转的也说成在等内存时照样写排队；防：写「正在转写」像卡住了）" "$W.state(0) === 'running' && $W.dot(0) === 'waiting' && $W.label(0) === '正在排队' && $W.why(0) === '正在等待建立索引完成（可用内存不足，无法同时运行）'"
ab eval "$plan.waitingFor = null; $pace.release('transcribe')" >/dev/null
expect "轮到它了：转好了（防：等完内存没接着转）" "$W.state(0) === 'done'"

# —— 按意思搜让路（本地模型统一管理第 04 张）：内存不够时后台在转的视频给按意思搜让路，后台写在等「搜索」——胶囊写正在排队、停上去看让搜索先用
ab eval "$W.yield_id = window.__fakeShell.add({ authorHandle: 'talk_yield', lead: '让路的讲话', wire: { media: [ { kind: 'video', width: 1280, height: 720, thumb: $P.pic(1280, 720, '#5ba67f') } ] } }); $W.single($W.yield_id, '#5ba67f'); true" >/dev/null
ab eval "$pace.hold('transcribe'); $pace.step('transcribe'); $plan.waitingFor = '搜索'; $P.openRow($W.yield_id); true" >/dev/null
expect "打开让路的那条（检查自己的准备）" "$W.caps().length === 1 && $W.label(0) === '转写'"
ab eval "$W.cap(0).click(); true" >/dev/null
expect "在转的视频给按意思搜让了路：胶囊写正在排队、灰点，停上去看让搜索先用、搜完接着转（防：写成「等搜索做完」像卡住了，或写「正在转写」）" "$W.state(0) === 'running' && $W.dot(0) === 'waiting' && $W.label(0) === '正在排队' && $W.why(0) === '已暂停，搜索完成后自动继续'"
ab eval "$plan.waitingFor = null; $pace.release('transcribe')" >/dev/null
expect "搜完轮到它：接着转好了" "$W.state(0) === 'done'"
no_page_errors "视频转文字（详情）"
