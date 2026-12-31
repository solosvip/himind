# 网页检查：开头写了结论的主题页（browserCheck.sh 拼进来跑，自己开页）。开页带 ?kbpage=judged，假外框换成 fakeKnowledgeJudged.ts 那一副。
# 看几条结论、常见误解、待补充怎么排，点一条结论列它由哪几句得来；下面各节收成一行、点开、去里面某一句；窄了怎么摆；按存入顺序看时一条条出来。
# 图顺手存一份（HIMIND_KN_SHOTS 指到哪就存哪）。每个 ✓ 后面写着它防什么问题。
shots=${HIMIND_KN_SHOTS:-$HIMIND_WEB_SHOTS}
mkdir -p $shots
W=window.__whole
V=window.__verdict
source $here/lib/knowledgePages.zsh

# 走进那一页；$1 是窗口多大
to_judged() {
  to_kb '&kbpage=judged' knowledgeWholeHelpers.js knowledgeStepsHelpers.js knowledgeVerdictHelpers.js
  ab set viewport ${1%x*} ${1#*x} >/dev/null
  to_page .kt-trunk '.kt-limb .kt-row'
  to_page '.kt-limb .kt-row:not([data-soft]):not(.kt-more)' .tp-choices
}

if section 1 先写怎么选; then
to_judged 1440x900
checks "" \
  "从上到下：结论、常见误解、待补充、叶子、详细内容（防：要往下翻才看得到该选什么）" "$V.order() === '结论、误解、待补充、叶子、详细内容' || $V.order()" \
  "一条结论三样：什么情况、选什么、要付出什么；几种情况一种一行，逗号不印出来" \
  "(() => { const said = $V.choice(1); return said === '两个人喝/常换豆子｜中号滤杯｜一个人用偏大，水走得快，容易酸' || said; })()" \
  "结论、误解、下面各节的右半边都从同一条竖线起（防：一块一个缩进，看着是歪的）" "$V.lined()" \
  "情况后面那根线走在选择那行字的正中，不压着字；折成两行的也有线，末端的点都在一条竖线上（防：线从字上划过去，或者点贴到右边的字上）" "$V.strings()" \
  "误解里讲到的有误那句，开头不再单拎一遍" "$W.all('.tp-wrong').length === 0" \
  "一打开停在最上面，头一条结论点着，旁边写它由几句得来（防：一打开先看到一句有误的，或者右边空着）" \
  "$W.q('.tp-scroll').scrollTop === 0 && $V.panel() === '综合 由 2 句得来｜一个人喝，小号滤杯就够｜小号滤杯一次最多出 240 毫升' || $V.panel()" \
  "几句下面写着谁说的，名字和日子不拆到两行；原文没写日子的写明是哪天存的（防：把存下的日子当成他说的日子）" "$V.people()"
ab screenshot "$shots/知识库-主题页-结论.png" >/dev/null 2>&1
check "点另一条：依据换成那一条的，线从那一条牵出去，别的都不亮" "$W.tap($W.all('.tp-choices > li')[2], { lights: '大号滤杯', mark: '综合', line: 'word', at: $W.all('.tp-take b')[2] })"
check "那一条的出处名字很长：换到下一行，行末不吊着「·」，截的是名字，日子写全（防：只看得到「存于 3…」）" "$V.longName()"
check "点旁边的一句：换成那一句的依据，上面先写着那句话，选中的那一条还亮着" \
  "$V.into(0).then((said) => said === '大号滤杯一次最多出 720 毫升｜单一来源｜大号滤杯' || said)"
check "点「综合」：回到那几句" "$V.back().then((said) => said.startsWith('综合 由 1 句得来') || said)"
check "点结论后面的一片叶子：直接看那一句，也退得回去" \
  "$V.leaf(3, 1).then((said) => said === '发苦把水温降两度｜单一来源｜92 度的水' || said)"
check "误解左边那句点得着：看它错在哪（防：说人家错了，却看不到凭什么）" \
  "$W.tap($W.q('.tp-myths li > b'), { lights: '滤纸不用先冲水', mark: '有误', line: 'edge' })"
check "误解右边那句照正文的句子点" "$W.tap($W.q('.tp-myths .tp-say'), { lights: '浅烘用 92 度就够，苦了就降两度', mark: '已证实', line: 'word' })"
check "点的是一句话，旁边不写「综合」" "!$W.q('.tp-to-basis')"
no_page_errors "知识库：开头写了结论的主题页"
fi

if section 2 细节收在下面; then
to_judged 1440x900
checks "" \
  "各节收成一行：名字、一句话（防：五节全摊开，三屏才看得完）" \
  "$V.rows() === '滤杯怎么选：一个人喝买小号，两个人喝买中号；调味道：发酸先磨细，再提水温；怎么记：每冲一杯记三行，下一杯只改一个数；豆子排名：十二个人蒙着眼喝，耶加排第一；有争议：刚烧开的水能不能直接冲；闷蒸要闷多久' || $V.rows()" \
  "收着的不占地方，也走不进去（防：按 Tab 走进看不见的地方）" "$W.all('.tp-fold').every((one) => $W.box(one).height < 60) && $V.opened() === ''" \
  "页上那几行就是目录，左边不再列一份" "!$W.q('.tp-toc')"
check "点一行：原地展开，别的照旧收着；那一行停在原处（防：点了一下，点的那行跑到别处去）" "$V.toggle('调味道').then((said) => said === '调味道' || said)"
check "展开以后一行一件事：挨着讲同一样的，左边只写一次；段首那句已经写在名字后面的不写第二遍" \
  "$V.pairs('调味道') === '发酸、、发苦' && !$V.twice('怎么记') || $V.pairs('调味道')"
check "每行后面写谁说的，挨着同一个人的只写头一回；自己记的那一笔照旧在" \
  "$V.bylines('调味道') === '3 个人、1 个人、不写' && $V.section('调味道').textContent.includes('自己记一笔') || $V.bylines('调味道')"
check "左边那束线跟着新的地方走：每片叶子都对着自己那一节的头一行（防：展开以后线指着空白）" "$V.sprouts()"
check "再点一下收起来" "$V.toggle('调味道').then((said) => said === '' || said)"
check "只用键盘也开得了" "$V.byKey('怎么记').then((said) => said === '怎么记' || said)"
check "表、命令后面单独一行写谁说的" "/^\\S+ · \\d+月\\d+日$/.test($V.section('怎么记').querySelector('.tp-code + .tp-by')?.textContent ?? '')"
check "「全部展开」：都开了，字换成「全部收起」；再点都收起" "$V.everything().then((said) => said === '全部收起 5，全部展开 0' || said)"
check "点题目下面一片叶子：它那一节自己打开，滑到那一句，依据摆在旁边（防：点了没反应，那句话藏在收着的一节里）" "$W.jump(4).then((said) => said === true ? $V.opened() === '滤杯怎么选' || $V.opened() : said)"
ab screenshot "$shots/知识库-主题页-结论-展开.png" >/dev/null 2>&1
ab eval "$V.leave()" >/dev/null
to_page '.kt-limb .kt-row:not([data-soft]):not(.kt-more)' .tp-choices
check "去别的页再回来，开着的那一节还开着" "$V.opened() === '滤杯怎么选' || $V.opened()"
no_page_errors "知识库：主题页各节收成一行"
fi

if section 3 窗口窄了; then
to_judged 760x900
check "一栏时几条结论先完整露着，点了哪条，由哪几句得来就摆在那一条下面（防：依据远在一屏以外）" \
  "!$W.q('.tp-proof') && $V.under(1).then((said) => said === '第 2 条下面：综合 由 1 句得来' || said)"
check "换一条，跟着换" "$V.under(3).then((said) => said === '第 4 条下面：综合 由 2 句得来' || said)"
check "点误解：依据摆在误解下面" "$W.q('.tp-myths .tp-say').click() ?? $W.frames(3).then(() => $W.q('.tp-myths').nextElementSibling?.className === 'tp-proof')"
ab set viewport 520 760 >/dev/null
ab eval "$V.everything('only')" >/dev/null
expect "窗口最窄：情况摆到选择上面，全部展开也没有字顶出去（防：左右两栏挤成竖条，或者要左右拖）" "$V.narrow()"
ab screenshot "$shots/知识库-主题页-结论-窄.png" >/dev/null 2>&1
no_page_errors "知识库：开头写了结论的主题页，窗口窄了"
fi

if section 4 按存入顺序看; then
to_judged 1440x900
S=window.__steps
ab eval "window.__all = $S.page()" >/dev/null
step_has() { check "走到「$1」：$2" "$S.go('$1').then(() => $V.come()).then((said) => said === '$3' || said)"; }
step_has 1 "一条结论等撑着它的几句都来了才写；各节摊开着" '1 条结论，0 条误解，收着 0 节'
step_has 2 "说错的那句存进来了，才讲它错在哪" '2 条结论，2 条误解，收着 0 节'
step_has 3 "都齐了" '4 条结论，2 条误解，收着 0 节'
check "看到一半点一条结论：回到整页，选中的就是那一条，各节又收起来" \
  "($W.all('.tp-choices > li')[1].click(), $S.calm()).then(() => $V.come() + '，' + $V.panel().slice(0, 9))
     .then((said) => said === '4 条结论，2 条误解，收着 5 节，综合 由 1 句得' || said)"
check "回到整页：一个字不差" "$S.page() === window.__all"
no_page_errors "知识库：开头写了结论的主题页，按存入顺序看"
fi
