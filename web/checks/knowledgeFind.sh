# 网页检查：在知识库里找（browserCheck.sh 拼进来跑，自己开页）。开页带 ?sources=all，几个来源的收藏都有。
# 底下那个框、找到的那一页、⌘K 里的「主题」「条目」。编的数据怎么对上在 fakeFind.ts，页面地址带 ?kbfind= 换几种情形。
# 图顺手存一份（HIMIND_KN_SHOTS 指到哪就存哪）。每个 ✓ 后面写着它防什么问题。
# 切成几段分给几台机器同时跑，一段别超过二十秒；再加检查放进短的那几段。
shots=${HIMIND_KN_SHOTS:-$HIMIND_WEB_SHOTS}
mkdir -p $shots

# 打开知识库，停在整棵树上；$1 是页面地址里多带的参数
open_tree() {
  open_shell "?sources=all${1:-}"
  ab wait --fn "!!document.querySelector('.sb-nav [data-kb]')" >/dev/null 2>&1 || true
  ab eval "$S.\$('.sb-nav [data-kb]').click()" >/dev/null
  ab wait --fn "document.querySelectorAll('.kt-trunk').length > 0" >/dev/null 2>&1 || true
}
# 按 ⌘F 打开底下的框（知识库里哪一页都只在知识库里找），打 $1、按回车；框里原来有字的整个换掉
ask() {
  ab eval "$S.ask()" >/dev/null
  ab wait --fn "document.activeElement === document.querySelector('.askbar[data-on] input')" >/dev/null 2>&1 || true
  ab keyboard type "$1" >/dev/null
  ab press Enter >/dev/null
}
back="$S.navKey('back')"
box="document.querySelector('.askbar[data-on] input')"
# 找到的那一页：几个主题名、几行能点的、顶上那句「正在…」、线长完了没有
groups="[...document.querySelectorAll('.kb-fd-name')].map((el) => el.textContent)"
rows="[...document.querySelectorAll('.kb-fd-side [data-row]')]"
note="document.querySelector('.kb-fd-note')?.textContent"
played="!document.querySelector('.kb-fd [data-playing]')"
# 停着的那一行是谁
stopped="document.activeElement?.dataset.row"
# 要过几回「找」：地址里带着什么
finds="window.__fakeShell.sent.filter((m) => m.type === 'request' && m.path.startsWith('/v1/knowledge/find')).map((m) => decodeURIComponent(m.path))"
# 线那张画布上，这一块里有没有墨
ink="((r) => { const c = document.querySelector('.kb-fd-threads'), b = c.getBoundingClientRect(), k = c.width / b.width;
  const px = (v) => Math.round(v * k), [w, h] = [Math.max(1, px(r.right - r.left)), Math.max(1, px(r.bottom - r.top))];
  return c.getContext('2d').getImageData(px(r.left - b.left), px(r.top - b.top), w, h).data.some((v, i) => i % 4 === 3 && v > 0); })"
around="((x, y, r) => ({ left: x - r, right: x + r, top: y - r, bottom: y + r }))"
# 树上写出来的字：两两压着的、伸到树那一块外面的
written="[...document.querySelectorAll('.kb-fd-tree :is(.kt-name, .kt-trunk, .kt-date)')].filter((el) => el.textContent)
  .map((el) => [el.textContent, el.getBoundingClientRect()])"
crowded="(() => { const all = $written; return all.flatMap(([a, p], i) => all.slice(i + 1)
  .filter(([, q]) => Math.min(p.right, q.right) - Math.max(p.left, q.left) > 1 && Math.min(p.bottom, q.bottom) - Math.max(p.top, q.top) > 1)
  .map(([b]) => a + '×' + b)); })()"
# 有线从上面压过去的名字
crossed="(() => { const ink = $ink; return [...document.querySelectorAll('.kb-fd-tree :is(.kt-name, .kt-trunk)')]
  .filter((el) => el.textContent && ink(el.getBoundingClientRect())).map((el) => el.textContent); })()"
outside="(() => { const f = document.querySelector('.kb-fd-tree').getBoundingClientRect(); return $written.filter(([, b]) =>
  b.left < f.left - 1 || b.right > f.right + 1 || b.top < f.top - 1 || b.bottom > f.bottom + 1).map(([a]) => a); })()"

if section 1 从哪一页找都到同一页; then
ab set viewport 1440 900 >/dev/null
open_tree
ask 手冲发酸
expect "知识树：打字、回车，到找到的那一页，工具栏写着找的是哪一句（防：按了回车没反应）" "$S.title() === '搜索「手冲发酸」' && ${groups}[0] === '手冲发酸怎么调'"
ab eval "$S.ask()" >/dev/null
expect "再按 ⌘F：框里是刚搜的字、全选着，放着「知识库」（防：想改两个字得整句重打）" \
  "document.activeElement === $box && $box?.value === '手冲发酸' && $box.selectionEnd === 4 && document.querySelector('.askbar-chip')?.textContent === '知识库'"
