# 网页检查：收件箱（browserCheck.sh 拼进来跑，自己开页、用 browserCheck.sh 里的 open_shell 和 $S；公众号这条线第 09 张，样子照第 12 张看定的）。
# 侧栏齿轮右边的图标和条数、点开是自己一页、每行写什么、在 Chrome 中打开、没装 Chrome、拷贝链接、移出和撤销、存好了自己移走、空着时怎么说。
# 每个 ✓ 后面写着它防什么问题。
ab set viewport 1440 900 >/dev/null
open_shell ""
P="window.__fakeShell.phone"
ab eval "$(cat <<'JS'
window.__ib = (() => {
  const S = window.__shell, $ = S.$, $$ = S.$$;
  const foot = () => $('[data-foot=inbox]');
  const badge = () => $('.inbox-count');
  const rows = () => $$('.inbox-row');
  const row = (n) => rows()[n];
  const toast = () => $$('.toast:not([data-leaving])').at(-1);
  const ago = (minutes) => new Date(Date.now() - minutes * 60000).toISOString();
  const link = (id, minutes, via) => ({ source: 'wechat', url: 'https://mp.weixin.qq.com/s/' + id, received_at: ago(minutes), via });
  const sent = (type) => window.__fakeShell.sent.filter((m) => m.type === type);
  const item = (name) => $$('.menu:not([data-leaving]) .menu-item').find((one) => one.querySelector('.menu-name')?.textContent === name);
  const meta = (n) => [...row(n).querySelectorAll('.inbox-meta > span')].map((s) => s.textContent);
  // 和齿轮一条中线、在它右边
  const besideGear = () => {
    const a = S.box($('[data-foot=settings]')), b = S.box(foot());
    return Math.abs(a.top + a.bottom - (b.top + b.bottom)) < 1 && b.left > a.right - 1;
  };
  // 数字胶囊在图标右半边的上面、不出侧栏
  const badgeClear = () => {
    const b = S.box(badge()), i = S.box(foot().querySelector('svg')), s = S.box($('.sb'));
    return b.left >= (i.left + i.right) / 2 && b.top < i.top && b.right <= s.right;
  };
  // 第一行的链接比那行小字的顶低多少（0 是在同一行，一行高是被裁掉了）
  const linkDrop = () => S.box(row(0).querySelector('.inbox-link')).top - S.box(row(0).querySelector('.inbox-meta')).top;
  const metaHeight = () => row(0).querySelector('.inbox-meta').getBoundingClientRect().height;
  return { foot, badge, rows, row, toast, link, sent, item, meta, besideGear, badgeClear, linkDrop, metaHeight };
})()
JS
)" >/dev/null
I="window.__ib"
SHORT="https://mp.weixin.qq.com/s/FakeArticleIdForCheck1"

expect "侧栏最下面齿轮右边有收件箱，一条都没有时不画数字（防：空着也挂个 0）" \
  "!!$I.foot() && $I.foot().getAttribute('aria-label') === '收件箱' && !$I.badge()"
check "和齿轮一条中线、在它右边（防：歪了一点）" "$I.besideGear()"
ab eval "$I.foot().click()" >/dev/null
expect "点开是收件箱自己一页；空着时写清楚这里放什么" \
  "$S.title() === '收件箱' && /收件箱是空的/.test($S.\$('.inbox-empty')?.textContent ?? '') && $I.foot().getAttribute('aria-current') === 'page'"

# 先按一下没人接的 Esc：检查用的浏览器会因此把页面当成在后台，browserCheck.sh 的 ab 要把它叫回来（待定第 143 张）
ab press Escape >/dev/null
check "按过没人接的 Esc，页面还算在前台（防：后面「看得见才做」的都不做了，时好时坏）" "document.visibilityState === 'visible'"
ab eval "$P.waiting = [$I.link('FakeArticleIdForCheck1', 12, 'inbox'), $I.link('FakeArticleIdForCheck2', 180, 'telegram')]" >/dev/null
expect "手机又发来两条：几秒内自己出现，图标上写 2（防：要关掉窗口重开才看得到）" \
  "$I.rows().length === 2 && $I.badge()?.textContent === '2' && $I.foot().getAttribute('aria-label') === '收件箱：2 条'"
