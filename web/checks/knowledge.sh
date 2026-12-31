# 网页检查：知识库的知识树和左栏（browserCheck.sh 拼进来跑，自己开页）。开页带 ?sources=all，几个来源的收藏都有。
# 树画出来没有、名字压不压、窄窗口能不能左右滚、主干点开合上记不记得住。每个 ✓ 后面写着它防什么问题。
# 图顺手存一份（HIMIND_KN_SHOTS 指到哪就存哪），改样子时拿来看。
# 切成几段分给几台机器同时跑（lib/sections.zsh），一段别超过二十秒；再加检查放进短的那几段。
shots=${HIMIND_KN_SHOTS:-$HIMIND_WEB_SHOTS}
mkdir -p $shots
# 名字两两之间有没有压在一起的（压过 1 像素以上才算）
crowded="(() => {
  const boxes = [...document.querySelectorAll('.kt-name, .kt-trunk')].filter((el) => el.textContent).map((el) => [el.textContent, el.getBoundingClientRect()]);
  return boxes.flatMap(([a, p], i) => boxes.slice(i + 1).filter(([, q]) => Math.min(p.right, q.right) - Math.max(p.left, q.left) > 1
    && Math.min(p.bottom, q.bottom) - Math.max(p.top, q.top) > 1).map(([b]) => a + '×' + b));
})()"
# 出了树那一块的
outside="(() => {
  const field = document.querySelector('.kt-field').getBoundingClientRect();
  return [...document.querySelectorAll('.kt-name, .kt-trunk, .kt-date, .askbar')].filter((el) => el.textContent || el.matches('.askbar')).filter((el) => {
    const box = el.getBoundingClientRect();
    return box.left < field.left - 1 || box.right > field.right + 1 || box.top < field.top - 1 || box.bottom > field.bottom + 1;
  }).map((el) => el.textContent);
})()"
# 画布上画了东西
painted="(() => { const c = document.querySelector('.kt-canvas'), d = c.getContext('2d').getImageData(0, 0, c.width, c.height).data;
  let n = 0; for (let i = 3; i < d.length; i += 4) if (d[i]) n++; return n > 2000; })()"

# 换页有过渡：拍走进去以后的图，先等它走完
arrived() { ab wait --fn "!document.querySelector('.kb-walk')" >/dev/null 2>&1 || true; }
# 四周的字不压树上的名字
covered="(() => {
  const around = [...document.querySelectorAll('.kt-intro p, .kt-intro h2, .kt-intro button, .kt-legend li, .askbar')].map((el) => el.getBoundingClientRect());
  return [...document.querySelectorAll('.kt-name, .kt-trunk')].filter((el) => el.textContent).filter((el) => {
    const p = el.getBoundingClientRect();
    return around.some((q) => Math.min(p.right, q.right) - Math.max(p.left, q.left) > 1 && Math.min(p.bottom, q.bottom) - Math.max(p.top, q.top) > 1);
  }).map((el) => el.textContent);
})()"
# 主干那一页的：两两压着的、出界的、标题里那一串
limb_crowded="(() => {
  const boxes = [...document.querySelectorAll('.kt-limb .kt-group, .kt-limb .kt-row, .kt-limb-name, .kt-say')]
    .map((el) => [el.textContent.slice(0, 8), el.getBoundingClientRect()]);
  return boxes.flatMap(([a, p], i) => boxes.slice(i + 1).filter(([, q]) => Math.min(p.right, q.right) - Math.max(p.left, q.left) > 1
    && Math.min(p.bottom, q.bottom) - Math.max(p.top, q.top) > 1).map(([b]) => a + '×' + b));
})()"
limb_out="(() => {
  const page = document.querySelector('.kt-limb').getBoundingClientRect();
  return [...document.querySelectorAll('.kt-limb .kt-group, .kt-limb .kt-row, .kt-limb-name, .askbar')]
    .filter((el) => { const box = el.getBoundingClientRect(); return box.left < page.left - 1 || box.right > page.right + 1; })
    .map((el) => el.textContent.slice(0, 8));
})()"
crumb="document.querySelector('.list-pane .tb-crumb')?.textContent"
# 「冲煮」那根茎最上面一片叶子在哪：名字下面那一截
leaf="(() => { const r = [...document.querySelectorAll('.kt-name')].find((el) => el.textContent === '冲煮').getBoundingClientRect();
  return Math.round(r.left + r.width / 2) + ' ' + Math.round(r.bottom + 18); })()"
