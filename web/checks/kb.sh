# 网页检查：知识库（第 1 段第 34 张工单；browserCheck.sh 拼进来跑，接在 media.sh 后面、用 browserCheck.sh 里的 open_shell 和 $S）。
# 知识库、进知识库、后台任务这一段后台还没有（本地模型、本地处理搜索第 04、06 张起接上了后台，平时也有，这里只看照新原型的样子）：正式版里藏着，只在检查里（?sources=all）用新原型的编造数据看（docs/adr/0007）。
# 新原型的几条改写过来：入库只用键盘（焦点在窗口里、↩ 是蓝色按钮、标签框里回车是加标签、Tab 只在窗口里转、三步一样高按钮不跳）、
# 入库生成的条目（推文的标题不是半句话、刚入库的在最上面）、后台任务（点开列出是哪几条、点一条去看、重新抓取）、本地模型一行一个、本地处理说得对、
# 命令面板（打「知识库」回车是去知识库、进过的那条写「查看知识库条目」、按 L 直接去看）、目录（分栏时收在按钮里、铺满时在左边）。
# 还有：侧栏的知识库（分类、条目类型、展开看条目、新建分类、拖动排序）、条目页（来源、相关、复制条目路径、回到原文）、撤销入库、几条一起进、拖到侧栏的知识库上。
# 等后台回话才画出来的一律用 expect。每个 ✓ 后面写着它防什么问题。
ab set viewport 1440 900 >/dev/null

# 检查里露出来的那种页，装上知识库的小工具（$K）。每一段自己开
open_kb() {
open_shell "?sources=all"
ab eval "$(cat <<'JS'
window.__k = (() => {
  const S = window.__shell, F = () => window.__fakeShell, $ = S.$, $$ = S.$$;
  const wait = (ms) => new Promise((done) => setTimeout(done, ms));
  const lead = () => $('.sb-nav [data-kb]');
  const rows = () => $$('.list-pane .kb-row');
  const ids = () => rows().map((r) => Number(r.dataset.id));
  const open = () => Number($('.list-pane .kb-row[data-selected]')?.dataset.id ?? 0);
  const d = (sel) => $(`.detail-pane .detail-body:not(.detail-ghost) ${sel}`);
  const dd = (sel) => $$(`.detail-pane .detail-body:not(.detail-ghost) ${sel}`);
  const scope = (key) => $(`.sb-scope [data-scope="${key}"]`);
  const dirs = () => $$('.sb-scope .sb-kb-dir').map((one) => one.dataset.sort);
  const dir = (name) => $(`.sb-scope .sb-kb-dir[data-sort="${name}"]`);
  const count = (el) => Number(el?.querySelector('.nav-row-count')?.textContent ?? NaN);
  const item = (id) => F().items.find((one) => one.id === Number(id));
  const rowOf = (id) => $(`.list-pane [data-item-id="${id}"]`);
  const toasts = () => $$('.toast:not([data-leaving]) .toast-message').map((t) => t.textContent);
  const toastAct = (start, label) => { const t = $$('.toast:not([data-leaving])').findLast((one) => one.querySelector('.toast-message')?.textContent.startsWith(start)); const b = t && [...t.querySelectorAll('.toast-action')].find((one) => one.textContent === label); b?.click(); return !!b; };
  const menu = () => $$('.menu:not([data-leaving]) .menu-item .menu-name').map((one) => one.textContent);
  const pick = (start) => { const b = $$('.menu:not([data-leaving]) .menu-item').find((one) => one.querySelector('.menu-name')?.textContent.startsWith(start)); b?.click(); return !!b; };
  const typeInto = (el, text) => { Object.getOwnPropertyDescriptor(HTMLInputElement.prototype, 'value').set.call(el, text); el.dispatchEvent(new Event('input', { bubbles: true })); return true; };
  const keyOn = (el, key, init = {}) => (el ?? window).dispatchEvent(new KeyboardEvent('keydown', { key, bubbles: true, cancelable: true, ...init }));
  // 进知识库的窗口
  const sheet = () => $('.sheet');
  const step = () => $$('.step-bar-step').findIndex((one) => one.dataset.state === 'on');
  const primary = () => $$('.sheet-foot .btn, .sheet-foot button').filter((b) => b.offsetParent).at(-1);
  const foot = () => { const b = primary()?.getBoundingClientRect(), s = sheet()?.getBoundingClientRect(); return b && s ? `${Math.round(s.height)} ${Math.round(b.bottom)} ${Math.round(b.right)}` : ''; };
  const inSheet = () => !!sheet() && sheet().contains(document.activeElement);
  const sheetTitle = () => $('.sheet .sheet-title')?.textContent ?? '';
  // X 里还没进过知识库的、在列表上的几条
  const fresh = () => $$('.list-pane .item-row').map((r) => Number(r.dataset.itemId)).filter((id) => item(id) && item(id).kb === undefined && !item(id).trashed);
  const xy = (el, dx = 0, dy = 0) => { const r = el.getBoundingClientRect(); return `${Math.round(r.left + r.width / 2 + dx)} ${Math.round(r.top + r.height / 2 + dy)}`; };
  // Esc 按在焦点所在的地方（ab press 会让后台浏览器当页面藏起来了：设置页就不再隔一会儿去要进度）
  const esc = () => (document.activeElement ?? document.body).dispatchEvent(new KeyboardEvent('keydown', { key: 'Escape', code: 'Escape', bubbles: true, cancelable: true }));
  return { esc, wait, lead, rows, ids, open, d, dd, scope, dirs, dir, count, item, rowOf, toasts, toastAct, menu, pick, typeInto, keyOn, sheet, step, primary, foot, inSheet, sheetTitle, fresh, xy };
})();
true
JS
)" >/dev/null
K=window.__k
}

