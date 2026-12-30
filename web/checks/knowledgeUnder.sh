# 网页检查：知识库里放不下的几页、一个主题归在另一个下面（browserCheck.sh 拼进来跑，自己开页）。
# 开页带 ?kbloose=1，待归类里多两摞没上树的（一摞三页、一摞一页还没名字）和可能是同一样的一对（假后台 fakeLoose.ts）；带 ?kbunder=1，「手冲」下面的几个主题一个归在一个下面。
# 图顺手存一份（HIMIND_KN_SHOTS 指到哪就存哪）。每个 ✓ 后面写着它防什么问题。
shots=${HIMIND_KN_SHOTS:-$HIMIND_WEB_SHOTS}
mkdir -p $shots
source $here/lib/knowledgePages.zsh

# 两摞（人、位置待定）、一对
people=n0000000313 stall=n0000000315 pair='n0000000316+n0000000305'
wt() { print -r -- "document.querySelector('.kb-wt[data-row=\"$1\"]')"; }
said() { print -r -- "$(wt $1).textContent"; }
state() { print -r -- "$(wt $1).dataset.state"; }
press() { ab eval "[...$(wt $1).querySelectorAll('button')].find((b) => b.textContent === '$2').click()" >/dev/null; }
buttons() { print -r -- "[...$(wt $1).querySelectorAll('.kb-wt-acts .button')].map((one) => one.textContent).join()"; }
pages() { print -r -- "[...$(wt $1).querySelectorAll('[data-page] b')].map((one) => one.textContent).join()"; }
toast="[...document.querySelectorAll('.toast-message')].at(-1)?.textContent"
undo_toast() { ab eval "[...document.querySelectorAll('.toast button')].find((b) => b.textContent === '撤销').click()" >/dev/null; }
open_panel='.panel:not([data-leaving])'
choices="[...document.querySelectorAll('$open_panel .pick-name')].map((one) => one.textContent)"
# 工具栏那条路上写着的几层
steps="[...document.querySelectorAll('.tb-crumb [data-step]')].map((one) => one.textContent).join(' › ')"

open_waiting() {
  to_kb '&kbloose=1'
  to_page '[data-kb-row=waiting]' .kb-wt
}

if section 1 等着放的几页; then
open_waiting
expect "排在最前：没地方放的几摞、等着新主干的，再是可能是同一样的，后面才是老几样（防：混在一堆里，不知道先看哪个）" \
  "[...document.querySelectorAll('.kb-wt-group .kb-shelf')].map((one) => one.textContent).join() === '确认主干3,可能是同一样1,可以新建主题1,收藏还不够1'"
check "工具栏、左栏写的数是同一个（防：左栏写 3，点进来有 6 样）" \
  "document.querySelector('.list-pane .tb-count').textContent === '6' && document.querySelector('[data-kb-row=waiting] .nav-row-count').textContent === '6'"
check "一摞几页收到一片叶子上：写着该叫什么、为什么（防：同一类的几页一页一页地问）" \
  "$(pages $people) === '小林,老周,陈姨' && $(wt $people).querySelector('h3').textContent === '人' && $(said $people).includes('现有的主干、分支里没有「人」')
    && $(wt $people).querySelectorAll('.kb-wt-line').length === 3"
check "三种放法都摆着，主要的一颗是新增主干；还没名字的一摞只问放到哪（防：一片叶子没写字，不知道点了会怎样）" \
  "$(buttons $people) === '新增主干「人」,放到「咖啡」下面,放到别处' && $(wt $stall).querySelector('h3').textContent === '位置待定' && $(buttons $stall) === '选择位置'"
check "下面归着别的页的写着几页，没有的写几条收藏（防：以为只放走一页，其实带走两页）" \
  "$(said $people).includes('小林下面还有 1 页') && $(said $people).includes('老周2 条收藏')"
ab screenshot "$shots/知识库-待归类-几摞.png" >/dev/null 2>&1
press $people '新增主干「人」'
expect "新增主干：留在原处写着几页都放上去了，数跟着少（防：点完一闪没了，不知道去哪了）" \
  "$(state $people) === 'done' && $(said $people).includes('已新增主干「人」，4 页都放上去了') && document.querySelector('.list-pane .tb-count').textContent === '5'"
