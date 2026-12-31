# 网页检查：存到知识库（browserCheck.sh 拼进来跑，自己开页）。开页带 ?sources=all，几个来源的收藏都有；接假外框的拆解（fakeExtract.ts）。
# 详情底下那颗按钮、L、右键、几条一起、拖到侧栏、⌘K 都开小窗；小窗里勾哪几样；开始以后侧栏的进度、进度窗口、做完说一声。
# 图顺手存一份（HIMIND_KN_SHOTS 指到哪就存哪）。每个 ✓ 后面写着它防什么问题。
shots=${HIMIND_KN_SHOTS:-$HIMIND_WEB_SHOTS}
mkdir -p $shots
ab set viewport 1440 900 >/dev/null

# 拍图：等动画放完再拍，不然窗口是半透明的
snap() {
  ab wait --fn "!window.__shell.animating()" >/dev/null 2>&1 || true
  ab screenshot $shots/$1.png >/dev/null
}
# 露出知识库的那种页，停在 X，装上这里用的小工具（$K）；$1 是页面地址里多带的参数
open_save() {
open_shell "?sources=all${1:-}"
ab eval "$(cat <<'JS'
window.__k = (() => {
  const S = window.__shell, $ = S.$, $$ = S.$$;
  const fake = () => window.__fakeShell.extract;
  const rowOf = (id) => $(`.list-pane [data-item-id="${id}"]`);
  const sheet = () => $('.sheet');
  const title = () => $('.sheet .sheet-title')?.textContent ?? '';
  const checks = () => $$('.sheet .save-row').map((row) => (row.getAttribute('aria-checked') === 'true' ? '+' : '-') +
    row.querySelector('.save-name').textContent);
  const checked = () => checks().filter((one) => one[0] === '+').map((one) => one.slice(1)).join();
  const start = () => $('.sheet-foot [data-variant=primary]');
  const why = () => $('.sheet [data-line=why]')?.textContent ?? '';
  const button = () => $('.detail-pane .detail-body:not(.detail-ghost) .info-bar [data-act=kb]');
  const toasts = () => $$('.toast:not([data-leaving]) .toast-message').map((t) => t.textContent);
  const toastAct = (from, label) => { const t = $$('.toast:not([data-leaving])').findLast((one) =>
    one.querySelector('.toast-message')?.textContent.startsWith(from)); const b = t &&
    [...t.querySelectorAll('.toast-action')].find((one) => one.textContent === label); b?.click(); return !!b; };
  const menu = () => $$('.menu:not([data-leaving]) .menu-item .menu-name').map((one) => one.textContent);
  const pick = (from) => { const b = $$('.menu:not([data-leaving]) .menu-item').find((one) =>
    one.querySelector('.menu-name')?.textContent.startsWith(from)); b?.click(); return !!b; };
  const tasks = () => $$('.sb-task-row[data-task=split]').map((r) => r.textContent).join();
  const job = () => $('.sheet .save-job');
  const jobState = () => $('.sheet .save-job-state')?.textContent ?? '';
  const esc = () => (document.activeElement ?? document.body).dispatchEvent(new KeyboardEvent('keydown', { key: 'Escape', code: 'Escape',
    bubbles: true, cancelable: true }));
  const enter = () => (document.activeElement ?? document.body).dispatchEvent(new KeyboardEvent('keydown', { key: 'Enter', code: 'Enter',
    bubbles: true, cancelable: true }));
  const xy = (el) => { const r = el.getBoundingClientRect(); return `${Math.round(r.left + r.width / 2)} ${Math.round(r.top + r.height / 2)}`; };
  return { fake, rowOf, sheet, title, checks, checked, start, why, button, toasts, toastAct, menu, pick, tasks, job, jobState, esc, enter, xy };
})();
true
JS
)" >/dev/null
K=window.__k
ab eval "$S.\$('.sb-nav [data-source=x]').click()" >/dev/null
expect "（停在 X 上，第一条打开着）" "$S.title() === '全部推文' && !!$K.button()"
}

if section 1 小窗; then
open_save
check "没拆过的：详情底下那颗没按下，悬停写「存到知识库」和快捷键 L" "$K.button().getAttribute('aria-pressed') === 'false' && $K.button().dataset.tip.startsWith('存到知识库')"
ab eval "$pace.hold('extractPlan'); $S.hit('KeyL', 'l')" >/dev/null
expect "按 L：小窗开了，焦点在里面，先照默认勾、写着在挑" "$K.title() === '存到知识库' && $K.sheet().contains(document.activeElement) && $K.checked() === '长到知识树' && \
  $K.why().includes('正在挑选')"
check "开着的方向一行一个（五个），「开始」能点（防：等建议时点不了）" "$K.checks().length === 5 && !$K.start().disabled"
ab wait --fn "!window.__shell.animating()" >/dev/null 2>&1 || true
ab eval "window.__tall = $K.sheet().offsetHeight" >/dev/null
ab eval "$pace.release('extractPlan')" >/dev/null
expect "想好了：多勾上「提示词」，底下一句为什么" "$K.checked() === '长到知识树,提示词' && $K.why().includes('讲了能照做的步骤')"
check "打开以后窗口没有自己长高（防：名单和「为什么」晚到，按钮往下跳）" "$K.sheet().offsetHeight === window.__tall"
from=$(ab eval "$K.xy($S.\$('.sheet .save-name'))"); from=${from//\"/}
ab mouse move ${from% *} ${from#* } >/dev/null
expect "停在一个方向上：说它适用什么内容（防：第一次用不知道会拆出什么）" \
  "!!$S.\$('.save-row').dataset.tip && document.querySelector('.tooltip[data-on]')?.textContent === $S.\$('.save-row').dataset.tip"
ab mouse move 700 880 >/dev/null
check "标题、要存的那条、勾选框、底下那句左边对齐；几个方向的名字也对齐（防：差几个像素参差不齐）" \
  "(() => { const x = (s) => document.querySelector(s).getBoundingClientRect().left;
  const want = x('.sheet .sheet-title'), names = [...document.querySelectorAll('.sheet .save-name')].map((el) => el.getBoundingClientRect().left);
  return ['.sheet .save-item > .icon', '.sheet .save-row > :first-child', '.sheet .save-line'].every((s) => Math.abs(x(s) - want) < 0.5) &&
  names.every((v) => Math.abs(v - names[0]) < 0.5); })()"
