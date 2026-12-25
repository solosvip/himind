# 网页检查：GitHub 的首页（GitHub这条线第 11 张；browserCheck.sh 拼进来跑，用 browserCheck.sh 里的 open_shell 和 $S）。
# 1 找：打字就找、分堆、越少越大、标黄、按键、贴网址、空着时放宽；2 分类条和时间轴；3 往下滚缩成一条、刚收进来的、没有介绍的那一行；4 贴网址就收（第 12 张）。
ab set viewport 1440 900 >/dev/null
home_tools=$(cat <<'JS'
window.__hm = (() => {
  const S = window.__shell, F = window.__fakeShell;
  const box = (el) => { const r = el.getBoundingClientRect(); return { x: r.left, y: r.top, w: r.width, h: r.height, right: r.right, bottom: r.bottom }; };
  const tiles = () => S.$$('.home-tile:not([data-leaving])').sort((a, b) => a.getAttribute('aria-posinset') - b.getAttribute('aria-posinset'));
  const name = (one) => one?.querySelector('.project-name').textContent ?? '';
  const input = () => S.$('.home-find-input');
  const type = (text) => {
    input().focus();
    Object.getOwnPropertyDescriptor(HTMLInputElement.prototype, 'value').set.call(input(), text);
    input().dispatchEvent(new Event('input', { bubbles: true }));
  };
  const press = (key, more = {}) => document.activeElement.dispatchEvent(
    new KeyboardEvent('keydown', { key, code: key, bubbles: true, cancelable: true, ...more }));
  const tier = () => [...new Set(tiles().map((one) => one.dataset.tier))].join();
  const marked = () => tiles().length > 0 && tiles().every((one) => one.querySelector('mark'));
  const find = (called) => tiles().find((one) => name(one) === called);
  const meta = (one) => one.querySelector('.home-meta').innerText.replace(/\s+/g, ' ');
  const heading = () => S.$('.home-heading')?.innerText.replace(/\s+/g, ' ') ?? '';
  const num = (text) => Number(chip(text).children[2].textContent);
  const count = () => Number(S.$('.home-find-count').dataset.count);
  const chip = (text) => S.$$('.home-cat').find((one) => one.children[1].textContent === text);
  const chosen = () => tiles().find((one) => one.hasAttribute('data-selected'));
  const said = () => S.$('.empty-state')?.innerText.replace(/\s+/g, ' ') ?? '';
  const groups = () => S.$$('.home-heading').map((one) => one.dataset.group).join();
  const plot = () => S.$('.home-time-plot');
  // 时间轴上从第几根拖到第几根（只给一个就是点）
  const drag = (from, to = from) => {
    const at = (i) => { const b = box(S.$$('.home-time-month')[i]); return { clientX: b.x + b.w / 2, clientY: b.bottom - 4 }; };
    const send = (type, i) => plot().dispatchEvent(new PointerEvent(type, { bubbles: true, cancelable: true, button: 0, pointerId: 1, ...at(i) }));
    plot().setPointerCapture = () => {};
    send('pointerdown', from);
    if (to !== from) send('pointermove', to);
    send('pointerup', to);
  };
  const time = () => S.$('.home-find-time')?.textContent ?? '';
  const scroller = () => S.$('.list-pane .scroller');
  const button = (text) => S.$$('.list-pane .button').find((one) => one.textContent.startsWith(text));
  const go = () => S.$('.sb-nav [data-source="github"]').click();
  // 墙、输入框、时间轴的左右两边对不对得齐
  const edges = () => {
    const field = box(S.$('.home-find-row')), bars = S.$$('.home-time-month').map(box), row = tiles().map(box), top = Math.min(...row.map((b) => b.y));
    const first = row.filter((b) => Math.abs(b.y - top) < 1);
    return { left: [field.x, bars[0].x, first[0].x], right: [field.right, bars.at(-1).right, first.at(-1).right] };
  };
  const straight = (list) => Math.max(...list) - Math.min(...list) < 1;
  return {
    S, F, box, tiles, name, tier, marked, find, meta, heading, num, input, type, press, count, chip, chosen, said, groups, drag, time, scroller, button, go,
    edges, straight,
  };
})(); true
JS
)
H=window.__hm
open_home() { open_shell "?sources=all&projects=$1"; ab eval "$home_tools" >/dev/null; ab eval "$H.go()" >/dev/null; }

