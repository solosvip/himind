# 网页检查：第一次打开 himind 只问资料库放哪（第 1 段第 36 张，推特这条线第 22 张定的样子；browserCheck.sh 拼进来跑）。
# 假外框的地址带 ?first：照真外框那样先说 setup、后台先不在，点「继续」才连上后台（src/bridge/lib/fake/fakeSetup.ts）。
# 看：先给「文稿 › himind资料库」和完整路径，「继续」是主按钮、带焦点；定之前主界面不出；
# 换一个位置：点了取消不变，选到网盘同步的文件夹劝阻（说是哪家、为什么，按钮换成「仍存放在此处」，「更换位置」成主按钮），换回本机的劝阻消失；
# 点「继续」：外框记下的是看到的那个位置，主界面出来、后台连上、列表有东西。每个 ✓ 后面写着它防什么问题。
ab set viewport 1280 800 >/dev/null
ab open "http://127.0.0.1:$port/web/index.html?first" >/dev/null
ab wait --fn "window.__fakeShell?.loaded === true && !!document.querySelector('.first-run, .win')" >/dev/null 2>&1 || true
F="document.querySelector('.first-run')"
shown="($F?.querySelector('.first-run-shown')?.textContent ?? '')"
button() { print -r -- "[...$F.querySelectorAll('button')].find((b) => b.textContent === '$1')"; }
expect "第一次打开：出第一屏问资料库放哪，主界面不出（防：没定放哪就进主界面、建资料库、登记后台）" "!!$F && !document.querySelector('.win')"
check "先给「文稿」里那个：给人看的写法、完整路径（防：用户不知道放哪了、去访达里找不到）" "$shown === '文稿 › himind资料库' && $F.querySelector('.first-run-path').textContent === '/Users/me/Documents/himind资料库'"
check "「继续」是主按钮、带焦点（防：只想用默认位置的人还要去找按钮；↩ 就开始）" "document.activeElement?.textContent === '继续' && document.activeElement.dataset.variant === 'primary'"
check "没有网盘劝阻、没有出错的话（防：「文稿」里的也当成网盘劝阻，用户不知道该不该点）" "!$F.querySelector('.first-run-warn, .first-run-problem')"
check "灰块里的「更换位置」是白底带轻影（灰上不叠灰，和设置的分组块一样；悬停、按下的反馈在按钮零件里）" "(() => { const b = $(button '更换位置'), probe = document.body.appendChild(document.createElement('i')); probe.style.background = 'var(--c-block)'; const want = getComputedStyle(probe).backgroundColor; probe.remove(); return getComputedStyle(b).backgroundColor === want && getComputedStyle(b).boxShadow !== 'none'; })()"
check "只问这一件：没有插件、备份、AI 模型那些步骤（防：第一次打开一口气问一堆，推特这条线第 22 张定的只问必须的）" "$F.querySelectorAll('button').length === 2 && $F.querySelectorAll('input, [role=switch], select').length === 0"
check "大图标、标题、说明都在中间一栏里，一栏不比令牌宽（防：长路径把这一屏撑出窗口）" "(() => { const box = $F.querySelector('.first-run-box').getBoundingClientRect(); return box.width <= parseFloat(getComputedStyle(document.documentElement).getPropertyValue('--first-run-w')) && box.right <= innerWidth && !!$F.querySelector('.first-run-title'); })()"

# —— 换一个位置：点了取消
ab eval "$(button '更换位置').click()" >/dev/null
expect "点「更换位置」点了取消：位置不变（防：取消以后位置被清空、按钮点不了）" "window.__fakeSetup.picks.length === 0 && !$(button '更换位置').hasAttribute('aria-busy') && $shown === '文稿 › himind资料库'"

# —— 选到 iCloud 云盘：劝阻
ab eval "window.__fakeSetup.picks.push({ path: '/Users/me/Library/Mobile Documents/com~apple~CloudDocs/himind资料库', shown: 'iCloud 云盘 › himind资料库', cloud: 'iCloud 云盘' })" >/dev/null
ab eval "$(button '更换位置').click()" >/dev/null
expect "选到 iCloud 云盘里：换成那个位置（防：选了没反应、还写着「文稿」）" "$shown === 'iCloud 云盘 › himind资料库'"
check "劝阻：说是 iCloud 云盘、为什么不好（数据库被同步容易坏、图片被挪到云上），提醒橙的小图标（防：用户不知道放网盘里会坏）" "(() => { const warn = $F.querySelector('.first-run-warn'); return !!warn && warn.getAttribute('role') === 'alert' && /位于「iCloud 云盘」中/.test(warn.textContent) && /数据库在同步时容易损坏/.test(warn.textContent) && /优化存储/.test(warn.textContent); })() && (() => { const probe = document.body.appendChild(document.createElement('i')); probe.style.color = 'var(--c-warning)'; const want = getComputedStyle(probe).color; probe.remove(); return getComputedStyle($F.querySelector('.first-run-warn-icon')).color === want; })()"
check "按钮换过来：「更换位置」成主按钮、焦点挪到它上面，「继续」改写「仍存放在此处」、退成次要按钮（防：劝阻了还让人一按 ↩ 就放进网盘）" \
  "$(button '更换位置').dataset.variant === 'primary' && document.activeElement === $(button '更换位置') && \
  !$(button '继续') && $(button '仍存放在此处')?.dataset.variant === 'secondary'"

# —— 换回本机的
ab eval "window.__fakeSetup.picks.push({ path: '/Users/me/资料/himind资料库', shown: '资料 › himind资料库', cloud: null })" >/dev/null
ab eval "$(button '更换位置').click()" >/dev/null
expect "换回本机的文件夹：劝阻消失，「继续」又是主按钮、焦点回到它上面（防：换回来了还劝阻、↩ 还是再换一个）" \
  "$shown === '资料 › himind资料库' && !$F.querySelector('.first-run-warn') && \
  $(button '继续')?.dataset.variant === 'primary' && document.activeElement === $(button '继续')"

ab eval "window.__fakeSetup.picks.push({ path: '/Users/me/别处/himind资料库', shown: '别处 › himind资料库', cloud: null })" >/dev/null
ab eval "$(button '更换位置').click()" >/dev/null
expect "再换一个：照样换成新的（防：只换得了一回）" "$shown === '别处 › himind资料库'"

# —— 开始使用
ab eval "$(button '继续').click()" >/dev/null
expect "点「继续」：插件已经连着（假后台一打开插件就刚来过），不出装插件那一屏，主界面出来、后台连上、列表有东西（防：定好了还停在第一屏、装好插件的人还要再走一遍引导，或者主界面一直说后台没开）" \
  "!document.querySelector('.first-run') && !document.querySelector('.guide') && !!document.querySelector('.win') && \
  document.querySelectorAll('.item-row').length > 0 && !document.querySelector('.app-offline')"
check "外框记下的是最后看到的那个位置（防：记成默认的、或者上一个）" "window.__fakeSetup.used === '/Users/me/别处/himind资料库'"
no_page_errors "第一次打开"