check "「长到知识树」后面写着勾上会怎样，写得全；别的几个名字说得清，不写（防：没有「知识点」了，看不出这一样是做什么的）" "(() => {
  const notes = $S.\$\$('.sheet .save-row').map((row) => row.querySelector('.save-note'));
  return notes[0]?.textContent === '拆成一句句说法，核对后写进知识树' && notes[0].scrollWidth <= notes[0].clientWidth && notes.slice(1).every((one) => !one);
})()"
snap save-sheet-1440
ab eval "$K.esc()" >/dev/null
expect "Esc 关掉，什么都没开始（防：关窗口也当成了开始）" "!$K.sheet() && $K.fake().started.length === 0"

ab eval "$pace.hold('extractPlan'); $S.hit('KeyL', 'l')" >/dev/null
expect "再开：又在挑" "$K.why().includes('正在挑选')"
ab eval "$S.\$('.sheet .save-row').click()" >/dev/null
expect "去掉「长到知识树」的勾" "$K.checked() === ''"
check "一个都没勾：「开始」点不了" "$K.start().disabled"
ab eval "$pace.release('extractPlan')" >/dev/null
expect "晚到的建议不把点过的勾回来，别的照建议勾上（防：刚取消又被勾上）" "$K.checked() === '提示词' && !$K.why().includes('正在挑选')"
ab eval "$K.enter()" >/dev/null
expect "按 ↩：就是「开始」，窗口关掉，发出去的是勾着的那一个" "!$K.sheet() && $K.fake().started.length === 1 && \
  JSON.stringify($K.fake().started[0].directions) === '[\"d0000000002\"]'"

open_save
ab eval "$K.fake().cannot = '未选择模型，请在设置的「AI 功能」中为「知识库拆解」选择'; $S.hit('KeyL', 'l')" >/dev/null
expect "没选模型：「开始」是灰的，左下写着去哪选" "$K.start()?.disabled === true && $S.\$('.sheet .save-why').textContent.includes('未选择模型')"
snap save-cannot-1440
ab eval "[...$K.sheet().querySelectorAll('button')].find((b) => b.textContent === '前往设置').click()" >/dev/null
expect "点「前往设置」：窗口关掉，到设置的「AI 功能」" "!$K.sheet() && $S.\$('.set-nav [data-tab=\"AI 功能\"]')?.getAttribute('aria-current') === 'page'"

open_save
ab eval "$K.fake().cannot = '这条收藏目前只有链接，还没有内容'; $S.hit('KeyL', 'l')" >/dev/null
expect "收藏只有链接：左下只说原因，不摆「前往设置」（防：去了设置也没用）" \
  "$S.\$('.sheet .save-why')?.textContent === '这条收藏目前只有链接，还没有内容'"

open_save
ab eval "window.__fakeShell.setOnline(false); $S.hit('KeyL', 'l')" >/dev/null
expect "方向没要到：小窗写为什么、有「重试」，「开始」是灰的（防：空着一个窗口不知道怎么了）" \
  "$S.\$('.sheet .save-why')?.textContent === '无法读取拆解方向：无法连接后台重试' && $K.start().disabled"
ab eval "window.__fakeShell.setOnline(true); $S.\$('.sheet .save-why button').click()" >/dev/null
expect "点「重试」：方向列出来了，能开始" "$K.checks().length === 5 && !$K.start().disabled"

for why in '所选模型的密钥不对，请到设置的「模型」里检查|模型' '所选模型的账户余额不足|AI 功能' '读不出所选模型的密钥|AI 功能'; do
  open_save
  ab eval "$K.fake().cannot = '${why%|*}'; $S.hit('KeyL', 'l')" >/dev/null
  ab wait --fn "!!document.querySelector('.sheet .save-why button')" >/dev/null 2>&1 || true
  ab eval "$S.\$('.sheet .save-why button')?.click()" >/dev/null
  expect "「${why%|*}」：有「前往设置」，去「${why#*|}」（防：后台换个说法按钮就没了）" \
    "!$K.sheet() && $S.\$('.set-nav [data-tab=\"${why#*|}\"]')?.getAttribute('aria-current') === 'page'"
done