# 小卡整张在树那一块里，不压着提问的框
card_fits="(() => { const c = document.querySelector('.kt-peek').getBoundingClientRect(), f = document.querySelector('.kt-field').getBoundingClientRect(),
  a = document.querySelector('.askbar').getBoundingClientRect();
  return c.left >= f.left && c.right <= f.right && c.top >= f.top && c.bottom <= a.top; })()"

if section 1 整棵树; then
ab set viewport 1440 900 >/dev/null
open_shell "?sources=all"
ab wait --fn "!!document.querySelector('.sb-nav [data-kb]')" >/dev/null 2>&1 || true
ab eval "$S.\$('.sb-nav [data-kb]').click()" >/dev/null
expect "打开知识库：整棵树画出来了（防：接线接漏了，一片空白）" "document.querySelectorAll('.kt-name').length > 10 && document.querySelector('.kt-canvas').width > 0"
check "线和叶子真画到画布上了（防：颜色读不出来，画布是空的）" "$painted"
check "标题靠着内容区的左上角（防：按居中的那一栏排，标题悬在半当中）" \
  "document.querySelector('.list-pane .tb-h').getBoundingClientRect().left - document.querySelector('.kt').getBoundingClientRect().left < 80"
check "树上的名字彼此不压（防：主题一多就叠成一团）" "JSON.stringify($crowded) === '[]'"
check "名字和日期都在树那一块里（防：靠边的被切掉一半）" "JSON.stringify($outside) === '[]'"
check "侧栏换成知识库自己的：知识树、最近更新、待归类三行，下面是主干" \
  "[...document.querySelectorAll('.sb-fix .nav-row-label')].map((el) => el.textContent).join() === '知识树,最近更新,待归类' \
    && !!document.querySelector('.sb-tree [role=treeitem]')"
check "左上角写着一共多少、最近更新四个；右上角是图例（防：四周几样漏了）" \
  "/条收藏 · \\d+ 个主题/.test(document.querySelector('.kt-intro').textContent) && document.querySelectorAll('.kt-intro li').length === 4 \
    && document.querySelectorAll('.kt-legend li').length === 5"
check "字旁边的小叶子整片画在框里（防：两边被切掉，看着像一颗心）" \
  "[...document.querySelectorAll('.kt-leaf')].every((s) => { const b = s.querySelector('path').getBBox(), v = s.viewBox.baseVal; \
  return b.x >= v.x && b.y >= v.y && b.x + b.width <= v.x + v.width && b.y + b.height <= v.y + v.height; }) && !!document.querySelector('.kt-leaf')"
check "树上的名字不钻到四周那几样底下（防：说明盖住主题名）" "JSON.stringify($covered) === '[]'"
check "标题后面是主题数那颗小圆牌（防：和别的来源页不一样）" \
  "document.querySelector('.list-pane .tb-title .count')?.textContent === document.querySelectorAll('.kt-intro b')[1].textContent"
check "树上的名字一个颜色（防：新的名字再绿一遍，整棵花掉）" \
  "new Set([...document.querySelectorAll('.kt-name, .kt-trunk')].map((el) => getComputedStyle(el).color)).size === 1"
check "组名右边的三角平时不露；主干前面的三角和上面三个图标在一条中线上（防：多一个杂点、对不齐）" \
  "(() => { const mid = (el) => { const b = el.getBoundingClientRect(); return b.left + b.width / 2; };
     return getComputedStyle(document.querySelector('.sb-pack > .icon')).opacity === '0'
       && Math.abs(mid(document.querySelector('.sb-fold > .icon')) - mid(document.querySelector('.sb-fix .nav-row .icon'))) < 1; })()"
