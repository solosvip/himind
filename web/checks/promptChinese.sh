# 网页检查：「提示词」里外文的看中文（browserCheck.sh 拼进来跑，提示词第 08 张；用 browserCheck.sh 的 open_shell、$S、$pace）。
# 1 换着看：当场翻、翻到几成，翻好了换过去；填的字、复制的、读到哪，都跟着看着的那份；右键也能换；
# 2 视频和文字：时间段照样对得上、点时间照样跳，画面不重来；翻着时去看别的，照旧翻完；
# 3 不顺的：没选模型、翻到一半断了；搜到的字只在中文里、废纸篓里、窗口窄。
# 编的英文样例都有写好的中文（chineseSamples.ts），假后台分三步翻完。每个 ✓ 后面写着它防什么问题。
P=window.__pp
G=window.__fakeShell.prompts
# $1 网址后面带什么；$2 看哪一类，不写是图片
faces_page() {
  open_shell "$1"
  ab eval "$S.holdToasts(); Object.assign(window.__fakeShell.ai.uses, { promptGather: 'm00000001', quickDecide: 'm00000001' }); \
    $(cat $here/promptWallHelpers.js $here/promptFilmsHelpers.js $here/promptEditsHelpers.js $here/promptChineseHelpers.js)" >/dev/null
  expect "侧栏「提示词」点进去（检查自己的准备）" "$S.detail() === 'none' && !!$P.words() || ($P.go(), false)"
  ab eval "$P.kind('${2-image}')" >/dev/null
  expect "到了这一类（检查自己的准备）" "$P.still() && ($P.cells().length > 0 || $S.\$\$('.prompt-note').length > 0)"
}
it=100000
# 展开着的收起来，等墙回到原处
fold() {
  ab press Escape >/dev/null
  expect "收好了（检查自己的准备）" "$P.still() && !$S.\$('.prompt-unfold')"
}

if section 1 换着看; then
ab set viewport 1440 900 >/dev/null
faces_page "?prompts=60"
ab eval "$P.open($P.find((one) => !one.foreign))" >/dev/null
expect "中文写的没有「原文｜中文」（防：中文的也让人翻一遍）" "$P.still() && !!$P.panel() && $P.shows() === '没有'"
ab eval "$P.open($it)" >/dev/null
expect "外文的能换着看，还没有中文的先看原文" "$P.still() && $P.title() === '晨雾里的温室' && $P.turned('原文', $P.one($it).text) === true || $P.shows()"

ab eval "$pace.hold('promptChinese'); window.__was = { row: $P.spots(), wall: $P.places() }; $P.face('中文')" >/dev/null
expect "点「中文」：还没有中文的当场翻，那颗写着正在翻译，全文先不动" \
  "$P.shows() === '正在翻译' && $P.written() === $P.one($it).text || $P.shows()"
ab eval "$pace.step('promptChinese')" >/dev/null
expect "翻到几成跟着写，旁边的按钮一动不动（防：一翻译，一排按钮跟着挪）" \
  "$P.shows() === '正在翻译35%' && $P.spots() === window.__was.row || JSON.stringify([$P.shows(), $P.spots(), window.__was.row])"
ab eval "$pace.release('promptChinese')" >/dev/null
expect "翻好了自己换过去，要填的几处也是中文的；墙上一张没挪（防：换一份字，整面墙跟着重排）" \
  "$P.one($it).chinese && $P.turned('中文', $P.one($it).chinese.text) === true && $P.slots() === '[植物],[动物],[植物]' && $P.still() \
    && $P.places() === window.__was.wall && $P.spots() === window.__was.row || JSON.stringify([$P.shows(), $P.slots()])"

ab eval "$P.act('填写').click()" >/dev/null
expect "「填写」选中的是中文里的那一处" "String(getSelection()) === '[植物]' || String(getSelection())"
ab keyboard type "青苔" >/dev/null
ab eval "document.activeElement.blur(); $P.copy()" >/dev/null
expect "复制的就是看着的这一份，填好的也在" "$P.copied() === $P.one($it).chinese.text.replaceAll('[植物]', '青苔') || $P.copied()?.slice(0, 40)"
ab eval "$P.face('原文')" >/dev/null
expect "换回原文：填的字还在同样的两处（防：看一眼原文，填的白填了）" \
  "!$S.\$('.prompt-turn') && $P.shows() === '原文' && $P.slots() === '青苔,[ANIMAL],青苔' || JSON.stringify([$P.shows(), $P.slots()])"
