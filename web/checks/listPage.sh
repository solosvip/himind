# 网页检查的第一页（browserCheck.sh 拼进来跑，第 1 段第 05 张工单）：窗口里的界面 index.html 接假外框，假外框读新原型的编造数据。
# 看列表列对了、新存一条不刷新就出现、后台没开时有提示、起来后自己恢复；后台要在系统设置里允许时说去哪里允许（待定 07）。每个 ✓ 后面写着它防什么问题。
ab set viewport 1280 800 >/dev/null  # 自己设窗口大小：分几路跑时，前一个脚本可能改过（原来进来时是 1280×800）
ab open "http://127.0.0.1:$port/web/index.html" >/dev/null
browser_open=1
rows="[...document.querySelectorAll('.item-row')]"
tweets="window.HMC.items.filter((item) => item.source === 'tweet' && !item.trashed)"
expect "接上假外框，新原型的编造数据读进来了" "window.__fakeShell?.loaded === true && $rows.length > 0"
check "不在 himind 里才接假外框：页面上没有真外框的通道" "!window.webkit?.messageHandlers?.himind"
check "列出新原型里全部推文（$(ab eval "$tweets.length") 条，每一行写着一共几条），别的来源不混进来" "$rows.length > 0 && $rows.every((row) => row.getAttribute('aria-setsize') === String($tweets.length))"
check "要的是 X 的最新一段，一次最多 3000 条" "window.__fakeShell.sent.some((message) => message.type === 'request' && message.path === '/v1/items?source=x&limit=3000')"
check "最近存的在前：和后台存着的先后一样，第一条是新原型里最后存的那条" "${rows}[0].querySelector('.item-row-name').title === '@' + [...$tweets].sort((a, \
  b) => b.saved.localeCompare(a.saved))[0].author \
  && $rows.map((row) => row.dataset.itemId).join() === window.__fakeShell.items.filter((item) => !item.trashed).slice(0, \
  $rows.length).map((item) => String(item.id)).join()"
check "每条写着名字、@账号、正文、发布时间（往年今年的日期写法照共用的那一种）" \
  "$rows.every((row) => row.querySelector('.item-row-name').textContent === window.HMC.authors[row.querySelector('.item-row-name').title.slice(1)].name \
  && /^@\\w+$/.test(row.querySelector('.item-row-name').title) && row.querySelector('.item-row-lead').textContent.length > 0 \
  && row.querySelector('time').dateTime === window.__fakeShell.items.find((item) => String(item.id) === row.dataset.itemId).published_at \
  && /^(\\d{4}年)?\\d{1,2}月\\d{1,2}日$|前$|^刚刚$/.test(row.querySelector('time').textContent))"
# 该要的：列表（/v1/items 的一段、按编号再要、时间轴的条数）、自动打开的那条的详情、侧栏的条数、分类和作者、设置（「外观」选的纸，第 37 张）、
# 导出到哪了（窗口关了再开接着画进度，媒体下载第 04 张）、「开始使用」清单做了几件（第 1 段第 36 张）、收件箱里还有几条（公众号这条线第 09 张）、
# 自动放分类一直没问通的有几条（快速决策和技能第 12 张）、原因表（详情「为什么收」那一行照它写，第 14 张）、
# 打开了语义搜索没有（搜到的那一页照它多一颗「搜什么」，搜索第 05 张）；拖进来的文件现在收哪几种（蒙层照它写，电脑上的文件第 01 张）；
# 正在拆解哪几条（侧栏底下那一行）、打开的那条拆出过几份（知识库第 04 张）；从 HiGitHub 导入到哪了（GitHub这条线第 06 张）、项目介绍写到哪了（第 08 张）、重新整理到哪了（第 16 张）、哪几个在重做封面（第 09 张）；
# 和助手说过的话（助手第 05 张）、每日检查列了几处（第 09 张）；自动读取时有没有一次存入太多、等着确认的（知识库第 39 张）；打开的那条的图认到哪了（图片文字第 01 张）；另外只报红绿灯、按钮区的位置和菜单栏那几项的样子
check "网页先说 ready，只问外框要该要的那几样，打开的那条标成读过，不碰别的路" \
  "window.__fakeShell.sent[0].type === 'ready' && window.__fakeShell.sent.slice(1).every((message) => ['controls', 'traffic', 'menu'].includes(message.type) \
  || (message.type === 'request' && message.method === 'GET' \
  && (/^\\/v1\\/(items(\\/lookup|\\/counts|\\/detail|\\/pictures)?|knowledge\\/item)\\?/.test(message.path) \
  || ['/v1/items/tallies', '/v1/categories', '/v1/authors?source=x', '/v1/settings', '/v1/exports', '/v1/start', '/v1/phone/waiting',
      '/v1/filing/stuck', '/v1/reasons', '/v1/local', '/v1/local-files/kinds', '/v1/knowledge/extract', '/v1/import/higithub',
      '/v1/github/intros', '/v1/github/rework', '/v1/github/covers/redraws', '/v1/github/projects', '/v1/assistant', '/v1/assistant/check',
      '/v1/knowledge/study'] \
  .includes(message.path))) \
  || (message.type === 'request' && message.method === 'POST' && message.path === '/v1/items/mark' && JSON.parse(message.body).read === true))"