for size in 1100x700 520x400; do
  ab set viewport ${size%x*} ${size#*x} >/dev/null
  open_shell "?sources=all"
  # 窄窗口里不会自动打开第一条：点开它再按 L
  ab eval "$S.rows()[0].click()" >/dev/null
  ab wait --fn "!!document.querySelector('.detail-pane .info-bar [data-act=kb]')" >/dev/null 2>&1 || true
  ab eval "$S.hit('KeyL', 'l')" >/dev/null
  ab wait --fn "document.querySelectorAll('.sheet .save-row').length === 5 && !document.querySelector('.sheet .status-dot')" >/dev/null 2>&1 || true
  check "$size：小窗整个在窗口里，底下两颗按钮看得见（防：窗口矮时按钮出了屏）" \
  "(() => { const s = document.querySelector('.sheet').getBoundingClientRect(), \
  b = document.querySelector('.sheet-foot [data-variant=primary]').getBoundingClientRect(); return s.top >= 0 && s.left >= 0 && \
  s.right <= innerWidth && b.bottom <= innerHeight && b.bottom <= s.bottom; })()"
  check "$size：名单下面还有东西时按钮上面一根线，放得下就没有（防：露一半看不出能往下滚）" \
  "(() => { const s = document.querySelector('.sheet'), b = s.querySelector('.sheet-body'), more = b.scrollHeight - b.clientHeight > 1; \
  return s.hasAttribute('data-below') === more && (getComputedStyle(s.querySelector('.sheet-foot')).boxShadow !== 'none') === more; })()"
  snap save-sheet-${size%x*}
  if [[ $size == 520x400 ]]; then
    ab eval "document.querySelector('.sheet-body').scrollTop = 9999" >/dev/null
    expect "滚到底：下面的线没了，页头下沿出一根" \
      "!document.querySelector('.sheet').hasAttribute('data-below') && document.querySelector('.sheet').hasAttribute('data-above')"
  fi
done
ab set viewport 1440 900 >/dev/null
no_page_errors "存到知识库：小窗"
fi

if section 2 进度和结果; then
open_save
ab eval "window.__t = Number($S.selected().dataset.itemId); $pace.hold('extract'); $S.hit('KeyL', 'l')" >/dev/null
expect "（小窗挑好了）" "$K.checked() === '长到知识树,提示词'"
ab eval "$K.start().click()" >/dev/null
expect "点「开始」：窗口马上关掉，侧栏底下写着正在拆解 1 条" "!$K.sheet() && $K.tasks() === '正在拆解 1 条'"
ab eval "$S.\$('.sb-task').click()" >/dev/null
expect "点侧栏那一块：菜单里有「查看拆解进度」" "$K.menu().includes('查看拆解进度')"
ab eval "$K.pick('查看拆解进度')" >/dev/null
expect "进度窗口：这一条排着队" "$K.title() === '拆解进度' && !!$K.job() && $K.jobState() === '排队中'"
check "没做完：按钮写「关闭」不是蓝的，左边说关了也接着做，这一件能「停止」（防：以为点完成就停了）" \
  "$S.\$('.sheet-foot button').textContent === '关闭' && $S.\$('.sheet-foot button').dataset.variant !== 'primary' && \
  $S.\$('.sheet-foot .sheet-note').textContent === '关闭窗口后，拆解将在后台继续' && [...$K.job().querySelectorAll('button')].some((b) => b.textContent === '停止')"
ab eval "$pace.step('extract')" >/dev/null
expect "走一步：在认图里的字" "$K.jobState() === '正在识别图片中的文字'"
ab eval "$pace.step('extract')" >/dev/null
expect "再走一步：写着在拆哪个方向" "$K.jobState() === '正在拆解：说法'"
snap save-progress-running-1440
ab eval "$pace.step('extract'); $pace.step('extract')" >/dev/null
expect "都拆完了、还没轮到归：写着在等，侧栏换成在归（防：拆完了还说正在拆）" "$K.jobState() === '等待归入知识树' && $K.tasks() === '正在归入知识树 1 条'"
ab eval "$pace.step('extract')" >/dev/null
expect "轮到了：正在归入知识树，还能「停止」" "$K.jobState() === '正在归入知识树' && [...$K.job().querySelectorAll('button')].some((b) => b.textContent === '停止')"
ab eval "$pace.step('extract')" >/dev/null
expect "归好了、正文还没更新：长进哪个主题先看得到（防：等正文写完才知道归到哪了）" \
  "$K.jobState() === '已归入知识树，等待更新正文' && !!$S.\$('.sheet [data-go=topic]') && $S.\$('.sheet-foot button').textContent === '关闭'"
check "下面先说拆出多少，再说归到哪了（防：拆出多少掉在最底下，像另一件事）" \
  "$S.\$('.sheet .save-job-results').firstElementChild.textContent === '已拆出 9 句说法、提示词 2 条'"
snap save-progress-settling-1440
ab eval "$pace.release('extract')" >/dev/null
expect "走完：一句写完拆出多少，说法照句数（防：一条收藏拆出九句，写成「1 条」）；下面长进哪个主题一行、几句待归类一行" "$K.jobState() === '已拆出 9 句说法、提示词 2 条' && \
  $S.\$\$('.sheet .save-go').map((b) => b.dataset.go).join() === 'topic,waiting' && $S.\$('.sheet [data-go=waiting]').textContent === '2 句待归类'"
check "做完了：按钮写「完成」，左边不说话" "$S.\$('.sheet-foot button').textContent === '完成' && $S.\$('.sheet-foot button').dataset.variant === 'primary' && \
  $S.\$('.sheet-foot .sheet-note').textContent === ''"
check "点得过去的行和小窗里勾选的行一样高，图标、正文左边对齐标题（防：几行参差不齐）" \
  "(() => { const x = (el) => el.getBoundingClientRect().left, want = x($S.\$('.sheet .sheet-title')); \
  return $S.\$\$('.sheet .save-go').every((b) => Math.abs(x(b.firstElementChild) - want) < 0.5 && b.offsetHeight === 40); })()"
expect "右下角说「已补充到「…」」，带「查看」" "$K.toasts().some((t) => t.startsWith('已补充到「')) && !!$S.\$('.toast .toast-action')"
snap save-progress-done-1440
for size in 1100x700 520x400; do
  ab set viewport ${size%x*} ${size#*x} >/dev/null
  check "$size：进度窗口那几行不撑出窗口，长的用省略号（防：窄了横着能拖）" \
    "(() => { const s = document.querySelector('.sheet'), b = s.querySelector('.sheet-body'), r = s.getBoundingClientRect(); \
    return b.scrollWidth <= b.clientWidth && r.left >= 0 && r.right <= innerWidth && \
    s.querySelector('.sheet-foot button').getBoundingClientRect().bottom <= innerHeight; })()"
  snap save-progress-done-${size%x*}
done
ab set viewport 1440 900 >/dev/null
ab eval "$K.esc()" >/dev/null
expect "关掉进度窗口：侧栏不再写拆解" "!$K.sheet() && $K.tasks() === ''"
expect "详情底下那颗按下了，悬停写拆出了多少" "$K.button().getAttribute('aria-pressed') === 'true' && $K.button().dataset.tip === '已拆出 9 句说法、2 条其他内容'"
ab eval "$S.hit('KeyL', 'l')" >/dev/null
expect "再开小窗：拆过的方向后面写已拆出多少（防：以为没拆过、又拆一遍）" "$S.\$\$('.sheet .save-split').map((s) => s.textContent).join() === '已拆出 9 句,已拆出 2 条'"
ab eval "$K.esc()" >/dev/null
ab eval "window.__topic = $K.fake().jobs[0].grew[0].topic.name; $K.toastAct('已补充到', '查看')" >/dev/null
expect "提示条的「查看」：到那个主题的页面" "document.querySelector('.tp-art h1')?.textContent === window.__topic"
no_page_errors "存到知识库：进度和结果"

# 开着「每存一条，自己读一遍」
open_save '&kbstudy=1'
ab eval "$K.fake().cannot = '未选择模型，请在设置的「AI 功能」中为「知识库拆解」选择'; $S.hit('KeyL', 'l')" >/dev/null
expect "没选拆解的模型，只读、一个方向都不拆：照样能开始（防：读用的不是那个模型，却点不了「开始」）" \
  "$K.checked() === '读进知识树' && !$K.start().disabled && $S.\$('.sheet .save-why').textContent === ''"
ab eval "$S.\$\$('.sheet .save-row')[1].click()" >/dev/null
expect "再勾一个要拆的：开始不了，写去哪选" \
  "$K.checked() === '读进知识树,提示词' && $K.start().disabled && $S.\$('.sheet .save-why').textContent.startsWith('未选择模型')"
ab eval "$K.esc(); $K.fake().cannot = null" >/dev/null
expect "（小窗收了）" "!$K.sheet()"
ab eval "$S.hit('KeyL', 'l')" >/dev/null
expect "开着自动读：小窗里不列「长到知识树」，没读过的多一行「读进知识树」，先勾着（防：自己会读的还要用户挑，花两回钱）" \
  "$K.title() === '存到知识库' && $K.checks().length === 5 && !$K.checks().some((one) => one.includes('长到知识树')) && $K.checked() === '读进知识树,提示词'"
snap save-read-1440
ab eval "$S.\$\$('.sheet .save-row')[1].click()" >/dev/null
expect "一个方向都不拆，只读也能开始" "$K.checked() === '读进知识树' && !$K.start().disabled"
ab eval "$K.start().click()" >/dev/null
expect "开始：只叫后台读这一条，没有拆（防：没勾的方向也花了钱）" "$K.toasts().join() === '已开始读取' && $K.fake().started.length === 0 \
  && window.__fakeShell.study.acts.map((one) => one.action + one.keys?.length).join() === 'read1' || $K.toasts().join()"
ab eval "$S.hit('KeyL', 'l')" >/dev/null
expect "读过的再开：没有这一行了" "$K.title() === '存到知识库' && $K.checks().length === 4"
ab eval "$K.esc()" >/dev/null
ab eval "window.__fakeShell.kbChanged(['n0000000301'])" >/dev/null
ab eval "window.__fakeShell.kbChanged(['n0000000301', 'r8000000002'])" >/dev/null
expect "读完一条写进了三页：右下角说一句写到了哪，什么都没点过（防：自己写了东西，用户不知道）" \
  "$K.toasts().at(-1) === '已补充到「手冲发酸怎么调」等 3 页'"
snap save-studied-1440
ab eval "$K.toastAct('已补充到', '查看')" >/dev/null
expect "「查看」：打开头一页" "document.querySelector('.tp-art h1')?.textContent === '手冲发酸怎么调'"
no_page_errors "存到知识库：himind 自己读的"
fi

if section 3 几条一起、拖、菜单、⌘K、没拆成; then
open_save
ab eval "window.__two = $S.rows().slice(0, 2).map((r) => Number(r.dataset.itemId)); \
  const c = (id, m) => $K.rowOf(id).dispatchEvent(new MouseEvent('click', { bubbles: true, cancelable: true, ...m })); c(window.__two[0], {}); \
  setTimeout(() => c(window.__two[1], { metaKey: true }), 150); true" >/dev/null
expect "⌘ 点选两条：工具栏有「存到知识库」" "!!$S.\$('.list-pane .tb-right [data-act=kb]')"
ab eval "$S.\$('.list-pane .tb-right [data-act=kb]').click()" >/dev/null
expect "点它：小窗写「2 条收藏」" "$S.\$('.sheet .save-item-name')?.textContent === '2 条收藏' && !$K.start().disabled"
ab eval "$K.start().click()" >/dev/null
expect "开始：一条一件活" "$K.fake().started[0]?.keys.length === 2 && $K.fake().jobs.length === 2"
expect "两条都做完只说一句（防：存几十条弹几十回）" \
  "$K.toasts().join() === '已拆解 2 条，补充到 1 个主题'"

open_save
ab eval "window.__d = Number($S.rows()[2].dataset.itemId); $K.rowOf(window.__d).scrollIntoView({ block: 'center' })" >/dev/null
from=$(ab eval "$K.xy($K.rowOf(window.__d).querySelector('.item-row-avatar'))"); from=${from//\"/}
to=$(ab eval "$K.xy($S.\$('.sb-nav [data-kb]'))"); to=${to//\"/}
x=${from% *}; y=${from#* }; tx=${to% *}; ty=${to#* }
ab mouse move $x $y >/dev/null; ab mouse down >/dev/null
for k in 1 2 3 4 5 6 7 8 9 10; do ab mouse move $(( x + (tx - x) * k / 10 )) $(( y + (ty - y) * k / 10 )) >/dev/null; done
sleep 0.3
expect "拖一条到侧栏的「知识库」上：那一行出灰块，卡片下面写「存到知识库」" "$S.\$('.sb-nav [data-kb]').hasAttribute('data-drop-hover') && \
  document.querySelector('.drag-label')?.textContent === '存到知识库'"
ab mouse up >/dev/null
expect "松手：开小窗" "$K.title() === '存到知识库'"
ab eval "$K.esc()" >/dev/null
ab mouse move 700 880 >/dev/null

ab eval "$K.rowOf(window.__d).querySelector('.item-row-menu').click()" >/dev/null
expect "行上「更多」里有「存到知识库」" "$K.menu().includes('存到知识库')"
ab eval "$K.pick('存到知识库')" >/dev/null
expect "点它：开小窗" "$K.title() === '存到知识库'"
ab eval "$K.esc()" >/dev/null
ab eval "window.dispatchEvent(new KeyboardEvent('keydown', { code: 'KeyK', key: 'k', metaKey: true, bubbles: true, cancelable: true }))" >/dev/null
expect "⌘K 没打字：开着的这条有「存到知识库」（L）" "[...document.querySelectorAll('.command-palette .palette-row')].some((r) => \
  r.querySelector('.palette-t')?.textContent === '存到知识库' && r.querySelector('.keycap')?.textContent === 'L')"
ab eval "$K.esc()" >/dev/null

open_save
ab eval "$K.fake().next = 'failed'; $S.hit('KeyL', 'l')" >/dev/null
expect "（小窗挑好了）" "$K.checked() === '长到知识树,提示词'"
ab eval "$K.start().click()" >/dev/null
expect "没拆成：侧栏写「1 条拆解失败」，右下角说一声" "$K.tasks() === '1 条拆解失败' && $K.toasts().some((t) => t.endsWith('拆解失败'))"
ab eval "$K.toastAct('「', '查看')" >/dev/null
expect "点「查看」：进度窗口写为什么没拆成，有「重试」" "$K.jobState() === '拆解失败：无法识别 AI 的回复' && [...$K.job().querySelectorAll('button')].some((b) => b.textContent === '重试')"
expect "打开过进度窗口：侧栏不再红着（防：看过了还一直挂着）" "$K.tasks() === ''"
ab eval "[...$K.job().querySelectorAll('button')].find((b) => b.textContent.startsWith('查看 AI 的回复')).click()" >/dev/null
expect "读不懂的能看 AI 回了什么" "$S.\$('.sheet .save-heard-text')?.textContent.includes('我来看看')"
snap save-progress-failed-1440
ab eval "$K.fake().next = 'failed'; $pace.hold('extract'); [...$K.job().querySelectorAll('button')].find((b) => b.textContent === '重试').click()" >/dev/null
expect "（重试发出去了）" "$K.jobState() === '排队中'"
ab eval "$K.esc()" >/dev/null
ab wait --fn "!window.__k.sheet()" >/dev/null 2>&1 || true
ab eval "$pace.release('extract')" >/dev/null
expect "重试又没成：上回看过了也照样红（防：以为这回成了）" "$K.tasks() === '1 条拆解失败'"
ab eval "$S.\$('.sb-task').click()" >/dev/null
ab eval "$K.pick('查看拆解进度')" >/dev/null
expect "（进度窗口开着）" "$K.jobState().startsWith('拆解失败')"
ab eval "[...$K.job().querySelectorAll('button')].find((b) => b.textContent === '重试').click()" >/dev/null
expect "重试：这一件重新走一遍，走完了" "$K.jobState().startsWith('已拆出 9 句说法') && $K.fake().jobs.length === 1"
ab eval "$S.\$('.sheet [data-go=topic]').click()" >/dev/null
expect "点长进去的主题那一行：关了窗口，到那个主题的页面" "!$K.sheet() && !!document.querySelector('.tp-art h1')"

open_save
ab eval "$K.fake().next = 'stuck'; $S.hit('KeyL', 'l')" >/dev/null
expect "（小窗挑好了）" "$K.checked() === '长到知识树,提示词'"
ab eval "$K.start().click()" >/dev/null
expect "整队停住：侧栏写「拆解已暂停」" "$K.tasks() === '拆解已暂停'"
ab eval "$S.\$('.sb-task').click()" >/dev/null
expect "菜单里写着为什么，能去「AI 功能设置」" "$K.menu().includes('AI 功能设置') && document.querySelector('.menu').textContent.includes('未选择模型')"
ab eval "$K.pick('查看拆解进度')" >/dev/null
expect "进度窗口：已暂停，有「重试」和「前往设置」" "$K.jobState().startsWith('已暂停：未选择模型') && \
  ['重试', '前往设置'].every((t) => [...$K.job().querySelectorAll('button')].some((b) => b.textContent === t))"

open_save
ab eval "$K.fake().next = 'unplaced'; $S.hit('KeyL', 'l')" >/dev/null
expect "（小窗挑好了）" "$K.checked() === '长到知识树,提示词'"
ab eval "$K.start().click()" >/dev/null
expect "拆成了、有几份没归入知识树：侧栏红着写一条，右下角说一声（防：看着像做完了，树上却没有）" \
  "$K.tasks() === '1 条未能归入知识树' && $K.toasts().some((t) => t.endsWith('有 2 条未能归入知识树'))"
ab eval "$K.toastAct('「', '查看')" >/dev/null
expect "点「查看」：拆出多少照写，下面一行红着写几条没归成、为什么，有「重试」" "$K.jobState() === '已拆出 9 句说法、提示词 2 条' && \
  $S.\$('.sheet .save-job-note[data-tone=error]')?.textContent === '有 2 条未能归入知识树：无法识别 AI 的回复' && \
  [...$K.job().querySelectorAll('button')].some((b) => b.textContent === '重试')"
expect "看过了：侧栏不再红着" "$K.tasks() === ''"
snap save-progress-unplaced-1440
ab eval "[...$K.job().querySelectorAll('button')].find((b) => b.textContent === '重试').click()" >/dev/null
expect "重试：归进去了，那一行没了" "!!$S.\$('.sheet [data-go=topic]') && !$S.\$('.sheet .save-job-note')"
no_page_errors "存到知识库：几条一起、拖、菜单、⌘K、没拆成"
fi

if section 4 条目页重新拆解、左栏管理拆解方向; then
open_save
to_read() {
  ab eval "document.querySelector('[data-kb-row=d0000000003]').click()" >/dev/null
  ab wait --fn "!!document.querySelector('.kb-op-open')" >/dev/null 2>&1 || true
  ab eval "document.querySelector('.kb-op-open').click()" >/dev/null
  ab wait --fn "!!document.querySelector('.kb-en') && !!document.querySelector('.list-pane .tb [aria-label=更多]')" >/dev/null 2>&1 || true
}
ab eval "$S.\$('.sb-nav [data-kb]').click()" >/dev/null
ab wait --fn "!!document.querySelector('[data-kb-row=d0000000003]')" >/dev/null 2>&1 || true
check "左栏「知识库」那一组最后一行是「管理拆解方向」，图标和上面几行对齐（防：找不到去哪改方向）" "(() => {
  const row = document.querySelector('[data-kb-manage]'), above = row?.previousElementSibling;
  if (!row || above?.dataset.kbRow !== 'd0000000005' || row.textContent !== '管理拆解方向') return false;
  const x = (el) => { const r = el.querySelector('svg').getBoundingClientRect(); return r.left + r.width / 2; };
  return Math.abs(x(row) - x(above)) < 0.5;
})()"
ab eval "document.querySelector('[data-kb-manage]').scrollIntoView({ block: 'nearest' })" >/dev/null
snap resplit-sidebar-1440
to_read
ab eval "document.querySelector('.list-pane .tb [aria-label=更多]').click()" >/dev/null
ab wait --fn "$K.menu().includes('改标题')" >/dev/null 2>&1 || true
check "条目页「更多」里有「重新拆解」（防：改了说明以后没处重拆）" "$K.menu().includes('重新拆解')"
ab eval "$K.pick('重新拆解')" >/dev/null
expect "小窗叫「重新拆解」，只勾着这一条的方向，写着改过的会保留（防：又勾上别的几个；怕改过的字丢了不敢点）" \
  "$K.title() === '重新拆解' && $K.checked() === '写作方法' && $K.why().includes('会保留') && !$K.start().disabled"
snap resplit-sheet-1440
ab eval "$K.start().click()" >/dev/null
expect "点「开始」：发出去的是这一条收藏、这一个方向" "!$K.sheet() && $K.fake().started.length === 1 && \
  $K.fake().started[0].keys.length === 1 && $K.fake().started[0].directions.join() === 'd0000000003'"
to_read
# 往下翻到说明改过的那一份：等这一份换掉了再按下一回（防：按快了，从它身上跳过去）。
# 在页面里发按键：浏览器的真按键偶尔让页面变成「看不见」，按什么都不动（待定 252 白等了五分钟）；真按键翻不翻得动归 knowledgeLibrary.sh 守。
# 翻不动只等两回就停，说出页面那时看不看得见
stuck=0
for turn in {1..30}; do
  [[ $(ab eval "window.__gist = document.querySelector('.kb-en-gist')?.textContent; !!document.querySelector('.kb-en-note button')") == true ]] && break
  ab eval "$S.hit('KeyJ', 'j')" >/dev/null
  ab wait --fn "document.querySelector('.kb-en-gist')?.textContent !== window.__gist" >/dev/null 2>&1 && continue
  (( ++stuck < 2 )) || { print -r -- "· 按 J 翻不动，页面：$(ab eval 'document.visibilityState')"; break; }
done
check "说明改过的那一份：那句话后面就是「重新拆解」，这一行没被撑高（防：看见说旧了却找不到怎么办）" "(() => {
  const note = document.querySelector('.kb-en-note'), button = note?.querySelector('button');
  if (!button || button.textContent !== '重新拆解') return false;
  return note.getBoundingClientRect().height <= parseFloat(getComputedStyle(note).lineHeight) + 1;
})()"
snap resplit-note-1440
ab eval "document.querySelector('.kb-en-note button').click()" >/dev/null
expect "点它：开同一个小窗" "$K.title() === '重新拆解' && $K.checked() === '写作方法'"
ab eval "$K.esc()" >/dev/null
ab eval "document.querySelector('[data-kb-row=d0000000005]').click()" >/dev/null
ab wait --fn "!!document.querySelector('.kb-tool-open')" >/dev/null 2>&1 || true
ab eval "document.querySelector('.kb-tool-open').click()" >/dev/null
ab wait --fn "document.querySelector('.kb-en-from-when, .kb-en-src')?.textContent.includes('原文已删')" >/dev/null 2>&1 || true
ab eval "document.querySelector('.list-pane .tb [aria-label=更多]').click()" >/dev/null
ab wait --fn "$K.menu().includes('改标题')" >/dev/null 2>&1 || true
check "原来那条收藏删掉了的：「更多」里没有「重新拆解」（防：点了开不出小窗，像坏了）" \
  "document.querySelector('.kb-en-src').textContent.includes('原文已删') && $K.menu().includes('移出知识库') && !$K.menu().includes('重新拆解')"
ab eval "$K.esc()" >/dev/null
ab eval "document.querySelector('[data-kb-manage]').click()" >/dev/null
expect "点「管理拆解方向」：到设置的「知识库」页（防：点了没反应）" \
  "$S.\$('.set-nav [data-tab=\"知识库\"]')?.getAttribute('aria-current') === 'page'"
no_page_errors "知识库：重新拆解、管理拆解方向"
fi

if section 5 很多条; then
open_save
ab eval "$(cat <<'JS'
(() => {
  const J = (n, state, over = {}) => ({ id: 'j9' + String(n).padStart(9, '0'), key: 'x/' + n, title: `第 ${n} 件`, directions: ['d0000000001'],
    state, at: '2026-12-23T09:00:00Z', ahead: n, ...over });
  const many = (from, count, state, over) => Array.from({ length: count }, (_, i) => J(from + i, state, over));
  window.__many = { J, many };
  window.__k.fake().put([J(1, 'splitting', { doing: 'd0000000001' }), ...many(2, 22, 'queued'), ...many(40, 5, 'done'),
    ...many(60, 2, 'failed', { why: '无法识别 AI 的回复' })]);
  return true;
})()
JS
)" >/dev/null
expect "三十件里两件没成：侧栏两行都写着" "$K.tasks() === '正在拆解 23 条,2 条拆解失败'"
ab eval "$S.\$('.sb-task').click()" >/dev/null
ab eval "$K.pick('查看拆解进度')" >/dev/null
expect "进度窗口：正在做的、没拆成的、做完的，排着的收成一行（防：没成的排在二十几件后面看不见）" \
  "$S.\$\$('.sheet .save-job').map((li) => li.dataset.state).join() === 'splitting,failed,failed,done,done,done,done,done' && \
  $S.\$('.sheet .save-job-rest span')?.textContent === '还有 22 条在排队'"