if section 1 找; then
open_home 130
expect "输入框、时间轴、墙左右对得齐（差不到一像素）" "$H.straight($H.edges().left) && $H.straight($H.edges().right) || JSON.stringify($H.edges())"
check "写着一共几个" "$H.count() === 130 && $S.\$('.home-find-count').innerText.replace(/\\s+/g, '').endsWith('个项目') || $S.\$('.home-find-count').innerText"
ab eval "$H.type('网页')" >/dev/null
expect "打字就找：个数变成找到的，对上的字标黄，不相干的不在" "$H.count() > 12 && $H.count() < 49 && $H.marked() && $H.tier() === 'm' \
  || $H.count() + $H.tier()"
check "剩得不多时多写一行：语言、星数、哪天收的" "/TypeScript.*1\\.8万/.test($H.meta($H.find('sitebloom'))) \
  && !!$H.tiles()[0].querySelector('.home-meta time')"
ab eval "$H.type('网页 组件')" >/dev/null
expect "再加一个词：剩得更少，封面更大" "$H.count() <= 12 && $H.tiles()[0].dataset.tier === 'l' || $H.count()"
ab eval "$H.type('mica-ui-2')" >/dev/null
expect "只剩一个：封面在左、字在右，两颗按钮" "$H.count() === 1 && $H.tier() === 'x' \
  && $H.tiles()[0].querySelectorAll('.home-acts .button').length === 2"
ab eval "$H.press('Enter', { metaKey: true })" >/dev/null
expect "⌘↩：在 GitHub 上打开第一个" "$H.F.sent.filter((one) => one.type === 'open').at(-1)?.url.endsWith('/mica-ui-2') || JSON.stringify($H.F.sent.at(-1))"
ab eval "$H.input().dispatchEvent(new KeyboardEvent('keydown', { key: 'Enter', keyCode: 229, isComposing: true, bubbles: true, cancelable: true }))" >/dev/null
check "拼音打到一半按 ↩ 不打开（防：选字的那一下把详情打开了）" "$S.detail() === 'none'"
ab eval "$H.press('Enter')" >/dev/null
expect "↩：打开第一个" "$S.detail() === 'split' && $H.name($H.chosen()) === 'mica-ui-2'"
ab eval "$S.hit('Escape')" >/dev/null
expect "Esc 先收起详情，字还在" "$S.detail() === 'none' && $H.input().value === 'mica-ui-2'"
ab eval "document.activeElement.blur(); $S.hit('Escape')" >/dev/null
ab eval "$H.input().value && $S.hit('Escape'); true" >/dev/null
expect "再按 Esc 清掉要找的字，回到全部" "$H.input().value === '' && $H.count() === 130 || $H.input().value + $H.count()"
ab eval "$S.hit('Slash', '/')" >/dev/null
expect "按 / 回到输入框" "document.activeElement === $H.input()"
ab eval "$H.press('ArrowDown')" >/dev/null
expect "↓ 从输入框到墙上：选中第一个，不打开" "$H.chosen()?.getAttribute('aria-posinset') === '1' && $S.detail() === 'none' && document.activeElement !== $H.input()"
ab eval "$S.hit('ArrowUp')" >/dev/null
expect "在第一排按 ↑ 回到输入框（防：下得去、上不来）" "document.activeElement === $H.input()"
# 时间、网址、空着
ab eval "$H.type('上个月 网页')" >/dev/null
expect "话里的时间认出来写在右边，剩下的照字找" "$H.time().includes('2026 年') && $H.count() > 0 && $H.marked() || $H.time() + $H.count()"
ab eval "$S.\$('.home-find-time').click()" >/dev/null
expect "点一下时间去掉它，要找的字还在" "$H.time() === '' && $H.input().value === '网页' || $H.input().value"
ab eval "$H.type('github.com/made-up-author/nothing-here')" >/dev/null
expect "贴一个没收过的项目网址：说没收藏过，给「在 GitHub 上打开」" "$H.said().includes('尚未收藏 made-up-author/nothing-here') && !!$H.button('在 GitHub 上打开') || $H.said()"
ab eval "$H.type('天文望远镜')" >/dev/null
expect "一个都没有：说没找到，能一下清掉" "$H.said().includes('没有找到项目') && $H.count() === 0 && !!$H.button('清除全部条件') || $H.said()"
ab eval "$H.type('上个月 组件'); $H.chip('自动化与效率').click()" >/dev/null
expect "几样条件对不上：写出是哪几样，试着放宽一样有几个" "$H.said().includes('没有同时符合这些条件') && !!$H.button('不限关键词') || $H.said()"
ab eval "window.__more = Number($H.button('不限关键词').textContent.match(/\\d+/)[0]); $H.button('不限关键词').click()" >/dev/null
expect "点「不限关键词」：真有这么多个，分类和时间还在" "$S.title() === '自动化与效率' && $H.count() === window.__more && $H.time() !== '' && !$H.said() || $S.title() + $H.count()"
no_page_errors "GitHub 首页：找"
fi

