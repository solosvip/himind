# 网页检查：知识库几页从头到尾只用键盘走一遍（browserCheck.sh 拼进来跑，自己开页）。开页带 ?sources=all，几个来源的收藏都有。
# 每一页从最前头起一路按 Tab：走到的每一处都看得出走到了（外面有一圈，没滚出去、没躲到底下的框后面）、念得出名字，
# 一处不漏，先后和眼睛看的一样。工具栏排在最后：整个应用都是先内容、最后工具栏（Pane 把它写在内容后面）。读屏念什么，看浏览器真给读屏的那棵树（ab snapshot），不看网页里写了什么。
# Esc 一层层退在 knowledgeWalk.sh。图顺手存一份（HIMIND_KN_SHOTS 指到哪就存哪）。每个 ✓ 后面写着它防什么问题。
shots=${HIMIND_KN_SHOTS:-$HIMIND_WEB_SHOTS}
mkdir -p $shots
K=window.__keys
source $here/lib/knowledgePages.zsh

# 打开知识库，装上小工具；$1 是页面地址里多带的参数
by_keys() { to_kb "${1:-}" knowledgeTextHelpers.js knowledgeKeysHelpers.js; }
# 从 $2 那一块最前头起一路按 Tab，走出去为止；$1 是这一页叫什么，$3 是从前到后有哪几块（写法见 knowledgeKeysHelpers.js 的 jumps）。
# 名单很长的写 $4，走这么多下就停。走到一半拍一张，看得见那一圈画成什么样
tab_through() {
  local name=$1 most=${4:-0} left steps=()
  left=$(( $(ab eval "$K.enter('$2')") + 3 ))
  (( most == 0 || left <= most )) || left=$most
  repeat $left; do steps+=("press Tab" "eval $K.note()"); done
  ab batch --bail "${(@)steps[1,left / 2 * 2]}" >/dev/null
  ab screenshot "$shots/键盘-$name.png" >/dev/null 2>&1
  # 最后几下之前停一停：树上离开一根茎，它的小卡要过一小会儿才收
  ab batch --bail "${(@)steps[left / 2 * 2 + 1,-9]}" "wait 300" "${(@)steps[-8,-1]}" >/dev/null
  check "$name：一路按 Tab，每一处都看得见走到了、念得出名字，外面那一圈是圆角的、不压着字（防：不知道走到哪了；走到了却在底下的框后面；读屏停在上面不出声）" \
    "$K.fine($K.wrong())"
  check "$name：一处不漏，先后和眼睛看的一样（防：有的点只有鼠标够得着；走着走着跳回前面）" "$K.fine([...$K.missed(), ...$K.jumps('$3')])"
  (( most )) || check "$name：走到头就出去了（防：焦点困在这一页里）" "$K.walk.out"
}
# 读屏真听得到的：$2 那一块里，后面几句一句不少（空格不算）
heard() {
  local name=$1 tree one
  tree=$(ab snapshot -s "$2")
  tree=${tree//[[:space:]]/}
  for one in "${@:3}"; do
    [[ $tree == *"$one"* ]] || { miss "$name：读屏那棵树里没有「$one」" && return 0; return 1; }
  done
  passed "$name"
}

if section 1 左栏和知识树; then
by_keys
tab_through 左栏 .sb '.sb-top, .sb-nav, .sb-fix, .sb-scope, .sb-tasks, .sb-foot >'
tab_through 知识树 .list-pane '.kt-intro, .kt-name >, .kt-trunk >, .tb >'
check "每根茎念得出它上面的叶子，合起来和左栏写的主题数一样多（防：只念分支的名字，不知道上面有什么）" \
  "$K.leavesSaid() === Number(document.querySelector('[data-kb-row=tree] .nav-row-count').textContent)"
heard "叶子多的一根念前八片，再说一共多少；少的全念（防：停在一根茎上念半分钟）" .kt-field '冲煮：' '等10个主题' '保存：'
# 键盘走进去再接着按
ab eval "document.querySelector('.kt-trunk').focus()" >/dev/null
ab press Enter >/dev/null
ab wait --fn "!!document.querySelector('.kt-limb .kt-row') && !document.querySelector('.kb-walk')" >/dev/null 2>&1 || true
ab press Tab >/dev/null
check "按 Enter 走进一处，再按 Tab 从新的这一页接着走（防：左栏跟着滚到那一行，把下一个 Tab 也带到左栏去）" \
  "(() => { const at = document.activeElement; return !!at.closest('.list-pane') || '停在 ' + at.className + '「' + at.textContent.slice(0, 12) + '」'; })()"
expect "左栏跟着滚到走进去的那一行，上下各多看得见一行（防：左栏停在原处，看不出自己在哪）" \
  "(() => { const [box, row] = ['.sb-scope', '.sb-tree [aria-current]'].map((css) => document.querySelector(css)?.getBoundingClientRect());
     return !!row && row.top - row.height >= box.top - 1 && row.bottom + row.height <= box.bottom + 1; })()"
