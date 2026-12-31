# 网页检查：知识树还一个主题都没有时那一页（browserCheck.sh 拼进来跑，自己开页）。开页带 ?sources=all，几个来源的收藏都有。
# 树苗和字压不压、小窗口里框看不看得见；三步和底下的框写得对不对、点了去哪、走回来跟着变。每个 ✓ 后面写着它防什么问题。
# 假后台：?kbtree=none 是一个主题都没有，?kbsplit= 是拆过几条（带着三项待归类），?kbsaved=0 是一条都没收过。
# 图顺手存一份（HIMIND_KN_SHOTS 指到哪就存哪）。
shots=${HIMIND_KN_SHOTS:-$HIMIND_WEB_SHOTS}
mkdir -p $shots

# $1 是页面地址里多带的参数，$2 是进知识树以前先在页面里算的一句
open_first() {
  open_shell "?sources=all&kbtree=none${1:-}"
  ab wait --fn "!!document.querySelector('.sb-nav [data-kb]')" >/dev/null 2>&1 || true
  ab eval "${2:-true}; $S.\$('.sb-nav [data-kb]').click()" >/dev/null
}
# 拆解选了接口模型、沉淀选了 Claude Code
chosen="Object.assign(window.__fakeShell.ai.uses, { knowledgeSplit: 'm00000001', knowledgeSettle: 'claude' })"
# 树苗长完了
grown="!!document.querySelector('.kt-first .kt-canvas') && !document.querySelector('[data-playing]')"
says="document.querySelector('.kt-next span:not([class])')?.textContent"
# 三步各写什么：做完的前面带 ✓，正轮到的前面带 ›
steps="[...document.querySelectorAll('.kt-first .kt-intro li')]
  .map((li) => (li.dataset.done ? '✓' : '') + (li.getAttribute('aria-current') ? '›' : '') + li.textContent).join('｜')"
press_next="document.querySelector('.kt-next button').click()"
# 每一段字占哪（框是一整块）；看不见的不算
texts="[...document.querySelectorAll('.kt-first :is(.kt-intro p, .kt-intro h2, .kt-intro li button, .kt-legend li, .kt-sends p, .kt-date, .kt-next)')]
  .filter((el) => el.offsetParent).map((el) => { const r = document.createRange(); r.selectNodeContents(el);
    return [el.textContent.slice(0, 10), el.matches('.kt-next') ? el.getBoundingClientRect() : r.getBoundingClientRect(), el]; })"
# 两段字压在一起的
crowded="(() => { const all = $texts; const over = (p, q) => Math.min(p.right, q.right) - Math.max(p.left, q.left) > 1
  && Math.min(p.bottom, q.bottom) - Math.max(p.top, q.top) > 1;
  return all.flatMap(([a, p], i) => all.slice(i + 1).filter(([, q]) => over(p, q)).map(([b]) => a + '×' + b)); })()"
# 线、叶子画到了字底下的（框自己是实底，盖得住）
inked="(() => { const c = document.querySelector('.kt-canvas'), box = c.getBoundingClientRect(), k = c.width / box.width, pen = c.getContext('2d');
  const under = (r) => pen.getImageData(Math.round((r.left - box.left) * k), Math.round((r.top - box.top) * k),
    Math.floor((r.right - r.left) * k), Math.floor((r.bottom - r.top) * k)).data.some((v, i) => i % 4 === 3 && v > 0);
  return $texts.filter(([, r, el]) => !el.matches('.kt-next') && under(r)).map(([a]) => a); })()"
# 框整个在窗口里、最上面的就是它（没被别的盖住）
next_seen="(() => { const b = document.querySelector('.kt-next button').getBoundingClientRect();
  const top = document.elementFromPoint((b.left + b.right) / 2, (b.top + b.bottom) / 2);
  return b.bottom <= innerHeight && b.top >= 0 && !!top?.closest('.kt-next'); })()"