ab press Escape >/dev/null
expect "（收起来，还在这一页）" "!$box && $S.title() === '搜索「手冲发酸」'"
ab eval "$back" >/dev/null
expect "⌘[ 退回整棵树（防：找了一回就退不出去）" "$S.title().startsWith('知识树') && document.querySelectorAll('.kt-trunk').length > 0"
for way in "waiting 待归类" "recent 最近更新" "d0000000003 写作方法"; do
  ab eval "document.querySelector('[data-kb-row=${way% *}]').click()" >/dev/null
  expect "（到${way#* }）" "$S.title().startsWith('${way#* }')"
  ask 豆子
  expect "${way#* }：从这里找，到的是同一页" "$S.title() === '搜索「豆子」' && ${groups}[0] === '豆子放多久还能喝'"
  ab eval "$back" >/dev/null
  expect "${way#* }：⌘[ 退回原处（防：一律退到知识树）" "$S.title().startsWith('${way#* }')"
done
ab eval "document.querySelector('[data-kb-row=tree]').click()" >/dev/null
ab wait --fn "document.querySelectorAll('.kt-trunk').length > 0" >/dev/null 2>&1 || true
ab eval "[...document.querySelectorAll('.kt-trunk')].find((el) => el.textContent === '咖啡').click()" >/dev/null
expect "（走进一根主干）" "document.querySelectorAll('.kt-limb .kt-row').length > 3 && !document.querySelector('.kb-walk')"
ask 豆子
expect "分支页：从这里找的是整个知识库，不只这一支（防：以为只找这一支）" "$S.title() === '搜索「豆子」' && $groups.includes('豆子放多久还能喝')"
ab eval "$back" >/dev/null
expect "（退回那根主干）" "$S.title().startsWith('知识树咖啡') && document.querySelectorAll('.kt-limb .kt-row').length > 3"
ab eval "document.querySelector('.kt-limb .kt-row:not([data-soft]):not(.kt-more)').click()" >/dev/null
expect "（点进一个主题）" "!!document.querySelector('.tp-art h1') && !document.querySelector('.kb-walk')"
ab eval "$S.ask()" >/dev/null
expect "（主题页上按 ⌘F）" "!!$box && document.activeElement === $box"
ab keyboard type "豆子" >/dev/null
ab eval "document.querySelector('.askbar-go').click()" >/dev/null
expect "主题页：点圆按钮和按回车一样，也到同一页（防：按钮只是个摆设）" "$S.title() === '搜索「豆子」' && ${groups}[0] === '豆子放多久还能喝'"
ab eval "document.querySelector('.kb-fd-entry').click()" >/dev/null
expect "（点进一个条目）" "!!document.querySelector('.kb-en h1') && !document.querySelector('.kb-walk')"
ask 水温
expect "条目页：也到同一页" "$S.title() === '搜索「水温」' && ${groups}[0] === '水温多少合适'"
no_page_errors "知识库：从哪一页找都到同一页"
fi

if section 2 点进去再退回来; then
ab set viewport 1440 900 >/dev/null
# 右边「条目」里叫这个名字的那一行
entry="((title) => [...document.querySelectorAll('.kb-fd-entry')].find((one) => one.querySelector('b').textContent === title))"
open_tree
ask 手冲发酸
expect "右边按主题一组一组，最多六个主题、一个主题最多三句、最多八个条目（防：一找几十行，要翻很久）" \
  "$groups.length === 6 && new Set($groups).size === 6 && [...document.querySelectorAll('.kb-fd-topic ul')].every((ul) => ul.children.length <= 3)
    && document.querySelectorAll('.kb-fd-entry').length === 8"
check "主题名下面写着它在哪（防：同名的分不清是哪一个）" "document.querySelector('.kb-fd-topic p').textContent === '咖啡 › 冲煮 › 手冲'"
check "句末跟着标记，不自己掉到下一行（防：叶子孤零零站一行）" "(() => { const ends = [...document.querySelectorAll('.kb-fd-end')];
  return ends.length > 3 && ends.every((end) => !!end.querySelector('.tp-mark') && end.getClientRects().length === 1); })()"
expect "（线长完了）" "$played"
check "树上只写找到的那几片叶子的名字（防：名字全黑着，看不出找到了哪几个）" "(() => {
  const names = [...document.querySelectorAll('.kb-fd-tree .kt-name')].map((el) => el.textContent).filter(Boolean);
  return names.length > 1 && names.length <= 6; })()"
check "一个主题一根绿线：从树上的叶子出来，落在它名字前面的点上（防：线没画、接错了主题）" "(() => {
  const ink = $ink, around = $around, knots = [...document.querySelectorAll('[data-knot]')];
  return knots.length === 6 && knots.every((knot) => { const b = knot.getBoundingClientRect();
    const tip = document.querySelector('[data-tip=\"' + knot.dataset.knot + '\"]')?.getBoundingClientRect();
    return ink(around(b.left, b.top, 2)) && ink(around(b.left - 10, b.top, 3)) && !!tip && ink(around(tip.left, tip.top, 2)); }); })()"
