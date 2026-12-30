# 网页检查：设置「收集」里 GitHub 星标那一页（browserCheck.sh 拼进来跑，GitHub这条线第 07 张；用 lib/settingsPage.zsh 的 open_settings_page 开页、它装的 $T）。
# 看：「收集」多一行、写现在怎样；填用户名（填错了说为什么、字还在）→ 正在统计 → 点过几个、已有几个 → 两种选法各变成什么样；
# 跟着时写上次什么时候看的、收了几个、几点再来；立即查看、开关、改主意全部保存；看不到星标时说两个办法、密钥只进不出；移除先问；后台没开点不了。
# 每个 ✓ 后面写着它防什么问题。
ab set viewport 1440 900 >/dev/null
open_settings_page
G="window.__fakeShell.stars"
line="($T.row('状态')?.querySelector('.set-desc')?.textContent ?? '')"
red="!!$T.row('状态')?.querySelector('[data-tone=error]')"
button() { print -r -- "[...($T.row('$1')?.querySelectorAll('button') ?? [])].find((one) => one.textContent === '$2')"; }
fill() { ab eval "$T.type($T.row('$1').querySelector('input'), '$2')" >/dev/null; }
press() { ab eval "$(button "$1" "$2").click()" >/dev/null; }
posted() { print -r -- "$T.sent('request').some((m) => m.path === '$1' && m.body === JSON.stringify($2))"; }
enter_settings 收集
expect "「从哪里存进来」有 GitHub 星标一行：还没设，灰点，右边「设置」" \
  "$T.row('GitHub 星标')?.dataset.state === 'off' && $T.row('GitHub 星标').querySelector('.set-desc').textContent === '未设置' \
  && $(button 'GitHub 星标' 设置)?.getAttribute('aria-label') === '设置 GitHub 星标'"
enter_entrance 'GitHub 星标'

if section 1 填用户名到选好; then
expect "点进去：只有一个框要填，不出别的（防：一进来一堆东西，不知道先做哪样）" \
  "$T.title() === 'GitHub 星标' && $T.\$\$('.settings [data-row]').map((r) => r.dataset.row).join() === '用户名' && !$T.group('只读密钥') \
  && $(button 用户名 开始统计).disabled"
check "说明写清楚多久收进来、要不要登录（防：以为要把 GitHub 账号交给 himind）" \
  "/会在几分钟内自动保存/.test($T.group('GitHub 星标').querySelector('.set-info').getAttribute('aria-label')) \
  && /不需要登录/.test($T.group('GitHub 星标').querySelector('.set-info').getAttribute('aria-label'))"
check "框和旁边的按钮一样高、一条中线（防：高低差几像素）" "(() => {
  const a = $T.box($T.row('用户名').querySelector('input')), b = $T.box($(button 用户名 开始统计));
  return Math.abs(a.top - b.top) < 0.25 && Math.abs(a.bottom - b.bottom) < 0.25; })()"
fill 用户名 no-such-reader
press 用户名 开始统计
expect "没有这个用户：说明换成红字写为什么，填的字还在、框标红（防：要重新填一遍）" \
  "$T.row('用户名').querySelector('[data-tone=error]')?.textContent === 'GitHub 上没有「no-such-reader」这个用户，请核对后重试' \
  && $T.row('用户名').querySelector('input').value === 'no-such-reader' && $T.row('用户名').querySelector('input').getAttribute('aria-invalid') === 'true'"
fill 用户名 'https://github.com/made-up-reader'
expect "改了字：红字收起来" "!$T.row('用户名').querySelector('[data-tone=error]')"
ab eval "$pace.hold('stars')" >/dev/null
press 用户名 开始统计
expect "正在核对：按钮转圈、框点不了（防：连按几下发好几回）" "$(button 用户名 开始统计).getAttribute('aria-busy') === 'true' && $T.row('用户名').querySelector('input').disabled"
ab eval "$pace.step('stars')" >/dev/null
expect "核对过了，开始数（检查自己的准备）" "$G.stage === 'counting'"
ab eval "$G.counted = 1200" >/dev/null
expect "有这个人：换成用户名一行，写正在统计、读到第几个，按钮跟着转（防：几千个星要数一会儿，像卡住了）" \
  "$T.row('状态')?.querySelector('.set-label').textContent === 'made-up-reader' && $line === '正在统计星标，已读取 1,200 个' \
  && $(button 状态 立即查看)?.getAttribute('aria-busy') === 'true' && !$T.row('其余')"
