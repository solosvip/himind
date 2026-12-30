# 网页检查：知识库的五种列表和条目页（browserCheck.sh 拼进来跑，自己开页）。开页带 ?sources=all，几个来源的收藏都有。
# 图顺手存一份（HIMIND_KN_SHOTS 指到哪就存哪），改样子时拿来和定稿并排看。每个 ✓ 后面写着它防什么问题。
# 要开四十来回页面，连成一串要一百来秒，拖住整份网页检查（2026-12-23）；所以切成几段（lib/sections.zsh），分给几台机器同时跑。
# 再加检查放进短的那几段，一段别超过二十秒。
# 自带的「知识点」长在知识树上，没有自己的列表和条目页；查阅那一种用用户自己建的「小窍门」看（页面地址带 &kbown 才有它）。
shots=${HIMIND_KN_SHOTS:-$HIMIND_WEB_SHOTS}
mkdir -p $shots
tips=d0000000006

# 从左栏「知识库」那一组点开一个方向的列表：$1 是方向号，$2 是页面地址里多带的参数
open_list() {
  open_shell "?sources=all${2:-}"
  ab wait --fn "!!document.querySelector('.sb-nav [data-kb]')" >/dev/null 2>&1 || true
  ab eval "$S.\$('.sb-nav [data-kb]').click()" >/dev/null
  ab wait --fn "!!document.querySelector('[data-kb-row=$1]')" >/dev/null 2>&1 || true
  ab eval "document.querySelector('[data-kb-row=$1]').click()" >/dev/null
  # 一条都没有时没有 .kb-lib，是一句说明（.empty-state）：只等前一样，每回白等满二十五秒（2026-12-23）
  ab wait --fn "!!document.querySelector('.kb-lib, .list-pane .empty-state')" >/dev/null 2>&1 || true
}
# $1 选中的这些东西里，两两压着的几个、伸出滚动区左右的几个
kb_crowded() {
  print -r -- "(() => {
  const page = document.querySelector('.kb-lib-scroll').getBoundingClientRect();
  const boxes = [...document.querySelectorAll('$1')].map((el) => el.getBoundingClientRect()).filter((b) => b.width && b.height);
  const over = boxes.filter((a, i) => boxes.slice(i + 1).some((b) => Math.min(a.right, b.right) - Math.max(a.left, b.left) > 1
    && Math.min(a.bottom, b.bottom) - Math.max(a.top, b.top) > 1)).length;
  return [over, boxes.filter((b) => b.left < page.left - 1 || b.right > page.right + 1).length];
})()"
}

# 三种窗口大小各开一回：$1 是「方向号 叫法 摆出来的是什么」，$2 是页面地址里多带的参数
list_fits() {
  local -a parts; parts=(${=1})
  local size
  for size in 1440x900 1100x700 520x400; do
    ab set viewport ${size%x*} ${size#*x} >/dev/null
    open_list $parts[1] "${2:-}"
    expect "$parts[2]（$size）：摆出来了（防：点开一片空白）" "document.querySelectorAll('$parts[3]').length > 2"
    sleep 0.6
    check "$parts[2]（$size）：一条一条不压、不出页面（防：高度估错，叠在一起）" "JSON.stringify($(kb_crowded $parts[3])) === '[0,0]'"
    check "$parts[2]（$size）：工具栏右边那一组不出窗口（防：窄了按钮被挤到屏幕外）" \
      "document.querySelector('.list-pane .tb-right').getBoundingClientRect().right <= innerWidth"
    ab screenshot "$shots/知识库-$parts[2]-$size.png" >/dev/null 2>&1
  done
}

# 三种窗口大小各开一回：$1 是「方向号 叫法 从列表点哪里进去」，$2 是页面地址里多带的参数
entry_fits() {
  local -a parts; parts=(${=1})
  local size
  for size in 1440x900 1100x700 520x400; do
    ab set viewport ${size%x*} ${size#*x} >/dev/null
    open_list $parts[1] "${2:-}"
    ab wait --fn "!!document.querySelector('$parts[3]')" >/dev/null 2>&1 || true
    ab eval "document.querySelector('$parts[3]').click()" >/dev/null
    expect "$parts[2]条目页（$size）：点一条进得去（防：点了没反应）" "!!document.querySelector('.kb-en h1')"
    sleep 0.6
    check "$parts[2]条目页（$size）：几栏互相不压、左右不出页面（防：窄了叠在一起）" \
      "JSON.stringify($kb_columns) === '[0,0]' && document.querySelector('.kb-lib-scroll').scrollWidth <= document.querySelector('.kb-lib-scroll').clientWidth"
    [[ $size != 1440x900 ]] || check "$parts[2]条目页（$size）：右边那一栏离窗口边 16（防：三栏挤在中间，右边空一大截）" "(() => {
      const side = document.querySelector('.kb-en-side:not(:empty)'), page = document.querySelector('.kb-lib-scroll');
      return !side || Math.round(page.getBoundingClientRect().left + page.clientWidth - side.getBoundingClientRect().right) === 16;
    })()"
    ab screenshot "$shots/知识库-$parts[2]条目-$size.png" >/dev/null 2>&1
  done
}

