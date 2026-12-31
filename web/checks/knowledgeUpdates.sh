# 网页检查：知识库的待归类和最近更新两页（browserCheck.sh 拼进来跑，自己开页）。开页带 ?sources=all，几个来源的收藏都有。
# 假后台的这两份在 fakeRecords.ts：待归类三项（一项三条收藏、像一个主题；一项两条、只像一个分支；一项一条、还等着新主干「写作」），?kbwaiting=0 是空的。
# 图顺手存一份（HIMIND_KN_SHOTS 指到哪就存哪）。每个 ✓ 后面写着它防什么问题。
# 切成五段分给几台机器同时跑，一段别超过二十秒；再加检查放进短的那几段。
shots=${HIMIND_KN_SHOTS:-$HIMIND_WEB_SHOTS}
mkdir -p $shots

# $1 是左栏哪一行（waiting、recent），$2 是页面地址里多带的参数
open_updates() {
  open_shell "?sources=all${2:-}"
  ab wait --fn "!!document.querySelector('.sb-nav [data-kb]')" >/dev/null 2>&1 || true
  ab eval "$S.\$('.sb-nav [data-kb]').click()" >/dev/null
  ab wait --fn "!!document.querySelector('[data-kb-row=$1]')" >/dev/null 2>&1 || true
  ab eval "document.querySelector('[data-kb-row=$1]').click()" >/dev/null
}
# 底下的框里打字的地方
ask="document.querySelector('.askbar[data-on] input')"
# 开着的那个小面板（关掉的那个淡出时还在页面上，不能算进来）
open_panel='.panel:not([data-leaving])'
# 点中一回那一幕（线落进土里、长到叶子）放完了
played="!document.querySelector('[data-playing]')"
# 树上写着的茎名、主干名、日期
names="[...document.querySelectorAll('.kt-name')].map((el) => el.textContent).filter(Boolean)"
places="[...document.querySelectorAll('.kt-trunk')].map((el) => el.style.left + el.textContent).join()"
# 画线那张画布上这几处有没有墨：选中那一条左边的起点、土里那一点的正上方
line_drawn="(() => { const c = document.querySelector('.kb-drop'), f = document.querySelector('.kb-feed > li[data-on] .kb-feed-from'),
  m = document.querySelector('.kt-seat'); if (!c || !f || !m) return false;
  const box = c.getBoundingClientRect(), k = c.width / box.width, pen = c.getContext('2d');
  const ink = (x, y) => pen.getImageData(Math.round((x - box.left - 2) * k), Math.round((y - box.top - 2) * k), Math.ceil(4 * k),
    Math.ceil(4 * k)).data.some((v, i) => i % 4 === 3 && v > 0);
  const r = f.getBoundingClientRect(), s = m.getBoundingClientRect(); return ink(r.left - 14, r.top + r.height / 2) && ink(s.left, s.top - 4); })()"
# 树那一块里写出来的字（主题、主干、日期）：两两压着的（压过 1 像素以上才算）、伸到树那一块外面的
written="[...document.querySelectorAll('.kb-rc-tree :is(.kt-name, .kt-trunk, .kt-date)')].filter((el) => el.textContent)
  .map((el) => [el.textContent, el.getBoundingClientRect()])"
crowded="(() => { const all = $written; return all.flatMap(([a, p], i) => all.slice(i + 1)
  .filter(([, q]) => Math.min(p.right, q.right) - Math.max(p.left, q.left) > 1 && Math.min(p.bottom, q.bottom) - Math.max(p.top, q.top) > 1)
  .map(([b]) => a + '×' + b)); })()"
outside="(() => { const f = document.querySelector('.kb-rc-tree').getBoundingClientRect(); return $written.filter(([, b]) =>
  b.left < f.left - 1 || b.right > f.right + 1 || b.top < f.top - 1 || b.bottom > f.bottom + 1).map(([a]) => a); })()"
# 树上几根茎（没写名字的也算）
stems="document.querySelectorAll('.kb-rc-tree .kt-name').length"
# 从现在起记着那一幕：什么时候开始放、什么时候放完（毫秒）
watch_play="window.__play = []; new MutationObserver(() => { const on = !!document.querySelector('[data-playing]');
  if (on !== (window.__play.at(-1)?.on ?? false)) window.__play.push({ on, at: performance.now() }); })
  .observe(document.querySelector('.kb-rc'), { subtree: true, attributes: true, attributeFilter: ['data-playing'] }); true"