ab eval "$pace.release('stars')" >/dev/null
expect "数完了：先说点过几个、已有几个，再让你选，还没有开关（防：不问一声就收进来几百个）" \
  "$line === '点过 128 个星标，himind 中已有 5 个' && $T.row('其余')?.querySelector('.set-label').textContent === '其余 123 个项目' && !$T.row('开关') && !$(button 状态 立即查看)"
check "两颗按钮：仅保存以后新点的、全部保存（蓝）" \
  "[...$T.row('其余').querySelectorAll('button')].map((b) => b.textContent).join('|') === '仅保存以后新点的|全部保存' \
  && $T.css($(button 其余 全部保存), 'backgroundColor') === $T.bg('--c-accent')"
ab eval "$T.\$('.settings .set-back button').click()" >/dev/null
expect "回到「收集」：那一行黄点，说等你选（防：离开这一页就忘了还没选）" \
  "$T.row('GitHub 星标')?.dataset.state === 'attention' && $T.row('GitHub 星标').querySelector('.set-desc').textContent === '点过 128 个星标，himind 中已有 5 个，请选择是否保存其余的'"
enter_entrance 'GitHub 星标'
expect "再点进来，还停在选的那一步" "!!$T.row('其余')"
press 其余 仅保存以后新点的
expect "只收以后的：出开关（开着）和上次什么时候看的，以前的写着没保存、能改主意" \
  "$(posted /v1/github/stars/start '{ all: false }') && $T.row('开关')?.querySelector('[role=switch]').getAttribute('aria-checked') === 'true' \
  && $line.endsWith('查看过 · 暂无新点的星标') && $T.row('其余')?.querySelector('.set-label').textContent === '以前点过的 123 个未保存'"
ab eval "$pace.hold('stars')" >/dev/null
press 其余 全部保存
expect "改主意全部保存：写正在保存、还剩几个，那一行收起来" "$line === '正在保存，还剩 123 个' && !$T.row('其余')"
ab eval "Object.assign($G, { paused: 'GitHub 限制了访问频率', pausedUntil: new Date(new Date().setHours(23, 58, 0, 0)).toISOString() })" >/dev/null
expect "停着等的时候写为什么、几点接着（防：半天不动，以为坏了）" "$line === 'GitHub 限制了访问频率，23:58 自动继续，还剩 123 个' && !($red)"
ab eval "$G.paused = null; $pace.release('stars')" >/dev/null
expect "收完了：写收了几个" "$line.endsWith('查看过 · 已保存 123 个')"
no_page_errors "GitHub 星标：填用户名到选好"
fi

if section 2 跟着的时候; then
ab eval "Object.assign($G, { stage: 'following', on: true, user: 'made-up-reader', got: 12, skipped: 0, \
  lookedAt: new Date(Date.now() - 3 * 60000).toISOString() })" >/dev/null
expect "跟着：写上次什么时候看的、收了几个" "$line === '3分钟前查看过 · 已保存 12 个'"
ab eval "$pace.hold('stars')" >/dev/null
press 状态 立即查看
expect "点「立即查看」：按钮转圈，字不跳" "$(button 状态 立即查看).getAttribute('aria-busy') === 'true' && $(button 状态 立即查看).disabled"
ab eval "$pace.release('stars')" >/dev/null
expect "看完了：写刚刚看过" "!$(button 状态 立即查看).disabled && !$line.startsWith('3分钟前')"
ab eval "$T.row('开关').querySelector('[role=switch]').click()" >/dev/null
expect "关掉：后台记下，写期间的不会丢，「立即查看」收起来" \
  "$G.on === false && $line === '已关闭，期间新点的星标会在开启后一并保存' && !$(button 状态 立即查看) \
  && $T.row('开关').querySelector('[role=switch]').getAttribute('aria-checked') === 'false'"
ab eval "$T.row('开关').querySelector('[role=switch]').click()" >/dev/null
expect "再打开：接着跟" "$G.on === true && $line.includes('查看过')"

# —— 出了问题
ab eval "Object.assign($G, { trouble: 'too_fast', until: new Date(new Date().setHours(23, 58, 0, 0)).toISOString() })" >/dev/null
expect "太频繁：写几点自己接着来，不是红字（防：等一会儿就好的也像坏了）" "$line === 'GitHub 限制了访问频率，23:58 自动继续' && !($red)"
ab eval "Object.assign($G, { trouble: 'hidden', until: null })" >/dev/null
expect "主页私密：红字说两个办法，旁边一颗「打开 GitHub 设置」" "$line.startsWith('无法读取 made-up-reader 的星标，主页可能设为私密') && $line.includes('填写只读密钥') && ($red) \
  && !!$(button 状态 '打开 GitHub 设置')"
