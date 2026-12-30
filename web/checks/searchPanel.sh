# 网页检查：关键词搜索（browserCheck.sh 拼进来跑，接在 imageViewer.sh 后面、用 browserCheck.sh 里的 open_shell 和 $S；第 1 段第 18 张工单）。
# 新原型 检查/搜索面板.js 改写过来，搜索只在底下的框里（助手第 04 张）：在哪里点放大镜就在哪里搜，条件是框里的胶囊；回车以后结果在列表里，
# 「‹」能一步步退回去。这一段只收 X：搜全部也是搜 X，不给「＋来源」。框本身（停在哪、列什么、拖走）在 askBar.sh。
# 还有：搜到的词标黄、行上看不到搜到的词时行下面露出搜到的那句、从搜索结果点开的详情里搜到的词标黄并滚到第一处（待定第 44 张）、搜到的和假外框里「原文包含这个词」一样、条数数好了才写、最上面对得上的作者、搜不到时说什么、
# 中文输入法选字的回车不算搜、光标在最前面按删除键去掉最后一个胶囊、点别处收起来字还在、废纸篓里 ⌘F 搜全部、搜索结果里未读也不打点
# （新原型 未读不打点.js 那一句）。每个 ✓ 后面写着它防什么问题。
ab set viewport 1440 900 >/dev/null
open_shell ""
ab eval "$(cat <<'JS'
window.__sp = (() => {
  const S = window.__shell, F = () => window.__fakeShell;
  // 开着的才算（收起来以后里面那几样还留着淡出去）
  const panel = () => S.$('.askbar[data-on]');
  const input = () => S.$('.askbar[data-on] input');
  const type = (text) => { const el = input(); Object.getOwnPropertyDescriptor(HTMLInputElement.prototype, 'value').set.call(el, text); el.dispatchEvent(new Event('input', { bubbles: true })); return true; };
  const key = (key, init = {}) => (input() ?? window).dispatchEvent(new KeyboardEvent('keydown', { key, code: init.code ?? '', bubbles: true, cancelable: true, ...init }));
  const find = (shift = false) => window.dispatchEvent(new KeyboardEvent('keydown', { code: 'KeyF', key: shift ? 'F' : 'f', metaKey: true, shiftKey: shift, bubbles: true, cancelable: true }));
  const chips = () => S.$$('.askbar[data-on] .askbar-chip .tag-label').map((one) => one.textContent);
  const adds = () => S.$$('.askbar[data-on] .askbar-adds > .tag').map((one) => one.textContent);
  // 能挑的条件：打着字时是上面那一排，挑某一种时是下面一行行的（搜到的内容、最末一行「向助手提问」不算）
  const PICKS = ['.askbar-hint', '.askbar-list:not([aria-label="搜索结果"], [aria-label="助手"]) .askbar-row'];
  const sugg = () => S.$$(PICKS.map((one) => '.askbar[data-on] ' + one).join()).map((one) => one.querySelector('.tag-label, b').textContent);
  const hi = () => S.$(PICKS.map((one) => '.askbar[data-on] ' + one + '[data-hi]').join())?.querySelector('.tag-label, b').textContent ?? null;
  const add = (name) => S.$$('.askbar[data-on] .askbar-adds > .tag').find((one) => one.textContent === name)?.click();
  const mag = () => S.$('.list-pane .tb-right [aria-label="在此页中搜索"], .list-pane .tb-right [aria-label="修改搜索条件"]');
  const back = () => S.$('.list-pane [aria-label^="返回 "]');
  const count = () => S.$('.list-pane .tb-count')?.textContent ?? null;
  const ids = () => S.rows().map((row) => Number(row.dataset.itemId));
  const opened = () => Number(S.selected()?.dataset.itemId ?? 0);
  // 标准答案：假外框里没扔掉的 X 收藏，正文、名字、@账号里有每个词（英文不分大小写），从新到旧
  const expected = (q, keep = () => true) => {
    const words = q.toLowerCase().split(/\s+/).filter(Boolean);
    return F().items.filter((one) => one.source === 'x' && !one.trashed && keep(one) && words.every((w) => (one.lead + '\n' + one.author_name + '\n@' + one.author_handle).toLowerCase().includes(w)))
      .sort((a, b) => b.saved_at.localeCompare(a.saved_at) || b.id - a.id).map((one) => one.id);
  };
  const marks = () => S.$$('.item-list mark').map((one) => one.textContent.toLowerCase());
  const asked = () => F().sent.filter((m) => m.type === 'request' && m.path.startsWith('/v1/items?')).map((m) => decodeURIComponent(m.path)).at(-1) ?? '';
  return { panel, input, type, key, find, chips, adds, sugg, hi, add, mag, back, count, ids, opened, expected, marks, asked };
})();
JS
)" >/dev/null
P=window.__sp
expect "外壳画出来了，自动打开了第一条" "$S.rows().length > 0 && !$S.animating()"

