# 网页检查：按意思搜（搜索第 05 张；browserCheck.sh 拼进来跑，接在 searchPanel.sh 后面，用它的 $P 和 browserCheck.sh 里的 $S）。
# 看：没打开语义搜索时搜到的那一页没有「文字 / 图片 / 视频 / 全部」（只有关键词搜索）；打开了（本地模型下好、开着）工具栏上多一颗，先选着「文字」，「含评论」默认不勾
# （图片、视频后面的数和灰着在 semanticMedia.sh）；
# 回车后第一次要加载模型，列表写「正在准备语义搜索」，好了换上后台排好的一串（照它的顺序，不按时间），没有时间轴；
# 勾上「含评论」问的时候带着、标题写着；最像的也说不准是不是，最上面说一声；一条都没有时说「没有和…意思相近的」、查过几条；关掉语义搜索又回到关键词搜索。假后台在 fakeSemantic.ts、fakeLocal.ts。每个 ✓ 后面写着它防什么问题。
L=window.__fakeShell.local
ab eval "$(cat <<'JS'
window.__ss = (() => {
  const S = window.__shell, F = () => window.__fakeShell;
  // 搜到的那一页工具栏上那一颗，和点开的菜单里能搜的几种
  const tool = () => S.$('.list-pane .search-what button');
  const items = () => S.$$('.menu:not([data-leaving]) .menu-item');
  // 每一格：字，选中的带 *，灰着的带 -
  const whats = () => items().filter((b) => b.getAttribute('role') === 'menuitemradio')
    .map((b) => [b.querySelector('.menu-name').textContent, b.querySelector('.menu-value')?.textContent].filter(Boolean).join(' ')
    + (b.getAttribute('aria-checked') === 'true' ? '*' : '') + (b.disabled ? '-' : ''));
  // 只看哪几种、选着哪个（图片、视频后面的数照收藏、后台数没数好会变）
  const kinds = () => whats().map((one) => one.replace(/[ *-].*$/, '') + (one.includes('*') ? '*' : ''));
  const comments = () => items().find((one) => one.textContent === '含评论');
  const asked = () => F().sent.filter((m) => m.type === 'request' && /^\/v1\/items(\/semantic)?\?/.test(m.path)).map((m) => decodeURIComponent(m.path));
  const semantic = () => asked().filter((one) => one.startsWith('/v1/items/semantic?'));
  const rail = () => !!S.$('.list-pane .time-rail');
  const empty = () => S.$('.list-pane .empty-state-title')?.textContent ?? null;
  // 列表最上面那一句
  const note = () => S.$('.list-pane .trash-note')?.textContent ?? null;
  const ids = () => S.rows().map((one) => Number(one.dataset.itemId));
  // 照假后台的排法：打的字里有几个字（英文按词）在正文或名字里，多的在前，一样多的新的在前
  const ranked = (q) => {
    const terms = [...new Set(q.toLowerCase().match(/[a-z0-9]+|[^\s\p{P}a-z0-9]/gu) ?? [])];
    return F().items.filter((one) => one.source === 'x' && !one.trashed)
      .map((one) => ({ one, score: terms.filter((t) => (one.lead + '\n' + (one.author_name ?? '')).toLowerCase().includes(t)).length }))
      .filter((x) => x.score > 0)
      .sort((a, b) => b.score - a.score || Date.parse(b.one.saved_at) - Date.parse(a.one.saved_at) || b.one.id - a.one.id)
      .slice(0, 200).map((x) => x.one.id);
  };
  const byTime = (list) => list.map((id) => F().items.find((one) => one.id === id)).sort((a, b) => b.saved_at.localeCompare(a.saved_at) || b.id - a.id).map((one) => one.id);
  const same = (a, b) => JSON.stringify(a) === JSON.stringify(b);
  const toasts = () => S.$$('.toast:not([data-leaving]) .toast-message').map((one) => one.textContent);
  // 能搜的几条（推文、不在废纸篓里），有字的几条
  const reach = () => F().items.filter((one) => one.source === 'x' && !one.trashed);
  const seen = () => reach().filter((one) => one.lead.trim() !== '').length;
  return { tool, items, whats, kinds, comments, asked, semantic, rail, empty, note, ids, ranked, byTime, same, toasts, reach, seen };
})();
JS
)" >/dev/null
Q=window.__ss
q='提示词 写作'

# —— 没打开语义搜索：和以前一样
ab eval "$P.mag().click()" >/dev/null
expect "（打开底下的框）" "!!$P.panel()"
ab eval "$P.type('提示词'); $P.key('Enter')" >/dev/null
expect "（到搜到的那一页）" "$S.title() === '搜索「提示词」' && $S.rows().length > 0"
check "没下模型、没开语义搜索：工具栏上没有「文字 / 图片 / 视频 / 全部」那一颗（防：点了按意思搜，后台只会关键词搜索，结果对不上）" "!$Q.tool()"
ab eval "$S.\$('[data-source=x]').click()" >/dev/null
expect "（回到全部推文）" "$S.title() === '全部推文'"