ab eval "document.querySelector('.list-pane .tb button[aria-label=在知识库中搜索]').click()" >/dev/null
expect "右上角的放大镜：光标进底下的框，放着「知识库」（防：点了没反应，搜的不是知识库）" \
  "document.activeElement === document.querySelector('.askbar input') && document.querySelector('.askbar-chip')?.textContent === '知识库'"
check "框里没字：右边那颗按不动（防：空着也能搜）" "document.querySelector('.askbar-go').disabled"
asked="getComputedStyle(document.querySelector('.askbar-go')).backgroundColor"
quiet=$(ab eval "$asked" 2>/dev/null)
ab keyboard type "水温" >/dev/null
expect "框里有字了，右边那颗才亮成主色（防：空着就比框里的字还抢眼）" "$asked !== $quiet && !document.querySelector('.askbar-go').disabled"
ab eval "document.activeElement.select()" >/dev/null
ab press Backspace >/dev/null
check "删空了：右边那颗又灰回去（防：空着还能按）" "document.querySelector('.askbar-go').disabled"
ab eval "document.activeElement.blur()" >/dev/null
ab screenshot "$shots/知识树-1440.png" >/dev/null 2>&1

# 主干点三角展开，重开还记着
ab eval "document.querySelector('.sb-tree .sb-fold').click()" >/dev/null
expect "点主干前面的三角：下面的分支出来了" "document.querySelector('.sb-tree [role=treeitem]').getAttribute('aria-expanded') === 'true'"
ab screenshot "$shots/知识树-展开.png" >/dev/null 2>&1
open_shell "?sources=all"
ab wait --fn "!!document.querySelector('.sb-nav [data-kb]')" >/dev/null 2>&1 || true
ab eval "$S.\$('.sb-nav [data-kb]').click()" >/dev/null
expect "整页重开：展开过的主干还开着（防：每回打开都要重新点）" "document.querySelector('.sb-tree [role=treeitem]')?.getAttribute('aria-expanded') === 'true'"

ab set viewport 1100 700 >/dev/null
sleep 0.5
check "窗口缩小：树照新的大小重排，名字还是不压" "JSON.stringify($crowded) === '[]' && JSON.stringify($outside) === '[]' && JSON.stringify($covered) === '[]'"
ab screenshot "$shots/知识树-1100.png" >/dev/null 2>&1
ab set viewport 520 400 >/dev/null
sleep 0.5
check "最小的窗口：名字不硬挤、也不顶出画面，树比窗口大就滚着看（防：小窗口里只剩几根线，叶子和名字看不见）" \
  "JSON.stringify($crowded) === '[]' && JSON.stringify($outside) === '[]' \
    && document.querySelector('.kt-scroll').scrollHeight > document.querySelector('.kt-scroll').clientHeight"
ab screenshot "$shots/知识树-520.png" >/dev/null 2>&1
no_page_errors "知识库：整棵树"
fi

# 没有分支的主干：名字正对着自己那一枝，底边挨着叶子
crowned="(() => {
  const mid = (box) => box.left + box.width / 2, stems = [...document.querySelectorAll('.kt-name')].map((el) => [el.dataset.walk, el.getBoundingClientRect()]);
  return [...document.querySelectorAll('.kt-trunk')].flatMap((el) => {
    const name = el.getBoundingClientRect(), stem = stems.find(([id]) => id === el.dataset.walk)?.[1];
    return stem && Math.abs(mid(name) - mid(stem)) < 1 && Math.abs(name.bottom - stem.bottom) < 1 ? [] : [el.textContent];
  });
})()"

