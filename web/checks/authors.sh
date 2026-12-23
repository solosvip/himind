# 网页检查：作者（browserCheck.sh 拼进来跑，接在 categories.sh 后面、用 browserCheck.sh 里的 open_shell 和 $S；第 1 段第 14 张工单）。
# 新原型的几条改写过来：作者目录排得齐（置顶按钮一条竖线、吸顶的筛选那一条是实心的纸、宽窗口左右对称、窄窗口让出字母条）、
# 作者按名字排（按完整拼音，阿白在阿北前面，Ada 在 Alex 前面）、作者页资料卡底线（和推文之间同一条通栏的细线）、
# 作者那一行（新原型查的是文章列表；X 的行：名字、@账号、时间一行，时间不被挤掉）。
# 还有：侧栏作者那一节（只列置顶的，最后一行「全部作者」；悬停换成图钉）、作者页（只列他的、按发布时间排、资料卡、
# 工具栏的头像和名字等资料卡滚上去才淡入、不写条数、跟着筛选的条数）、置顶和取消（侧栏、资料卡、目录三处）、打开主页、
# 从行上的头像和名字、详情里的名字、菜单的「打开作者页」点进去有「‹」、作者目录（筛选、排法、最常收藏、字母条跳、点进去再回来）、作者页的时间轴照发布时间数。
# 每个 ✓ 后面写着它防什么问题。
ab set viewport 1440 900 >/dev/null
authors_js=$(cat <<'JS'
window.__au = (() => {
  const S = window.__shell, F = () => window.__fakeShell, $ = S.$, $$ = S.$$;
  const rows = () => $$('.sb-author');
  const names = () => rows().map((r) => r.querySelector('.nav-row-label').textContent);
  const row = (name) => rows().find((r) => r.querySelector('.nav-row-label').textContent === name);
  const idOf = (name) => row(name)?.dataset.authorId;
  // 「全部作者」那一行；一共几位（全部收藏里数出来的）
  const every = () => S.scopeRow('作者');
  const total = () => new Set(F().items.filter((i) => i.source === 'x' && i.author_id && !i.trashed).map((i) => i.author_id)).size;
  const mine = (id) => F().items.filter((i) => i.source === 'x' && i.author_id === id && !i.trashed);
  // 他最近一次存是什么时候
  const last = (id) => mine(id).map((i) => i.saved_at).sort().at(-1) ?? '';
  const pinnedIn = (r) => r.querySelector('.sb-more').getAttribute('aria-pressed') === 'true';
  const ids = () => S.rows().map((r) => Number(r.dataset.itemId));
  const rowOf = (id) => $(`.item-row[data-item-id="${id}"]`);
  const profile = () => $('.profile');
  const bar = () => $('.list-pane .tb');
  const barName = () => $('.list-pane .tb-h .tb-h-name')?.textContent ?? '';
  const back = () => $$('.list-pane .tb .cap-button').find((b) => (b.getAttribute('aria-label') ?? '').startsWith('返回'));
  const stat = () => [...(profile()?.querySelectorAll('.profile-stats > span') ?? [])].map((s) => s.textContent);
  const menu = () => $$('.menu:not([data-leaving]) .menu-item .menu-name').map((one) => one.textContent);
  const pick = (name) => $$('.menu:not([data-leaving]) .menu-item').find((one) => one.querySelector('.menu-name')?.textContent === name)?.click();
  const opened = () => F().sent.filter((m) => m.type === 'open').at(-1)?.url ?? null;
  const pins = () => F().sent.filter((m) => m.type === 'request' && m.path === '/v1/authors/pin').map((m) => JSON.parse(m.body));
  const xy = (el) => { const r = el.getBoundingClientRect(); return `${Math.round(r.left + r.width / 2)} ${Math.round(r.top + r.height / 2)}`; };
  // 作者目录
  const dirNames = (sec = $('.dir-sec')) => [...(sec?.querySelectorAll('.dir-name') ?? [])].map((n) => n.textContent);
  const dirRows = () => $$('.dir-row');
  const dirIds = () => dirRows().map((r) => r.dataset.authorId);
  const collator = new Intl.Collator('zh-Hans-CN-u-co-pinyin', { sensitivity: 'base', numeric: true });
  const toasts = () => $$('.toast:not([data-leaving]) .toast-message').map((t) => t.textContent);
  // 工具栏右边那一组里写着这几个字的选项（全部、未读、星标；按名字、最近收藏、收藏最多）
  const option = (word) => $$('.list-pane .tb-right .segmented-option').find((b) => b.textContent === word);
  return { option, rows, names, row, idOf, every, total, mine, last, pinnedIn, ids, rowOf, profile, bar, barName, back, stat, menu, pick, opened,
  pins, xy, dirNames, dirRows, dirIds, collator, toasts };
})();
true
JS
)
A=window.__au

