# 网页检查：全部来源一起搜（搜索第 08 张；browserCheck.sh 拼进来跑，接在 semanticSearch.sh 后面，用 browserCheck.sh 里的 open_shell 和 $S）。
# 假外框网址加 ?sources=all 时收着几种来源（新原型的编造数据，docs/adr/0007）。看：框里没有来源胶囊时回车是全部来源一起搜，
# 标题写「全部来源」、侧栏哪个来源都不亮、问后台不带来源；结果都是同一副骨架（推文照推文那一行，别的照文章那一行），名字后面写着是哪个来源，
# 几种来源混在一起整齐；点开去这一条自己来源的详情；分类点了去它自己那个来源的分类；挑了一个来源再搜，照那个来源自己的列表；
# 「＋作者」、结果最上面那排作者是各来源的；⌘K 搜内容照全部来源、打开去它自己的来源；打开了语义搜索时按意思搜也是几个来源一起。
# 等后台回话才画出来的一律用 expect。每个 ✓ 后面写着它防什么问题。
ab set viewport 1440 900 >/dev/null
open_shell "?sources=all"
ab eval "$(cat <<'JS'
window.__sa = (() => {
  const S = window.__shell, F = () => window.__fakeShell;
  const panel = () => S.$('.search-panel');
  const input = () => S.$('.search-panel .search-input');
  const type = (text) => { const el = input(); Object.getOwnPropertyDescriptor(HTMLInputElement.prototype, 'value').set.call(el, text); el.dispatchEvent(new Event('input', { bubbles: true })); return true; };
  const key = (name) => (input() ?? window).dispatchEvent(new KeyboardEvent('keydown', { key: name, bubbles: true, cancelable: true }));
  const find = () => window.dispatchEvent(new KeyboardEvent('keydown', { code: 'KeyF', key: 'f', metaKey: true, bubbles: true, cancelable: true }));
  const chips = () => S.$$('.search-panel .search-chip .tag-label').map((one) => one.textContent);
  const add = (name) => S.$$('.search-panel .search-adds .tag').find((one) => one.textContent.includes(name))?.click();
  const choose = (name) => S.$$('.search-panel .palette-row').find((one) => one.querySelector('.palette-t')?.textContent === name)?.click();
  const rows = () => S.$$('.list-pane .item-row');
  const item = (row) => F().items.find((one) => String(one.id) === row.dataset.itemId);
  const ids = () => rows().map((row) => Number(row.dataset.itemId));
  const sourceOf = (row) => item(row)?.source;
  const asked = () => F().sent.filter((m) => m.type === 'request' && m.path.startsWith('/v1/items?')).map((m) => m.path).at(-1) ?? '';
  // 标准答案：假外框里没扔掉的、各来源的收藏，正文、名字、@账号里有这个词，从新到旧（和假后台的关键词搜索一样）；
  // 同一刻存的谁先谁后不比（真后台编号大的在前，假外框几个来源拼起来时照拼的顺序）
  const expected = (q) => F().items.filter((one) => !one.trashed && (one.lead + '\n' + (one.author_name ?? '') + '\n@' + one.author_handle).toLowerCase().includes(q.toLowerCase()))
    .sort((a, b) => b.saved_at.localeCompare(a.saved_at) || b.id - a.id).map((one) => one.id);
  // 挑一个词：最新的 4 条里就有三种以上来源、推文带图不带图的都有（一屏只画得下几条，排在后面的没画出来；编造数据换了也照样挑得到）
  const pick = () => {
    const of = (id) => F().items.find((one) => one.id === id), withPicture = (one) => (one.media ?? []).some((m) => m.thumb && !m.gone);
    return [...new Set(F().items.flatMap((one) => [...one.lead]))].filter((c) => /[\u4e00-\u9fff]/.test(c)).find((word) => {
      const top = expected(word).slice(0, 4).map(of), tweets = top.filter((one) => one.source === 'x');
      return new Set(top.map((one) => one.source)).size >= 3 && tweets.some(withPicture) && !tweets.every(withPicture);
    }) ?? null;
  };
  const at = (id) => F().items.find((one) => one.id === id)?.saved_at;
  const pictured = (row) => (item(row)?.media ?? []).some((m) => m.thumb && !m.gone);
  const open = (want) => { const row = rows().find((one) => want(sourceOf(one))); row?.dispatchEvent(new MouseEvent('click', { bubbles: true, cancelable: true })); return row ? Number(row.dataset.itemId) : null; };
  const lit = () => S.$$('.sb-nav [data-source][aria-current]').map((one) => one.dataset.source);
  return { panel, type, key, find, chips, add, choose, rows, item, ids, sourceOf, asked, expected, at, pick, pictured, open, lit, word: null };
})();
true
JS
)" >/dev/null
A=window.__sa
expect "收着几种来源（检查自己的准备）" "$S.\$\$('.sb-nav [data-source]').length >= 3"
ab eval "$A.word = $A.pick(); true" >/dev/null
check "挑到一个三种以上来源都搜得到的词（检查自己的准备）" "!!$A.word"

