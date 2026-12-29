# 网页检查：知识库里一路走过去、一路退回来（browserCheck.sh 拼进来跑，自己开页）。开页带 ?sources=all，几个来源的收藏都有。
# 主题页的一句 → 那条收藏的原文、知识库里那一份 → 收藏里那句原话，一步步返回都回到原处；从一个方向的列表走一遍也一样；
# 原话在公众号、网页里的，原版里也标着。
# 图顺手存一份（HIMIND_KN_SHOTS 指到哪就存哪）。每个 ✓ 后面写着它防什么问题。
shots=${HIMIND_KN_SHOTS:-$HIMIND_WEB_SHOTS}
mkdir -p $shots

# 过渡走完、页面停稳
walked() { ab wait --fn "!document.querySelector('.kb-walk')" >/dev/null 2>&1 || true; }
# 进知识库；$1 是页面地址里多带的参数
to_kb() {
  open_shell "?sources=all${1:-}"
  ab wait --fn "!!document.querySelector('.sb-nav [data-kb]')" >/dev/null 2>&1 || true
  ab eval "$S.\$('.sb-nav [data-kb]').click()" >/dev/null
}
# 从整棵树走进「咖啡」，点开头一个写成了正文的主题；$2 是走进去以前先在页面里做的
to_topic() {
  to_kb "${1:-}"
  [[ -z ${2:-} ]] || ab eval "$2" >/dev/null
  ab wait --fn "document.querySelectorAll('.kt-trunk').length > 0" >/dev/null 2>&1 || true
  ab eval "[...document.querySelectorAll('.kt-trunk')].find((el) => el.textContent === '咖啡').click()" >/dev/null
  ab wait --fn "document.querySelectorAll('.kt-limb .kt-row').length > 3" >/dev/null 2>&1 || true
  ab eval "document.querySelector('.kt-limb .kt-row:not([data-soft]):not(.kt-more)').click()" >/dev/null
  ab wait --fn "!!document.querySelector('.tp-art h1') && !!document.querySelector('.tp-proof')" >/dev/null 2>&1 || true
  walked
}
back="document.querySelector('.list-pane [data-act=back], .list-pane .tb button[aria-label^=返回]').click()"
# 主题页现在的样子：滚到哪、点着哪一句、右边列着什么
topic_at="JSON.stringify([Math.round(document.querySelector('.tp-scroll')?.scrollTop ?? -1), \
  document.querySelector('.tp-say[data-on]')?.dataset.claim ?? null, document.querySelector('.tp-proof')?.textContent ?? null])"
# 详情里标黄的那几处接起来（不算空白）
marked="[...(CSS.highlights.get('search-hit') ?? [])].map(String).join('').replace(/\\s/g, '')"
# 开着的菜单里叫这个名字的那一项
pick_menu() {
  ab wait --fn "!!document.querySelector('.menu:not([data-leaving]) [role^=menuitem]')" >/dev/null 2>&1 || true
  ab eval "[...document.querySelectorAll('.menu:not([data-leaving]) [role^=menuitem]')].find((el) => el.textContent.includes('$1')).click()" >/dev/null
}
more="document.querySelector('.list-pane .tb [aria-label=更多]').click()"
sheet_open="!!document.querySelector('.sheet-wrap:not([data-leaving]) .sheet')"

if section 1 从主题页的一句; then
ab set viewport 1440 900 >/dev/null
# 头一条推文的头一句中间夹着一个链接
to_topic '&kbquotes=real' "window.__fakeShell.items.find((item) => item.source === 'x').lead = '先照 https://example.org/grind 里的表磨细一格，冲一杯尝一杯。别的先别动。'"
# 换一句点着、往下滚一截，记下现在的样子
stand_on() {
  ab eval "document.querySelector('.tp-say[data-claim~=$1]').click()" >/dev/null
  ab wait --fn "document.querySelector('.tp-say[data-on]')?.dataset.claim.split(' ').includes('$1') && !!$title" >/dev/null 2>&1 || true
  ab eval "document.querySelector('.tp-scroll').scrollTop = 100" >/dev/null
  steady "$topic_at"
  ab eval "window.__topic = $topic_at" >/dev/null
}
title="document.querySelector('.tp-proof blockquote .tp-entry button')"
stand_on sk3m7qz0002
ab screenshot "$shots/走查-主题页-点着一句.png" >/dev/null 2>&1
ab eval "$title.click()" >/dev/null
expect "右边依据里点那一份的标题：拆成一句句长在知识树上的没有自己的一页，去看那条收藏的原文，点中的就是这一句（防：点不进去；进去了还得自己找是哪一句）" \
  "!!document.querySelector('.or-sheet') && document.querySelector('.or-note[data-on]')?.textContent.includes('只有一条收藏这么说')"