check "土里的线、日期都退下去：不知道是哪几条收藏（防：亮错几条）" \
  "!document.querySelector('.kb-fd .kt-date[data-lit]') && !document.querySelector('.kb-fd [data-seat]')"

ab eval "document.querySelectorAll('.kb-fd-name')[1].click()" >/dev/null
expect "点主题名：进那个主题（防：点了没反应）" "document.querySelector('.tp-art h1')?.textContent === '手冲壶要不要控温'"
ab eval "$back" >/dev/null
expect "退回来：还是那几组，停在刚才点的那一行上（防：从头再找一遍、找不到看到哪了）" \
  "$groups.length === 6 && document.activeElement?.textContent === '手冲壶要不要控温'"
ab eval "$entry('三十秒手冲短片分镜').click()" >/dev/null
expect "点条目：进那个条目（防：点进去是「找不到这个条目」）" "document.querySelector('.kb-en h1')?.textContent.includes('三十秒手冲短片分镜')"
ab eval "$back" >/dev/null
expect "（退回来）" "$groups.length === 6 && !document.querySelector('.kb-walk')"
ab eval "(() => { const side = document.querySelector('.kb-fd-side'); side.scrollTop = side.scrollHeight; window.__top = side.scrollTop;
  $entry('水温差一两度，盲喝分不出来').click(); })()" >/dev/null
expect "拆成一句句长在知识树上的那一份：点了去它长进的主题，点中从它来的那一句（防：进到一页孤零零的条目，左栏里也没有它的去处）" \
  "document.querySelector('.tp-art h1')?.textContent === '朝北的阳台能种什么' && document.querySelector('.tp-say[data-on]')?.dataset.claim === 'sk3m7qz0003'"
ab eval "$back" >/dev/null
expect "退回来：右边一栏还滚在原处（防：每回都从头看起）" \
  "$groups.length === 6 && window.__top > 0 && Math.abs(document.querySelector('.kb-fd-side').scrollTop - window.__top) < 2"
ab eval "document.querySelector('.kb-fd-say').click()" >/dev/null
expect "点一句说法：进它那个主题" "document.querySelector('.tp-art h1')?.textContent === '手冲发酸怎么调'"
ab eval "$back" >/dev/null
expect "（退回来）" "$groups.length === 6 && !document.querySelector('.kb-walk')"
ask 豆子
expect "（换一句搜）" "document.querySelector('.kb-fd-say')?.dataset.row === 'sk3m7qz0008'"
ab eval "document.querySelector('.kb-fd-say').click()" >/dev/null
expect "这一句在主题页靠下的地方：一打开就滚到眼前，点着它、线牵到右边的依据（防：点了一句，看到的是开头，那句还得自己往下翻）" "(() => {
  const on = document.querySelector('.tp-listed button[aria-pressed=true]'), box = document.querySelector('.tp-scroll');
  if (on?.dataset.claim !== 'sk3m7qz0008' || !document.querySelector('.tp-thread path')) return false;
  const at = on.getBoundingClientRect(), view = box.getBoundingClientRect();
  return box.scrollTop > 0 && at.top > view.top + 70 && at.bottom < view.top + view.height * 0.6; })()"
ab eval "$back" >/dev/null
expect "（退回来）" "$groups.length > 0 && !document.querySelector('.kb-walk')"
ask 刹车皮
off_tree="[...document.querySelectorAll('.kb-fd-entry')].filter((one) => one.querySelector('b').textContent === '刹车皮磨到沟没了就换')[1]"
expect "（换一句搜）" "!!$off_tree"
ab eval "$off_tree.click()" >/dev/null
expect "拆出的话一句都没长上树的那一份：点了去那条收藏，标出它的原话（防：左栏没有它的列表了，点过去是空的一页）" \
  "!document.querySelector('.kb-en') && !!document.querySelector('.detail-pane .prose')
    && [...(CSS.highlights.get('search-hit') ?? [])].map(String).join('').length > 5"
ab eval "$back" >/dev/null
expect "返回：还是找到的那几样（防：退到一页空的，或者又被送回收藏）" "!!$off_tree && !document.querySelector('.kb-walk')"
no_page_errors "知识库：找到的，点进去再退回来"
fi