# —— 框里没有来源胶囊：全部来源一起搜
ab eval "$S.\$('.sb-search .search-entry').click()" >/dev/null
expect "点侧栏「搜索全部内容」：面板打开，框里没有来源胶囊" "!!$A.panel() && $A.chips().length === 0"
ab eval "$A.type($A.word); $A.key('Enter'); true" >/dev/null
expect "回车：标题写「搜索「…」 · 全部来源」，侧栏哪个来源都不亮（防：看着像只搜了 X）" "$S.title() === '搜索「' + $A.word + '」 · 全部来源' && $A.lit().length === 0"
ab wait 600 >/dev/null
check "详情开着时搜：第一处标黄的词本来就在眼前，详情不滚（防：搜索那一下详情排版乱的一瞬间量了位置，滚到推文串最后，待定第 44 张）" "(() => { const sc = document.querySelector('.detail-pane .detail-body:not(.detail-ghost) .scroller'), first = [...(CSS.highlights.get('search-hit') ?? [])].find((r) => r.getBoundingClientRect().height > 0); if (!sc || !first) return false; const b = first.getBoundingClientRect(), v = sc.getBoundingClientRect(); return sc.scrollTop === 0 && b.top >= v.top && b.bottom <= v.bottom; })()"
check "问后台的列表不带来源（防：只搜了一个来源）" "$A.asked().startsWith('/v1/items?') && !$A.asked().includes('source=')"
expect "结果和关键词搜到的一样、从新到旧，几种来源混在一起（防：漏了别的来源、顺序乱了）" "(() => {
  const ids = $A.ids(), exp = $A.expected($A.word), from = $A.rows().map($A.sourceOf);
  const same = JSON.stringify(ids.map($A.at)) === JSON.stringify(exp.slice(0, ids.length).map($A.at));
  return ids.length > 0 && ids.every((id) => exp.includes(id)) && same && new Set(from).size >= 3 || JSON.stringify([ids.length, exp.length, from]); })()"
check "几个来源混在一起，都是同一副骨架：左边头像那一格一样大，名字后面写着是哪个来源，对得上（防：推文、文章各画各的，参差不齐）" "(() => {
  const names = { x: 'X', reddit: 'Reddit', ins: 'Instagram', youtube: 'YouTube', wechat: '公众号', xhs: '小红书',
    douyin: '抖音', bili: '哔哩哔哩', video: '视频', web: '网页', file: '文件' };
  return $A.rows().every((row) => row.querySelector('.item-row-after')?.textContent === names[$A.sourceOf(row)]
    && row.firstElementChild.getBoundingClientRect().width === 40); })()"