if section 1 知识库页和条目页; then
# —— 正式版里藏着
open_shell "?sources=all&live"
expect "照正式版的样子（?live）：列表照常" "$S.rows().length > 0 && !!$S.selected()"
check "侧栏没有知识库、底部没有任务、行上没有「进知识库」、筛选没有「已入库」（防：只有编造数据的知识库露到正式版里）" \
  "!$S.\$('.sb-nav [data-kb]') && !$S.\$('.sb-tasks') \
    && !$S.\$('.list-pane [data-act=kb]') && !$S.\$('.detail-pane [data-act=kb]') \
    && $S.\$\$('.list-pane .segmented-option').map((b) => b.textContent.trim()).join() === '全部,未读,星标'"
ab eval "$S.hit('KeyL', 'l')" >/dev/null
sleep 0.4
check "按 L：什么都不弹" "!$S.\$('.sheet')"
ab eval "$S.\$('[data-foot=settings]').click()" >/dev/null
expect "设置里本地模型、本地处理照常有（搜索第 04、06 张起一直有，接的是后台真的语义搜索和处理队列）" "!!$S.\$('.set-nav [data-tab]') && !!$S.\$('.set-nav [data-tab=\"模型\"]') \
  && !!$S.\$('.set-nav [data-tab=\"AI 功能\"]')"

# —— 检查里露出来
open_kb
expect "侧栏最上面是「知识库」，在「收藏」那一节上面，图标是强调色" "!!$K.lead() && $K.lead().compareDocumentPosition($S.\$('.sb-nav [data-source=x]')) === Node.DOCUMENT_POSITION_FOLLOWING && getComputedStyle($K.lead().querySelector('.nav-row-lead')).color === $S.color('--c-accent')"
expect "侧栏底部写着后台在做的：AI 正在整理几条、几条抓取失败" "(() => { const t = [...document.querySelectorAll('.sb-task-row')].map((r) => r.textContent); return t.length === 2 && /^AI 正在整理 \d+ 条$/.test(t[0]) && /^\d+ 条抓取失败$/.test(t[1]); })()"

# —— 知识库那一页（照新原型 知识库.js）
ab eval "$K.lead().click()" >/dev/null
expect "点「知识库」：标题「全部条目」，列出全部条目，自动打开第一条" "$S.title().startsWith('全部条目') && $K.rows().length >= 8 && $K.open() === $K.ids()[0] && $K.d('.en-title')?.textContent === $K.rows()[0].querySelector('.kb-row-title').textContent"
check "「知识库」那一行是选着的（淡的那种），侧栏下半截换成知识库的：全部条目、分类、条目类型；没有收藏的那几节" "$K.lead().dataset.selected === 'quiet' && !!$K.scope('') && $K.count($K.scope('')) === $K.rows().length && $K.dirs().length >= 5 && !!$K.scope('类型/深度参考') && !$S.\$('.sb-scope [data-scope=\"作者\"]')"
check "条目一行：类型、分类、收录于哪天；衬线标题；两行摘要" "(() => { const r = $K.rows()[0]; return /^收录于 /.test(r.querySelector('.kb-row-top > span:last-child').textContent) && getComputedStyle(r.querySelector('.kb-row-title')).fontFamily.includes('serif') && r.querySelector('.kb-row-abs').textContent.length > 0; })()"
ab eval "window.__dir = $K.dirs().find((one) => $K.count($K.dir(one).querySelector('.nav-row')) >= 2); $K.dir(window.__dir).querySelector('.nav-row').click()" >/dev/null
expect "点一个分类：标题是分类名，只列这个分类的条目" "$S.title().startsWith(window.__dir) && $K.rows().length === $K.count($K.dir(window.__dir).querySelector('.nav-row')) && $K.rows().every((r) => r.querySelector('.kb-row-top').textContent.includes(window.__dir))"
ab eval "$K.scope('类型/产品档案').click()" >/dev/null
expect "点一种条目类型：只列这种的" "$S.title().startsWith('产品档案') && $K.rows().length === $K.count($K.scope('类型/产品档案')) && $K.rows().every((r) => r.querySelector('.kb-row-top').textContent.startsWith('产品档案'))"
check "没进到「‹」里（侧栏里换是平级的，和收藏的分类一样）" "!$S.\$('.list-pane [data-act=back]')"
ab eval "$K.dir(window.__dir).querySelector('.sb-tog').click()" >/dev/null
expect "点分类右边的小箭头：下面列出这个分类的条目" "$K.dir(window.__dir).querySelectorAll('.sb-kb-leaf').length === $K.count($K.dir(window.__dir).querySelector('.nav-row')) && $K.dir(window.__dir).querySelector('.sb-tog').getAttribute('aria-expanded') === 'true'"
ab eval "window.__leaf = Number($K.dir(window.__dir).querySelectorAll('.sb-kb-leaf')[1].dataset.entry); $K.dir(window.__dir).querySelectorAll('.sb-kb-leaf')[1].click()" >/dev/null
expect "点展开的一条：右边打开它，侧栏里这一条亮着" "$K.d('.en-title')?.textContent === document.querySelector('.sb-kb-leaf[data-entry=\"' + window.__leaf + '\"]').textContent && document.querySelector('.sb-kb-leaf[data-entry=\"' + window.__leaf + '\"]').getAttribute('aria-current') === 'true'"
ab eval "$K.dir(window.__dir).querySelector('.sb-tog').click()" >/dev/null
expect "再点小箭头：收起来" "!$K.dir(window.__dir).querySelector('.sb-kb-leaf')"

