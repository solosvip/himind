# 网页检查：知识库的主题页（browserCheck.sh 拼进来跑，自己开页）。开页带 ?sources=all，几个来源的收藏都有。
# 三种窗口大小：题目、来源、依据摆得下、互不压；点句子换依据；点来源看它的原文、去那条收藏，返回回到原处；没写成正文的先列说法。
# 图顺手存一份（HIMIND_KN_SHOTS 指到哪就存哪），改样子时拿来看。每个 ✓ 后面写着它防什么问题。
shots=${HIMIND_KN_SHOTS:-$HIMIND_WEB_SHOTS}
mkdir -p $shots

# 从整棵树走进「咖啡」，点开头一个写成了正文的主题（参数是 [data-soft] 时点没写成的）
open_topic() {
  open_shell "?sources=all"
  ab wait --fn "!!document.querySelector('.sb-nav [data-kb]')" >/dev/null 2>&1 || true
  ab eval "$S.\$('.sb-nav [data-kb]').click()" >/dev/null
  ab wait --fn "document.querySelectorAll('.kt-trunk').length > 0" >/dev/null 2>&1 || true
  ab eval "[...document.querySelectorAll('.kt-trunk')].find((el) => el.textContent === '咖啡').click()" >/dev/null
  ab wait --fn "document.querySelectorAll('.kt-limb .kt-row').length > 3" >/dev/null 2>&1 || true
  ab eval "document.querySelector('.kt-limb .kt-row${1:-:not([data-soft])}:not(.kt-more)').click()" >/dev/null
  ab wait --fn "!!document.querySelector('.tp-art h1')" >/dev/null 2>&1 || true
  # 走进来有过渡：等它走完再量、再拍
  ab wait --fn "!document.querySelector('.kb-walk')" >/dev/null 2>&1 || true
}
# 三栏两两压着的、左右出了页面的
tp_crowded="(() => {
  const page = document.querySelector('.tp').getBoundingClientRect();
  const boxes = ['.tp-src', '.tp-toc', '.tp-art', '.tp > .tp-scroll > .tp-in > .tp-proof']
    .map((at) => [at, document.querySelector(at)?.getBoundingClientRect()]).filter(([, box]) => box);
  const meet = boxes.flatMap(([a, p], i) => boxes.slice(i + 1).filter(([, q]) => Math.min(p.right, q.right) - Math.max(p.left, q.left) > 1
    && Math.min(p.bottom, q.bottom) - Math.max(p.top, q.top) > 1).map(([b]) => a + '×' + b));
  return [...meet, ...boxes.filter(([, box]) => box.left < page.left - 1 || box.right > page.right + 1).map(([at]) => at)];
})()"

for size in 1440x900 1100x700 520x400; do
  ab set viewport ${size%x*} ${size#*x} >/dev/null
  open_topic
  expect "主题页（$size）：题目、正文、这一句的依据都摆出来了（防：点开主题一片空白）" \
    "!!document.querySelector('.tp-art h1')?.textContent && document.querySelectorAll('.tp-say').length > 1 && !!document.querySelector('.tp-proof header b')"
  echo "  压着的、出界的：$(ab eval "JSON.stringify($tp_crowded)" 2>/dev/null | head -c 300)"
  check "主题页（$size）：来源、正文、依据左右不压、不出页面（防：窗口一窄三栏叠在一起）" "JSON.stringify($tp_crowded) === '[]'"
  # 左栏展开完再拍
  sleep 0.6
  ab screenshot "$shots/知识库-主题页-$size.png" >/dev/null 2>&1
  ab eval "window.__before = document.querySelector('.tp-proof').textContent; \
    [...document.querySelectorAll('.tp-say')].find((el) => !el.hasAttribute('data-on')).click()" >/dev/null
  expect "主题页（$size）：点另一句，依据换成那一句的（防：点了没反应、两边对不上号）" \
    "document.querySelector('.tp-proof').textContent !== window.__before && !!document.querySelector('.tp-say[data-on]')"
done

ab set viewport 1440 900 >/dev/null
open_topic
check "宽窗口：左边那束线画出来了、亮着的那一句和依据之间牵着线（防：来源和正文之间一片空白）" \
  "(() => { const c = document.querySelector('.tp-vine'), d = c.getContext('2d').getImageData(0, 0, c.width, c.height).data;
     let n = 0; for (let i = 3; i < d.length; i += 4) if (d[i]) n++; return n > 500 && !!document.querySelector('.tp-thread path'); })()"
check "标题写成一条路，从知识树到它挂着的那一层（防：走进来不知道在哪）" \
  "document.querySelector('.list-pane .tb-crumb')?.textContent.startsWith('知识树咖啡')"
check "工具栏两头到边：「返回」在内容区最左、放大镜在最右（防：收到读一栏的宽，挤在中间）" \
  "(() => { const pane = document.querySelector('.kb-pane').getBoundingClientRect(), [left, right] = ['.tb-title, .tb > :first-child', '.tb-right']
     .map((at) => document.querySelector('.kb-pane ' + at).getBoundingClientRect()); return left.left - pane.left < 80 && pane.right - right.right < 20; })()"