# —— X 列表上点放大镜：框里带着「X」，能加分类、作者、收藏时间
check "列表工具栏最右边有放大镜「在此页中搜索 ⌘F」（防：找不到搜索）" "$P.mag()?.dataset.tipKey === '⌘F' && $P.mag()?.getAttribute('aria-pressed') !== 'true'"
ab eval "$P.mag().click()" >/dev/null
expect "点放大镜打开底下的框，焦点在里面（防：打开了还得再点一下才能打字）" "!!$P.panel() && document.activeElement === $P.input() && !$S.animating()"
check "框里带着「X」胶囊、占位字是「在 X 中搜索」（中英文之间空一格）" "JSON.stringify($P.chips()) === '[\"X\"]' && $P.input().placeholder === '在 X 中搜索'"
check "能加的条件是分类、作者、收藏时间；只收了 X，不给来源（挑了等于没挑）" "JSON.stringify($P.adds()) === '[\"分类\",\"作者\",\"收藏时间\"]'"
check "框开着时 ↓ 不动列表（防：在框里按 ↓ 挑，背后的列表跟着换了一条）" "(() => { const was = $P.opened(); $S.hit('ArrowDown'); return $P.opened() === was; })()"
ab eval "$P.type('提示词')" >/dev/null
expect "打「提示词」：上面有名字对得上的分类「生图提示词」，列着的内容里那几个字标黄；没先挑着哪一个（回车是搜）" \
  "$P.sugg().includes('生图提示词') && $S.\$('.askbar-row mark')?.textContent === '提示词' && $P.hi() === null"
ab eval "$P.key('Enter', { isComposing: true })" >/dev/null
check "中文输入法选字时按的回车不算搜（防：打拼音选字一回车就搜出去了）" "!!$P.panel()"
ab eval "$P.key('Enter')" >/dev/null
expect "回车以后框收起来，结果在列表里：标题写着搜的是什么" "!$P.panel() && $S.title() === '搜索「提示词」'"
expect "搜到的和「正文、名字、@账号里有这个词」一样、从新到旧（防：漏了、多了、顺序乱了）" "JSON.stringify($P.ids()) === JSON.stringify($P.expected('提示词').slice(0, $P.ids().length)) && $P.ids().length > 0"
expect "数好了工具栏写一共几条，和答案一样多（防：写的是第一段装了几条）" "$P.count() === String($P.expected('提示词').length)"
check "问后台时带着 q=提示词（防：在网页里自己筛，几十万条时卡死）" "$P.asked().includes('q=提示词')"
check "搜到的词在每一行里标黄（防：一眼看不出为什么搜到这一条）" "$P.marks().length > 0 && $P.marks().every((m) => m === '提示词') && $S.rows().every((row) => row.querySelector('mark'))"
expect "搜索结果也打开第一条" "$P.opened() === $P.ids()[0] && !$S.animating()"
check "工具栏左边的「‹」写着「返回 全部推文」⌘[" "$P.back()?.getAttribute('aria-label') === '返回 全部推文' && $P.back()?.dataset.tipKey === '⌘['"
check "放大镜亮着，写着「修改搜索条件」（防：看不出现在是在搜索结果里）" "$P.mag()?.getAttribute('aria-label') === '修改搜索条件' && $P.mag()?.getAttribute('aria-pressed') === 'true'"
check "搜索结果里未读的条目也没有蓝点（新原型 未读不打点.js；未读只看侧栏数字和「未读」筛选）" "(() => { const probe = document.body.appendChild(document.createElement('i')); probe.style.background = 'var(--c-accent)'; const accent = getComputedStyle(probe).backgroundColor; probe.remove(); const unread = $P.ids().filter((id) => !window.__fakeShell.items.find((one) => one.id === id).read).length; const dots = $S.\$\$('.item-list *').filter((el) => { const r = el.getBoundingClientRect(); return r.width > 0 && r.width <= 12 && r.height <= 12 && getComputedStyle(el).backgroundColor === accent; }).length; return unread > 0 && dots === 0; })()"

