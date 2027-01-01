# 网页检查：文章页（公众号、Reddit、网页，第 1 段第 31 张工单；browserCheck.sh 拼进来跑，用 browserCheck.sh 里的 open_shell 和 $S）。
# 公众号接上了（公众号这条线第 02 张）、Reddit 接上了（Reddit这条线第 02 张，点开是帖子的详情）；网页接上了（网页这条线第 02 张，点开是存下来的正文）。
# 假外框网址加 ?sources=all 才收着它们（新原型的编造数据），再加 ?live 照正式版的样子藏着没接的（docs/adr/0007）。
# 新原型的几条改写过来：侧栏与来源（文章这几个来源的那部分：顺序、标题、自动打开第一条、作者那一节写明是哪个来源的）、
# 只列收过的来源（⌘K 里搜不到藏着的来源）、铺满阅读（新原型是公众号那部分，公众号点开改成原版后拿 Reddit 帖子的详情看：铺满时按 J 往下翻，Esc 先退回分栏、列表滚到翻到的那一篇）。
# 还有：文章一行长什么样（和推文同一副骨架，界面整理第 05 张：名字和时间、标题、摘要，指到才出按钮；公众号的封面在 wechatLook.sh）、网页的详情（作者那一行、大标题、正文、没认出正文的说一句）、
# 网页放网站图标、没有的放来源的图标、Reddit 写着版块。
# 新原型的「文档标题和行内代码」是 MD 文件的（第 33 张）、「目录」是知识库条目的（第 34 张），跟着那两张改写。每个 ✓ 后面写着它防什么问题。
ab set viewport 1440 900 >/dev/null

# —— 接上的来源在正式版里都露出来
open_shell "?sources=all&live&photos=3"
expect "照正式版的样子（?live）：X 的列表照常" "$S.rows().length > 0"
sources_live='["x","reddit","ins","youtube","wechat","xhs","douyin","bili","video","image","web","file"]'
expect "后台收着公众号、Reddit、YouTube、网页、小红书、抖音、哔哩哔哩、Instagram、视频、图片、文件，侧栏照名单的顺序都列出来（Instagram 是 Instagram这条线第 05 张接上的）" \
  "JSON.stringify($S.sources()) === '$sources_live'"
ab eval "window.dispatchEvent(new KeyboardEvent('keydown', { code: 'KeyK', key: 'k', metaKey: true, bubbles: true, cancelable: true }))" >/dev/null
palette_type="(text) => { const el = document.querySelector('.command-input'); \
  Object.getOwnPropertyDescriptor(HTMLInputElement.prototype, 'value').set.call(el, text); el.dispatchEvent(new Event('input', { bubbles: true })); }"
palette_has="(name) => [...document.querySelectorAll('.command-palette .palette-t')].some((el) => el.textContent === name)"
ab eval "($palette_type)('gzh')" >/dev/null
expect "⌘K 里打 gzh：有「公众号」（防：接上了还当藏着的，⌘K 去不了）" "($palette_has)('公众号')"
ab eval "($palette_type)('rd')" >/dev/null
expect "⌘K 里打 rd：有「Reddit」（Reddit这条线第 02 张接上了；防：接上了还当藏着的，⌘K 去不了）" "($palette_has)('Reddit')"
ab eval "($palette_type)('wy')" >/dev/null
expect "⌘K 里打 wy：有「网页」（网页这条线第 02 张接上了；防：接上了还当藏着的，⌘K 去不了）" "($palette_has)('网页')"
ab eval "($palette_type)('ins')" >/dev/null
expect "⌘K 里打 ins：有「Instagram」（防：接上了还当藏着的，⌘K 去不了）" \
  "($palette_has)('Instagram')"
ab press Escape >/dev/null
ab open "http://127.0.0.1:$port/web/index.html?sources=all&live#" >/dev/null