check "每行写公众号文章、多久以前、从哪发来、链接" "$I.row(0).querySelector('.inbox-title').textContent === '公众号文章' &&
  $I.meta(0).join('|') === '12分钟前|来自 iPhone|${SHORT#https://}' && $I.meta(1)[1] === '来自 Telegram'"
check "工具栏标题后面写几条，不写推文的条数" "/收件箱\s*2/.test($S.\$('.list-pane .toolbar, .list-pane .tb')?.textContent ?? '')"
check "数字胶囊不压在图标上、不出侧栏（防：盖住图标看不清）" "$I.badgeClear()"
# 后台回得比隔几秒问一次的还慢（后台忙、资料库很大时会）：检查里半秒问一次，这里 0.8 秒才回
ab eval "window.__fakeShell.wait = 800; $P.waiting = [$I.link('FakeArticleIdForCheck3', 1, 'inbox'), ...$P.waiting]" >/dev/null
expect "后台慢的时候手机又发来一条：照样自己出现（防：每一回都被下一回作废，名单一直停在旧的，待定第 220 张）" "$I.badge()?.textContent === '3'"
ab eval "window.__fakeShell.wait = 0; $P.waiting = $P.waiting.slice(1)" >/dev/null
expect "又只剩两条（检查自己的准备）" "$I.badge()?.textContent === '2' && $I.rows().length === 2"

ab eval "$I.row(0).querySelector('.inbox-acts button').click()" >/dev/null
expect "在 Chrome 中打开：交给外框开的是这一条的链接" "$I.sent('chrome').at(-1)?.url === '$SHORT'"
check "打开了不弹提示（防：每点一下都冒一句废话）" "!$I.toast()"
ab eval "window.__fakeShell.chromeMissing = true; $I.row(0).querySelector('.inbox-acts button').click()" >/dev/null
expect "没装 Chrome：说清楚缺什么（防：点了没反应）" "/没有找到 Google Chrome/.test($I.toast()?.textContent ?? '')"
ab eval "window.__fakeShell.chromeMissing = false; $I.row(0).querySelector('[aria-label=更多]').click()" >/dev/null
expect "「更多」里是拷贝链接、移出收件箱" "!!$I.item('拷贝链接') && !!$I.item('移出收件箱')"
ab eval "$I.item('拷贝链接').click()" >/dev/null
expect "拷贝的是这一条的链接" "$I.sent('copy').at(-1)?.text === '$SHORT'"

ab eval "$I.row(0).querySelector('[aria-label=更多]').click()" >/dev/null
expect "菜单又打开了" "!!$I.item('移出收件箱')"
ab eval "$I.item('移出收件箱').click()" >/dev/null
expect "移出收件箱：那一行没了，图标上变成 1，能撤销" \
  "$I.rows().length === 1 && $I.badge()?.textContent === '1' && /已移出收件箱/.test($I.toast()?.textContent ?? '')"
ab eval "[...$I.toast().querySelectorAll('button')].find((b) => b.textContent === '撤销').click()" >/dev/null
expect "撤销：放回原来的位置（防：跑到最下面）" "$I.rows().length === 2 && $I.row(0).dataset.url === '$SHORT'"

ab eval "$P.waiting = $P.waiting.slice(1)" >/dev/null
expect "插件存好了一篇：那一行自己移走，数字跟着变" "$I.rows().length === 1 && $I.badge()?.textContent === '1'"
# 拿不全的推文也进来（公众号这条线第 17 张）：标题写「@账号 的推文」，链接里没有账号的写「推文」，图标是 X 的
ab eval "$P.waiting = [{ source: 'x', url: 'https://x.com/tool_amu/status/1880000000000000001', received_at: new Date().toISOString(), via: 'telegram' },
  { source: 'x', url: 'https://x.com/i/status/1880000000000000002', received_at: new Date().toISOString(), via: 'inbox' }]" >/dev/null