press $people 撤销
expect "撤销：三页都回来" "$(state $people) === 'open' && $(pages $people) === '小林,老周,陈姨'"
press $people '放到「咖啡」下面'
expect "放到最近的那一处" "$(said $people).includes('4 页都放到「咖啡」下面了')"
ab press Meta+z >/dev/null
expect "按 ⌘Z 也撤得了：那一摞回到没放的样子（防：树上撤了，这里还写着放好了）" "$(state $people) === 'open' && $toast === '已撤销：把 4 页放到「咖啡」下面'"
# 后面又是鼠标点的：不碰一下鼠标，页面当还在用键盘，办完一样就把焦点和页面挪过去
ab eval "document.body.dispatchEvent(new Event('pointerdown', { bubbles: true }))" >/dev/null
ab eval "$(wt $people).querySelector('[data-page=n0000000314] .row-button').click()" >/dev/null
expect "只拿走一页：分支、主题都能放（防：一摞里混进来一页，只能整摞一起放）" \
  "${choices}[0] === '咖啡' && ['冲煮', '手冲发酸怎么调'].every((one) => $choices.includes(one))"
ab eval "[...document.querySelectorAll('$open_panel .pick-row')].find((one) => one.textContent.startsWith('冲煮')).click()" >/dev/null
expect "它从这一摞里走了，提示写着放到哪" "$(pages $people) === '小林,陈姨' && $toast === '已把「老周」放到「冲煮」下面'"
undo_toast
expect "提示里撤销：又回到这一摞（防：放错了，要去树上找它在哪）" "$(pages $people) === '小林,老周,陈姨'"

check "可能是同一样的两页：写着凭什么、在树上的写着在哪（防：不点进去看不出凭什么）" \
  "$(pages $pair) === '咖啡豆的保质期,豆子放多久还能喝' && $(said $pair).includes('讲的都是豆子能放多久') && $(said $pair).includes('咖啡 › 豆子 · 2 条收藏')"
press $pair 合成一页
expect "合成一页：写着叫什么、原来的名字也留着" "$(said $pair).includes('已合成一页「豆子放多久还能喝」，「咖啡豆的保质期」记成它的另一个名字')"
press $pair 撤销
expect "（撤销了，又是两页）" "$(state $pair) === 'open'"
press $pair 不是同一样
expect "不是同一样：说清以后不再提（防：每次打开又问一遍）" "$(state $pair) === 'gone' && $(said $pair).includes('以后不再提')"

# 矮窗口里，靠下的按钮上挑放哪：名单开在按钮上面
ab set viewport 1440 640 >/dev/null
spot="[...$(wt $stall).querySelectorAll('button')].find((one) => one.textContent === '选择位置')"
gap="(() => { const list = document.querySelector('$open_panel')?.getBoundingClientRect();
  return list && Math.round($spot.getBoundingClientRect().top - list.bottom); })()"
expect "（窗口矮了，按钮在下半截）" "innerHeight === 640 && $spot.getBoundingClientRect().top > 400"
press $stall 选择位置
expect "名单开在按钮上面" "$gap === 6 && $choices.length > 9"
ab keyboard type 手冲发酸 >/dev/null
expect "打字筛掉几行：名单还在按钮上面，贴着它（防：一变矮就翻到按钮下面，正要点的那一行跑了）" "$gap === 6 && $choices.length < 4 || $gap + ' ' + $choices.length"
ab press Escape >/dev/null
ab set viewport 1440 900 >/dev/null
expect "（面板收了）" "!document.querySelector('$open_panel') && innerHeight === 900"
ab eval "$(wt $stall).querySelector('[data-page] button').click()" >/dev/null
expect "点页名：看那一页写了什么（防：只有一个名字，不知道该放哪）" "document.querySelector('.tp-art h1')?.textContent === '旧书摊' && !document.querySelector('.kb-walk')"
no_page_errors "知识库：等着放的几页"
fi

if section 2 拖到左栏; then
xy() {
  ab eval "(() => { const { left, top } = document.querySelector('$1').getBoundingClientRect();
    return [left + 60, top + 12].map(Math.round).join(' '); })()" | tr -d '"'
}
# 分支正在打开的时候位置还在变：等它停住再挪过去
to() {
  local was at=$(xy "$1")
  while was=$at; sleep 0.1; at=$(xy "$1"); [[ $at != $was ]]; do :; done
  ab mouse move ${=at} >/dev/null; sleep 0.1; ab mouse move ${=at} >/dev/null
}
lift() { to "[data-page=$1]"; ab mouse down >/dev/null; ab mouse move 640 420 >/dev/null; ab mouse move 600 440 >/dev/null; }
hover="document.querySelector('[data-drop-hover]')?.dataset.dropName"
open_waiting
lift n0000000314
expect "按住一页能拖：小卡片画在最外面，不被左栏盖住（防：拖到左栏上卡片少半截）" \
  "document.querySelector('.drag-token')?.parentElement === document.body && document.querySelector('.drag-card b').textContent === '老周'"
