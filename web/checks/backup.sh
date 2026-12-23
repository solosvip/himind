# 网页检查：设置「备份」（browserCheck.sh 拼进来跑，第 1 段第 27 张工单；用 browserCheck.sh 的 open_settings_page 开页、它装的 $T）。
# 看：没设密码时密码那一组排最上面、备份到哪变淡点不了；设密码要输两遍、勾「我已经抄下来了」才能点，还差什么一直写着；
# 设好以后备份到哪排上面；「添加备份位置」弹菜单选哪种，选外接硬盘或文件夹叫外框弹面板选，点了取消什么都不加；立即备份先说拍快照、再说传到哪几成，做完说结果；
# 硬盘没连着、没备份成各说为什么；移除先问一句、说备份文件不删；后台没开都点不了。每个 ✓ 后面写着它防什么问题。
ab set viewport 1440 900 >/dev/null
open_settings_page
B="window.__fakeShell.backup"
desc="(name) => ($T.row(name)?.querySelector('.set-desc')?.textContent ?? '')"
now_button="$T.row('立即备份')?.querySelector('button')"
add_button="$T.\$('.settings [data-group=备份到哪] .set-add')"
menu_item="(text) => [...document.querySelectorAll('.menu:not([data-leaving]) [role=menuitem]')].find((m) => m.textContent.includes(text))"
# 点「添加备份位置」，等菜单出来，点「外接硬盘或文件夹」
add_folder() {
  ab eval "$add_button.click()" >/dev/null
  expect "${1:-点添加：菜单里选外接硬盘或文件夹}" "!!($menu_item)('外接硬盘或文件夹') && !!($menu_item)('服务器或 NAS') && !!($menu_item)('对象存储')"
  ab eval "($menu_item)('外接硬盘或文件夹').click()" >/dev/null
}
ab eval "$T.\$('[data-foot=settings]').click()" >/dev/null
expect "打开设置" "!!$T.tab('备份')"
ab eval "$T.tab('备份').click()" >/dev/null
expect "点「备份」：还没设密码，密码那一组排最上面、带「设置密码」（防：一上来看到一排点不了的按钮，不知道先做什么）" \
  "$T.title() === '备份' && $T.\$\$('.settings > .set-group')[0]?.dataset.group === '备份密码' && $T.row('备份密码')?.querySelector('button')?.textContent === '设置密码'"
check "备份到哪那一组变淡、点不了，写着先设密码（防：没密码就加了目的地，备份没法加密）" "$T.group('备份到哪').dataset.off !== undefined && ($desc)('备份密码') === '未设置，设置后才能添加备份位置'"
check "备份方式那一组排在备份到哪下面，也变淡（防：没密码时以为改了规矩就会备份）" \
  "$T.\$\$('.settings > .set-group').map((g) => g.dataset.group).join('|') === '备份密码|备份状态|备份到哪|备份方式|从备份还原' && $T.group('备份方式').dataset.off !== undefined"

