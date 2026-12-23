# 网页检查：界面上的写法（新原型的说法统一、中英文空格、日期写法补齐改写过来，第 1 段第 08 张工单）。browserCheck.sh 拼进来跑。
# 界面自己的字（侧栏、工具栏、悬停说明、读屏念的名字、空着时的说明；设计规范页上的全部）：中文和英文字母之间空一格；
# 快捷键的修饰键按 ⌃⌥⇧⌘ 的顺序、键帽里只放键；详情里的日期写「10月18日」（DESIGN.md「字」的写法统一）。推文的作者、正文是别人写的，不查。
# 源码里写反的修饰键顺序提交前检查就拦（工具/提交前检查.py 第六条），这里看的是画出来的。
# 用 browserCheck.sh 里的 open_shell 和 $S（先拼进来的）。
# 新原型那几条里说到知识库、文件、设置、搜索框的，跟着各自的工单改写；分区小标题一种样式在 tweetDetail.sh。
# 推文、文章、图文的作者、正文这些别人写的（列表那一行、卡片、详情里标了 data-content 的）不查。

# 一路收集界面自己的字和快捷键；unspaced、badKeys 回出不合规矩的那些，都合规矩回 true（检查没过时直接报出是哪几句）
wording_js='window.__wording = (() => {
  const CONTENT = ".item-row, .note-card, [data-content]";
  const ATTRS = ["aria-label", "title", "data-tip", "placeholder"];
  const ORDER = "⌃⌥⇧⌘";
  const texts = new Set(), keys = new Set();
  const collect = () => {
    const walker = document.createTreeWalker(document.body, NodeFilter.SHOW_TEXT);
    for (let n; (n = walker.nextNode()); ) {
      const s = n.textContent.trim(), at = n.parentElement;
      if (s && !at.closest(CONTENT) && !at.closest("kbd, script, style")) texts.add(s);
    }
    for (const el of document.querySelectorAll(ATTRS.map((a) => `[${a}]`).join(", "))) {
      if (el.closest(CONTENT)) continue;
      for (const a of ATTRS) if (el.getAttribute(a)) texts.add(el.getAttribute(a));
    }
    for (const el of document.querySelectorAll("kbd, [data-tip-key]")) {
      const k = el.matches("kbd") ? el.textContent : el.dataset.tipKey;
      if (k) keys.add(k);
    }
  };
  const verdict = (bad) => (bad.length ? JSON.stringify(bad) : true);
  const unspaced = () => verdict([...texts].filter((s) => /[一-鿿][A-Za-z]|[A-Za-z][一-鿿]/.test(s)));
  const inOrder = (m) => m === [...new Set(m)].sort((a, b) => ORDER.indexOf(a) - ORDER.indexOf(b)).join("");
  const badKeys = () => verdict([...keys].filter((k) => (/[一-鿿]/.test(k) && k !== "空格") || !(k.match(/[⌃⌥⇧⌘]+/g) || []).every(inOrder)));
  return { collect, unspaced, badKeys, texts, keys };
})()'
W=window.__wording

# —— 窗口里的界面：列表、详情、铺满、废纸篓、侧栏收起，一路收集
ab set viewport 1440 900 >/dev/null
open_shell ""
ab eval "$wording_js; $W.collect()" >/dev/null
ab eval "$S.rows()[1].click()" >/dev/null
expect "写法：点开一条，详情打开" "$S.detail() === 'split'"
check "详情里的日期写「10月18日」（往年的带年份），不写 2026-10-18" "/^(\\d{4}年)?\\d{1,2}月\\d{1,2}日$/.test($S.\$('.tweet-detail .td-time time').textContent) && $S.\$\$('.tweet-detail .tw-meta').every((m) => !/\\d{4}-\\d{2}/.test(m.textContent))"
ab eval "$S.\$('.replies-toggle')?.click()" >/dev/null
ab eval "$W.collect(); $S.fullKey()" >/dev/null
expect "写法：⇧⌘↩ 铺满" "$S.detail() === 'full'"
ab eval "$W.collect(); $S.press('Escape')" >/dev/null
expect "写法：Esc 恢复分栏" "$S.detail() === 'split'"
ab eval "$S.press('Escape')" >/dev/null
ab eval "$S.scopeRow('废纸篓').click()" >/dev/null
expect "写法：到废纸篓" "!!$S.\$('.list-pane .trash-note')"
ab eval "$W.collect(); $S.\$('[data-source=x]').click()" >/dev/null
ab set viewport 1280 800 >/dev/null
ab eval "$S.rows()[1].click()" >/dev/null
expect "写法：1280 宽开着详情，侧栏收起" "$S.win().dataset.sidebar === 'closed' && $S.detail() === 'split'"
ab eval "$W.collect()" >/dev/null
check "窗口里的界面收集到了要看的字（防检查空转）：废纸篓最上面的说明、铺满和恢复分栏、显示侧栏" "['废纸篓不会自动清空，其中的内容可随时放回。', '铺满窗口阅读', '恢复分栏', '显示侧栏'].every((s) => $W.texts.has(s))"
check "窗口里的界面：界面自己的字，中文和英文字母之间都空了一格" "$W.unspaced()"
check "窗口里的界面：快捷键的修饰键按 ⌃⌥⇧⌘ 的顺序（⇧⌘↩、⌥⌘S），键帽里只有键" "$W.keys.has('⇧⌘↩') && $W.keys.has('⌥⌘S') && $W.badKeys()"
ab set viewport 1440 900 >/dev/null