# 新建分类
ab eval "$S.\$('.sb-scope [data-new-dir]').click()" >/dev/null
expect "点分类那一节的「＋」：最后多一个起名字的框，焦点在里面" "document.activeElement?.tagName === 'INPUT' && !!document.activeElement.closest('.sb-scope')"
ab eval "window.__dirs0 = $K.dirs().length; $K.typeInto(document.activeElement, '读书笔记'); $K.keyOn(document.activeElement, 'Enter')" >/dev/null
expect "起名回车：「读书笔记」排在分类最后，去了这个分类（空的，说怎样才会有）" "$K.dirs().at(-1) === '读书笔记' && $K.dirs().length === window.__dirs0 + 1 && $S.title().startsWith('读书笔记') && !!$S.\$('.list-pane .empty-state') && $K.dir('读书笔记').querySelector('.sb-tog').disabled"

# 拖动排序（知识库的分类是另一套顺序）
sort_kb() { # 第几个分类，往下拖几像素
  local from=$(ab eval "$K.xy($K.dir($K.dirs()[$1]).querySelector('.nav-row'), -40)"); from=${from//\"/}
  local x=${from% *} y=${from#* } k
  ab mouse move $x $y >/dev/null; ab mouse down >/dev/null
  for k in 1 2 3 4 5 6 7 8; do ab mouse move $x $(( y + $2 * k / 8 )) >/dev/null; done
  ab mouse up >/dev/null
  sleep 0.6
}
# 新建完侧栏滚到了最后那个分类：先滚回第一个，按得到它
ab eval "window.__order = $K.dirs(); $K.dir(window.__order[0]).scrollIntoView({ block: 'center' })" >/dev/null
sleep 0.2
gap=$(ab eval "Math.round($S.box($K.dir($K.dirs()[1])).top - $S.box($K.dir($K.dirs()[0])).top)")
sort_kb 0 $(( gap * 2 ))
expect "第一个分类往下拖两行高：落到第三个，后台存了这个顺序" "JSON.stringify($K.dirs()) === JSON.stringify([window.__order[1], window.__order[2], window.__order[0], ...window.__order.slice(3)]) && window.__fakeShell.sent.some((m) => m.type === 'request' && m.path === '/v1/kb/dirs/order')"

# —— 条目页
ab eval "$K.scope('').click()" >/dev/null
expect "回到全部条目" "$S.title().startsWith('全部条目') && $K.open() > 0"
ab eval "window.__src = $K.ids().find((id) => !!document.querySelector('.kb-row[data-id=\"' + id + '\"] .kb-src')); document.querySelector('.kb-row[data-id=\"' + window.__src + '\"]').click()" >/dev/null
expect "打开一条：上面一行是类型和分类、衬线大标题、标签、来源、摘要、正文、最后是相关条目" "$K.open() === window.__src && !!$K.d('.en-top') && !!$K.d('.en-tags') && !!$K.d('.en-source') && !!$K.d('.en-abstract') && !!$K.d('.md-body') && !!$K.d('.en-related')"
check "详情工具栏：左边是类型和分类（不写文件名），右边有目录、复制条目路径、回到原文、更多" "!!$K.d('[data-act=copy]') && !!$K.d('[data-act=source]') && $K.d('.tb-h-name')?.textContent === document.querySelector('.kb-row[data-id=\"' + window.__src + '\"] .kb-row-top > :nth-child(2)').textContent"
ab eval "$K.d('[data-act=copy]').click()" >/dev/null
expect "点复制：复制的是这一条的 .md 文件在哪（给 AI 读），右下角说一声" "/\\/知识库\\/.+\\.md$/.test(window.__fakeShell.sent.filter((m) => m.type === 'copy').at(-1)?.text ?? '') && $K.toasts().includes('已复制条目路径，可粘贴给 AI 读取')"
ab eval "window.__rel = $K.dd('.en-rel').length; $K.dd('.en-rel')[0]?.click()" >/dev/null
expect "点一个相关条目：右边换成那一条，列表里那一行选着（和新原型一样原地换，不记一步）" "window.__rel > 0 && $K.open() !== window.__src && $K.open() > 0 && $K.d('.en-title')?.textContent === document.querySelector('.kb-row[data-selected] .kb-row-title').textContent"
ab eval "document.querySelector('.kb-row[data-id=\"' + window.__src + '\"]').click()" >/dev/null
expect "点回刚才那条" "$K.open() === window.__src"
# 目录：分栏时收在工具栏的按钮里，铺满时在左边
check "分栏时左边不放目录（太窄），工具栏有目录按钮" "!$K.d('.toc-side') && !!$K.d('.tb .toc-button')"
ab eval "$K.d('.tb .toc-button').click()" >/dev/null
expect "点工具栏的目录按钮：弹出小目录，第一项是摘要、最后是相关，中间是正文各节" "(() => { const t = $S.\$\$('.toc-pop .toc-link').map((a) => a.textContent); return t[0] === '摘要' && t.at(-1) === '相关' && t.length > 3; })()"
ab eval "$K.esc()" >/dev/null
ab eval "$S.fullKey()" >/dev/null
expect "铺满：左边是目录" "$S.detail() === 'full' && !!$K.d('.toc-side') && $K.d('.toc-side').getBoundingClientRect().width > 0 && $K.d('.tb .toc-button').getAttribute('aria-pressed') === 'true'"
ab eval "$S.fullKey()" >/dev/null
expect "再按一次回到分栏" "$S.detail() !== 'full'"
# 回到原文
ab eval "$K.d('[data-act=source]').click()" >/dev/null
expect "点「回到原文」：去那条收藏所在的来源，打开它" "!$S.title().startsWith('全部条目') && Number($S.selected()?.dataset.itemId ?? 0) > 0 && $K.item($S.selected().dataset.itemId)?.kb === window.__src"
check "那条收藏的详情最底下的书本按下了，悬停写着入了哪一条" "(() => { const b = $S.\$('.detail-pane .detail-body:not(.detail-ghost) .info-bar [data-act=kb]'); \
  return b?.getAttribute('aria-pressed') === 'true' && b.dataset.tip.startsWith('已入库 · 查看「'); })()"
ab eval "$S.hit('KeyL', 'l')" >/dev/null
expect "进过知识库的那条按 L：直接去看它的条目，不弹入库窗口" "$S.title().startsWith('全部条目') && $K.open() === window.__src && !$K.sheet()"
no_page_errors "知识库：知识库页和条目页"
fi

if section 2 进知识库; then
open_kb
# —— 进知识库（照新原型 入库只用键盘.js、入库窗口对齐.js、入库生成的条目.js）
ab eval "$S.\$('.sb-nav [data-source=x]').click()" >/dev/null
expect "回到 X" "$S.title() === '全部推文' && $S.rows().length > 2"
ab eval "window.__t = window.__fakeShell.items.find((one) => one.source === 'x' && one.kb === undefined && one.lead.startsWith('发现一个宝藏')).id; $K.rowOf(window.__t).scrollIntoView({ block: 'center' }); $K.rowOf(window.__t).click()" >/dev/null
expect "打开一条没进过的：详情最底下的「进知识库」没按下" "Number($S.selected()?.dataset.itemId) === window.__t \
  && $S.\$('.detail-pane .detail-body:not(.detail-ghost) .info-bar [data-act=kb]')?.getAttribute('aria-pressed') === 'false'"
# 判断先停住，好量「正在判断」时窗口多高
ab eval "$pace.hold('kbJudge'); $S.hit('KeyL', 'l')" >/dev/null
expect "按 L：从顶上滑下进知识库的窗口，焦点在窗口里" "!!$K.sheet() && $K.inSheet() && $K.sheetTitle() === '进知识库'"
expect "先说正在判断（呼吸的点）" "!!$S.\$('.ing-wait') && !$S.animating()"
ab eval "window.__h0 = $K.foot(); $pace.release('kbJudge')" >/dev/null
expect "第 1 步（判断）：原文是起好的标题（去掉「发现一个宝藏」这类引子）；条目类型、分类、标签、查重、相关都摆出来" "$K.step() === 0 && $S.\$('.ing-src b')?.textContent === '会议录音直接拖进去，3 分钟出纪要和待办清单' && document.querySelectorAll('.ing-field').length === 5"
check "判断出来窗口不变高，右下角按钮不挪（防：三步窗口忽大忽小）" "$K.foot() === window.__h0"
# Tab 只在窗口里转
ab eval "window.__f = [...document.querySelectorAll('.sheet button:not(:disabled), .sheet input')].filter((x) => x.offsetParent); window.__f.at(-1).focus(); $K.keyOn(document.activeElement, 'Tab')" >/dev/null
check "最后一个按钮上按 Tab：回到窗口里第一个，不跑到背后去" "document.activeElement === window.__f[0]"
ab eval "$K.keyOn(document.activeElement, 'Tab', { shiftKey: true })" >/dev/null
check "第一个上按 ⇧Tab：转到最后一个" "document.activeElement === window.__f.at(-1)"
# 标签框里回车是加标签
ab eval "const t = $S.\$('.ing-tag-input'); t.focus(); $K.typeInto(t, '长记忆'); $K.keyOn(t, 'Enter')" >/dev/null
expect "标签框里打字回车：加上这个标签，还在第 1 步，焦点还在框里接着打" "$K.step() === 0 && [...document.querySelectorAll('.ing-tags .tag')].some((t) => t.textContent.includes('#长记忆')) && document.activeElement === $S.\$('.ing-tag-input') && $S.\$('.ing-tag-input').value === ''"
ab eval "[...document.querySelectorAll('.ing-tags .tag')].find((t) => t.textContent.trim() === '#AI')?.querySelector('button')?.click()" >/dev/null
expect "点标签的 ×：去掉它" "![...document.querySelectorAll('.ing-tags .tag')].some((t) => t.textContent.trim() === '#AI')"
# 先等这一步滑进来的那一下放完（机器慢时前面几步做完它还在滑），下面才量得出点选项会不会让它再滑一回
expect "第 1 步摆稳了" "$S.\$('.ing-stage').getAnimations().length === 0"
ab eval "window.__rels = [...document.querySelectorAll('.ing-rel-row')].map((r) => r.getAttribute('aria-checked')); document.querySelectorAll('.ing-rel-row')[1].click()" >/dev/null
expect "点一个相关条目：勾上（AI 只是建议，勾上的才加）" "document.querySelectorAll('.ing-rel-row')[1].getAttribute('aria-checked') === 'true' && window.__rels[1] === 'false'"
check "改选项是原地换：这一步不整块重新滑进来" "$S.\$('.ing-stage').getAnimations().length === 0"
# 第 2 步一共两秒多就走完（七行，一行 0.28 秒）。机器挤时一句命令一秒多才到，问的时候已经在第 3 步，一行都量不到
# （待定第 97 张就是这个：2026-12-23 又碰到，印出来的现场是空的）：让页面自己盯着，每变一下量一回，走完再看
ab eval "(() => {
  const left = (d) => { const r = document.createRange(); r.selectNodeContents(d.lastChild); return r.getBoundingClientRect().left; };
  const seen = window.__step2 = { rows: 0, foot: [], apart: [] };
  const look = () => {
    if ($K.step() === 1) {
      const dims = [...document.querySelectorAll('.ing-dim')], states = dims.map((d) => d.dataset.state), lefts = dims.map(left);
      seen.rows = Math.max(seen.rows, dims.length);
      seen.foot.push($K.foot());
      if (states.includes('done') && states.includes('waiting')) seen.apart.push(Math.max(...lefts) - Math.min(...lefts));
    }
    if ($K.step() === 2) watch.disconnect();
  };
  const watch = new MutationObserver(look);
  watch.observe(document.body, { subtree: true, childList: true, attributes: true, attributeFilter: ['data-state'] });
  $K.sheet().focus(); $K.keyOn($K.sheet(), 'Enter'); return true; })()" >/dev/null