# —— 打开了（本地模型下好、开着，模型还没加载）：窗口回到前台时网页再问一回
# 假装内存不够：模型装进内存时后台在转的转文字停下让路（本地模型统一管理第 04 张）
ab eval "Object.assign($L.models.semantic, { state: 'ready', on: true, running: false, progress: 100 }); $L.holdPrepare = true; $L.searchPauses = '转写'; window.__fakeShell.setActive(true)" >/dev/null
ab eval "$P.mag().click()" >/dev/null
expect "（打开底下的框）" "!!$P.panel()"
ab eval "$P.type('$q')" >/dev/null
expect "开着语义搜索，框里不写「列出全部几条」（防：写的是按字搜到的条数，去了那一页按意思排，对不上）" "!/\\d/.test($S.\$('.askbar-does').textContent) || $S.\$('.askbar-does').textContent"
ab eval "window.__ssBefore = $Q.semantic().length; $P.key('Enter')" >/dev/null
expect "回车：问的是按意思搜（不是关键词那条路），标题写着搜的是什么" "!$P.panel() && $Q.semantic().length === window.__ssBefore + 2 && $S.title() === '搜索「$q」'"
check "第一次要加载模型：后台先说「正在准备」，网页马上带 wait 再问一回；不含评论" "(() => { const [first, again] = $Q.semantic().slice(-2); return !first.includes('wait=') && again.includes('wait=1') && !again.includes('comments=') && again.includes('q=$q'); })()"
expect "模型加载的这一会儿，列表写「正在准备语义搜索」（防：一片空白，以为什么都没搜到）" "$Q.empty() === '正在准备语义搜索' && $Q.ids().length === 0"
expect "内存不够、后台的转文字让了路：右下角提示条说转写先暂停、让搜索先用（防：视频转着转着停了，不知道为什么）" "$Q.toasts().includes('可用内存不足，转写已暂停，搜索完成后自动继续')"
ab eval "$L.searchPauses = null; $L.releasePrepare()" >/dev/null
expect "加载好了直接换上后台排好的一串（防：网页又按收藏时间重排，最像的那条沉到下面）" "$Q.ids().length > 0 && $Q.same($Q.ids(), $Q.ranked('$q').slice(0, $Q.ids().length))"
check "（这一串确实不是按时间排的，上面那条才查得出来）" "!$Q.same($Q.ids(), $Q.byTime($Q.ids()))"
check "按意思排好的没有时间轴（防：拖时间轴跳到某一天，跳到的和排好的顺序对不上）" "!$Q.rail()"

# —— 勾上「含评论」
check "工具栏上多一颗，写着现在搜的是「文字」" "$Q.tool()?.textContent === '文字'"
ab eval "$Q.tool().click()" >/dev/null
expect "点开：「文字 / 图片 / 视频 / 全部」，先选着「文字」（防：一打开就搜图片，搜文字的人搜不到）" "$Q.same($Q.kinds(), ['文字*', '图片', '视频', '全部'])"
check "「含评论」默认不勾（防：评论区里随口一句把正文挤下去）" "$Q.comments()?.getAttribute('aria-checked') === 'false'"
ab eval "window.__ssBefore = $Q.semantic().length; $Q.comments().click()" >/dev/null
expect "勾上：当场重排，问的时候带着含评论，标题写着「含评论」；模型已经在内存里，不再先说正在准备（防：每搜一回都等一次加载）；那一颗也写着" \
  "$Q.tool().textContent === '文字、评论' && $S.title() === '搜索「$q」 · 含评论' && $Q.semantic().length === window.__ssBefore + 1
    && $Q.semantic().at(-1).includes('comments=1') && !$Q.semantic().at(-1).includes('wait=')"
expect "结果照样排好；有像的，最上面不多说（防：回回都说「比较接近」，看多了没人信）" "$Q.ids().length > 0 && $Q.empty() === null && $Q.note() === null"
ab eval "$P.mag().click()" >/dev/null
expect "从结果页再打开框：字还在（含不含评论也照原来的）" "$P.input()?.value === '$q'"
ab eval "$P.type('的ㄅㄆㄇ'); $P.key('Enter')" >/dev/null
expect "最像的也说不准是不是：照列，最上面说一声（防：没收过的事也是一整页，以为库里有）" \
  "$S.title() === '搜索「的ㄅㄆㄇ」 · 含评论' && $Q.ids().length > 0 && $Q.note() === '没有完全符合的结果，以下内容比较接近'"