kb_menu="((text) => [...document.querySelectorAll('.menu:not([data-leaving]) [role=menuitem]')].find((m) => m.textContent.includes(text)))"
# 右边三样（来源、正文、旁边那一栏）两两压着几对
kb_columns="$(kb_crowded '.kb-en-src, .kb-en-art, .kb-en-side:not(:empty)')"

if section 1 提示词墙; then
for size in 1440x900 1100x700 520x400; do
  ab set viewport ${size%x*} ${size#*x} >/dev/null
  open_list d0000000002
  expect "提示词墙（$size）：卡片摆出来了，组名写在左边（防：点开一片空白）" \
    "document.querySelectorAll('.kb-card').length > 3 && !!document.querySelector('.kb-shelf span')?.textContent"
  sleep 0.6
  check "提示词墙（$size）：卡片两两不压、不出页面（防：高度估错，叠在一起）" "JSON.stringify($(kb_crowded .kb-card)) === '[0,0]'"
  ab screenshot "$shots/知识库-提示词墙-$size.png" >/dev/null 2>&1
done

ab set viewport 1440 900 >/dev/null
open_list d0000000002
check "工具栏写着方向名和条数（防：走进来不知道在哪一张列表）" \
  "document.querySelector('.list-pane .tb').textContent.includes('提示词') && document.querySelector('.list-pane .tb').textContent.includes('48')"
ab eval "document.querySelector('.kb-card .kb-copy').click()" >/dev/null
expect "点「复制」：变成「已复制」（防：点了没反应）" "document.querySelector('.kb-card .kb-copy').textContent === '已复制'"
# 换一张没点过的（点过的那张「已复制」本来就露着），淡入要一小会儿
ab eval "document.querySelectorAll('.kb-card .kb-copy')[1].focus()" >/dev/null
expect "键盘走到「复制」时它露出来（防：只用键盘的人看不见）" "getComputedStyle(document.querySelectorAll('.kb-card .kb-copy')[1]).opacity === '1'"
ab eval "(() => { const s = document.querySelector('.kb-lib-scroll'); s.scrollTop = s.scrollHeight; })()" >/dev/null
sleep 0.5
ab screenshot "$shots/知识库-提示词墙-到底.png" >/dev/null 2>&1
no_page_errors "知识库：提示词墙"
fi

if section 2 条数很多和一条没有; then
ab set viewport 1440 900 >/dev/null
open_list d0000000002 '&kbentries=30000'
expect "三万条：打开就有卡片（防：等几万张一起画）" "document.querySelectorAll('.kb-card').length > 3"
check "三万条：页面上只画看得见的那些（防：几万张全画出来，滚不动）" "document.querySelectorAll('.kb-card').length < 120"
for step in 1 2 3 4 5 6; do
  ab eval "(() => { const s = document.querySelector('.kb-lib-scroll'); s.scrollTop = s.scrollHeight; })()" >/dev/null
  sleep 0.4
done
expect "三万条：往下滚接着要、接着摆（防：滚到头就停在头两百条）" \
  "Number(document.querySelector('.kb-lib-scroll').scrollHeight) > 20000 && document.querySelectorAll('.kb-card').length > 3"

open_list d0000000002 '&kbentries=0'
expect "一条都没有：说清怎么开始（防：空白一片）" "document.querySelector('.list-pane').textContent.includes('还没有提示词')"
ab screenshot "$shots/知识库-提示词墙-空.png" >/dev/null 2>&1

open_list d0000000004 '&kbentries=0'
expect "选题一个都没有：说清怎么开始，没有占位（防：空白一片）" \
  "document.querySelector('.list-pane').textContent.includes('还没有选题') && !document.querySelector('.kb-pi')"
no_page_errors "知识库：条数很多和一条没有"
fi

if section 3 查阅和写作方法的列表; then
list_fits "$tips 小窍门 .kb-wv" '&kbown'
list_fits 'd0000000003 写作方法 .kb-op'
no_page_errors "知识库：查阅和写作方法的列表"
fi

if section 4 选题和工具的列表; then
list_fits 'd0000000004 选题 .kb-pi'
list_fits 'd0000000005 工具 .kb-tool'
no_page_errors "知识库：选题和工具的列表"
fi

if section 5 列表里能点的; then
# ————— 照定稿量过的几处 —————
for size in 1440x900 1100x700; do
  ab set viewport ${size%x*} ${size#*x} >/dev/null
  open_list $tips '&kbown'
  ab wait --fn "!!document.querySelector('.kb-wv-seed')" >/dev/null 2>&1 || true
  sleep 0.6
  check "小窍门（$size）：从来源出来的圆点上下对成一条线（防：来源那一行收着字宽，圆点东一个西一个）" \
    "new Set([...document.querySelectorAll('.kb-wv .kb-wv-seed')].map((dot) => Math.round(dot.getBoundingClientRect().left))).size === 1"
  check "小窍门（$size）：每一组的头一句和来源名那一行一样高（防：两栏一高一低，差两三个像素）" "(() => {
    const middle = (el) => { const all = new Range(); all.selectNodeContents(el); const line = all.getClientRects()[0]; return line.top + line.height / 2; };
    const off = [...document.querySelectorAll('.kb-wv')].map((one) =>
      Math.abs(middle(one.querySelector('.kb-from')) - middle(one.querySelector('.kb-wv-says button'))));
    return Math.max(...off) <= 1 || '差 ' + Math.max(...off);
  })()"
  check "小窍门（$size）：工具栏上那几组一样高、上下对齐（防：「查找说法」比旁边矮一截）" "(() => {
    const all = [...document.querySelectorAll('.list-pane .tb-right :is(.search-field, .segmented, .capsule)')];
    const boxes = all.map((el) => el.getBoundingClientRect()).filter((box) => box.width);
    return boxes.length > 1 && new Set(boxes.map((box) => Math.round(box.top) + ' ' + Math.round(box.height))).size === 1;
  })()"