# —— 搜索面板（第 18 张工单）：在 X、分类页、作者页、搜全部、挑条件时框里的占位字，下面的提示、按键说明，侧栏的「搜索全部内容 ⇧⌘F」
open_shell ""
ab eval "$wording_js" >/dev/null
search_key() { ab eval "window.dispatchEvent(new KeyboardEvent('keydown', { code: 'KeyF', key: 'f', metaKey: true, shiftKey: $1, bubbles: true, cancelable: true }))" >/dev/null; }
search_close() { ab eval "document.querySelector('.search-panel .search-input')?.dispatchEvent(new KeyboardEvent('keydown', { key: 'Escape', bubbles: true, cancelable: true }))" >/dev/null; }
search_key false
expect "写法：在 X 里按 ⌘F，搜索面板打开" "!!$S.\$('.search-panel .search-input')"
ab eval "$W.collect(); [...document.querySelectorAll('.search-adds .tag')].find((b) => b.textContent === '作者').click()" >/dev/null
expect "写法：点「＋作者」，下面列出作者" "$S.\$\$('.search-panel .palette-row').length > 0"
ab eval "$W.collect()" >/dev/null
search_close; search_close
ab eval "$S.\$('.sb [data-scope^=\"分类/\"]').click()" >/dev/null
expect "写法：到一个分类" "$S.title() !== '全部推文' && !$S.\$('.search-panel')"
search_key false
expect "写法：分类页上按 ⌘F" "$S.\$('.search-panel .search-input')?.placeholder.startsWith('在「')"
ab eval "$W.collect()" >/dev/null
search_close
ab eval "$S.\$('.sb [data-scope^=\"作者/\"]').click()" >/dev/null
expect "写法：到一个作者页" "!!$S.\$('.profile-name') && !$S.\$('.search-panel')"
search_key false
expect "写法：作者页上按 ⌘F" "$S.\$('.search-panel .search-input')?.placeholder.endsWith('的内容中搜索')"
ab eval "$W.collect()" >/dev/null
search_close
search_key true
expect "写法：⇧⌘F 搜全部" "$S.\$('.search-panel .search-input')?.placeholder === '搜索全部内容'"
ab eval "(() => { const el = document.querySelector('.search-panel .search-input'); Object.getOwnPropertyDescriptor(HTMLInputElement.prototype, 'value').set.call(el, 'sgy'); el.dispatchEvent(new Event('input', { bubbles: true })); })()" >/dev/null
expect "写法：打「sgy」提示收藏时间" "$S.\$\$('.search-panel .palette-row').length > 0"
ab eval "$W.collect()" >/dev/null
search_close
check "搜索面板收集到了要看的字（防检查空转）：各处的占位字、挑条件时的占位字、提示的种类、底下的按键说明" "['在 X 中搜索', '选择作者，可输入文字筛选', '搜索全部内容', '作者 · X', '收藏时间', '@ 查找作者 · # 查找分类', '在此页中搜索', '在「生图提示词」中搜索', '在「工具箱阿木」的内容中搜索'].every((s) => $W.texts.has(s)) || JSON.stringify([...$W.texts].filter((s) => /搜|作者|收藏时间/.test(s)))"
check "搜索面板：界面自己的字，中文和英文字母之间都空了一格（「在 X 中搜索」「作者 · X」）" "$W.unspaced()"
check "搜索面板：快捷键的修饰键照 ⌃⌥⇧⌘ 的顺序（侧栏「搜索全部内容」旁的 ⇧⌘F）" "$W.keys.has('⇧⌘F') && $W.badKeys()"