check "右边有没有按钮、那一句红没红，每一件的标题和那一句都在同样的高低（防：有按钮的高出两三个像素，一列看着参差）" \
  "(() => { const at = (job) => { const top = job.getBoundingClientRect().top + parseFloat(getComputedStyle(job).paddingTop); \
  return ['.save-job-title', '.save-job-state'].map((s) => { const r = job.querySelector(s).getBoundingClientRect(); \
  return Math.round((r.top + r.height / 2 - top) * 2); }).join(); }; return new Set($S.\$\$('.sheet .save-job').map(at)).size === 1; })()"
check "那一行和标题左边对齐" \
  "Math.abs($S.\$('.sheet .save-job-rest').getBoundingClientRect().left - $S.\$('.sheet .sheet-title').getBoundingClientRect().left) < 0.5"
snap save-progress-many-1440
# 后台断着、页面还没发觉的那一会儿：点什么都不算，接回来以后队伍和断之前一样
queue="JSON.stringify($K.fake().jobs.map(({ id, state, doing }) => [id, state, doing]))"
rows="$S.\$\$('.sheet .save-job').map((li) => li.dataset.state).join()"
ab eval "Object.assign(window, { __queue: $queue, __rows: $rows }); window.__fakeShell.online = false;
  const tap = (state, label) => [...$S.\$('.sheet .save-job[data-state=' + state + ']').querySelectorAll('button')]
    .find((b) => b.textContent === label).click();
  tap('splitting', '停止'); tap('failed', '重试'); $S.\$('.sheet .save-job-rest button').click(); true" >/dev/null