# 待归类的那几项（假数据里的编号）：讲水流的像一个主题，咖啡渣只像一个分支，教程开头等着新主干「写作」
flow=w0000000011 grounds=w0000000012 opening=w0000000013
wt() { print -r -- "document.querySelector('.kb-wt[data-row=$1]')"; }
# $1 那一项里写着 $2 的那颗按钮
press() { ab eval "[...$(wt $1).querySelectorAll('button')].find((b) => b.textContent === '$2').click()" >/dev/null; }
row_text() { print -r -- "$(wt $1).textContent"; }
# $1 那一项里露着的几颗按钮
showing() {
  print -r -- "[...$(wt $1).querySelectorAll('.kb-wt-acts .button')].filter((one) => getComputedStyle(one).opacity === '1')
    .map((one) => one.textContent).join()"
}
# $1 那一项的「撤销」是不是拿着焦点
undo_focused() { print -r -- "document.activeElement?.textContent === '撤销' && $(wt $1).contains(document.activeElement)"; }

if section 1 待归类; then
for size in 1440x900 1100x700 520x400; do
  ab set viewport ${size%x*} ${size#*x} >/dev/null
  open_updates waiting
  expect "待归类（$size）：三项摆出来了，等着新主干的排最前（防：点开一片空白）" \
    "document.querySelectorAll('.kb-wt').length === 3 &&
    [...document.querySelectorAll('.kb-wt-group .kb-shelf span')].map((s) => s.textContent).join() === '确认主干,可以新建主题,收藏还不够'"
  sleep 0.6
  check "待归类（$size）：左右不出页面（防：宽度写死，窄窗口被裁掉）" \
    "(() => { const p = document.querySelector('.kb-lib-scroll'); return p.scrollWidth <= p.clientWidth + 1; })()"
  ab screenshot "$shots/知识库-待归类-$size.png" >/dev/null 2>&1
done
check "最窄那一档没有指上去这回事：按钮都露着（防：藏着的那几颗谁也不知道有）" "$(showing $grounds) === '新建主题,移动到,不归类'"

ab set viewport 1440 900 >/dev/null
open_updates waiting
expect "待归类：工具栏写着名字和还有几项（防：不知道在哪、还剩多少）" \
  "document.querySelector('.list-pane .tb').textContent.includes('待归类') && document.querySelector('.list-pane .tb').textContent.includes('3')"
expect "每条收藏一根线收到叶子上（防：线和叶子没画出来）" \
  "$(wt $flow).querySelectorAll('.kb-wt-line').length === 3 && !!$(wt $flow).querySelector('.kb-wt-leaf')"
check "靠左站：组名和工具栏的标题左边对齐（防：宽窗口里自己居中，和别的页对不齐）" \
  "Math.abs(document.querySelector('.kb-wt-group .kb-shelf').getBoundingClientRect().left -
    document.querySelector('.list-pane .tb .tb-h').getBoundingClientRect().left) < 1"
check "按钮是默认那一档（防：小得难点）" "getComputedStyle(document.querySelector('.kb-wt-acts .button')).height === '30px'"
check "叶子和名字对齐，几条收藏的都一样（防：线收在半空、名字在别处；只有一条收藏的低了几像素）" \
  "(() => { const middle = (el) => { const r = el.getBoundingClientRect(); return (r.top + r.bottom) / 2; };
    const off = [...document.querySelectorAll('.kb-wt')].map((r) => Math.abs(middle(r.querySelector('.kb-wt-leaf')) - middle(r.querySelector('h3'))));
    return off.every((far) => far < 1) || JSON.stringify(off); })()"
check "平时只露主要的那一颗按钮（防：每一项都摆一排按钮；头一回拆完，要点的「新增主干」藏着，不知道该做什么）" \
  "$(showing $flow) === '新建主题' && $(showing $opening) === '新增主干「写作」' && $(showing $grounds) === ''"
ab eval "$(wt $grounds).querySelector('.kb-wt-acts .button').focus()" >/dev/null
expect "键盘走进这一项时按钮露出来（防：只用键盘的人看不见）" "$(showing $grounds) === '新建主题,移动到,不归类'"
check "等着新主干的那一项才有「新增主干」，写着这根主干收什么（防：每一项都能加主干；不知道点头的是什么）" \
  "[...document.querySelectorAll('.kb-wt')].map((r) => r.textContent.includes('新增主干')).join() === 'true,false,false' &&
    $(row_text $opening).includes('收录范围怎么写、怎么讲清楚一件事')"
