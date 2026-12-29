# 网页检查：「提示词」里文字那一类（browserCheck.sh 拼进来跑，提示词第 04 张；用 browserCheck.sh 的 open_shell、$S、$pace）。
# 1 读：左边分组、指着哪条右边读哪条、从上指到下右边不跳、点了就复制、能改的照改；2 走：去一组、上下键、上万字的滚到底、去原收藏再回来、
# 上面多一行、收侧栏、变窄；3 找和来的：搜到的标黄、正在来的、正读的没有了、空着的；4 各种宽、名字很长的。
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
  expect "到了文字这一类（检查自己的准备）" "$P.still() && !!$S.\$('.prompt-read, .prompt-blank-desk')"
}
# 鼠标放过去，再动一下：头一下可能撞上页面还在动，不算指着
point() {
  local at=$(ab eval "$1")
  at=${at//\"/}
  ab mouse move ${=at} >/dev/null
  ab mouse move $(( ${at% *} + 3 )) ${at#* } >/dev/null
}
click_here() { ab mouse down >/dev/null; ab mouse up >/dev/null; }
# 从上到下指一遍
walk_down() {
  ab eval "window.__walk = null; void $P.walk().then((got) => (window.__walk = got))" >/dev/null
  expect "$1" "window.__walk === true || JSON.stringify(window.__walk)"
}

if section 1 读; then
ab set viewport 1440 900 >/dev/null
texts_page "?prompts=0&texts=30"
expect "左边一列题目照分类分组，每组写着几条" "$P.heads().join() === '最近6,写作7,翻译与阅读4,思考3,编程与设计3,其他7' || $P.heads().join()"
expect "右边读着头一条：大字说它做什么，下面写着多少字；头一个题目和大字的底线齐（防：两边字号不一样，看着一高一低）" \
  "$P.reading() === '把长信改短' && $P.part('.prompt-lead').textContent === $P.sample(0).line && $P.part('.prompt-meta').textContent.startsWith('139 字') \
    && $P.level() === true || JSON.stringify([$P.reading(), $P.part('.prompt-meta').textContent, $P.level()])"
point "$P.at(2)"
expect "指着第三条：右边换成它，左边只有它是黑的" "$P.reading() === '读书会的十个问题' || $P.reading()"
walk_down "从上到下指一遍：每条都读得到，出处、按钮、全文一动不动（防：每换一条按钮跳一下，点不准）"

ab eval "$P.read(1)" >/dev/null
expect "读着第二条（检查自己的准备）" "$P.reading() === '外婆也会用的说明' || $P.reading()"
ab eval "window.__passed = $P.slip($P.name(1))" >/dev/null; sleep 0.3
expect "斜着往右边走，擦过底下的题目：还读着原来那条（防：想去右边选几个字，一路上换了好几条）" \
  "window.__passed > 2 && $P.reading() === '外婆也会用的说明' || JSON.stringify([window.__passed, $P.reading()])"

point "$P.at(3)"; click_here
expect "点题目就复制，一个字不差；只有它写着已复制，右边的按钮也说一声（防：不知道复制的是哪条）" \
  "$P.copied() === $P.sample(3).text && $P.saying() === '只带一个包的清单' && $P.part('.prompt-copy').textContent === '已复制' \
    && $P.reading() === '只带一个包的清单' || JSON.stringify([$P.saying(), $P.reading()])"
expect "代码那种：等宽的字，缩进照旧（防：挤成一段，没法照着改）" "$P.coded() === true || $P.coded()"

ab eval "$P.read(0)" >/dev/null
expect "回到头一条（检查自己的准备）" "$P.reading() === '把长信改短' || $P.reading()"
ab eval "$P.tap('填写 1 处')" >/dev/null
expect "「填写」：蓝底那一处整段选中" "String(getSelection()) === '[收信人]' || String(getSelection())"
ab keyboard type "房东" >/dev/null
ab eval "document.activeElement.blur(); $P.name(0).click()" >/dev/null
expect "换好字再点题目：复制的是换好的，别的一字不差" "$P.copied() === $P.sample(0).text.replace('[收信人]', '房东') || $P.copied().slice(0, 40)"
ab eval "$P.read(1)" >/dev/null
expect "换到第二条（检查自己的准备）" "$P.reading() === '外婆也会用的说明' || $P.reading()"
ab eval "$P.read(0)" >/dev/null
expect "换一条再回来：换好的字还在（防：看一眼别的，填的白填了）" "$P.part('.prompt-text').textContent.includes('写给房东的一封信')"
ab eval "$P.tap('清除填写')" >/dev/null
expect "「清除填写」：全变回去" "$P.reading() === '把长信改短' || $P.reading()"
no_page_errors "提示词文字：读"
fi

if section 2 走; then
ab set viewport 1440 900 >/dev/null
texts_page "?prompts=0&texts=30"
ab eval "$P.row($P.scopeOf('写作')).click()" >/dev/null
expect "点侧栏的「写作」：滚到那一组，读它的头一条，侧栏亮着它" "$P.still() && $P.landed('写作') || $P.landed('写作')"
for key in ArrowDown KeyJ ArrowRight; do ab eval "$P.press('$key')" >/dev/null; done
expect "↓、J、→：往下换了三条" "$P.reading() === '小镇一百年（2）' || $P.reading()"
for key in ArrowUp KeyK ArrowLeft; do ab eval "$P.press('$key')" >/dev/null; done
expect "↑、K、←：换回来" "$P.reading() === '会议只留三样' || $P.reading()"
for n in {1..14}; do ab eval "$P.press('ArrowDown')" >/dev/null; done
expect "一路往下：正读的那条一直露着，Tab 只停在它上（防：读到哪了，左边看不见）" \
  "$P.reading() === '只用键盘走一遍' && $P.shown() === true && $P.names().filter((one) => one.tabIndex === 0).length === 1 \
    || JSON.stringify([$P.reading(), $P.shown()])"

ab eval "$P.area().scrollTop = 0" >/dev/null
expect "回到最上面（检查自己的准备）" "$P.still() && $P.area().scrollTop === 0"
point "$P.at(5)"
expect "一万多字的：写着多少字，右边一直长到窗口底" \
  "$P.reading() === '小镇一百年' && $P.part('.prompt-meta').textContent.startsWith('1.1 万字') && $P.tall() === true || JSON.stringify([$P.reading(), $P.tall()])"
expect "全文自己滚，滚到头不带着左边那一列（防：读到底再滚一下，左边跑了）" "$P.rolls() === true || $P.rolls()"
ab eval "$P.part('.prompt-box').scrollTop = 1e6" >/dev/null
expect "滚得到底，底下不再淡着（防：最后几行看不见）" \
  "$P.scrolled().text > 9000 && !('down' in $P.part('.prompt-box').dataset) && $P.box($P.part('.prompt-text')).bottom <= innerHeight - 20"
point "$P.at(0)"
expect "换一条短的（检查自己的准备）" "$P.reading() === '把长信改短' || $P.reading()"
expect "短的一条不拦着：鼠标停在它上面，滚的是左边那一列（防：停在右边滚不动）" "$P.rolls() === false || $P.rolls()"

ab eval "$P.area().scrollTop = 200" >/dev/null
expect "停稳了（检查自己的准备）" "$P.still() && $P.area().scrollTop === 200"
point "$P.at(5)"
expect "再读那条长的（检查自己的准备）" "$P.reading() === '小镇一百年' || $P.reading()"
ab eval "$P.part('.prompt-box').scrollTop = 3000; window.__eye = $P.eye()" >/dev/null
sleep 0.2
ab eval "$P.part('.prompt-from').click()" >/dev/null
expect "点作者：到原来那条收藏，开着它" "!$S.\$('.prompt-pane') && $S.detail() !== 'none'"
ab eval "$P.press('BracketLeft', { key: '[', metaKey: true })" >/dev/null
kept="$P.reading() === '小镇一百年' && $P.eye() === window.__eye && $P.tall() === true"
told="JSON.stringify([$P.reading(), $P.eye(), window.__eye, $P.tall(), $P.scrolled()])"
expect "「‹」回来：左边那一列、全文都在原处（防：看一眼原文回来，得从头再找）" \
  "$P.still() && !!$P.part('.prompt-box') && $kept && Math.abs($P.scrolled().text - 3000) < 2 || $told"
ab eval "$G.stopped = '模型的额度已用完'; $G.change([], (was) => was)" >/dev/null
expect "上面滑进来一行提示：眼前的不动，右边照旧长到窗口底" "$P.still() && $P.notice().includes('额度已用完') && $kept || $told"
ab eval "$S.\$('[aria-label=\"隐藏侧栏\"]').click()" >/dev/null
expect "收起侧栏：还读着它，眼前头一条还在原处" "$P.still() && $P.box($S.\$('.prompt-pane')).x === 0 && $kept || $told"
ab set viewport 1100 700 >/dev/null
expect "窗口变小：也一样" "$P.still() && innerHeight === 700 && $kept || $told"
ab eval "window.__first = Number($P.eye().split(' ')[0]); window.__stood = $P.stood(); $P.toLast(window.__first)" >/dev/null
expect "眼前头一条换到最后那一组：别的都在原处（防：整列跟着它跑到底下去）" \
  "$P.still() && $P.heads().at(-1) === '其他8' && $P.unmoved(window.__stood, window.__first) === true || JSON.stringify([$P.heads(), window.__stood, $P.stood()])"
no_page_errors "提示词文字：走"
fi

if section 3 找和来的; then
ab set viewport 1440 900 >/dev/null
texts_page "?prompts=0&texts=14"
expect "条数少的不分组，新的在前" "$P.heads().length === 0 && $P.names().length === 14 && $P.reading() === '把长信改短' || $P.reading()"
ab eval "$P.read(6)" >/dev/null
expect "没写它做什么的：大字写题目" "$P.part('.prompt-lead').textContent === '录音里的菜谱' || $P.part('.prompt-lead').textContent"
ab eval "$P.seek('小镇')" >/dev/null
expect "搜：题目、大字、全文里都标黄" \
  "$P.reading() === '小镇一百年' && $P.names().length === 1 && $P.marks('.prompt-name') === 1 && $P.marks('.prompt-lead') === 1 \
    && $P.marks('.prompt-box') > 0 || $P.reading()"
ab eval "$P.seek('1967')" >/dev/null
expect "全文里头一处搜到的，滚到框的正中（防：一万多字里自己找）" \
  "$P.marks('.prompt-lead') === 0 && $P.marks('.prompt-box') === 1 && $P.centered() === true || $P.centered()"
ab eval "$P.seek('站不住')" >/dev/null
expect "只在那句说明里有的，也搜得到" "$P.reading() === '和十年后的自己吵一架' && $P.names().length === 1 || $P.reading()"
ab press Escape >/dev/null
expect "Esc：放开搜的，又是十四条" "$P.names().length === 14 && $P.marks('.prompt-read') === 0 || String($P.names().length)"

ab eval "window.__item = $P.plain(); $G.put(window.__item, { phase: 'finding' })" >/dev/null
expect "正在来的：在最前面占一行，写着走到哪了；读着的还是那条" \
  "$P.still() && $S.\$('.prompt-names [data-row]').textContent === '正在找出提示词' && $P.names().length === 14 && $P.reading() === '把长信改短' \
    || $P.reading()"
ab eval "$G.put(window.__item, { phase: 'done', made: 2 })" >/dev/null
expect "整理好了：那一行换成真的两条；读着的不变（防：正读着，字忽然换了）" \
  "$P.still() && !$S.\$('.prompt-name[data-coming]') && $P.names().length === 16 && $P.reading() === '把长信改短' || $P.reading()"
ab eval "$G.change([400000], (was) => was.filter((one) => one.id !== 400000))" >/dev/null
expect "正读的那条没有了：读顶上来的那条" "$P.names().length === 15 && $P.reading() === '外婆也会用的说明' || $P.reading()"

ab eval "$S.\$('.sb-nav [data-source=\"x\"]').click()" >/dev/null
expect "回收藏（检查自己的准备）" "$S.rows().some((one) => Number(one.dataset.itemId) === $P.plain())"
ab eval "$P.right($S.rows().find((one) => Number(one.dataset.itemId) === $P.plain()))" >/dev/null
expect "右键（检查自己的准备）" "$P.menu().some((one) => one.textContent.startsWith('整理提示词'))"
ab eval "$G.outcome = { phase: 'done', made: 2 }; $P.menu().find((one) => one.textContent.startsWith('整理提示词')).click()" >/dev/null
expect "右键整理完：提示条带「查看」" "$P.toast()?.textContent === '查看'"
ab eval "$P.toast().click()" >/dev/null
expect "点它：到文字这一类，读刚整理出来的头一条（防：整理完了，自己去翻在哪）" \
  "$P.still() && $P.reading() === $G.list[0].title && $G.list[0].item === $P.plain() && $P.shown() === true || $P.reading()"

texts_page "?prompts=0"
expect "一条都没有：说一声，下面是这一类空着的样子" "$S.\$('.prompt-blank').textContent.includes('还没有文字提示词') && !!$S.\$('.prompt-blank-desk')"
no_page_errors "提示词文字：找和来的"
fi

if section 4 各种宽; then
ab set viewport 1440 900 >/dev/null
texts_page "?prompts=0&texts=30"
for size in "2082 1229" "1140 900" "760 900" "700 900" "520 700"; do
  ab set viewport ${=size} >/dev/null
  expect "窗口 ${size/ /×}：左右两栏，谁也不压着谁" "$P.still() && innerWidth === ${size% *} && $P.apart() === true || JSON.stringify([innerWidth, $P.apart()])"
  walk_down "窗口 ${size/ /×}：从上到下指一遍，右边一动不动（防：很窄时按钮折成两排，全文忽高忽低）"
  ab eval "$P.read(0)" >/dev/null
  expect "窗口 ${size/ /×}：头一个题目和大字的底线齐" "$P.reading() === '把长信改短' && $P.level() === true || JSON.stringify([$P.reading(), $P.level()])"
  expect "窗口 ${size/ /×}：「复制」的图标在，字和图标在按钮正中（防：写短了，图标跟着没了，左边空一块）" "$P.middle() === true || $P.middle()"
done
ab set viewport 1440 900 >/dev/null
ab eval "$P.rename(0, { author: '名字特别长的一个作者'.repeat(9) })" >/dev/null
expect "作者的名字很长：截住，后面的日期还在，还是一行（防：折成两行，把按钮推下去）" \
  "$P.still() && innerWidth === 1440 && $P.part('.prompt-from').scrollWidth > $P.part('.prompt-from').clientWidth && $P.part('.prompt-meta').offsetHeight < 24 \
    && $P.box($P.part('.prompt-meta').lastElementChild).right <= $P.box($S.\$('.prompt-read')).right + 1 || String($P.part('.prompt-meta').offsetHeight)"
no_page_errors "提示词文字：各种宽"
fi