if section 3 换一句和找不到; then
ab set viewport 1440 900 >/dev/null
open_tree
ask 手冲发酸
expect "（找到了）" "${groups}[0] === '手冲发酸怎么调'"
ab eval "$pace.hold('knowledgeFind')" >/dev/null
ask 豆子
expect "换了一句：写着正在查找，前一句的几行收走（防：标题换了，摆的还是前一句的）" "$S.title() === '搜索「豆子」' && $note === '正在查找' && $rows.length === 0"
ask 水温
expect "（又换了一句）" "$S.title() === '搜索「水温」'"
ab eval "$pace.release('knowledgeFind')" >/dev/null
expect "连着换两句：摆的是最后那一句的（防：前一句的回话后到，盖住了新的）" "${groups}[0] === '水温多少合适' && $note === undefined"
ab eval "$back" >/dev/null
expect "每搜一句记一步：⌘[ 退回前一句" "$S.title() === '搜索「豆子」' && ${groups}[0] === '豆子放多久还能喝'"
ab eval "$back" >/dev/null
expect "再退回头一句" "$S.title() === '搜索「手冲发酸」' && ${groups}[0] === '手冲发酸怎么调'"
ab eval "$back" >/dev/null
expect "（退一步就是整棵树）" "$S.title().startsWith('知识树')"

ask 月球旅行
expect "一样都没有：说没找到，给一颗去全部内容里搜的按钮（防：空白一片）" "document.querySelector('.kb-fd-side .empty-state')?.textContent.includes('没有找到相关内容')"
check "树照样在，谁也不亮" "(() => { const all = [...document.querySelectorAll('.kb-fd-tree .kt-trunk')];
  return all.length > 0 && all.every((el) => el.hasAttribute('data-dim')); })()"
ab screenshot "$shots/知识库-找-没有找到.png" >/dev/null 2>&1
ab eval "document.querySelector('.kb-fd-side .empty-state button').click()" >/dev/null
expect "点它：带着这句话去全部内容的搜索结果（防：要再打一遍）" "$S.title() === '搜索「月球旅行」 · 全部来源'"
ab eval "$back" >/dev/null
expect "⌘[ 退得回来" "$S.title() === '搜索「月球旅行」' && !!document.querySelector('.kb-fd')"

# 一个主题都还没有，条目已经存了几条
magnifier="document.querySelector('.list-pane .tb button[aria-label=在知识库中搜索]')"
open_shell "?sources=all&kbtree=none"
ab wait --fn "!!document.querySelector('.sb-nav [data-kb]')" >/dev/null 2>&1 || true
ab eval "$S.\$('.sb-nav [data-kb]').click()" >/dev/null
expect "一个主题都没有：底下的框收成按钮旁边的一颗圆，不压着它，放大镜不出" "!$magnifier && !!document.querySelector('.askbar[data-round]') && (() => {
  const [one, ask] = ['.kt-first .kt-next', '.askbar'].map((css) => document.querySelector(css)?.getBoundingClientRect());
  return !!one && ask.left >= one.right && Math.abs((ask.top + ask.bottom - one.top - one.bottom) / 2) < 1; })()"
ab eval "document.querySelector('[data-kb-row=d0000000003]').click()" >/dev/null
expect "（到写作方法那一页）" "$S.title().startsWith('写作方法') && !!$magnifier"
ab eval "$magnifier.click()" >/dev/null
expect "（框打开了）" "document.activeElement === $box"
ab keyboard type "手冲发酸" >/dev/null
ab press Enter >/dev/null
expect "条目照样找得到，没有树就这一栏占满（防：没有主题就什么都搜不了）" "$S.title() === '搜索「手冲发酸」' && $groups.length === 0 &&
  document.querySelectorAll('.kb-fd-entry').length > 0 && document.querySelector('.kb-fd').dataset.alone !== undefined"
ab screenshot "$shots/知识库-找-还没有主题.png" >/dev/null 2>&1
no_page_errors "知识库：换一句和找不到"
fi

if section 4 只按字和没要到; then
ab set viewport 1440 900 >/dev/null
open_tree '&kbfind=words'
ask 手冲发酸
expect "只按字找的：最下面写一句（防：漏了意思相近的，用户以为就这些）" "document.querySelector('.kb-fd-foot')?.textContent === '本次仅按文字匹配' && $groups.length > 0"
expect "（线长完了）" "$played"
ab screenshot "$shots/知识库-找-仅按文字匹配.png" >/dev/null 2>&1

open_tree '&kbfind=near'
ask 手冲发酸
expect "最像的也说不准是不是：照列，顶上说一声（防：树上没有的事也列一排，以为整理过）" "$note === '没有完全符合的结果，以下内容比较接近' && $groups.length === 6"
check "这一句在第一行上面，不压着它" "document.querySelector('.kb-fd-note').getBoundingClientRect().bottom <= ${rows}[0].getBoundingClientRect().top + 0.5"

open_tree '&kbfind=struck&kbpage=rows'
ask 水温
expect "找到一句不算数了的：划掉、不带标记，排在还算数的后面，下面写着现在是哪一句（防：把旧的当成现在的看）" "(() => {
  const topic = [...document.querySelectorAll('.kb-fd-topic')].find((one) => one.querySelector('h2').textContent === '水温多少合适');
  const says = [...(topic?.querySelectorAll('li') ?? [])];
  const old = says.at(-1)?.querySelector('.kb-fd-old');
  return says.length === 3 && says.filter((one) => one.querySelector('s')).length === 1 && !old?.querySelector('.tp-mark')
    && old?.querySelector('s').textContent === '浅烘的豆子手冲，水温 92 度就够'
    && old.querySelector('small').textContent.startsWith('现在：浅烘的豆子手冲，水温先烧到 94 度'); })()"