if section 2 两棵大的; then
# 换两棵大的：根多、分支多、名字长短中英混着；主题三千个时叶子换成一片一个下级分支。三种大小都不许压
for kind in big huge; do
  ab set viewport 1440 900 >/dev/null
  open_shell "?sources=all&kbtree=$kind"
  ab wait --fn "!!document.querySelector('.sb-nav [data-kb]')" >/dev/null 2>&1 || true
  ab eval "$S.\$('.sb-nav [data-kb]').click()" >/dev/null
  expect "大树（$kind）画出来了：八根主干（防：名字一多就画不出）" "document.querySelectorAll('.kt-trunk').length === 8"
  for size in 1440x900 1100x700 520x400; do
    ab set viewport ${size%x*} ${size#*x} >/dev/null
    sleep 0.6
    # 窗口比树矮时框钉在窗口里，滚到底树根才淌到它两边
    ab eval "(() => { const s = document.querySelector('.kt-scroll'); s.scrollTop = s.scrollHeight; })()" >/dev/null
    # 图先存下，没过也看得到是什么样
    ab screenshot "$shots/知识树-$kind-$size.png" >/dev/null 2>&1
    echo "  压着的、出界的、钻到说明底下的：$(ab eval "JSON.stringify([$crowded, $outside, $covered])" 2>/dev/null)"
    check "大树（$kind，$size）：名字之间不压、不出画面、不钻到四周那几样底下（防：根多名长时叠成一团）" \
      "JSON.stringify($crowded) === '[]' && JSON.stringify($outside) === '[]' && JSON.stringify($covered) === '[]'"
  done
done
no_page_errors "知识库：两棵大的"
fi

if section 3 两倍屏和主干那一页; then
# 视网膜屏（两倍）：画布的像素翻倍，画出来的大小不变
ab set viewport 1440 900 2 >/dev/null
open_shell "?sources=all"
ab wait --fn "!!document.querySelector('.sb-nav [data-kb]')" >/dev/null 2>&1 || true
ab eval "$S.\$('.sb-nav [data-kb]').click()" >/dev/null
expect "两倍屏上树画出来了（防：换块屏幕就空白）" "document.querySelectorAll('.kt-trunk').length === 4 && document.querySelector('.kt-canvas').width > 0"
check "两倍屏上画布和树一样大、像素是两倍（防：整棵树放大一倍、线和名字对不上）" \
  "(() => { const c = document.querySelector('.kt-canvas'), f = document.querySelector('.kt-field');
     return c.getBoundingClientRect().width === f.clientWidth && c.width === f.clientWidth * 2; })()"
ab screenshot "$shots/知识树-两倍屏.png" >/dev/null 2>&1
ab set viewport 1440 900 1 >/dev/null