expect "按 ↩：等于点「确认并编译」，到第 2 步，七类内容一行行打勾" "window.__step2.rows === 7 && window.__step2.apart.length > 0"
expect "七行勾完、编好了到第 3 步：预览编好的条目（标题、标签、来源、摘要、正文）" "$K.step() === 2 && !!$S.\$('.ing-preview .en-title') && [...document.querySelectorAll('.ing-preview .en-tags span')].some((t) => t.textContent === '#长记忆')"
check "第 2 步窗口一样高，按钮没跳" "window.__step2.foot.every((y) => y === window.__h0) || JSON.stringify([window.__h0, window.__step2.foot])"
check "打了勾的和还在等的，字的左边对齐（打勾时字不往右跳）" "Math.max(...window.__step2.apart) < 0.5 || JSON.stringify(window.__step2.apart)"
check "第 3 步窗口一样高，按钮没跳" "$K.foot() === window.__h0"
ab eval "[...document.querySelectorAll('.sheet-foot button')].find((b) => b.textContent === '返回修改').click()" >/dev/null
expect "「返回修改」：回到第 1 步，刚才改的还在" "$K.step() === 0 && [...document.querySelectorAll('.ing-tags .tag')].some((t) => t.textContent.includes('#长记忆'))"
ab eval "$K.primary().click()" >/dev/null
expect "再确认编译，到第 3 步" "$K.step() === 2"
ab eval "$K.keyOn($K.sheet(), 'Enter')" >/dev/null
expect "按 ↩ 确认入库：窗口关掉，这条进了知识库，提示条「已入库到「…」」带撤销和查看" "!$K.sheet() && $K.item(window.__t).kb !== undefined && $K.toasts().some((t) => /^已入库到「.+」$/.test(t))"
check "留在原处没跳走；详情最底下的「进知识库」按下了" \
  "$S.title() === '全部推文' && $S.\$('.detail-pane .detail-body:not(.detail-ghost) .info-bar [data-act=kb]')?.getAttribute('aria-pressed') === 'true'"