expect "（线长完了）" "$played"
ab screenshot "$shots/知识库-找-不算数了的.png" >/dev/null 2>&1
ab eval "document.querySelector('.kb-fd-old').closest('button').click()" >/dev/null
expect "点它：到那一页，点中换成了的那一句（防：点了落在开头，不知道去哪找）" \
  "document.querySelector('.tp-art h1')?.textContent === '水温多少合适'
    && !!document.querySelector('.tp-art :is([data-on], [aria-pressed=true])[data-claim=sr6w3ka0001]')"

open_tree '&kbfind=failed'
ask 手冲发酸
expect "没要到：说为什么，给「重试」（防：写成「没有找到」，以为真没有）" \
  "document.querySelector('.kb-fd-side').textContent.includes('知识库正在整理，稍后再试') && !document.querySelector('.kb-fd-side').textContent.includes('没有找到')"
ab eval "[...document.querySelectorAll('.kb-fd-side button')].find((b) => b.textContent === '重试').click()" >/dev/null
expect "点「重试」：找到了" "${groups}[0] === '手冲发酸怎么调'"
ab eval "window.__fakeShell.setOnline(false)" >/dev/null
ask 豆子
expect "后台断着时找：说没连上，不是「没有找到」" \
  "document.querySelector('.kb-fd-side .empty-state')?.textContent.length > 0 && !document.querySelector('.kb-fd-side').textContent.includes('没有找到')"
ab eval "window.__fakeShell.setOnline(true)" >/dev/null
expect "后台一回来自己接着找（防：要用户再按一回）" "${groups}[0] === '豆子放多久还能喝'"
no_page_errors "知识库：只按字和没要到"
fi

if section 5 等模型起来; then
ab set viewport 1440 900 >/dev/null
open_tree '&kbfind=paused'
ab eval "$pace.hold('knowledgeModel'); window.__toasts = [];
  new MutationObserver((all) => { for (const one of all.flatMap(({ addedNodes }) => [...addedNodes]))
    if (one.matches?.('.toast') || one.querySelector?.('.toast')) window.__toasts.push(one.textContent); })
  .observe(document.body, { subtree: true, childList: true }); true" >/dev/null
ask 手冲发酸
expect "模型还没起来：先列按字找到的，顶上写着在按含义找（防：空等半分钟）" "$note === '正在按含义查找' && $groups.join() === '手冲发酸怎么调,手冲壶要不要控温'"
check "这时不说「仅按文字匹配」（防：一会儿又换了，前后矛盾）" "!document.querySelector('.kb-fd-foot')"
expect "（头几根线长完了）" "$played"
ab screenshot "$shots/知识库-找-正在按含义查找.png" >/dev/null 2>&1
ab eval "window.__gone = []; window.__first = ${rows}[0].getBoundingClientRect().top;
  new MutationObserver((all) => { for (const one of all.flatMap(({ removedNodes }) => [...removedNodes]))
    if (one.querySelectorAll) window.__gone.push(...[one, ...one.querySelectorAll('*')].filter((el) => el.dataset?.row).map((el) => el.dataset.row)); })
  .observe(document.querySelector('.kb-fd-side'), { subtree: true, childList: true }); true" >/dev/null
ab eval "$pace.release('knowledgeModel')" >/dev/null
expect "按含义找好了：换上来，那一句收走" "$note === undefined && $groups.length === 6"
check "原来就在的几行没拿掉过、头一行没动（防：同一行跳走又回来，正要点的点错了）" \
  "window.__gone.length === 0 && Math.abs(${rows}[0].getBoundingClientRect().top - window.__first) < 1"
check "别的活让了路，提示条只弹一回（防：等一回弹一条）" "window.__toasts.length === 1 && window.__toasts[0].includes('转写已暂停')"
no_page_errors "知识库：等模型起来"
fi

if section 6 只用键盘; then
ab set viewport 1440 900 >/dev/null
open_tree
ab eval "document.querySelector('.list-pane .tb button[aria-label=在知识库中搜索]').focus()" >/dev/null
ab press Enter >/dev/null
expect "放大镜上按回车：光标进框里" "document.activeElement === $box"
ab keyboard type "手冲发酸" >/dev/null
ab press Enter >/dev/null
expect "（找到了，框收起来了）" "$groups.length === 6 && !$box"
ab press ArrowDown >/dev/null
expect "搜完按 ↓：直接到头一行结果（防：先在树上停一圈）" "$stopped === ${rows}[0].dataset.row"
ab press Enter >/dev/null
expect "回车：进那个主题" "document.querySelector('.tp-art h1')?.textContent === '手冲发酸怎么调'"
ab eval "$back" >/dev/null
expect "⌘[ 回来：还停在那一行上，接着往下看（防：焦点丢了，得从头 Tab 一遍）" "$stopped === ${rows}[0].dataset.row"
ab press ArrowDown >/dev/null
expect "↓：到下一行（窗口里按 Tab 不停在按钮上，靠它）" "$stopped === ${rows}[1].dataset.row"
ab press ArrowUp >/dev/null
ab press ArrowUp >/dev/null
expect "↑ 到头再按：打开底下的框，带着这句话，接着改字" "document.activeElement === $box && $box?.value === '手冲发酸'"
ab press Escape >/dev/null
expect "框里按 Esc：只收起框，还在这一页（防：退过了头）" "!$box && $S.title() === '搜索「手冲发酸」'"