if section 2 分类、时间; then
open_home 130
check "每个分类的个数和「全部」对得上（防：同时在两个分类里的、子分类里的数丢了）" "(() => { \
  const mine = $H.F.items.filter((one) => one.source === 'github'); \
  return $H.num('全部') === mine.length && $H.num('尚未归类') === mine.filter((one) => !one.categories.length).length; })()"
ab eval "window.__n = $H.num('设计与创作'); $H.scroller().scrollTop = 0; $H.chip('设计与创作').click()" >/dev/null
expect "点一个分类：去它那一页，侧栏跟着亮，个数一样" "$S.title() === '设计与创作' && $H.count() === window.__n \
  && $H.chip('设计与创作').getAttribute('aria-pressed') === 'true' || $S.title() + $H.count()"
ab eval "$H.type('网页')" >/dev/null
expect "在分类里找：别的分类的个数也照这个词变" "$H.count() < window.__n && $H.num('数据与分析') === 0 && $H.chip('数据与分析').hasAttribute('data-empty')"
ab eval "$H.chip('开发与编程').click()" >/dev/null
expect "换一个分类：要找的字还在（防：换一类就要重打）" "$S.title() === '开发与编程' && $H.input().value === '网页' && $H.count() > 0"
ab eval "$H.chip('开发与编程').click()" >/dev/null
expect "再点一次回到全部" "$S.title() === '全部项目' && $H.input().value === '网页'"
ab eval "$S.\$('.home-find-clear').click()" >/dev/null
expect "「清除」：都清掉，焦点回到输入框" "$H.count() === 130 && $H.input().value === '' && document.activeElement === $H.input()"
ab eval "$H.drag(22)" >/dev/null
expect "时间轴点一个月：只留那个月的" "/^2026 年 \\d+ 月/.test($H.time()) && $H.count() > 0 && $H.count() < 40 || $H.time() + $H.count()"
ab eval "window.__one = $H.count(); $H.drag(22)" >/dev/null
expect "再点一次取消" "$H.time() === '' && $H.count() === 130 || $H.time()"
ab eval "$H.drag(23, 20)" >/dev/null
expect "从右往左拖一段也行：比一个月多" "/ – /.test($H.time()) && $H.count() > window.__one || $H.time() + $H.count()"
check "点过时间轴不留一圈蓝框" "getComputedStyle($S.\$('.home-time-plot')).outlineStyle === 'none' || getComputedStyle($S.\$('.home-time-plot')).outline"
ab eval "$H.press('ArrowLeft')" >/dev/null
expect "← 换到前一个月" "!/ – /.test($H.time()) && $H.time() !== '' || $H.time()"
ab eval "$H.press('Escape')" >/dev/null
expect "Esc 取消" "$H.time() === '' && $H.count() === 130"
no_page_errors "GitHub 首页：分类、时间"
fi

if section 3 滚动、新收的、没有介绍的; then
open_home 130
ab eval "$H.scroller().scrollTop = 900; true" >/dev/null
expect "往下滚：输入框缩成一条停在工具栏下面，一直看得见" "$S.\$('.home-find').hasAttribute('data-stuck') \
  && $H.box($H.input()).y >= 54 && $H.box($S.\$('.home-find')).bottom < 140 \
  || JSON.stringify($H.box($S.\$('.home-find')))"
expect "停住的那一条和上面工具栏那一条都不透，中间没有线（防：分类条从输入框底下透出来，字叠着字）" "[$S.\$('.home-find'), $S.\$('.list-pane .edge')] \
  .every((one) => getComputedStyle(one, '::before').opacity === '1' \
    && getComputedStyle(one, '::before').backgroundImage === getComputedStyle($S.win()).backgroundImage) \
  && getComputedStyle($S.\$('.list-pane .edge')).boxShadow === 'none' && getComputedStyle($S.\$('.list-pane .edge')).opacity === '1'"