ab eval "$back" >/dev/null
expect "返回：回到主题页，滚到原处、点着原来那一句、右边还是它的依据（防：回来要从头找）" "$topic_at === window.__topic"
walked
# 依据里直接点原话
said="document.querySelector('.tp-proof blockquote p .tp-go')"
ab eval "window.__said = $said.textContent.replace(/\\s/g, ''); $said.click()" >/dev/null
expect "依据里点原话：直接去那条收藏，标黄的就是那一整句，中间夹着链接也不断（防：标到别的话上；有链接、加粗的句子一处都标不出来）" \
  "!document.querySelector('.tp') && $marked === window.__said.replace('https://', '') && !!document.querySelector('.detail-pane .prose a')"
ab eval "$back" >/dev/null
expect "返回：还是走之前的样子（防：点着的那一句丢了）" "$topic_at === window.__topic"
walked
# 从选题那样有自己一页的条目来的一句
stand_on sk3m7qz0005
ab eval "window.__title = $title.textContent; $title.click()" >/dev/null
expect "有自己一页的那一份（选题）：点标题进知识库里那一份（防：看得到出处、点不进去，或者进错一份）" \
  "document.querySelector('.kb-en h1')?.textContent === window.__title && !document.querySelector('.tp')"
ab wait --fn "!!document.querySelector('.kb-en .kb-en-from')" >/dev/null 2>&1 || true
ab eval "window.__entry = document.querySelector('.kb-en h1').textContent" >/dev/null
ab eval "(document.querySelector('.kb-en .kb-quote button') ?? document.querySelector('.kb-en button.kb-en-from')).click()" >/dev/null
expect "那一份里点原话：去那条收藏，打开它、那句话标着黄（防：回去了还得自己找）" \
  "!document.querySelector('.kb-en') && !!document.querySelector('.list-pane [data-item-id][data-selected]') && !!CSS.highlights.get('search-hit')?.size"
ab eval "$back" >/dev/null
expect "返回一步：回到知识库里那一份（防：一下退到别处）" "document.querySelector('.kb-en h1')?.textContent === window.__entry"
walked
ab eval "$back" >/dev/null
expect "再返回一步：回到主题页，滚到原处、点着原来那一句（防：回来要从头找）" "$topic_at === window.__topic"
no_page_errors "知识库：从主题页走过去、退回来"
fi

if section 2 从查阅方向列表的一句; then
ab set viewport 1440 900 >/dev/null
# 用户自己建的「小窍门」：自带的「知识点」长在知识树上，没有自己的列表
to_kb '&kbown'
ab wait --fn "!!document.querySelector('[data-kb-row=d0000000006]')" >/dev/null 2>&1 || true
ab eval "document.querySelector('[data-kb-row=d0000000006]').click()" >/dev/null
ab wait --fn "document.querySelectorAll('.kb-wv').length > 3" >/dev/null 2>&1 || true
ab eval "document.querySelector('.kb-lib-scroll').scrollTop = 260" >/dev/null
steady "Math.round(document.querySelector('.kb-lib-scroll').scrollTop)"
ab eval "window.__list = document.querySelector('.kb-lib-scroll').scrollTop" >/dev/null
ab eval "(() => { const row = [...document.querySelectorAll('.kb-wv')].filter((el) => el.getBoundingClientRect().top > 100)
  .find((el) => el.querySelector('.kb-wv-src b').textContent === '水温差一两度，盲喝分不出来'); row.querySelector('.kb-wv-tops button').click(); })()" >/dev/null
