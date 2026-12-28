# 网页检查：正文里几样东西写得齐全的主题页（browserCheck.sh 拼进来跑，自己开页）。开页带 ?kbpage=whole，假外框换成 fakeKnowledgeWhole.ts 那一副：
# 要点、表、榜、两栏清单、能复制的一段、有争议的几件，一样不少。看画得对不对，点哪儿都牵得到依据，题目下面那排叶子和目录滑得过去，窄了怎么折。
# 图顺手存一份（HIMIND_KN_SHOTS 指到哪就存哪）。每个 ✓ 后面写着它防什么问题。
shots=${HIMIND_KN_SHOTS:-$HIMIND_WEB_SHOTS}
mkdir -p $shots
W=window.__whole
source $here/lib/knowledgePages.zsh

# 走进那一页；$1 是窗口多大
to_whole() {
  to_kb '&kbpage=whole' knowledgeWholeHelpers.js
  ab set viewport ${1%x*} ${1#*x} >/dev/null
  to_page .kt-trunk '.kt-limb .kt-row'
  to_page '.kt-limb .kt-row:not([data-soft]):not(.kt-more)' .tp-proof
}

if section 1 几样东西画得对，点得着; then
to_whole 1440x900
checks "" \
  "要点提到最前、不写节题，有争议排在正文最后（防：开头看不到几个数，争议夹在结论中间）" \
  "$W.all('.tp-sec').map((one) => $W.q('h2', one)?.textContent ?? '—').join() === '—,滤杯怎么选,调味道,怎么记,豆子排名,有争议'" \
  "要点四格排一行，没有不成格的（防：一格占一行，几个数铺满一屏）" \
  "(() => { const cells = $W.all('.tp-cells .tp-cell'); return cells.length === 4 && new Set(cells.map((one) => $W.box(one).top)).size === 1; })()" \
  "大字比一格还宽的，那一格多占一点，不折行，叶子不贴着旁边的竖线（防：三格一行、一格两行）" \
  "$W.all('.tp-cells .tp-cell').every((one) => $W.box($W.q('b', one)).height < 40 && $W.box(one).right - $W.box($W.q('.tp-mkb', one)).right > 7)" \
  "表里要比大小的那一栏，横条照满是多少画（防：240 和 720 画得一样长）" "$W.bars() === '24,48,72' || $W.bars()" \
  "表头不露出「横条，满 1000 毫升」那几个字（防：写给程序看的话印给人看）" \
  "$W.q('.tp-table .tp-th').textContent === '型号一次最多滴完适合谁重量价钱' || $W.q('.tp-table .tp-th').textContent" \
  "榜上的横条长短照分数，跟在后面的话写得下（防：横条把话顶出去）" \
  "$W.ranks() === '100,96,88,66' && $W.all('.tp-track small').every((one) => $W.box(one).right <= $W.box($W.q('.tp-art')).right + 1) || $W.ranks()" \
  "还没分出对错的那件写红字，别的标签是灰的（防：分不清哪件有结论）" \
  "(() => { const [open, other] = $W.all('.tp-clash header em').map((one) => [one.textContent, getComputedStyle(one).color]);
     return open[0] === '没有定论' && other[0] === '算法不同' && open[1] !== other[1]; })()" \
  "能复制的一段：长命令头一行让开叶子和「复制」，开关不从中间断开（防：命令被按钮盖住几个字，照着敲就错）" "$W.codes()" \
  "话里的日子照读法写，一格里只有日子的写「12月9日」（防：冒出 2026-12-09 这种写法）" \
  "(() => { const said = $W.q('.tp-art').textContent; 
     return said.includes('十二个人 12 月 9 日蒙着眼喝') && said.includes('12月9日') && !/\\d{4}-\\d{2}/.test(said); })()" \
  "几条收藏都说到的，叶子旁边写几条（防：三个人说的和一个人说的看着一样）" \
  "[0, 3].map((i) => $W.q('.tp-many', $W.all('.tp-cells .tp-cell')[i])?.textContent ?? '不写').join() === '3,不写'"
ab screenshot "$shots/知识库-主题页-齐全.png" >/dev/null 2>&1
check "四格的大字一行放不下：两格一行，还是不折行（防：一格的字断成两截，另外三格空着半截）" \
  "$W.bigs('每天最多喝三杯', '九十二度的热水', '磨细一格再试', '豆子十五克').then((said) => said === '一行 2 格，字占 1 行' || said)"