ab eval "$H.type('网页')" >/dev/null
expect "滚到半路换了条件：回到墙的开头（防：停在半空，看见的是第三排）" "$H.tiles()[0].getAttribute('aria-posinset') === '1' \
  && $H.box($H.tiles()[0]).y > 100 && $H.box($H.tiles()[0]).y < 420 \
  || JSON.stringify($H.box($H.tiles()[0]))"
ab eval "$H.type(''); $H.scroller().scrollTop = 700; true" >/dev/null
expect "清掉以后全回来（检查自己的准备）" "$H.count() === 130"
# 开着详情：眼前那一块不动
ab eval "window.__eye = $H.tiles().find((one) => $H.box(one).y > 200); window.__eyeId = window.__eye.dataset.itemId; window.__eye.click()" >/dev/null
expect "点开一个：墙变窄，点的那块还整块看得见" "$S.detail() === 'split' && !$S.animating() && (() => { \
  const b = $H.box($H.chosen()); return $H.chosen().dataset.itemId === window.__eyeId && b.y > 100 && b.bottom <= innerHeight; })()"
expect "窄了以后左右照样对得齐" "$H.straight($H.edges().left) && $H.straight($H.edges().right) || JSON.stringify($H.edges())"

open_home 60
expect "有项目没有中文介绍：写着几个、能做什么" "$S.\$('.home-notice')?.dataset.kind === 'idle' && !!$H.button('生成介绍') || $S.\$('.home-notice')?.innerText"
ab eval "$H.F.ai.uses.projectIntro = 'm00000001'; $H.button('生成介绍').click()" >/dev/null
expect "点「生成介绍」：补写以前收的" "$H.F.sent.some((one) => one.path === '/v1/github/intros' && one.body?.includes('fill'))"
# 刚收进来三个：一个在写、一个没写成
ab eval "(() => { const ids = $H.tiles().slice(0, 3).map((one) => Number(one.dataset.itemId)), home = $H.F.projectHome; home.fresh = ids; \
  home.states = { [ids[0]]: { phase: 'waiting' }, [ids[1]]: { phase: 'failed', problem: '接口没有回应' } }; \
  $H.F.setOnline(false); $H.F.setOnline(true); })()" >/dev/null
expect "刚收进来的单独在最上面，写着走到哪了" "$H.groups() === 'fresh' && $H.heading().startsWith('新收藏的 3 个项目 1 个正在生成介绍') \
  && $H.tiles()[0].querySelector('.home-state')?.textContent === '等待生成介绍' \
  && $H.tiles()[1].querySelector('.home-state').title === '接口没有回应' || $H.groups() + $H.heading()"
check "没写成的那一行改说这个，能重试" "$S.\$('.home-notice').dataset.kind === 'failed' && !!$H.button('重试')"
ab eval "$S.\$('.home-notice [aria-label=不再提示]').click()" >/dev/null
expect "收起来就不再提" "!$S.\$('.home-notice')"
ab eval "$H.button('归入全部').click()" >/dev/null
expect "「归入全部」：和大家排在一起，一个不少" "$H.groups() === '' && $H.count() === 60 && $H.F.projectHome.fresh.length === 0 || $H.groups()"

open_home 3000
# 只量窗口被占住多久（找、分堆、换掉墙上的、排版），不等下一帧画出来：检查机没有显卡，光画一帧就要一两百毫秒，和首页快慢无关。
# 打三回取最快的一回：检查机偶尔被别的活占住一下，不是首页慢（真慢的三回都慢）
ab eval "(async () => { const took = [], found = []; for (const text of ['组件', '视频', '网页']) { const from = performance.now(); $H.type(text); \
  await null; document.body.offsetHeight; took.push(performance.now() - from); found.push($H.count()); \
  await new Promise((done) => requestAnimationFrame(() => requestAnimationFrame(done))); } \
  window.__took = Math.min(...took); window.__found = found.join(); })()" >/dev/null
expect "三千个里找，窗口占住不到四分之一秒，量完时已经找好了（防：打一个字卡一下；还没找就停表）" \
  "window.__took < 250 && window.__found === '125,125,875' && $H.tiles().length < 60 || window.__took + ' ' + window.__found"
