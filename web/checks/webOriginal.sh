# 网页检查：普通网页的原版（网页这条线第 03 张；browserCheck.sh 拼进来跑，用 browserCheck.sh 里的 open_shell 和 $S）。
# 网页点开先看原版：存下来的整页放在详情里的一个框里（original-page 模块的 WebOriginal，框里那一段是 webPage.ts）。
# 检查里每篇都指向同一份假网页（checks/pages/web-original.html），和窗口同源、看得到框里面；正式版的框是另一个来源，框里那一段由外框放进去。
# 看：框和内容一样高、不越撑越高；钉在屏幕上的顶栏照第一屏定住、底栏挪到整页最后、盖满屏的弹窗收掉、藏着的抽屉接着藏；比详情宽的整个缩小、不切掉右边，
# 铺满窗口时照窗口那么宽排；打不开的图不画裂开的图标；点视频在浏览器打开原网页；焦点在框里时按键照样灵；
# 工具栏上「原版 | 正文」切换，换一篇又从原版看起；没存成的说为什么、没有切换。
ab set viewport 1440 900 >/dev/null
open_shell "?sources=all"
ab eval "$(cat <<'JS'
window.__wo = (() => {
  const S = window.__shell, F = window.__fakeShell;
  // 编出来的网页只有两条，照第一条再添两条（列表里排在前面）。除了最后一条（没存下原版），都存下了原版
  const [first, second] = F.items.filter((one) => one.source === 'web' && !one.trashed);
  const more = [1, 2].map((n) => ({ ...first, id: 990000 + n, url: `${first.url}-${n}`, article: { ...first.article, title: `添的第 ${n} 篇` } }));
  more.forEach((one) => F.articles.set(one.id, F.articles.get(first.id)));
  F.items = [...more, ...F.items];
  const webs = [...more, first, second];
  webs.forEach((one, n) => {
    const was = F.articles.get(one.id);
    F.articles.set(one.id, { ...was, original: n < webs.length - 1, page: { ...was.page, problem: n < webs.length - 1 ? null : 'too_big' } });
  });
  const body = () => S.$('.detail-pane .detail-body:not(.detail-ghost)');
  const box = () => body()?.querySelector('.web-original');
  const frame = () => box()?.querySelector('iframe');
  const doc = () => frame()?.contentDocument;
  const one = (id) => doc().getElementById(id);
  const at = (id) => one(id).getBoundingClientRect();
  const style = (id) => frame().contentWindow.getComputedStyle(one(id));
  const ready = () => !!box()?.hasAttribute('data-shown') && doc()?.readyState === 'complete' && !!box().style.getPropertyValue('--web-room');
  const opened = () => Number(S.$('.list-pane [data-row=article][data-selected]')?.dataset.itemId ?? 0);
  const options = () => [...S.$('.detail-pane .tb').querySelectorAll('.segmented [role=radio]')];
  const views = () => options().map((o) => o.textContent + (o.getAttribute('aria-checked') === 'true' ? '✓' : '')).join();
  const pick = (name) => options().find((o) => o.textContent === name).click();
  // 看得见的那么大：框自己排的宽、缩小以后占的宽、外面留的地方
  const size = () => { const f = frame().getBoundingClientRect(), b = box().getBoundingClientRect();
    return { asked: frame().clientWidth, seen: Math.round(f.width), room: Math.round(b.width), tall: Math.round(f.height), kept: Math.round(b.height) }; };
  // 工具栏上每颗按钮的左边在哪
  const bar = () => JSON.stringify([...S.$('.detail-pane .tb').querySelectorAll('button')].map((b) => Math.round(b.getBoundingClientRect().left * 2)));
  const row = (id) => S.$(`.list-pane [data-row=article][data-item-id="${id}"]`);
  const press = (key, code) => { frame().focus(); const Key = doc().defaultView.KeyboardEvent;
    doc().body.dispatchEvent(new Key('keydown', { key, code, bubbles: true, cancelable: true })); };
  const sent = (type) => F.sent.filter((m) => m.type === type).at(-1) ?? null;
  const item = (id) => F.items.find((i) => i.id === id);
  return { webs, body, box, frame, doc, one, at, style, ready, opened, views, pick, size, bar, row, press, sent, item };
})();
JS
)" >/dev/null
O=window.__wo
expect "侧栏里网页那一行出来了" "!!document.querySelector('.sb-nav [data-source=\"web\"]')"
ab eval "$S.\$('.sb-nav [data-source=\"web\"]').click()" >/dev/null
expect "点开网页：先看原版，不是正文；框的地址是这一篇的（防：几篇共用一个框）" \
  "$O.ready() && !$O.body().querySelector('.reading') && $O.frame().src.endsWith('/pages/web-original.html?item=' + $O.opened())"