# 提示条自己 4 秒也会走：量的是撤完马上走，不是等它到点。让页面自己记它几时走的（机器忙时，光两句命令之间就过了 2 秒）
ab eval "(() => {
  const at = Date.now(), shown = () => $K.toasts().some((t) => t.startsWith('已入库到'));
  window.__undoGone = null;
  const watch = new MutationObserver(() => { if (!shown()) { window.__undoGone = Date.now() - at; watch.disconnect(); } });
  watch.observe(document.body, { subtree: true, childList: true, attributes: true });
  window.dispatchEvent(new KeyboardEvent('keydown', { code: 'KeyZ', key: 'z', metaKey: true, bubbles: true, cancelable: true }));
})()" >/dev/null
expect "⌘Z：撤销入库，这条又没进知识库" "$K.item(window.__t).kb === undefined \
  && $S.\$('.detail-pane .detail-body:not(.detail-ghost) .info-bar [data-act=kb]')?.getAttribute('aria-pressed') === 'false'"
expect "撤了，那条「已入库到」提示条马上跟着走（防：再点它的「查看」，去的是已经没了的条目）" "window.__undoGone !== null && window.__undoGone < 2000"
# 再进一遍，用提示条的「查看」
ab eval "$K.rowOf(window.__t).querySelector('.item-row-menu').click()" >/dev/null
expect "（行上的「更多」开了）" "$K.menu().length > 0"
ab eval "$K.pick('进知识库')" >/dev/null
expect "点行上「更多」里的「进知识库」：也弹这个窗口，判断好了" "!!$K.sheet() && $K.step() === 0 && !!$S.\$('.ing-judge')"
ab eval "$K.primary().click()" >/dev/null
expect "确认编译到第 3 步" "$K.step() === 2"
# 名单晚到（机器慢时后台说「知识库变了」以后再要名单，点「查看」时还没回来）：先停住，点了「查看」再放
ab eval "$pace.hold('kbRead'); $K.primary().click()" >/dev/null
expect "入库" "!$K.sheet() && $K.item(window.__t).kb !== undefined && $K.toasts().some((t) => t.startsWith('已入库到'))"
ab eval "$K.toastAct('已入库到', '查看')" >/dev/null
expect "点提示条的「查看」：先到知识库，名单还没回来（检查自己的准备）" "$S.title().startsWith('全部条目')"
ab eval "$pace.release('kbRead')" >/dev/null
expect "提示条的「查看」：去知识库，刚入库的在最上面、开着，标题不是半句话（防：名单还没刷新，刚入库的那条一打开就被当成没了关掉）" "$S.title().startsWith('全部条目') && $K.ids()[0] === $K.item(window.__t).kb && $K.open() === $K.ids()[0] && $K.d('.en-title')?.textContent === '会议录音直接拖进去，3 分钟出纪要和待办清单'"
check "条目的来源是那条推文" "$K.d('.en-source')?.textContent.includes('推文')"
no_page_errors "知识库：进知识库"
fi