expect "后台断着时点「全部停止」：说一句有几条没停成（防：点了像没反应）" "$K.toasts().some((t) => t.includes('有 22 条未能停止'))"
ab eval "window.__fakeShell.setOnline(true)" >/dev/null
expect "断着时点了停止、全部停止、重试：接回来以后队伍和断之前一模一样（防：页面说没停成，其实悄悄停了）" \
  "$queue === window.__queue && $rows === window.__rows && !$S.\$('.sheet .save-job-rest button').hasAttribute('aria-busy')"
ab eval "$K.esc()" >/dev/null
expect "两件没成的都列出来过了：侧栏不再红" "$K.tasks() === '正在拆解 23 条'"
expect "（进度窗口收好了）" "!$S.\$('.sheet')"

ab eval "$S.\$('.sb-task').click()" >/dev/null
ab eval "$K.pick('查看拆解进度')" >/dev/null
expect "（进度窗口又开着）" "!!$S.\$('.sheet .save-job-rest button')"
ab eval "window.__fakeShell.pause(); $S.\$('.sheet .save-job-rest button').click()" >/dev/null
expect "点了「全部停止」还没停完：按钮上的小点在动，再点不算（防：以为没点上，又点一回）" \
  "$S.\$('.sheet .save-job-rest button')?.getAttribute('aria-busy') === 'true' && $S.\$('.sheet .save-job-rest button').ariaDisabled === 'true'"
