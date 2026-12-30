# 网页检查：一行一件事的主题页（browserCheck.sh 拼进来跑，自己开页）。开页带 ?kbpage=rows，假外框换成 fakeKnowledgeRows.ts 那一副；?kbpage=long 是行很多、没写结论的。
# 看一行后面跟着什么、换过的留没留着原来那句、时间线和正文来回走得通、改一行；行多了先收着；窄了依据摆在哪；按存入顺序看时旧的那句还在；老的一页换成新的排法、退得回去。
# 图顺手存一份（HIMIND_KN_SHOTS 指到哪就存哪）。每个 ✓ 后面写着它防什么问题。
shots=${HIMIND_KN_SHOTS:-$HIMIND_WEB_SHOTS}
mkdir -p $shots
R=window.__rows
V=window.__verdict
S=window.__steps
source $here/lib/knowledgePages.zsh

# 走进那一页；$1 是窗口多大，$2 是页面地址里带的参数
to_rows() {
  to_kb "$2" knowledgeWholeHelpers.js knowledgeStepsHelpers.js knowledgeVerdictHelpers.js knowledgeRowsHelpers.js
  ab set viewport ${1%x*} ${1#*x} >/dev/null
  to_page .kt-trunk '.kt-limb .kt-row'
  to_page '.kt-limb .kt-row:not([data-soft]):not(.kt-more)' .tp-art
}
is() { check "$1" "Promise.resolve($2).then((said) => said === '$3' || said)"; }

if section 1 一行一件事; then
to_rows 1440x900 '&kbpage=rows'
is "题目下面：又叫什么、最近一次变化、下面还有哪几页（防：同一样东西换个名字，不知道就是这一页）" "$R.under()" \
  '又叫 手冲、滴滤咖啡｜最近变化：11月5日浅烘改成先烧到 94 度｜下面的页：水温多少合适、粉水比从几开始'
ab eval "$V.everything('only')" >/dev/null
is "一行一件事：小名字、短句、只在什么时候算数、说不准；挨着讲同一样的，名字只写一次（防：看着像什么时候都这样；少个「起」字，像只在那一天算数）" "$R.rows('水温')" \
  '浅烘水温／先烧到 94 度／仅限浅烘的豆子，11月5日起；水壶没有温度计，烧开以后放 20 秒再冲；深烘水温／88 度就够，再高发苦；冬天冲／杯子先用热水烫一遍，不然落杯就凉／只在屋里不到 15 度的时候／说不准只有一个人这么说，他没写杯子是什么做的'
is "用户定过的一句有了新说法，写在它下面，新的那句也在" "$R.rows('粗细')" \
  '手摇磨／第 14 格，比白砂糖粗一点／10月起，到 2027年3月1日为止；滴得太快／磨细一格／有新说法新的一条说先看水温，磨细的放到后面 查看；先把水温降两度，还快再磨细'
checks "" \
  "「说不准」「有新说法」是红字（防：和旁边的灰字一个颜色，看漏了）" "$R.red()" \
  "谁说的只写直接这么说的人（防：换成 94 度了，后面还写着说 92 度的那个人）" "$V.bylines('水温') === '1 个人、不写、1 个人、1 个人' || $V.bylines('水温')" \
  "题目下面、结论、误解、各节、一行行、时间线，右半边都从同一条竖线起；没有小名字的从最左边起" "$R.lined()" \
  "时间线一天一个点，不压着日子" "$R.dots()" \
  "左边那束线跟着各节走" "$V.sprouts()"
ab eval "$R.act('改过').scrollIntoView({ block: 'center' })" >/dev/null
is "点「改过」：原来那几句划掉写着，到哪天、为什么（防：改了就找不到原来怎么说的）" "$R.toggle('改过')" \
  '92 度就够｜到 11月5日为止，92 度有几回还是酸；90 度｜说错了，他说自己记错了，那回用的是深烘'
ab screenshot "$shots/知识库-主题页-一行一件事.png" >/dev/null 2>&1
is "再点一下收起来" "$R.toggle('改过')" ''
is "没换成哪一句的，收在那一节的末尾" "$R.toggle('已划掉', '器具')" '冲手冲非得有电子秤｜不再算数，一条新的说量杯也行'
is "点一行：依据栏只算现在这句的来源，原来那句列在最下面（防：说 92 度的那条，算成了 94 度的凭据）" "$R.pick('先烧到')" \
  '来自 1 条收藏、原来、浅烘的豆子手冲，水温 92 度就够、浅烘的豆子手冲，水温 90 度'
is "还放在别的页的，写着是哪几页" "$R.pick('平底')" '来自 1 条收藏、也在这几页、水温多少合适'
no_page_errors "知识库：一行一件事的主题页"
fi

if section 2 时间线和改一行; then
to_rows 1440x900 '&kbpage=rows'
is "点「最近变化」：收着的时间线自己打开、滑到眼前（防：点了没反应）" "$R.toTime()" '浅烘改成先烧到 94 度'
is "时间线：最近的在上，那天起不算数的划掉写在下面" "$R.time()" \
  '浅烘改成先烧到 94 度 ← 浅烘的豆子手冲，水温 92 度就够；换了手摇磨，从第 14 格试起；有人说浅烘 92 度就够 ← 浅烘的豆子手冲，水温 90 度；第一回在家自己冲，用的是平时烧水的那只普通水壶，倒得慢，喝着也不差'
ab screenshot "$shots/知识库-主题页-时间线.png" >/dev/null 2>&1
is "点时间线上一条：它那一节打开，滑到那一行、点中它（防：看得到出过什么事，找不到现在是怎样）" "$R.event(1)" \
  '手摇磨／第 14 格，比白砂糖粗一点／10月起，到 2027年3月1日为止'
ab eval "$R.q('.tp-proof .tp-claim-more').click()" >/dev/null
ab wait --fn "$R.all('.menu:not([data-leaving]) [role^=menuitem]').some((one) => one.textContent.includes('改这句'))" >/dev/null 2>&1 || true
ab eval "$R.all('.menu:not([data-leaving]) [role^=menuitem]').find((one) => one.textContent.includes('改这句')).click()" >/dev/null
expect "改这句：框里是这一行的短句，不是整句（防：想改两个字，跳出来一整段）" "$R.box1()?.value === '第 14 格，比白砂糖粗一点' && $R.box1() === document.activeElement"
ab eval "$R.box1().select()" >/dev/null
ab keyboard type "第 16 格" >/dev/null
ab press Meta+Enter >/dev/null
expect "存了：这一行马上换成改的字、写着「已编辑」，别的一行不动" \
  "$R.rows('粗细').startsWith('手摇磨／第 16 格／') && $R.rows('粗细').includes('滴得太快／磨细一格') && $R.q('.tp-proof header').textContent.includes('已编辑')"
check "发出去的是改这一页的短句" \
  "(() => { const { op, field, to, text } = JSON.parse(window.__fakeShell.sent.filter((one) => one.path === '/v1/knowledge/change').at(-1).body);
     return (op === 'edit' && field === 'short' && to.startsWith('n') && text === '第 16 格') || [op, field, to, text].join(); })()"