# —— 在结果页上再点放大镜：接着改现在的条件；挑作者时打拼音首字母
ab eval "$P.mag().click()" >/dev/null
expect "结果页上点放大镜：框里还是「提示词」、全选着（打字就换掉），胶囊还是「X」" "!!$P.panel() && $P.input().value === '提示词' && $P.input().selectionStart === 0 && $P.input().selectionEnd === 3 && JSON.stringify($P.chips()) === '[\"X\"]'"
ab eval "$P.add('作者')" >/dev/null
expect "点「＋作者」：框空出来挑作者，占位字说怎么挑，「＋作者」垫灰" \
  "$P.input().value === '' && $P.input().placeholder === '选择作者，可输入文字筛选' && document.activeElement === $P.input()
    && $S.\$('.askbar-adds .tag[aria-pressed=\"true\"]')?.textContent === '作者' && $P.sugg().length > 0"
ab eval "$P.type('gj')" >/dev/null
expect "挑作者时打拼音首字母「gj」：「工具箱阿木」排第一、先挑着它" "$P.sugg()[0] === '工具箱阿木' && $P.hi() === '工具箱阿木'"
ab eval "$P.key('Escape')" >/dev/null
expect "挑的时候按 Esc：不挑了，框里放回原来打的「提示词」，框还开着（防：Esc 一下把框关了）" "!!$P.panel() && $P.input().value === '提示词' && !$S.\$('.askbar-adds .tag[aria-pressed=\"true\"]')"
ab eval "$P.add('作者')" >/dev/null
ab eval "$P.type('gj')" >/dev/null
expect "再挑一回作者，打「gj」" "$P.hi() === '工具箱阿木'"
ab eval "$P.key('Enter')" >/dev/null
expect "回车选中的作者变成框里的胶囊（带头像），框里放回「提示词」" "JSON.stringify($P.chips()) === '[\"X\",\"工具箱阿木\"]' && !!$S.\$('.askbar-chip .avatar') && $P.input().value === '提示词'"
ab eval "$P.key('Enter')" >/dev/null
expect "回车按「提示词 + 工具箱阿木」搜：标题两样都写着" "!$P.panel() && $S.title() === '搜索「提示词」 · 工具箱阿木'"
expect "两样都要有：他没有写过提示词的推文，列表空着、说没有包含「提示词」的（防：只按作者或只按词搜）" "$P.expected('提示词', (one) => one.author_name === '工具箱阿木').length === 0 && $S.rows().length === 0 && $S.\$('.list-pane .empty-state')?.textContent.startsWith('没有包含「提示词」的推文')"
ab eval "$P.back().click()" >/dev/null
expect "点「‹」退回只搜「提示词」" "$S.title() === '搜索「提示词」' && $P.back()?.getAttribute('aria-label') === '返回 全部推文'"
ab eval "$P.back().click()" >/dev/null
expect "再点「‹」退回全部推文，没有「‹」了" "$S.title() === '全部推文' && !$P.back()"

# —— ⇧⌘F 搜全部；@ 开头只给作者；Esc 关掉
ab eval "$P.find(true)" >/dev/null
expect "⇧⌘F 打开底下的框，搜全部：没有胶囊，占位字「搜索、提问，或者让它整理」" "!!$P.panel() && $P.chips().length === 0 && $P.input().placeholder === '搜索、提问，或者让它整理'"
ab eval "$P.type('@阿木')" >/dev/null
expect "@ 开头只给作者（防：一堆分类、时间混在里面）" \
  "$P.sugg().length > 0 && $P.sugg().every((s) => s.includes('阿木')) && $S.\$\$('.askbar[data-on] .askbar-where').every((one) => one.textContent === 'X')"
ab eval "$P.type('@没有这个人zz')" >/dev/null
expect "@ 后面没有对得上的：说「没有匹配的作者」，回车不搜（防：把「@没有这个人」当关键词搜出去）" "$S.\$('.askbar[data-on] .askbar-none')?.textContent === '没有匹配的作者'"
ab eval "$P.key('Enter')" >/dev/null
check "（回车以后框还开着）" "!!$P.panel() && $S.title() === '全部推文'"
ab eval "$P.key('Escape')" >/dev/null
expect "Esc 收起来，光标不留在框里（防：背后的列表、详情也跟着关了）" "!$P.panel() && !document.activeElement.closest('.askbar') && $S.detail() === 'split'"