done
open_list d0000000003
ab wait --fn "!!document.querySelector('.kb-op-rate em')" >/dev/null 2>&1 || true
sleep 0.6
check "写作方法（1100x700）：「每 100 个看到的人…」只占一行（防：挤成一个字一行）" \
  "[...document.querySelectorAll('.kb-op-rate em')].every((em) => em.getBoundingClientRect().height < 1.5 * parseFloat(getComputedStyle(em).lineHeight))"

ab set viewport 520 400 >/dev/null
open_list $tips '&kbown'
check "小窍门（520x400）：「只看」收成一颗按钮（防：一整排把别的挤出屏幕）" \
  "getComputedStyle(document.querySelector('.kb-only-wide')).display === 'none'
    && document.querySelector('.kb-only-narrow button').getBoundingClientRect().width > 0"
ab eval "document.querySelector('.kb-only-narrow button').click()" >/dev/null
ab wait --fn "!!document.querySelector('.menu:not([data-leaving]) button')" >/dev/null 2>&1 || true
ab eval "[...document.querySelectorAll('.menu:not([data-leaving]) button')].find((b) => b.textContent.includes('数据')).click()" >/dev/null
expect "小窍门：菜单里选「数据」就只看数据（防：收进菜单后选了没用）" \
  "document.querySelector('.kb-only-narrow button').getAttribute('aria-label') === '只看：数据'"