# —— 设密码
ab eval "$T.row('备份密码').querySelector('button').click()" >/dev/null
expect "点「设备份密码」：弹出窗口，两个密码框，提醒丢了打不开，「设好」点不了" "!!document.querySelector('.sheet .set-pw-warn') && document.querySelectorAll('.sheet input[type=password]').length === 2 && [...document.querySelectorAll('.sheet button')].find((b) => b.textContent === '设置密码')?.disabled === true"
pw="(i) => document.querySelectorAll('.sheet input[type=password]')[i]"
pw_status="(document.querySelector('.sheet .set-form-status')?.textContent ?? '')"
set_done="[...document.querySelectorAll('.sheet button')].find((b) => b.textContent === '设置密码')"
type_pw() { ab eval "(() => { const input = ($pw)($1); const set = Object.getOwnPropertyDescriptor(HTMLInputElement.prototype, 'value').set; set.call(input, '$2'); input.dispatchEvent(new Event('input', { bubbles: true })); })()" >/dev/null; }
check "还没输：灰字说至少 8 个字（防：不知道为什么点不了）" "$pw_status === '密码至少需要 8 个字符' && document.querySelector('.sheet .set-form-status').dataset.tone === undefined"
type_pw 0 'correct horse'
type_pw 1 'correct hors'
expect "第二遍没输完：灰字说两遍不一样，还不变红（防：一边输一边被骂）" "$pw_status === '两次输入的密码不一致' && document.querySelector('.sheet .set-form-status').dataset.tone === undefined"
type_pw 1 'correct horsf'
expect "第二遍输够了还不一样：变红" "document.querySelector('.sheet .set-form-status').dataset.tone === 'error' && $set_done.disabled"
type_pw 1 'correct horse'
expect "两遍一样了还没勾：说去勾上，「设好」还是点不了（防：没抄下来就设了，以后打不开）" "$pw_status === '记下密码后，请勾选上方的确认项' && $set_done.disabled"
ab eval "document.querySelector('.sheet .set-check').click()" >/dev/null
expect "勾上：「设好」能点，提示没了" "document.querySelector('.sheet .set-check').getAttribute('aria-checked') === 'true' && !$set_done.disabled && $pw_status === ''"
ab eval "$set_done.click()" >/dev/null
expect "设好：窗口收起，说一声接着做什么；后台收到的是输的那个" "!document.querySelector('.sheet .set-pw-warn') && $B.sent === 'correct horse' && [...document.querySelectorAll('.toast')].some((t) => t.textContent.includes('已设置备份密码'))"
expect "设好以后：备份状态、备份位置排上面、能点，密码那组排到最下面、说设好了、提醒忘了谁都打不开（规格：明确提醒），按钮换成「更改」（第 30 张；防：还能再点「设备份密码」）" \
  "JSON.stringify($T.\$\$('.settings > .set-group').map((g) => g.dataset.group).slice(0, 2)) === '[\"备份状态\",\"备份到哪\"]' && \
  $T.\$\$('.settings > .set-group').at(-1)?.dataset.group === '备份密码' && $T.group('备份到哪').dataset.off === undefined && \
  ($desc)('备份密码') === '已设置 · 忘记后任何人都无法打开备份，请妥善保管' && [...$T.row('备份密码').querySelectorAll('button')].map((b) => b.textContent).join('|') === '更改'"
check "网页里没留着密码（防：关上的窗口里还存着输过的密码）" "[...document.querySelectorAll('input')].every((i) => !i.value.includes('correct horse'))"
check "还没加目的地：立即备份点不了，写先添加" "$now_button.disabled && ($desc)('立即备份') === '添加备份位置后即可开始备份'"

# —— 添加
ab eval "$B.pick = null" >/dev/null
add_folder "点「添加备份位置」：菜单里有外接硬盘或文件夹、服务器或 NAS、对象存储三种（防：只能加硬盘）"
expect "选外接硬盘或文件夹、在面板里点了取消：什么都不加（防：取消了还加上一个空的）" "$T.sent('pick').length === 1 && $T.sent('pick')[0].what === 'folder' && $B.destinations.length === 0 && !$add_button.disabled"
ab eval "$B.pick = '/Volumes/T7'; $B.hold('/v1/backup/destinations')" >/dev/null
add_folder
expect "选了 T7：这一行写正在那里建备份、点不了（防：建备份要几秒，连点加两回）" "$add_button.textContent.includes('正在创建备份') && $add_button.disabled"
ab eval "$B.release('/v1/backup/destinations')" >/dev/null
expect "加好了：多一行「T7」，写还没备份过和备份放在哪，说一声点立即备份" "!!$T.\$('.settings [data-destination]') && $T.\$('.settings [data-destination] .set-label').textContent === 'T7' && $T.\$('.settings [data-destination] .set-desc').textContent === '尚未备份 · /Volumes/T7/himind备份' && [...document.querySelectorAll('.toast')].some((t) => t.textContent.includes('已添加「T7」'))"
ab eval "$B.addReject = '无法写入此文件夹。请换一个文件夹，或在访达中检查它的权限'; $B.pick = '/Volumes/只读盘'" >/dev/null
add_folder
expect "加不成：提示条说原因（防：没反应）" "[...document.querySelectorAll('.toast')].some((t) => t.textContent.includes('添加失败：无法写入此文件夹'))"
ab eval "$B.addReject = null" >/dev/null

