# 网页检查：设置「收集」里 iPhone、Telegram 各自那一页（browserCheck.sh 拼进来跑，第 1 段第 25 张工单；用 lib/settingsPage.zsh 的 open_settings_page 开页、它装的 $T）。
# 看：从「收集」点进来；打开开关先写在弹窗里允许、再写开着；关着写清楚存进去的不会丢；iCloud 没开提醒事项、拒绝过权限各说去哪里改，
# 拒绝过的带「打开系统设置」（外框只开提醒事项那一页）；
# 二维码清楚、够大、旁边写怎么扫；没打开接收、还没有快捷指令的链接时不出码，各说为什么；存不上说原因、开关回到原样；后台没开点不了。
# Telegram 机器人（第 26 张工单）：三步做到哪亮哪、做完打勾；贴错口令、连不上各说为什么；连上以后后台没把口令回给网页；
# 手机上发了第一句话这一页自己变过来；连不上、口令失效、换一个账号、断开（先问一句）。每个 ✓ 后面写着它防什么问题。
ab set viewport 1440 900 >/dev/null
open_settings_page
P="window.__fakeShell.phone"
line="($T.row('从 iPhone 收')?.querySelector('.set-desc')?.textContent ?? '')"
switch="$T.row('从 iPhone 收')?.querySelector('[role=switch]')"
enter_settings 收集
expect "打开设置" "$T.title() === '收集'"
enter_entrance iPhone
expect "点进 iPhone 那一页：两组，快捷指令的开关和扫码添加" "$T.title() === 'iPhone 快捷指令' && !!$T.group('快捷指令') && !!$T.group('添加快捷指令')"
check "一开始关着：写清楚 iPhone 存进去的不会丢（防：用户以为关着时存的都丢了）" "$switch.getAttribute('aria-checked') === 'false' && $line === '已关闭，期间存入的内容会在开启后一并接收'"
check "还没打开接收：先不给码，写先打开上面的（防：提醒事项里还没有「himind」列表，扫了码存的那几条记不进去）" \
  "!$T.\$('.settings .set-qr-code') && ($T.row('二维码')?.textContent ?? '').includes('开启「从 iPhone 接收」后显示二维码')"

# —— 打开
ab eval "$pace.hold('phone'); $P.collected = 0; $switch.click()" >/dev/null
expect "点开关：先写在弹窗中选择「允许」（防：第一次读提醒事项系统在弹窗问，页面没反应像是没点上）" \
  "$switch.getAttribute('aria-checked') === 'true' && $line === '正在连接提醒事项，首次开启时请在弹窗中选择「允许」'"
check "后台记下了" "$P.on === true && $T.sent('request').some((m) => m.method === 'PUT' && m.path === '/v1/phone/inbox' && m.body === JSON.stringify({ on: true }))"
ab eval "$pace.release('phone')" >/dev/null
expect "过一会儿：开着，写 iPhone 上存的多久出现在哪" "$line === '已开启，在 iPhone 上保存的内容会在几秒内出现'"
expect "打开以后出二维码：是图、--qr 那么大的正方形、放大不糊（一格一个像素的图放大用 pixelated；防：码太小、发糊，相机认不出）" "(() => {
  const img = $T.\$('.settings .set-qr-code'), b = img && $T.box(img);
  return !!img && img.complete && img.naturalWidth > 0 && Math.round(b.width) === $T.px('--qr')
    && Math.round(b.height) === $T.px('--qr') && $T.css(img, 'imageRendering') === 'pixelated'; })()"
check "二维码旁边写三步怎么扫（防：只有一个码，不知道拿什么扫、扫了做什么）" \
  "$T.\$\$('.settings .set-qr .set-steps li').map((li) => li.textContent).join('|')
    === '用 iPhone 相机扫描左侧的二维码|点「添加快捷指令」|在 X 中看到想保存的推文时，点分享，再选择「存到 himind」'"
check "二维码有说明文字（读屏的人知道这是什么）" "$T.\$('.settings .set-qr-code').alt === '「存到 himind」快捷指令的二维码'"
ab eval "$P.collected = 1; $P.collectedAt = new Date(Date.now() - 3 * 60000).toISOString()" >/dev/null
expect "收下过一条：写上次是什么时候（防：用户不知道到底收没收到）" "$line === '已开启 · 3分钟前收到一条'"

# —— 出了问题：去哪里改
ab eval "$P.state = 'no_icloud'" >/dev/null
expect "iCloud 没开提醒事项：红字说去系统设置哪里打开（防：只写「出错了」）" \
  "$line.startsWith('本机的 iCloud 未开启提醒事项') && $T.row('从 iPhone 收').querySelector('.set-desc [data-tone=error]') !== null && !$T.row('权限')"