if section 3 几条一起进、拖、命令面板、文章; then
open_kb
# 几条一起进：逐条处理，标题写第几条；取消就都不进了
ab eval "$S.\$('.sb-nav [data-source=x]').click()" >/dev/null
expect "回到 X" "$S.title() === '全部推文' && $K.fresh().length >= 2"
ab eval "window.__two = $K.fresh().slice(0, 2); const c = (id, m) => $K.rowOf(id).dispatchEvent(new MouseEvent('click', { bubbles: true, cancelable: true, ...m })); c(window.__two[0], {}); setTimeout(() => c(window.__two[1], { metaKey: true }), 150); true" >/dev/null
expect "⌘ 点选两条：列表工具栏换成批量的，有「进知识库」；右边叠起来的卡片下面也有" "document.querySelectorAll('.list-pane .item-row[data-selected]').length === 2 && !!$S.\$('.list-pane .tb-right [data-act=kb]') && !!$S.\$('.detail-pane .picked-stack [data-act=kb]')"
ab eval "$S.\$('.list-pane .tb-right [data-act=kb]').click()" >/dev/null
expect "点它：窗口标题写「第 1 条，共 2 条」" "$K.sheetTitle() === '进知识库（第 1 条，共 2 条）' && !!$S.\$('.ing-judge')"
ab eval "$K.primary().click()" >/dev/null
expect "第一条编到第 3 步" "$K.step() === 2"
ab eval "$K.primary().click()" >/dev/null
expect "第一条入库：窗口接着第 2 条，从判断开始" "$K.sheetTitle() === '进知识库（第 2 条，共 2 条）' && $K.item(window.__two[0]).kb !== undefined && !!$S.\$('.ing-judge')"
ab eval "[...document.querySelectorAll('.sheet-foot button')].find((b) => b.textContent === '取消').click()" >/dev/null
expect "第 2 条点「取消」：窗口关掉，第 2 条没进" "!$K.sheet() && $K.item(window.__two[1]).kb === undefined"
ab eval "$K.esc()" >/dev/null

# 筛选「已入库」：只列进过知识库的（正式版里没有这一格，开头看过）
ab eval "[...document.querySelectorAll('.list-pane .segmented-option')].find((b) => b.textContent.trim() === '已入库').click()" >/dev/null
expect "点筛选的「已入库」：只列进过知识库的" "$S.rows().length > 0 && $S.rows().every((r) => $K.item(Number(r.dataset.itemId))?.kb !== undefined) \
  && $S.rows().some((r) => Number(r.dataset.itemId) === window.__two[0])"
ab eval "[...document.querySelectorAll('.list-pane .segmented-option')].find((b) => b.textContent.trim() === '全部').click()" >/dev/null
expect "换回「全部」" "$S.rows().some((r) => $K.item(Number(r.dataset.itemId))?.kb === undefined)"