ab eval "$P.copy()" >/dev/null
expect "这回复制的是原文" "$P.copied() === $P.one($it).text.replaceAll('[PLANT]', '青苔') || $P.copied()?.slice(0, 40)"
ab eval "$P.act('清除填写').click(); $P.face('中文')" >/dev/null
expect "「清除填写」：两份都变回去" "$P.turned('中文', $P.one($it).chinese.text) === true && !$P.act('清除填写') || $P.slots()"

ab eval "$P.rolled(0.6); window.__top = $P.rolled(); $P.face('原文')" >/dev/null
expect "读到一半换：换过去还是读到的那儿（防：又从头看起）" \
  "$P.turned('原文', $P.one($it).text) === true && Math.abs($P.rolled() - 0.6) < 0.15 || $P.rolled()"
ab eval "$P.face('中文')" >/dev/null
expect "再换回来：停在原处，来回换多少次都不漂" "$P.turned('中文', $P.one($it).chinese.text) === true && Math.abs($P.rolled() - window.__top) < 0.02 || $P.rolled()"

ab eval "$P.rightOn($it)" >/dev/null
expect "右键也能换：看着中文的写「显示原文」" "$P.items()[1] === '显示原文' || $P.items().join()"
ab eval "$P.pick('显示原文')" >/dev/null
expect "换回原文" "$P.turned('原文', $P.one($it).text)"
ab eval "$P.rightOn($it)" >/dev/null
expect "有了中文的写「显示中文」，不再翻一遍" "$P.items()[1] === '显示中文' || $P.items().join()"
ab press Escape >/dev/null
fold
ab eval "window.__other = $P.find((one) => one.foreign && !one.chinese && one.id !== $it); $P.rightOn(window.__other)" >/dev/null
expect "还没有中文的写「翻译为中文」" "$P.items()[1] === '翻译为中文' || $P.items().join()"
ab eval "$P.pick('翻译为中文')" >/dev/null
expect "从右键翻：展开它，翻好了换过去（防：点了没动静，不知道翻没翻）" \
  "$P.still() && $P.title() === $P.one(window.__other).title && $P.turned('中文', $P.one(window.__other).chinese?.text) === true || $P.shows()"
fold
ab eval "window.__had = $P.list().find((one) => one.title === '会呼吸的山').id; $P.seek('会呼吸的山')" >/dev/null
expect "找到早就有中文的那条（检查自己的准备）" "$P.still() && !$P.panel() && $P.cells().length < 6 && !!$P.cell(window.__had) || $P.cells().length"
ab eval "$P.open(window.__had)" >/dev/null
expect "已经有中文的：点开先看到中文（防：每条都要自己点一下「中文」）" "$P.still() && $P.turned('中文', $P.one(window.__had).chinese.text) === true || $P.shows()"
ab eval "$P.copy()" >/dev/null
expect "复制的也是中文" "$P.copied() === $P.one(window.__had).chinese.text || $P.copied()?.slice(0, 40)"
no_page_errors "提示词中文：换着看"
fi

if section 2 视频和文字; then
ab set viewport 1440 900 >/dev/null
faces_page "?prompts=0&films=14&texts=14" video
ab eval "$P.playable()" >/dev/null
ab eval "$P.openFilm(3)" >/dev/null
expect "展开剪成十二段的那条，放起来了（检查自己的准备）" "$P.still() && $P.title() === '一百双手做一碗面' && $P.beats().length === 12 && $P.now()?.currentTime > 0.2"
ab eval "window.__film = $P.now(); window.__from = $P.now().currentTime; $P.face('中文')" >/dev/null
expect "换成中文：还是十二段，画面接着放，不重来（防：一换字，片子从头再放）" \
  "$P.turned('中文', $P.one(299997).chinese?.text) === true && $P.beats().length === 12 && $P.now() === window.__film && !window.__film.paused \
    && window.__film.currentTime > window.__from || JSON.stringify([$P.shows(), $P.beats().length, $P.now()?.currentTime])"