if section 1 作者不多; then
open_shell ""
ab eval "$authors_js" >/dev/null
# —— 侧栏作者那一节：只列置顶的，别的都在「全部作者」里（界面整理第 04 张）
expect "侧栏分类下面、废纸篓上面：先是置顶的作者，再一行「全部作者」" "$A.rows().length > 0 && $A.every()?.querySelector('.nav-row-label').textContent === '全部作者' \
  && [$S.\$('.sb-sec-cat'), $A.rows()[0], $A.every(), $S.scopeRow('废纸篓')].every((el, k, all) => k === 0 \
    || !!(all[k - 1].compareDocumentPosition(el) & Node.DOCUMENT_POSITION_FOLLOWING))"
check "只列置顶的，最近收藏的在上（防：上千个作者全堆在侧栏里）" "(() => { const r = $A.rows(), when = r.map((x) => $A.last(x.dataset.authorId)); \
  return r.every((x) => $A.pinnedIn(x)) && when.every((one, i) => i === 0 || when[i - 1] >= one) && r.length < $A.total(); })()"
check "每一行：小头像、名字、右边是他存了几条（按账号数，不按名字）；「全部作者」右边是一共几位" "$A.rows().every((r) => r.querySelector('.nav-row-lead .avatar[data-size=\"xs\"]') \
  && Number(r.querySelector('.nav-row-count')?.textContent) === $A.mine(r.dataset.authorId).length) \
  && $A.every().querySelector('.nav-row-count').textContent === String($A.total())"