check "左栏展开到这个主题挂着的那一层，那一行标成当前、没藏在收起的组里（防：走进来看不出自己在哪）" \
  "(() => { const row = document.querySelector('.sb-tree [role=treeitem][aria-current]'); return !!row && !row.closest('[inert]')
     && document.querySelector('.list-pane .tb-crumb').textContent.endsWith(row.querySelector('.nav-row-label').textContent); })()"
check "有误那句的绿底只垫字、不铺满整行（防：牵线只剩一小截）" \
  "document.querySelector('.tp-wrong s').getBoundingClientRect().width < document.querySelector('.tp-wrong li').getBoundingClientRect().width - 40"
check "左边来源的图标对在一条线上，查证的网站也有图标（防：名字参差不齐）" \
  "(() => { const xs = [...document.querySelectorAll('.tp-src li .tp-from > span:not(.icon)')].map((el) => Math.round(el.getBoundingClientRect().left));
     return new Set(xs).size === 1 && document.querySelectorAll('.tp-src li[data-site] .icon').length > 0; })()"
check "左边先收藏、再原始出处和第三方，每组写着几条就列着几条（防：数和名单对不上、出处和别人测的混在一起）" \
  "(() => { const heads = [...document.querySelectorAll('.tp-src h4')], says = heads.map((h) => h.textContent);
     const many = (h) => h.nextElementSibling.children.length;
     return says[0] === '来自 ' + many(heads[0]) + ' 条收藏' && heads.slice(1).every((h) => h.textContent.endsWith(' ' + many(h) + ' 处'))
       && says.slice(1, 3).map((one) => one.split(' ')[0]).join() === '原始出处,第三方'; })()"
# 点开有误那一句：它查过两处网页，原话也写着差在哪
ab eval "document.querySelector('.tp-wrong button').click()" >/dev/null
expect "一句的依据：先为什么这么标，再是查过的几处，最后是收藏里的原话（防：先看到一堆原话，不知道能不能信）" \
  "(() => { const says = ['.tp-why', 'ul', 'blockquote'].map((at) => document.querySelector('.tp-proof ' + at));
     return says.every(Boolean) && says.every((el, i) => !i || !!(says[i - 1].compareDocumentPosition(el) & Node.DOCUMENT_POSITION_FOLLOWING)); })()"
check "查过的每一处写着叫什么、是原始出处还是第三方，左边那几处跟着亮（防：只看见一串网址，不知道谁说的）" \
  "(() => { const words = (el) => [...el.querySelectorAll('span:not(.icon), time')].map((one) => one.textContent).join(' ');
     const rows = [...document.querySelectorAll('.tp-proof ul .tp-from')].map(words);
     const lit = [...document.querySelectorAll('.tp-src li[data-site][data-on]')].map((el) => el.textContent);
     return rows.join() === '冲煮说明书 原始出处,咖啡论坛 第三方' && lit.join() === '冲煮说明书,咖啡论坛'; })()"
check "收藏里那句原话下面写着差在哪（防：只说这一句有误，不说原文哪儿不对）" \
  "document.querySelector('.tp-fault')?.previousElementSibling?.tagName === 'P' && document.querySelector('.tp-fault').textContent === '有误说要一分钟，说明书写的是三四十秒'"
ab eval "document.querySelector('.tp-src li[data-site] button').click()" >/dev/null
check "点左边的原始出处，浏览器里开的就是查证时看的那一页（防：点了没反应、开错一页）" \
  "window.__fakeShell.sent.filter((one) => one.type === 'open').at(-1)?.url === 'https://example.org/brewing/bloom' && !!document.querySelector('.tp-art')"
ab eval "(() => { const s = document.querySelector('.tp-scroll'); s.scrollTop = 120; window.__top = s.scrollTop; })()" >/dev/null
ab eval "document.querySelector('.tp-src li button.tp-from').click()" >/dev/null
expect "点左边的收藏：看它的原文，哪句能信（防：看得到出处、点不进去；细的在 knowledgeOriginal.sh）" "!!document.querySelector('.or-sheet')"
back_here() {
  ab eval "document.querySelector('.list-pane [data-act=back], .list-pane .tb button[aria-label^=返回]').click()" >/dev/null
  expect "$1" "!!document.querySelector('.tp-say') && Math.abs(document.querySelector('.tp-scroll').scrollTop - window.__top) < 2"
}
back_here "按「返回」回到主题页，还停在刚才滚到的地方（防：看完原文回来要从头找）"
ab eval "document.querySelector('.tp-proof blockquote button.tp-from').click()" >/dev/null
expect "点依据里的来源：去那条收藏，打开它（防：依据里的原话找不到出自哪一条）" \
  "!document.querySelector('.tp') && !!document.querySelector('.list-pane [data-item-id][data-selected]')"
back_here "从那条收藏按「返回」，也回到刚才滚到的地方"

open_topic '[data-soft]'
expect "还没写成正文的主题：先列说法和相关收藏（防：点开新主题一片空白）" \
  "document.querySelectorAll('.tp-listed li').length > 1 && document.querySelectorAll('.tp-raw li').length > 0"
ab screenshot "$shots/知识库-主题页-还没写成.png" >/dev/null 2>&1
no_page_errors "知识库：主题页"