ab eval "window.dispatchEvent(new KeyboardEvent('keydown', { code: 'KeyK', key: 'k', metaKey: true, bubbles: true, cancelable: true }))" >/dev/null
expect "（打开 ⌘K）" "document.activeElement?.matches('.command-palette input')"
ab keyboard type "水温多少" >/dev/null
expect "⌘K：打主题名，「主题」那一组里有它，挑着它" "document.querySelector('.palette-row[data-hi] .palette-t')?.textContent === '水温多少合适'"
ab press Enter >/dev/null
expect "回车就到那个主题（防：还得再点一下）" "document.querySelector('.tp-art h1')?.textContent === '水温多少合适' && !document.querySelector('.command-palette')"
no_page_errors "知识库：只用键盘找"
fi

if section 7 命令面板里的主题和条目; then
ab set viewport 1440 900 >/dev/null
heads="[...document.querySelectorAll('.command-palette .palette-h')].map((el) => el.textContent)"
in_group="((title) => [...document.querySelectorAll('.command-palette [role=group]')]
  .find((el) => el.getAttribute('aria-label') === title)?.querySelectorAll('.palette-row') ?? [])"
chosen="document.querySelector('.command-palette .palette-row[data-hi] .palette-t')?.textContent"
open_palette="window.dispatchEvent(new KeyboardEvent('keydown', { code: 'KeyK', key: 'k', metaKey: true, bubbles: true, cancelable: true }))"
open_shell "?sources=all"
expect "（外壳画出来了）" "$S.rows().length > 0 && !!document.querySelector('.sb-nav [data-kb]')"
ab eval "$open_palette" >/dev/null
expect "（面板打开了）" "document.activeElement?.matches('.command-palette input')"
ab keyboard type "手冲" >/dev/null
expect "多两组「主题」「条目」，各最多三个" "[$in_group('主题').length, $in_group('条目').length].every((n) => n > 0 && n <= 3)"
check "排在收藏内容前面、「在全部内容中搜索」照旧最后（防：顺序乱跳）" "(() => {
  const all = $heads, [topic, entry, item] = ['主题', '条目', '内容'].map((name) => all.indexOf(name));
  return topic >= 0 && entry === topic + 1 && (item < 0 || item > entry)
    && [...document.querySelectorAll('.palette-t')].at(-1).textContent.startsWith('在全部内容中搜索'); })()"
check "主题右边写在哪；条目右边写哪个方向，拆成一句句长在知识树上的写长进了哪个主题（防：重名的分不清；左栏没有「知识点」，这里还写着它）" "(() => {
  const aside = (row) => [...row.querySelectorAll('[data-content]')].at(-1).textContent;
  const said = [...$in_group('条目')].map((row) => [row.querySelector('.palette-t').textContent, aside(row)].join('·'));
  return ($in_group('主题')[0].textContent.includes('咖啡 › ') && said.join() === '手冲发酸，先磨细一格·水温多少合适,三十秒手冲短片分镜·提示词') || said.join(); })()"
check "只按字问（防：⌘K 里打几个字就把占几个 GB 的模型叫起来）" "$finds.length > 0 && $finds.every((path) => path.includes('words=1'))"
ab screenshot "$shots/知识库-命令面板.png" >/dev/null 2>&1
ab eval "$in_group('条目')[1].click()" >/dev/null
expect "点一个条目：进那个条目（防：点了没反应、进错了）" "document.querySelector('.kb-en h1')?.textContent.includes('三十秒手冲短片分镜') && !document.querySelector('.command-palette')"
ab eval "$open_palette" >/dev/null
expect "（面板又打开了）" "document.activeElement?.matches('.command-palette input')"
ab keyboard type "手冲" >/dev/null
expect "（条目列出来了）" "$in_group('条目').length > 0"
ab eval "$in_group('条目')[0].click()" >/dev/null
expect "点长在知识树上的那一份：去它长进的主题（防：进到一页孤零零的条目）" "document.querySelector('.tp-art h1')?.textContent === '水温多少合适' && !document.querySelector('.command-palette')"