ab set viewport 1440 900 >/dev/null
open_list $tips '&kbown'
expect "小窍门：每一组从来源牵线到句子和主题（防：线没画出来）" "document.querySelectorAll('.kb-wv svg.kb-lines path').length > 3"
check "小窍门：一组里右边的主题名互相不压（防：两个主题叠着看不清）" "[...document.querySelectorAll('.kb-wv')].every((group) => {
  const boxes = [...group.querySelectorAll('.kb-wv-tops button')].map((el) => el.getBoundingClientRect());
  return boxes.every((a, i) => boxes.slice(i + 1).every((b) => a.bottom <= b.top + 1 || b.bottom <= a.top + 1));
})"
# 线是量着字画的，只有新摆上来的、换了大小的几组才画：窗口一变，每一组都要跟着重画
for size in 1100x700 1440x900; do
  ab set viewport ${size%x*} ${size#*x} >/dev/null
  sleep 0.6
  expect "小窍门：窗口变成 $size，每片叶子还在它那个主题左边、组和组不压（防：线停在原来的地方，和字对不上）" "[...document.querySelectorAll('.kb-wv')].every((group) => {
    const middle = (box) => box.top + box.height / 2;
    return [...group.querySelectorAll('.kb-wv-tops button')].every((button) => {
      const leaf = group.querySelector('g[data-t=\"' + button.dataset.t + '\"] .kb-wv-leaf').getBoundingClientRect();
      const name = button.getBoundingClientRect();
      return Math.abs(leaf.left - button.parentElement.getBoundingClientRect().left) < 2 && Math.abs(middle(leaf) - middle(name)) < 2;
    });
  }) && JSON.stringify($(kb_crowded .kb-wv)) === '[0,0]'"
done

open_list $tips '&kbown'
ab wait --fn "!!document.querySelector('.kb-wv-tops button')" >/dev/null 2>&1 || true
ab eval "document.querySelector('.kb-wv-tops button').click()" >/dev/null
expect "小窍门：点右边的主题名走过去（防：线牵过去了点不进去）" \
  "!document.querySelector('.kb-wv') && !!document.querySelector('.list-pane .tb button[aria-label^=返回]')"
ab eval "document.querySelector('.list-pane .tb button[aria-label^=返回]').click()" >/dev/null
expect "从主题退回来：还是「小窍门」那张列表（防：退到树上，丢了刚才看的地方）" "!!document.querySelector('.kb-wv')"

open_list d0000000004
ab wait --fn "!!document.querySelector('.kb-pi-open')" >/dev/null 2>&1 || true
check "选题：题目是大字、按整句排（防：题目里分段的小块被别的样式套住，拆成几行小字）" \
  "(() => { const b = document.querySelector('.kb-pi-open b'); const parts = [...b.querySelectorAll('span')];
    return parseFloat(getComputedStyle(b).fontSize) >= 28 && parts.every((s) => getComputedStyle(s).display !== 'block'
      && getComputedStyle(s).fontSize === getComputedStyle(b).fontSize); })()"
