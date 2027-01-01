# 网页检查：点「存到知识库」，助手想好了摆一屏、点好了一回写成几页（知识库第 42 张、助手第 18 张；browserCheck.sh 拼进来跑，自己开页）。
# 从哪几个入口交过去在 knowledgeSave.sh。这里：一屏里点一下变什么（1）；交出去、写好了去那一页、整回撤掉（2）；
# 不用写、先问一句、停下、没想成的重试（3）；那一页上记着的选择、又有几条相关的（4）。
# 接假外框（fakeKeep.ts），不管点的是哪一条，都当它讲手冲。每个 ✓ 后面写着它防什么问题。
shots=${HIMIND_KN_SHOTS:-$HIMIND_WEB_SHOTS}
mkdir -p $shots
P=window.__kp

# 开页，停在 X 的第一条上；$1 是页面地址里多带的参数
open_keep() {
  open_shell "?sources=all${1-}"
  ab eval "$(cat $here/assistantKeepHelpers.js)" >/dev/null
  ab eval "void (window.__fakeShell.ai.uses.assistant = 'm00000002'); $S.\$('.sb-nav [data-source=x]').click()" >/dev/null
  expect "（停在 X 上，第一条打开着）" "$S.title() === '全部推文' && !!$S.selected()"
  ab eval "window.__id = Number($S.selected().dataset.itemId); window.__labels = $P.labels()" >/dev/null
}
# 按 L，等它想好了摆出来
ask_keep() {
  ab eval "$S.hit('KeyL', 'l')" >/dev/null
  expect "（${1-想好了，一屏摆出来了}）" "!!$P.form() && !$P.busy() && !!$P.send()"
}
picture() {
  ab wait --fn "!window.__shell.animating()" >/dev/null 2>&1 || true
  ab screenshot "$shots/$1.png" >/dev/null 2>&1
}

if section 1 一屏里点几下; then
ab set viewport 1440 900 >/dev/null
open_keep
ask_keep
check "原因、分类助手先改好，标着；问他的那一件一样都没替他勾，只在推荐的后面写「推荐」（防：替他勾好了，没看就交出去）" \
  "$P.marked('为什么收') === '照着做' && $P.marked('分类') !== '' && $P.choices().join() === '早上那杯又酸又涩时，把它调回来荐,买壶以前，想清楚要不要能定温的,不用写'
    || JSON.stringify([$P.marked('为什么收'), $P.marked('分类'), $P.choices()])"
check "没点以前，下面摆的是照推荐写的那几样；说法相反的也列着，没有新内容的不勾" \
  "$P.items().join() === '✓浅烘豆子酸不是你的问题,✓水开了直接冲就行,手冲入门三步' && $P.pages() === '手冲发酸怎么调' && $P.gaps().length === 1 || JSON.stringify([$P.items(), $P.pages()])"
check "一样都没点：按钮写「按推荐写」（防：写着「写到知识树上」，不知道会照什么写）" "$P.text($P.send()) === '按推荐写'"
picture 整理-一屏
ab eval "$P.choose(1)" >/dev/null
expect "点了另一件：补哪几条、写成哪一页跟着换，按钮换成真写（防：点的是买壶，写出来的还是调味道）" \
  "$P.items().join() === '✓水开了直接冲就行' && $P.pages() === '水温多少合适' && $P.text($P.send()) === '写到知识树上' || JSON.stringify([$P.items(), $P.pages()])"
expect "框里写着点了几项" "$P.bar().textContent.includes('已选 1 项')"
ab eval "$P.choose(0)" >/dev/null
expect "两件都点上：写两页" "$P.pages() === '手冲发酸怎么调,水温多少合适' && $P.items().length === 3 || $P.pages()"
ab eval "$P.choose(2)" >/dev/null
expect "点「不用写」：别的都去掉，底下几块收起来，按钮写「不写」（防：说了不用写还照样写一页）" \
  "$P.choices().filter((one) => one.startsWith('✓')).join() === '✓不用写' && !$P.items().length && !$P.pages() && $P.text($P.send()) === '不写'
    || JSON.stringify($P.choices())"