no_page_errors "知识库：只用键盘走左栏和知识树"
fi

if section 2 分支页和主题页; then
# 有几个主题归在另一个下面：它们是一行里跟着的小名字，也要一个个走得到
by_keys '&kbunder=1'
to_page .kt-trunk '.kt-limb .kt-row'
tab_through 分支页 .list-pane '.kt-group|.kt-row, .tb >'
check "分支页：跟在一行下面的小名字，一个个都轮到，走完接着下一行（防：只有鼠标点得着）" \
  "$K.walk.stops.map((s) => s.name).join('、').includes('、水温多少合适、浅烘怎么冲、几个例子、浓缩流得太快怎么办')"
ab eval "document.querySelector('.kt-row-below button').focus()" >/dev/null
ab press Enter >/dev/null
expect "停在小名字上按 Enter：进的是那一页，不是它上面那一页" "document.querySelector('.tp-art h1')?.textContent === '水温多少合适' && !document.querySelector('.kb-walk')"
ab eval "document.querySelector('.list-pane .tb button[aria-label^=返回]').click()" >/dev/null
expect "（退回分支页）" "!!document.querySelector('.kt-limb .kt-row') && !document.querySelector('.kb-walk')"
to_page '.kt-limb .kt-row:not([data-soft]):not(.kt-more)' .tp-proof
tab_through 主题页 .list-pane '.tp-src, .tp-toc, .tp-more|.tp-undo|.tp-art, .tp-proof, .tp-dock >, .tb >'
heard "五种标记读屏都念得出来，跟着那一句（防：标记只画成一片叶子，或者只有颜色不一样）" .tp-art \
  '已证实：发酸先把豆子磨细一点' '单一来源：一次只动一样' '有争议：用刚烧开的水直接冲' '观点：浅烘本来就该带点酸' '有误：闷蒸要够一分钟' '单一来源豆子开封两周'
no_page_errors "知识库：只用键盘走分支页和主题页"
fi

if section 3 三百行的一页; then
# 各行只画滚到附近的那一截：一路按到底，新的一截得接得上
by_keys '&kbtree=long'
to_page .kt-trunk '.kt-limb .kt-row'
ab eval "$K.enter('.kt-field')" >/dev/null
steps=()
repeat 362; do steps+=("press Tab" "eval $K.note()"); done
ab batch --bail "${(@)steps}" >/dev/null
check "三百行的一页一路按到底：六十个组名、三百行，每一处都轮到一次（防：组名先走完，页面滚到最底，前面几百行键盘走不到）" \
  "(() => { const names = (css) => new Set($K.walk.stops.filter((s) => s.el.matches(css)).map((s) => s.name)).size;
     const many = [$K.walk.stops.length, names('.kt-group'), names('.kt-row-open')].join(' ');
     return ($K.walk.out && many === '360 60 300') || '走到 ' + many; })()"
check "三百行的一页：先后和从上到下看到的一样，每个组名后面跟着它自己那几行（防：一会儿上一会儿下）" \
  "$K.fine([...$K.jumps('.kt-group|.kt-row'), ...$K.walk.stops.filter((s, i, all) => s.el.matches('.kt-row-open') &&
     !s.name.startsWith(all.slice(0, i).findLast((one) => one.el.matches('.kt-group'))?.name)).map((s) => '不在自己那一组：' + s.name)])"
check "三百行的一页：走到哪一行，哪一行都看得见（防：焦点跑到底下的框后面、淡没了的那一段里）" "$K.fine($K.wrong())"
no_page_errors "知识库：只用键盘走三百行的一页"
fi

if section 4 五种列表; then
# 查阅那一种看用户自己建的「小窍门」：自带的「知识点」长在知识树上，没有自己的列表和条目页
by_keys '&kbown'
# 名单都有几十条、只画看得见的：各走头二十几处
to_page '[data-kb-row=d0000000006]' .kb-wv
tab_through 小窍门 .list-pane '.kb-wv-src|.kb-wv-says|.kb-wv-tops, .tb >' 26
to_page '[data-kb-row=d0000000002]' .kb-card
tab_through 提示词 .list-pane '.kb-card, .tb >' 22
to_page '[data-kb-row=d0000000003]' .kb-op
tab_through 写作方法 .list-pane '.kb-op, .tb >' 14
to_page '[data-kb-row=d0000000004]' .kb-pi
tab_through 选题 .list-pane '.kb-pi, .tb >' 18
to_page '[data-kb-row=d0000000005]' .kb-tool
tab_through 工具 .list-pane '.kb-tool, .tb >' 22
no_page_errors "知识库：只用键盘走五种列表"
fi

