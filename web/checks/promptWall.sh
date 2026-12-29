# 网页检查：「提示词」那一页和图片那面墙（browserCheck.sh 拼进来跑，提示词第 02 张；用 browserCheck.sh 的 open_shell、$S、$pace）。
# 1 墙：从侧栏进去、排得齐、分组、指着抬起来、点名字复制；2 展开：在那一排下面分开、换一条、几张图、换字再复制、去原收藏再回来；
# 3 找：搜、只看标星、只看一个模型的、没找到；4 空着的、只有几条的、正在来的、整理不动了、后台没开；5 各种宽、收侧栏、一千条。
# 假后台记在内存里（fakePrompts.ts，?prompts=几条），字和图都是编的。每个 ✓ 后面写着它防什么问题。
ab set viewport 1440 900 >/dev/null
P=window.__pp
G=window.__fakeShell.prompts
# $1 网址后面带什么；$2 整理提示词选的模型，不写是选好了（自动归类的也选好了）：没选的，墙上面会滑进来一行，墙跟着往下挪，正要点的那张就点空了
prompts_page() {
  local model=${2:-"'m00000001'"}
  open_shell "$1"
  # 上回收起来的提示记在浏览器里：先清掉
  ab eval "localStorage.removeItem('himind.prompts.notice'); \
    Object.assign(window.__fakeShell.ai.uses, { promptGather: $model, quickDecide: 'm00000001' }); \
    $(cat $here/promptWallHelpers.js)" >/dev/null
  expect "侧栏「提示词」点进去（检查自己的准备）" "$S.detail() === 'none' && !!$P.words() || ($P.go(), false)"
}
# 鼠标放过去，再动一下：头一下可能撞上页面还在动，不算指着
point() {
  local at=$(ab eval "$1")
  at=${at//\"/}
  ab mouse move ${=at} >/dev/null
  ab mouse move $(( ${at% *} + 3 )) ${at#* } >/dev/null
}
click_here() { ab mouse down >/dev/null; ab mouse up >/dev/null; }

if section 1 墙; then
prompts_page "?prompts=60"
expect "侧栏里「提示词」紧跟着知识库；点进去就是整面墙" \
  "$S.\$('[data-kb]').nextElementSibling.matches('[data-prompts]') && $P.cells().length > 5 || String($P.cells().length)"
expect "每一排左右都顶到边、缝处处是 8、谁也不压着谁，图一点不变形（防：右边参差、缝有宽有窄）" "$P.still() && $P.neat()"
expect "平时墙上没有字" "$P.cells().every((one) => !one.querySelector('.prompt-foot') && $P.raised(one) === 0)"
expect "工具栏上的四个字后面写这一类几条，没存过的不写 0" "$P.words() === '图片60 视频 前端 文字' || $P.words()"
expect "最上面「最近」，再往下一个分类一组；侧栏照着列，只列正看着的这一类的（防：四类的分类全摊开）" \
  "$P.shelves()[0] === '最近6' && $P.rail().length === $P.shelves().length + 4 && $P.rail()[1] === 'image/recent' \
    || JSON.stringify([$P.shelves(), $P.rail()])"

ab eval "window.__one = $P.idOf($P.cells()[1])" >/dev/null
one="$P.cell(window.__one)"
point "$P.spot($one)"
expect "指着一张停一小会儿：画面往上抬 44，露出名字和复制，只有这一张动" \
  "$P.raised($one) === 44 && $P.lifted() === 1 && $one.querySelector('.prompt-foot').textContent === $P.of($one).title || String($P.raised($one))"
point "$P.spot($one, 'name')"
expect "指到名字那一行：再往上抬，露出提示词" \
  "$P.raised($one) > 80 && $one.querySelector('.prompt-words').textContent.length > 40 || String($P.raised($one))"
click_here
expect "点名字那一行：复制的是全文，一个字不差；那儿写着已复制，不展开" \
  "$P.copied() === $P.of($one).text && $one.querySelector('.prompt-copied').textContent.includes('已复制') && !$P.panel() \
    || String($P.copied()).slice(0, 80)"
ab mouse move 1300 8 >/dev/null
expect "鼠标移开：落回去" "$P.lifted() === 0"

ab eval "window.__to = $P.rail()[4]; $P.row(window.__to).click()" >/dev/null
expect "点侧栏的一个分类：滑到那一组，标题停在工具栏下面，这一行亮着，工具栏上写着组名（防：点了看不出到没到）" \
  "$P.still() && $P.arrived(window.__to)"
ab eval "$P.kind('image')" >/dev/null
expect "再点工具栏上的「图片」：回到最上面" "$P.still() && $P.area().scrollTop === 0 && $P.lit() === 'image'"

ab eval "$S.\$('.sb-nav [data-kb]').click()" >/dev/null
expect "去知识库（检查自己的准备）" "!$S.\$('.prompt-pane')"
ab eval "$P.press('Digit2', { metaKey: true })" >/dev/null
expect "⌘2 就是它" "!!$S.\$('.prompt-pane') && $P.cells().length > 5"
no_page_errors "提示词：墙"
fi

if section 2 展开; then
prompts_page "?prompts=60"
ab eval "window.__one = $P.idOf($P.cells()[2]); window.__top = $P.area().scrollTop" >/dev/null
one="$P.cell(window.__one)"
point "$P.spot($one)"
click_here
expect "点一张：就在它那一排下面分开一块，下面的让开，整块露在眼前（防：弹出一层盖住墙；展开在看不见的地方）" \
  "$P.still() && $P.parted() === true && $P.seen() && $P.title() === $P.of($one).title || JSON.stringify([$P.parted(), $P.panel() && $P.box($P.panel())])"
expect "展开着时别的退到后面" \
  "$P.cells().filter((each) => each !== $one && !each.matches(':hover')).every((each) => getComputedStyle(each).opacity < 0.5)"
ab press ArrowRight >/dev/null
expect "→：换到下一条，旧的合上、新的开在自己那一排下面，只剩一块" \
  "$P.still() && $P.parted() === true && $P.title() === $G.list.find((each) => each.id === window.__one - 1).title || String($P.title())"
ab press ArrowLeft >/dev/null
expect "←：换回来" "$P.still() && $P.parted() === true && $P.title() === $P.of($one).title"
ab eval "$P.press('KeyS')" >/dev/null
expect "S：给展开着的这条标星，后台也记下了" "!!$P.act('取消标星') && $P.of($one).starred === true"
ab press Escape >/dev/null
expect "Esc：合上，回到点开以前的地方" "$P.still() && !$S.\$('.prompt-unfold') && $P.area().scrollTop === window.__top || String($P.area().scrollTop)"
ab eval "$one.querySelector('[data-face]').focus()" >/dev/null
ab press Enter >/dev/null
expect "用键盘点开：光标直接在「复制提示词」上" "$P.still() && !!$P.panel() && document.activeElement === $P.act('复制提示词')"
ab press Escape >/dev/null
expect "再合上：光标回到那张图上（防：用键盘的人合上以后，不知道走到哪了）" \
  "$P.still() && !$S.\$('.prompt-unfold') && document.activeElement === $one.querySelector('[data-face]')"
# 第二下紧跟着来：真鼠标点两下，机器忙时隔得太久，就不算连着点了
ab eval "(async () => { const click = (el, detail) => el.dispatchEvent(new MouseEvent('click', { bubbles: true, detail }));
  click($one.querySelector('[data-face]'), 1); await new Promise((done) => setTimeout(done)); click($P.inside('.prompt-big'), 2); })()" >/dev/null