to '[data-drop-name=咖啡]'
expect "停在主干上，它下面的分支自己打开（防：想放到里面一层，得先松手去点开）" "$hover === '咖啡' && !!document.querySelector('.sb-kids[data-open] [data-drop-name=冲煮]')"
to '[data-drop-name=冲煮]'
expect "写着松手会放到哪" "$hover === '冲煮' && document.querySelector('.drag-label').textContent === '放到「冲煮」下面'"
ab screenshot "$shots/知识库-待归类-拖到左栏.png" >/dev/null 2>&1
ab mouse up >/dev/null
expect "松手：放好了，没有顺带点开哪一页" "$(pages $people) === '小林,陈姨' && $toast === '已把「老周」放到「冲煮」下面' && !document.querySelector('.drag-token, .tp-art')"
lift n0000000315
to '[data-drop-name=骑车]'
expect "（停在另一根主干上）" "$hover === '骑车'"
ab press Escape >/dev/null
expect "拖到一半按 Esc：什么都没变" "!document.querySelector('.drag-token') && $(state $stall) === 'open'"
ab mouse up >/dev/null
lift n0000000315
to '[data-drop-name=骑车]'
expect "（又停在那根主干上）" "$hover === '骑车'"
ab mouse up >/dev/null
expect "一摞只有一页的，拖它就是整摞放好，留在原处写着" "$(state $stall) === 'done' && $(said $stall).includes('已放到「骑车」下面')"
no_page_errors "知识库：拖到左栏"
fi

if section 3 一个归在另一个下面; then
to_kb '&kbunder=1'
to_page .kt-trunk '.kt-limb .kt-row'
row="[...document.querySelectorAll('.kt-limb .kt-row')].find((one) => one.querySelector('b').textContent === '手冲发酸怎么调')"
check "分支页：归在别人下面的不另列一行，写在上面那一页的下面，去掉重的字（防：五个名字差不多的主题排成五行）" \
  "[...$row.querySelectorAll('.kt-row-below > button')].map((one) => one.textContent).join() === '水温多少合适,浅烘怎么冲,几个例子'
    && ![...document.querySelectorAll('.kt-limb .kt-row b')].some((one) => one.textContent === '水温多少合适')"
check "多写了一行小名字，也不压着下一行；说不准的写着几句" \
  "(() => { const all = [...document.querySelectorAll('.kt-limb .kt-row')].map((one) => one.getBoundingClientRect()).sort((a, b) => a.top - b.top);
    const bad = all.slice(1).filter((one, i) => one.top < all[i].bottom - 1);
    return (bad.length === 0 && /说不准 \\d/.test(document.querySelector('.kt-limb').textContent)) || bad.length; })()"
ab screenshot "$shots/知识库-分支-归在下面的.png" >/dev/null 2>&1
# 每一行的题目都写全；归在下面的那几个，看得见的每个都整个看得见
narrow="(() => {
  const cut = [...document.querySelectorAll('.kt-limb .kt-row b')].filter((one) => one.scrollWidth > one.clientWidth);
  if (cut.length) return '截断了 ' + cut.map((one) => one.textContent).join('、');
  const line = $row.querySelector('.kt-row-below'), box = line.getBoundingClientRect();
  const names = [...line.children].map((one) => [one.textContent, one.getBoundingClientRect()]).filter(([, at]) => at.top < box.bottom - 1);
  const half = names.filter(([, at]) => at.right > box.right + 0.5 || at.bottom > box.bottom + 1);
  return half.length ? '露了半个 ' + half.map(([name]) => name).join('、') : names.map(([name]) => name).join(); })()"
for size in 760x900 520x800; do
  ab set viewport ${size%x*} ${size#*x} >/dev/null
  expect "窗口 ${size%x*} 宽：题目写全，下面的小名字照样写着（防：右边空着却截成「…」；看不出它底下还有几页）" "$narrow === '水温多少合适,浅烘怎么冲,几个例子' || $narrow"
  ab screenshot "$shots/知识库-分支-归在下面的-${size%x*}.png" >/dev/null 2>&1
done
# 再窄一点，一行写不下九个字
ab set viewport 700 900 >/dev/null
expect "窗口 700 宽：题目一行放不下的折成两行写全，不压着下一行（防：截成「…」，看不出讲的是什么）" "(() => {
  const titles = [...document.querySelectorAll('.kt-limb .kt-row:not(.kt-more) b')];
  const cut = titles.filter((one) => one.scrollWidth > one.clientWidth || one.scrollHeight > one.clientHeight + 1);
  const all = [...document.querySelectorAll('.kt-limb .kt-row')].map((one) => one.getBoundingClientRect()).sort((a, b) => a.top - b.top);
  const near = all.slice(1).filter((one, i) => one.top < all[i].bottom + 4);
  return (!cut.length && !near.length && titles.some((one) => one.clientHeight > 40)) || JSON.stringify([cut.map((one) => one.textContent), near.length]); })()"
