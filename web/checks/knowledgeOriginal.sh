# 网页检查：从主题页点一条收藏，看它的原文哪句能信（browserCheck.sh 拼进来跑，自己开页）。四条编的收藏各管一种情形（fakeOriginals.ts）：
# 几句挨着的、一句套着一句的；很长、要收起几截的；带表、有一句在原文里找不到的；原文已经删掉的。
# 看画的线、叶子、旁边的理由对不对得上，点哪儿亮哪儿；去主题页、去那条收藏再回来还在不在原处；窄了怎么排。
# 图顺手存一份（HIMIND_KN_SHOTS 指到哪就存哪）。每个 ✓ 后面写着它防什么问题。
shots=${HIMIND_KN_SHOTS:-$HIMIND_WEB_SHOTS}
mkdir -p $shots
O=window.__original
source $here/lib/knowledgePages.zsh

# 走进主题页，点左边第 $1 条收藏；$2 是窗口多大，$3 是页面地址里多带的参数
to_original() {
  to_kb "${3-&kbpage=whole}" knowledgeOriginalHelpers.js
  ab set viewport ${2%x*} ${2#*x} >/dev/null
  to_page .kt-trunk '.kt-limb .kt-row'
  to_page '.kt-limb .kt-row:not([data-soft]):not(.kt-more)' '[data-src] button.tp-from'
  other $1
}
# 换看左边第 $1 条
other() {
  ab eval "window.__was = $O.q('.or-sheet'); $O.all('[data-src]:not([data-site]) button.tp-from')[$(($1 - 1))].click()" >/dev/null
  ab wait --fn "$O.q('.or-sheet') !== window.__was && !!$O.q('.or-sheet') && !document.querySelector('.kb-walk')" >/dev/null 2>&1 || true
}
drawn="查过的几句都画着线，说完的地方各长一片叶子；旁边一处一条理由，先后和原文一样，谁也不压着谁，线从那一句牵到它"

if section 1 哪句能信; then
to_original 1 1440x900
expect "点左边一条收藏，中间换成它的原文：题目是总评，下面一句一片叶子，写着哪天查证的（防：点了去别处，看不到哪句能信）" \
  "$O.q('.tp-art h1').textContent === '大意可信，水温那句别照搬' && $O.q('.tp-gist').textContent.startsWith('先磨细、一次只动一样')
   && $O.all('.tp-twig > *').map((one) => one.textContent).join() === '已证实 3,单一来源 1,有争议 1,观点 1,12月20日查证'"
expect "$drawn（防：叶子落到下一行，理由和句子对不上号）" "[$O.leaves(), $O.reasons()].find((one) => one !== true) ?? true"
check "挨着的两句各画各的（防：两句连成一根线，分不清哪句能信）" \
  "$O.said().join('｜') === '酸就先磨细一格｜冲一杯尝一杯｜一个人喝买小号，大的反而冲不匀｜小号冲满就是 240｜水开了直接冲，别等｜我的记录就三行：用了多少、怎么冲的、喝着怎么样' || $O.said().join('｜')"
check "来源、纸、理由左右不压、不出页面" "$O.crowded()"
check "左边正看着的那条亮着，别的不亮（防：看着看着不知道是哪条）" "$O.all('.tp-src li[data-on] span:not(.icon)').map((one) => one.textContent).join() === '工具箱阿木'"
ab screenshot "$shots/知识库-原文.png" >/dev/null 2>&1
check "点原文里的一句：字、叶子、理由、牵着的线一起亮，左边它查过的几处也亮（防：点了没反应，不知道凭什么这么说）" \
  "$O.tap(3).then((said) => { const left = $O.all('.tp-src li[data-site][data-on]').map((one) => one.textContent).join();
     return (said === '3,3,3,3' && left === '滤杯说明书,咖啡论坛,冲煮器具评测') || said + '；左边亮着' + left; })"
ab eval "$O.q('.or-note[data-note=\"3\"] .tp-from').click()" >/dev/null
check "点理由里查过的一处：浏览器里开的就是那一页，点着的还是这一句（防：开错一页；点一下链接，亮着的灭了）" \
  "(window.__fakeShell.sent.filter((one) => one.type === 'open').at(-1)?.url === 'https://example.org/dripper/guide' && $O.lit() === '3,3,3,3') || $O.lit()"
check "再点一下那一句：都收回去" "$O.tap(3).then((said) => said === '没有,没有,没有,没有' || said)"
check "点题目下面的一片叶子：滑到纸上那一句，亮着（防：点了停在原处，要自己找）" "$O.jump(4).then((said) => said === true ? $O.lit() === '4,4,4,4' || $O.lit() : said)"

# 去主题页看一眼再回来
ab eval "$O.tap(3).then(() => { const view = $O.q('.tp-scroll'); view.scrollTop = 160; window.__top = view.scrollTop; \
  $O.q('.or-note[data-note=\"3\"] header button').click(); })" >/dev/null
expect "点「写进…」：回到主题页，点着的就是那一句（防：回到页顶，要从头找写进了哪儿）" \
  "!$O.q('.or-sheet') && $O.all('.tp-art [data-on][data-claim]').some((one) => one.textContent.includes('240 毫升'))
   && $O.q('.tp-proof header b')?.textContent === '已证实'"