# —— ⌘K（第 19 张工单）：框里的占位字、对开着的这条做的事和键帽、「操作」、打了字以后的「前往」「作者」「分类」、最后一行、底下的说明
ab eval "$wording_js" >/dev/null
k_type() { ab eval "(() => { const el = document.querySelector('.command-palette .command-input'); Object.getOwnPropertyDescriptor(HTMLInputElement.prototype, 'value').set.call(el, '$1'); el.dispatchEvent(new Event('input', { bubbles: true })); })()" >/dev/null; }
ab eval "window.dispatchEvent(new KeyboardEvent('keydown', { code: 'KeyK', key: 'k', metaKey: true, bubbles: true, cancelable: true }))" >/dev/null
expect "写法：按 ⌘K 打开" "!!$S.\$('.command-palette .command-input')"
ab eval "$W.collect()" >/dev/null
for q in fzl gj 提示词; do
  k_type $q
  expect "写法：⌘K 里打「$q」" "$S.\$\$('.command-palette .palette-row').length > 1"
  ab eval "$W.collect()" >/dev/null
done
ab eval "document.querySelector('.command-palette .command-input')?.dispatchEvent(new KeyboardEvent('keydown', { key: 'Escape', bubbles: true, cancelable: true }))" >/dev/null
check "⌘K 收集到了要看的字（防检查空转）：占位字、对这条做的事、「操作」、前往、作者、分类、最后一行、底下的说明" "['查找作者、分类、内容，或输入要执行的操作', '复制路径给 AI', '在浏览器打开原帖', '操作', '隐藏侧栏', '前往', 'X 的废纸篓', '作者 · 1', '分类', '在全部内容中搜索「提示词」', '列出全部结果', '支持拼音首字母'].every((s) => $W.texts.has(s)) || JSON.stringify([...$W.texts].filter((s) => /搜|作者|分类|废纸篓|操作|侧栏/.test(s)))"
check "⌘K：界面自己的字，中文和英文字母之间都空了一格（「X 的废纸篓」「复制路径给 AI」）" "$W.unspaced()"
check "⌘K：快捷键的修饰键照 ⌃⌥⇧⌘ 的顺序（「隐藏侧栏」旁的 ⌥⌘S、复制路径的 ⌘C）" "$W.keys.has('⌥⌘S') && $W.keys.has('⌘C') && $W.badKeys()"

# —— 文章页（第 31 张工单；?sources=all 才有编造的这几个来源）：列表、详情、侧栏里作者那一节
open_shell "?sources=all"
expect "写法：侧栏里公众号那一行出来了（来源等计数回来才列全）" "!!document.querySelector('.sb-nav [data-source=\"wechat\"]')"
ab eval "$S.\$('.sb-nav [data-source=\"wechat\"]').click()" >/dev/null
expect "写法：打开公众号，原版、侧栏里「全部公众号」那一行画出来了" "!!document.querySelector('.detail-pane .original-page') \
&& document.querySelector('.sb-scope [data-scope=作者]')?.textContent.includes('全部公众号') === true"
ab eval "$wording_js; $W.collect()" >/dev/null
ab eval "$S.\$('.sb-nav [data-source=\"reddit\"]').click()" >/dev/null
expect "写法：打开 Reddit，帖子的详情和评论画出来了（Reddit这条线第 02 张）" "!!document.querySelector('.reddit-detail .rdc-more')"
ab eval "$W.collect()" >/dev/null
ab eval "$S.\$('.sb-nav [data-source=\"web\"]').click()" >/dev/null
expect "写法：打开网页，侧栏作者那一行换成「全部网站」" "document.querySelector('.reading .rd-meta')?.textContent.includes('少数派') === true \
  && document.querySelector('.sb-scope [data-scope=作者]')?.textContent.includes('全部网站') === true"
ab eval "$W.collect()" >/dev/null
check "文章页收集到了要看的字（防检查空转）：标题、筛选、按钮、网页的详情、侧栏作者那一节" "['全部文章', '全部网页', '筛选文章', '在浏览器打开原文', '复制路径给 AI', '全部公众号', '全部网站',
  '仅保留楼主', '楼主', '赞同'].every((s) => $W.texts.has(s)) || JSON.stringify([...$W.texts].filter((s) => /文章|网页|原文|AI|作者|网站|一句话|生成/.test(s)))"
check "文章页：界面自己的字，中文和英文字母之间都空了一格（「复制路径给 AI」）" "$W.unspaced()"
check "文章页：网页详情上的日期写「收藏于 10月16日」，不写「2026-10-16」" \
  "((text) => text.includes('收藏于 10月16日') && !/\\d{4}-\\d{2}-\\d{2}/.test(text))(document.querySelector('.reading .rd-meta').textContent)"