ab eval "$R.q('.tp-time s').closest('button').click()" >/dev/null
expect "点划掉的一句：去看说这句话的那条收藏的原文（防：旧句点不进去，不知道当时是怎么说的）" "!!$R.q('.or-sheet') && !$R.q('.tp-rows')"
no_page_errors "知识库：时间线、改一行"
fi

if section 3 行很多; then
to_rows 1440x900 '&kbpage=long'
checks "" \
  "没写结论、又有四十行以上：各节先收着，写着这一节讲了什么，没有的写几句（防：一打开几十行，看不出这一页讲了什么）" \
  "$V.rows() === '水温：大多在 90 度上下；粗细：15 句；配比：大多是一比十六' || $V.rows()" \
  "没点开以前，不替他选哪一句" "!$R.q('.tp-proof') && !$R.q('.tp-thread')"
is "点一节：只开这一节" "$V.toggle('粗细')" 粗细
is "点里面一行，旁边摆出它的依据" "$R.pick('第 12 格')" '来自 1 条收藏'
check "很短的一句，底色四个角都圆（防：左边两个角是直的，像缺了前半句）" "$R.round()"
no_page_errors "知识库：行很多的主题页"
fi

if section 4 窗口窄了; then
to_rows 760x900 '&kbpage=rows'
ab eval "$V.everything('only')" >/dev/null
is "一栏时依据摆在点中的那一行里面，占满整行（防：一节几十行，依据远在一屏以外）" "$R.tucked('先烧到')" '浅烘水温／先烧到 94 度／仅限浅烘的豆子，11月5日起'
check "时间线上一句折了行，「谁说的」跟在最后一个字后面（防：整句是一块，后面空着半行，名字另起一行）" "$R.trails()"
check "时间线上「谁说的」折到下一行，和上一行左边对齐（防：多缩进一截，一条竖线上错开几个像素）" "$R.hung()"
ab set viewport 520 760 >/dev/null
is "换一行，跟着换" "$R.tucked('杯子先')" '冬天冲／杯子先用热水烫一遍，不然落杯就凉／只在屋里不到 15 度的时候／说不准只有一个人这么说，他没写杯子是什么做的'
is "依据就在那一行下面：不再列一遍「原来」（防：「改过」点开着，同样的旧句上下写两遍）" "$R.pick('先烧到')" '来自 1 条收藏'
ab eval "$R.toggle('改过')" >/dev/null
check "窗口最窄，旧句也展开了：没有字顶出去" "$R.out()"
ab screenshot "$shots/知识库-主题页-一行一件事-窄.png" >/dev/null 2>&1
no_page_errors "知识库：一行一件事的主题页，窗口窄了"
fi