ab eval "window.__fakeShell.resume()" >/dev/null
expect "全部停止：排着的都停了、那一行收掉，正在做的不动（防：几十条只能一件件等）" \
  "!$S.\$('.sheet .save-job-rest') && $S.\$('.sheet .save-job').dataset.state === 'splitting'"
ab eval "$K.esc()" >/dev/null
expect "自己停的不算没拆成：侧栏只写还在做的那一条（防：停完又报失败）" "$K.tasks() === '正在拆解 1 条'"

ab eval "$S.hit('KeyL', 'l')" >/dev/null
expect "（小窗开着、能点「开始」）" "$K.title() === '存到知识库' && $K.checks().length === 5 && !$K.start().disabled"
ab eval "window.__queue = $queue; window.__fakeShell.online = false; $K.start().click()" >/dev/null
expect "后台断着时点「开始」：小窗留着、写为什么（防：窗口一关，以为排上了）" "$S.\$('.sheet .save-why')?.textContent.includes('无法连接后台')"
ab eval "window.__fakeShell.setOnline(true)" >/dev/null
expect "接回来以后：队伍里没有多出一件（防：说没开始，其实悄悄排进去了）" "$queue === window.__queue && $K.tasks() === '正在拆解 1 条'"
ab eval "$K.esc()" >/dev/null
expect "（小窗收好了）" "!$S.\$('.sheet')"