expect "连着点两下：照样展开着（防：第二下落在正飞过去的大图上，刚展开又收了回去）" \
  "$P.still() && $P.parted() === true && $P.title() === $P.of($one).title || String($P.title())"
ab eval "(async () => { window.__was = $P.copied(); await new Promise((done) => setTimeout(done, 350));
  $one.querySelector('.prompt-back').dispatchEvent(new MouseEvent('click', { bubbles: true, detail: 1 })); })()" >/dev/null
expect "点墙上它空出来的那一格：收起来，剪贴板没动（防：看着是空的，点一下不声不响把提示词复制走了）" \
  "$P.still() && !$S.\$('.prompt-unfold') && $P.copied() === window.__was"
# 后台正好整理完别的：点开的那一刻名单又来一遍，正滑着的要接着滑到
ab eval "$P.open($P.idOf($P.cells()[6])); $G.change([99950], (was) => was.map((each) => (each.id === 99950 ? { ...each, title: '改过的题目' } : each)))" >/dev/null
expect "点开的那一刻名单又来了一遍：那块照样滑到眼前（防：卡在窗口底边，只露一条）" "$P.still() && $P.parted() === true && $P.seen() || JSON.stringify($P.box($P.panel()))"
ab press Escape >/dev/null
# 墙往回滑着的时候，眼前是下面那些，头上几张还没画出来
expect "合上，墙滑回去停好（检查自己的准备）" "$P.still() && !$S.\$('.prompt-unfold')"