# 拖到侧栏的知识库上
# 拖刚才取消了的那条（还没进知识库）
ab eval "window.__d = window.__two[1]; $K.rowOf(window.__d).scrollIntoView({ block: 'center' })" >/dev/null
from=$(ab eval "$K.xy($K.rowOf(window.__d).querySelector('.item-row-avatar'))"); from=${from//\"/}
to=$(ab eval "$K.xy($K.lead())"); to=${to//\"/}
x=${from% *}; y=${from#* }; tx=${to% *}; ty=${to#* }
ab mouse move $x $y >/dev/null; ab mouse down >/dev/null
for k in 1 2 3 4 5 6 7 8 9 10; do ab mouse move $(( x + (tx - x) * k / 10 )) $(( y + (ty - y) * k / 10 )) >/dev/null; done
sleep 0.3
expect "拖一条到侧栏的「知识库」上：那一行出灰块，卡片下面写「进知识库」" "$K.lead().hasAttribute('data-drop-hover') && document.querySelector('.drag-label')?.textContent === '进知识库'"
ab mouse up >/dev/null
expect "松手：弹进知识库的窗口，判断的是拖的那条" "!!$K.sheet() && window.__fakeShell.sent.filter((m) => m.type === 'request' && m.path === '/v1/kb/judge').map((m) => JSON.parse(m.body).item).at(-1) === window.__d"
ab eval "$K.esc()" >/dev/null
expect "Esc：窗口关掉，没进" "!$K.sheet() && $K.item(window.__d).kb === undefined"
ab mouse move 700 880 >/dev/null

# ⌘K（照新原型 命令面板.js）
ab eval "$K.rowOf(window.__d).click()" >/dev/null
expect "打开那条没进过的" "Number($S.selected()?.dataset.itemId ?? 0) === window.__d"
ab eval "window.dispatchEvent(new KeyboardEvent('keydown', { code: 'KeyK', key: 'k', metaKey: true, bubbles: true, cancelable: true }))" >/dev/null
expect "⌘K 没打字：开着的这条有「进知识库」（L）" "[...document.querySelectorAll('.command-palette .palette-row')].some((r) => r.querySelector('.palette-t')?.textContent === '进知识库' && r.querySelector('.keycap')?.textContent === 'L')"
ab eval "$K.typeInto(document.querySelector('.command-input'), 'zsk')" >/dev/null
expect "打 zsk：第一行是去「知识库」" "document.querySelector('.command-palette .palette-row .palette-t')?.textContent === '知识库'"
ab eval "$K.keyOn(document.querySelector('.command-input'), 'Enter')" >/dev/null
expect "回车：去了知识库，没有弹入库窗口" "$S.title().startsWith('全部条目') && !$K.sheet() && !document.querySelector('.command-palette')"

# 文章：进过知识库的，那一行「更多」里是「查看知识库条目」，点了去看它（行上不写「已入库」，界面整理第 05 张）
ab eval "$S.\$('.sb-nav [data-source=wechat]').click()" >/dev/null
expect "去公众号，第一篇自动打开" "!!document.querySelector('.list-pane [data-row=article]') && !!document.querySelector('.list-pane [data-item-id][data-selected]')"
ab eval "window.__a = Number(document.querySelector('.list-pane [data-item-id][data-selected]').dataset.itemId); $S.hit('KeyL', 'l')" >/dev/null
expect "按 L：进知识库，原文写的是文章的标题" "!!$S.\$('.ing-judge') && $S.\$('.ing-src b')?.textContent === $K.item(window.__a).article.title"
ab eval "$K.primary().click()" >/dev/null
expect "编到第 3 步" "$K.step() === 2"
ab eval "$K.primary().click()" >/dev/null
expect "入库了，窗口关掉，那一行还是原来的样子（防：行上又多出一截「已入库」，字挤在一起）" "!$K.sheet() && $K.item(window.__a).kb !== undefined && !$K.rowOf(window.__a).textContent.includes('已入库')"
ab eval "$K.rowOf(window.__a).querySelector('.item-row-menu').click()" >/dev/null
expect "那一行「更多」里是「查看知识库条目」，不再是「进知识库」（防：同一篇又进一回）" "$K.menu().includes('查看知识库条目') && !$K.menu().includes('进知识库')"
ab eval "$K.pick('查看知识库条目')" >/dev/null
expect "点「查看知识库条目」：去看它的条目" "$S.title().startsWith('全部条目') && $K.open() === $K.item(window.__a).kb"
no_page_errors "知识库：几条一起进、拖、命令面板、文章"
fi

if section 4 后台任务和设置; then
open_kb
expect "侧栏底部的任务出来了（检查自己的准备）" "!!$S.\$('.sb-task')"
# —— 后台任务（照新原型 后台任务.js）
ab eval "$S.\$('.sb-task').click()" >/dev/null
expect "点侧栏底部的任务：弹出列表写是哪几条（不直接跳去设置）" "$K.menu().length >= 4 && $K.menu().includes('重新抓取') && $K.menu().includes('本地处理设置')"
ab eval "window.__bad = window.__fakeShell.items.find((one) => one.proc === 'failed').id; $K.pick(window.__fakeShell.items.find((one) => one.id === window.__bad).lead.split('\n')[0].trim())" >/dev/null
expect "点抓取失败的那一条：去它的来源、打开它" "Number($S.selected()?.dataset.itemId ?? 0) === window.__bad"
check "它的详情里写着评论区没抓到，能重新抓取" "!!$S.\$('.detail-pane [data-row=proc]')"
# 再点之前等上一回弹出的列表淡出拿掉、换来源和开详情的动画停稳（待定第 12 张：CI 上偶发再点开等 25 秒都没弹出来，
# 像是点在了上一回的列表还没收好、或者侧栏还在换的那一下）；没过时印出那一刻有几个弹出层、在不在收、侧栏的任务在不在
expect "上一回弹出的列表收好了、页面停稳了" "!document.querySelector('.menu') && !$S.animating()"
ab eval "$S.\$('.sb-task').click()" >/dev/null
expect "再点开" "$K.menu().includes('重新抓取') || JSON.stringify({ menus: document.querySelectorAll('.menu').length, leaving: document.querySelectorAll('.menu[data-leaving]').length, items: $K.menu(), task: !!$S.\$('.sb-task'), animating: $S.animating() })"
ab eval "$K.pick('重新抓取')" >/dev/null
expect "点「重新抓取」：抓完底部不再写「抓取失败」，右下角说「重新抓取完成」" "$K.item(window.__bad).proc !== 'failed' && ![...document.querySelectorAll('.sb-task-row')].some((r) => r.textContent.includes('抓取失败')) && $K.toasts().includes('重新抓取完成')"
ab eval "$S.\$('.sb-task').click()" >/dev/null
expect "再点开" "$K.menu().includes('本地处理设置')"
ab eval "$K.pick('本地处理设置')" >/dev/null
expect "最下面「本地处理设置」：去设置的「AI 功能」" "$S.\$('.set-nav [data-tab=\"AI 功能\"]')?.getAttribute('aria-current') === 'page'"

# —— 设置：本地处理（照新原型 本地处理说得对.js）
expect "语义搜索未开启：写明没有要处理的，「处理时间」整组变灰点不了，有「前往本地模型」" "document.body.innerText.includes('没有需要处理的内容') && ![...document.querySelectorAll('button')].some((b) => b.textContent === '立即开始') && $S.\$('[data-group=\"什么时候处理\"] .set-card').inert && Number(getComputedStyle($S.\$('[data-group=\"什么时候处理\"] .set-card')).opacity) < 0.6 && [...document.querySelectorAll('button')].some((b) => b.textContent === '前往本地模型')"
ab eval "Object.assign(window.__fakeShell.local.models.semantic, { state: 'ready', progress: 100, on: true }); $S.\$('.set-nav [data-tab=\"资料库\"]').click()" >/dev/null
expect "先去资料库" "$S.\$('.set-nav [data-tab=\"资料库\"]')?.getAttribute('aria-current') === 'page'"
ab eval "$S.\$('.set-nav [data-tab=\"AI 功能\"]').click()" >/dev/null
expect "打开了语义搜索：大数字写已处理的条数（千位逗号），下面写百分比和还剩多少条" "$S.\$('.q-num')?.textContent === '18,240 / 52,000 条' && $S.\$('.q-card .set-desc').textContent.startsWith('35% · 剩余 33,760 条')"
check "有活可排时才有「立即开始」，「处理时间」能改" "[...document.querySelectorAll('button')].some((b) => b.textContent === '立即开始') && !$S.\$('[data-group=\"什么时候处理\"] .set-card').inert"
# 只让假队列走一步就停着：一直走的话，还没看它就全处理完了（下面下模型也一样）
ab eval "$pace.hold('localQueue'); $S.\$('[data-act=run]').click(); $pace.step('localQueue')" >/dev/null
expect "点「立即开始」：数字往上走，按钮变「暂停」" "$S.\$('[data-act=run]').textContent === '暂停' && $S.\$('.q-num').textContent !== '18,240 / 52,000 条'"
ab eval "$S.\$('[data-act=run]').click()" >/dev/null
expect "点「暂停」：停下" "$S.\$('[data-act=run]').textContent !== '暂停'"
ab eval "$pace.release('localQueue')" >/dev/null

# —— 设置：本地模型（照新原型 本地模型一行一个.js）
ab eval "Object.assign(window.__fakeShell.local.models.semantic, { state: 'none', progress: 0, on: false }); \
  $S.\$('.set-nav [data-tab=\"模型\"]').click()" >/dev/null
expect "一组两行，一个模型一行：图标、名字、一句话说有什么用＋「了解更多」；右边是「下载 多大」" "(() => { const r = [...document.querySelectorAll('[data-group=\"本地模型\"] [data-model]')]; \
  return r.length === 2 && r.every((one) => one.querySelector('.set-more')) \
  && r.map((one) => one.querySelector('.set-end').textContent).join() === '下载 5.4 GB,下载 3.1 GB'; })()"
ab eval "$S.\$('[data-model=semantic] .set-more').click()" >/dev/null
expect "「了解更多」：窗口里写能做什么、要下多大、放哪（资料库）" "!!$S.\$('.sheet .about-feats') && $S.\$('.sheet').textContent.includes('需下载') && $S.\$('.sheet').textContent.includes('资料库')"
ab eval "$K.esc()" >/dev/null
expect "Esc 关掉" "!$S.\$('.sheet')"
ab eval "$S.\$('[data-model=semantic] .set-end button').click()" >/dev/null
expect "点「下载」：先弹窗口说清楚要下哪些、一共多大" "!!$S.\$('.sheet') && [...document.querySelectorAll('.sheet button')].some((b) => b.textContent === '下载并开启')"
ab eval "$pace.hold('localModel'); [...document.querySelectorAll('.sheet button')].find((b) => b.textContent === '下载并开启').click(); \
  $pace.step('localModel')" >/dev/null
expect "确认了才开始：右边是进度条和「暂停」，说明写正在下哪一样" "$S.\$('[data-model=semantic]')?.dataset.state === 'downloading' && $S.\$('[data-model=semantic] .set-end').textContent.includes('暂停') && $S.\$('[data-model=semantic] .set-desc').textContent.startsWith('正在下载')"
ab eval "[...document.querySelectorAll('[data-model=semantic] .set-end button')].find((b) => b.textContent === '暂停').click()" >/dev/null
expect "点「暂停」：说明写停在多少，按钮变「继续」" "$S.\$('[data-model=semantic] .set-desc').textContent.startsWith('下载已暂停') && $S.\$('[data-model=semantic] .set-end').textContent.includes('继续')"
ab eval "$pace.release('localModel'); Object.assign(window.__fakeShell.local.models.semantic, { state: 'ready', progress: 100, on: true })" >/dev/null
expect "下完了：右边是开关，开着" "$S.\$('[data-model=semantic] [role=switch]')?.getAttribute('aria-checked') === 'true'"
ab eval "$S.\$('[data-model=semantic] .set-more').click()" >/dev/null
expect "下完了：「了解更多」里能删除模型" "[...document.querySelectorAll('.sheet button')].some((b) => b.textContent === '删除模型')"
ab eval "$K.esc()" >/dev/null
no_page_errors "知识库：后台任务和设置"
fi
