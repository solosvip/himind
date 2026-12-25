# 网页检查：侧栏下面的「开始使用」清单（第 1 段第 36 张第二件，推特这条线第 22 张定的样子；browserCheck.sh 拼进来跑，用它的 open_shell 和 $S）。
# 假后台平常关着清单（各页截图里侧栏不多这一行），地址带 ?start 时开着、摆好做了两件（插件、AI 模型）（src/bridge/lib/fake/fakeStart.ts）。
# 看：侧栏底部一行「开始使用 2/6」；点开六件一件一行（导入旧推文只在设置的「高级」露着时才列，待定第 37 张），做完的换成勾、写「已完成」，没做的下面写做了有什么用；点一件去设置里那一页，
# 在设置里做完回来就勾上；窗口回到前台、点开菜单时再问一回；「关闭清单」这一行不见、记下了，提示条上能撤销。每个 ✓ 后面写着它防什么问题。
ab set viewport 1280 800 >/dev/null
open_shell "?start"
ab wait --fn "!!document.querySelector('[data-start] .sb-task')" >/dev/null 2>&1 || true
ST="window.__fakeShell.settings.start"
row="document.querySelector('[data-start] .sb-task')"
items="[...document.querySelectorAll('.menu:not([data-leaving]) .menu-item')]"
head="[...document.querySelectorAll('.menu:not([data-leaving]) .menu-head')].map((h) => h.textContent).join()"
pick() { print -r -- "$items.find((m) => m.querySelector('.menu-name')?.textContent === '$1')?.click()"; }
check "侧栏底部一行「开始使用」，写做完了几件（防：第一次打开以后不知道还有哪些没设）" "$row?.textContent === '开始使用2/6' && $row.getAttribute('aria-label') === '开始使用：已完成 2 项，共 6 项'"
check "在侧栏最下面、设置的齿轮上面（防：挡住齿轮、或者跑到侧栏中间）" "(() => { const start = $row.getBoundingClientRect(), gear = document.querySelector('.sb-foot [data-foot=settings]').getBoundingClientRect(); return start.bottom <= gear.top; })()"
check "勾是强调色，做完几件的数字和侧栏行尾的数字一个颜色（防：数字用了只给占位字的最淡灰，看不清）" "getComputedStyle($row.querySelector('.icon')).color === $S.color('--c-accent') && getComputedStyle($row.querySelector('.sb-task-count')).color === $S.color('--c-text-2-glass')"

# —— 窗口到后台：勾变灰；在别处做完一件、窗口回到前台：再问一回
ab eval "window.__fakeShell.setActive(false)" >/dev/null
expect "窗口到后台：勾变灰，和侧栏导航的图标一样（防：后台窗口里还亮着一个蓝勾）" "getComputedStyle($row.querySelector('.icon')).color === $S.color('--c-icon')"
ab eval "$ST.done.semantic = true; window.__fakeShell.setActive(true)" >/dev/null
expect "窗口回到前台：再问一回，语义搜索勾上了、写 3/6，勾又是强调色（防：在别的窗口等着模型下完，回来还没勾上）" \
  "$row?.textContent === '开始使用3/6' && getComputedStyle($row.querySelector('.icon')).color === $S.color('--c-accent')"

ab eval "$row.click()" >/dev/null
expect "点开：六件一件一行，照装插件、手机收集、GitHub 星标、备份、AI 模型、语义搜索的顺序；平常没有导入旧推文（只给少数人用，待定第 37 张）；上面写还有几件（防：漏了一件、顺序乱；每个人的清单里都摆着导入旧推文）" \
  "$items.map((m) => m.querySelector('.menu-name').textContent).join('|') === '安装浏览器插件|手机收集|收藏 GitHub 星标|设置备份|添加 AI 模型|打开语义搜索|关闭清单' \
  && $head === '还有 3 项未完成'"
check "做完的换成勾、写「已完成」，没做的是那一页的图标、下面写做了有什么用（防：看不出哪件做过了）" "(() => {
  const m = $items, tick = $row.querySelector('.icon path').getAttribute('d');
  const ticked = (i) => m[i].querySelector('.menu-icon path')?.getAttribute('d') === tick;
  const note = (i) => m[i].querySelector('.menu-detail')?.textContent;
  return ticked(0) && ticked(4) && ticked(5) && !ticked(1) && !ticked(2) && !ticked(3) && note(0) === '已完成' \
  && note(2) === '将标过星的项目存到本机，之后标星的自动收藏' && note(3) === '备份到硬盘、服务器或对象存储'; })()"