ab eval "$S.\$('.sb-nav [data-source=x]').click()" >/dev/null
expect "（退回收藏那一页）" "$S.rows().length > 0"
ab eval "$open_palette" >/dev/null
expect "（面板又打开了）" "document.activeElement?.matches('.command-palette input')"
ab eval "$pace.hold('knowledgeFind')" >/dev/null
ab keyboard type "什么" >/dev/null
expect "收藏内容先到，知识库的还没回来" "$in_group('内容').length > 1 && $in_group('主题').length === 0"
ab press ArrowDown >/dev/null
ab eval "window.__picked = $chosen" >/dev/null
ab eval "$pace.release('knowledgeFind')" >/dev/null
expect "后到的两组插进来，已经选中的那一行还是它（防：正要按回车，选中的被挤成了别的）" "$in_group('主题').length > 0 && !!window.__picked && $chosen === window.__picked"
ab press Escape >/dev/null

no_page_errors "知识库：命令面板里的主题和条目"
fi

if section 8 几种窗口; then
for size in 1440x900 1100x700 520x400; do
  ab set viewport ${size%x*} ${size#*x} >/dev/null
  open_tree
  ask 手冲发酸
  expect "找到的（$size）：摆出来了、线长完了" "$groups.length === 6 && $played && !document.querySelector('.kb-walk')"
  check "找到的（$size）：右边那一栏不出页面（防：宽度写死，窄窗口被裁掉）" "(() => { const s = document.querySelector('.kb-fd-side');
    return s.getBoundingClientRect().right <= innerWidth + 1 && s.scrollWidth <= s.clientWidth + 1; })()"
  check "找到的（$size）：底下那个框整个在窗口里（防：窄了被挤出去）" "(() => { const b = document.querySelector('.askbar').getBoundingClientRect();
    return b.left >= 0 && b.right <= innerWidth && b.bottom <= innerHeight && b.width > 200; })()"
  if [[ $size == 520x400 ]]; then
    check "窄窗口：树让开，只剩右边一栏（防：两边都挤成一条）" "document.querySelector('.kb-fd-tree').getBoundingClientRect().width === 0"
    ab screenshot "$shots/知识库-找到的-$size.png" >/dev/null 2>&1
    ab eval "(() => { const s = document.querySelector('.kb-fd-side'); s.scrollTop = s.scrollHeight; })()" >/dev/null
    check "滚到底，最后一行不压在框底下（防：最后一条点不着）" \
      "$rows.at(-1).getBoundingClientRect().bottom <= document.querySelector('.askbar').getBoundingClientRect().top"
  else
    echo "  压着的、伸出去的、线压过去的：$(ab eval "JSON.stringify([$crowded, $outside, $crossed])" 2>/dev/null)"
    check "找到的（$size）：树上的字谁也不压谁，不钻到右栏底下（防：名字叠成一团）" "$crowded.length === 0 && $outside.length === 0"
    check "找到的（$size）：线不从树上写着的字上压过去，淡下去的主干名也绕开（防：绿线横穿名字）" "$crossed.length === 0"
    ab screenshot "$shots/知识库-找到的-$size.png" >/dev/null 2>&1
  fi
done
no_page_errors "知识库：找到的，几种窗口"
fi

if section 9 大窗口和减弱动态效果; then
# 两倍屏：右边一栏放宽，线那张画布跟着变密
ab set viewport 1920 1080 2 >/dev/null
open_tree
ask 手冲发酸
expect "大窗口（两倍屏）：摆出来了" "$groups.length === 6 && $played && !document.querySelector('.kb-walk')"
check "大窗口（两倍屏）：右边一栏放宽（防：宽屏上还挤成窄窗口那么一条）" "(() => { const wide = getComputedStyle(document.documentElement).getPropertyValue('--kb-found-w-wide');
  return document.querySelector('.kb-fd-side').getBoundingClientRect().width === parseFloat(wide); })()"
check "大窗口（两倍屏）：线那张画布和这一页一样大、像素是两倍（防：线发虚，或者放大一倍、和点对不上）" "(() => {
  const c = document.querySelector('.kb-fd-threads'), b = c.getBoundingClientRect(), p = document.querySelector('.kb-fd').getBoundingClientRect();
  return Math.abs(b.width - p.width) < 1 && Math.abs(c.width - b.width * 2) < 2; })()"
echo "  压着的、伸出去的、线压过去的：$(ab eval "JSON.stringify([$crowded, $outside, $crossed])" 2>/dev/null)"
check "大窗口（两倍屏）：树上的字谁也不压谁，线也不从字上压过去" "$crowded.length === 0 && $outside.length === 0 && $crossed.length === 0"
ab screenshot "$shots/知识库-找到的-1920x1080.png" >/dev/null 2>&1
ab set viewport 1440 900 1 >/dev/null
open_tree
ab set media light reduced-motion >/dev/null
ab eval "window.__play = 0; new MutationObserver(() => { if (document.querySelector('.kb-fd [data-playing]')) window.__play++; })
  .observe(document.body, { subtree: true, childList: true, attributes: true, attributeFilter: ['data-playing'] }); true" >/dev/null