ab eval "window.__many = $P.find((each) => $P.images(each).length > 2); $P.open(window.__many)" >/dev/null
expect "一条里有几张图：大图下面一行小图" "$P.still() && $P.panel().querySelectorAll('.prompt-thumb').length === 3"
ab eval "window.__side = $P.box($P.inside('.prompt-side')).x; $P.act('第 3 张').click()" >/dev/null
expect "点第三张：换成它、照它自己的比例，字那一栏不动（防：换一张图，旁边的字跟着跳）" \
  "$P.still() && $P.showing($P.images($P.of($P.cell(window.__many)))[2]) && $P.box($P.inside('.prompt-side')).x === window.__side \
    || JSON.stringify([$P.box($P.inside('.prompt-big')), window.__side])"
ab press Escape >/dev/null
expect "合上（检查自己的准备）" "$P.still() && !$S.\$('.prompt-unfold')"
# 从拼图上切下来的一格：后面跟着整张拼图，只当出处
ab eval "window.__sheet = { ...$P.images($P.of($P.cell(window.__many)))[2], sheet: true };
  window.__own = $P.find((each) => each.id < 100000 && $P.images(each).length === 1 && !$P.alike(each.media[0], window.__sheet));
  $G.change([window.__own], (was) => was.map((each) => (each.id === window.__own ? { ...each, media: [each.media[0], window.__sheet] } : each)))" >/dev/null
own="$P.cell(window.__own)"
expect "从拼图上切下来的：鼠标在右半边，露的还是它自己那一格（防：翻出六张拼在一起的，看不出哪张是它的）" \
  "$P.toRight($own) > 0 && !$own.querySelector('.prompt-many') && $own.querySelector('.picture').hasAttribute('data-on')"
ab eval "$P.open(window.__own)" >/dev/null
expect "点开先看它自己那一格" "$P.still() && $P.showing($P.of($own).media[0]) || JSON.stringify($P.box($P.inside('.prompt-big')))"
ab eval "window.__facts = $P.inside('.prompt-meta').textContent; $P.act('整张拼图').click()" >/dev/null
expect "点「整张拼图」：换成整张，比例还写它自己那一格的（防：照着整张的比例去画）" \
  "$P.still() && $P.showing(window.__sheet) && $P.inside('.prompt-meta').textContent === window.__facts \
    || JSON.stringify([$P.box($P.inside('.prompt-big')), $P.inside('.prompt-meta').textContent, window.__facts])"

ab eval "$P.open(100000)" >/dev/null
expect "留给人换的地方标着，按钮写要填几处，同名的算一处" \
  "$P.still() && $P.slots() === '[PLANT],[ANIMAL],[PLANT]' && !!$P.act('填写 2 处') || $P.slots()"
ab eval "$P.act('填写').click()" >/dev/null
expect "点「填写」：光标到头一处、整段选中" "String(getSelection()) === '[PLANT]'"
ab keyboard type "青苔" >/dev/null
expect "打字就换掉，同名的一起变" "$P.slots() === '青苔,[ANIMAL],青苔' || $P.slots()"
ab press Tab >/dev/null
expect "Tab 到下一处" "String(getSelection()) === '[ANIMAL]'"
ab press Escape >/dev/null
expect "Esc 只收手，展开着的不收" "!!$P.panel() && !document.activeElement.matches('.prompt-slot')"
ab eval "$P.act('复制提示词').click()" >/dev/null
expect "复制出来的是换好的，别的一字不差" \
  "$P.copied() === $P.of($P.cell(100000)).text.replaceAll('[PLANT]', '青苔') && $P.inside('.prompt-copy').textContent.includes('已复制')"