expect "列表里一句连着的主题：走进那个主题（防：线指过去却点不动）" "!!document.querySelector('.tp-art h1') && !!document.querySelector('.tp-proof')"
expect "点着的就是从这一条来的那一句，右边列着它（防：走进来点着的是别的话，还得自己找）" \
  "document.querySelector('.tp-say[data-on]')?.textContent.startsWith('浅烘的豆子要九十二度')
    && [...document.querySelectorAll('.tp-proof .tp-entry')].some((el) => el.textContent.includes('水温差一两度'))"
walked
ab eval "window.__name = document.querySelector('.tp-art h1').textContent" >/dev/null
ab eval "document.querySelector('.tp-proof blockquote .tp-entry button').click()" >/dev/null
expect "主题页再进那一份（防：从列表走来的这一路到这里断了）" "!!document.querySelector('.kb-en h1')"
ab wait --fn "!!document.querySelector('.kb-en .kb-en-from')" >/dev/null 2>&1 || true
ab eval "(document.querySelector('.kb-en .kb-quote button') ?? document.querySelector('.kb-en button.kb-en-from')).click()" >/dev/null
expect "再到那条收藏的原话（防：走到头了到不了原文）" "!!document.querySelector('.list-pane [data-item-id][data-selected]')"
ab eval "$back" >/dev/null
expect "返回：那一份" "!!document.querySelector('.kb-en h1')"
walked
ab eval "$back" >/dev/null
expect "返回：那个主题" "document.querySelector('.tp-art h1')?.textContent === window.__name"
walked
ab eval "$back" >/dev/null
expect "返回：那张列表，还停在原来滚到的地方（防：回来又从头翻）" \
  "!!document.querySelector('.kb-weave') && Math.abs(document.querySelector('.kb-lib-scroll').scrollTop - window.__list) < 2"
no_page_errors "知识库：从列表走过去、退回来"
fi

if section 3 Esc先收最上面那一层; then
ab set viewport 1440 900 >/dev/null
to_topic
# 正在改字
ab eval "$more" >/dev/null
ab wait --fn "!!document.querySelector('.menu')" >/dev/null 2>&1 || true
ab press Escape >/dev/null
menus_gone
check "菜单开着按 Esc：只收菜单，还在这一页（防：菜单收了页也退了）" "!!document.querySelector('.tp-art h1') && !document.querySelector('.menu')"
ab eval "$more" >/dev/null
pick_menu 改名
ab wait --fn "!!document.querySelector('.tp-title-input')" >/dev/null 2>&1 || true
ab press Escape >/dev/null
expect "改名改到一半按 Esc：只收起那个框，还在这一页（防：打的字没了、页也退了）" \
  "!document.querySelector('.tp-title-input') && !!document.querySelector('.tp-art h1')"
# ⌘K
ab press Meta+k >/dev/null
ab wait --fn "!!document.querySelector('.command-palette')" >/dev/null 2>&1 || true
ab press Escape >/dev/null
expect "⌘K 开着按 Esc：只关 ⌘K（防：关面板顺手退了一页）" \
  "!document.querySelector('.palette-wrap:not([data-leaving]) .command-palette') && !!document.querySelector('.tp-art h1')"
# 搜索框里打着字：点底下的放大镜换出来的
ab eval "document.querySelector('.tp-dock-find').click()" >/dev/null
ab wait --fn "!!document.activeElement?.matches('.kt-ask input')" >/dev/null 2>&1 || true
ab press Escape >/dev/null
check "光标在搜索框里按 Esc：先离开框，不退页（防：打到一半整页退走）" \
  "!!document.querySelector('.tp-art h1') && document.activeElement?.tagName !== 'INPUT'"
ab press Escape >/dev/null
expect "什么都没开着按 Esc：退一层，到它挂着的那一层（防：只能用鼠标点返回）" "!document.querySelector('.tp') && !!document.querySelector('.kt-limb')"
walked
ab press Escape >/dev/null
expect "再按一下：退到整棵树" "!!document.querySelector('.kt-trunk') && !document.querySelector('.kt-limb')"
walked
ab press Escape >/dev/null
sleep 0.4
check "整棵树是头一页，再按不动（防：一下退出知识库）" "!!document.querySelector('.kt-trunk') && !!document.querySelector('.sb-nav [data-kb][aria-current]')"
no_page_errors "知识库：Esc 退一层"
fi