# —— 检查里露出来（侧栏的来源和条数、作者那一节、网页的正文都等后台回话才齐：这里一律用 expect 等到成立再看，CI 慢时不先看到半截）
open_shell "?sources=all"
ab eval "$(cat <<'JS'
window.__ar = (() => {
  const S = window.__shell, F = () => window.__fakeShell, $ = S.$, $$ = S.$$;
  const rows = () => $$('[data-row=article]');
  const row = (id) => $(`[data-row=article][data-item-id="${id}"]`);
  const item = (id) => F().items.find((one) => one.id === Number(id));
  const opened = () => Number($('.reading')?.closest('.detail-body') && S.win().dataset.detail !== 'none'
  ? $('.list-pane [data-row=article][data-selected]')?.dataset.itemId : 0);
  const reading = () => $('.detail-pane .reading');
  const title = () => reading()?.querySelector('.rd-title')?.textContent ?? '';
  // 公众号点开是原版（公众号这条线第 03 张）：框的 title 是文章标题
  const page = () => $('.detail-pane .original-page');
  const byTitle = (t) => F().items.find((one) => one.article?.title === t);
  const goSource = (id) => { $(`.sb-nav [data-source="${id}"]`).click(); return true; };
  const authorSec = () => $('.sb-scope [data-scope="作者"] .nav-row-label')?.textContent ?? null;
  const oneLine = (el) => { const r = el.getBoundingClientRect(); return r.height <= parseFloat(getComputedStyle(el).lineHeight || '0') * 1.2 + 32; };
  const sent = (type) => F().sent.filter((m) => m.type === type).at(-1) ?? null;
  const shown = (el) => !!el && getComputedStyle(el).display !== 'none' && el.getBoundingClientRect().width > 0;
  const toast = () => $('.toast')?.textContent ?? '';
  return { rows, row, item, opened, reading, title, page, byTitle, goSource, authorSec, oneLine, sent, shown, toast };
})();
JS
)" >/dev/null
A=window.__ar
expect "带着别的来源打开" "$S.rows().length > 0"
expect "侧栏照来源名单的顺序列出收过的：X、Reddit、Instagram、YouTube、公众号、小红书、抖音、哔哩哔哩、视频、网页、文件（英文名的平台在上，中文名的在下，自己拖进来的视频、网页、文件在最后；小红书、Instagram 是第 32 张加的，视频、文件是第 33 张）" "JSON.stringify($S.sources()) === JSON.stringify(['x', 'reddit', 'ins', 'youtube', 'wechat', 'xhs', 'douyin', 'bili', 'video', 'web', 'file']) || JSON.stringify($S.sources())"
expect "X 的列表不受影响：还是那些推文（防别的来源的混进 X）" "$S.rows().length > 0 && !$A.rows().length && window.__fakeShell.items.filter((i) => i.source === 'x' && !i.trashed).length === Number($S.\$('.list-pane .tb-count')?.textContent ?? -1)"

for pair in "reddit:帖子:全部作者" "wechat:文章:全部公众号" "web:网页:全部网站"; do
  id=${pair%%:*}; rest=${pair#*:}; word=${rest%%:*}; sec=${rest#*:}
  ab eval "$A.goSource('$id')" >/dev/null
  expect "点侧栏的 $id：列表的标题叫「全部$word」，一行行是文章" "$S.title().startsWith('全部$word') && $A.rows().length > 0 && $S.rows().every((row) => row.dataset.row === 'article')"
  expect "进 $id 自动打开第一篇：右边是它的阅读页（公众号是原版，Reddit 是帖子的详情）" "$S.win().dataset.detail === 'split' \
&& ('$id' === 'wechat' ? $A.page()?.title : '$id' === 'reddit' ? $S.\$('.detail-pane .reddit-detail .rd-title')?.textContent : $A.title()) \
   === $A.item($A.rows()[0].dataset.itemId).article.title"
  expect "$id 侧栏里去作者目录的那一行照来源叫「$sec」" "$A.authorSec() === '$sec'"
done
ab eval "$S.slotKey(8)" >/dev/null
expect "⌘8：照侧栏从上到下切到第八个（头三个是知识库、提示词、助手，公众号是第五个来源；第四个是 YouTube）" "!!document.querySelector('.sb-nav [data-kb]') && $S.title().startsWith('全部文章')"

# —— 文章一行
expect "工具栏右边是「全部 / 未读 / 星标」，读屏念「筛选文章」" "$S.\$('.list-pane .segmented')?.getAttribute('aria-label') === '筛选文章'"
expect "一行和推文同一副骨架：头像在左，右边从上到下是名字和时间、标题、摘要，都从同一条线起（防：文章另画一套）" "(() => {
  const r = $A.rows()[0], body = r.querySelector('.item-row-body').getBoundingClientRect(), face = r.querySelector('.avatar').getBoundingClientRect();
  const parts = ['.item-row-head', '.item-row-lead', '.item-row-rest'].map((one) => r.querySelector(one).getBoundingClientRect());
  return face.width === 40 && Math.round(body.left - face.right) === 12
    && parts.every((one, n) => Math.abs(one.left - body.left) < 0.5 && (n === 0 || one.top >= parts[n - 1].bottom)); })()"