ab eval "$P.act('清除填写').click()" >/dev/null
expect "「清除填写」：全变回去，这颗按钮也没了" "$P.slots() === '[PLANT],[ANIMAL],[PLANT]' && !$P.act('清除填写')"

ab eval "window.__at = $P.box($P.panel()).y; $P.inside('.prompt-from').click()" >/dev/null
expect "点作者：到原来那条收藏，开着它" "!$S.\$('.prompt-pane') && $S.detail() !== 'none'"
ab eval "$P.press('BracketLeft', { key: '[', metaKey: true })" >/dev/null
expect "「‹」回来：还在原处，那条还开着（防：看一眼原文回来，得从头再找）" \
  "$P.still() && $P.title() === '晨雾里的温室' && Math.abs($P.box($P.panel()).y - window.__at) < 1 \
    || JSON.stringify([$P.title(), $P.panel() && $P.box($P.panel()).y, window.__at])"
no_page_errors "提示词：展开"
fi

if section 3 找; then
prompts_page "?prompts=60"
ab eval "$P.press('KeyF', { metaKey: true })" >/dev/null
expect "⌘F：光标进这一页的搜索框" "!!document.activeElement?.closest('.prompt-find')"
ab eval "$P.seek('齿轮')" >/dev/null
expect "搜：留下有这个词的，不分组，「图片」后面写搜到几条" \
  "$P.still() && $P.having('齿轮') > 2 && $P.words() === '图片' + $P.having('齿轮') + ' 视频 前端 文字' && !$P.shelves().length \
    && $P.cells().length === $P.having('齿轮') || JSON.stringify([$P.cells().length, $P.having('齿轮'), $P.words()])"
expect "每张都抬起来，露出写着它的那两行或名字，标黄（防：搜到了，看不出哪儿对上）" \
  "$P.cells().every((one) => $P.raised(one) >= 44 && one.querySelector('mark')?.textContent === '齿轮')"
ab eval "$P.seek('没有这回事')" >/dev/null
expect "没搜到：说没有，词写在里面" "$P.empty().includes('没有包含「没有这回事」的图片提示词') || $P.empty()"
ab press Escape >/dev/null
expect "Esc：清掉搜的，回到整面墙，光标还在框里（和别处的搜索框一样）" \
  "$P.still() && $P.shelves().length > 3 && $S.\$('.prompt-find input').value === '' && !!document.activeElement.closest('.prompt-find')"
ab press Escape >/dev/null
expect "再 Esc：从搜索框出来" "!document.activeElement.closest('.prompt-find')"

ab eval "$P.tool('只看标星').click()" >/dev/null
expect "只看标星：只剩标过的" \
  "$P.still() && $P.cells().length === $G.list.filter((one) => one.starred).length && $P.cells().length > 2 || String($P.cells().length)"
ab eval "window.__n = $P.cells().length; window.__one = $P.idOf($P.cells()[1]); $P.open(window.__one)" >/dev/null
expect "展开一条（检查自己的准备）" "$P.still() && !!$P.act('取消标星')"
ab eval "$P.act('取消标星').click()" >/dev/null
expect "取消它的星：还留在原处（防：点错一下，当场没了，找不回来）" \
  "$P.still() && $P.cells().length === window.__n && !!$P.act('标星') && !!$P.cell(window.__one)"
ab eval "$P.tool('显示全部').click()" >/dev/null
expect "再点一下：全都回来，展开着的收起" "$P.still() && $P.shelves().length > 3 && !$P.panel()"

ab eval "$S.\$('.prompt-model button').click()" >/dev/null
expect "模型：列出现过的、各几条，用得多的在前" \
  "$P.menu()[0]?.textContent.startsWith('全部模型') && $P.menu()[1].textContent.startsWith('GPT Image 2') || $P.menu().map((one) => one.textContent).join()"
ab eval "$P.menu()[1].click()" >/dev/null
expect "挑一个：只剩写明是它的，按钮上写着它" \
  "$P.still() && $P.cells().every((one) => $P.of(one).model === 'GPT Image 2') && $S.\$('.prompt-model').textContent === 'GPT Image 2'"