expect "工具栏上有「原版 | 正文」，选着原版" "$O.views() === '原版✓,正文' || $O.views()"
expect "顶栏照第一屏定在最上面；开头还是一屏高 900（防：跟着框一起越撑越高，盖住整页）" \
  "$O.at('top').top === 0 && $O.at('hero').height === 900 || JSON.stringify([$O.at('top').top, $O.at('hero').height])"
expect "贴着屏幕底的那条挪到整页最后，不压着最后一段（防：横在正文中间）" \
  "(() => { const c = $O.at('cookies'), end = $O.doc().defaultView.innerHeight; return Math.abs(c.bottom - end) <= 1 \
  && $O.at('last').bottom <= c.top + 1 || JSON.stringify([c.top, c.bottom, end, $O.at('last').bottom]); })()"
expect "盖满整屏的弹窗收掉；藏在屏幕底下的抽屉接着藏（防：一开始就被弹窗挡住；框一高抽屉露在正文中间）" "$O.style('modal').display === 'none' && $O.style('drawer').visibility === 'hidden'"
expect "量到一半才到的内容照样排出来（防：图载得晚一点就被按成 0 高，原版里整张不见）" \
  "$O.at('late').height === 220 || JSON.stringify([$O.at('late').height, $O.one('late').style.cssText])"
expect "打不开的图不画裂开的图标，位置留着" \
  "$O.style('broken').visibility === 'hidden' && $O.at('broken').height === 200 \
  || JSON.stringify([$O.style('broken').visibility, $O.at('broken').height, $O.one('broken').complete])"
expect "比详情宽的整个缩小：框照 1100 排，缩到详情那么宽，右边不切掉（防：老网站切掉半边）" \
  "(() => { const s = $O.size(); return s.asked === 1100 && s.room < 1100 && Math.abs(s.seen - s.room) <= 1 && Math.abs(s.tall - s.kept) <= 1 \
  || JSON.stringify(s); })()"
expect "框横跨整个详情：左边贴着分隔线，右边到窗口边（防：线和网页之间露一道纸）" \
  "(() => { const b = $O.box().getBoundingClientRect(), d = $S.\$('.divider').getBoundingClientRect(), line = d.left + d.width / 2;
return Math.abs(b.left - line) <= 0.5 && Math.abs(b.right - innerWidth) <= 0.5 || JSON.stringify([b.left, line, b.right, innerWidth]); })()"
expect "框里自己不滚：和内容一样高，详情整个一起滚；最底下那一条不跟着滚" \
  "(() => { const bar = $O.body().querySelector('.info-bar'); \
  return $O.doc().documentElement.scrollHeight <= $O.frame().clientHeight + 1
&& !!bar && !bar.closest('.scroller') && Math.abs(bar.getBoundingClientRect().bottom - innerHeight) <= 1; })()"
ab eval "window.__woTall = $O.size().kept" >/dev/null
sleep 0.5
check "量完就停住，不再变高（防：越撑越高）" "$O.size().kept === window.__woTall || JSON.stringify([$O.size(), window.__woTall])"
ab eval "$O.one('video').click()" >/dev/null
expect "点网页里的视频（片源没存）：在浏览器里打开原网页" "$O.sent('open')?.url === $O.item($O.opened()).url"