# —— 图文页（第 32 张工单；小红书、Instagram 这一段藏着，?sources=all 才露出来）：卡片、详情、评论、侧栏里作者那一节
ab eval "$S.\$('.sb-nav [data-source=\"ins\"]').click()" >/dev/null
expect "写法：打开 Instagram，详情的评论、侧栏里「全部作者」那一行画出来了" "!!document.querySelector('.note-detail .note-cmts') \
  && document.querySelector('.sb-scope [data-scope=作者]')?.textContent.includes('全部作者') === true"
ab eval "$wording_js; $W.collect()" >/dev/null
ab eval "$S.\$('.sb-nav [data-source=\"xhs\"]').click()" >/dev/null
expect "写法：打开小红书，卡片、详情画出来了" "!!document.querySelector('.note-card') \
  && document.querySelector('.sb-scope [data-scope=作者]')?.textContent.includes('全部作者') === true && !!document.querySelector('.note-detail .note-meta')"
ab eval "$W.collect()" >/dev/null
check "图文页收集到了要看的字（防检查空转）：标题、按钮、评论、侧栏作者那一节" "['全部笔记', '全部帖子', '在浏览器打开原文', '全部作者', '作者'].every((s) => $W.texts.has(s)) \
  && [...$W.texts].some((s) => /^共 \\d+ 条评论$/.test(s)) || JSON.stringify([...$W.texts].filter((s) => /笔记|帖子|原文|作者|评论/.test(s)))"
check "图文页：界面自己的字，中文和英文字母之间都空了一格（「Instagram 作者」「共 4 条评论」）" "$W.unspaced()"
check "图文页：详情里的日期写「收藏于 10月17日」，不写「2026-10-17」" "/^收藏于 \\d+月\\d+日/.test(document.querySelector('.note-detail .note-meta').textContent) && !/\\d{4}-\\d{2}-\\d{2}/.test(document.querySelector('.note-detail .note-meta').textContent)"

# —— 视频、文件页（第 33 张工单；这一段藏着，?sources=all 才露出来）：卡片、播放区的胶囊、信息行、文件一行、MD 详情、排法按钮
# 假中转页说 YouTube 不给放（YouTube这条线第 05 张），播放区换回封面、胶囊写「去 YouTube 看」，看它的空格
ab eval "localStorage.setItem('fakeYoutube', 'blocked'); $S.\$('.sb-nav [data-source=\"youtube\"]').click()" >/dev/null
expect "写法：打开 YouTube，卡片和详情的文字稿画出来了，YouTube 不给放、换回了封面" \
  "!!document.querySelector('.video-card') && !!document.querySelector('.video-detail .vd-line') && !!document.querySelector('.vd-poster[data-phase=blocked]')"
ab eval "$wording_js; $W.collect(); localStorage.removeItem('fakeYoutube')" >/dev/null
ab eval "$S.\$('.sb-nav [data-source=\"video\"]').click()" >/dev/null
expect "写法：打开「视频」（本机的），详情的信息行画出来了" "document.querySelector('.video-detail .vd-src')?.textContent === '本机文件' && !!document.querySelector('.video-detail .vd-meta .vd-fact')"
ab eval "$W.collect()" >/dev/null
ab eval "$S.\$('.sb-nav [data-source=\"file\"]').click()" >/dev/null
expect "写法：打开「文件」，一行一个文件、MD 的详情排好了" "!!document.querySelector('[data-row=file]') && !!document.querySelector('.file-detail .md-table')"
ab eval "$W.collect()" >/dev/null
check "视频、文件页收集到了要看的字（防检查空转）：标题、胶囊、信息行、文字稿、按钮" \
  "['全部视频', '全部文件', '去 YouTube 看', '本机文件', '文字稿', '在访达中显示', '目录'].every((s) => $W.texts.has(s))
    && [...$W.texts].some((s) => /^时长 \\d/.test(s)) || JSON.stringify([...$W.texts].filter((s) => /视频|文件|播放|YouTube|稿|访达|目录|时长/.test(s)))"
check "视频、文件页：界面自己的字，中文和英文字母之间都空了一格（「去 YouTube 看」「3 KB」「12 页」）" "$W.unspaced()"
check "视频、文件页：信息行的日期写「收藏于 10月16日」「添加于 10月18日」，不写「2026-10-18」" "/添加于 \\d+月\\d+日/.test(document.querySelector('.file-detail .file-facts').textContent) && !/\\d{4}-\\d{2}-\\d{2}/.test(document.querySelector('.file-detail .file-facts').textContent)"