# 主干那一页：从树上点进去
for size in 1440x900 1100x700 520x400; do
  ab set viewport ${size%x*} ${size#*x} >/dev/null
  open_shell "?sources=all&kbtree=big"
  ab wait --fn "!!document.querySelector('.sb-nav [data-kb]')" >/dev/null 2>&1 || true
  ab eval "$S.\$('.sb-nav [data-kb]').click()" >/dev/null
  ab wait --fn "document.querySelectorAll('.kt-trunk').length > 0" >/dev/null 2>&1 || true
  ab eval "[...document.querySelectorAll('.kt-trunk')].find((el) => el.textContent === '咖啡').click()" >/dev/null
  expect "主干那一页（$size）：点树上的主干名走进去，一行一个主题，标题写成「知识树 › 咖啡」（防：点了没反应、走进去不知道在哪）" \
    "document.querySelectorAll('.kt-limb .kt-row').length > 3 && document.querySelectorAll('.kt-limb .kt-tile').length > 0 && $crumb === '知识树咖啡'"
  arrived
  ab screenshot "$shots/知识树-主干-$size.png" >/dev/null 2>&1
  echo "  压着的、出界的：$(ab eval "JSON.stringify([$limb_crowded, $limb_out])" 2>/dev/null | head -c 400)"
  check "主干那一页（$size）：组名、每一行、左边竖写的名字两两不压，不出页面（防：名字长了叠成一团）" \
    "JSON.stringify($limb_crowded) === '[]' && JSON.stringify($limb_out) === '[]'"
done
no_page_errors "知识库：两倍屏和主干那一页"
fi

if section 4 走进分支和长名单; then
ab set viewport 1100 700 >/dev/null
open_shell "?sources=all&kbtree=big"
ab wait --fn "!!document.querySelector('.sb-nav [data-kb]')" >/dev/null 2>&1 || true
ab eval "$S.\$('.sb-nav [data-kb]').click()" >/dev/null
ab wait --fn "document.querySelectorAll('.kt-trunk').length > 0" >/dev/null 2>&1 || true
ab eval "[...document.querySelectorAll('.kt-trunk')].find((el) => el.textContent === '咖啡').click()" >/dev/null
ab wait --fn "document.querySelectorAll('.kt-limb .kt-group').length > 0" >/dev/null 2>&1 || true
ab eval "document.querySelector('.kt-limb .kt-scroll').scrollTop = 120" >/dev/null
ab eval "document.querySelector('.kt-limb .kt-group').click()" >/dev/null
expect "点组名再走进一层，标题多一段（防：只能走一层）" "$crumb.startsWith('知识树咖啡') && $crumb.length > 5"
arrived
ab screenshot "$shots/知识树-分支.png" >/dev/null 2>&1
ab eval "document.querySelector('.list-pane .tb button[aria-label^=返回]').click()" >/dev/null
expect "按「返回」回到主干那一页，还停在刚才滚到的地方（防：返回后从头找）" \
  "$crumb === '知识树咖啡' && Math.abs(document.querySelector('.kt-limb .kt-scroll').scrollTop - 120) < 2"
ab eval "document.querySelector('.list-pane .tb-crumb button').click()" >/dev/null
expect "点标题里的「知识树」回到整棵树（防：走进去出不来）" "document.querySelectorAll('.kt-trunk').length > 0 && !document.querySelector('.kt-limb')"

# 最里面那一层名单很长：只画看得见的那一截，滚到底最后一行露在底下的框上头
ab set viewport 1100 700 >/dev/null
open_shell "?sources=all&kbtree=huge"
ab wait --fn "!!document.querySelector('.sb-nav [data-kb]')" >/dev/null 2>&1 || true
ab eval "$S.\$('.sb-nav [data-kb]').click()" >/dev/null
ab wait --fn "document.querySelectorAll('.kt-trunk').length > 0" >/dev/null 2>&1 || true
ab eval "[...document.querySelectorAll('.kt-trunk')].find((el) => el.textContent === '咖啡').click()" >/dev/null
ab wait --fn "document.querySelectorAll('.kt-limb .kt-group').length > 0" >/dev/null 2>&1 || true
ab eval "[...document.querySelectorAll('.kt-group span')].find((el) => el.textContent === '冲煮').click()" >/dev/null
ab wait --fn "[...document.querySelectorAll('.kt-group span')].some((el) => el.textContent === '冲煮入门')" >/dev/null 2>&1 || true
ab eval "[...document.querySelectorAll('.kt-group span')].find((el) => el.textContent === '冲煮入门').click()" >/dev/null
ab wait --fn "document.querySelector('.list-pane .tb-crumb')?.textContent.endsWith('冲煮入门')" >/dev/null 2>&1 || true
ab eval "(() => { const s = document.querySelector('.kt-limb .kt-scroll'); s.scrollTop = s.scrollHeight; })()" >/dev/null
expect "长名单滚到底：最后一行整个露在底下的框上头（防：最后几个主题被挡住、点不到）" \
  "(() => { const rows = [...document.querySelectorAll('.kt-limb .kt-row')], ask = document.querySelector('.askbar').getBoundingClientRect();
     return rows.length > 0 && Math.max(...rows.map((el) => el.getBoundingClientRect().bottom)) < ask.top; })()"