ab eval "$P.beats()[8].querySelector('.prompt-clock').click()" >/dev/null
expect "点中文里的时间：跳到那几秒，画面、胶片、亮着的字是同一处" "window.__film.currentTime >= 10 && $P.together() === true || $P.together()"
fold

ab eval "$P.kind('text')" >/dev/null
expect "到了文字那一类（检查自己的准备）" "$P.still() && !!$P.cell(399996)"
ab eval "$P.open(399996)" >/dev/null
expect "展开英文写的那条（检查自己的准备）" "$P.still() && $P.title() === '更新说明写成人话' && $P.shows() === '原文' || $P.shows()"
ab eval "$pace.hold('promptChinese'); $P.face('中文')" >/dev/null
expect "翻起来了（检查自己的准备）" "$P.shows() === '正在翻译' || $P.shows()"
ab eval "$P.press('ArrowRight')" >/dev/null
expect "去看下一条：它自己没在翻" "$P.still() && $P.title() === '小镇一百年' && !$P.shows().startsWith('正在') || $P.shows()"
ab eval "$pace.release('promptChinese')" >/dev/null
expect "离开了照旧翻完，墙上那一格当场换成中文（防：翻到一半走开，回来又得从头翻）" \
  "!!$P.one(399996).chinese && $P.peeked(399996) === $P.one(399996).chinese.text.slice(0, 8) || $P.peeked(399996)"
ab eval "$P.press('ArrowLeft')" >/dev/null
expect "回来就是中文" "$P.still() && $P.turned('中文', $P.one(399996).chinese.text)"

ab eval "window.__wall = $P.upper(); $P.face('原文')" >/dev/null
expect "换看原文：墙上那一格也是原文，它和上面的每一格都在原处（防：换一份字，这一条跑到别处去）" \
  "$P.turned('原文', $P.one(399996).text) === true && $P.still() && $P.peeked(399996) === $P.one(399996).text.slice(0, 8) \
    && $P.upper() === window.__wall || JSON.stringify([$P.peeked(399996), window.__wall, $P.upper()])"
ab eval "$P.lengthen(399996)" >/dev/null
expect "那条变得很长（检查自己的准备）" "$P.still() && $P.box($P.inside('.prompt-text')).h > 3000 || $P.box($P.inside('.prompt-text')).h"
ab eval "$P.area().scrollTop += (0.6 - $P.readTo()) * $P.box($P.inside('.prompt-text')).h; window.__read = $P.readTo(); $P.face('中文')" >/dev/null
expect "长的一条读到一半换：换过去还是读到的那儿（防：两份长短不一样，换一下不知道读到哪了）" \
  "$P.turned('中文', $P.one(399996).chinese.text) === true && $P.still() && window.__read > 0.4 \
    && Math.abs($P.readTo() - window.__read) < 0.1 || JSON.stringify([window.__read, $P.readTo()])"
no_page_errors "提示词中文：视频和文字"
fi

if section 3 不顺的; then
ab set viewport 1440 900 >/dev/null
faces_page "?prompts=60"
ab eval "window.__uses = window.__fakeShell.ai.uses; delete window.__uses.translate; $P.open($it)" >/dev/null
expect "展开外文的一条（检查自己的准备）" "$P.still() && $P.shows() === '原文' || $P.shows()"
ab eval "$P.face('中文')" >/dev/null
expect "没给翻译选模型：说清楚，带一颗去选；还看着原文" "$P.said().includes('未选择模型') && $P.offers() === '打开设置' && $P.shows() === '原文' || $P.said()"
ab eval "window.__uses.translate = 'm00000001'; $pace.hold('promptChinese'); $P.face('中文')" >/dev/null
expect "选好了再点就翻（检查自己的准备）" "$P.shows() === '正在翻译' || $P.shows()"
ab eval "$pace.step('promptChinese')" >/dev/null
expect "翻到三成多（检查自己的准备）" "$P.shows() === '正在翻译35%' || $P.shows()"
ab eval "$G.chinese.problem = '模型繁忙'; $pace.step('promptChinese')" >/dev/null
expect "翻到一半断了：说为什么、翻好的还在，那颗变回「原文｜中文」（防：一直转着）" \
  "$P.said() === '翻译中断：模型繁忙。已翻译的部分已保留' && $P.turned('原文', $P.one($it).text) === true || JSON.stringify([$P.said(), $P.shows()])"