check "两格一行也放不下：一格一行，大字、小字各对齐成一栏（防：大字折成两截，或者几格宽窄不一）" \
  "$W.bigs('AEROPRESS MAX WWWW', 'AEROPRESS GO MMMM', '三', '四').then((said) => said === '一行 1 格，字占 1 行，对齐' || said)"
check "一格一行里还放不下的才折行，点中了每一行的字都在（防：第二行的字被裁掉）" \
  "$W.bigs('这一句大字写得实在太长了一行怎么摆都摆不下来的那一种', '二', '三', '四').then((said) => /^一行 1 格，字占 [2-9] 行，对齐$/.test(said) || said)"
check "点要点里的一格：正文里同一句跟着亮，线从这一格牵出去（防：线跑到下面那一处去）" \
  "$W.tap($W.q('.tp-cells .tp-cell'), { lights: '240 毫升、小号', mark: '已证实', line: 'edge' })"
check "同一句点表里那一行：线换到这一行牵（防：点了下面，线还从上面牵）" \
  "$W.tap($W.all('.tp-table:not([data-rank]) .tp-tr')[1], { lights: '240 毫升、小号', mark: '已证实', line: 'row' })"
check "榜里点哪一行，出处都是表头写的那一处（防：点了没反应）" \
  "$W.tap($W.all('.tp-table[data-rank] .tp-tr')[2], { lights: '豆子', mark: '单一来源', line: 'edge', at: $W.q('.tp-table[data-rank] .tp-th') })"
check "点争议里的一方：选中这一件，线从题目那一行牵（防：几方的大字点了没反应）" \
  "$W.tap($W.all('.tp-clash')[1].querySelectorAll('.tp-cell')[1], { lights: '闷蒸要闷多久', mark: '有争议', line: 'edge', at: $W.all('.tp-clash header')[1] })"
check "点两栏清单里的一句：后面没有字了，线紧跟着这一句起（防：隔一大截才出来一根线，看不出是谁的）" \
  "$W.tap($W.q('.tp-pairs .tp-say'), { lights: '水走得快，豆子要磨细一点', mark: '单一来源', line: 'word' })"
check "点代码块旁边那片叶子：叶子自己垫着方的底色，线不从「复制」上穿过去（防：点中了看不出来）" \
  "$W.tap($W.q('.tp-code .tp-mkb'), { lights: '三行', mark: '单一来源', line: 'edge' }).then((said) => {
     const leaf = $W.q('.tp-code .tp-mkb'), { width, height } = $W.box(leaf), under = getComputedStyle(leaf).backgroundColor;
     return said !== true ? said : ($W.near(width, height) && under !== 'rgba(0, 0, 0, 0)') || ['叶子', width, height, under].join(' '); })"
check "依据里来源的名字很长：名字截断，日子不折成两行（防：「12月」「28日」上下各半截）" "$W.longName('.tp-proof blockquote .tp-from')"
ab eval "$W.q('.tp-code .button').click()" >/dev/null
expect "「复制」：放进剪贴板的是原样几行，没有出处记号，说一声（防：贴出去多一串看不懂的字）" \
  "window.__fakeShell.sent.filter((one) => one.type === 'copy').at(-1)?.text === '豆子 15 克，水 240 毫升，92 度\\n磨到第 14 格，闷 30 秒\\n滴完 2 分 20 秒，酸了一点'
   && $W.all('.toast').some((one) => one.textContent.includes('已复制'))"
no_page_errors "知识库：写法齐全的主题页"
fi

if section 2 题目下面那排叶子和目录; then
to_whole 1440x900
check "题目下面一句一片叶子，照标记一组一组，和写着的数一样多（防：写着 5，数出来 4 片）" \
  "(() => { const groups = $W.all('.tp-twig > div');
     return groups.length === 5 && groups.every((one) => $W.all('button', one).length === Number($W.q('b', one).textContent)); })()"