expect "标题最多两行；摘要有图两行、没图三行（防：长标题、长摘要把一行撑得老高）" "$A.rows().every((r) => {
  const over = (el, most) => !!el && el.getBoundingClientRect().height > most * parseFloat(getComputedStyle(el).lineHeight) + 1;
  return !over(r.querySelector('.item-row-lead'), 2) && !over(r.querySelector('.item-row-rest'), r.querySelector('.tw-media') ? 2 : 3); })"
expect "名字和时间那一行永远一行，不折行（防窄的时候折成两行）" "$A.rows().every((r) => r.querySelector('.item-row-head').getBoundingClientRect().height <= 24)"
check "工具栏下面一条细线收住，不淡出（和推文列表一样，防：换个来源工具栏变一种样子）" \
  "getComputedStyle($S.\$('.list-pane .edge')).maskImage === 'none' && getComputedStyle($S.\$('.list-pane .edge')).boxShadow !== 'none'"
expect "列表工具栏的标题和头像左边对齐（防：标题和下面的内容错开一截）" \
  "Math.abs($S.\$('.list-pane .tb-h').getBoundingClientRect().left - $A.rows()[1].querySelector('.avatar').getBoundingClientRect().left) <= 1"
expect "行上的按钮平时看不见，时间在最右边" "$A.rows().every((r) => getComputedStyle(r.querySelector('.item-row-acts')).opacity === '0' \
  && Math.abs(r.querySelector('.item-row-time').getBoundingClientRect().right - r.querySelector('.item-row-body').getBoundingClientRect().right) < 0.5)"
at=$(ab eval "(() => { const b = $A.rows()[1].getBoundingClientRect(); return Math.round(b.left + 100) + ' ' + Math.round(b.top + 60); })()")
ab mouse move ${=at//\"/} >/dev/null
expect "鼠标指到一行：右上角换成标星、放进分类、更多，分类和时间让开（和推文一样，另外三个在「更多」里）" "(() => {
  const r = $A.rows()[1], acts = r.querySelector('.item-row-acts');
  return getComputedStyle(acts).opacity === '1' && getComputedStyle(r.querySelector('.item-row-facts')).visibility === 'hidden'
    && [...acts.querySelectorAll('.row-button')].map((b) => b.getAttribute('aria-label')).join('|') === '标星|放进分类|更多'; })()"
ab mouse move 700 880 >/dev/null
w02=$(ab eval "$A.byTitle('用 AI 陪孩子写作业，这 3 种问法不会让孩子偷懒').id")
expect "在分类里的，时间前面写着「写作方法」" "$A.row($w02).querySelector('.item-row-cat')?.textContent === '写作方法'"
w03=$(ab eval "$A.byTitle('开源「小路标」提示语，解决 Agent 跑过头了的老毛病').id")
expect "阅读页还在生成的那篇：时间前面写「正在生成阅读页」，带一颗呼吸的点" "$A.row($w03).querySelector('.item-row-busy')?.textContent === '正在生成阅读页' \
  && $A.row($w03).querySelector('.item-row-busy .status-dot')?.dataset.state === 'running'"