ab eval "$P.choose(0)" >/dev/null
expect "又点回一件：「不用写」自己去掉" "$P.choices().filter((one) => one.startsWith('✓')).length === 1 && $P.pages() === '手冲发酸怎么调'"
ab eval "$P.tag('为什么收', '照着做'); $P.tag('为什么收', '好看'); $P.item(0)" >/dev/null
expect "原因点一下去掉、再点别的加上；补的几条也能去掉" "$P.marked('为什么收') === '好看' && $P.items()[0] === '浅烘豆子酸不是你的问题' || $P.marked('为什么收')"
ab eval "window.__was = $P.marked('分类'); $P.add('分类')" >/dev/null
expect "（别的分类列出来了）" "!!document.querySelector('.menu:not([data-leaving]) .menu-item')"
ab eval "window.__word = document.querySelector('.menu:not([data-leaving]) .menu-item .menu-name').textContent; $P.menu(window.__word)" >/dev/null
expect "分类在「＋」里挑，挑了就标上" "$P.marked('分类') === window.__was + ',' + window.__word || $P.marked('分类')"
ab eval "document.querySelector('.ask-bar [aria-label=收起]').click()" >/dev/null
expect "（收起来了）" "!$P.bar().hasAttribute('data-open')"
ab eval "document.querySelector('.askbar-more').click()" >/dev/null
expect "收起来再展开：点过的都还在（防：看一眼原文回来，白点了）" "$P.marked('为什么收') === '好看' && $P.choices()[0].startsWith('✓')"
for size in 1440x900 1100x700 900x700 520x400; do
  ab set viewport ${size%x*} ${size#*x} >/dev/null
  ab wait --fn "!window.__shell.animating()" >/dev/null 2>&1 || true
  # 列表、详情并成一栏时框自己收起来
  ab eval "$P.bar().hasAttribute('data-open') || document.querySelector('.askbar-more').click()" >/dev/null
  expect "$size：左右不用滚，字不压着「推荐」，交出去的按钮看得见、点得到（防：窗口小了交不出去）" "$P.fits()"
  ab screenshot "$shots/整理-一屏-${size%x*}.png" >/dev/null 2>&1
done
ab set viewport 1440 900 >/dev/null
no_page_errors "存到知识库：一屏里点几下"
fi

if section 2 交出去、写好、撤回; then
ab set viewport 1440 900 >/dev/null
open_keep
ask_keep
ab eval "$P.choose(0); $P.tag('为什么收', '好看'); $pace.hold('assistant'); $P.write('只要做法')" >/dev/null
expect "打了字，按钮还是交出去那颗（防：打了字变成问它一句，点过的没带上）" "$P.text($P.send()) === '写到知识树上'"
ab eval "$P.send().click(); $P.send()?.click(); $P.enter()" >/dev/null
expect "交出去：那一屏收成一句，写着选了什么、说了什么；连点几下也只交一回，不弹出错（防：手快点两下，写两页）" \
  "$P.lines().length === 2 && !$P.form() && document.querySelector('.ask-chosen')?.textContent.includes('早上那杯又酸又涩时，把它调回来') && !document.querySelector('.toast')
    && document.querySelector('.ask-talk').textContent.includes('只要做法')
    || JSON.stringify([$P.lines().length, document.querySelector('.ask-chosen')?.textContent])"
picture 整理-在写
ab eval "$pace.release('assistant')" >/dev/null
expect "写好了：停在那一页，页底下记着这一回点了什么、写了什么、没选哪件（防：写好了要自己去树上找）" \
  "$P.topic() === '手冲发酸怎么调' && $P.turns().length === 1 && $P.told('以后用在') === '早上那杯又酸又涩时，把它调回来' && $P.told('你写的') === '只要做法'
    && $P.told('没有选') === '买壶以前，想清楚要不要能定温的' || JSON.stringify([$P.topic(), $P.told('以后用在'), $P.told('你写的'), $P.told('没有选')])"
check "收藏的原因照他点的改好了（防：页写好了，原因还是老的）" "$P.labels() !== window.__labels"
picture 整理-写好了
ab eval "document.querySelector('.askbar-undo').click()" >/dev/null
expect "撤销：这一回整个退掉，页上的记录、收藏的原因和分类都退回去（防：页退了，原因还留着改过的）" \
  "$P.labels() === window.__labels && !$P.turns().length && $P.topic() === '手冲发酸怎么调' || $P.labels() + window.__labels"
expect "撤过的不能再撤" "!document.querySelector('.askbar-undo')"
no_page_errors "存到知识库：交出去、写好、撤回"

open_keep
ask_keep
ab eval "$P.choose(0); $P.choose(1)" >/dev/null
expect "（两件都点上了）" "$P.pages() === '手冲发酸怎么调,水温多少合适'"
ab eval "$P.input().focus(); $P.enter()" >/dev/null
expect "两件一起：一回写两页，答的那一句指着两页" "$P.last().state === 'done' && $P.last().refs.map((one) => one.title).join() === '手冲发酸怎么调,水温多少合适' || JSON.stringify($P.last())"
no_page_errors "存到知识库：一回写两页"
fi

if section 3 不用写、先问一句、停下、重试; then
ab set viewport 1440 900 >/dev/null
open_keep
ask_keep
ab eval "$P.write('这条是什么意思？')" >/dev/null
expect "打的是一句问话：回车是问它，不是交出去（防：只想问一句，它就写进去了）" "!$P.send() || $P.text($P.send()) !== '按推荐写'"
ab eval "$P.enter()" >/dev/null
expect "答完了，刚才那一屏还在，还能交" \
  "$P.lines().length === 2 && $P.last().state === 'done' && !!$P.form() && !!$P.send() || JSON.stringify($P.lines().map((one) => one.state))"
ab eval "$P.choose(2)" >/dev/null
expect "（按钮写「不写」）" "$P.text($P.send()) === '不写'"
ab eval "$P.input().focus(); $P.enter()" >/dev/null
expect "「不用写」交出去：只改原因和分类，知识库没动，直说没有写（防：不用写也写了一页）" \
  "$P.last().state === 'done' && $P.last().answer.startsWith('没有写进知识库') && !$P.last().refs.length && $S.title() === '全部推文' || JSON.stringify($P.last())"
no_page_errors "存到知识库：先问一句、不用写"

open_keep
ab eval "$pace.hold('assistant'); $S.hit('KeyL', 'l')" >/dev/null
expect "（在读了）" "$P.busy() && $P.lines().length === 1"
ab eval "$S.hit('KeyL', 'l')" >/dev/null
check "还在读，又按了一下 L：还是这一句，不弹出错（防：手快按两下，说「上一句还没有答完」）" "$P.lines().length === 1 && $P.busy() && !document.querySelector('.toast')"
ab eval "document.querySelector('.askbar-stop').click(); $pace.release('assistant')" >/dev/null
expect "停得下来，什么都没摆出来" "!$P.busy() && $P.last().state === 'stopped' && !$P.form()"
ab eval "$P.F.assistant.outcome = { answer: '', state: 'failed', problem: '所选模型暂时无法使用' }; $S.hit('KeyL', 'l')" >/dev/null
again="[...document.querySelectorAll('.ask-talk button')].find((one) => one.textContent === '重试')"
expect "没想成：写着为什么，有「重试」" "!!$again && document.querySelector('.ask-talk').textContent.includes('所选模型暂时无法使用')"
ab eval "$again.click()" >/dev/null
expect "点重试：还是原来那一条，重新想一遍（防：重试成了拿「存到知识库」这几个字去问它）" \
  "!!$P.form() && $P.F.assistant.kept.length === 3 && new Set($P.F.assistant.kept.map((one) => JSON.stringify(one))).size === 1
    || JSON.stringify($P.F.assistant.kept)"
no_page_errors "存到知识库：停下、重试"
fi

if section 4 那一页上记着的选择、又有几条相关的; then
ab set viewport 1440 900 >/dev/null
open_keep '&kbmore=2'
ask_keep
ab eval "$P.input().focus(); $P.enter()" >/dev/null
expect "照推荐写的：记着是哪一件、后面标「按推荐」（防：以后看不出是他点的还是没点）" \
  "$P.turns().length === 1 && $P.turns()[0].textContent.includes('以后用在按推荐') || $P.turns()[0]?.textContent"
expect "题目下面写着从哪条收藏开始整理的，点了滚到那回的选择" \
  "!!document.querySelector('.tp-one-line') && [...document.querySelectorAll('.tp-art dt')].some((one) => one.textContent === '一起整理')"
ab eval "$P.turns()[0].querySelector('.tp-undo').click()" >/dev/null
expect "删掉这一回的选择：只去掉记录，页上写好的不动（防：删个记录把内容也删了）" \
  "!$P.turns().length && $P.topic() === '手冲发酸怎么调' && document.querySelectorAll('.tp-say').length > 3"
expect "说一声删掉了" "document.querySelector('.toast')?.textContent.includes('已删除这次整理时的选择')"
ab eval "document.querySelector('.toast-action').click()" >/dev/null
expect "点「撤回」：记录又回来了（防：手滑点到删除，找不回来）" "$P.turns().length === 1"
no_page_errors "存到知识库：那一页上记着的选择"

open_keep '&kbmore=2'
ab eval "$S.\$('.sb-nav [data-kb]').click()" >/dev/null
expect "（知识树出来了）" "[...document.querySelectorAll('.kt-trunk')].some((one) => one.textContent === '咖啡')"
ab eval "[...document.querySelectorAll('.kt-trunk')].find((one) => one.textContent === '咖啡').click()" >/dev/null
expect "（走进一根主干）" "document.querySelectorAll('.kt-limb .kt-row').length > 3"
ab eval "document.querySelector('.kt-limb .kt-row:not([data-soft]):not(.kt-more)').click()" >/dev/null
more="[...document.querySelectorAll('.tp-art dd')].find((one) => one.textContent.startsWith('又有'))"
expect "一页上写着收藏里又有几条相关的（防：后来存的同一件事，这一页不知道）" "$more?.textContent === '又有 2 条，还没写进来看看' || $more?.textContent"
picture 整理-又有几条
ab eval "$more.querySelector('button').click()" >/dev/null
expect "点「看看」：助手拿这几条、认着这一页来整理，按钮写「补进这一页」（防：又另写一页一样的）" \
  "!!$P.form() && $P.F.assistant.kept.at(-1).items.length === 2 && /^n/.test($P.F.assistant.kept.at(-1).topic ?? '') || JSON.stringify($P.F.assistant.kept)"
ab eval "$P.choose(0)" >/dev/null
expect "（按钮写「补进这一页」）" "$P.text($P.send()) === '补进这一页' || $P.text($P.send())"
no_page_errors "存到知识库：又有几条相关的"
fi