expect "拿不全的推文：写「@账号 的推文」，没有账号的写「推文」（防：推文那一行标题空着，或写成「公众号文章」）" \
  "$I.rows().length === 2 && $I.row(0).querySelector('.inbox-title').textContent === '@tool_amu 的推文' \
  && $I.row(1).querySelector('.inbox-title').textContent === '推文' && $I.meta(0)[2] === 'x.com/tool_amu/status/1880000000000000001'"
check "推文那一行的图标和侧栏 X 那一行的一样（防：用了公众号的图标）" \
  "$I.row(0).querySelector('.inbox-site svg')?.innerHTML === $S.\$('.sb [data-source=x] svg')?.innerHTML"
ab eval "$I.row(0).querySelector('.inbox-acts button').click()" >/dev/null
expect "在 Chrome 中打开推文：交给外框开的是推文自己的链接（插件照它认出是收件箱里的那一条）" \
  "$I.sent('chrome').at(-1)?.url === 'https://x.com/tool_amu/status/1880000000000000001'"
# 手机发来的小红书笔记（小红书这条线第 05 张）：标题写「小红书笔记」，图标是小红书的
ab eval "$P.waiting = [{ source: 'xhs', url: 'https://www.xiaohongshu.com/discovery/item/6a0000000000000000000001?xsec_token=CBfake&xsec_source=app_share',
  received_at: new Date().toISOString(), via: 'inbox' }]" >/dev/null
expect "小红书笔记：标题写「小红书笔记」，链接照收到的写（防：标题空着，或写成「公众号文章」）" \
  "$I.rows().length === 1 && $I.row(0).querySelector('.inbox-title').textContent === '小红书笔记' \
  && $I.meta(0)[2].startsWith('xiaohongshu.com/discovery/item/6a0000000000000000000001')"
# 这一串的假数据侧栏里只有 X，没有小红书那一行可比：图标从来源名单取，和 X、公众号走的是同一条路
check "小红书那一行有自己的图标，不是 X 的（防：没有图标、拿成别的来源的）" \
  "!!$I.row(0).querySelector('.inbox-site svg')?.innerHTML \
  && $I.row(0).querySelector('.inbox-site svg').innerHTML !== $S.\$('.sb [data-source=x] svg')?.innerHTML"
# 手机发来的抖音视频（抖音这条线第 05 张）：标题写「抖音视频」，图标是抖音的
ab eval "window.__ibXhsIcon = $I.row(0).querySelector('.inbox-site svg').innerHTML; \
  $P.waiting = [{ source: 'douyin', url: 'https://www.douyin.com/video/7700000000000000902', received_at: new Date().toISOString(), \
  via: 'telegram' }]" >/dev/null
expect "抖音视频：标题写「抖音视频」，链接照收到的写（防：标题写成来源名「抖音」，看不出是视频）" \
  "$I.rows().length === 1 && $I.row(0).querySelector('.inbox-title').textContent === '抖音视频' \
  && $I.meta(0)[2].startsWith('douyin.com/video/7700000000000000902')"
check "抖音那一行有自己的图标，不是 X、小红书的（防：没有图标、拿成别的来源的）" \
  "!!$I.row(0).querySelector('.inbox-site svg')?.innerHTML \
  && ![$S.\$('.sb [data-source=x] svg')?.innerHTML, window.__ibXhsIcon].includes($I.row(0).querySelector('.inbox-site svg').innerHTML)"
# 手机发来的 Reddit 帖子（Reddit这条线第 06 张）：标题写「Reddit 帖子」，图标是 Reddit 的
ab eval "window.__ibDouyinIcon = $I.row(0).querySelector('.inbox-site svg').innerHTML; \
  $P.waiting = [{ source: 'reddit', url: 'https://www.reddit.com/r/MadeUpModels/comments/1fake01/', received_at: new Date().toISOString(), \
  via: 'inbox' }]" >/dev/null