ab eval "$P.kind('video')" >/dev/null
expect "换到视频：各类挑各类的，那边一条都没有就没有标星、模型两颗，搜索还在" \
  "!$S.\$('.prompt-model') && !$P.tool('只看标星') && !!$S.\$('.prompt-find') && $S.\$('.prompt-blank h2').textContent === '还没有视频提示词'"
no_page_errors "提示词：找"
fi

if section 4 空着和来的; then
prompts_page "?prompts=0"
expect "一条都没有：说怎么才会有，画着空画框；工具栏上没有用不上的按钮（防：空空一页，搜索框摆着没东西可搜）" \
  "$S.\$('.prompt-blank h2').textContent === '还没有图片提示词' && $S.\$\$('.prompt-blank-row i').length > 4 && !$S.\$('.prompt-find, .prompt-model') \
    && $P.words() === '图片 视频 前端 文字'"
prompts_page "?prompts=3" undefined
expect "只有三张：排成一行、不分组，不比平常的一排高（防：三张图撑成三面墙那么大）" \
  "$P.still() && $P.cells().length === 3 && !$P.shelves().length && $P.rail().length === 4 \
    && $P.cells().every((one) => $P.box(one).h < 480 && $P.box(one).y === $P.box($P.cells()[0]).y) || JSON.stringify($P.cells().map($P.box))"
expect "没选整理的模型：墙上面说一声，按钮去选" \
  "$P.notice().startsWith('未选择整理提示词的模型') && $P.notice().includes('选择模型') || $P.notice()"
ab eval "$S.\$('.prompt-notice [aria-label=\"不再提示\"]').click()" >/dev/null
expect "收起来：不再占地方" "$P.notice() === '' && $P.still()"

ab eval "window.__two = $P.cells().slice(1).map($P.idOf); $G.change(window.__two, (was) => was.map((one) => !window.__two.includes(one.id) ? one \
  : { ...one, media: [], slots: [], text: '雨夜的港口，浅景深，'.repeat(one.id === window.__two[0] ? 1 : 20) + '只留一盏灯 --ar 16:9' }))" >/dev/null
expect "没有配图的：字少的写得大、字多的写得小，都写得下，参数不折成两行（防：小字缩在上半张纸里，底下空一大片；行尾剩一个「--」）" \
  "$P.still() && $P.papers($P.cells().slice(1)) || JSON.stringify($P.cells().map($P.paper))"
ab eval "$P.open(window.__two[1])" >/dev/null
expect "点开它：字到下面那块里去了，纸空着；没几行的只排一栏（防：短短六行拆成两栏）" \
  "$P.still() && $P.parted() === true && $P.paper($P.cell(window.__two[1])).ink === 0 && $P.inside('.prompt-text').style.columnCount === '1' \
    || JSON.stringify([$P.paper($P.cell(window.__two[1])), $P.inside('.prompt-text')?.style.columnCount])"
ab press Escape >/dev/null
expect "收起来：字回到纸上，还是那么大" "$P.still() && !$S.\$('.prompt-unfold') && $P.papers($P.cells().slice(1))"
ab eval "window.__low = $P.idOf($P.cells()[0]); $G.change([window.__low], (was) => was.map((one) => (one.id !== window.__low ? one \
  : { ...one, slots: [], media: [{ ...one.media[0], width: 300, height: 400 }], text: '雨夜的港口，浅景深，'.repeat(66) })))" >/dev/null
expect "头一条换成小图、字比图长一点的（检查自己的准备）" "$P.still() && $P.of($P.cells()[0]).text.length === 660"
ab eval "$P.open(window.__low)" >/dev/null
expect "点开它：字撑到末一行全露着（防：末一行淡着，要滚一下才看得清）" \
  "$P.still() && $P.parted() === true && 'fits' in $P.inside('.prompt-box').dataset \
      && $P.box($P.inside('.prompt-side')).h > $P.box($P.inside('.prompt-big')).h \
    || JSON.stringify([$P.box($P.inside('.prompt-side')), $P.box($P.inside('.prompt-big')), { ...$P.inside('.prompt-box').dataset }])"