check "推文那几行：有图的图在字下面，没图不放，两种都有（防：没图的也空着一块，有图的不放）" "(() => {
  const tweets = $A.rows().filter((row) => $A.sourceOf(row) === 'x'), wall = (row) => !!row.querySelector('.tw-media-cell');
  return tweets.some(wall) && tweets.some((row) => !wall(row)) && tweets.every((row) => wall(row) === $A.pictured(row)); })()"
check "几行的边对齐：字从同一条线起、时间的右边对齐（防：几种来源混在一起左右参差）" "(() => {
  const at = (one, side) => new Set($A.rows().map((row) => Math.round(row.querySelector(one).getBoundingClientRect()[side])));
  return at('.item-row-lead', 'left').size === 1 && at('.item-row-time', 'right').size === 1; })()"
check "最要紧的那句最多两行（防：一条长推文占满半屏）" "$A.rows().every((row) => { const t = row.querySelector('.item-row-lead');
  return t.getBoundingClientRect().height <= 2 * parseFloat(getComputedStyle(t).lineHeight) + 1; })"
check "没有时间轴（几种来源混在一起，不照一个来源数）" "!$S.\$('.list-pane .time-rail')"

# —— 点开去这一条自己来源的详情
ab eval "$A.open((source) => source === 'x'); true" >/dev/null
expect "点一条推文：详情是推文的样子（防：通用列表点开都当文章，推文的图、评论没了）" "!!$S.\$('.detail-pane .tweet-detail')"
# 别的来源：看得见的几行里第一条不是推文的，详情照它那个来源的样子（网页是阅读页、公众号是原版、Reddit 是帖子的详情、图文是图上字下、视频和文件各是各的）
ab eval "window.__saOther = $A.sourceOf($A.rows().find((row) => $A.sourceOf(row) !== 'x')); $A.open((source) => source === window.__saOther); true" >/dev/null
expect "点一条别的来源的：详情照它那个来源的样子，不是推文的（防：通用列表点开都当推文）" "(() => { \
const want = { reddit: '.reddit-detail', wechat: '.original-page', web: '.reading', xhs: '.note-detail', ins: '.note-detail', \
youtube: '.video-detail', douyin: '.video-detail', bili: '.video-detail', video: '.video-detail', file: '.file-detail' }[window.__saOther]; \
return !!want && !!$S.\$('.detail-pane ' + want) && !$S.\$('.detail-pane .tweet-detail'); })()"
check "详情开着，列表还是全部来源的（防：点开一条就换到它那个来源的列表）" "$S.title().endsWith(' · 全部来源')"
# 公众号那几条在搜出来的列表靠下、还没画出来：一屏一屏往下滚，滚到了再点
ab eval "(async () => { const sc = $S.\$('.list-pane .scroller'); const has = () => $A.rows().some((row) => $A.sourceOf(row) === 'wechat'); \
for (let y = 0; !has() && y <= sc.scrollHeight; y += sc.clientHeight / 2) { sc.scrollTop = y; await new Promise((r) => setTimeout(r, 100)); } \
$A.open((source) => source === 'wechat'); })(); true" >/dev/null
expect "全部来源里点开公众号：详情是原版，列表照常 list-split-w 宽（防：上下换一条，换到公众号分界就跳）" \
  "!!$S.\$('.detail-pane .original-page') && Math.round($S.\$('.list-pane').getBoundingClientRect().width) === $S.px('--list-split-w')"

# —— 名字点了去这一条自己那个来源的作者页
ab eval "window.__saNamed = $A.rows().find((row) => $A.sourceOf(row) !== 'x' && row.querySelector('.item-row-name[data-author-link]')); \
window.__saFrom = window.__saNamed && $A.sourceOf(window.__saNamed); window.__saName = window.__saNamed?.querySelector('.item-row-name').textContent; \
window.__saNamed?.querySelector('.item-row-name').click(); true" >/dev/null
expect "点一行上的名字：去这一条自己那个来源的作者页，侧栏那个来源亮着（防：去了 X 的作者页，一条都没有）" \
  "!!window.__saFrom && $S.title().includes(window.__saName) && JSON.stringify($A.lit()) === JSON.stringify([window.__saFrom])"