# —— 直接点进框里；只按收藏时间搜；光标在最前面按删除键
check "收着时写着能做什么和 ⌘J" "$S.\$('.askbar input').placeholder === '搜索、提问，或者让它整理' && $S.\$('.askbar-line .keycap')?.textContent === '⌘J'"
ab eval "$S.\$('.askbar input').focus()" >/dev/null
expect "点进去：搜全部" "!!$P.panel() && $P.chips().length === 0 && document.activeElement === $P.input()"
ab eval "$P.type('sgy')" >/dev/null
expect "打「sgy」：上面有收藏时间「上个月」" "$P.sugg().includes('上个月')"
# 一个键一步（真的按键之间页面会先画好；一口气发两个，第二个看到的还是上一个画面）
ab eval "$P.key('ArrowDown')" >/dev/null
expect "↓ 挑中「上个月」" "$P.hi() === '上个月'"
ab eval "$P.key('Enter')" >/dev/null
expect "↓ 挑中、回车选：「上个月」变成框里的胶囊，框空出来" "JSON.stringify($P.chips()) === '[\"上个月\"]' && $P.input().value === '' && $P.input().placeholder === '在上个月收藏的内容中搜索'"
ab eval "$P.add('分类')" >/dev/null
ab eval "$P.type('生图')" >/dev/null
expect "再挑一个分类「生图提示词」" "$P.hi() === '生图提示词'"
ab eval "$P.key('Enter')" >/dev/null
expect "分类也变成胶囊：胶囊照来源、分类、作者、时间的顺序排" "JSON.stringify($P.chips()) === '[\"生图提示词\",\"上个月\"]'"
ab eval "$P.input().setSelectionRange(0, 0)" >/dev/null
ab eval "$P.key('Backspace')" >/dev/null
expect "光标在最前面按删除键：去掉最后一个胶囊「上个月」" "JSON.stringify($P.chips()) === '[\"生图提示词\"]' && $P.input().placeholder === '在「生图提示词」中搜索'"
ab eval "$S.\$('.askbar[data-on] .askbar-chip .tag-x').click()" >/dev/null
expect "点胶囊上的 ×：去掉分类，焦点还在框里" "$P.chips().length === 0 && document.activeElement === $P.input()"
ab eval "$P.key('Enter')" >/dev/null
check "没字也没有条件时回车不动（没什么可搜的）" "!!$P.panel() && $S.title() === '全部推文'"
ab eval "$P.add('收藏时间')" >/dev/null
ab eval "$P.type('sgy')" >/dev/null
expect "挑收藏时间时打「sgy」：先挑着「上个月」" "$P.hi() === '上个月'"
ab eval "$P.key('Enter')" >/dev/null
expect "（选上了）" "JSON.stringify($P.chips()) === '[\"上个月\"]'"
ab eval "$P.key('Enter')" >/dev/null
expect "只有时间也能搜：搜全部里上个月收藏的，标题写「上个月收藏的」" "!$P.panel() && $S.title() === '上个月收藏的'"
expect "只搜时间：列表是上个月收藏的（防：照发布时间算、或者把这个月的也算进来）" "(() => { const now = new Date(), from = new Date(now.getFullYear(), now.getMonth() - 1, 1), to = new Date(now.getFullYear(), now.getMonth(), 1); const want = $P.expected('', (one) => { const t = Date.parse(one.saved_at); return t >= from && t < to; }); return want.length === 0 ? $S.\$('.list-pane .empty-state')?.textContent.includes('没有符合条件的推文') : JSON.stringify($P.ids()) === JSON.stringify(want.slice(0, $P.ids().length)); })()"