prompts_page "?prompts=3"
ab eval "window.__item = $P.pictured(); $G.put(window.__item, { phase: 'waiting' })" >/dev/null
expect "存进来一条、里面有提示词：最前面占一格，写着排着" "$P.still() && $P.coming() === '等待整理' && $P.cells().length === 3 || String($P.coming())"
ab eval "window.__places = $P.places()" >/dev/null
for step in "downloading 正在下载图片" "finding 正在找出提示词"; do
  ab eval "$G.put(window.__item, { phase: '${step% *}' })" >/dev/null
  expect "往下走一步，写着${step#* }；墙上别的一动不动（防：每走一步，整面墙跳一下）" \
    "$P.still() && $P.coming() === '${step#* }' && $P.places() === window.__places || JSON.stringify([$P.coming(), $P.places(), window.__places])"
done
ab eval "$G.put(window.__item, { phase: 'done', made: 2 })" >/dev/null
expect "整理好了：那一格换成真的两条" "$P.still() && $P.coming() === null && $P.cells().length === 5 && $P.words().startsWith('图片5')"
ab eval "$G.put(window.__item, { phase: 'finding' })" >/dev/null
expect "又来一条（检查自己的准备）" "$P.still() && $P.coming() === '正在找出提示词'"
ab eval "$G.put(window.__item, { phase: 'done', made: 0, none: '只讲了思路，没有给出全文' })" >/dev/null
expect "找完发现没有：那一格悄悄拿走，什么都不说（防：自己来的也弹一句「未找到」，用户没点过）" \
  "$P.still() && $P.coming() === null && $P.cells().length === 5 && $P.notice() === '' && !$S.\$('.toast:not([data-leaving])')"
ab eval "$G.put(window.__item, { phase: 'failed', problem: '模型的回复不符合要求' })" >/dev/null
expect "没成的：不占墙上的格子，墙上面说一声、能重试" \
  "$P.notice().startsWith('1 条收藏的提示词整理失败：模型的回复不符合要求') && $P.notice().includes('重试') && $P.cells().length === 5 || $P.notice()"
ab eval "window.__fakeShell.setOnline(false)" >/dev/null
expect "后台没开：说连不上，墙照旧摆着；那一行在工具栏下面、墙上面，谁也不压着谁" \
  "$P.still() && $P.notice().includes('无法连接后台') && $P.cells().length === 5 && $P.between('.prompt-kinds', '.app-offline', '.prompt-wall') || $P.notice()"
ab eval "window.__fakeShell.setOnline(true)" >/dev/null
expect "又开了：那一行自己没了" "!$S.\$('.app-offline')"

ab eval "delete window.__fakeShell.ai.uses.quickDecide; $G.change([], (was) => was)" >/dev/null
expect "没给「自动归类」选模型的：先还是说没成的那条" "$P.notice().includes('整理失败') || $P.notice()"
ab eval "$P.line('不再提示').click()" >/dev/null
expect "收起它：才说新收藏里的不会自己认出来（防：一直等它自己来，等不到）" \
  "$P.notice().startsWith('未选择自动归类的模型，新收藏中的提示词不会自动识别') || $P.notice()"
ab eval "$P.line('选择模型').click()" >/dev/null
expect "点「选择模型」：当场列出能用的" "$P.menu().some((one) => one.textContent.startsWith('Gemini 轻量')) || $P.menu().map((one) => one.textContent).join()"
ab eval "$P.menu().find((one) => one.textContent.startsWith('Gemini 轻量')).click()" >/dev/null
expect "先问一句，写着发什么、拿去还会识别提示词（防：收藏发给了谁、做什么用，用户不知道）" \
  "$S.\$('.confirm-title')?.textContent === '允许将收藏发送给「OpenRouter」？' && $S.\$('.confirm-detail').textContent.includes('识别提示词')"
ab eval "$P.answer('允许并使用')" >/dev/null
expect "选上了：这一行没了，前面收起的那条也不回来" \
  "$P.still() && window.__fakeShell.ai.uses.quickDecide === 'm00000001' && $P.notice() === '' || $P.notice()"