expect "Reddit 帖子：标题写「Reddit 帖子」，链接照收到的写（防：标题写成来源名「Reddit」，看不出是帖子）" \
  "$I.rows().length === 1 && $I.row(0).querySelector('.inbox-title').textContent === 'Reddit 帖子' \
  && $I.meta(0)[2].startsWith('reddit.com/r/MadeUpModels/comments/1fake01/')"
check "Reddit 那一行有自己的图标，不是 X、小红书、抖音的（防：侧栏里还藏着 Reddit，图标拿不到）" \
  "!!$I.row(0).querySelector('.inbox-site svg')?.innerHTML \
  && ![$S.\$('.sb [data-source=x] svg')?.innerHTML, window.__ibXhsIcon, window.__ibDouyinIcon].includes($I.row(0).querySelector('.inbox-site svg').innerHTML)"
# 手机发来的 YouTube 视频（YouTube这条线第 07 张）：标题写「YouTube 视频」，图标是 YouTube 的
ab eval "window.__ibRedditIcon = $I.row(0).querySelector('.inbox-site svg').innerHTML; \
  $P.waiting = [{ source: 'youtube', url: 'https://www.youtube.com/watch?v=fakeVid0001', received_at: new Date().toISOString(), via: 'inbox' }]" >/dev/null
expect "YouTube 视频：标题写「YouTube 视频」，链接照收到的写（防：标题写成来源名「YouTube」，看不出是视频）" \
  "$I.rows().length === 1 && $I.row(0).querySelector('.inbox-title').textContent === 'YouTube 视频' \
  && $I.meta(0)[2].startsWith('youtube.com/watch?v=fakeVid0001')"
check "YouTube 那一行有自己的图标，不是 X、小红书、抖音、Reddit 的（防：侧栏里还藏着 YouTube，图标拿不到）" \
  "!!$I.row(0).querySelector('.inbox-site svg')?.innerHTML && ![$S.\$('.sb [data-source=x] svg')?.innerHTML, window.__ibXhsIcon, \
  window.__ibDouyinIcon, window.__ibRedditIcon].includes($I.row(0).querySelector('.inbox-site svg').innerHTML)"
# 手机发来的普通网页（网页这条线第 05 张）：标题写「网页 · 网站名」，图标是网页来源的
ab eval "window.__ibYouTubeIcon = $I.row(0).querySelector('.inbox-site svg').innerHTML; \
  $P.waiting = [{ source: 'web', url: 'https://s.example.com/t/abc', site: 'blog.example.com', \
  received_at: new Date().toISOString(), via: 'inbox' }]" >/dev/null
expect "普通网页：标题写「网页 · 网站名」（短链接写跳到的网站），链接照收到的写（防：标题空着，或写成短链接的域名）" \
  "$I.rows().length === 1 && $I.row(0).querySelector('.inbox-title').textContent === '网页 · blog.example.com' \
  && $I.meta(0)[2].startsWith('s.example.com/t/abc')"
check "网页那一行有自己的图标，不是别的来源的（防：没有图标、拿成别的来源的）" \
  "!!$I.row(0).querySelector('.inbox-site svg')?.innerHTML && ![$S.\$('.sb [data-source=x] svg')?.innerHTML, window.__ibXhsIcon, \
  window.__ibDouyinIcon, window.__ibRedditIcon, window.__ibYouTubeIcon].includes($I.row(0).querySelector('.inbox-site svg').innerHTML)"