# —— 行上看不到搜到的词：行下面露出搜到的那句，词标黄（待定第 44 张，2026-11-28 用户定）。假外框的 search_text 是行上看不到的字（长文正文、推文串……），
# 和后台一样算那句（fakeSnippet.ts，后台是 ItemSearch.snippet）。三条：词只在看不到的字里、词就在正文里、词在太长收起来的后半段
ab eval "window.__snip = { hidden: window.__fakeShell.add({ authorHandle: 'snippet_hidden', lead: '一篇长文的标题', wire: { author_name: '片段检查', search_text: '正文第一段没有那个词\n' + '甲'.repeat(40) + '这里提到 Okapi 的用法' + '乙'.repeat(200) } }), seen: window.__fakeShell.add({ authorHandle: 'snippet_seen', lead: '正文里就写着 Okapi', wire: { author_name: '片段看得见', search_text: '后面也有 Okapi' } }), folded: window.__fakeShell.add({ authorHandle: 'snippet_folded', lead: '字'.repeat(300) + ' Okapi 在后半段', wire: { author_name: '片段收起来' } }) }; true" >/dev/null
ab eval "$P.find(true)" >/dev/null
expect "（再打开框，搜全部）" "!!$P.panel() && !$S.animating()"
ab eval "$P.type('okapi')" >/dev/null
ab eval "$P.key('Enter')" >/dev/null
SN="(window.__snipRow = (id) => $S.rows().find((one) => Number(one.dataset.itemId) === id), window.__snipRow)"
expect "搜「okapi」：三条都搜到（只在正文里、收起来的后半段里的也算）" "$S.title() === '搜索「okapi」' && [window.__snip.hidden, window.__snip.seen, window.__snip.folded].every((id) => $P.ids().includes(id)) && !$S.animating()"
check "词只在行上看不到的字里：正文下面露出搜到的那句，词标黄，前后截掉的写「…」（防：搜出来的一条看不出为什么搜到）" "(() => { const one = $SN(window.__snip.hidden)?.querySelector('.item-row-snippet'); return !!one && one.textContent.startsWith('…' + '甲'.repeat(11) + '这里提到 Okapi') && one.textContent.endsWith('…') && one.querySelector('mark')?.textContent === 'Okapi'; })()"
check "那句是小字、灰色、最多两行（防：一大段正文把列表撑开）" "(() => { const one = $SN(window.__snip.hidden).querySelector('.item-row-snippet'), css = getComputedStyle(one), lead = getComputedStyle($SN(window.__snip.hidden).querySelector('.item-row-lead')); return parseFloat(css.fontSize) < parseFloat(lead.fontSize) && css.color !== lead.color && one.getBoundingClientRect().height <= 2 * parseFloat(css.lineHeight) + 1; })()"
check "词就在正文里的那条：不露（防：每一行下面多一句重复的）" "!!$SN(window.__snip.seen)?.querySelector('.item-row-lead mark') && !$SN(window.__snip.seen).querySelector('.item-row-snippet')"
check "词在两行放不下、看不到的后半句里：也露出那句（防：收着看不到，又没有那句）" "(() => { const one = $SN(window.__snip.folded), lead = one?.querySelector('.item-row-lead'); \
  return !!one?.querySelector('.item-row-snippet mark') && lead.scrollHeight > lead.clientHeight; })()"
check "露出那句的几行和下一行不叠（防：估的行高没算那句，压到下一条上）" "(() => { const rows = $S.rows(); return [window.__snip.hidden, window.__snip.folded].every((id) => { const i = rows.findIndex((one) => Number(one.dataset.itemId) === id); const next = rows[i + 1]; return !next || rows[i].getBoundingClientRect().bottom <= next.getBoundingClientRect().top + 1; }); })()"
# 收拾：三条从假外框里拿掉（像在别处删了），后面几段照原来的数据
ab eval "(() => { const ids = Object.values(window.__snip); window.__fakeShell.items = window.__fakeShell.items.filter((one) => !ids.includes(one.id)); window.__fakeShell.mark(ids, {}); return true; })()" >/dev/null