check "这一句在第一条上面，不压着它" "$S.\$('.list-pane .trash-note').getBoundingClientRect().bottom <= $S.rows()[0].getBoundingClientRect().top + 0.5"
ab eval "$P.mag().click()" >/dev/null
expect "（再打开框）" "!!$P.panel()"
ab eval "$P.type('ㄅㄆ'); $P.key('Enter')" >/dev/null
expect "一条意思相近的都没有：说「没有和「…」意思相近的推文」、劝换个说法（防：照关键词搜索说「没有包含」，像是没按意思搜）" "$Q.empty() === '没有与「ㄅㄆ」含义相近的推文' && $S.\$('.list-pane .empty-state-note')?.textContent.includes('更换说法')"
check "写着查过几条，另有几条没有字（防：只说没有，不知道是查遍了还是没查到那几条）；最上面那一句收走" \
  "(() => { const all = $Q.reach().length, seen = $Q.seen(), left = all - seen; return seen > 0 && $Q.note() === null
    && $S.\$('.list-pane .empty-state-note').textContent.startsWith('已搜索 ' + seen + ' 条内容' + (left ? '，另有 ' + left + ' 条没有文字或尚未处理' : '') + '。'); })()"

# —— 关掉语义搜索：又是关键词搜索
ab eval "$L.models.semantic.on = false; window.__fakeShell.setActive(true)" >/dev/null
ab eval "$P.mag().click()" >/dev/null
expect "（再打开框）" "!!$P.panel()"
# 换一个关键词搜得到的词（「提示词 写作」两个词都有的推文编的数据里没有）
ab eval "$P.type('提示词'); window.__ssBefore = $Q.semantic().length; $P.key('Enter')" >/dev/null
expect "回车是关键词搜索：问的是列表那条路，标题不写含评论，有时间轴（防：关掉了还去问按意思搜）" "$S.title() === '搜索「提示词」' && $Q.semantic().length === window.__ssBefore && $Q.asked().at(-1).startsWith('/v1/items?') && $Q.rail()"
check "工具栏上那一颗也没了" "!$Q.tool()"
expect "结果和关键词搜到的一样（从新到旧）" "$Q.same($Q.ids(), $P.expected('提示词').slice(0, $Q.ids().length)) && $Q.ids().length > 0"

# 打的是一句话（搜索第 10 张）：没开语义搜索也走排好先后的那条路，行下面露出对上的那句
ab eval "window.__ssLong = window.__fakeShell.add({ authorHandle: 'long_list', lead: '本周读到的十件事',
  wire: { author_name: '一句话检查', search_text: '第三件是阳台种薄荷\n第七件：旧雨伞换伞骨一共花了十二块' } }); true" >/dev/null
ab eval "$P.mag().click()" >/dev/null
expect "（再打开框）" "!!$P.panel()"
ab eval "$P.type('旧雨伞换伞骨要花多少钱'); window.__ssBefore = $Q.semantic().length; $P.key('Enter')" >/dev/null
expect "没开语义搜索，打一整句话也找得到：那条排在最前，行下面写着答案那句（防：长文里的细节一条都搜不到）" \
  "$Q.semantic().length === window.__ssBefore + 1 && $Q.ids()[0] === window.__ssLong
    && $S.\$('.item-row-snippet')?.textContent.includes('一共花了十二块')" \
  || "$Q.ids().slice(0, 3) + ' ' + $S.\$('.item-row-snippet')?.textContent"
# 短的、整条都看得见的：七十来个字，照字估会估成看不全，画出来以后量得准
ab eval "window.__ssShort = window.__fakeShell.add({ authorHandle: 'short_one',
  lead: '搪瓷杯磕掉了一块瓷，拿食品级的补瓷膏薄薄抹两层，晾够一天再用，补一只杯子花不了十块钱，比扔掉强得多，颜色也看不出来。', wire: { author_name: '短的一条' } }); true" >/dev/null
ab eval "$P.mag().click()" >/dev/null
expect "（再开一回框）" "!!$P.panel()"
ab eval "$P.type('搪瓷杯磕掉瓷怎么补花多少钱'); $P.key('Enter')" >/dev/null
expect "整条都看得见的短推文：下面不再写一遍一样的（防：每一行都重复一句）" \
  "$Q.ids()[0] === window.__ssShort && !$S.\$('.item-row-snippet')" \
  || "$Q.ids().slice(0, 3) + ' ' + $S.\$('.item-row-snippet')?.textContent"

ab eval "Object.assign($L.models.semantic, { state: 'none', on: false, running: false, progress: 0 }); $S.\$('[data-source=x]').click()" >/dev/null
expect "回到全部推文" "$S.title() === '全部推文'"
no_page_errors "按意思搜"