ab eval "$S.\$('.sb-nav [data-source=\"x\"]').click()" >/dev/null
expect "回收藏（检查自己的准备）" "$S.rows().length > 3"
ab eval "$pace.hold('prompts'); window.__row = Number($S.rows()[1].dataset.itemId); $P.right($S.rows()[1])" >/dev/null
expect "右键（检查自己的准备）" "$P.menu().some((one) => one.textContent.startsWith('整理提示词'))"
ab eval "$P.menu().find((one) => one.textContent.startsWith('整理提示词')).click(); $pace.release('prompts')" >/dev/null
expect "右键整理完：提示条带「查看」" "$P.toast()?.textContent === '查看'"
ab eval "$P.toast().click()" >/dev/null
expect "点它：到这一页，展开刚整理出来的头一条（防：整理完了，自己去翻在哪）" \
  "$P.still() && $P.title() === $G.list.find((one) => one.item === window.__row).title && $P.parted() === true || String($P.title())"
no_page_errors "提示词：空着和来的"
fi

if section 5 各种宽和很多条; then
prompts_page "?prompts=60"
for size in "2082 1229" "1000 760" "820 700" "700 700" "520 600"; do
  ab set viewport ${=size} >/dev/null
  expect "窗口 ${size/ /×}：照样排得齐，左右留的一样宽；四个字都在，和右边的按钮不叠着（防：窄一点，搜索框伸到窗口外面）" \
    "$P.still() && innerWidth === ${size% *} && $P.even() && $P.neat() && $P.barFits() === true \
      || JSON.stringify([$P.even(), $P.crooked(), $P.barFits()])"
done
ab eval "$P.open($P.idOf($P.cells()[0]))" >/dev/null
expect "很窄时图在上、字在下，都在窗口里" \
  "$P.still() && $P.box($P.inside('.prompt-side')).y >= $P.box($P.inside('.prompt-big')).bottom && $P.box($P.inside('.prompt-side')).right <= innerWidth"
ab press Escape >/dev/null
ab set viewport 1440 900 >/dev/null
expect "放大回来（检查自己的准备）" "$P.still() && innerWidth === 1440 && !$P.panel()"
ab eval "$S.\$('[aria-label=\"隐藏侧栏\"]').click()" >/dev/null
expect "收起侧栏：墙长过去，左右离窗口边一样宽" "$P.still() && $P.box($S.\$('.prompt-pane')).x === 0 && $P.even() && $P.neat()"

ab set viewport 2082 1229 >/dev/null
prompts_page "?prompts=3"
ab eval "window.__long = $P.idOf($P.cells()[0]); $G.change([window.__long], (was) => was.map((one) => (one.id !== window.__long ? one \
  : { ...one, media: [], slots: [], text: '雨夜的港口，浅景深，只留一盏灯。\\n'.repeat(90) })))" >/dev/null
expect "头一条换成没有配图的（检查自己的准备）" "$P.still() && !!$P.paper($P.cell(window.__long))"
ab eval "$P.open(window.__long)" >/dev/null
expect "没有配图、字又很长的：点开分几栏全露着，都在眼前（防：挤在左边一栏里滚，右边空着一大片）" \
  "$P.still() && $P.parted() === true && 'fits' in $P.inside('.prompt-box').dataset && $P.box($P.panel()).h > 720 && $P.seen() \
    || JSON.stringify([$P.panel() && $P.box($P.panel()), { ...$P.inside('.prompt-box')?.dataset }])"
ab set viewport 1440 900 >/dev/null

prompts_page "?prompts=1000"
expect "一千条：页面上只有看得见的那些（防：全画出来，滚起来卡）" "$P.cells().length > 5 && $P.cells().length < 90 || String($P.cells().length)"
ab eval "$P.area().scrollTop = $P.area().scrollHeight" >/dev/null
expect "滚到最底：最后一条画出来，还是只有那么些；侧栏亮着最后一组" \
  "$P.cells().some((one) => one.getAttribute('aria-posinset') === '1000') && $P.cells().length < 90 \
    && $P.lit() === $P.rail().filter((one) => one.startsWith('image/')).at(-1) || JSON.stringify([$P.cells().length, $P.lit()])"
no_page_errors "提示词：各种宽和很多条"
fi