check "像主题的写「相近主题」、能归进去；只像分支的写「建议位置」和它在哪根主干下（防：把分支当成主题，一点是「找不到这个主题」）" \
  "(() => { const [a, b] = [$(row_text $flow), $(row_text $grounds)];
    return a.includes('相近主题手冲发酸怎么调') && a.includes('归入相近主题') && b.includes('建议位置阳台种花 › 浇水') && !b.includes('归入相近主题'); })()"
ab eval "$(wt $grounds).querySelector('.kb-wt-near button').click()" >/dev/null
expect "点「建议位置」：走到那个分支（防：打不开）" \
  "!document.querySelector('.kb-wt') && !!document.querySelector('.kt-limb') && document.querySelector('.list-pane .tb').textContent.includes('浇水')"
ab eval "document.querySelector('.list-pane .tb button[aria-label^=返回]').click()" >/dev/null
expect "退回来还是待归类" "document.querySelectorAll('.kb-wt').length === 3"
press $grounds 新建主题
expect "只像分支的新建主题：那个分支排最前（防：退到上一层，建到主干上去）" "document.querySelector('$open_panel .pick-row .pick-name')?.textContent === '浇水'"
ab press Escape >/dev/null
expect "（小面板收起来了）" "!document.querySelector('$open_panel')"

ab eval "document.dispatchEvent(new PointerEvent('pointerdown', { bubbles: true }))" >/dev/null
press $flow 归入相近主题
expect "归入相近主题：这一项留在原处写着归到哪、能撤销（防：办完就没了，想反悔找不到）" \
  "$(row_text $flow).includes('已归入「手冲发酸怎么调」') && $(row_text $flow).includes('撤销') && document.querySelectorAll('.kb-wt').length === 3"
check "鼠标点的：焦点不挪到「撤销」上（防：凭空多一圈蓝框）" "!($(undo_focused $flow))"
expect "叶子长成绿的（防：看不出这一项办过了）" "$(wt $flow).dataset.state === 'done'"
expect "工具栏的数跟着少一（防：办了还写着原来的数）" "document.querySelector('.list-pane .tb').textContent.includes('2')"
ab screenshot "$shots/知识库-待归类-归入以后.png" >/dev/null 2>&1
press $flow 撤销
expect "撤销：变回原来那样（防：撤销了还写着已归入）" "$(wt $flow).dataset.state === 'open'"

press $flow 新建主题
expect "新建主题：问放在哪，相近主题那一支排在最前（防：要在一长列里自己找）" \
  "document.querySelector('$open_panel .pick-row .pick-name')?.textContent === '手冲'"
ab screenshot "$shots/知识库-待归类-放在哪.png" >/dev/null 2>&1
ab eval "document.querySelector('$open_panel .pick-row').click()" >/dev/null
expect "点一个分支：写着新建在哪下面（防：不知道建到哪去了）" "$(row_text $flow).includes('已在「手冲」下新建主题')"

press $grounds 移动到
expect "移动到：列出主题（防：面板是空的）" "document.querySelectorAll('$open_panel .pick-row').length > 3"
ab eval "(() => { const i = document.querySelector('$open_panel input');
  Object.getOwnPropertyDescriptor(HTMLInputElement.prototype, 'value').set.call(i, '浇水');
  i.dispatchEvent(new Event('input', { bubbles: true })); })()" >/dev/null
expect "打字筛：只剩对得上的（防：打了字没反应）" \
  "[...document.querySelectorAll('$open_panel .pick-row')].every((r) => r.textContent.includes('浇水')) &&
  document.querySelectorAll('$open_panel .pick-row').length > 0"
ab eval "document.querySelector('$open_panel input').dispatchEvent(new KeyboardEvent('keydown', { key: 'Enter', bubbles: true, cancelable: true }))" >/dev/null
expect "回车：挑中亮着的那一个（防：只能用鼠标点）" "$(row_text $grounds).includes('已移到「') && !document.querySelector('$open_panel')"
expect "键盘办的：焦点到「撤销」上（防：办完焦点丢了，只用键盘的人得从头走）" "$(undo_focused $grounds)"

press $opening 新增主干「写作」
expect "新增主干：这一项留在原处写着，不跳到别的组里（防：点完那一项跑了，不知道成没成）" \
  "$(row_text $opening).includes('已新增主干「写作」，稍后重新归类') && document.querySelectorAll('.kb-wt')[0] === $(wt $opening)"