if section 5 条目页和小窗; then
by_keys '&kbown'
to_page '[data-kb-row=d0000000006]' .kb-wv
to_page .kb-wv-src '.kb-en h1'
tab_through 条目页-小窍门 .list-pane '.kb-en-src, .kb-en-art, .kb-en-side, .tb >'
to_page '[data-kb-row=d0000000002]' .kb-card
to_page .kb-open '.kb-en h1'
tab_through 条目页-提示词 .list-pane '.kb-en-src, .kb-en-art, .kb-en-side, .tb >'
# 「存到知识库」那个小窗（条目页里叫「重新拆解」，是同一个）：焦点在窗口里转圈
ab eval "document.querySelector('.list-pane .tb [aria-label=更多]').click()" >/dev/null
ab wait --fn "!!document.querySelector('.menu:not([data-leaving]) [role^=menuitem]')" >/dev/null 2>&1 || true
ab eval "[...document.querySelectorAll('.menu:not([data-leaving]) [role^=menuitem]')].find((el) => el.textContent.includes('重新拆解')).click()" >/dev/null
expect "从「更多」打开小窗" "document.querySelectorAll('.sheet .save-row').length > 2 && !document.querySelector('.sheet-foot [data-variant=primary]').disabled"
steady "document.querySelector('.sheet').getBoundingClientRect().top"
steps=()
repeat $(ab eval "$K.enter('.sheet', true)"); do steps+=("press Tab" "eval $K.note()"); done
ab batch --bail "${(@)steps}" >/dev/null
ab screenshot "$shots/键盘-小窗.png" >/dev/null 2>&1
check "小窗：每个方向、每颗按钮都走得到，看得见走到了，先后和眼睛看的一样（防：只能用鼠标勾）" \
  "$K.fine([...$K.wrong(), ...$K.missed(), ...$K.jumps('.save-row, .sheet-foot >')])"
ab press Tab >/dev/null
check "小窗：走到头转回第一个方向（防：焦点跑到背后的页面上）" "document.activeElement === document.querySelector('.sheet .save-row')"
no_page_errors "知识库：只用键盘走条目页和小窗"
fi

if section 6 几样东西齐全的主题页; then
by_keys '&kbpage=whole'
to_page .kt-trunk '.kt-limb .kt-row'
to_page '.kt-limb .kt-row:not([data-soft]):not(.kt-more)' .tp-proof
tab_through 主题页-齐全 .list-pane '.tp-src, .tp-toc, .tp-more|.tp-undo|.tp-art, .tp-proof, .tp-dock >, .tb >'
heard "几格、表、榜、代码块、争议里的说法，读屏都念得出标记和有几条收藏说到（防：点得着的只有鼠标，读屏经过时没有声音）" .tp-art \
  '已证实：小号滤杯一次最多出240毫升，3条收藏都说到' '单一来源：十二个人蒙着眼喝' '单一来源：每冲一杯' '有争议：闷蒸要闷多久'
no_page_errors "知识库：只用键盘走几样东西齐全的主题页"
fi

if section 7 一条收藏的原文; then
by_keys '&kbpage=whole'
to_page .kt-trunk '.kt-limb .kt-row'
to_page '.kt-limb .kt-row:not([data-soft]):not(.kt-more)' '[data-src] button.tp-from'
to_page '[data-src] button.tp-from' .or-sheet
tab_through 原文 .list-pane '.tp-src, .tp-art, .tp-proof, .tb >'
heard "原文里查过的每一句，读屏都念得出能不能信、说的是哪一句（防：线和叶子只有看得见的人知道）" .tp-art \
  '已证实：发酸先把豆子磨细一点' '观点：每冲一杯都尝一口再说' '有争议：刚烧开的水能不能直接冲' '单一来源：每冲一杯'
heard "旁边的理由也念得出为什么、写进了哪儿" .or-notes '写进「调味道」' '三条收藏都这么说' '滤杯说明书原始出处'
no_page_errors "知识库：只用键盘走一条收藏的原文"
fi

if section 8 按存入顺序看; then
by_keys '&kbpage=whole'
to_page .kt-trunk '.kt-limb .kt-row'
to_page '.kt-limb .kt-row:not([data-soft]):not(.kt-more)' .tp-dock
to_page '.tp-dock-row button:nth-child(2)' .tp-step
tab_through 按存入顺序看 .list-pane '.tp-src, .tp-toc, .tp-art, .tp-proof, .tp-dock >, .tb >'
heard "底下那一条读屏念得出是哪条收藏、停在哪一颗（防：念成一串光秃秃的数）" .tp-dock '按存入顺序看' '第1条：' '第2条：' '存入' '查证' '整页' '播放'
no_page_errors "知识库：只用键盘按存入顺序看"
fi
