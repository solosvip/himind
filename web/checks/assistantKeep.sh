# 网页检查：点「存到知识库」，助手先说怎么看、接着聊，叫它写才写成一页（知识库第 42 张、助手第 18 张；browserCheck.sh 拼进来跑，自己开页）。
# 从哪几个入口交过去在 knowledgeSave.sh。这里：说看法、几句回话（1）；写成一页、接着改、整回撤掉（2）；
# 先不写、自己写一句、停下、没想成的重试（3）；那一页上记着的、又有几条相关的（4）。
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
}
# 按 L，等它说完
ask_keep() {
  ab eval "$S.hit('KeyL', 'l')" >/dev/null
  expect "（${1-说完了，给了几句回话}）" "!$P.busy() && $P.replies() !== ''"
}
picture() {
  ab wait --fn "!window.__shell.animating()" >/dev/null 2>&1 || true
  ab screenshot "$shots/$1.png" >/dev/null 2>&1
}

if section 1 先说怎么看; then
ab set viewport 1440 900 >/dev/null
open_keep
ab eval "$pace.hold('assistant'); $S.hit('KeyL', 'l')" >/dev/null
expect "先认图里的字，写着认到第几张（防：图里写的没看就说看法；等很久不知道在干什么）" "$P.doing() === '正在识别图片文字（2 / 3）' || $P.doing()"
check "在读的时候不摆回话" "$P.replies() === ''"
ab eval "$pace.release('assistant')" >/dev/null
expect "说完看法，底下列着能回的几句；知识库没动（防：还没商量就写进去了）" \
  "!$P.busy() && $P.told().includes('两边的豆子不一样') && $P.replies() === '写成一页,浅烘、深烘各用多少度,先不写' && !$P.topic() && $S.title() === '全部推文'
    || JSON.stringify([$P.told(), $P.replies()])"
picture 整理-看法
ab eval "$P.reply('浅烘、深烘各用多少度')" >/dev/null
expect "点一句就是回一句：接着答，回话换成新的，还是没写" \
  "$P.lines().length === 2 && !$P.busy() && $P.told().includes('94 度') && $P.replies() === '写成一页,先不写' && !$P.topic() || $P.replies()"