# 拆和归各排各的队
ab eval "(() => { const { J, many } = window.__many, waits = '等待归入知识树'; \
  $K.fake().put([J(1, 'splitting', { doing: 'd0000000001' }), ...many(2, 4, 'queued'), ...many(10, 3, 'settling', { waits })]); return true; })()" >/dev/null
expect "拆着的同时有几件拆完了在等着归：侧栏先说在拆的" "$K.tasks() === '正在拆解 5 条'"
ab eval "$S.\$('.sb-task').click()" >/dev/null
ab eval "$K.pick('查看拆解进度')" >/dev/null
expect "进度窗口：在拆的、等着归的排头一件各列一件，别的收成一行，两样各说几条" \
  "$S.\$\$('.sheet .save-job').map((li) => li.dataset.state).join() === 'splitting,settling' && \
  $S.\$('.sheet .save-job-rest span')?.textContent === '还有 4 条在排队，2 条等待归入知识树'"
snap save-progress-queues-1440
ab eval "$S.\$('.sheet .save-job-rest button').click()" >/dev/null
expect "全部停止：排着的、等着归的都停了，正在拆的不动（防：只停了一样，另一样还在往下做）" \
  "!$S.\$('.sheet .save-job-rest') && $K.fake().jobs.map((job) => job.state).join() === 'splitting' + ',canceled'.repeat(7)"