expect "选题：工具栏上能只看已标星的（防：挑过的找不回来）" "!!document.querySelector('.kb-only-wide [aria-label=只看已标星]')"
ab eval "document.querySelector('.kb-only-wide [aria-label=只看已标星]').click()" >/dev/null
expect "选题：点那颗星只剩标星的那几个（防：按了没变化）" \
  "document.querySelectorAll('.kb-pi').length > 0 && document.querySelectorAll('.kb-pi').length < 6"
no_page_errors "知识库：列表里能点的"
fi

if section 6 查阅和提示词的条目页; then
entry_fits "$tips 小窍门 .kb-wv-src" '&kbown'
entry_fits 'd0000000002 提示词 .kb-open'

# 真收藏里的原话多半比那一句还长，一行写不下
ab set viewport 1440 900 >/dev/null
open_list $tips '&kbown&kbquotes=long'
ab wait --fn "document.querySelectorAll('.kb-wv-src').length > 1" >/dev/null 2>&1 || true
ab eval "document.querySelectorAll('.kb-wv-src')[1].click()" >/dev/null
expect "小窍门条目页：往主题去的线绕开句子和它下面的原话（防：从字上划过去）" "(() => {
  const words = [...document.querySelectorAll('.kb-en-says li > *')].flatMap((el) => {
    const all = new Range(); all.selectNodeContents(el); return [...all.getClientRects()]; });
  const on = (p) => words.some((b) => p.x > b.left + 1 && p.x < b.right - 1 && p.y > b.top + 2 && p.y < b.bottom - 2);
  const lines = [...document.querySelectorAll('.kb-en .kb-wv-line[data-t]')];
  const over = lines.filter((line) => Array.from({ length: Math.ceil(line.getTotalLength() / 3) },
    (_, i) => line.getPointAtLength(i * 3).matrixTransform(line.getScreenCTM())).some(on)).length;
  return (lines.length > 3 && over === 0) || JSON.stringify([lines.length, over]);
})()"
no_page_errors "知识库：查阅和提示词的条目页"
fi

if section 7 写作方法和选题的条目页; then
entry_fits 'd0000000003 写作方法 .kb-op-open'
entry_fits 'd0000000004 选题 .kb-pi-open'

ab set viewport 1100 700 >/dev/null
open_list d0000000003
ab wait --fn "!!document.querySelector('.kb-op-open')" >/dev/null 2>&1 || true
ab eval "document.querySelector('.kb-op-open').click()" >/dev/null
ab wait --fn "!!document.querySelector('.kb-en .kb-wv-seed')" >/dev/null 2>&1 || true
sleep 0.6
check "写作方法条目页（1100x700）：来源那个点和第一句的前引号不贴在一起（防：点压着引号）" "(() => {
  const dot = document.querySelector('.kb-en .kb-wv-seed').getBoundingClientRect();
  const said = document.querySelector('.kb-en-said').getBoundingClientRect();
  return said.left - parseFloat(getComputedStyle(document.querySelector('.kb-en-said')).fontSize) - dot.right >= 8;
})()"
no_page_errors "知识库：写作方法和选题的条目页"
fi

if section 8 工具的条目页和条目页里能点的; then
entry_fits 'd0000000005 工具 .kb-tool-open'