no_page_errors "GitHub 首页：滚动、新收的、没有介绍的"
fi

if section 4 贴网址就收; then
open_home 60
incoming="$S.\$\$('.home-incoming-one').map((one) => one.querySelector('.project-name').textContent + ':' + one.dataset.state).join()"
online="$H.F.setOnline(false); $H.F.setOnline(true)"
ab eval "window.__opened = 0; $H.type('看看这个https://github.com/made-up-author/tiny-lamp，挺好')" >/dev/null
expect "夹在一句话里的网址也认得出：能收，也能去 GitHub 看" "$H.said().includes('尚未收藏 made-up-author/tiny-lamp') && !!$H.button('收藏此项目') || $H.said()"
ab eval "$H.press('Enter')" >/dev/null
expect "按 ↩：字清掉，墙最上面先占着一块，写着正在收取" "$incoming === 'tiny-lamp:running' && $H.input().value === '' && $H.count() === 60 \
  && $S.\$('.home-incoming').innerText.includes('正在收藏 1 个项目') && $S.\$('.home-incoming').innerText.includes('正在收取') || $incoming"
check "交给后台的是项目主页的网址" "$H.F.sent.some((one) => one.path === '/v1/phone/waiting/add' && one.body.includes('github.com/made-up-author/tiny-lamp\"'))"
check "占着的那块和墙对得齐" "$H.straight([$H.box($S.\$('.home-incoming-one')).x, ...$H.edges().left])"
ab eval "$H.type('github.com/Made-Up-Author/Tiny-Lamp')" >/dev/null
expect "收着的时候又贴一回：说正在收，不再给「收藏此项目」" "$H.said().includes('正在收藏') && !$H.button('收藏此项目') || $H.said()"
# 没收成；手机发来的也在；跟着星标没收成的不在
ab eval "$H.type(''); (() => { const one = (name, via, fetch) => ({ source: 'github', url: 'https://github.com/made-up-author/' + name, \
    received_at: '2026-11-10T00:59:00Z', via, fetch }); \
  const failed = { state: 'failed', why: '项目不存在，或已设为私密', can_retry: true }; \
  $H.F.phone.waiting = [one('tiny-lamp', 'window', failed), one('phone-lamp', 'inbox', { state: 'queued', can_retry: false }), \
    one('old-star', 'stars', failed)]; $online; })()" >/dev/null
expect "没收成的写原因，能重试、移除；手机发来的也在，跟着星标没收成的不在这里" "$incoming === 'tiny-lamp:failed,phone-lamp:queued' \
  && $S.\$('.home-incoming-one').innerText.includes('项目不存在，或已设为私密') && !!$H.button('重试') && !!$H.button('移除') || $incoming"
ab eval "$H.button('重试').click()" >/dev/null
expect "点「重试」：又去收" "$incoming === 'tiny-lamp:running,phone-lamp:queued' || $incoming"
# 收好了：名单里划掉、墙上多一个
ab eval "(() => { const { F } = $H, like = F.items.find((one) => one.source === 'github'), id = Math.max(...F.items.map((one) => one.id)) + 1; \
  F.items = [{ ...like, id, source_id: String(id), lead: 'tiny-lamp', author_handle: 'made-up-author', saved_at: '2026-11-10T01:00:00Z' }, ...F.items]; \
  F.projectHome.fresh = [id]; F.phone.waiting = F.phone.waiting.slice(1); $online; })()" >/dev/null
expect "收好了：占着的那块没了，真的那张在「新收藏的」里（防：两张一样的，或者收好了看不到）" \
  "$incoming === 'phone-lamp:queued' && $H.heading().startsWith('新收藏的 1 个项目') && $H.name($H.tiles()[0]) === 'tiny-lamp' || $incoming + $H.heading()"
ab eval "$H.type('https://github.com/made-up-author')" >/dev/null
expect "贴的是谁的主页：说清楚不是项目" "$H.said().includes('这是 made-up-author 的主页，不是项目') && !$H.button('收藏此项目') || $H.said()"
ab eval "$H.type('https://example.com/a/b'); $H.press('Enter')" >/dev/null
expect "别的网站的网址：说清楚，按 ↩ 也不收" "$H.said().includes('这不是 GitHub 项目的网址') && $incoming === '' && $H.F.phone.waiting.length === 2 || $H.said() + $incoming"
no_page_errors "GitHub 首页：贴网址就收"
fi