check "几枝的叶子一样宽，都是整像素（防：有的挨上、有的留缝）" "$W.twig() === '14 宽，1 行' || $W.twig()"
ab eval "$W.q('.tp-art').style.width = '330px'" >/dev/null
expect "正文窄到放不下：几枝一起收窄，还是一样宽、整像素、一行（防：挤到第二行去）" "$W.twig() === '13 宽，1 行' || $W.twig()"
ab eval "$W.q('.tp-art').style.width = ''" >/dev/null
check "点其中一片：滑到页上那一句，依据跟着摆到它旁边（防：依据照滑之前的地方摆，滑到了看不见）" "$W.jump(13)"
check "再点很靠下的一片，一样" "$W.jump(11)"
check "目录和页上的节题一样多、一个先后（防：点目录里一行，页上没有这一节）" \
  "$W.all('.tp-toc button').map((one) => one.textContent).join() === $W.all('.tp-art h2').map((one) => one.textContent).join()"
check "点目录：滑到那一节，亮的就是它（防：点了这一行，亮的是别的）" "$W.go(2)"
check "点最后一节：滚到底也够不到顶，照样亮它" "$W.go(-1)"
check "再自己往回滚：看到哪一节亮哪一节（防：点过目录以后一直亮着那一行）" "$W.roll(4)"
ab eval "$W.q('.tp-scroll').scrollTop = 1e5" >/dev/null
expect "自己滚到底：亮最后一节" "$W.q('.tp-toc [aria-current]')?.textContent === '更新记录'"
ab set viewport 1440 480 >/dev/null
ab eval "$W.q('.tp-scroll').scrollTop = 0; $W.frames(3).then(() => { $W.q('.tp-scroll').scrollTop = 1e5; })" >/dev/null
expect "窗口很矮、目录放不下：亮的那一行自己滑到看得见的地方（防：亮着哪一节，目录里找不到）" \
  "(() => { const [row, list] = ['.tp-toc [aria-current]', '.tp-toc'].map((at) => $W.box($W.q(at)));
     return $W.q('.tp-toc').scrollTop > 0 && row.top >= list.top - 1 && row.bottom <= list.bottom + 1; })()"
no_page_errors "知识库：主题页的叶子和目录"
fi

if section 3 窗口窄了; then
to_whole 760x900
checks "" \
  "要点两格一行（防：四格挤在一起，字叠着字）" "new Set($W.all('.tp-cells .tp-cell').map((one) => Math.round($W.box(one).left))).size === 2" \
  "表里的一段话落到名字底下，数还在头一行对齐（防：一段话挤成一竖条）" \
  "$W.all('.tp-table:not([data-rank]) .tp-tr:not(.tp-th)').every((row) => {
     const [name, says, ...rest] = ['[data-kind=name]', '[data-kind=text]', '[data-bar]', '[data-end]'].map((at) => $W.box($W.q(at, row)));
     return says.top >= name.bottom - 4 && says.left === name.left && rest.every((one) => $W.near(one.top, name.top, 4)); })" \
  "榜上的话落到横条底下，名字、数和横条还在一行（防：横条往上跳，和名字对不齐）" \
  "$W.all('.tp-table[data-rank] .tp-tr:not(.tp-th)').every((row) => {
     const middle = (one) => $W.box(one).top + $W.box(one).height / 2, [name, bar, says] = ['[data-kind=name]', 'i', 'small'].map((at) => $W.q(at, row));
     return $W.near(middle(name), middle(bar), 2) && (!says || $W.box(says).top > $W.box(bar).bottom); })"
ab screenshot "$shots/知识库-主题页-齐全-窄.png" >/dev/null 2>&1
check "依据摆在点中的那张表下面，不摆到整节最后（防：点了表里一行，依据远在一屏以外）" "$W.under('.tp-table:not([data-rank]) .tp-tr:nth-child(3)')"
check "点一件争议：依据摆在这一件下面" "$W.under('.tp-clash .tp-held')"
check "点代码块旁边的叶子：依据摆在代码块下面" "$W.under('.tp-code .tp-mkb')"
check "长命令还是让开「复制」，开关不断开" "$W.codes()"
ab set viewport 1000 900 >/dev/null
expect "三方各说各的、一栏放不下：一方一行，大字、谁说的、哪天各对齐成一栏（防：三个大块竖着占满一屏）" \
  "(() => { const rows = [...$W.q('.tp-clash .tp-sides').children];
     const lefts = (at) => new Set(rows.flatMap((one) => $W.all(':scope > ' + at, one)).map((one) => $W.box(one).left)).size;
     return rows.length === 3 && rows.every((one) => $W.box(one).height < 40)
       && ['b', 'span:not([data-more])', '[data-more]'].every((at) => lefts(at) === 1); })()"
no_page_errors "知识库：写法齐全的主题页，窗口窄了"
fi