# —— 立即备份
# 拍快照、传这两步先停住（hold），看到了再放开，不靠赶上那几百毫秒（待定第 115 张：拍快照只停 0.6 秒，本机挤时检查看晚了跳过去）
ab eval "$B.upload = 2400; $B.hold('snapshot'); $B.hold('upload'); $now_button.click()" >/dev/null
expect "点立即备份：先说给数据库拍快照，按钮变成「正在备份」点不了" "($desc)('立即备份') === '正在创建数据库快照' && $now_button.textContent === '正在备份' && $now_button.getAttribute('aria-busy') === 'true'"
ab eval "$B.release('snapshot')" >/dev/null
expect "传的时候：上面说传到 T7，那一行写几成、左边是进度圈（防：几分钟没动静像卡住）" "($desc)('立即备份') === '正在备份到「T7」' && !!$T.\$('.settings [data-destination] .status-mark[data-state=progress][role=progressbar]') && /^正在备份 · \\d+%/.test($T.\$('.settings [data-destination] .set-desc').textContent)"
ab eval "$B.release('upload')" >/dev/null
expect "做完：说备份好了、传了几个文件；那一行写刚刚备份过、多大，进度圈换成绿勾" \
  "[...document.querySelectorAll('.toast')].some((t) => t.textContent === '备份完成：已备份 23 个更改的文件') && \
  $T.\$('.settings [data-destination] .set-desc').textContent === '上次备份：刚刚 · 23 个文件（4.4 MB）' && \
  $T.\$('.settings [data-destination] .status-mark')?.dataset.state === 'done' && ($desc)('立即备份') === '刚刚 · 已完成' && \
  $T.row('立即备份').querySelector('.set-label').textContent === '上次备份'"

# —— 硬盘没连着
ab eval "$B.destinations[0].reachable = false" >/dev/null
expect "硬盘拔了：那一行补一句现在没连着（防：以为还在照常备份）" "$T.\$('.settings [data-destination] .set-flag')?.textContent === '未连接'"
ab eval "$B.upload = 400; $now_button.click()" >/dev/null
expect "这时备份：说没备份成、为什么，红字" \
  "[...document.querySelectorAll('.toast')].some((t) => t.textContent.startsWith('「T7」备份失败：找不到')) && \
  $T.\$('.settings [data-destination] .set-desc[data-tone=error]')?.textContent.includes('外接硬盘未连接') && ($desc)('立即备份').endsWith(' · 1 个备份位置备份失败，详见下方')"

# —— 移除
ab eval "$T.\$('.settings [data-destination] [aria-label^=管理]').click()" >/dev/null
expect "点「管理」：菜单里有「移除」" "[...document.querySelectorAll('.menu:not([data-leaving]) [role=menuitem]')].some((m) => m.textContent.includes('移除'))"
ab eval "[...document.querySelectorAll('.menu:not([data-leaving]) [role=menuitem]')].find((m) => m.textContent.includes('移除')).click()" >/dev/null
expect "先问一句：说那里的备份会保留（防：以为移除会删掉硬盘上的备份）" "/停止备份到「T7」/.test(document.querySelector('.confirm')?.textContent ?? '') && /已有的备份将保留/.test(document.querySelector('.confirm')?.textContent ?? '')"
ab eval "document.querySelector('.confirm [data-answer=yes]').click()" >/dev/null
expect "确认：那一行没了，立即备份又点不了" "!$T.\$('.settings [data-destination]') && $B.destinations.length === 0 && $now_button.disabled"

ab eval "window.__fakeShell.setOnline(false)" >/dev/null
expect "后台没开：立即备份、添加都点不了" "$now_button.disabled && $add_button.disabled"
ab eval "window.__fakeShell.setOnline(true)" >/dev/null
expect "后台起来：接上" "!$add_button.disabled"
no_page_errors "备份"