ab eval "$G.chinese.problem = null; $pace.release('promptChinese'); $P.face('中文')" >/dev/null
expect "再点接着翻完" "$P.turned('中文', $P.one($it).chinese?.text)"
ab eval "$P.face('原文')" >/dev/null
expect "换回原文（检查自己的准备）" "$P.turned('原文', $P.one($it).text)"

ab eval "$P.seek('凝结')" >/dev/null
expect "搜中文里的字也搜得到（防：看着中文记住的词，搜不出来）" "$P.still() && $P.cells().length === 1 && !!$P.cell($it)"
ab eval "$P.open($it)" >/dev/null
expect "点开就是写着它的那一份，标黄" \
  "$P.turned('中文', $P.one($it).chinese.text) === true && $P.inside('.prompt-text mark')?.textContent === '凝结' || $P.shows()"
ab eval "$P.face('原文')" >/dev/null
expect "自己换回原文的，照他换的（防：点了没用，又跳回中文）" "$P.turned('原文', $P.one($it).text)"
ab eval "$P.face('中文')" >/dev/null
expect "换回中文（检查自己的准备）" "$P.turned('中文', $P.one($it).chinese.text)"
ab eval "$P.seek('greenhouse')" >/dev/null
expect "搜原文里的词（检查自己的准备）" "$P.still() && !$P.panel() && !!$P.cell($it)"
ab eval "$P.open($it)" >/dev/null
expect "搜的词只在原文里：露出来的是原文，标黄（防：搜到了，全文里却找不到这个词）" \
  "$P.turned('原文', $P.one($it).text) === true && /greenhouse/i.test($P.inside('.prompt-text mark')?.textContent) || $P.shows()"
ab eval "$P.seek('')" >/dev/null
expect "搜的清掉（检查自己的准备）" "$P.still() && $P.cells().length > 5"

ab set viewport 1140 760 >/dev/null
ab eval "$P.open($it)" >/dev/null
expect "窗口窄：按钮写短、排成一行" "$P.still() && !!$P.panel() && $P.oneRow() && $P.acts()[0].textContent.startsWith('复制') || $P.spots()"
ab eval "window.__top = $P.textTop(); $P.act('填写').click()" >/dev/null
ab keyboard type "苔" >/dev/null
expect "填起来多一颗「清除填写」：还是一行，全文不往下跳" \
  "!!$P.act('清除填写') && $P.oneRow() && $P.textTop() === window.__top || JSON.stringify([$P.spots(), $P.textTop(), window.__top])"
ab eval "document.activeElement.blur(); $P.act('清除填写').click()" >/dev/null
ab set viewport 1440 900 >/dev/null
fold

ab eval "window.__none = $P.find((one) => one.foreign && !one.chinese); $P.toBin([$P.one($it), $P.one(window.__none)]); $P.row('trash').click()" >/dev/null
expect "废纸篓里就这两条（检查自己的准备）" "$P.still() && $P.cells().length === 2 || $P.cells().length"
ab eval "$P.open($it)" >/dev/null
expect "翻过的在里面照样先看中文，能换着看" "$P.still() && $P.shows() === '中文' || $P.shows()"
ab eval "$P.face('原文')" >/dev/null
expect "换成原文" "$P.turned('原文', $P.one($it).text)"
ab eval "$P.open(window.__none)" >/dev/null
expect "没翻过的只看原文（防：扔掉的还花钱翻一遍）" "$P.still() && $P.title() === $P.one(window.__none).title && $P.shows() === '没有' || $P.shows()"
no_page_errors "提示词中文：不顺的"
fi