ab set viewport 1440 900 >/dev/null
open_list d0000000005
ab wait --fn "!!document.querySelector('.kb-tool-open')" >/dev/null 2>&1 || true
ab eval "document.querySelector('.kb-tool-open').click()" >/dev/null
expect "工具条目页：题目左边有首字那一格，从来源牵来的线停在它左边正中（防：线接到空处、压到格子上）" "(() => {
  const face = document.querySelector('.kb-en-head .letter-badge')?.getBoundingClientRect();
  const line = document.querySelector('.kb-en-main')?.getBoundingClientRect();
  if (!face || !line) return false;
  const middle = face.top + face.height / 2;
  return Math.abs(line.right - (face.left - 12)) < 2 && Math.min(Math.abs(line.top - middle), Math.abs(line.bottom - middle)) < 2;
})()"
expect "工具条目页：「相关主题」每一行前面是一片小叶子，颜色跟这条收藏的新旧走（防：画成书、叶子没上色）" "(() => {
  const rows = [...document.querySelectorAll('.kb-en-src button')].filter((b) => b.querySelector('.kb-en-leaf'));
  if (!rows.length) return false;
  return rows.every((b) => /var\(--c-kb-leaf-[1-4]\)/.test(b.querySelector('.kb-en-leaf').getAttribute('style'))
    && getComputedStyle(b.querySelector('.kb-en-leaf')).fill !== 'rgb(0, 0, 0)');
})()"
ab eval "window.__at = (names) => names.map((css) => Math.round(document.querySelector(css)?.getBoundingClientRect().left ?? -1)).join();
  window.__cols = window.__at(['.kb-en-src', '.kb-en-art']);
  [...document.querySelectorAll('.kb-en-src button')].find((b) => b.querySelector('.kb-en-leaf')).click()" >/dev/null
expect "从条目页走到它的主题：左栏和正文的左边都没挪（防：两种页看着一套，翻过去整页往旁边一跳）" "window.__at(['.tp-src', '.tp-art']) === window.__cols"
no_page_errors "知识库：工具条目页"

ab set viewport 1440 900 >/dev/null
open_list d0000000002
ab wait --fn "!!document.querySelector('.kb-open')" >/dev/null 2>&1 || true
ab eval "document.querySelector('.kb-open').click()" >/dev/null
expect "提示词条目页：全文只出现一遍，带「复制」（防：正文里那一栏又排一遍）" \
  "document.querySelectorAll('.kb-full').length === 1 && !!document.querySelector('.kb-full .kb-take') && !document.querySelector('.kb-en-art .md-code')"
bar="getComputedStyle(document.querySelector('.kb-full > header'))"
check "提示词条目页：「全文」那一行没滚到顶时不垫底色（防：调透的纸上，这一条比四周亮一截）" "$bar.backgroundImage === 'none' && $bar.backdropFilter === 'none'"
check "视频提示词条目页：有一根时间线，末尾写着整条几秒（防：只剩一行字，看不出哪里换镜头）" \
  "document.querySelector('.kb-beat em:last-child') !== null && document.querySelector('.kb-beat').textContent.includes('15 秒')"
ab eval "window.__gap = () => ((bar, page) => bar.top - page.top)(
    ...['.kb-full > header', '.kb-lib-scroll'].map((css) => document.querySelector(css).getBoundingClientRect()));
  document.querySelector('.kb-lib-scroll').scrollTop += window.__gap() + 40" >/dev/null
expect "提示词条目页：滚到顶，「全文」那一行停在工具栏正下面、垫上底色（防：停低了，上面那道缝里露着滚过去的字）" \
  "Math.abs(window.__gap()) < 1 && $bar.backgroundImage !== 'none'"
ab screenshot "$shots/知识库-提示词条目-停住.png" >/dev/null 2>&1

open_list d0000000003
ab wait --fn "!!document.querySelector('.kb-op-open')" >/dev/null 2>&1 || true
ab eval "document.querySelector('.kb-op-open').click()" >/dev/null
expect "条目页：工具栏写着从哪个方向来（防：不知道自己在哪）" "document.querySelector('.list-pane .tb').textContent.includes('写作方法')"
check "写作方法条目页：模板能整段复制，第一句不重复写（防：抄模板要自己框选）" \
  "document.querySelector('.kb-full h2').textContent.includes('模板') && !document.querySelector('.kb-en-art .md-body blockquote')"
check "写作方法条目页：题目上面写过分组那一栏，下面那行灰字不再写一遍（防：同一个词一屏写两遍）" \
  "![...document.querySelectorAll('.kb-en-facts')].some((line) => line.textContent.includes('内容类型'))"