# —— 切换：按钮不从鼠标底下跑掉，窗口宽、窄都一样
ab set viewport 1920 1080 >/dev/null
expect "窗口宽时工具栏跟着原版贴在详情两边，不缩在中间" \
  "(() => { const t = $S.\$('.detail-pane .tb .tb-right').getBoundingClientRect(); return !$S.animating() && $O.ready() \
  && Math.abs(innerWidth - t.right - $S.px('--detail-gutter')) <= 0.5 || innerWidth - t.right; })()"
ab eval "window.__woPage = $O.bar(); $O.pick('正文')" >/dev/null
expect "切到正文：工具栏上每颗按钮都在原来的位置" "!$O.box() && !$S.animating() && ($O.bar() === window.__woPage || $O.bar() + ' / ' + window.__woPage)"
ab eval "$O.pick('原版')" >/dev/null
ab set viewport 1440 900 >/dev/null
ab eval "$O.pick('正文')" >/dev/null
expect "点「正文」：换成存下来的正文，不说「未保存原版」" \
  "$O.views() === '原版,正文✓' && !!$O.body().querySelector('.reading .md-body') && !$O.box() && !$O.body().textContent.includes('未保存原版')"
ab eval "$O.pick('原版')" >/dev/null
expect "点「原版」：回到原版" "$O.views() === '原版✓,正文' && $O.ready()"
ab eval "$O.pick('正文')" >/dev/null
ab eval "window.__woFirst = $O.opened(); $O.row($O.webs.find((one) => one.id !== window.__woFirst && $O.row(one.id)).id).click()" >/dev/null
expect "换一篇又从原版看起（防：上一篇选的正文带过来）" "$O.opened() !== window.__woFirst && $O.views() === '原版✓,正文' && $O.ready()"

# —— 焦点在框里时按键照样灵
ab eval "window.__woFrom = $O.opened(); $O.press('j', 'KeyJ')" >/dev/null
expect "焦点在原版里按 J：换到下一篇（防：点过网页以后快捷键全不灵）" "$O.opened() !== window.__woFrom && $O.ready()"

# —— 铺满窗口：网页照整个窗口那么宽排，放得下就不缩
ab eval "$S.fullKey()" >/dev/null
expect "铺满窗口：放得下 1100 就不缩，网页照窗口那么宽排" \
  "$S.win().dataset.detail === 'full' && !$S.animating() && (() => { const s = $O.size(); return s.room > 1100 && s.asked === s.room \
  && s.seen === s.room || JSON.stringify(s); })()"
expect "铺满以后底栏还在整页最后、顶栏还在最上面" "Math.abs($O.at('cookies').bottom - $O.doc().defaultView.innerHeight) <= 1 && $O.at('top').top === 0"
ab eval "$S.fullKey()" >/dev/null
expect "退回分栏：又缩到详情那么宽" \
  "$S.win().dataset.detail === 'split' && !$S.animating() && (() => { const s = $O.size(); return s.asked === 1100 && Math.abs(s.seen - s.room) <= 1 \
  || JSON.stringify(s); })()"

# —— 没存成的
ab eval "window.__shell.\$('.list-pane [data-row=article][data-item-id=\"' + $O.webs.at(-1).id + '\"]')?.scrollIntoView(); \
  $O.row($O.webs.at(-1).id).click()" >/dev/null
expect "没存成原版的：看正文，上面说为什么、旁边「打开原文」；没有切换（防：切到一个空的原版）" \
  "$O.body().querySelector('.web-note p')?.textContent === '此网页过大（超过 60 MB），未保存原版打开原文' && $O.views() === '' && !!$O.body().querySelector('.md-body')"
ab eval "$O.body().querySelector('.web-note button').click()" >/dev/null
expect "点「打开原文」：在浏览器里打开这一篇" "$O.sent('open')?.url === $O.webs.at(-1).url"
no_page_errors "网页的原版"