# —— 网页的详情（网页这条线第 02 张）：存下来的正文，假外框照后台回的样子编（articles，都没存下原版）；公众号点开是原版（originalPage.sh）、Reddit 是帖子的详情（redditDetail.sh）
web_blog='从 0 搭一个个人知识库：我的三次失败'
web_tips='这个浏览器隐藏功能，90% 的人都不知道'
# 第一篇：网页写了作者、发布时间，网站有图标；第二篇：没认出正文的，网站没有图标
ab eval "(() => { const F = window.__fakeShell, blog = $A.byTitle('$web_blog'), tips = $A.byTitle('$web_tips');
  F.items = F.items.map((one) => (one.id === blog.id ? { ...one, avatar: F.picture(7, 64, 64) } : one));
  F.articles.set(blog.id, { original: false, text: '# $web_blog\n\n工具不是问题，坚持入库的成本才是。\n\n## 三次失败\n\n- 工具换了三回\n- 分类分得太细\n\n见[这一篇](https://example.com/more)。\n',
    page: { byline: '张三和一起写这篇的朋友们，署名长得要折行', published: '2026-09-02T12:00:00Z', recognized: true } });
  F.articles.set(tips.id, { original: false, text: '分屏\n\n标签分组\n', page: { recognized: false } });
  return true; })()" >/dev/null
ab eval "$A.goSource('web')" >/dev/null
expect "去网页" "$S.title().startsWith('全部网页') && $A.rows().length > 1"
expect "网页的列表：左边那一格和头像一样大、方一点，有图标的网站放它的图标、没有的放地球，后面的网站名对得齐；名字是网站名" "(() => {
  const row = (title) => $A.row($A.byTitle(title).id), icon = (title) => row(title)?.querySelector('.site-tile'), a = icon('$web_blog'), b = icon('$web_tips');
  const x = (title) => row(title).querySelector('.item-row-name').getBoundingClientRect().left, size = (el) => el?.getBoundingClientRect().width;
  return size(a?.querySelector('.picture')) === 20 && !!b?.querySelector('.icon') && size(a) === 40 && size(b) === 40
    && Math.abs(x('$web_blog') - x('$web_tips')) < 0.5 && row('$web_blog').querySelector('.item-row-name').textContent === '某产品博客'; })()"
w_blog=$(ab eval "$A.byTitle('$web_blog').id")
ab eval "$A.row($w_blog).click()" >/dev/null
expect "点一篇：右边是存下来的正文，大标题只出现一回（防：正文里的标题再排一遍）" "$A.title() === '$web_blog' && $A.reading().querySelectorAll('.md-body li').length === 2 \
&& !$A.reading().querySelector('.md-body').textContent.includes('$web_blog')"
expect "作者那一行：网站图标、网站名、写文章的人、发布于哪天、收藏于哪天、约几分钟读完" "(() => { const m = $A.reading().querySelector('.rd-meta'); \
return !!m.querySelector('.site-icon .picture') && /^某产品博客·张三和一起写这篇的朋友们，署名长得要折行·发布于 9月2日·收藏于 10月12日·约 1 分钟读完$/.test(m.textContent) || m.textContent; })()"
expect "那一行放不下折行时，行首、行尾都不挂「·」，每一行的左边和大标题对齐（防：上一行末尾多一个点）" "(() => { const m = $A.reading().querySelector('.rd-meta');
  const left = $A.reading().querySelector('.rd-title').getBoundingClientRect().left, seen = m.getBoundingClientRect().left + 12;
  const facts = [...m.querySelectorAll('.rd-fact')], tops = new Set(facts.map((f) => Math.round(f.getBoundingClientRect().top)));
  const starts = facts.filter((f, n) => n > 0 && f.getBoundingClientRect().top > facts[n - 1].getBoundingClientRect().top + 4);
  const dotEnd = (f) => { const r = document.createRange(); r.selectNodeContents(f.firstElementChild); return r.getBoundingClientRect().right; };
  const textStart = (f) => f.lastElementChild.getBoundingClientRect().left;
  const fine = tops.size === 2 && starts.length === 1 && starts.every((f) => dotEnd(f) <= seen && Math.abs(textStart(f) - left) < 0.5);
  return fine || JSON.stringify({ rows: tops.size, starts: starts.map(textStart), left, seen }); })()"