check "长名单只画看得见的那一截（防：几百个主题时页面卡）" \
  "document.querySelectorAll('.kt-limb .kt-row').length < 30 && document.querySelectorAll('.kt-limb .kt-tile').length <= 4"
arrived
ab screenshot "$shots/知识树-长名单到底.png" >/dev/null 2>&1
ab eval "document.querySelector('.kt-limb .kt-scroll').scrollTop = 800" >/dev/null
ab screenshot "$shots/知识树-长名单中间.png" >/dev/null 2>&1
no_page_errors "知识库：走进分支和长名单"
fi

if section 5 停在叶子上和走进去的过渡; then
# 停在叶子上出小卡。叶子在名字下面那一截：指针移到「冲煮」那根茎名字下面
ab set viewport 1440 900 >/dev/null
open_shell "?sources=all"
ab wait --fn "!!document.querySelector('.sb-nav [data-kb]')" >/dev/null 2>&1 || true
ab eval "$S.\$('.sb-nav [data-kb]').click()" >/dev/null
ab wait --fn "document.querySelectorAll('.kt-name').length > 10" >/dev/null 2>&1 || true
at=$(ab eval "$leaf"); ab mouse move ${=at//\"/} >/dev/null
expect "停在叶子上：出小卡，上面是这根茎的主题名单，指着的那一个写着一句话和收藏（防：非得点进去才知道是什么）" \
  "!!document.querySelector('.kt-peek[data-list] li[data-on]') && !!document.querySelector('.kt-peek-one .tp-from')"
check "别的名字退下去，指着的那根留着（防：看不出卡说的是哪一根）" \
  "getComputedStyle(document.querySelector('.kt-name[data-hot]')).opacity === '1' \
    && [...document.querySelectorAll('.kt-name:not([data-hot])')].every((el) => getComputedStyle(el).opacity === '0.26')"
sleep 0.4
check "卡在树那一块里、不盖住提问的框（防：卡半截在外面，框点不着）" "$card_fits"
check "名单上头那根线和下面那根左右对齐（防：一长两短）" \
  "(() => { const h = document.querySelector('.kt-peek[data-list] h3').getBoundingClientRect(),
     o = document.querySelector('.kt-peek-one').getBoundingClientRect(); return h.left === o.left && h.right === o.right; })()"