ab eval "$P.state = 'denied'" >/dev/null
expect "拒绝过读提醒事项：说去「提醒事项」打开，下面一行「打开系统设置」" \
  "$line.includes('系统设置的「提醒事项」') && $T.row('权限')?.querySelector('button')?.textContent === '打开系统设置'"
ab eval "$T.row('权限').querySelector('button').click()" >/dev/null
check "点「打开系统设置」：叫外框开隐私与安全性里的提醒事项那一页" \
  "$T.sent('open').at(-1)?.url === 'x-apple.systempreferences:com.apple.preference.security?Privacy_Reminders'"
ab eval "$P.state = 'watching'" >/dev/null
expect "允许了：过几秒自己接上，红字和按钮都没了（防：要用户关掉再开）" "$line.startsWith('已开启') && !$T.row('权限')"

# —— 关掉、存不上、后台没开
ab eval "$switch.click()" >/dev/null
expect "关掉：后台记下，写关着" "$P.on === false && $switch.getAttribute('aria-checked') === 'false' && $line.startsWith('已关闭')"
ab eval "$P.reject = '资料库写不进去'; $switch.click()" >/dev/null
expect "存不上：说原因，开关回到关着（防：开关看着开了，其实没开）" "$line === '保存失败：资料库写不进去' && $switch.getAttribute('aria-checked') === 'false'"
ab eval "$P.reject = null" >/dev/null

# —— 还没有快捷指令的链接
ab eval "$P.shortcut = null; $T.tab('资料库').click()" >/dev/null
expect "到资料库" "$T.title() === '资料库'"
enter_entrance iPhone
expect "还没有快捷指令的链接：不出码，写清楚暂时扫不了（防：画一个扫了没用的码）" "!$T.\$('.settings .set-qr-code') && ($T.row('二维码')?.textContent ?? '').includes('暂时无法扫码')"
ab eval "window.__fakeShell.setOnline(false)" >/dev/null
expect "后台没开：开关点不了，写看不到收没收到" "$switch.disabled && $line === '无法连接后台，无法显示接收状态'"
ab eval "window.__fakeShell.setOnline(true)" >/dev/null
expect "后台起来：自己接上，开关又能点" "!$switch.disabled && $line.startsWith('已关闭')"
ab eval "$P.shortcut = 'https://www.icloud.com/shortcuts/0123456789abcdef0123456789abcdef'" >/dev/null

# —— Telegram 机器人（第 26 张工单）
G="window.__fakeShell.telegram"
enter_entrance Telegram
bline="($T.row('机器人')?.querySelector('.set-desc')?.textContent ?? '')"
steps="$T.\$\$('.settings .set-tg-step').map((li) => li.dataset.state).join(',')"
token="$T.\$('.settings .set-tg-form input')"
connect="$T.\$('.settings .set-tg-form button[type=submit]')"
type_token() { ab eval "(() => { const box = $token; Object.getOwnPropertyDescriptor(HTMLInputElement.prototype, 'value').set.call(box, '$1'); box.dispatchEvent(new Event('input', { bubbles: true })); return true; })()" >/dev/null; }
expect "Telegram 机器人一组：还没连上，三步里前两步亮着、第三步还没到（防：一进来不知道先做哪一步）" "!!$T.group('Telegram') && $T.row('机器人').textContent.startsWith('未连接') && $bline === '按下方三个步骤设置一次即可' && $steps === 'now,now,later'"
tg_note="$T.group('Telegram').querySelector('.set-info').getAttribute('aria-label')"
check "组的说明（标题后面的 ⓘ）写清楚：国内要开代理、关机超过 24 小时会丢（防：用户以为一直都在、在国内连不上不知道为什么）" "/需开启代理/.test($tg_note) && /24 小时/.test($tg_note)"
check "该做的那一步：圆是强调色、上面是白字（和强调色按钮一样，DESIGN.md 定的取舍约 3.55:1，旁边的标题是深色字）；还没到的那一步按钮点不了" "(() => { const mark = $T.\$('.settings .set-tg-step[data-state=now] .set-tg-mark'); return $T.css(mark, 'backgroundColor') === $T.bg('--c-accent') && $T.ratio($T.rgba($T.css(mark, 'color')), $T.rgba($T.css(mark, 'backgroundColor'))) >= 3.5 && $T.\$('.settings .set-tg-step[data-state=later] button').disabled; })()"
check "口令框是密码框、不自动填、不查拼写（防：口令明晃晃露在屏幕上、被浏览器记住）" "$token.type === 'password' && $token.autocomplete === 'off' && $token.spellcheck === false && $connect.disabled"
ab eval "[...$T.\$\$('.settings .set-tg-step')][0].querySelector('button').click()" >/dev/null
check "点「打开 BotFather」：叫外框开 BotFather 的地址" "$T.sent('open').at(-1)?.url === 'https://t.me/BotFather'"