check "每一件读屏念成菜单项，不念成勾选框（防：点了是去设置，却念成能勾掉的开关）" "$items.every((m) => m.getAttribute('role') === 'menuitem' && !m.hasAttribute('aria-checked'))"

# —— 点「设好备份」：去设置的「备份」；在那里加好了，回来就勾上
ab eval "$(pick 设置备份)" >/dev/null
expect "点一件：到设置里那一页（防：点了不知道去哪设）" "!!document.querySelector('.settings[data-tab=\"备份\"]')"
check "在设置里时侧栏换成设置的，没有这一行（防：设置的侧栏里多出一块）" "!document.querySelector('[data-start]')"
ab eval "$ST.done.backup = true; document.querySelector('.sb [data-leave]').click()" >/dev/null
expect "从设置回来再问一回：备份勾上了，写 4/6（防：设好了还显示没做）" "$row?.textContent === '开始使用4/6'"

# —— 点开菜单时再问一回（手机收集、GitHub 星标在别处设好了，没有别的消息）
ab eval "$ST.done.phone = true; $ST.done.github = true; $row.click()" >/dev/null
expect "点开时再问一回：手机收集、GitHub 星标勾上了，上面写已全部完成，那一行写 6/6（防：在别处设好了，菜单里还写没做）" "$head === '已全部完成' && $row.textContent === '开始使用6/6'"
ab press Escape >/dev/null

# —— 设置的「高级」露着（待定第 37 张）：才列导入旧推文，点了去「高级」
ab eval "window.__fakeShell.settings.advanced = true; window.__fakeShell.setOnline(false); window.__fakeShell.setOnline(true)" >/dev/null
expect "「高级」露着：清单多一件导入旧推文，写 6/7（防：露出「高级」的人找不到导入旧推文这一步）" "$row?.textContent === '开始使用6/7'"
ab eval "$row.click()" >/dev/null
expect "点开：导入旧推文排在 AI 模型和语义搜索中间，还没做" \
  "$items.map((m) => m.querySelector('.menu-name').textContent).join('|') === '安装浏览器插件|手机收集|收藏 GitHub 星标|设置备份|添加 AI 模型|导入旧推文|打开语义搜索|关闭清单' \
  && $head === '还有 1 项未完成'"
ab eval "$(pick 导入旧推文)" >/dev/null
expect "点导入旧推文：到设置的「高级」（防：去了「资料库」，那里已经没有导入旧推文）" "!!document.querySelector('.settings[data-tab=\"高级\"]')"
ab eval "window.__fakeShell.settings.advanced = false; document.querySelector('.sb [data-leave]').click(); window.__fakeShell.setOnline(false); window.__fakeShell.setOnline(true)" >/dev/null
expect "「高级」收回去：又是 6/6" "$row?.textContent === '开始使用6/6'"
ab eval "$row.click()" >/dev/null
expect "再点开" "$head === '已全部完成'"

# —— 关掉清单，再撤销
ab eval "$(pick 关闭清单)" >/dev/null
expect "关闭清单：这一行不见，记下了（后台收到 hidden: true），提示条能撤销（防：点错了找不回来）" "!document.querySelector('[data-start]') && $ST.hidden === true && JSON.stringify($ST.changes) === '[{\"hidden\":true}]' && [...document.querySelectorAll('.toast:not([data-leaving])')].some((t) => t.textContent.includes('已关闭「开始使用」') && t.textContent.includes('撤销'))"
ab eval "[...document.querySelectorAll('.toast:not([data-leaving]) .toast-action')].find((a) => a.textContent === '撤销').click()" >/dev/null
expect "撤销：这一行回来了，后台记的也改回来（防：撤销了只是网页上回来，下回打开又没了）" "$row?.textContent === '开始使用6/6' && $ST.hidden === false"
no_page_errors "开始使用"

# 平常（地址不带 ?start，假后台当成关掉了清单）：侧栏没有这一行，各页截图不变
open_shell ""
check "关着清单：侧栏没有「开始使用」（防：关掉了又出来）" "!document.querySelector('[data-start]')"