expect "标题是 20 半粗、系统字体，全应用的详情只这一种（防：又冒出一种大字、宋体）" "(() => { const s = getComputedStyle($A.reading().querySelector('.rd-title')); \
return s.fontSize === '20px' && s.fontWeight === '600' && !s.fontFamily.includes('ui-serif'); })()"
expect "没存下原版的只说这一句，旁边「打开原文」（存下原版的见 webOriginal.sh）" \
  "[...$A.reading().querySelectorAll('.web-note p')].map((p) => p.textContent).join() === '未保存原版打开原文'"
expect "详情工具栏：标题那里也是网站图标；「打开原帖」叫「在浏览器打开原文」" "!!$S.\$('.detail-pane .tb .tb-h .site-icon .picture') && !!$S.\$('.detail-pane .tb [aria-label=\"在浏览器打开原文\"]')"
ab eval "$S.\$('.detail-pane .tb [aria-label=\"在浏览器打开原文\"]').click()" >/dev/null
expect "点它：交给外框用浏览器打开这篇的网址" "$A.sent('open')?.url === $A.item($w_blog).url"
ab eval "$A.reading().querySelector('.md-body a').click()" >/dev/null
expect "点正文里的链接：也是外框用浏览器打开" "$A.sent('open')?.url === 'https://example.com/more'"
ab eval "$S.\$('.detail-pane .info-bar [data-act=\"copy\"]').click()" >/dev/null
expect "复制路径给 AI：剪贴板里是它的 内容.md，在 收藏/网页/某产品博客 下" \
  "($A.sent('copy')?.text ?? '').includes('/收藏/网页/某产品博客/') && $A.sent('copy').text.endsWith('/内容.md')"
w_tips=$(ab eval "$A.byTitle('$web_tips').id")
ab eval "$A.row($w_tips).click()" >/dev/null
expect "没认出正文的：上面写明当前是整页看得见的字；网页没写作者、时间的不写那两样（防：编一个出来）" "$A.title() === '$web_tips' \
&& $A.reading().querySelector('.web-note p:last-child')?.textContent === '未识别出正文，当前显示整页可见的文字' && !!$A.reading().querySelector('.rd-meta .site-icon .icon') \
&& !$A.reading().querySelector('.rd-meta').textContent.includes('发布于') && $A.reading().querySelector('.md-body').textContent.includes('标签分组')"
ab eval "$A.reading().querySelector('.rd-src').click()" >/dev/null
expect "点网站名：去这个网站的页（有「‹」回来）" "$S.title().includes('少数派') && !!$S.\$('.list-pane .tb [aria-label^=\"返回\"]')"
ab eval "$S.navKey('back')" >/dev/null
expect "⌘[ 回来" "$S.title().startsWith('全部网页')"

# —— Reddit 写着版块（帖子的详情开头和网页的一样，Reddit这条线第 02 张）
ab eval "$A.goSource('reddit')" >/dev/null
expect "Reddit：列表那一行、详情开头的作者那一行都写着在哪个版块（r/LocalLLaMA）" \
  "$A.rows().length > 0 && $A.rows()[0].querySelector('.item-row-head').textContent.includes('r/LocalLLaMA') \
&& $S.\$('.detail-pane .reddit-detail .rd-meta')?.textContent.includes('r/LocalLLaMA') === true"
no_page_errors "文章页"