ab eval "window.dispatchEvent(new KeyboardEvent('keydown', { code: 'BracketLeft', key: '[', metaKey: true, bubbles: true, cancelable: true }))" >/dev/null
expect "⌘[ 退回全部来源的结果" "$S.title() === '搜索「' + $A.word + '」 · 全部来源'"

# —— 从结果页再搜、挑一个来源
ab eval "$A.find()" >/dev/null
expect "⌘F：框里还是那个词，没有来源胶囊（防：胶囊上写「全部来源」，像是有个叫这个的来源）" "!!$A.panel() && $A.chips().length === 0 && document.querySelector('.search-panel .search-input').value === $A.word"
ab eval "$A.add('来源')" >/dev/null
expect "「＋来源」列出能挑的来源" "document.querySelectorAll('.search-panel .palette-row').length >= 3"
ab eval "$A.choose('X')" >/dev/null
expect "挑了 X：框里一个 X 胶囊" "JSON.stringify($A.chips()) === JSON.stringify(['X'])"
ab eval "$A.key('Enter')" >/dev/null
expect "回车：去 X 自己的结果页——推文的样子，侧栏 X 亮着，标题不写全部来源（防：挑了来源还是通用列表）" "$S.title() === '搜索「' + $A.word + '」' && $S.rows().length > 0 \
  && !$S.\$('.list-pane .item-row-after') && JSON.stringify($A.lit()) === JSON.stringify(['x'])"
check "问后台时带着 X" "$A.asked().includes('source=x')"

# —— 全部来源时的作者：搜索面板的「＋作者」、结果最上面那排，都列各来源的；挑了谁照他那个来源
names='{ x: "X", reddit: "Reddit", ins: "Instagram", youtube: "YouTube", wechat: "公众号", xhs: "小红书", douyin: "抖音", bili: "哔哩哔哩", video: "视频", web: "网页", file: "文件" }'
ab eval "$S.\$('.sb-search .search-entry').click()" >/dev/null
expect "（从侧栏打开搜索面板）" "!!$A.panel() && $A.chips().length === 0"
ab eval "$A.type($A.word); $A.key('Enter'); true" >/dev/null
expect "（回到全部来源的结果）" "$S.title() === '搜索「' + $A.word + '」 · 全部来源'"
ab eval "$A.find()" >/dev/null
expect "（⌘F：没有来源胶囊）" "!!$A.panel() && $A.chips().length === 0"
ab eval "$A.add('作者')" >/dev/null
expect "「＋作者」列出几个来源的作者（防：全部来源时一个作者都没有，或者只有 X 的）" "new Set(document.querySelectorAll('.search-panel .palette-row .palette-sub').length ? [...document.querySelectorAll('.search-panel .palette-row .palette-sub')].map((one) => one.textContent) : []).size >= 2"
ab eval "(() => { const row = [...document.querySelectorAll('.search-panel .palette-row')].find((one) => one.querySelector('.palette-sub')?.textContent !== '作者 · X'); const names = $names; window.__saWho = { name: row.querySelector('.palette-t').textContent, source: Object.keys(names).find((id) => row.querySelector('.palette-sub').textContent === '作者 · ' + names[id]) }; row.click(); })()" >/dev/null
expect "挑了一个别的来源的作者：胶囊是他那个来源和他（防：挑了作者还是全部来源，作者对不上来源）" "!!window.__saWho?.source && $A.chips().includes(window.__saWho.name) && $A.chips().includes(${names}[window.__saWho.source])"
ab eval "$A.key('Escape')" >/dev/null
expect "（Esc 关掉）" "!$A.panel()"
ab eval "$S.\$('.sb-search .search-entry').click()" >/dev/null
expect "（从侧栏打开搜索面板）" "!!$A.panel() && $A.chips().length === 0"
ab eval "$A.type(window.__saWho.name); $A.key('Enter'); true" >/dev/null
expect "全部来源搜他的名字：结果最上面那排列着他（防：全部来源时那排作者一直不出）" "$S.title() === '搜索「' + window.__saWho.name + '」 · 全部来源' && $S.\$\$('.search-authors .author-chip b').some((b) => b.textContent === window.__saWho.name)"
ab eval "$S.\$\$('.search-authors .author-chip').find((b) => b.querySelector('b').textContent === window.__saWho.name).click()" >/dev/null
expect "点他：去他那个来源的作者页，侧栏那个来源亮着（防：去了「全部来源」下面一个打不开的作者页）" "$S.\$('.profile-name')?.textContent === window.__saWho.name && JSON.stringify($A.lit()) === JSON.stringify([window.__saWho.source])"