# 手机发来的 GitHub 项目 himind 自己去收（GitHub这条线第 05 张）：小字最前面写走到哪了，没收成的写为什么、能点「重试」，在 Chrome 中打开收进「更多」
ab eval "window.__ibGit = (name, fetch) => ({ source: 'github', url: 'https://github.com/made-up-author/' + name, received_at: new Date().toISOString(), \
  via: 'telegram', fetch }); \
  $P.waiting = [window.__ibGit('one', { state: 'running', can_retry: false }), window.__ibGit('two', { state: 'queued', can_retry: false }), \
  window.__ibGit('three', { state: 'paused', why: 'GitHub 限制了访问频率', until: new Date(new Date().setHours(23, 59, 0, 0)).toISOString(), can_retry: false }), \
  { ...window.__ibGit('four', { state: 'failed', why: '项目不存在，或已设为私密', can_retry: true }), via: 'stars' }, \
  $I.link('FakeArticleIdForCheck1', 12, 'inbox')]" >/dev/null
expect "GitHub 的项目：标题写名字；小字写正在收取、等待收取、停着的为什么和几点自动继续、没收成的为什么（防：看不出在等还是丢了）" \
  "$I.rows().slice(0, 4).map((row, n) => row.querySelector('.inbox-title').textContent + '|' + $I.meta(n)[0]).join() === [ \
  'GitHub 项目 · one|正在收取', 'GitHub 项目 · two|等待收取', 'GitHub 项目 · three|GitHub 限制了访问频率，23:59 自动继续', \
  'GitHub 项目 · four|项目不存在，或已设为私密'].join() || JSON.stringify($I.rows().map((_, n) => $I.meta(n)))"
check "跟着星标没收成的写「来自 GitHub 星标」（防：没从手机发过，不知道哪来的）" \
  "$I.meta(3).includes('来自 GitHub 星标') || JSON.stringify($I.meta(3))"
check "只有没收成的那一行有「重试」；himind 自己收的不摆「在 Chrome 中打开」，要去 Chrome 里存的照旧摆着（防：点了去 Chrome，这边又收一遍）" \
  "$I.rows().map((row) => [...row.querySelectorAll('.inbox-acts button')].map((one) => one.textContent.trim()).filter(Boolean).join()).join('|') \
  === '|||重试|在 Chrome 中打开'"
check "状态小点和那句话一条中线，没收成的是红点（防：点歪了、颜色一样分不出）" \
  "(() => { const [dot, word] = [...$I.row(3).querySelector('.inbox-fetch').children].map($S.box); \
  return Math.abs(dot.top + dot.bottom - word.top - word.bottom) <= 1 && $I.row(3).querySelector('.status-dot').dataset.state === 'failed'; })()"
ab eval "[...$I.row(3).querySelectorAll('.inbox-acts button')].find((one) => one.textContent === '重试').click()" >/dev/null
expect "点「重试」：又去收了，那一行写「正在收取」（防：点了没反应）" "$I.meta(3)[0] === '正在收取'"
ab eval "$I.row(3).querySelector('[aria-label=更多]').click()" >/dev/null
expect "「更多」里多一项在 Chrome 中打开" "!!$I.item('在 Chrome 中打开') && !!$I.item('拷贝链接') && !!$I.item('移出收件箱')"
ab eval "$I.item('在 Chrome 中打开').click()" >/dev/null
expect "交给外框开的是这个项目的主页" "$I.sent('chrome').at(-1)?.url === 'https://github.com/made-up-author/four'"
# 哔哩哔哩的也自己去收（哔哩哔哩这条线第 10 张）：再试也没用的（视频动态、转发、老专栏）没有「重试」，右边直接是「在 Chrome 中打开」
ab eval "$P.waiting = [['video/BV1Fake00009', '视频已不可访问', true], \
  ['opus/900000000000000004', '需在 Chrome 中打开后保存', false]].map(([path, why, can_retry]) => \
  ({ source: 'bili', url: 'https://www.bilibili.com/' + path, received_at: new Date().toISOString(), via: 'inbox', \
  fetch: { state: 'failed', why, can_retry } }))" >/dev/null