if section 1 几种窗口; then
for size in 1440x900 1100x700 900x700 1000x560 520x400; do
  ab set viewport ${size%x*} ${size#*x} >/dev/null
  open_first '&kbsplit=9'
  expect "知识树还空着（$size）：树苗长好了，框里写着现在该做的一件（防：打开是一片空白）" "$grown && $says === '3 项内容等待归类'"
  check "知识树还空着（$size）：一打开就看得见那颗按钮（防：窗口矮了被挤到底下）" "$next_seen"
  ab eval "document.querySelector('.kt-scroll').scrollTo(0, 9999)" >/dev/null
  check "知识树还空着（$size）：没有字压着字" "$crowded.join() || true"
  check "知识树还空着（$size）：没有线和叶子从字底下穿过去" "$inked.join() || true"
  check "知识树还空着（$size）：左右不用滚" "document.querySelector('.kt-scroll').scrollWidth <= document.querySelector('.kt-scroll').clientWidth"
done
check "拆过九条：土里亮着九个点，图例说了绿的是什么（防：拆了好几条，树上看不出来）" \
  "[...document.querySelectorAll('.kt-legend li')].map((li) => li.textContent).join() === '一根线 = 一条收藏,一片叶子 = 一个主题,已拆解'"
no_page_errors "知识树还空着：几种窗口"
fi

if section 2 一步一步走; then
ab set viewport 1440 900 >/dev/null
open_first
expect "什么都没弄：先选模型（防：不知道从哪开始）" \
  "$grown && $says === '选择拆解和沉淀使用的模型' && $steps === '›选择模型｜拆解收藏在收藏下方点「存到知识库」｜确认主干AI 提出，由你确认'"
check "没选以前就说清楚会发什么（防：选完了才发现，别的收藏里的话也会发出去）" "document.querySelector('.kt-sends').textContent.includes('发送给所选模型') &&
  document.querySelector('.kt-sends').textContent.includes('和其他收藏中相近的段落')"
ab screenshot "$shots/知识库-还没有主题.png" >/dev/null 2>&1
ab eval "$press_next" >/dev/null
expect "点「前往设置」：到「AI 功能」，知识库的两样都在（防：到了设置还要自己找）" "$S.title() === 'AI 功能' &&
  ['知识库拆解', '知识树沉淀'].every((name) => !!document.querySelector('.settings [data-row=' + name + ']'))"
ab eval "$chosen; $S.navKey('back')" >/dev/null
expect "选好回来：第一步打了勾，写着选了谁；框里换成下一件（防：选好了还叫人去选）" "$says === '在任意一条收藏下方点「存到知识库」' &&
  $steps === '✓选择模型OpenRouter、Claude Code｜›拆解收藏｜确认主干AI 提出，由你确认'"
check "发给谁写的是真选的那两个" "[...document.querySelectorAll('.kt-sends p')].map((p) => p.textContent).join('｜') ===
  '拆解时将标题、正文、文字稿、图片中的文字发送给 OpenRouter｜沉淀时将拆出的内容和其他收藏中相近的段落发送给 Claude Code'"
ab eval "$press_next" >/dev/null
expect "点「前往收藏」：到收藏的列表" "document.querySelectorAll('.list-pane .item-row').length > 0 && !document.querySelector('.kt-first')"
# 真存一条：停在「正在拆」那一步回来看
ab eval "$pace.hold('extract'); $S.hit('KeyL', 'l')" >/dev/null
start="document.querySelector('.sheet-foot [data-variant=primary]')"
expect "（存到知识库的小窗开了）" "!!document.querySelector('.sheet .save-row[aria-checked=true]') && !$start.disabled"
ab eval "$start.click()" >/dev/null
expect "（小窗关了）" "!document.querySelector('.sheet')"
ab eval "$S.\$('.sb-nav [data-kb]').click()" >/dev/null
expect "拆着的时候回来：框里写正在拆几条（防：以为没在动）" "$says === '正在拆解 1 条收藏' && !!document.querySelector('.kt-next .status-dot')"
ab eval "$press_next" >/dev/null
expect "点「查看进度」：进度窗口开了，树还在底下" "!!document.querySelector('.sheet .save-job') && !!document.querySelector('.kt-first')"
no_page_errors "知识树还空着：一步一步走"

open_first '&kbsplit=3' "$chosen"
expect "拆出来的在等归类：第三步，写有几项" "$says === '3 项内容等待归类' && $steps === '✓选择模型OpenRouter、Claude Code｜✓拆解收藏已拆出 6 条内容｜›确认主干'"
ab eval "$press_next" >/dev/null
expect "点「前往待归类」" "$S.title() === '待归类'"
open_first '&kbsaved=0' "$chosen"
expect "一条都没收过：照样有树苗，叫人先去保存（防：没有收藏时这一页出错）" "$grown && $says === '保存收藏后，在它下方点「存到知识库」' && !document.querySelector('.kt-date')"
no_page_errors "知识树还空着：待归类和一条都没收过"

# 开着「自动读取」：存一条自己读一条
open_first '&kbstudy=1' "$chosen"
expect "开着自动读取：不叫人一条条点「存到知识库」，只说发给读的那一个（防：开着自动读，页面还教老一套）" "$grown && $says === '新存的会自动读取，以前的在设置中选择' &&
  $steps === '✓选择模型Claude Code｜✓›读取收藏已读取 38 条｜确认主干AI 提出，由你确认' && document.querySelectorAll('.kt-sends p').length === 1 && !$crowded.length"
ab screenshot "$shots/知识库-还没有主题-自动读取.png" >/dev/null 2>&1
ab eval "$pace.hold('study'); window.__fakeShell.study.put({ waiting: 9 })" >/dev/null
expect "读着：写还有几条，跟着变（防：以为没在动）" "$says === '正在读取 9 条收藏' && !!document.querySelector('.kt-next .status-dot')"
ab eval "$press_next" >/dev/null
expect "点「前往设置」：到「知识库」，有「自动读取」那一组" "$S.title() === '知识库' && !!document.querySelector('.settings [data-group=自动读取]')"
no_page_errors "知识树还空着：开着自动读取"
fi