# —— 在全部来源的结果页按 ⌘K：搜内容照全部来源，打开一条去它自己的来源，「在全部内容中搜索」还是全部来源
ab eval "$S.\$('.sb-search .search-entry').click()" >/dev/null
expect "（从侧栏打开搜索面板）" "!!$A.panel() && $A.chips().length === 0"
ab eval "$A.type($A.word); $A.key('Enter'); true" >/dev/null
expect "（回到全部来源的结果）" "$S.title() === '搜索「' + $A.word + '」 · 全部来源'"
ab eval "window.dispatchEvent(new KeyboardEvent('keydown', { code: 'KeyK', key: 'k', metaKey: true, bubbles: true, cancelable: true }))" >/dev/null
expect "（⌘K 打开）" "!!document.querySelector('.command-palette .command-input')"
# 打一条别的来源的收藏开头那几个字（最新的、不在废纸篓的；编造数据换了也照样挑得到）
ab eval "(() => { const one = window.__fakeShell.items.filter((o) => o.source !== 'x' && !o.trashed && o.lead.trim().length >= 6).sort((a, b) => b.saved_at.localeCompare(a.saved_at))[0]; window.__saFound = one.source; const el = document.querySelector('.command-palette .command-input'); Object.getOwnPropertyDescriptor(HTMLInputElement.prototype, 'value').set.call(el, one.lead.trim().slice(0, 6)); el.dispatchEvent(new Event('input', { bubbles: true })); })()" >/dev/null
expect "⌘K 搜到的内容里有别的来源的，问后台不带来源（防：在全部来源的结果页按 ⌘K 只搜 X）" "[...document.querySelectorAll('.command-palette .palette-row .palette-note')].some((one) => one.textContent.startsWith(${names}[window.__saFound] + ' · ')) && !window.__fakeShell.sent.filter((m) => m.type === 'request' && m.path.startsWith('/v1/items?') && m.path.includes('limit=')).at(-1).path.includes('source=')"
ab eval "[...document.querySelectorAll('.command-palette .palette-row')].find((one) => one.querySelector('.palette-note')?.textContent.startsWith(${names}[window.__saFound] + ' · ')).click()" >/dev/null
expect "点一条别的来源的：去它自己那个来源，侧栏那个来源亮着（防：到 X 里去找，找不到）" "!!window.__saFound && JSON.stringify($A.lit()) === JSON.stringify([window.__saFound]) && !document.querySelector('.command-palette')"
ab eval "window.dispatchEvent(new KeyboardEvent('keydown', { code: 'BracketLeft', key: '[', metaKey: true, bubbles: true, cancelable: true }))" >/dev/null
expect "（⌘[ 退回全部来源的结果）" "$S.title() === '搜索「' + $A.word + '」 · 全部来源'"
ab eval "window.dispatchEvent(new KeyboardEvent('keydown', { code: 'KeyK', key: 'k', metaKey: true, bubbles: true, cancelable: true })); setTimeout(() => { const el = document.querySelector('.command-palette .command-input'); Object.getOwnPropertyDescriptor(HTMLInputElement.prototype, 'value').set.call(el, '写作'); el.dispatchEvent(new Event('input', { bubbles: true })); }, 50); true" >/dev/null
expect "（⌘K 里打「写作」）" "[...document.querySelectorAll('.command-palette .palette-row .palette-t')].some((one) => one.textContent === '在全部内容中搜索「写作」')"
ab eval "[...document.querySelectorAll('.command-palette .palette-row')].find((one) => one.querySelector('.palette-t').textContent === '在全部内容中搜索「写作」').click()" >/dev/null
expect "「在全部内容中搜索」：还是全部来源（防：在全部来源的结果页里搜，悄悄缩成只搜 X）" "$S.title() === '搜索「写作」 · 全部来源' && $A.lit().length === 0"