ask 手冲发酸
expect "开了「减弱动态效果」：线直接摆好，不一点点长（防：看着晕的人被晃）" "$groups.length === 6 && window.__play === 0 &&
  (() => { const b = document.querySelector('[data-knot]').getBoundingClientRect(); return $ink($around(b.left - 10, b.top, 3)); })()"
ab set media light >/dev/null
no_page_errors "知识库：找到的，大窗口和减弱动态效果"
fi

if section 10 停在一组上; then
ab set viewport 1440 900 >/dev/null
open_tree
ask 手冲发酸
expect "（线长完了）" "$played"
# 画布 c 在窗口里 (x, y) 那儿有多实：255 是实的
solid="((c, x, y) => { const b = c.getBoundingClientRect(), k = c.width / b.width;
  const at = c.getContext('2d').getImageData(Math.round((x - b.left) * k) - 2, Math.round((y - b.top) * k) - 2, 5, 5).data;
  return Math.max(...at.filter((_, i) => i % 4 === 3)); })"
# 右边从上到下：每个主题落的那个点、树上它那片叶子有多实
dots="[...document.querySelectorAll('[data-knot]')].map((knot) => { const b = knot.getBoundingClientRect();
  return ($solid)(document.querySelector('.kb-fd-threads'), b.left, b.top); })"
leaves="[...document.querySelectorAll('[data-knot]')].map((knot) => {
  const b = document.querySelector('[data-tip=\"' + knot.dataset.knot + '\"]').getBoundingClientRect();
  return ($solid)(document.querySelector('.kb-fd-tree .kt-canvas'), b.left - 3, b.top); })"
# $2 那几个里只有第 $1 个实着
only() { echo "((all) => all.every((a, i) => (i === $1 ? a > 200 : a < 150)))($2)"; }
whole="($dots).every((a) => a > 200)"
# 鼠标挪到第 $1 个主题名上
point() {
  at=$(ab eval "(() => { const b = document.querySelectorAll('.kb-fd-name')[$1].getBoundingClientRect();
    return Math.round(b.left + 20) + ' ' + Math.round(b.top + b.height / 2); })()")
  ab mouse move ${=at//\"/} >/dev/null
}
away() { ab mouse move 600 20 >/dev/null; }
expect "平时几根线一样实" "$whole"
point 1
expect "鼠标停在第二组上：它的点还是实的，别的退淡（防：并成一股以后看不出这个主题是哪片叶子）" "$(only 1 "$dots")"
expect "树上也一样：别处那几片叶子退淡，它那片照旧（防：线淡了、叶子还全亮着）" "$(only 1 "$leaves")"
point 2
expect "挪到第三组：换它实着（防：停过一组就不换了）" "$(only 2 "$dots")"
away
expect "移开：全回来（防：淡着回不来）" "$whole && ($leaves).every((a) => a > 200)"
for key in 1 2 3 4 5; do ab press ArrowDown >/dev/null; done
expect "键盘走到第二组那一行上：和鼠标停着一样（防：只用键盘的看不出）" \
  "document.activeElement === document.querySelectorAll('.kb-fd-name')[1] && $(only 1 "$dots")"
ab press ArrowDown >/dev/null
expect "键盘接着往下走：换到下一组" "$(only 2 "$dots")"
for key in 1 2 3 4 5 6; do ab press ArrowUp >/dev/null; done
expect "退回框里：全回来" "document.activeElement === $box && $whole"
point 1
ab mouse down >/dev/null
ab mouse up >/dev/null
expect "（鼠标点进那个主题）" "document.querySelector('.tp-art h1')?.textContent === '手冲壶要不要控温'"
away
ab eval "$back" >/dev/null
expect "鼠标点进去再退回来：几根都实着（防：焦点还停在那一行上，一回来别的线全淡着）" "$groups.length === 6 && $played && $whole"
no_page_errors "知识库：停在一组上"
fi

if section 11 几种摆法; then
ab set viewport 1440 900 >/dev/null
# 六个主题全在一根枝上、分在三根枝上、一根枝上一个：同一根枝上的收成一股
stems="new Set([...document.querySelectorAll('[data-stem]')].map((el) => el.dataset.stem)).size"
for way in "1:一根枝:发酸 水温 闷蒸 粉水 注水 浓缩" "3:三根枝:水温 闷蒸 养豆 风味 滤纸 电子秤" "6:各一根枝:水温 养豆 滤纸 出门 缓释 胎压"; do
  many=${way%%:*}
  rest=${way#*:}
  name=${rest%%:*}
  words=${rest#*:}
  open_tree
  ask "$words"
  expect "$name：六组摆出来了、线长完了" "$groups.length === 6 && $played && !document.querySelector('.kb-walk')"
  check "$name：六个主题确实长在 $many 根枝上（防：编的摆法没摆成，白查了）" "$stems === $many"
  check "$name：线不从树上写着的字上压过去" "$crossed.length === 0"
  ab screenshot "$shots/知识库-摆法-$name.png" >/dev/null 2>&1
done
no_page_errors "知识库：找到的，几种摆法"
fi