press $opening 撤销
expect "撤销：又回到等着确认（防：撤了还写着已新增）" "$(showing $opening) === '新增主干「写作」'"

press $opening 不归类
expect "不归类：这一项变淡、叶子收起来（防：看着和没办一样）" \
  "$(wt $opening).dataset.state === 'gone' && !$(wt $opening).querySelector('.kb-wt-leaf')"
check "说清没有删（防：以为「不归类」是删掉了）" "$(row_text $opening).includes('已移出待归类，条目仍保留在知识库')"

open_updates waiting '&kbwaiting=0'
expect "空着：说清什么会到这里（防：空白一片）" "document.querySelector('.list-pane').textContent.includes('没有待归类的内容')"

no_page_errors "知识库：待归类"
fi

if section 2 最近更新的样子; then
for size in 1440x900 1100x700 520x400; do
  ab set viewport ${size%x*} ${size#*x} >/dev/null
  open_updates recent
  expect "最近更新（$size）：一回一回列着，头一回展开（防：点开一片空白）" \
    "document.querySelectorAll('.kb-feed > li').length > 3 && !!document.querySelector('.kb-feed > li[data-on] ul button')"
  expect "（那一幕放完了）" "$played"
  check "最近更新（$size）：右边那一栏不出页面（防：宽度写死）" \
    "(() => { const s = document.querySelector('.kb-rc-side');
    return s.getBoundingClientRect().right <= innerWidth + 1 && s.scrollWidth <= s.clientWidth + 1; })()"
  if [[ $size != 520x400 ]]; then
    expect "最近更新（$size）：选中那一条引一根线落进土里（防：线没画、落错地方）" "$line_drawn"
    echo "  压着的、伸出去的、几根茎：$(ab eval "JSON.stringify([$crowded, $outside, $stems])" 2>/dev/null)"
    check "最近更新（$size）：树上的字谁也不压谁，不钻到右栏底下（防：名字叠成一团）" "$crowded.length === 0 && $outside.length === 0"
    check "最近更新（$size）：还是一个分支一根茎（防：窄一点就只剩四根光杆，看不出长到哪个主题）" "$stems > 8"
  fi
  ab screenshot "$shots/知识库-最近更新-$size.png" >/dev/null 2>&1
done
ab eval "document.querySelector('.list-pane .tb button[aria-label=在知识库中搜索]').click()" >/dev/null
expect "窄窗口点放大镜：光标进底下的框，框整个看得见（防：框跟着树一起让开了，点了没反应）" "document.activeElement === $ask && (() => {
  const b = document.querySelector('.askbar').getBoundingClientRect();
  return b.width > 200 && b.left >= 0 && b.right <= innerWidth && b.bottom <= innerHeight; })()"
ab keyboard type "水温" >/dev/null
expect "能打字" "$ask.value === '水温'"
ab press Escape >/dev/null
expect "Esc：收起框，还在最近更新（防：连着退了一页）" "!$ask && document.querySelector('.list-pane .tb').textContent.includes('最近更新')"

ab set viewport 1440 900 >/dev/null
open_updates recent
expect "工具栏写「最近更新」（防：不知道在哪一页）" "document.querySelector('.list-pane .tb').textContent.includes('最近更新')"
expect "左边是知识树（防：只剩一列字）" "!!document.querySelector('.kb-rc-tree canvas')"
expect "只写动到的那一处的名字（防：名字全黑着，看不出重点）" "$names.length === 1 && $played"
check "收进来那天那一组写着准确的那一天、别的日子退下去（防：日期和点中哪条没关系）" "(() => {
  const all = [...document.querySelectorAll('.kt-date')], lit = all.filter((el) => el.hasAttribute('data-lit'));
  return lit.length === 1 && /^\\d+\\.\\d+$/.test(lit[0].textContent) && all.every((el) => el === lit[0] || el.hasAttribute('data-dim'));
})()"
check "没动到的主干名退下去（防：看不出长到哪一根上）" \
  "(() => { const all = [...document.querySelectorAll('.kt-trunk')], dim = (el) => el.hasAttribute('data-dim');
  return all.some(dim) && !all.every(dim); })()"
check "树和右栏之间没有竖线（防：挨着绿线多出一根灰的）" "getComputedStyle(document.querySelector('.kb-rc-side')).borderLeftWidth === '0px'"
check "右栏每一条上面一根发丝线，最后一条底下也有（防：几条挤成一片，分不清哪句是哪条的）" "(() => {
  const lines = [...document.querySelectorAll('.kb-feed > li')].map((li) => getComputedStyle(li).boxShadow.split('inset').length - 1);
  return lines.at(-1) === 2 && lines.slice(0, -1).every((n) => n === 1); })()"