if section 5 按存入顺序看; then
to_rows 1440x900 '&kbpage=rows'
ab eval "window.__all = $S.page()" >/dev/null
step_has() { is "走到「$1」：$2" "$S.go('$1').then((said) => said + '｜' + $R.rows('水温'))" "$3"; }
step_has 1 "那时还是最早的说法（防：第一步就写着后来才有的话）" '新增 3 处｜来自 1 条收藏｜水温、粗细｜浅烘水温／90 度'
check "新长出来的一句很短，底色四个角也都圆" "$R.round()"
step_has 2 "换过一回，算「更新」" '新增 4 处、更新 1 处｜来自 2 条收藏｜水温、粗细、滤纸和配比、器具｜浅烘水温／92 度就够；深烘水温／88 度就够，再高发苦'
check "右边列的，点了页上都找得到、都垫着底色" "$S.paired()"
step_has 3 "又换过一回" '新增 2 处、更新 1 处、重合 1 处｜来自 3 条收藏｜水温、粗细、滤纸和配比、器具｜浅烘水温／先烧到 94 度；水壶没有温度计，烧开以后放 20 秒再冲；深烘水温／88 度就够，再高发苦'
check "右边和页上对得上" "$S.paired()"
check "回到整页：一个字不差" "$S.go('整页').then(() => $S.page() === window.__all)"
no_page_errors "知识库：一行一件事的主题页，按存入顺序看"
fi

if section 6 老的页换成新的排法; then
to_rows 1440x900 '&kbstudy=1'
ab eval "window.__was = $R.body(); document.querySelector('.kb-pane .tb-right [aria-label=更多]').click()" >/dev/null
ab wait --fn "$R.all('.menu:not([data-leaving]) .menu-name').some((one) => one.textContent === '换成新的排法')" >/dev/null 2>&1 || true
ab eval "$R.all('.menu:not([data-leaving]) [role^=menuitem]').find((one) => one.textContent.includes('换成新的排法')).click()" >/dev/null
expect "换成新的排法：一段段的正文变成一行一条，自己记的那一笔还在；提示里能撤回" \
  "$R.all('.tp-rows > li').length === 7 && $R.all('.tp-part > p').length === 1 && $R.all('.toast button').some((one) => one.textContent === '撤回')"
ab eval "$R.all('.toast button').find((one) => one.textContent === '撤回').click()" >/dev/null
expect "撤回：一个字不差地换回来（防：换了不喜欢，回不去）" "!$R.q('.tp-rows') && $R.body() === window.__was"
no_page_errors "知识库：换成新的排法"
fi