ab screenshot "$shots/知识树-小卡.png" >/dev/null 2>&1
ab mouse move 700 880 >/dev/null
expect "移开：卡收掉、树照原样（防：卡一直挂着挡住别的）" "!document.querySelector('.kt-peek') && !document.querySelector('.kt-field[data-hot]')"
at=$(ab eval "$leaf"); ab mouse move ${=at//\"/} >/dev/null
ab wait --fn "!!document.querySelector('.kt-peek li[data-on]')" >/dev/null 2>&1 || true
ab eval "window.__leaf = document.querySelector('.kt-peek li[data-on] span').textContent" >/dev/null
ab mouse down >/dev/null; ab mouse up >/dev/null
expect "点在叶子上：走进那一个主题，不是走进整个分支（防：点哪片都进同一页）" "document.querySelector('.tp-art h1')?.textContent === window.__leaf"
no_page_errors "知识库：停在叶子上"

# 走进去的过渡：换页时盖一张画布走过去，走完撤掉；开了「减弱动态效果」直接换
ab set viewport 1440 900 >/dev/null
open_shell "?sources=all"
ab wait --fn "!!document.querySelector('.sb-nav [data-kb]')" >/dev/null 2>&1 || true
ab eval "$S.\$('.sb-nav [data-kb]').click()" >/dev/null
ab wait --fn "document.querySelectorAll('.kt-trunk').length > 0" >/dev/null 2>&1 || true
ab eval "[...document.querySelectorAll('.kt-trunk')].find((el) => el.textContent === '咖啡').click();
  setTimeout(() => { const c = document.querySelector('.kb-walk');
    window.__mid = !!c && c.isConnected && c.getBoundingClientRect().width > 100 && c.parentElement.classList.contains('scroller'); }, 250);
  window.__walking = (() => { const c = document.querySelector('.kb-walk'); if (!c) return false;
    const d = c.getContext('2d').getImageData(0, 0, c.width, c.height).data; let n = 0;
    for (let i = 3; i < d.length; i += 4) if (d[i]) n++; return n > 2000; })()" >/dev/null
check "走进主干：旧页的线和名字停在一张画布上、接着走过去（防：页面硬切，看不出从哪走到哪）" "window.__walking === true"
ab wait --fn "window.__mid !== undefined" >/dev/null 2>&1 || true
ab screenshot "$shots/知识树-走进主干.png" >/dev/null 2>&1
check "走到一半：画布还在页面上、垫在新页底下（防：换页时整栏重建把画布一起带走，只剩文字淡进来）" "window.__mid === true"
expect "走完画布撤掉，新页自己的线和名字露出来（防：画布一直盖着，新页是空的）" \
  "!document.querySelector('.kb-walk') && !('kbWalking' in document.documentElement.dataset) && document.querySelectorAll('.kt-limb .kt-row').length > 3"
ab eval "document.querySelector('.kt-limb .kt-row:not([data-soft]):not(.kt-more)').click()" >/dev/null
sleep 0.3
ab screenshot "$shots/知识树-走进主题.png" >/dev/null 2>&1
expect "走进主题也走完了（防：主题页的题目一直藏着）" \
  "!document.querySelector('.kb-walk') && getComputedStyle(document.querySelector('.tp-art h1')).visibility === 'visible'"
ab eval "document.querySelector('.list-pane .tb button[aria-label^=返回]').click()" >/dev/null
sleep 0.3
ab screenshot "$shots/知识树-走回来.png" >/dev/null 2>&1
arrived
ab set media light reduced-motion >/dev/null
ab eval "document.querySelector('.list-pane .tb-crumb button').click(); window.__walking = !!document.querySelector('.kb-walk')" >/dev/null
check "开了「减弱动态效果」：直接换页，不走（防：看着晕的人被晃）" \
  "window.__walking === false && matchMedia('(prefers-reduced-motion: reduce)').matches"
ab set media light >/dev/null
ab eval "document.querySelector('[data-kb-row=waiting]').click(); window.__walking = !!document.querySelector('.kb-walk')" >/dev/null
check "换到待归类：当场没有画布（防：那一页不交自己的样子，旧页的画白盖着等超时）" "window.__walking === false"
no_page_errors "知识库：走进去走回来"
fi

if section 6 一处挂着二十个主题和树只排一回; then
ab set viewport 1440 900 >/dev/null
open_shell "?sources=all&kbtree=flat"
ab wait --fn "!!document.querySelector('.sb-nav [data-kb]')" >/dev/null 2>&1 || true
# 数整棵树画了几回：画一回先擦一回
ab eval "(() => { const pen = CanvasRenderingContext2D.prototype, wipe = pen.clearRect; window.__drawn = 0;
  pen.clearRect = function (...at) { if (this.canvas.matches('.kt-canvas')) window.__drawn++; return wipe.apply(this, at); }; })()" >/dev/null
ab eval "$S.\$('.sb-nav [data-kb]').click()" >/dev/null
expect "有一处直接挂着二十个主题：树画出来了" "document.querySelectorAll('.kt-name').length > 10"
steady "window.__drawn"
check "打开知识树：同样的大小浏览器报两回，树只排一回、只画一回（防：整棵树白排一遍，打开慢一倍）" "window.__drawn === 1 || '画了 ' + window.__drawn + ' 回'"
ab set viewport 1240 800 >/dev/null
expect "窗口真变了大小才重排（防：省过了头，树还是原来的大小）" \
  "window.__drawn > 1 && document.querySelector('.kt-field').offsetWidth === document.querySelector('.kt-scroll').clientWidth"
