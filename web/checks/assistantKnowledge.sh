# 网页检查：助手改知识库的一处，窗口怎么走过去、画在原来的句子里（助手第 08 张；browserCheck.sh 拼进来跑，自己开页，用 open_shell 和 $S）。
# 点着一句说「这里写的不对」：旧的划掉、新的挨着写，旁边一张小卡；换着点、撤、再改（1），标注、去看原文、走开再来（2）；
# 一行一件事的页上换一截、收着的一节先打开、换标记、改名改简介（3）；一回改了好几处的列成一页，一处处点过去，一步步看着的先回整页（4）；窄窗口、改提示词（5）。
# 每个 ✓ 后面写着它防什么问题。
source $here/lib/knowledgePages.zsh
K=window.__kd
# 走进一个主题，备好小工具；$1 是哪一副，$2 是窗口多大
to_told() {
  to_kb "&prompts=12$1" assistantKnowledgeHelpers.js
  ab eval "$K.F.ai.uses.assistant = 'm00000002'" >/dev/null
  ab set viewport ${2%x*} ${2#*x} >/dev/null
  to_page .kt-trunk '.kt-limb .kt-row'
  to_page '.kt-limb .kt-row:not([data-soft]):not(.kt-more)' .tp-art
}
# 点着哪一句（$1 是空的就不点）说一句话
tell() {
  [[ -z $1 ]] || ab eval "$K.pick('$1')" >/dev/null
  ab eval "$K.say('$2')" >/dev/null
  ab eval "$K.send()" >/dev/null
}

if section 1 点着一句说不对; then
to_told '' 1650x964
ab eval "$K.pick('sk3m7qz0005')" >/dev/null
ab eval "$K.say('')" >/dev/null
expect "点着一句，框里照它给几句能说的" "$K.hints().startsWith('请核对这一句的原文') || $K.hints()"
tell '' 这里写的不对
expect "说的是点着的那一句，交过去写着是哪一页哪一句（防：不知道「这里」是哪里）" "$K.place().claim === 'sk3m7qz0005' && !!$K.place().topic || JSON.stringify($K.place())"
expect "改好了还在这一页：旧的划掉、新的挨着写，只画变了的那几个字（防：改了哪里要自己找）" "$K.was() === '两分半到三分钟' && $K.now() === '三分钟以内' && $K.still() || [$K.was(), $K.now()].join('→')"
check "旁边一张小卡：凭什么改的、谁说的、原话、哪条收藏" "$K.title() === '已按原文修改' && $K.card().querySelector('blockquote b').textContent === '效率研究室' \
  && $K.card().querySelector('blockquote p').textContent === '十五克粉，两百五十克水，两分半到三分钟' && $K.buttons() === '标注,撤销' || $K.card().textContent"
check "刚走过来只放小卡，同一句原话不列两遍" "!$K.proof()"
check "牵过去的线对着小卡题目的正中，差不到 1 像素" "$K.wired() <= 1 || $K.wired()"
check "底下的框从那颗圆往右展开，写着答了什么，后面是「撤销」；旁边「按存入顺序看」那一条不动（防：在主题页上答完什么都看不见）" "$K.told() === '已照原文改好。 撤销' \
  && Math.round($K.box($K.bar()).width) === 340 && $K.box($K.bar()).left > $K.box($S.\$('.tp-dock-bar')).right || $K.told()"
ab eval "$K.line().closest('.tp-say').click()" >/dev/null
expect "再点一下这一句：平常的依据列在小卡下面" "$K.proof() && $K.title() === '已按原文修改'"
ab eval "$K.pick('sk3m7qz0001')" >/dev/null
expect "点别的句子：旁边换成那一句的依据，小卡收起来，改过的几个字还画着" "!$K.card() && $K.proof() && $K.now() === '三分钟以内'"
ab eval "$K.pick('sk3m7qz0005')" >/dev/null
expect "点回来小卡又在，不再淡进来一遍" "!!$K.card() && !$S.\$('.tp[data-arriving]')"
ab eval "$K.press('撤销')" >/dev/null
expect "小卡上点「撤销」：正文真的退回原来的字，不再划着，小卡说恢复了，能再改一次（防：撤了卡片就没了，想再改要重说一遍）" "!$K.line() \
  && $K.says('sk3m7qz0005')[0].textContent.includes('两分半到三分钟滴完') && $K.title() === '已撤销，恢复为原来的写法' && $K.buttons() === '再改一次' || $K.title()"
expect "底下的框跟着写已撤销，那颗也没了" "$K.told() === '已撤销修改' || $K.told()"
ab eval "$K.press('再改一次')" >/dev/null
expect "再改一次：又划着、又写着新的" "$K.now() === '三分钟以内' && $K.buttons() === '标注,撤销' && $K.told().endsWith('撤销')"
ab eval "$S.\$('.askbar-undo').click()" >/dev/null
expect "底下的框里撤也一样" "!$K.line() && $K.buttons() === '再改一次'"
no_page_errors "助手改知识库：点着一句说不对"
fi

if section 2 标注和走开; then
to_told '' 1650x964
tell sk3m7qz0005 这里写的不对
expect "（改好一处）" "$K.now() === '三分钟以内'"
ab eval "$K.press('标注')" >/dev/null
expect "小卡上点「标注」：下面出来一格，光标在里面" "document.activeElement === $K.field()"
ab eval "$K.write('改成：四分钟以内滴完')" >/dev/null
expect "写好的收进底下的框，能直接发出去" "!$K.field() && $K.bar().textContent.includes('1 处标注')"
ab eval "$S.\$('.askbar-go').click()" >/dev/null
expect "就地重改那几个字，还停在原处，小卡下面写着照哪句标注改的（防：说一句不对又改到别处去）" "$K.now() === '四分钟以内' && $K.was() === '两分半到三分钟' && $K.redone().includes('改成：四分钟以内滴完') || $K.now()"
ab eval "$S.\$('.askbar-undo').click()" >/dev/null
expect "撤那一句：退回标注以前改好的样子，不是一直退到最早" "$K.now() === '三分钟以内' || $K.now()"
ab eval "window.__page = $K.topic(); $K.card().querySelector('.ed-said-from').click()" >/dev/null
expect "点小卡上那条收藏：去它自己的来源里打开它" "!$S.\$('.tp') && !!$S.\$('.detail-pane .detail-body')"
ab eval "$K.back()" >/dev/null
expect "退回来：还是那个主题，干干净净，不再划着（防：改过的地方一直花花绿绿）" "$K.topic() === window.__page && !$K.line() && !$S.\$('.ed-said') || $K.topic()"
check "改了的字留着" "$K.says('sk3m7qz0005')[0].textContent.includes('三分钟以内滴完')"
no_page_errors "助手改知识库：标注和走开"
fi

if section 3 一行一件事的页; then
to_told '&kbpage=rows' 1440x900
ab eval "$K.unfold()" >/dev/null
expect "（各节都打开了）" "$K.says('sr6w3ka0003').length > 0 && !$S.animating()"
tell sr6w3ka0001 这里写的不对
expect "只在后面添了半句的：前面照旧，只画添的那几个字" "$K.now() === '，低了还是酸' && $K.was() === null && $K.title() === '原文里还说了低了会怎样' || $K.now()"
tell sr6w3ka0003 这里写的不对
expect "一样的太少，整句换：旧的整句划掉，新的整句写在后面（防：划得一段一段的，读不成句）" "$K.was() === '88 度就够，再高发苦' && $K.now() === '深烘八十八度，再高就苦' || [$K.was(), $K.now()].join('→')"
check "上一回画的收掉了，页上只画着这一处" "$S.\$\$('.tp-redline').length === 1"
tell sr6w3ka0005 标为有争议
expect "换标记的：字没变就不画，小卡写着从哪样换成哪样" "!$K.line() && $K.card()?.textContent.includes('标记由「单一来源」改为「有争议」') || $K.card()?.textContent"
tell '' 改名
expect "改的是这一页自己：小卡写在题目下面，滚回顶上看得到" "$K.topic().endsWith('（重写）') && $K.title() === '已改名' && $K.box($K.card()).top > $K.box($S.\$('.tp-art h1')).bottom \
  && $K.box($K.card()).top > 70 && $K.box($K.card()).bottom < innerHeight || $K.title()"
ab eval "$K.press('撤销')" >/dev/null
expect "撤销：名字退回去" "!$K.topic().endsWith('（重写）') && $K.title() === '已撤销'"
no_page_errors "助手改知识库：一行一件事的页"
fi

if section 4 一回改好几处; then
to_told '&kbpage=rows' 1440x900
ab eval "window.__page = $K.topic()" >/dev/null
tell '' 这几处都看一下
expect "改了好几处的列成一页：题目上写着是哪一页，一行行不再重复（防：只跳到其中一处，别的不知道改了）" "$S.title() === '修改「' + window.__page + '」' && $K.rows().length === 5 \
  && $K.rows()[2] === '拿掉了「88 度就够，再高发苦」' && $K.rows()[4] === '已标星' || JSON.stringify($K.rows())"
ab eval "$K.open(0)" >/dev/null
expect "点一处：走到那一页那一句，收着的那一节自己打开，画着、放着小卡" "$K.topic() === window.__page && $K.now() === '，低了还是酸' && !!$K.card() && $K.line().checkVisibility() && $K.still()"
check "它在眼前（防：走过去停在页顶，还要自己往下找）" "$K.box($K.line()).top > 70 && $K.box($K.line()).bottom < innerHeight - 100"
check "同一节里拿掉的那句真的不在了" "!$K.says('sr6w3ka0003').length && $K.says('sr6w3ka0002').length > 0"
ab eval "$K.back()" >/dev/null
expect "（退回那一批）" "$K.rows().length === 5"
ab eval "$K.open(2)" >/dev/null
expect "拿掉的那一处点过去：小卡写着拿掉的是哪一句" "$K.title() === '已拿掉一句' && $K.card().textContent.includes('88 度就够，再高发苦') || $K.title()"
ab eval "$K.press('撤销')" >/dev/null
expect "撤销：小卡还在，能再改一次" "$K.title() === '已撤销' && $K.buttons() === '再改一次'"
ab eval "$K.unfold()" >/dev/null
expect "那一句回到原来的地方" "$K.says('sr6w3ka0003').length > 0"

# 一步步看着的时候说
ab eval "$K.step(1)" >/dev/null
expect "（正按存入顺序看着第 1 步）" "$K.stepping() === '1' || $K.stepping()"
tell '' 简介改一下
expect "先回到整页，再看改在哪（防：停在头一步，改过的字还没出来）" "$K.stepping() === '整页' && $K.title() === '已修改简介' || $K.stepping()"
no_page_errors "助手改知识库：一回改好几处"
fi

if section 5 窄窗口和提示词; then
to_told '' 760x800
tell sk3m7qz0005 这里写的不对
expect "一栏的时候：小卡摆在这一段下面，两边留得一样宽" "$K.now() === '三分钟以内' && $K.still() && $K.box($K.card()).top > $K.box($K.line()).bottom && $K.even() <= 1 || $K.even()"
check "右边展不开，框还是一颗圆，悬停说答了什么" "$K.box($K.bar()).width === $K.box($K.bar()).height && $S.\$('.askbar-grip').dataset.tip === '已照原文改好。'"
ab set viewport 1440 900 >/dev/null
ab eval "$K.prompts()" >/dev/null
expect "（开着一条提示词）" "!!$S.\$('.prompt-unfold')"
tell '' 改名
expect "改的是提示词的：题目当场换了" "$K.F.prompts.list.some((one) => one.title.endsWith('（改过）'))"
ab eval "$S.\$('.askbar-undo').click()" >/dev/null
expect "撤销：题目退回去" "!$K.F.prompts.list.some((one) => one.title.endsWith('（改过）'))"
no_page_errors "助手改知识库：窄窗口和提示词"
fi
