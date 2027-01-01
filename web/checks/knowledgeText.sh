# 网页检查：知识库每一页在大、中、小三种窗口里，字不压字、不写出边、不被切掉，线不从字上过（browserCheck.sh 拼进来跑，自己开页）。
# 开页带 ?sources=all，几个来源的收藏都有。量的是真摆出来的位置，画布上的线看像素（knowledgeTextHelpers.js）；往下还有的，滚到一半再看一遍。
# 图只在 HIMIND_KN_SHOTS 指了地方时存。每个 ✓ 后面写着它防什么问题。
X=window.__text
source $here/lib/knowledgePages.zsh
[[ -z ${HIMIND_KN_SHOTS:-} ]] || mkdir -p $HIMIND_KN_SHOTS

# 现在开着的这一页叫 $1：三种窗口大小各看一遍；$2 是怎么看，不写就是停稳了看一眼
fits() {
  local size
  for size in 1440x900 1100x700 520x400; do
    ab set viewport ${size%x*} ${size#*x} >/dev/null
    check "$1（$size）：字不压字、不写出边、不被切掉，线不从字上过（防：窄一点就叠在一起、少半个字；线划过名字）" "$X.${2:-clean}()"
    [[ -z ${HIMIND_KN_SHOTS:-} ]] || ab screenshot "$HIMIND_KN_SHOTS/字-$1-$size.png" >/dev/null 2>&1
  done
  ab set viewport 1440 900 >/dev/null
}

if section 1 树和更新; then
to_kb "" knowledgeTextHelpers.js
fits 知识树
to_page .kt-trunk '.kt-limb .kt-row'
fits 分支页
to_page '[data-kb-row=waiting]' .kb-wts
fits 待归类
to_page '[data-kb-row=recent]' .kb-feed
fits 最近更新
no_page_errors "知识库：树和更新那几页的字和线"
fi

if section 2 主题页; then
# 每一句都点一遍：旁边换出来的依据、从那一句牵过去的线都看
to_kb "" knowledgeTextHelpers.js
to_page .kt-trunk '.kt-limb .kt-row'
to_page '.kt-limb .kt-row:not([data-soft]):not(.kt-more)' .tp-proof
fits 主题页 eachClaim
no_page_errors "知识库：主题页的字和线"
fi

if section 3 主题页的另外几种; then
to_kb "" knowledgeTextHelpers.js
to_page .kt-trunk '.kt-limb .kt-row'
to_page '.kt-limb .kt-row[data-soft]' '.tp-art h1'
fits 没写成正文的主题
# 原文改过、找不到、已移出知识库：来源后面多几个字
to_kb '&kbquotes=old' knowledgeTextHelpers.js
to_page .kt-trunk '.kt-limb .kt-row'
to_page '.kt-limb .kt-row:not([data-soft]):not(.kt-more)' .tp-proof
fits 原文变了的主题 eachClaim
no_page_errors "知识库：主题页另外几种的字和线"
fi

# 五种分两串跑：一串三种、一串两种（一串别超过二十秒）
# 查阅那一种看用户自己建的「小窍门」（地址带 &kbown）：自带的「知识点」长在知识树上，没有自己的列表和条目页
if section 4 小窍门、提示词、写作方法三张列表; then
to_kb '&kbown' knowledgeTextHelpers.js
to_page '[data-kb-row=d0000000006]' .kb-wv
fits 小窍门
to_page '[data-kb-row=d0000000002]' .kb-card
fits 提示词
to_page '[data-kb-row=d0000000003]' .kb-op
fits 写作方法
no_page_errors "知识库：小窍门、提示词、写作方法三张列表的字和线"
fi

if section 5 选题、工具两张列表; then
to_kb "" knowledgeTextHelpers.js
to_page '[data-kb-row=d0000000004]' .kb-pi
fits 选题
to_ideas_of 已写
fits 选题-已写
to_page '[data-kb-row=d0000000005]' .kb-tool
fits 工具
no_page_errors "知识库：选题、工具两张列表的字和线"
fi

if section 6 小窍门、提示词、写作方法的条目页; then
to_kb '&kbown' knowledgeTextHelpers.js
to_page '[data-kb-row=d0000000006]' .kb-wv
to_page .kb-wv-src '.kb-en h1'
fits 小窍门的条目页
to_page '[data-kb-row=d0000000002]' .kb-card
to_page .kb-open '.kb-en h1'
fits 提示词的条目页
to_page '[data-kb-row=d0000000003]' .kb-op
to_page .kb-op-open '.kb-en h1'
fits 写作方法的条目页
no_page_errors "知识库：小窍门、提示词、写作方法三种条目页的字和线"
fi

if section 7 选题、工具的条目页; then
to_kb "" knowledgeTextHelpers.js
to_page '[data-kb-row=d0000000004]' .kb-pi
to_ideas_of 已写
to_page .kb-pi-open '.kb-en h1'
fits 选题的条目页
to_page '[data-kb-row=d0000000005]' .kb-tool
to_page .kb-tool-open '.kb-en h1'
fits 工具的条目页
no_page_errors "知识库：选题、工具两种条目页的字和线"
fi

if section 8 几样东西齐全的主题页; then
to_kb '&kbpage=whole' knowledgeTextHelpers.js
to_page .kt-trunk '.kt-limb .kt-row'
to_page '.kt-limb .kt-row:not([data-soft]):not(.kt-more)' .tp-proof
fits 齐全的主题 eachClaim
no_page_errors "知识库：几样东西齐全的主题页的字和线"
fi

if section 9 按存入顺序看; then
to_kb '&kbpage=whole' knowledgeTextHelpers.js
to_page .kt-trunk '.kt-limb .kt-row'
to_page '.kt-limb .kt-row:not([data-soft]):not(.kt-more)' .tp-dock
to_page '.tp-dock-row button:nth-child(3)' .tp-step
fits 按存入顺序看-第3条
ab eval "document.querySelector('.tp-dock-row button:nth-child(5)').click()" >/dev/null
fits 按存入顺序看-查证
no_page_errors "知识库：按存入顺序看的字和线"
fi

# 跨了年：去年的日期都带着「2026年」，宽出一截（2027-01-01 更新记录的日期压住了右边的字，头一个看到的是用户）
if section 10 跨了年的主题页; then
to_kb '&kbpage=whole&today=2027-01-03' knowledgeTextHelpers.js
to_page .kt-trunk '.kt-limb .kt-row'
to_page '.kt-limb .kt-row:not([data-soft]):not(.kt-more)' .tp-proof
expect "跨了年：更新记录里去年的日期写着年份，正文照样左边对齐（检查自己的准备；防：一行一个样）" "(() => { const rows = [...document.querySelectorAll('.tp-history li')]; \
  return rows.length > 1 && rows.every((one) => one.querySelector('time').textContent.startsWith('2026年')) \
    && new Set(rows.map((one) => Math.round(one.querySelector('div').getBoundingClientRect().left))).size === 1; })()"
fits 跨了年的主题页
no_page_errors "知识库：跨了年的主题页的字和线"
fi