press 状态 '打开 GitHub 设置'
check "打开的是 GitHub 设置里有「主页设为私密」的那一页" "$T.sent('open').at(-1)?.url === 'https://github.com/settings/profile'"
press 密钥 '在 GitHub 上创建'
check "「在 GitHub 上创建」：名字、只读看星标这一样权限、不过期都先填好（防：用户自己去找该勾哪一项，勾多了权限）" "(() => {
  const url = new URL($T.sent('open').at(-1).url), q = url.searchParams;
  return url.pathname === '/settings/personal-access-tokens/new' && q.get('name') === 'himind' && q.get('starring') === 'read' \
  && q.get('expires_in') === 'none' && [...q.keys()].length === 4; })()"
check "密钥框是密码框、不自动填（防：密钥明晃晃露在屏幕上、被浏览器记住）" \
  "$T.row('密钥').querySelector('input').type === 'password' && $T.row('密钥').querySelector('input').autocomplete === 'off' \
  && $T.row('密钥').querySelector('input').getAttribute('aria-label') === '只读密钥'"
ab eval "$G.reject = { status: 400, error: '该密钥属于 somebody-else，不是 made-up-reader' }" >/dev/null
fill 密钥 made_up_read_only_key_0001
press 密钥 保存
expect "密钥不对：红字写为什么，填的还在" "$T.row('密钥').querySelector('[data-tone=error]')?.textContent === '该密钥属于 somebody-else，不是 made-up-reader' \
  && $T.row('密钥').querySelector('input').value.length > 20"
ab eval "$G.reject = null" >/dev/null
press 密钥 保存
expect "存好了：后台收到的是贴的那串，换成「已填写」，红字没了" "$G.key === 'made_up_read_only_key_0001' && $T.row('密钥').querySelector('.set-label').textContent === '已填写' \
  && !$T.row('密钥').querySelector('input') && !($red)"
check "后台回话里没有密钥（只进不出）" "!JSON.stringify(window.__fakeShell.sent.filter((m) => m.type === 'response')).includes('made_up_read')"
ab eval "$G.trouble = 'bad_key'" >/dev/null
expect "密钥失效：红字说重新填，框又出来了" "$line === '只读密钥已失效，请重新填写' && ($red) && $T.row('密钥').querySelector('.set-label').textContent === '重新填写' \
  && !!$T.row('密钥').querySelector('input')"
ab eval "$G.trouble = 'no_user'" >/dev/null
expect "用户改了名：就地给一个框填新的（防：只说找不到，不知道去哪改）" "$line === 'GitHub 上找不到用户 made-up-reader，可能已改名。请填写新的用户名' && !!$T.row('用户名')?.querySelector('input')"
ab eval "$G.trouble = null" >/dev/null
expect "好了：那个框收起来" "!$T.row('用户名')"

# —— 移除、后台没开
press 移除 移除
expect "点「移除」：先问一句，说已存的都留着" "/移除 made-up-reader/.test(document.querySelector('.confirm')?.textContent ?? '') \
  && /已保存的项目仍会保留/.test(document.querySelector('.confirm').textContent)"
ab eval "document.querySelector('.confirm [data-answer=yes]').click()" >/dev/null
expect "确认：回到只有一个框，密钥那一组也没了" "$G.user === null && $T.\$\$('.settings [data-row]').map((r) => r.dataset.row).join() === '用户名'"
ab eval "window.__fakeShell.setOnline(false)" >/dev/null
expect "后台没开：写看不到状态，框和按钮都点不了" \
  "$T.row('用户名').querySelector('.set-desc').textContent === '无法连接后台，无法显示星标状态' && $T.row('用户名').querySelector('input').disabled \
  && $(button 用户名 开始统计).disabled"
ab eval "window.__fakeShell.setOnline(true)" >/dev/null
expect "后台起来：接上" "!$T.row('用户名').querySelector('input').disabled && $T.row('用户名').querySelector('.set-desc').textContent.startsWith('填写后先统计')"
no_page_errors "GitHub 星标：跟着的时候"
fi