ab eval "document.querySelector('.ask-bar [aria-label=收起]').click()" >/dev/null
expect "（收起来了）" "!$P.bar().hasAttribute('data-open')"
ab eval "document.querySelector('.askbar-more').click()" >/dev/null
expect "收起来再展开：说过的、能回的都还在（防：看一眼原文回来，又要从头来）" "$P.lines().length === 2 && $P.replies() === '写成一页,先不写'"
for size in 1440x900 1100x700 900x700 520x400; do
  ab set viewport ${size%x*} ${size#*x} >/dev/null
  ab wait --fn "!window.__shell.animating()" >/dev/null 2>&1 || true
  # 列表、详情并成一栏时框自己收起来
  ab eval "$P.bar().hasAttribute('data-open') || document.querySelector('.askbar-more').click()" >/dev/null
  expect "$size：几句回话都露全、点得到，打字那一行还在（防：窗口小了没法回）" "$P.fits()"
  ab screenshot "$shots/整理-看法-${size%x*}.png" >/dev/null 2>&1
done
ab set viewport 1440 900 >/dev/null
no_page_errors "存到知识库：先说怎么看"
fi

if section 2 写成一页、接着改、撤回; then
ab set viewport 1440 900 >/dev/null
open_keep
ask_keep
ab eval "$pace.hold('assistant'); $P.reply('写成一页'); document.querySelector('.ask-replies button')?.click()" >/dev/null
expect "点「写成一页」：手快连点两下也只写一回，不弹出错（防：写出两页一样的）" "$P.lines().length === 2 && $P.busy() && $P.replies() === '' && !document.querySelector('.toast')"
ab eval "$pace.release('assistant')" >/dev/null
expect "写好了：停在那一页，页底下记着这一回回了什么（防：写好了要自己去树上找）" \
  "$P.topic() === '手冲发酸怎么调' && $P.turns().length === 1 && $P.noted('你回的') === '写成一页' && $P.noted('你写的') === null
    || JSON.stringify([$P.topic(), $P.noted('你回的'), $P.noted('你写的')])"
picture 整理-写好了
ab eval "$P.write('第二节删掉'); $P.enter()" >/dev/null
expect "接着说一句就是改这一页：人还在这一页上，又记一回，他自己写的话单独一行（防：又另写一页；他写的混在点的里面）" \
  "$P.last().state === 'done' && $P.last().answer.startsWith('改好了') && $P.topic() === '手冲发酸怎么调' && $P.turns().length === 2 && $P.noted('你写的') === '第二节删掉'
    || JSON.stringify([$P.last().answer, $P.turns().length, $P.noted('你写的')])"
ab eval "document.querySelector('.askbar-undo').click()" >/dev/null
expect "撤销：只退刚才那一回，头一回写的还在（防：改错一句，整页都没了）" "$P.turns().length === 1 && $P.noted('你写的') === null && $P.topic() === '手冲发酸怎么调'"
expect "撤过的不能再撤" "!document.querySelector('.askbar-undo')"
no_page_errors "存到知识库：写成一页、接着改、撤回"
fi

if section 3 先不写、说别的、停下、重试; then
ab set viewport 1440 900 >/dev/null
open_keep
ask_keep
ab eval "$P.reply('先不写')" >/dev/null
expect "「先不写」：知识库没动，不再列回话" "$P.last().state === 'done' && $P.replies() === '' && !$P.topic() && $S.title() === '全部推文' || JSON.stringify($P.last())"
ab eval "$P.write('写成一页吧'); $P.enter()" >/dev/null
expect "回头自己打一句，照样写得成（防：点过「先不写」就得从头再来）" "$P.topic() === '手冲发酸怎么调' && $P.noted('你写的') === '写成一页吧' || JSON.stringify($P.last())"
no_page_errors "存到知识库：先不写"

open_keep
ab eval "$pace.hold('assistant'); $S.hit('KeyL', 'l')" >/dev/null
expect "（在读了）" "$P.busy() && $P.lines().length === 1"
ab eval "$S.hit('KeyL', 'l')" >/dev/null
check "还在读，又按了一下 L：还是这一句，不弹出错（防：手快按两下，说「上一句还没有答完」）" "$P.lines().length === 1 && $P.busy() && !document.querySelector('.toast')"
ab eval "document.querySelector('.askbar-stop').click(); $pace.release('assistant')" >/dev/null
expect "停得下来，不列回话" "!$P.busy() && $P.last().state === 'stopped' && $P.replies() === ''"
ab eval "$P.F.assistant.outcome = { answer: '', state: 'failed', problem: '所选模型暂时无法使用' }; $S.hit('KeyL', 'l')" >/dev/null
again="[...document.querySelectorAll('.ask-talk button')].find((one) => one.textContent === '重试')"
expect "没想成：写着为什么，有「重试」" "!!$again && document.querySelector('.ask-talk').textContent.includes('所选模型暂时无法使用')"
ab eval "$again.click()" >/dev/null
expect "点重试：还是原来那一条，重新想一遍（防：重试成了拿「存到知识库」这几个字去问它）" \
  "$P.replies().startsWith('写成一页') && $P.F.assistant.kept.length === 3 && new Set($P.F.assistant.kept.map((one) => JSON.stringify(one))).size === 1
    || JSON.stringify($P.F.assistant.kept)"
no_page_errors "存到知识库：停下、重试"
fi

if section 4 那一页上记着的、又有几条相关的; then
ab set viewport 1440 900 >/dev/null
open_keep '&kbmore=2'
ask_keep
ab eval "$P.reply('写成一页')" >/dev/null
expect "（写好了，停在那一页）" "$P.topic() === '手冲发酸怎么调' && $P.turns().length === 1"
expect "题目下面写着从哪条收藏开始整理的，点了滚到那回的记录" \
  "!!document.querySelector('.tp-one-line') && [...document.querySelectorAll('.tp-art dt')].some((one) => one.textContent === '一起整理')"
ab eval "$P.turns()[0].querySelector('.tp-undo').click()" >/dev/null
expect "删掉这一回的记录：页上写好的不动（防：删个记录把内容也删了）" \
  "!$P.turns().length && $P.topic() === '手冲发酸怎么调' && document.querySelectorAll('.tp-say').length > 3"
expect "说一声删掉了" "document.querySelector('.toast')?.textContent.includes('已删除这次整理时的选择')"
ab eval "document.querySelector('.toast-action').click()" >/dev/null
expect "点「撤回」：记录又回来了（防：手滑点到删除，找不回来）" "$P.turns().length === 1"
no_page_errors "存到知识库：那一页上记着的"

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
expect "点「看看」：助手拿这几条、认着这一页来聊，回话是「补进去」（防：又另写一页一样的）" \
  "$P.replies().startsWith('补进去') && $P.F.assistant.kept.at(-1).items.length === 2 && /^n/.test($P.F.assistant.kept.at(-1).topic ?? '')
    || JSON.stringify([$P.replies(), $P.F.assistant.kept])"
no_page_errors "存到知识库：又有几条相关的"
fi