check "撤回那颗按钮是默认那一档" "getComputedStyle(document.querySelector('.kb-feed footer .button')).height === '30px'"

no_page_errors "知识库：最近更新的样子"
fi

if section 3 最近更新换着点; then
ab set viewport 1440 900 >/dev/null
open_updates recent
expect "（头一回摆好了）" "document.querySelectorAll('.kb-feed > li').length > 3 && $names.length === 1 && $played"
trunks_before=$(ab eval "$places")
ab eval "$watch_play" >/dev/null
ab eval "document.querySelectorAll('.kb-feed > li > .kb-feed-it')[2].click()" >/dev/null
expect "点另一回：它展开、原来那回收起（防：两回一起开着，不知道树上亮的是哪回）" \
  "document.querySelectorAll('.kb-feed > li[data-on]').length === 1 && !!document.querySelectorAll('.kb-feed > li')[2].querySelector('ul')"
expect "点中那一幕：线一点点长出来，放一秒多才停（防：一下子全变了，看不出这一条长到了哪）" \
  "(() => { const [from, to] = window.__play; return from?.on === true && to?.on === false && to.at - from.at > 1000; })()"
expect "换了一回：线跟着从这一条出来（防：线还挂在上一条上）" "$line_drawn && $played"
check "三处都动到：名字跟着换（防：还写着上一回的）" "$names.length >= 1 && $names.length <= 3"
check "换着点时树不挪（防：点一下整棵树跳一下）" "$places === $trunks_before"
ab screenshot "$shots/知识库-最近更新-换一回.png" >/dev/null 2>&1
ab eval "[...document.querySelectorAll('.kb-feed > li > .kb-feed-it')].find((b) => b.textContent.includes('我改的')).click()" >/dev/null
expect "自己改的那一回：只亮叶子，不引线、日期都退下去（防：线落在不相干的一天）" \
  "$played && !document.querySelector('.kt-seat') && !document.querySelector('.kt-date[data-lit]') && !!document.querySelector('.kt-date[data-dim]')"

ab eval "document.querySelectorAll('.kb-feed > li > .kb-feed-it')[5].click()" >/dev/null
expect "给同一个主题补了好几处的那一回：主题的名字只写一回，一处一行（防：名字重复列三遍）" \
  "(() => { const rows = [...document.querySelectorAll('.kb-feed > li')[5].querySelectorAll('ul button')];
    return $played && rows.length === 1 && rows[0].querySelectorAll('b').length === 1 && rows[0].querySelectorAll('b ~ span').length === 3; })()"

ab set media light reduced-motion >/dev/null
ab eval "window.__play = []; document.querySelectorAll('.kb-feed > li > .kb-feed-it')[2].click()" >/dev/null
expect "开了「减弱动态效果」：直接摆好，没有那一幕（防：看着晕的人被晃）" \
  "matchMedia('(prefers-reduced-motion: reduce)').matches && $line_drawn && !!document.querySelector('.kt-date[data-lit]') && window.__play.length === 0"
ab set media light >/dev/null
expect "（检查完关掉「减弱动态效果」）" "!matchMedia('(prefers-reduced-motion: reduce)').matches"

ab eval "[...document.querySelectorAll('.kb-feed > li[data-on] footer button')].find((b) => b.textContent === '撤回').click()" >/dev/null
expect "撤回：这一回写着已撤回、不能再撤一次（防：撤了还看不出来）" \
  "[...document.querySelectorAll('.kb-feed > li')].some((li) => li.hasAttribute('data-undone') && li.textContent.includes('已撤回'))"
ab eval "[...document.querySelectorAll('.kb-feed > li > .kb-feed-it')].find((b) => b.textContent.includes('冲煮笔记')).click()" >/dev/null
no_page_errors "知识库：最近更新换着点"
fi

