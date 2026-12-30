# 网页检查：「提示词」里文字那一类（browserCheck.sh 拼进来跑，提示词第 18 张；用 browserCheck.sh 的 open_shell、$S、$pace）：原文直接铺在页上，点一条在那一排下面展开。
# 1 铺：分组、长短挨着、排得齐、指着就能复制、点开、能改的照改、收起；2 走：去一组、换条、上万字的往下读、去原收藏再回来、收侧栏、变窄；
# 3 找和来的：搜到的那一句露在格子里、正在来的、当天刚存的、正开着的没有了、一篇里的不收成一格、空着的；4 各种宽、名字很长的。
# 编的十四条一轮（textSamples.ts，?texts=几条）。每个 ✓ 后面写着它防什么问题。
P=window.__pp
G=window.__fakeShell.prompts
texts_page() {
  open_shell "$1"
  ab eval "localStorage.removeItem('himind.prompts.notice'); \
    Object.assign(window.__fakeShell.ai.uses, { promptGather: 'm00000001', quickDecide: 'm00000001' }); \
    $(cat $here/promptWallHelpers.js $here/promptTextsHelpers.js)" >/dev/null
  expect "侧栏「提示词」点进去（检查自己的准备）" "$S.detail() === 'none' && !!$P.words() || ($P.go(), false)"
  ab eval "$P.kind('text')" >/dev/null
  expect "到了文字这一类（检查自己的准备）" "$P.still() && ($P.notes().length > 0 || !!$S.\$('.prompt-blank-note'))"
}
# 鼠标放过去，再动一下：头一下可能撞上页面还在动，不算指着
point() {
  local at=$(ab eval "$1")
  at=${at//\"/}
  ab mouse move ${=at} >/dev/null
  ab mouse move $(( ${at% *} + 3 )) ${at#* } >/dev/null
}
click_here() { ab mouse down >/dev/null; ab mouse up >/dev/null; }
# 点开第几条；$2 是它的题目
open_note() {
  ab eval "$P.tap($1)" >/dev/null
  expect "展开「$2」（检查自己的准备）" "$P.still() && $P.reading() === '$2' || $P.reading()"
}

if section 1 铺; then
ab set viewport 1440 900 >/dev/null
texts_page "?prompts=0&texts=30"
expect "照分类分组，每组写着几条，没有「最近」（防：一周里存的全挤在「最近」里，等于没分）" \
  "$P.shelves().join() === '写作10,翻译与阅读4,思考4,编程与设计4,其他8' && !$P.rail().includes('text/recent') || $P.shelves().join()"
expect "原文直接铺在页上，一排三条，左右顶到边，字不切掉半行（防：一屏只看得到一列题目，写的什么要一条条去指）" "$P.columns() === 3 || $P.columns()"
expect "一组里从高到低：长短差不多的挨着（防：一条六行、旁边一行，中间空出一大块）" "$P.falls('写作') === true && $P.falls('翻译与阅读') === true || $P.falls('翻译与阅读')"
expect "没露完的写着一共多少字，露完了的不写" "$P.sized() === true && $P.note(5).querySelector('.prompt-note-size').textContent === '1.1 万字' || $P.sized()"

point "$P.at(1)"
expect "指着一条：只有它露出「复制」" "$P.ready() === '外婆也会用的说明' || $P.ready()"
point "$P.atCopy(1)"; click_here
expect "点「复制」：一个字不差；只有它写着已复制，没展开（防：只想复制一下，墙却动了）" \
  "$P.copied() === $P.sample(1).text && $P.saying() === '外婆也会用的说明' && !$P.panel() || JSON.stringify([$P.saying(), String($P.copied()).slice(0, 40)])"

ab eval "window.__at = $P.box($P.note(1)).y" >/dev/null
point "$P.at(1)"; sleep 0.4; click_here
expect "点原文：在它那一排正下面展开全文；它自己留在原处，底下的让开（防：点一下，正看着的不见了）" \
  "$P.still() && $P.reading() === '外婆也会用的说明' && $P.parted($S.px('--prompt-note-row')) === true && $P.seen() && $P.box($P.note(1)).y === window.__at \
    || JSON.stringify([$P.reading(), $P.panel() && $P.parted($S.px('--prompt-note-row'))])"
expect "左边题目、它做什么、多少字，右边全文；题目和全文头一行的底线齐，「收起」和题目齐（防：几样东西看着一高一低）" \
  "$P.part('.prompt-reading-line').textContent === $P.sample(1).line && $P.part('.prompt-meta').textContent.startsWith('134 字') \
    && $P.level() === true && $P.apart() === true \
    || JSON.stringify([$P.part('.prompt-meta').textContent, $P.level(), $P.apart()])"
ab eval "$P.act('收起').click()" >/dev/null
expect "点「收起」：墙和原来一样" "$P.still() && !$P.panel() && $P.box($P.note(1)).y === window.__at && $P.columns() === 3 || $P.columns()"

open_note 0 把长信改短
ab eval "$P.act('填写 1 处').click()" >/dev/null
expect "「填写」：蓝底那一处整段选中" "String(getSelection()) === '[收信人]' || String(getSelection())"
ab keyboard type "房东" >/dev/null
ab eval "document.activeElement.blur(); $P.act('复制').click()" >/dev/null
expect "换好字再复制：是换好的，别的一字不差；上面那一格里也换了" \
  "$P.copied() === $P.sample(0).text.replace('[收信人]', '房东') && $P.peek($P.note(0)).textContent.includes('写给房东的一封信') || String($P.copied()).slice(0, 40)"
open_note 1 外婆也会用的说明
ab eval "$P.tap(0)" >/dev/null
expect "换一条再回来：换好的字还在（防：看一眼别的，填的白填了）" "$P.still() && $P.title() === '把长信改短' && $P.part('.prompt-text').textContent.includes('写给房东的一封信')"
ab eval "$P.act('清除填写').click()" >/dev/null
expect "「清除填写」：全变回去" "$P.reading() === '把长信改短' || $P.reading()"
ab eval "$P.tap(0)" >/dev/null
expect "再点一下它自己：收起" "$P.still() && !$P.panel()"
no_page_errors "提示词文字：铺"

texts_page "?prompts=0&texts=14"
expect "条数少的不分组，新的在前" "!$P.shelves().length && $P.titles()[0] === '把长信改短' && $P.columns() === 3 || JSON.stringify([$P.shelves(), $P.titles()[0]])"
open_note 3 只带一个包的清单
expect "代码那种：等宽的字，缩进照旧（防：挤成一段，没法照着改）" "$P.coded() === true && $P.level() === true || JSON.stringify([$P.coded(), $P.level()])"
no_page_errors "提示词文字：不分组"
fi

if section 2 走; then
ab set viewport 1440 900 >/dev/null
texts_page "?prompts=0&texts=30"
scope="$P.rail().find((one) => $P.row(one).textContent.startsWith('思考'))"
ab eval "$P.row($scope).click()" >/dev/null
expect "点侧栏的「思考」：滚到那一组，侧栏亮着它" "$P.still() && $P.arrived($scope) === true || $P.arrived($scope)"
ab eval "$P.row('text').click()" >/dev/null
expect "再点「文字」：回最上面" "$P.still() && $P.area().scrollTop === 0"

open_note 0 把长信改短
ab eval "window.__order = $P.titles().slice(0, 5)" >/dev/null
for key in ArrowRight KeyJ; do ab eval "$P.press('$key')" >/dev/null; done
expect "→、J：照页上看着的先后换到后两条（防：排法换了，按一下跳到别处）" "$P.still() && $P.reading() === window.__order[2] || $P.reading()"
for key in ArrowLeft KeyK; do ab eval "$P.press('$key')" >/dev/null; done
expect "←、K：换回来" "$P.still() && $P.reading() === '把长信改短' || $P.reading()"
ab eval "$P.press('ArrowDown')" >/dev/null
expect "↓ 不换条：留着滚页面（防：读着长的一条想往下看，却跳到了下一条）" "$P.still() && $P.reading() === '把长信改短' || $P.reading()"

open_note 5 小镇一百年
expect "一万多字的：写着多少字，全文整个摊开，不在小框里滚" \
  "$P.part('.prompt-meta').textContent.startsWith('1.1 万字') && $P.box($P.panel()).h > 4000 \
    && $P.part('.prompt-box').scrollHeight <= $P.part('.prompt-box').clientHeight + 1 \
    || JSON.stringify([$P.part('.prompt-meta').textContent, $P.box($P.panel()).h])"
ab eval "$P.area().scrollTop += 2000; window.__top = $P.area().scrollTop" >/dev/null
expect "往下读：题目、按钮、「收起」一直在眼前（防：读到底了，要复制得滚回最上面）" "$P.still() && $P.stuck() === true || $P.stuck()"
ab eval "$P.part('.prompt-from').click()" >/dev/null
expect "点作者：到原来那条收藏，开着它" "!$S.\$('.prompt-pane') && $S.detail() !== 'none'"
ab eval "$P.press('BracketLeft', { key: '[', metaKey: true })" >/dev/null
kept="$P.reading() === '小镇一百年' && $P.stuck() === true"
expect "「‹」回来：还读着它，读到哪还在哪（防：看一眼原文回来，得从头再找）" \
  "$P.still() && !!$P.panel() && $kept && Math.abs($P.area().scrollTop - window.__top) < 2 || JSON.stringify([$P.reading(), $P.area().scrollTop, window.__top])"
ab eval "$S.\$('[aria-label=\"隐藏侧栏\"]').click()" >/dev/null
expect "收起侧栏：还读着它，题目、按钮还在眼前" "$P.still() && $P.box($S.\$('.prompt-pane')).x === 0 && $kept && $P.apart() === true || JSON.stringify([$P.reading(), $P.apart()])"
ab set viewport 1100 700 >/dev/null
expect "窗口变小：也一样" "$P.still() && innerHeight === 700 && $kept && $P.apart() === true || JSON.stringify([$P.reading(), $P.apart()])"
ab press Escape >/dev/null
expect "Esc：收起，它那一格在眼前（防：读完收起来，页面停在不知道哪儿）" \
  "$P.still() && !$P.panel() && $P.box($P.note(5)).bottom > 70 && $P.box($P.note(5)).y < innerHeight || String($P.note(5) && $P.box($P.note(5)).y)"
no_page_errors "提示词文字：走"
fi

if section 3 找和来的; then
ab set viewport 1440 900 >/dev/null
texts_page "?prompts=0&texts=14"
ab eval "$P.seek('1967')" >/dev/null
expect "搜全文里的字：格子里露的就是搜到的那一句，标黄（防：搜出来一条，看不出为什么是它）" \
  "$P.still() && $P.titles().join() === '小镇一百年' && $P.marks($P.peek($P.note(5))) === '1967' && $P.columns() === 3 \
    || JSON.stringify([$P.titles(), $P.marks($P.note(5))])"
ab eval "$P.tap(5)" >/dev/null
expect "点开：自己滚到搜到的那一句（防：一万多字里自己找）" "$P.still() && $P.reading() === '小镇一百年' && $P.marks($P.panel()) === '1967' && $P.hitShown() === true || $P.hitShown()"
ab press Escape >/dev/null
expect "Esc 一回：收起它，还搜着" "$P.still() && !$P.panel() && $P.titles().length === 1"
ab eval "$P.seek('站不住')" >/dev/null
expect "只在「它做什么」那句里有的，也搜得到，那一句露在格子里" \
  "$P.still() && $P.titles().join() === '和十年后的自己吵一架' && $P.marks($P.peek($P.note(8))) === '站不住' || JSON.stringify([$P.titles(), $P.marks($P.note(8))])"
ab press Escape >/dev/null
expect "再按 Esc：放开搜的，又是十四条" "$P.still() && $P.words().endsWith('文字14') && $P.titles()[0] === '把长信改短' && !$P.marks($S.\$('.prompt-wall')) || $P.words()"

open_note 1 外婆也会用的说明
ab eval "window.__item = $P.plain(); $G.put(window.__item, { phase: 'finding' })" >/dev/null
expect "正在来的：在最前面占一格，写着走到哪了；开着的还是那条" \
  "$P.still() && $P.coming() === '正在找出提示词' && $P.notes()[0].dataset.coming === '' && $P.reading() === '外婆也会用的说明' || JSON.stringify([$P.coming(), $P.reading()])"
ab eval "$G.put(window.__item, { phase: 'done', made: 2 })" >/dev/null
expect "整理好了：那一格换成真的两条，开着的不变（防：正读着，字忽然换了）" \
  "$P.still() && !$P.coming() && $P.words().endsWith('文字16') && $P.reading() === '外婆也会用的说明' || JSON.stringify([$P.words(), $P.reading()])"
ab eval "$G.change([399999], (was) => was.filter((one) => one.id !== 399999))" >/dev/null
expect "开着的那条没有了：那块收起来，别的照排" "$P.still() && !$P.panel() && $P.words().endsWith('文字15') && $P.columns() === 3 || $P.columns()"

ab eval "$S.\$('.sb-nav [data-source=\"x\"]').click()" >/dev/null
expect "回收藏（检查自己的准备）" "$S.rows().some((one) => Number(one.dataset.itemId) === $P.plain())"
ab eval "$P.right($S.rows().find((one) => Number(one.dataset.itemId) === $P.plain()))" >/dev/null
expect "右键（检查自己的准备）" "$P.menu().some((one) => one.textContent.startsWith('整理提示词'))"
ab eval "$G.outcome = { phase: 'done', made: 2 }; $P.menu().find((one) => one.textContent.startsWith('整理提示词')).click()" >/dev/null
expect "右键整理完：提示条带「查看」" "$P.toast()?.textContent === '查看'"
ab eval "$P.toast().click()" >/dev/null
expect "点它：到文字这一类，展开着刚整理出来的头一条（防：整理完了，自己去翻在哪）" \
  "$P.still() && $P.reading() === $G.list[0].title && $G.list[0].item === $P.plain() && $P.seen() || $P.reading()"
no_page_errors "提示词文字：找和来的"

texts_page "?prompts=0&texts=30"
ab eval "$G.put($P.plain(), { phase: 'finding' })" >/dev/null
expect "分了组的，正在来的在最上面单开一组（防：没有「最近」了，来的那条不知道去哪找）" \
  "$P.still() && $P.shelves()[0] === '正在整理' && $P.shelves()[1] === '写作10' && $P.coming() === '正在找出提示词' || JSON.stringify([$P.shelves(), $P.coming()])"
ab eval "$G.stopped = '模型的额度已用完'; $G.put($P.plain(), { phase: 'done' }); $P.rename(12, { saved: new Date().toISOString() })" >/dev/null
expect "没额度了：上面滑进来一行说一声；当天刚存的，排在它那一组的最前面（防：刚存的一条，因为短，排到了最后）" \
  "$P.still() && $P.notice().includes('额度已用完') && $P.shelves()[0] === '写作10' && $P.titles()[0] === '会议只留三样' \
    || JSON.stringify([$P.shelves()[0], $P.titles().slice(0, 3), $P.notice()])"

texts_page "?prompts=0&texts=14&sets=24"
expect "一篇里给的二十四条，一条条摊着，不收成一格（防：二十几条收成一行，看不见里面写的什么）" \
  "$P.words().endsWith('文字38') && !$S.\$('.prompts-body [data-bundle]') && $P.columns() === 3 && $P.shelves().length > 1 \
    || JSON.stringify([$P.words(), $P.columns()])"

texts_page "?prompts=0"
expect "一条都没有：说一声，下面是一格格空着的样子" "$S.\$('.prompt-blank').textContent.includes('还没有文字提示词') && $S.\$\$('.prompt-blank-note').length === 9"
no_page_errors "提示词文字：空着的"
fi

if section 4 各种宽; then
ab set viewport 1440 900 >/dev/null
texts_page "?prompts=0&texts=30"
for size in "2082 1229 4" "1140 900 2" "760 900 1" "520 700 1"; do
  want=${size##* } wide=${size%% *}
  ab set viewport ${=size% *} >/dev/null
  expect "窗口宽 $wide：一排 $want 条，对得齐，字不切掉半行" \
    "$P.still() && innerWidth === $wide && $P.columns() === $want && $P.sized() === true || JSON.stringify([innerWidth, $P.columns(), $P.sized()])"
  open_note 0 把长信改短
  expect "窗口宽 $wide：展开的那块不伸出去，题目、按钮、全文谁也不压着谁" "$P.apart() === true && $P.level() === true || JSON.stringify([$P.apart(), $P.level()])"
  ab press Escape >/dev/null
  expect "收好了（检查自己的准备）" "$P.still() && !$P.panel()"
done
ab set viewport 1440 900 >/dev/null
ab eval "$P.rename(0, { title: '名字特别长的一条提示词'.repeat(6), author: '名字特别长的一个作者'.repeat(9) })" >/dev/null
expect "名字很长的：截成一行，不把原文挤下去" \
  "$P.still() && innerWidth === 1440 && $P.columns() === 3 && $P.box($P.note(0).querySelector('header')).h === $S.px('--prompt-note-top') || $P.columns()"
ab eval "$P.tap(0)" >/dev/null
expect "展开以后名字整个写出来，作者截住，都不出左边那一栏（防：压到右边的全文上）" \
  "$P.still() && $P.apart() === true && $P.part('.prompt-from').scrollWidth > $P.part('.prompt-from').clientWidth && $P.box($P.part('h2')).h > 60 || $P.apart()"
no_page_errors "提示词文字：各种宽"
fi