check "条目页：第一条没有上一条、有下一条（防：翻到没有的地方去）" \
  "document.querySelector('[aria-label=上一条]').disabled && !document.querySelector('[aria-label=下一条]').disabled"
ab eval "window.__kbTitle = document.querySelector('.kb-en-gist').textContent" >/dev/null
ab press ArrowDown >/dev/null
expect "条目页：按 ↓ 换到下一条（防：只能退回列表再点）" "document.querySelector('.kb-en-gist')?.textContent !== window.__kbTitle"
ab press ArrowUp >/dev/null
expect "条目页：按 ↑ 回到上一条" "document.querySelector('.kb-en-gist')?.textContent === window.__kbTitle"
ab press j >/dev/null
expect "条目页：按 J 也换到下一条（防：列表里按惯了的键到这里没反应）" "document.querySelector('.kb-en-gist')?.textContent !== window.__kbTitle"
ab press k >/dev/null
expect "条目页：按 K 回来" "document.querySelector('.kb-en-gist')?.textContent === window.__kbTitle"

# 刚换过条目就点：这时左栏正把现在这一行滚到看得见（待定第 246 张）
ab eval "document.querySelector('.list-pane .tb [aria-label=更多]').click()" >/dev/null
ab wait --fn "!!$kb_menu('改摘要')" >/dev/null 2>&1 || true
ab eval "$kb_menu('改摘要').click()" >/dev/null
expect "条目页：「改摘要」就地换成输入框（防：点了没反应）" "!!document.querySelector('.tp-editor textarea')"
ab fill '.tp-editor textarea' '摘要改了一半' >/dev/null
turn() { ab eval "document.querySelector('.list-pane .tb [aria-label=$1]').click()" >/dev/null; }
turn 下一条
expect "（翻到下一条）" "!document.querySelector('.tp-editor') && document.querySelector('.kb-en-gist')?.textContent !== window.__kbTitle"
turn 上一条
expect "条目页：摘要改了一半，翻一条再翻回来，打的字还在（防：没存的字悄悄没了）" "document.querySelector('.tp-editor textarea')?.value === '摘要改了一半'"
ab fill '.tp-editor textarea' '换过的一句摘要' >/dev/null
ab press Meta+Enter >/dev/null
expect "条目页：保存后页面上是新的字（防：存了还显示旧的）" \
  "!document.querySelector('.tp-editor') && document.querySelector('.kb-en-art').textContent.includes('换过的一句摘要')"

ab eval "window.__kbAt = document.querySelector('.kb-en-gist').textContent; document.querySelector('.kb-en-from').click()" >/dev/null
expect "条目页：点来源回到那条收藏（防：看得到出处点不过去）" "!document.querySelector('.kb-lib') && !!document.querySelector('[aria-label^=返回]')"
expect "回到收藏里：原话那一句标着黄（防：回去了还得自己找）" "!!CSS.highlights.get('search-hit')?.size"
ab screenshot "$shots/知识库-条目-回原文.png" >/dev/null 2>&1
ab eval "document.querySelector('[aria-label^=返回]').click()" >/dev/null
expect "从收藏退回来：还是刚才那个条目（防：回到列表，丢了在看的那条）" "document.querySelector('.kb-en-gist')?.textContent === window.__kbAt"

ab eval "document.querySelector('.list-pane .tb [aria-label=更多]').click()" >/dev/null
ab wait --fn "!!$kb_menu('移出知识库')" >/dev/null 2>&1 || true
ab eval "$kb_menu('移出知识库').click()" >/dev/null
expect "条目页：移出知识库后回到列表，右下角能撤销（防：删了没得反悔）" \
  "!document.querySelector('.kb-en') && !!document.querySelector('.kb-op') && document.body.textContent.includes('已移出知识库')"
no_page_errors "知识库：条目页里能点的"
fi