# —— 从搜索结果点开详情：详情里搜到的词全标黄、一打开滚到第一处（待定第 44 张第二块，用户 2026-11-28「所以，详情里也要标黄啊」）；
# 评论不搜，也不标；视频文字稿里有词的那张卡片自己展开。标黄用的是浏览器的自定义高亮（CSS.highlights 里叫 search-hit），不改详情里的字
ab eval "(() => { const f = window.__fakeShell, cover = 'data:image/svg+xml,' + encodeURIComponent('<svg xmlns=\"http://www.w3.org/2000/svg\" width=\"16\" height=\"9\"/>');
  const base = (id, root, thread, comments) => { const it = f.items.find((one) => one.id === id);
    const post = (n, text, media = []) => ({ id: String(100 + n), url: it.url, author_handle: it.author_handle, author_name: it.author_name, text, published_at: it.published_at, quote: [], media });
    f.setDetail(id, { id, source: 'x', url: it.url, saved_at: it.saved_at, file: '/Users/me/himind资料库/收藏/X/@' + it.author_handle + '/内容.md',
      root: post(0, root.text, root.media), thread: thread.map((text, n) => post(n + 1, text)), comments: comments.map((text, n) => ({ by_author: false, replies: [], post: { id: 'c' + n, url: 'https://x.com/someone/status/9' + n, author_handle: 'someone', author_name: '路人', text, media: [] } })) }); };
  const talk = f.add({ authorHandle: 'detail_talk', lead: '一段讲话的视频', wire: { author_name: '文字稿里有', search_text: '视频里说到 Okapi', media: [{ kind: 'video', width: 1280, height: 720, thumb: cover }] } });
  base(talk, { text: '一段讲话的视频', media: [{ kind: 'video', width: 1280, height: 720, src: cover, state: 'done', link: 'https://x.com/detail_talk/status/1/video/1',
    video: { file: '2.mp4', state: 'remote', lines: 720, qualities: [{ lines: 720, width: 1280, height: 720 }], number: null,
      transcript: { state: 'done', progress: 1, error: null, segments: [{ start: 0, end: 9, text: '开头一段' }, { start: 10, end: 19, text: '这里说到 Okapi 的事' }], tidied: null, tidying: null, models: null, translation: null } } }] }, [], []);
  const thread = f.add({ authorHandle: 'detail_hits', lead: '一串很长的推文', wire: { author_name: '详情标黄', search_text: '第 25 条写着 Okapi' } });
  base(thread, { text: '一串很长的推文' }, Array.from({ length: 30 }, (_, n) => (n === 24 ? '第 25 条写着 Okapi，后面还有 okapi' : '第 ' + (n + 1) + ' 条，' + '没有那个词的一段话。'.repeat(6))), ['评论里也写了 Okapi']);
  window.__dh = { talk, thread }; return true; })()" >/dev/null
ab eval "$P.find(true)" >/dev/null
expect "（再打开框，搜全部）" "!!$P.panel() && !$S.animating()"
ab eval "$P.type('okapi')" >/dev/null
ab eval "$P.key('Enter')" >/dev/null
DH="(window.__dhRanges = () => [...(CSS.highlights.get('search-hit') ?? [])], window.__dhRanges)()"
DS="document.querySelector('.detail-pane .detail-body:not(.detail-ghost) .scroller')"
expect "搜「okapi」：搜到这两条" "[window.__dh.thread, window.__dh.talk].every((id) => $P.ids().includes(id)) && !$S.animating()"
ab eval "$S.rows().find((one) => Number(one.dataset.itemId) === window.__dh.thread)?.dispatchEvent(new MouseEvent('click', { bubbles: true, cancelable: true }))" >/dev/null
expect "点开推文串那条，详情画好了" "$P.opened() === window.__dh.thread && !!$S.\$('.detail-pane .tweet-detail[data-phase=ready] .thread') && !$S.animating()"
expect "详情里推文串第 25 条的两处都标黄（大小写不同也标），评论里的不标（防：点开以后找不到词在哪；评论不搜却标了）" "(() => { const r = $DH; return r.length === 2 && r.every((one) => one.toString().toLowerCase() === 'okapi' && !one.startContainer.parentElement.closest('.replies')); })()"
expect "一打开就滚到第一处：在详情看得见的地方（防：标了黄还得自己往下翻三十条去找）" "(() => { const r = ${DH}[0]?.getBoundingClientRect(), v = $DS?.getBoundingClientRect(); return !!r && $DS.scrollTop > 0 && r.top >= v.top && r.bottom <= v.bottom; })()"
ab eval "$S.rows().find((one) => Number(one.dataset.itemId) === window.__dh.talk)?.dispatchEvent(new MouseEvent('click', { bubbles: true, cancelable: true }))" >/dev/null
expect "换到视频那条：词只在视频文字稿里，那张卡片自己展开，里面的词标黄（防：文字稿收着，标了也看不见）" "$P.opened() === window.__dh.talk && !!$S.\$('.detail-pane .vt[data-open]') && $DH.length === 1 && !!${DH}[0].startContainer.parentElement.closest('.vt')"
ab eval "$P.back()?.click()" >/dev/null
expect "点「‹」退出这次搜索：详情里不再标黄（防：搜完了黄底还留着）" "!$S.title().startsWith('搜索「okapi」') && $DH.length === 0"
# 收拾：两条从假外框里拿掉（像在别处删了）
ab eval "(() => { const ids = Object.values(window.__dh); window.__fakeShell.items = window.__fakeShell.items.filter((one) => !ids.includes(one.id)); window.__fakeShell.mark(ids, {}); return true; })()" >/dev/null