ab eval "$O.q('.list-pane .tb button[aria-label^=返回]').click()" >/dev/null
expect "按「返回」：回到这条原文，还停在刚才滚到的地方，点着的那句还亮着（防：看一眼回来要从头找）" \
  "!!$O.q('.or-sheet') && Math.abs($O.q('.tp-scroll').scrollTop - window.__top) < 2 && $O.lit() === '3,3,3,3'"
ab eval "$O.q('.or-up').click()" >/dev/null
expect "点题目上面的主题名：回到主题页" "!$O.q('.or-sheet') && $O.all('.tp-say').length > 1"
other 1
ab eval "[...$O.all('.or-sheet > header button')].at(-1).click()" >/dev/null
expect "点「打开原文」：去那条收藏，打开它（防：看得到原文，去不了那一条）" "!$O.q('.tp') && !!$O.q('.list-pane [data-item-id][data-selected]')"
no_page_errors "知识库：看一条收藏的原文"
fi

if section 2 套着的、很长的、带表的、删掉的; then
# 平常那一副里，头一条有一句套在另一句里面
to_original 1 1440x900 ''
expect "一句套在另一句里：外面那句从头画到尾，里面那句画自己的线，各有各的叶子和理由（防：外面的断成两句，里面的没有叶子）" \
  "($O.said()[1] === '一次只拧一格，冲一杯尝一杯，两样一起改你就不知道是谁起的作用' && $O.said()[2] === '冲一杯尝一杯' && $O.leaves() === true && $O.reasons() === true)
   || $O.said().join('｜') + $O.leaves() + $O.reasons()"
check "点里面那句，亮的是它；点外面那句，整句都亮（防：点里面亮了外面，点外面缺中间一截）" \
  "$O.tap(2).then(async (inner) => { const outer = await $O.tap(1); return (inner === '2 1,2,2,2' && outer === '1、2 1,1,1,1') || inner + '；' + outer; })"

to_original 2 1440x900
expect "很长的文字稿：查过的话前后留着，中间写明略去多少字；$drawn（防：两万字从头翻到尾；收起来以后线牵错地方）" \
  "($O.gaps() === '略去 446 字,略去 240 字,略去 543 字' && $O.said().length === 8 && $O.leaves() === true && $O.reasons() === true)
   || $O.gaps() + $O.leaves() + $O.reasons()"
check "长表收起的是中间几行，上下还是一张表（防：一张表断成两张，栏宽对不上）" "$O.all('.or-table').length === 1 && !!$O.q('.or-table .or-gap')"
ab screenshot "$shots/知识库-原文-很长.png" >/dev/null 2>&1
check "点开表里收起的几行：露出来的和写着的字数一样" "$O.unfold(1).then((said) => (said === true && $O.all('.or-tr').length === 13) || said + ' ' + $O.all('.or-tr').length + ' 行')"
check "点开一截闲话：露出来的字数对得上，后面的理由跟着挪下去（防：理由留在原处，和句子错开一屏）" \
  "$O.unfold(0).then((said) => [said, $O.leaves(), $O.reasons()].find((one) => one !== true) ?? true)"

other 3
expect "表里的几格也画得上线、牵得到理由；原文里找不到的那一句放在最后、说明白（防：找不到的悄悄不见了，以为全核对过）" \
  "($O.said().join('｜') === '自己喝用小号｜小号 240 毫升封顶｜中号 480 毫升｜大号能到 720｜两分钟就滴完的，磨细一点再来｜闷一分钟'
     && $O.leaves() === true && $O.reasons() === true && $O.q('.or-missing').textContent === '原文中找不到此句'
     && [$O.q('.or-missing').closest('.or-block'), $O.q('.or-sheet > :last-child')].every((one) => one.contains($O.bits(5)[0])))
   || $O.said().join('｜') + $O.leaves() + $O.reasons()"
check "没写总评的：题目用这一条的标题，不空着" "$O.q('.tp-art h1').textContent.length > 4 && $O.q('.tp-gist').textContent.length > 4"

other 4
expect "原文已经删掉：说一声，当时存进来的原话还列着、带着理由，没有「打开原文」（防：点开一片空白；点了去不了）" \
  "($O.q('.or-gone').textContent === '原文已删，以下是存入知识库时的原话。' && $O.said().length === 2
     && $O.leaves() === true && $O.reasons() === true && $O.all('.or-sheet > header button').length === 0)
   || $O.said().join('｜') + $O.leaves() + $O.reasons()"
no_page_errors "知识库：几种不一样的原文"
fi

if section 3 看原文，窗口窄了; then
for size in 1000x800 760x900 520x400; do
  to_original 1 $size
  expect "看原文（$size）：左右不压、不出页面，叶子还跟着自己那句（防：窗口一窄叠在一起）" "[$O.crowded(), $O.leaves()].find((one) => one !== true) ?? true"
  ab screenshot "$shots/知识库-原文-$size.png" >/dev/null 2>&1
done
check "只剩一栏：每条理由紧跟在自己那一段下面（防：理由全堆在最后，对不上是哪一句）" "$O.all('.or-sheet .or-note').length === 6 && $O.under()"
other 2
expect "只剩一栏，很长的那条也一样：一段里几句的，理由排在这一段下面" \
  "($O.all('.or-sheet .or-note').length === 8 && $O.under() === true && $O.crowded() === true) || $O.under() + $O.crowded()"
no_page_errors "知识库：看原文，窗口窄了"
fi