expect "哔哩哔哩：能再试的是「重试」，再试也没用的直接是「在 Chrome 中打开」（防：那一行一颗按钮都没有，不知道怎么办）" \
  "$I.rows().map((row, n) => [row.querySelector('.inbox-title').textContent, $I.meta(n)[0], \
  ...[...row.querySelectorAll('.inbox-acts button')].map((one) => one.textContent.trim()).filter(Boolean)].join('|')).join() \
  === '哔哩哔哩视频|视频已不可访问|重试,哔哩哔哩动态|需在 Chrome 中打开后保存|在 Chrome 中打开' || JSON.stringify($I.rows().map((row) => row.textContent))"
ab eval "$I.row(1).querySelector('[aria-label=更多]').click()" >/dev/null
expect "外面摆着的，「更多」里不再写一遍" "!!$I.item('拷贝链接') && !$I.item('在 Chrome 中打开')"
ab eval "$I.item('拷贝链接').click(); \
  [...$I.row(1).querySelectorAll('.inbox-acts button')].find((one) => one.textContent === '在 Chrome 中打开').click()" >/dev/null
expect "点了交给外框开的是这条动态" "$I.sent('chrome').at(-1)?.url === 'https://www.bilibili.com/opus/900000000000000004'"
# Instagram 的也自己去收（Instagram这条线第 08 张）：要登录的、配乐拿不到的请在 Chrome 里打开，没有「重试」
ab eval "$P.waiting = [['p/Dmadeup0001/', '已删除或需要登录，可在 Chrome 中打开后保存', false], \
  ['reel/Dmadeup0002/', '未能读取内容，可在 Chrome 中打开后保存', true]].map(([path, why, can_retry]) => \
  ({ source: 'ins', url: 'https://www.instagram.com/' + path, received_at: new Date().toISOString(), via: 'inbox', \
  fetch: { state: 'failed', why, can_retry } }))" >/dev/null
expect "Instagram：帖子和短视频分得出；要登录的右边直接是「在 Chrome 中打开」，能再试的是「重试」（防：写成别的平台的名字）" \
  "$I.rows().map((row, n) => [row.querySelector('.inbox-title').textContent, $I.meta(n)[0], \
  ...[...row.querySelectorAll('.inbox-acts button')].map((one) => one.textContent.trim()).filter(Boolean)].join('|')).join() \
  === 'Instagram 帖子|已删除或需要登录，可在 Chrome 中打开后保存|在 Chrome 中打开,Instagram 短视频|未能读取内容，可在 Chrome 中打开后保存|重试' \
  || JSON.stringify($I.rows().map((row) => row.textContent))"
ab eval "$P.waiting = [window.__ibGit('odd', { state: 'failed', why: '未能读取项目内容，可在 Chrome 中打开后保存', can_retry: true })]" >/dev/null
ab set viewport 720 520 >/dev/null
expect "窗口很窄：原因放不下就在末尾省略，不把「重试」顶出去（防：按钮出了这一栏）" \
  "(() => { const word = $I.row(0)?.querySelector('.inbox-fetch-text'), act = $I.row(0)?.querySelector('.inbox-acts'); \
  return $I.rows().length === 1 && word.scrollWidth > word.clientWidth && $S.box(word).right <= $S.box(act).left \
  && $S.box(act).right <= innerWidth; })()"
ab eval "$P.waiting = Array.from({ length: 120 }, (_, n) => $I.link('many' + n, n + 1, 'inbox'))" >/dev/null
expect "超过 99 条写 99+" "$I.badge()?.textContent === '99+'"
check "胶囊还在侧栏里面（防：数字长了伸到列表上）" "$S.box($I.badge()).right <= $S.box($S.\$('.sb')).right"
ab set viewport 720 520 >/dev/null
expect "窗口很窄：链接整段不写，不剩「mp…」几个字" "$I.linkDrop() >= $I.metaHeight() - 1 && $I.metaHeight() < 20"
ab set viewport 1440 900 >/dev/null
expect "拉宽了链接又写出来，和时间在一行" "Math.abs($I.linkDrop()) < 1"
ab eval "$P.waiting = []; $S.\$('.sb [data-source=x]').click()" >/dev/null
expect "点别的来源回到列表，数字没了" "$S.title() === '全部推文' && !$I.badge()"