# —— 一起搜的一行上看不到搜到的词：摘要下面露出搜到的那句（待定第 44 张；推文那一行的在 searchPanel.sh）。假外框的 search_text 是行上看不到的字
ab eval "window.__saSnip = window.__fakeShell.add({ authorHandle: 'snippet_mixed', lead: '一条推文串的第一条', wire: { author_name: '通用列表片段', search_text: '推文串后面那条写着 Okapi 的事' } }); true" >/dev/null
ab eval "$S.\$('.sb-search .search-entry').click()" >/dev/null
expect "（再开搜全部的面板）" "!!$A.panel() && $A.chips().length === 0"
ab eval "$A.type('okapi'); $A.key('Enter'); true" >/dev/null
expect "全部来源里搜「okapi」：搜到那一条，通用列表那一行的摘要下面露出搜到的那句、词标黄（防：几个来源一起搜时看不出为什么搜到）" \
  "(() => { const row = $A.rows().find((one) => Number(one.dataset.itemId) === window.__saSnip); \
  const one = row?.querySelector('.item-row-body > .item-row-snippet'); return $S.title() === '搜索「okapi」 · 全部来源' \
  && one?.textContent === '推文串后面那条写着 Okapi 的事' && one.querySelector('mark')?.textContent === 'Okapi' && !row.querySelector('.item-row-lead mark'); })()"
# 收拾：那一条从假外框里拿掉（像在别处删了）
ab eval "(() => { window.__fakeShell.items = window.__fakeShell.items.filter((one) => one.id !== window.__saSnip); window.__fakeShell.mark([window.__saSnip], {}); return true; })()" >/dev/null

# —— 打开了语义搜索：按意思搜也是几个来源一起、用通用列表
ab eval "Object.assign(window.__fakeShell.local.models.semantic, { state: 'ready', on: true, running: true, progress: 100 }); window.__fakeShell.setActive(true)" >/dev/null
ab eval "$S.\$('.sb-search .search-entry').click()" >/dev/null
expect "（打开了语义搜索：面板多一排「文字 / 图片 / 视频 / 全部」）" "!!document.querySelector('.search-panel .search-meaning')"
ab eval "$A.type($A.word); $A.key('Enter'); true" >/dev/null
expect "按意思搜：问的是按意思搜、不带来源，几个来源混在一起、名字后面写着是哪个（防：按意思搜在全部来源时只搜 X，或者看不出是哪个来源）" \
  "(() => { const last = window.__fakeShell.sent.filter((m) => m.type === 'request' && m.path.startsWith('/v1/items/semantic?')).at(-1)?.path ?? ''; \
  return !!last && !last.includes('source=') && $A.rows().length > 0 && $A.rows().every((one) => !!one.querySelector('.item-row-after')) \
  && new Set($A.rows().map($A.sourceOf)).size >= 2 && $S.title().endsWith(' · 全部来源'); })()"
ab eval "Object.assign(window.__fakeShell.local.models.semantic, { on: false }); window.__fakeShell.setActive(true)" >/dev/null
no_page_errors "全部来源一起搜"