ab screenshot "$shots/知识库-分支-归在下面的-700.png" >/dev/null 2>&1
ab set viewport 1440 900 >/dev/null
expect "（又是宽窗口）" "$row.getBoundingClientRect().left > 700"
ab eval "document.querySelector('.kt-limb .kt-scroll').style.width = '640px'" >/dev/null
expect "放不下的那个小名字整个不写，键盘也不去（防：按 Tab 停在看不见的一个上）" "[...$row.querySelectorAll('.kt-row-below > button')].map((one) => one.inert).join() === 'false,false,true'"
ab eval "document.querySelector('.kt-limb .kt-scroll').style.width = ''" >/dev/null
expect "拉宽了又写出来" "![...$row.querySelectorAll('.kt-row-below > button')].some((one) => one.inert)"
ab eval "[...$row.querySelectorAll('.kt-row-below > button')][1]
  .dispatchEvent(new MouseEvent('contextmenu', { bubbles: true, cancelable: true, clientX: 900, clientY: 300 }))" >/dev/null
ab wait --fn "!!document.querySelector('.menu:not([data-leaving]) [role^=menuitem]')" >/dev/null 2>&1 || true
ab eval "[...document.querySelectorAll('.menu:not([data-leaving]) [role^=menuitem]')].find((one) => one.textContent.includes('改名')).click()" >/dev/null
expect "小名字上点右键：出来的是它自己的菜单（防：改名改到上面那一页头上）" "document.querySelector('$open_panel .name-panel input')?.value.includes('浅烘怎么冲')"
ab press Escape >/dev/null
expect "（框收掉了）" "!document.querySelector('$open_panel')"
ab eval "[...$row.querySelectorAll('.kt-row-below > button')][0].click()" >/dev/null
expect "点小名字：直接进那一页，工具栏写着它归在谁下面（防：点了进的是上面那一页）" "$steps === '知识树 › 咖啡 › 冲煮 › 手冲 › 手冲发酸怎么调' && !document.querySelector('.kb-walk')"
ab eval "document.querySelector('.tp-facts .tp-links button').click()" >/dev/null
expect "「下面的页」再往里走一层" "$steps === '知识树 › 咖啡 › 冲煮 › 手冲 › 手冲发酸怎么调 › 水温多少合适' && !document.querySelector('.kb-walk')"
whole="[...document.querySelectorAll('.tb-crumb [data-step]')].every((one) => one.scrollWidth <= one.clientWidth)"
ab set viewport 760 800 >/dev/null
expect "窗口窄：前面几层收成一颗「…」，留下的每层都写全（防：每一段只剩一个字，认不出是哪儿）" "$steps === '手冲 › 手冲发酸怎么调 › 水温多少合适' && $whole"
ab eval "document.querySelector('.tb-crumb-more').click()" >/dev/null
expect "点「…」：从上到下列着收起来的几层" "[...document.querySelectorAll('.menu:not([data-leaving]) .menu-name')].map((one) => one.textContent).join() === '知识树,咖啡,冲煮'"
ab eval "[...document.querySelectorAll('.menu:not([data-leaving]) [role^=menuitem]')].find((one) => one.textContent === '冲煮').click()" >/dev/null
expect "点一层就去那一层" "$steps === '知识树 › 咖啡 › 冲煮' && !!document.querySelector('.kt-limb')"
ab set viewport 1440 900 >/dev/null
to_page '.kt-limb .kt-row' .tp-art
ab eval "document.querySelector('.tb-right [aria-label=更多]').click()" >/dev/null
expect "（菜单开了）" "[...document.querySelectorAll('.menu:not([data-leaving]) .menu-name')].some((one) => one.textContent === '移动到')"
ab eval "[...document.querySelectorAll('.menu:not([data-leaving]) [role^=menuitem]')].find((one) => one.textContent.includes('移动到')).click()" >/dev/null
expect "（下一层菜单开了）" "[...document.querySelectorAll('.menu:not([data-leaving]) .menu-name')].some((one) => one.textContent === '别的主题下面')"
ab eval "window.__name = document.querySelector('.tp-art h1').textContent;
  [...document.querySelectorAll('.menu:not([data-leaving]) [role^=menuitem]')].find((one) => one.textContent.includes('别的主题下面')).click()" >/dev/null
expect "主题页也能归到别的主题下面，不列它自己（防：只能放进分支；放到自己下面）" \
  "$choices.length > 20 && !$choices.includes(window.__name)"
ab eval "[...document.querySelectorAll('$open_panel .pick-row')].find((one) => one.textContent.startsWith('豆子放多久还能喝')).click()" >/dev/null
expect "放好了说一句，能撤回" "$toast === '已移动到「豆子放多久还能喝」下面' && [...document.querySelectorAll('.toast button')].some((one) => one.textContent === '撤回')"
no_page_errors "知识库：一个归在另一个下面"
fi