# —— 知识库（第 34 张工单；这一段藏着，?sources=all 才露出来）：侧栏的分类和条目类型、条目一行、条目页、进知识库的三步、后台任务、本地模型和本地处理
ab eval "$S.\$('.sb-nav [data-kb]').click()" >/dev/null
expect "写法：打开知识库，条目和自动打开的第一条画出来了" "document.querySelectorAll('.kb-row').length > 1 && !!document.querySelector('.kb-entry .en-related')"
ab eval "$wording_js; $W.collect(); $S.\$('.sb-nav [data-source=x]').click()" >/dev/null
expect "写法：回到 X" "!!$S.selected()"
ab eval "window.__fakeShell.kbWait.compile = 300; $S.hit('KeyL', 'l')" >/dev/null
expect "写法：按 L，进知识库第 1 步摆好了" "document.querySelectorAll('.ing-field').length === 5"
ab eval "$W.collect(); document.querySelector('.sheet-foot [data-variant=primary]').click()" >/dev/null
expect "写法：到第 3 步预览" "!!document.querySelector('.ing-preview .en-title')"
ab eval "$W.collect(); [...document.querySelectorAll('.sheet-foot button')].find((b) => b.textContent === '取消').click(); $S.\$('.sb-task').click()" >/dev/null
expect "写法：点开侧栏底部的任务" "!!document.querySelector('.menu:not([data-leaving]) .menu-item')"
ab eval "$W.collect(); (document.activeElement ?? document.body).dispatchEvent(new KeyboardEvent('keydown', { key: 'Escape', code: 'Escape', bubbles: true, cancelable: true })); $S.\$('[data-foot=settings]').click()" >/dev/null
expect "写法：设置" "!!document.querySelector('.settings') && !!document.querySelector('[data-tab=\"模型\"]')"
ab eval "$W.collect(); document.querySelector('[data-tab=\"模型\"]').click()" >/dev/null
expect "写法：设置的本地模型" "!!document.querySelector('.settings [data-model=asr]')"
ab eval "$W.collect(); document.querySelector('.settings [data-model=semantic] .set-more').click()" >/dev/null
expect "写法：「了解更多」的窗口" "!!document.querySelector('.sheet .about-feats')"
ab eval "$W.collect(); (document.activeElement ?? document.body).dispatchEvent(new KeyboardEvent('keydown', { key: 'Escape', code: 'Escape', \
  bubbles: true, cancelable: true })); $S.\$('.set-nav [data-tab=\"AI 功能\"]').click()" >/dev/null
expect "写法：设置的本地处理" "!!document.querySelector('.settings [data-group=\"什么时候处理\"]')"
ab eval "$W.collect()" >/dev/null
check "知识库收集到了要看的字（防检查空转）：侧栏、条目页、入库三步、任务、本地模型和本地处理" "['全部条目', '条目类型', '回到原文', '摘要', '判断', '编译', '预览入库', '确认并编译', '确认入库', '本地处理设置', '语义搜索', '本地语音识别', '了解更多', '仅在接通电源时处理'].every((s) => $W.texts.has(s)) || JSON.stringify(['全部条目', '条目类型', '回到原文', '摘要', '判断', '编译', '预览入库', '确认并编译', '确认入库', '本地处理设置', '语义搜索', '本地语音识别', '了解更多', '仅在接通电源时处理'].filter((s) => !$W.texts.has(s)))"
check "知识库：界面自己的字，中文和英文字母之间都空了一格（「GitHub 项目档案」「下载 5.6 GB」「AI 正在整理 1 条」）" "$W.unspaced()"
check "知识库：快捷键的修饰键照 ⌃⌥⇧⌘ 的顺序，键帽里只有键（入库的 L）" "$W.badKeys()"

# —— 一条都没收过时的说明（写着「在 X 上点…」）
open_shell "?empty"
expect "写法：没收过时写着空着的说明" "!!$S.\$('.list-pane .empty-state')"
ab eval "$wording_js; $W.collect()" >/dev/null
check "没收过时的说明：中文和英文字母之间空一格（「在 X 上点推文下方的 himind 按钮」）" "[...$W.texts].some((s) => s.includes('himind')) && $W.unspaced()"

# —— 设计规范页：上面的字都是自己写的，全查
ab open "http://127.0.0.1:$port/web/design.html" >/dev/null
ab wait --fn "!!document.querySelector('[data-part]')" >/dev/null 2>&1 || true
ab eval "$wording_js; $W.collect()" >/dev/null
check "设计规范页：中文和英文字母之间都空了一格" "$W.texts.size > 20 && $W.unspaced()"
check "设计规范页：快捷键的修饰键按 ⌃⌥⇧⌘ 的顺序，键帽里只有键" "$W.keys.size > 0 && $W.badKeys()"