ab set viewport 1440 900 >/dev/null
steady "document.querySelector('.kt-field').offsetWidth + window.__drawn"
at=$(ab eval "$leaf"); ab mouse move ${=at//\"/} >/dev/null
expect "叶子只画十二片，小卡说的是真的总数，列不下的另写一句（防：二十个主题说成十二个）" \
  "(() => { const card = document.querySelector('.kt-peek[data-list]'); if (!card?.querySelector('.kt-peek-one .tp-from')) return false;
     const said = [card.querySelector('h3 span'), card.querySelector(':scope > small')].map((el) => el?.textContent).join('，');
     return (said === '20 个主题，还有 8 个' && card.querySelectorAll('.kt-peek-list li').length === 12) || said; })()"
check "读屏念的也是真的总数" "document.querySelector('.kt-name[data-hot]').getAttribute('aria-label').endsWith('等 20 个主题')"
sleep 0.4
check "名单长、又多一句的卡也整张在里面、不压着提问的框" "$card_fits"
check "「还有几个」和上下两根线左右对齐（防：一行歪在边上）" \
  "(() => { const card = document.querySelector('.kt-peek');
     const [a, b, c] = ['h3', ':scope > small', '.kt-peek-one'].map((css) => card.querySelector(css).getBoundingClientRect());
     return a.left === b.left && b.left === c.left && a.bottom < b.top && b.bottom < c.top; })()"
ab screenshot "$shots/知识树-小卡-二十个.png" >/dev/null 2>&1
no_page_errors "知识库：一处挂着二十个主题"
fi

if section 7 主干都没有分支; then
ab set viewport 1440 900 >/dev/null
open_shell "?sources=all&kbtree=bare"
ab wait --fn "!!document.querySelector('.sb-nav [data-kb]')" >/dev/null 2>&1 || true
ab eval "$S.\$('.sb-nav [data-kb]').click()" >/dev/null
expect "十四根主干都没有分支：一根一枝，枝上不写「其他」（防：头一回自己长出来的树，每一枝上都写着「其他」）" \
  "document.querySelectorAll('.kt-trunk').length === 14 && [...document.querySelectorAll('.kt-name')].map((el) => el.textContent).join('') === ''"
for size in 1440x900 1100x700 520x400; do
  ab set viewport ${size%x*} ${size#*x} >/dev/null
  sleep 0.6
  ab eval "(() => { const s = document.querySelector('.kt-scroll'); s.scrollTop = s.scrollHeight; })()" >/dev/null
  ab screenshot "$shots/知识树-没有分支-$size.png" >/dev/null 2>&1
  check "没有分支的树（$size）：主干的名字正对着自己那一枝（防：名字另排一行，看不出哪个名字是哪一枝的）" "JSON.stringify($crowned) === '[]' || JSON.stringify($crowned)"
  check "没有分支的树（$size）：名字之间不压、不出画面、不钻到四周那几样底下" \
    "JSON.stringify([$crowded, $outside, $covered]) === '[[],[],[]]' || JSON.stringify([$crowded, $outside, $covered])"
done
ab set viewport 1440 900 >/dev/null
sleep 0.6
ab mouse move 700 40 >/dev/null
at=$(ab eval "(() => { const r = [...document.querySelectorAll('.kt-trunk')].find((el) => el.textContent === '骑车').getBoundingClientRect();
  return Math.round(r.left + r.width / 2) + ' ' + Math.round(r.top + 12); })()")
ab mouse move ${=at//\"/} >/dev/null
expect "停在主干的名字上：出它的小卡，写着几个主题（防：名字下面就是叶子，停上去却没反应）" \
  "document.querySelector('.kt-peek[data-list] h3')?.textContent === '骑车9 个主题' || document.querySelector('.kt-peek')?.textContent"
ab eval "[...document.querySelectorAll('.kt-trunk')].find((el) => el.textContent === '骑车').click()" >/dev/null
expect "点主干的名字：走进那一根，主题全在" "$crumb?.endsWith('骑车') && document.querySelectorAll('.kt-limb .kt-row').length >= 9"
no_page_errors "知识库：主干都没有分支"
fi