# —— 铺满阅读（新原型 铺满阅读.js 公众号那部分，公众号点开改成原版后换成 Reddit 帖子的详情；编出来的 Reddit 帖子够多才翻得了 8 篇）
open_shell "?sources=all&authors=many"
expect "侧栏里 Reddit 那一行出来了（来源等计数回来才列全）" "!!document.querySelector('.sb-nav [data-source=\"reddit\"]')"
ab eval "$S.\$('.sb-nav [data-source=\"reddit\"]').click()" >/dev/null
expect "Reddit 的帖子够多" "document.querySelectorAll('[data-row=article]').length > 9 && document.querySelector('.win').dataset.detail === 'split'"
# 列表里从上到下的那几篇（铺满以后列表让开，先记下）
ab eval "window.__j = [...document.querySelectorAll('[data-row=article]')].map((r) => r.dataset.itemId)" >/dev/null
ab eval "$S.fullKey()" >/dev/null
expect "⇧⌘↩：铺满窗口阅读" "$S.win().dataset.detail === 'full' && !$S.animating()"
expect "铺满时正文那一栏每边多留一截（paper-pad），在详情里排成居中的一栏" "(() => { const col = $S.\$('.detail-pane .detail-col'), r = col.getBoundingClientRect(); return Math.abs(parseFloat(getComputedStyle(col).maxWidth) - ($S.px('--detail-read-w') + 2 * $S.px('--detail-gutter') + 2 * $S.px('--paper-pad'))) < 1 && (() => { const p = $S.\$('.detail-pane').getBoundingClientRect(); return Math.abs((r.left + r.right) / 2 - (p.left + p.right) / 2) < 2; })(); })()"
ab eval "$S.hits('KeyJ', 'j', 8, 250)" >/dev/null
expect "铺满时按 8 次 J：翻到第 9 篇" "(window.__shell.\$('.detail-pane .rd-title')?.textContent ?? '') === window.__fakeShell.items.find((i) => String(i.id) === window.__j[8]).article.title"
ab eval "$S.press('Escape')" >/dev/null
expect "Esc 先退回分栏，阅读页还开着这一篇" "$S.win().dataset.detail === 'split' && !$S.animating() && (window.__shell.\$('.detail-pane .rd-title')?.textContent ?? '') === window.__fakeShell.items.find((i) => String(i.id) === window.__j[8]).article.title"
expect "退出来以后，列表滚到翻到的那一篇（整篇看得见）" "(() => { const r = document.querySelector('[data-row=article][data-item-id=\"' + window.__j[8] + '\"]'); \
  if (!r) return false; const a = r.getBoundingClientRect(), b = $S.listScroller().getBoundingClientRect(); return a.top >= b.top - 1 \
  && a.bottom <= b.bottom + 1; })()"
ab eval "$S.press('Escape')" >/dev/null
expect "再按一次 Esc：阅读页关上" "$S.win().dataset.detail === 'none'"
no_page_errors "铺满阅读文章"

# —— 跨了年：去年的日期带着「2026年」，比平时宽一截；正在生成阅读页的那篇，时间往右凸出去 8 像素（2027-01-01）
open_shell "?sources=all&today=2027-01-03"
ab eval "$S.\$('.sb-nav [data-source=\"wechat\"]').click()" >/dev/null
expect "跨了年：去年的时间带着年份，照样在最右边，不凸出去；「正在生成阅读页」写得全（防：名字那边空着，字却挤到外面）" "(() => {
  const rows = [...document.querySelectorAll('.list-pane .item-row')], right = (r, one) => r.querySelector(one).getBoundingClientRect().right;
  const busy = rows.map((r) => r.querySelector('.item-row-busy > span:last-child')).find(Boolean);
  const out = rows.filter((r) => Math.abs(right(r, '.item-row-time') - right(r, '.item-row-body')) >= 0.5).map((r) => r.textContent.slice(0, 40));
  const dated = rows.some((r) => r.querySelector('.item-row-time').textContent.startsWith('2026年'));
  return rows.length > 2 && dated && !out.length && !!busy && busy.scrollWidth <= busy.clientWidth
    || JSON.stringify([rows.length, dated, out, busy?.scrollWidth, busy?.clientWidth]); })()"
no_page_errors "跨了年的公众号列表"