if section 4 最近更新很多和没有; then
# 根多、分支多、名字中英混着的大树
for size in 1440x900 1100x700; do
  ab set viewport ${size%x*} ${size#*x} >/dev/null
  open_updates recent '&kbtree=big'
  expect "（大树，$size：摆好了）" "$stems > 0 && $played"
  echo "  压着的、伸出去的、几根茎：$(ab eval "JSON.stringify([$crowded, $outside, $stems])" 2>/dev/null)"
  check "大树（$size）：树上的字谁也不压谁，不钻到右栏底下，点中的还写着名字（防：根多名长时叠成一团）" \
    "$crowded.length === 0 && $outside.length === 0 && $names.length > 0"
  if [[ $size == 1440x900 ]]; then
    check "大树（$size）：三十六个分支各一根茎（防：根一多就只剩八根光杆，看不出长到哪个主题）" "$stems === 36"
  fi
  ab screenshot "$shots/知识库-最近更新-大树-$size.png" >/dev/null 2>&1
done

ab set viewport 1440 900 >/dev/null
open_updates recent '&kbrecent=0'
expect "一回都没有：说清什么会记在这里（防：空白一片）" "document.querySelector('.list-pane').textContent.includes('还没有更新记录')"
ab eval "document.querySelector('.list-pane .tb button[aria-label=在知识库中搜索]').click()" >/dev/null
expect "这一页空着，点放大镜照样打开底下的框（防：点了没反应）" \
  "!!$ask && document.activeElement === $ask && document.querySelector('.list-pane .tb').textContent.includes('最近更新')"

open_updates recent '&kbrecent=500'
expect "很长的一列：打开就有（防：等几百回一起要完）" "document.querySelectorAll('.kb-feed > li').length >= 100"
for step in 1 2 3 4; do
  ab eval "(() => { const s = document.querySelector('.kb-rc-side'); s.scrollTop = s.scrollHeight; })()" >/dev/null
  sleep 0.4
done
expect "滚到头接着要下一截（防：只看得到头两百回）" "document.querySelectorAll('.kb-feed > li').length > 200"

# himind 自己读收藏写的两回：没经过条目；一回来自拖进来的文件，写的那一页还没上树
open_updates recent '&kbstudy=1'
feed="[...document.querySelectorAll('.kb-feed > li')]"
expect "自己读的一条写了三页：写着是谁的哪条收藏，三页各写做了什么（防：没有条目就写成「AI 查证」、题目空着）" \
  "(() => { const [one] = $feed; return one?.querySelector('.kb-feed-from span:nth-child(2)').textContent === '周末烘豆'
    && one.querySelector('.kb-feed-tx').textContent === '我这一年冲咖啡的笔记' && one.querySelectorAll('ul button').length === 3
    && one.querySelector('ul button span span').textContent === '改了「水温」：94 度才不酸'; })() && $played"
ab eval "document.querySelectorAll('.kb-feed > li > .kb-feed-it')[1].click()" >/dev/null
expect "来自拖进来的文件、页还没上树：写着「文件」，树照样摆着、不引线到不相干的叶子（防：找不到那一页就出错）" \
  "(() => { const two = ${feed}[1]; return two.hasAttribute('data-on') && two.querySelector('.kb-feed-from span:nth-child(2)').textContent === '文件'
    && two.querySelector('ul button b').textContent === '搬家' && $names.length === 0 && $stems > 8; })() && $played"
ab screenshot "$shots/知识库-最近更新-自己读的.png" >/dev/null 2>&1
no_page_errors "知识库：最近更新很多和没有"
fi

if section 5 最近更新，主干都没有分支; then
# 主干都没有分支：点中的那个主题写在叶子上头，主干的名字站在它上面，别的主干的名字挨着自己的叶子
for size in 1440x900 1100x700; do
  ab set viewport ${size%x*} ${size#*x} >/dev/null
  open_updates recent '&kbtree=bare'
  expect "（没有分支的树，$size：摆好了）" "$stems === 14 && $played"
  check "没有分支的树（$size）：点中的主题和它的主干上下写着，谁也不压谁，不钻到右栏底下（防：主干的名字压在主题上，或者线从名字上穿过去）" \
    "(() => { const by = (at, text) => [...document.querySelectorAll('.kb-rc-tree ' + at)].find((el) => el.textContent === text)?.getBoundingClientRect();
       const topic = by('.kt-name', '手冲发酸怎么调'), trunk = by('.kt-trunk', '咖啡');
       return (!!topic && !!trunk && $crowded.length === 0 && $outside.length === 0 && $names.length === 1
         && trunk.bottom < topic.top && topic.top - trunk.bottom < 16 && Math.abs(trunk.left + trunk.width / 2 - topic.left - topic.width / 2) < 1)
         || JSON.stringify([$crowded, $outside, $names]); })()"
  ab screenshot "$shots/知识库-最近更新-没有分支-$size.png" >/dev/null 2>&1
done
no_page_errors "知识库：最近更新，主干都没有分支"
fi