type_token '不是口令'
ab eval "$connect.click()" >/dev/null
expect "贴错了：框标红，下面一句说口令长什么样（防：只写「失败」）" "$token.getAttribute('aria-invalid') === 'true' && /^口令格式不正确/.test($T.\$('.settings .set-tg-problem')?.textContent ?? '')"
type_token '123456789:AAEfake'
check "改了口令：红字收起来" "!$T.\$('.settings .set-tg-problem') && !$token.getAttribute('aria-invalid')"
ab eval "$G.connectReject = { status: 502, error: '无法连接 Telegram，请检查网络（中国大陆需使用代理），然后重新点「连接」' }" >/dev/null
type_token '123456789:AAEfakefakefakefakefakefakefakefake'
ab eval "$connect.click()" >/dev/null
expect "连不上 Telegram：说要开代理，口令还留在框里（防：用户要再贴一遍）" "/中国大陆需使用代理/.test($T.\$('.settings .set-tg-problem')?.textContent ?? '') && $token.value.length > 20"
# 正在连的样子先停住：机器一慢，来看已经连好、按钮没了（待定第 205 张）
ab eval "$G.connectReject = null; $pace.hold('telegram'); $connect.click()" >/dev/null
expect "点「连上」：按钮转圈、框点不了（防：连按几下发好几回）" "$connect.getAttribute('aria-busy') === 'true' && $token.disabled"
ab eval "$pace.release('telegram')" >/dev/null
expect "连上了：后台收到的是贴的那串，框清空；前两步打勾，第三步亮着「打开 @机器人」" "$G.token === '123456789:AAEfakefakefakefakefakefakefakefake' && $steps === 'done,done,now' && $bline === '已连接，等待你给 @himind_me_bot 发送第一条消息' && $T.\$('.settings .set-tg-step[data-state=now] button')?.textContent === '打开 @himind_me_bot'"
check "后台回话里没有口令（口令只进不出）" "!JSON.stringify(window.__fakeShell.sent.filter((m) => m.type === 'response')).includes('AAEfake')"
ab eval "$T.\$('.settings .set-tg-step[data-state=now] button').click()" >/dev/null
check "点「打开 @机器人」：叫外框开和机器人的对话" "$T.sent('open').at(-1)?.url === 'https://t.me/himind_me_bot'"

ab eval "Object.assign($G, { state: 'bound', user: '@me' })" >/dev/null
expect "手机上发了第一句话：这一页自己变过来，三步收起，写只认谁、能换一个账号，右下角说一声（防：要用户回来刷新）" "!$T.\$('.settings .set-tg') && /仅接收 @me/.test($T.row('账号')?.textContent ?? '') && [...document.querySelectorAll('.toast')].some((t) => t.textContent.includes('已绑定 @me'))"
ab eval "Object.assign($G, { collected: 2, collectedAt: new Date(Date.now() - 3 * 60000).toISOString() })" >/dev/null
expect "收下过：写上次是什么时候" "$bline === '正在接收 · 3分钟前收到一条' && $T.row('机器人').textContent.startsWith('@himind_me_bot')"
ab eval "$G.state = 'unreachable'" >/dev/null
expect "连不上：红字说开代理，认过账号的不再出三步，还能换一个账号" "/需开启代理/.test($bline) && !!$T.row('机器人').querySelector('[data-tone=error]') && !$T.\$('.settings .set-tg') && !!$T.row('账号')"
ab eval "$G.state = 'bound'; $T.row('账号').querySelector('button').click()" >/dev/null
expect "点「换一个账号」：回到第三步等下一个发话的" "$G.user === null && $steps === 'done,done,now'"
ab eval "Object.assign($G, { state: 'bad_token', user: null })" >/dev/null
expect "口令失效：红字说去贴新口令，回到第二步" "/口令无效/.test($bline) && $steps === 'done,now,later'"
ab eval "$T.row('机器人').querySelector('button').click()" >/dev/null
expect "点「断开」：先问一句" "!!document.querySelector('.confirm .confirm-actions') && /断开 @himind_me_bot/.test(document.querySelector('.confirm')?.textContent ?? '')"
ab eval "document.querySelector('.confirm [data-answer=yes]').click()" >/dev/null
expect "确认断开：回到还没连上，前两步亮着" "$G.state === 'off' && $bline === '按下方三个步骤设置一次即可' && $steps === 'now,now,later' && !$T.row('机器人').querySelector('button')"
ab eval "window.__fakeShell.setOnline(false)" >/dev/null
expect "后台没开：几个按钮都点不了" "$bline === '无法连接后台，无法显示机器人状态' && $T.\$\$('.settings .set-tg button').every((b) => b.disabled)"
ab eval "window.__fakeShell.setOnline(true)" >/dev/null
expect "后台起来：接上" "$bline === '按下方三个步骤设置一次即可'"
no_page_errors "手机收集"