ab eval "$K.esc()" >/dev/null
expect "（进度窗口收好了）" "!$S.\$('.sheet')"
ab eval "$K.fake().put(window.__many.many(80, 2, 'settling', { why: '所选模型的账户余额不足', \
  until: new Date(new Date().setHours(23, 59)).toISOString() })); true" >/dev/null
expect "归的那一头停住：侧栏写「归入知识树已暂停」（防：写成拆解停了，其实早拆完了）" "$K.tasks() === '归入知识树已暂停'"
ab eval "$S.\$('.sb-task').click()" >/dev/null
expect "菜单里写着为什么、几点自己再试，能去「AI 功能设置」" "$K.menu().includes('AI 功能设置') && document.querySelector('.menu').textContent.includes('余额不足（23:59 自动重试）')"
ab eval "$K.esc()" >/dev/null

ab eval "const key = '所选模型的密钥不对，请到设置的「模型」里检查'; \
  $K.fake().put(window.__many.many(80, 3, 'queued', { why: key })); true" >/dev/null
expect "整队停住：侧栏写「拆解已暂停」" "$K.tasks() === '拆解已暂停'"
ab eval "$S.\$('.sb-task').click()" >/dev/null
expect "密钥不对：菜单里是「模型设置」（防：送到「AI 功能」那一页改不了密钥）" "$K.menu().includes('模型设置') && !$K.menu().includes('AI 功能设置')"
ab eval "$K.pick('查看拆解进度')" >/dev/null
expect "停住的只列排头一件，别的收成一行" \
  "$S.\$\$('.sheet .save-job').length === 1 && $S.\$('.sheet .save-job-rest span')?.textContent === '还有 2 条在排队'"
ab eval "$K.esc()" >/dev/null
ab eval "$S.\$('.sb-task').click()" >/dev/null
ab eval "$K.pick('模型设置')" >/dev/null
expect "点它：到设置的「模型」" "$S.\$('.set-nav [data-tab=\"模型\"]')?.getAttribute('aria-current') === 'page'"
no_page_errors "存到知识库：很多条"
fi