check "后台在的时候没有「后台没开」的提示" "!document.querySelector('[role=status]')"

ab eval "window.__checkMark = 1; window.__fakeShell.add({ authorHandle: 'check_new', lead: '检查新存的一条' })" >/dev/null
expect "插件新存一条：不刷新就出现在最上面，写着「刚刚」" "${rows}[0]?.querySelector('.item-row-name').title === '@check_new' \
  && ${rows}[0].querySelector('time').textContent === '刚刚' && window.__checkMark === 1"

# 列表要的（时间轴数条数的 /v1/items/counts 不算：新收进一条后它会补数一次；侧栏的条数、标读过的也不算；
# 侧栏的作者名单也不算：有条目变了，它隔 0.3 秒再要一次（useAuthors），检查慢一点就会数进来，2026-11-18 第 34 张的 PR 上撞到过）
requests="window.__fakeShell.sent.filter((message) => message.type === 'request' \
  && !/^\\/v1\\/(items\\/(counts|tallies|mark)|authors|phone\\/waiting|filing\\/stuck)/.test(message.path))"
steady "$requests.length"
ab eval "window.__asked = $requests.length; window.__fakeShell.refresh(Number(${rows}[2].dataset.itemId), '重新抓取后的全文')" >/dev/null
expect "重新抓取了一条：不刷新就换上新的正文，位置不变" "${rows}[2].querySelector('.item-row-lead').textContent === '重新抓取后的全文'"
check "只按编号再要这一条，不把整段几千条重要一遍" "$requests.length === window.__asked + 1 && $requests.at(-1).path === '/v1/items/lookup?ids=' + ${rows}[2].dataset.itemId"

ab eval "window.__fakeShell.setOnline(false)" >/dev/null
expect "后台没开：上面一行提示" "document.querySelector('[role=status]')?.textContent.includes('无法连接后台') === true"
check "后台没开时列表留着，不变空" "$rows.length > 0 && ${rows}[0].getAttribute('aria-setsize') === String($tweets.length + 1)"
# 后台没连上那会儿多了的（比如后台重启过、插件攒着的补交了）：外框连不上，不会报给网页
ab eval "window.__fakeShell.add({ authorHandle: 'while_away', lead: '后台没连上时多出来的' })" >/dev/null
sleep 0.3
check "后台没开时列表不乱变" "${rows}[0].querySelector('.item-row-name').title === '@check_new'"
ab eval "window.__fakeShell.setOnline(true)" >/dev/null
expect "后台起来后提示自己消失，全部重取一遍，没连上那会儿多了的也补上" "!document.querySelector('[role=status]') && ${rows}[0]?.querySelector('.item-row-name').title === '@while_away'"

# 后台要用户在系统设置的「登录项」里允许（待定 07：登记开机启动时系统说要允许）：说去哪里允许、带一个按钮，允许了自己接上
ab eval "window.__fakeShell.setOnline(false, 'approval')" >/dev/null
expect "后台要在系统设置里允许：那一行说去「登录项与扩展」里允许，带一个按钮（防：只说「后台没开」，用户不知道去哪里点、一直等着）" "(() => { const s = document.querySelector('.app-offline[data-approval]'); return !!s && s.getAttribute('role') === 'status' && s.textContent.includes('登录项与扩展') && s.querySelector('.button')?.textContent === '打开登录项设置'; })()"
ab eval "window.__ln = window.__fakeShell.sent.length; document.querySelector('.app-offline[data-approval] .button').click()" >/dev/null
check "点「打开登录项设置」：叫外框打开系统设置的登录项那一页（外框一字不差才认）" "window.__fakeShell.sent.slice(window.__ln).some((m) => m.type === 'open' && m.url === 'x-apple.systempreferences:com.apple.LoginItems-Settings.extension')"
check "要允许时列表照样留着" "$rows.length > 0"
ab eval "window.__fakeShell.setOnline(true)" >/dev/null
expect "允许了、后台起来：那一行自己消失" "!document.querySelector('[role=status]')"

# 后台卡住不回话（待定 33）：外框问状态 10 秒没回音，叫后台重来，告诉网页正在重启；重开的那几秒连不上也照这样说，起来了自己消失、全部重取
ab eval "window.__fakeShell.setOnline(false, 'restarting')" >/dev/null
expect "后台卡住：那一行说正在重新启动（防：2026-11-27 后台卡住时窗口一片空白什么都不说）" "document.querySelector('.app-offline[data-restarting]')?.textContent.trim() === '后台没有响应，正在重新启动'"
check "正在重启时列表照样留着" "$rows.length > 0"
ab eval "window.__fakeShell.add({ authorHandle: 'after_restart', lead: '重启那会儿多出来的' })" >/dev/null
ab eval "window.__fakeShell.setOnline(true)" >/dev/null
expect "后台重开好了：那一行自己消失，全部重取一遍" "!document.querySelector('[role=status]') && ${rows}[0]?.querySelector('.item-row-name').title === '@after_restart'"

no_page_errors "窗口里的界面"