# —— 搜不到：说清楚；点别处收起来
# 没放条件时哪儿都没有的，回车是交给助手（askBar.sh 看着）：先回到全部推文，⌘F 放着「X」
ab eval "$S.\$('.sb-nav [data-source=x]').click()" >/dev/null
expect "（回到全部推文）" "$S.title() === '全部推文'"
ab eval "$P.find()" >/dev/null
expect "再打开框，在 X 里搜" "!!$P.panel() && $P.chips().length === 1"
ab eval "$P.type('没有这种字zqx')" >/dev/null
ab eval "$P.key('Enter')" >/dev/null
expect "搜不到：说「没有包含「…」的推文」，教一句怎么换着搜（防：一片空白，不知道是没搜到还是坏了）" "$S.title() === '搜索「没有这种字zqx」' && $S.rows().length === 0 && $S.\$('.list-pane .empty-state')?.textContent === '没有包含「没有这种字zqx」的推文请更换关键词，或搜索作者的拼音首字母。'"
ab eval "$P.find(true)" >/dev/null
expect "（再打开框）" "!!$P.panel() && !$S.animating()"
ab eval "$P.type('写了一半')" >/dev/null
ab eval "$P.input().blur()" >/dev/null
expect "点到别处：收起来，写了一半的字还在（防：回头还得重打）" "!$P.panel() && $S.\$('.askbar input').value === '写了一半'"
ab eval "$P.find(true)" >/dev/null
expect "（再叫开，按 Esc 清掉）" "$P.input()?.value === '写了一半'"
ab eval "$P.key('Escape')" >/dev/null
expect "Esc 是不要了：下回打开是空的" "!$P.panel() && $S.\$('.askbar input').value === ''"

# —— 搜作者名字：最上面列出对得上的作者，点了去作者页
ab eval "$P.find(true)" >/dev/null
expect "（再打开框）" "!!$P.panel()"
ab eval "$P.type('阿木')" >/dev/null
ab eval "$P.key('Enter')" >/dev/null
expect "搜「阿木」：最上面列出名字匹配的作者（防：找人还得去作者目录）" "$S.title() === '搜索「阿木」' && $S.\$\$('.search-authors .author-chip b').some((b) => b.textContent === '工具箱阿木') && $S.\$('.search-authors .author-chip mark')?.textContent === '阿木'"
ab eval "$S.\$\$('.search-authors .author-chip').find((b) => b.querySelector('b').textContent === '工具箱阿木').click()" >/dev/null
expect "点作者：去他的作者页，「‹」退回搜索结果" "$S.\$('.profile-name')?.textContent === '工具箱阿木' && $P.back()?.getAttribute('aria-label') === '返回 搜索「阿木」'"

# —— 废纸篓上没有放大镜，在那里 ⌘F 搜全部（作者目录也没有：小测试 conditions.test.ts 的 queryHere，工具栏那里放的是排法）
ab eval "$S.scopeRow('废纸篓').click()" >/dev/null
expect "到废纸篓" "!!$S.\$('.list-pane .trash-note')"
check "废纸篓上没有放大镜（防：在废纸篓里「搜这一页」搜的却是全部）" "!$P.mag()"
ab eval "$P.find()" >/dev/null
expect "废纸篓里按 ⌘F：打开底下的框，搜全部（没有胶囊）" "!!$P.panel() && $P.chips().length === 0"
ab eval "$P.key('Escape')" >/dev/null
expect "（关掉）" "!$P.panel()"
ab eval "$S.\$('[data-source=x]').click()" >/dev/null
expect "回到全部推文" "$S.title() === '全部推文'"
no_page_errors "搜索"