ab eval "window.__free = $A.names()[0]; true" >/dev/null
at=$(ab eval "$A.xy($A.row(window.__free))"); ab mouse move ${=at//\"/} >/dev/null
expect "鼠标停在作者上：数字的位置换成图钉「取消置顶」" "(() => { const r = $A.row(window.__free), b = r.querySelector('.sb-more'); return getComputedStyle(b).opacity === '1' \
  && b.getAttribute('aria-label') === '取消置顶' && getComputedStyle(r.querySelector('.nav-row-count')).visibility === 'hidden'; })()"
ab eval "window.__freeId = $A.idOf(window.__free); $A.row(window.__free).querySelector('.sb-more').click()" >/dev/null
expect "点图钉：他从侧栏里走了，后台记下了" "!$A.row(window.__free) && $A.pins().at(-1)?.pinned === false && $A.pins().at(-1)?.id === window.__freeId"
ab eval "$A.every().click()" >/dev/null
expect "去「全部作者」：侧栏那一行选中" "$S.title() === '全部作者' && $A.every().hasAttribute('data-selected') && $A.dirRows().length > 0"
ab eval "$A.dirRows().find((r) => r.dataset.authorId === window.__freeId).querySelector('.dir-pin').click()" >/dev/null
expect "在目录里把他置顶：回到侧栏里" "!!$A.row(window.__free) && $A.pins().at(-1)?.pinned === true"
ab eval "$S.scopeRow('').click()" >/dev/null
expect "回到全部推文" "$S.title() === '全部推文'"
# 鼠标挪到详情那一栏上，免得正好停在列表的第一条上
ab mouse move 1200 880 >/dev/null

# —— 作者页
ab eval "window.__amu = $A.idOf('工具箱阿木'); $A.row('工具箱阿木').querySelector('.nav-row').click()" >/dev/null
expect "点侧栏的作者：到他的作者页，侧栏这一行选中；侧栏是最上一层，工具栏没有「‹」" "$A.row('工具箱阿木').querySelector('.nav-row').hasAttribute('data-selected') && !!$A.profile() && !$A.back()"
expect "作者页只列他的（防：列出全部推文）" "$S.rows().length === $A.mine(window.__amu).length && $A.ids().every((id) => $A.mine(window.__amu).some((i) => i.id === id))"
check "作者页按发布时间排，最近发的在上（防：按保存时间排，看不出他什么时候说的）" "JSON.stringify($A.ids()) === JSON.stringify($A.mine(window.__amu).sort((a, b) => b.published_at.localeCompare(a.published_at) || b.id - a.id).map((i) => i.id))"
check "资料卡：大头像、名字、@账号、简介，「打开主页」「取消置顶」（他是置顶的）" "(() => { const p = $A.profile(); return !!p.querySelector('.avatar[data-size=\"xl\"]') && p.querySelector('.profile-name').textContent === '工具箱阿木' && p.querySelector('.profile-handle').textContent === '@amu_tools' && p.querySelector('.profile-bio')?.textContent === '每天分享一个能直接用的免费工具' && p.querySelector('[data-act=\"pin\"]').textContent === '取消置顶' && p.querySelector('[data-act=\"home\"]').textContent === '打开主页'; })()"
check "资料卡上写着几条收藏、最近收藏于哪天；工具栏不写条数（条数属于作者，写在资料卡里）" "$A.stat()[0] === $A.mine(window.__amu).length + '收藏' && $A.stat()[1].startsWith('最近收藏于 ') && !$S.\$('.list-pane .tb-count')"
check "资料卡还在眼前：工具栏上先不写他的头像和名字（防：一上来写两遍）" "$A.bar().dataset.title === 'later' && $A.barName() === '工具箱阿木'"
check "横幅铺满这一栏、直角，贴着工具栏那条线（界面整理第 02 张，防：和下面通栏的推文两套边）；大头像压在横幅上" "(() => { const b = $S.box($S.\$('.profile-banner')), \
  sc = $S.box($S.\$('.list-pane .scroller')), av = $S.box($S.\$('.profile-avatar')); return b.height === $S.px('--banner-h') && av.top < b.bottom \
  && av.bottom > b.bottom && getComputedStyle($S.\$('.profile-banner')).borderRadius === '0px' && Math.abs(b.left - sc.left) < 0.6 \
  && Math.abs(b.right - sc.right) < 0.6 && Math.abs(b.top - $S.box($S.\$('.list-pane .edge')).bottom) < 0.6; })()"
# 资料卡和第一条之间：和推文之间同一条通栏的细线，选中哪条都在（界面整理第 02 张）
line_of() { print -r -- "(() => { const s = getComputedStyle($1, '::after'), r = $1.getBoundingClientRect(); \
  return [s.backgroundImage, s.height, r.left + parseFloat(s.left), r.right - parseFloat(s.right), s.bottom].join('|'); })()"; }
ab eval "$S.rows()[0].click()" >/dev/null
expect "第一条推文选中了" "$S.rows()[0].hasAttribute('data-selected')"
check "资料卡底下那条线和两条推文之间的是同一条：一样长、一样深，铺到这一栏两边（防：上面一条短线、下面一条长线）" "$(line_of "$A.profile()") === $(line_of "$S.rows()[0]") \
  && !$(line_of "$A.profile()").startsWith('none')"
check "第一条紧挨着这条线，灰底不隔一道白缝" "Math.abs($A.profile().getBoundingClientRect().bottom - $S.rows()[0].getBoundingClientRect().top) < 0.6"
ab eval "$S.rows()[1].click()" >/dev/null
expect "（换成第二条选中）" "$S.rows()[1].hasAttribute('data-selected')"
# 他只有两条，窗口矮一点才滚得到资料卡底下
ab set viewport 1440 560 >/dev/null
ab eval "$S.\$('.list-pane .scroller').scrollTop = $A.profile().offsetHeight + 40; true" >/dev/null
expect "资料卡滚上去以后：工具栏上淡入他的头像和名字" "$A.bar().dataset.title === 'on'"
ab eval "$S.\$('.list-pane .scroller').scrollTop = 0; true" >/dev/null
expect "滚回来：头像和名字又收起来" "$A.bar().dataset.title === 'later'"
ab set viewport 1440 900 >/dev/null
ab eval "$A.option('星标').click()" >/dev/null
expect "切到「星标」：资料卡上的条数跟着写星标几条，资料卡还在" "!!$A.profile() && $A.stat()[0] === $A.mine(window.__amu).filter((i) => i.starred).length + '星标'"
ab eval "$A.option('全部').click()" >/dev/null
expect "切回「全部」" "$A.stat()[0] === $A.mine(window.__amu).length + '收藏'"
ab eval "$A.profile().querySelector('[data-act=\"home\"]').click()" >/dev/null
expect "点「打开主页」：交给浏览器打开他在 X 上的主页" "$A.opened() === 'https://x.com/amu_tools'"
ab eval "$A.profile().querySelector('[data-act=\"pin\"]').click()" >/dev/null
expect "资料卡上点「取消置顶」：按钮变成「置顶」，侧栏里没有他那一行了，选中的换成「全部作者」" "$A.profile().querySelector('[data-act=\"pin\"]').textContent === '置顶' && !$A.row('工具箱阿木') \
  && $A.every().hasAttribute('data-selected')"
ab eval "$A.profile().querySelector('[data-act=\"pin\"]').click()" >/dev/null
expect "再点「置顶」：他回到侧栏里，还是选中的" "$A.profile().querySelector('[data-act=\"pin\"]').textContent === '取消置顶' \
  && !!$A.row('工具箱阿木')?.querySelector('.nav-row').hasAttribute('data-selected')"

# —— 从内容里点进作者页：有「‹」，⌘[ 回来还开着刚才那条
ab eval "$S.scopeRow('').click()" >/dev/null
expect "回到全部推文" "$S.title() === '全部推文' && $S.rows().length > 3"
# 作者那一行（新原型 作者那一行.js 改成 X 的行）
check "每条的名字、分类、时间都在一行里，时间完整、没被挤掉（名字太长从后面省略）" "$S.rows().every((r) => { const h = r.querySelector('.item-row-head'), \
  t = r.querySelector('.item-row-time'); return h.getBoundingClientRect().height <= parseFloat(getComputedStyle(h).lineHeight) + 8 \
  && t.scrollWidth <= t.clientWidth + 1 && t.getBoundingClientRect().right <= h.getBoundingClientRect().right + 1; })"
ab eval "window.__pick = $S.rows().find((r) => !r.querySelector('.item-row-name').textContent.includes('工具箱')); window.__pickId = Number(window.__pick.dataset.itemId); window.__who = window.__fakeShell.items.find((i) => i.id === window.__pickId); window.__pick.click()" >/dev/null
expect "先打开一条" "$S.detail() !== 'none' && $S.\$('.detail-pane .td-name')?.textContent.trim() === window.__who.author_name"
ab eval "$A.rowOf(window.__pickId).querySelector('.item-row-name').click()" >/dev/null
expect "点行上的名字：去他的作者页，工具栏左上有「‹」，悬停说明是「返回 全部推文」" "$A.profile()?.querySelector('.profile-name').textContent === window.__who.author_name && $A.back()?.getAttribute('aria-label') === '返回 全部推文'"
check "点名字不算点这一行：详情没换成别的" "$S.\$('.detail-pane .td-name')?.textContent.trim() === window.__who.author_name"
ab eval "$S.navKey('back')" >/dev/null
expect "⌘[ 回到全部推文，还开着刚才那条" "$S.title() === '全部推文' && $S.\$('.detail-pane .td-name')?.textContent.trim() === window.__who.author_name && $A.rowOf(window.__pickId)?.hasAttribute('data-selected')"
ab eval "$A.rowOf(window.__pickId).querySelector('.item-row-avatar').click()" >/dev/null
expect "点行上的头像：也去作者页" "$A.profile()?.querySelector('.profile-name').textContent === window.__who.author_name && !!$A.back()"
ab eval "$S.navKey('back')" >/dev/null
expect "再 ⌘[ 回来" "$S.title() === '全部推文'"
ab eval "$S.\$('.detail-pane .td-name').click()" >/dev/null
expect "点详情里的名字：去作者页" "$A.profile()?.querySelector('.profile-name').textContent === window.__who.author_name && !!$A.back()"
ab eval "$S.navKey('back')" >/dev/null
expect "⌘[ 回来" "$S.title() === '全部推文'"
ab eval "$A.rowOf(window.__pickId).querySelector('.item-row-menu').click()" >/dev/null
expect "「更多」菜单里有「打开作者页」，在原帖下面" "$A.menu().indexOf('打开作者页') === $A.menu().indexOf('在浏览器打开原帖') + 1"
ab eval "$A.pick('打开作者页')" >/dev/null
expect "点「打开作者页」：去作者页" "$A.profile()?.querySelector('.profile-name').textContent === window.__who.author_name && !!$A.back()"
no_page_errors "作者（作者不多）"
fi

if section 2 作者多; then
# —— 作者多（新原型编的一千多位）：侧栏只列置顶的几个，其余去作者目录
open_shell "?authors=many"
ab eval "$authors_js" >/dev/null
expect "作者多：侧栏照旧只列置顶的，「全部作者」右边写一共几位（防：一千多个作者全堆在侧栏里）" "$A.rows().length < 15 && $A.rows().every((r) => $A.pinnedIn(r)) \
  && $A.total() > 1000 && $A.every()?.querySelector('.nav-row-count').textContent === String($A.total())"
ab eval "$A.every().click()" >/dev/null
expect "点「全部作者」：到作者目录，标题「全部作者」，旁边写一共几位；右边是排法" "$S.title() === '全部作者' && $S.\$('.list-pane .tb-count')?.textContent === String($A.total()) \
  && !!$S.\$('.list-pane .tb-right .segmented') && $A.dirRows().length > 20"
check "作者目录不自动打开什么（不是推文列表）" "$S.detail() === 'none'"
check "最上面「最常收藏」12 张卡片，存得最多的在前" "(() => { const c = $S.\$\$('.dir-hero-card'), n = c.map((x) => parseInt(x.querySelector(':scope > span:last-child').textContent)); return c.length === 12 && n.every((v, i) => i === 0 || n[i - 1] >= v); })()"
# 作者目录排得齐（新原型 作者目录排得齐.js）
check "每行的「置顶」按钮在同一条竖线上（防：随日期长短左右跳）" "new Set($A.dirRows().slice(0, 40).map((r) => Math.round(r.querySelector('.dir-pin').getBoundingClientRect().left))).size === 1"
check "吸在顶上的筛选那一条是实心的纸，和字母标题一样（不漏出滚过去的半行）" "(() => { const f = getComputedStyle($S.\$('.dir-filter')), l = getComputedStyle($S.\$('.dir-letter')); return f.backgroundImage !== 'none' && f.backgroundImage === l.backgroundImage && f.backgroundColor === l.backgroundColor; })()"
check "宽窗口：目录左右空得一样多" "(() => { const sc = $S.box($S.\$('.list-pane .scroller')), d = $S.box($S.\$('.dir')); return Math.abs((d.left - sc.left) - (sc.right - d.right)) <= 1; })()"
# 作者按名字排（新原型 作者按名字排.js）
check "按名字排：按完整拼音，「阿白…」全排在「阿北…」前面" "(() => { const n = $A.dirNames(); const lastBai = n.map((x) => x.startsWith('阿白')).lastIndexOf(true), firstBei = n.findIndex((x) => x.startsWith('阿北')); return lastBai >= 0 && firstBei > lastBai; })()"
check "英文名按字母：Ada 排在 Alex 前面" "(() => { const n = $A.dirNames(); return n.indexOf('Ada') >= 0 && n.indexOf('Ada') < n.indexOf('Alex'); })()"
check "A 组里前后两个都是按拼音排好的" "$A.dirNames().every((x, i, n) => i === 0 || $A.collator.compare(n[i - 1], x) <= 0)"
check "右边字母条：A～Z 和 #，没有作者的字母是淡的" "$S.\$\$('.dir-idx').length === 27 && $S.\$\$('.dir-idx').every((x) => x.hasAttribute('data-off') === !$S.\$('[data-section=\"' + x.dataset.letter + '\"]'))"
at=$(ab eval "$A.xy($S.\$('.dir-idx[data-letter=\"M\"]'))"); ab mouse move ${=at//\"/} >/dev/null; ab mouse down >/dev/null
expect "在字母条上按住 M：跳到 M 那一组，字母标题停在筛选框下面，按着的字母放大" "Math.abs($S.\$('[data-section=\"M\"] .dir-letter').getBoundingClientRect().top - $S.\$('.dir-filter').getBoundingClientRect().bottom) <= 2 && $S.\$('.dir-idx[data-letter=\"M\"]').hasAttribute('data-hot')"
at=$(ab eval "$A.xy($S.\$('.dir-idx[data-letter=\"S\"]'))"); ab mouse move ${=at//\"/} >/dev/null
expect "按着往下拖到 S：跟着跳到 S" "Math.abs($S.\$('[data-section=\"S\"] .dir-letter').getBoundingClientRect().top - $S.\$('.dir-filter').getBoundingClientRect().bottom) <= 2"
ab mouse up >/dev/null
expect "松手：字母不再放大" "!$S.\$('.dir-idx[data-hot]')"
# 筛选
ab eval "$S.\$('.dir-filter input').focus(); true" >/dev/null
ab keyboard type "gjxam" >/dev/null
expect "筛选打拼音首字母 gjxam：找到「工具箱阿木」，最常收藏那一排收起" "JSON.stringify($S.\$\$('.dir-name').map((x) => x.textContent)) === JSON.stringify(['工具箱阿木']) && !$S.\$('.dir-hero')"
ab press Escape >/dev/null
ab keyboard type "阿木" >/dev/null
expect "打名字里的字也找得到，筛中的字划出来" "$S.\$\$('.dir-name').some((x) => x.textContent === '工具箱阿木' && x.querySelector('mark')?.textContent === '阿木')"
ab press Escape >/dev/null
ab keyboard type "zzzzzz" >/dev/null
expect "一个都没有：说「没有名为「zzzzzz」的作者」，教怎么找" "$S.\$('.list-pane .empty-state')?.textContent.includes('没有名为「zzzzzz」的作者') === true && $S.\$('.list-pane .empty-state').textContent.includes('尝试拼音首字母')"
ab press Escape >/dev/null
expect "按 Esc 清掉：最常收藏、全部作者都回来" "!!$S.\$('.dir-hero') && $A.dirRows().length > 20"
# 排法
ab eval "$A.option('最近收藏').click()" >/dev/null
expect "切到「最近收藏」：不分字母、最近收藏的在上，没有字母条" "!$S.\$('.dir-letter') && !$S.\$('.dir-index') && $A.dirIds().slice(0, 60).every((id, i, all) => i === 0 || $A.last(all[i - 1]) >= $A.last(id))"
ab eval "$A.option('收藏最多').click()" >/dev/null
expect "切到「收藏最多」：存得最多的在上" "(() => { const n = $A.dirRows().slice(0, 60).map((r) => parseInt(r.querySelector('.dir-meta b').textContent)); return !$S.\$('.dir-letter') && n.every((v, i) => i === 0 || n[i - 1] >= v); })()"
ab eval "$A.option('按名字').click()" >/dev/null
expect "切回「按名字」：字母条回来" "!!$S.\$('.dir-index') && !!$S.\$('.dir-letter')"
# 置顶、点进去
ab eval "window.__d = $A.dirRows().find((r) => r.querySelector('.dir-pin').getAttribute('aria-pressed') !== 'true'); window.__dId = window.__d.dataset.authorId; window.__d.querySelector('.dir-pin').click()" >/dev/null
expect "目录里点「置顶到侧栏」：按钮亮着，侧栏里有他" "window.__d.querySelector('.dir-pin').getAttribute('aria-pressed') === 'true' \
  && $A.rows().some((r) => r.dataset.authorId === window.__dId && $A.pinnedIn(r))"
ab eval "window.__d.querySelector('.dir-pin').click()" >/dev/null
expect "再点：取消置顶，侧栏里没了" "!$A.rows().some((r) => r.dataset.authorId === window.__dId)"
ab eval "window.__top = $S.\$('.dir-hero-card').dataset.authorId; $S.\$('.dir-hero-card').click()" >/dev/null
expect "点最常收藏的第一张：到他的作者页，「‹」写着「返回 全部作者」" "!!$A.profile() && $A.back()?.getAttribute('aria-label') === '返回 全部作者' && $S.rows().length > 0"
expect "作者页的时间轴只数他的、照发布时间数：问后台要条数时带着他的编号" "!!$S.\$('.list-pane .time-rail-bar') && window.__fakeShell.sent.some((m) => m.type === 'request' && m.path.startsWith('/v1/items/counts?') && m.path.includes('author=' + encodeURIComponent(window.__top)) && m.path.includes('edges='))"
check "他的推文按发布时间排" "(() => { const p = $S.rows().map((r) => window.__fakeShell.items.find((i) => i.id === Number(r.dataset.itemId)).published_at); return p.every((v, i) => i === 0 || p[i - 1] >= v); })()"
ab eval "$S.navKey('back')" >/dev/null
expect "⌘[ 回到作者目录" "$S.title() === '全部作者' && $A.dirRows().length > 20"
# 窄窗口：字母条不压在内容上
ab set viewport 1000 820 >/dev/null
expect "窄窗口：内容右边让出字母条的位置，不压在一起" "(() => { const ix = $S.\$('.dir-index').getBoundingClientRect().left, right = Math.max(...$S.\$\$('.dir-row .dir-meta, .dir-hero-row').map((e) => e.getBoundingClientRect().right)); return right <= ix - 6; })()"
ab set viewport 1440 900 >/dev/null
no_page_errors "作者（作者多）"
fi