if section 4 Esc和小窗; then
ab set viewport 1440 900 >/dev/null
to_kb
ab wait --fn "!!document.querySelector('[data-kb-row=d0000000003]')" >/dev/null 2>&1 || true
ab eval "document.querySelector('[data-kb-row=d0000000003]').click()" >/dev/null
ab wait --fn "!!document.querySelector('.kb-op-open')" >/dev/null 2>&1 || true
ab eval "document.querySelector('.kb-op-open').click()" >/dev/null
ab wait --fn "!!document.querySelector('.kb-en h1')" >/dev/null 2>&1 || true
ab eval "$more" >/dev/null
pick_menu 重新拆解
ab wait --fn "$sheet_open" >/dev/null 2>&1 || true
ab press Escape >/dev/null
expect "小窗开着按 Esc：只关小窗，还在这一条（防：关窗顺手退了一页）" "!($sheet_open) && !!document.querySelector('.kb-en h1')"
ab press Escape >/dev/null
expect "再按一下：退回列表" "!document.querySelector('.kb-en') && !!document.querySelector('.kb-op')"
no_page_errors "知识库：Esc 和小窗"
fi

if section 5 原话在公众号和网页的原版里; then
ab set viewport 1440 900 >/dev/null
# 原版装在单独的框里，标黄由框里那一段做（original-page 的 frameMarks.ts）；假原版和窗口同源，看得到框里面
framed="[...(document.querySelector('.detail-pane .detail-body:not(.detail-ghost) iframe')?.contentWindow.CSS.highlights.get('himind-mark') ?? [])]"
framed="$framed.map(String).join()"
spot="document.querySelector('.detail-pane .detail-body:not(.detail-ghost) [data-mark-spot]')?.getBoundingClientRect()"
in_sight="(() => { const at = $spot; return !!at && at.height > 0 && at.top >= $S.px('--pane-top') && at.bottom < innerHeight - 60 || JSON.stringify(at); })()"
quote="document.querySelector('.tp-proof blockquote p .tp-go')"
from_wechat="window.__fakeShell.items.find((item) => item.source === 'wechat')"
# 主题页一开始点着的那一句，原话来自公众号：换成假原版里靠下的一段
to_topic '&kbquotes=real' "$from_wechat.lead = '第 20 段：检查用的假原版，照微信电脑版文章页的几层摆，字和图都是编的。'"
expect "依据里的原话是公众号那一段（检查自己的准备）" "$quote?.textContent.startsWith('第 20 段')"
ab eval "$quote.click()" >/dev/null
expect "去公众号：原版里标黄的就是那一整句，别的段不标（防：原版里看不出是哪一句）" \
  "$framed === '第 20 段：检查用的假原版，照微信电脑版文章页的几层摆，字和图都是编的' || $framed"
expect "一打开就滚到眼前（防：要自己从头找）" "$in_sight"
no_page_errors "知识库：原话在公众号里"

# 那一条临时换成会动的网页，原话收在网页自己的「展开看」里
to_topic '&kbquotes=real' "$from_wechat.lead = '收在里头的一句，砂糖橘放在竹篮子里。'"
expect "依据里的原话是收起来的那一句（检查自己的准备）" "$quote?.textContent.startsWith('收在里头')"
ab eval "(() => { const F = window.__fakeShell, one = $from_wechat, page = F.items.find((item) => item.source === 'web'), was = F.articles.get(page.id); \
  one.source = 'web'; one.article = page.article; \
  F.articles.set(one.id, { ...was, original: true, page: { ...was.page, live: 'himind-live://example.com.i1/' } }); })()" >/dev/null
ab eval "$quote.click()" >/dev/null
expect "去会动的网页：看的是定格的那一版，收起来的那一块自己展开、标上那一句（防：动的那一版里标不了；收着的看不见，以为没有这句话）" \
  "$framed === '收在里头的一句，砂糖橘放在竹篮子里' || $framed"
expect "也滚到眼前" "$in_sight"
no_page_errors "知识库：原话在网页里"
fi
